import Foundation
import os
import SwiftUI

@MainActor
@Observable
final class AppModel {
    var groups: [HueGroup] = []
    var scenes: [HueScene] = []
    var selectedGroupID: String?
    var activeSceneByGroup: [String: String] = [:]
    var connection: ConnectionState = .searching
    var prompt: AppPrompt?
    var isDragging = false

    let isPreview: Bool
    private let order: OrderStore
    private let discovery = HueDiscovery()
    private var client: HueClient?
    private var lastLinkError = "Can't reach the Hue Bridge."
    private var lights: [String: HueResource] = [:]
    private var started = false
    private var sessionTask: Task<Void, Never>?
    private var eventTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var pushTasks: [String: Task<Void, Never>] = [:]
    private var lastPush: [String: Date] = [:]

    init(preview: Bool? = nil) {
        isPreview = preview ?? CommandLine.arguments.contains("-PreviewData")
        order = OrderStore(persistent: !isPreview)
        if isPreview {
            loadPreview()
            connection = .online
        }
    }

    func start() {
        guard !started else { return }
        started = true
        guard !isPreview else { return }
        sessionTask = Task { await run() }
    }

    func retry() {
        guard !isPreview else { return }
        sessionTask?.cancel()
        eventTask?.cancel()
        pollTask?.cancel()
        sessionTask = Task { await run() }
    }

    func forget() {
        guard !isPreview else { return }
        sessionTask?.cancel()
        eventTask?.cancel()
        pollTask?.cancel()
        client = nil
        groups = []
        scenes = []
        lights = [:]
        selectedGroupID = nil
        KeychainStore.clear()
        connection = .searching
        sessionTask = Task { await run() }
    }

    func scenes(for groupID: String) -> [HueScene] {
        let mine = scenes.filter { $0.groupID == groupID }
        return order.ordered(mine, ids: order.sceneIDs(for: groupID))
    }

    var selectedScenes: [HueScene] {
        guard let selectedGroupID else { return [] }
        return scenes(for: selectedGroupID)
    }

    var selectedGroup: HueGroup? {
        groups.first { $0.id == selectedGroupID }
    }

    func select(_ id: String) {
        selectedGroupID = id
        order.setSelectedGroupID(id)
    }

    func moveGroup(from: Int, to: Int) {
        guard groups.indices.contains(from), groups.indices.contains(to), from != to else { return }
        let item = groups.remove(at: from)
        groups.insert(item, at: to)
        order.setGroupIDs(groups.map(\.id))
    }

    func moveScene(groupID: String, from: Int, to: Int) {
        var mine = scenes(for: groupID)
        guard mine.indices.contains(from), mine.indices.contains(to), from != to else { return }
        let item = mine.remove(at: from)
        mine.insert(item, at: to)
        order.setSceneIDs(mine.map(\.id), for: groupID)
        let others = scenes.filter { $0.groupID != groupID }
        scenes = others + mine
    }

    func setBrightness(_ groupID: String, _ value: Double, commit: Bool) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        let clamped = min(max(value, 0), 100)
        groups[index].brightness = clamped
        if clamped > 0 {
            groups[index].isOn = true
        }
        clearActiveScene(groupID)
        schedulePush(key: "bri-\(groupID)", commit: commit) { [weak self] in
            await self?.pushBrightness(groupID)
        }
    }

    func setOn(_ groupID: String, _ isOn: Bool) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].isOn = isOn
        clearActiveScene(groupID)
        let lightID = groups[index].groupedLightID
        guard !lightID.isEmpty else { return }
        Task { await push(groupLight: lightID, body: ["on": ["on": isOn]]) }
    }

    func setColor(_ groupID: String, xy: XYColor, commit: Bool) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].swatch = Swatch(xy: xy, mirek: nil)
        groups[index].isOn = true
        clearActiveScene(groupID)
        schedulePush(key: "color-\(groupID)", commit: commit) { [weak self] in
            await self?.pushColor(groupID)
        }
    }

    func setTemperature(_ groupID: String, mirek: Int, commit: Bool) {
        guard let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        let range = groups[index].mirekMin...groups[index].mirekMax
        let clamped = min(max(mirek, range.lowerBound), range.upperBound)
        groups[index].swatch = Swatch(xy: nil, mirek: clamped)
        groups[index].isOn = true
        clearActiveScene(groupID)
        schedulePush(key: "ct-\(groupID)", commit: commit) { [weak self] in
            await self?.pushTemperature(groupID)
        }
    }

    func recall(_ scene: HueScene) {
        var active = activeSceneByGroup
        active[scene.groupID] = scene.id
        activeSceneByGroup = active
        order.setActiveScenes(active)
        select(scene.groupID)
        guard !isPreview else { return }
        Task {
            try? await client?.put("/clip/v2/resource/scene/\(scene.id)", body: ["recall": ["action": "active"]])
        }
    }

    func deleteScene(_ scene: HueScene) {
        scenes.removeAll { $0.id == scene.id }
        if activeSceneByGroup[scene.groupID] == scene.id {
            activeSceneByGroup[scene.groupID] = nil
            order.setActiveScenes(activeSceneByGroup)
        }
        var ids = order.sceneIDs(for: scene.groupID)
        ids.removeAll { $0 == scene.id }
        order.setSceneIDs(ids, for: scene.groupID)
        guard !isPreview else { return }
        Task { try? await client?.delete("/clip/v2/resource/scene/\(scene.id)") }
    }

    func allOff() {
        for index in groups.indices {
            groups[index].isOn = false
        }
        activeSceneByGroup = [:]
        order.setActiveScenes([:])
        guard !isPreview else { return }
        let targets = groups.map(\.groupedLightID).filter { !$0.isEmpty }
        Task {
            await withTaskGroup(of: Void.self) { group in
                for id in targets {
                    group.addTask { [weak self] in
                        await self?.push(groupLight: id, body: ["on": ["on": false]])
                    }
                }
            }
        }
    }

    private enum LinkResult {
        case online
        case unauthorized
        case unreachable
    }

    private func run() async {
        lastLinkError = "Can't reach the Hue Bridge."
        if let saved = KeychainStore.load() {
            connection = .connecting
            switch await connect(saved) {
            case .online:
                return
            case .unauthorized:
                KeychainStore.clear()
                await pairFromDiscovery(preferredID: saved.bridgeID)
            case .unreachable:
                let bridges = await discovery.findBridges()
                if Task.isCancelled { return }
                if let match = bridges.first(where: { $0.id.caseInsensitiveCompare(saved.bridgeID) == .orderedSame }) {
                    var updated = saved
                    updated.host = match.host
                    KeychainStore.save(updated)
                    connection = .connecting
                    switch await connect(updated) {
                    case .online:
                        return
                    case .unauthorized:
                        KeychainStore.clear()
                        await pairFromDiscovery(preferredID: saved.bridgeID)
                    case .unreachable:
                        connection = .offline(lastLinkError)
                    }
                } else {
                    connection = .offline(lastLinkError)
                }
            }
            return
        }
        await pairFromDiscovery(preferredID: nil)
    }

    private func pairFromDiscovery(preferredID: String?) async {
        connection = .searching
        let bridges = await discovery.findBridges()
        if Task.isCancelled { return }
        let preferred = bridges.first { bridge in
            guard let preferredID else { return false }
            return bridge.id.caseInsensitiveCompare(preferredID) == .orderedSame
        }
        guard let bridge = preferred ?? bridges.first else {
            connection = .offline("No Hue Bridge found on your network.")
            return
        }
        connection = .pairing
        do {
            let credentials = try await pair(with: bridge)
            if Task.isCancelled { return }
            KeychainStore.save(credentials)
            connection = .connecting
            if await connect(credentials) == .online { return }
            connection = .offline(lastLinkError)
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            Logger(subsystem: "com.joshzandman.Hue", category: "bridge").error("Pairing failed: \(String(describing: error), privacy: .public)")
            connection = .offline(Self.friendly(error))
        }
    }

    private static func friendly(_ error: Error) -> String {
        if let hue = error as? HueClientError, let text = hue.errorDescription {
            return text
        }
        let ns = error as NSError
        let details = "\(type(of: error)) \(ns.domain) \(ns.code) \(ns.localizedDescription)"
        Logger(subsystem: "com.joshzandman.Hue", category: "bridge").error("Link failure: \(details, privacy: .public)")
        if ns.domain == NSURLErrorDomain || details.contains("Local network prohibited") || details.contains("URLError") {
            return "Allow Hue in System Settings under Privacy & Security, Local Network, then try again."
        }
        return "Can't reach the Hue Bridge."
    }

    private func pair(with bridge: DiscoveredBridge) async throws -> BridgeCredentials {
        let linker = HueClient(host: bridge.host, appKey: nil, bridgeID: bridge.id)
        let deadline = Date().addingTimeInterval(45)
        let deviceName = Host.current().localizedName ?? "Mac"
        while Date() < deadline {
            if Task.isCancelled { throw CancellationError() }
            do {
                let linked = try await linker.register(deviceName: deviceName)
                return BridgeCredentials(
                    appKey: linked.username,
                    clientKey: linked.clientKey,
                    bridgeID: bridge.id,
                    host: bridge.host
                )
            } catch HueClientError.linkButtonNotPressed {
                try await Task.sleep(for: .seconds(2))
            }
        }
        throw HueClientError.message("The bridge button was not pressed in time.")
    }

    private func connect(_ credentials: BridgeCredentials) async -> LinkResult {
        let next = HueClient(host: credentials.host, appKey: credentials.appKey, bridgeID: credentials.bridgeID)
        do {
            let resources = try await next.resources()
            client = next
            apply(resources)
            connection = .online
            startEvents()
            startPolling()
            return .online
        } catch HueClientError.unauthorized {
            client = nil
            return .unauthorized
        } catch {
            let message = Self.friendly(error)
            if !lastLinkError.contains("Local Network") {
                lastLinkError = message
            }
            return .unreachable
        }
    }

    private func startEvents() {
        eventTask?.cancel()
        eventTask = Task { [weak self] in
            guard let self else { return }
            var delay = 1.0
            while !Task.isCancelled {
                guard let client = self.client else { return }
                do {
                    for try await batch in client.events() {
                        if Task.isCancelled { return }
                        self.apply(batch)
                        delay = 1
                    }
                } catch {
                    if Task.isCancelled { return }
                }
                try? await Task.sleep(for: .seconds(delay))
                delay = min(delay * 2, 12)
                await self.reload()
            }
        }
    }

    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(20))
                await self?.reload()
            }
        }
    }

    private func reload() async {
        guard !isDragging, let client else { return }
        do {
            let resources = try await client.resources()
            apply(resources)
            connection = .online
        } catch HueClientError.unauthorized {
            self.client = nil
            connection = .offline("This Mac is no longer linked to the bridge.")
        } catch {
            // A missed poll should leave the lights on screen.
        }
    }

    private func apply(_ resources: [HueResource]) {
        let snapshot = HueSnapshot.build(resources)
        lights = Dictionary(uniqueKeysWithValues: snapshot.lights.map { ($0.id, $0) })
        var orderedGroups = order.ordered(snapshot.groups, ids: order.groupIDs())
        if !pushTasks.isEmpty {
            for index in orderedGroups.indices {
                let id = orderedGroups[index].id
                guard pushTasks.keys.contains(where: { $0.hasSuffix(id) }),
                      let current = groups.first(where: { $0.id == id }) else { continue }
                orderedGroups[index].brightness = current.brightness
                orderedGroups[index].isOn = current.isOn
                orderedGroups[index].swatch = current.swatch
            }
        }
        groups = orderedGroups
        scenes = snapshot.scenes
        if orderedGroups.isEmpty {
            selectedGroupID = nil
        } else if let selectedGroupID, orderedGroups.contains(where: { $0.id == selectedGroupID }) {
            self.selectedGroupID = selectedGroupID
        } else if let saved = order.selectedGroupID(), orderedGroups.contains(where: { $0.id == saved }) {
            selectedGroupID = saved
        } else {
            selectedGroupID = orderedGroups.first?.id
        }
        var active = order.activeScenes()
        for scene in snapshot.scenes where sceneIsLive(scene.id, resources: resources) {
            active[scene.groupID] = scene.id
        }
        active = active.filter { groupID, sceneID in
            scenes.contains { $0.id == sceneID && $0.groupID == groupID }
        }
        activeSceneByGroup = active
        order.setActiveScenes(active)
        order.setGroupIDs(orderedGroups.map(\.id))
    }

    private func sceneIsLive(_ id: String, resources: [HueResource]) -> Bool {
        guard let resource = resources.first(where: { $0.type == "scene" && $0.id == id }) else { return false }
        let state = resource.status?.active ?? "inactive"
        return state != "inactive"
    }

    private func apply(_ batch: HueEventBatch) {
        switch batch.type {
        case "update":
            for item in batch.data {
                switch item.type {
                case "grouped_light":
                    updateGroupedLight(item)
                case "light":
                    lights[item.id] = mergedLight(item)
                    refreshSwatches()
                case "scene":
                    updateSceneStatus(item)
                default:
                    break
                }
            }
        case "delete":
            for item in batch.data where item.type == "scene" {
                scenes.removeAll { $0.id == item.id }
                for key in activeSceneByGroup.keys where activeSceneByGroup[key] == item.id {
                    activeSceneByGroup[key] = nil
                }
            }
            if batch.data.contains(where: { $0.type == "room" || $0.type == "zone" }) {
                Task { await reload() }
            }
        case "add":
            Task { await reload() }
        default:
            break
        }
    }

    private func updateGroupedLight(_ item: HueResource) {
        guard let index = groups.firstIndex(where: { $0.groupedLightID == item.id }) else { return }
        if let on = item.on?.on {
            groups[index].isOn = on
        }
        if let brightness = item.dimming?.brightness {
            groups[index].brightness = brightness
        }
        if let xy = item.color?.xy {
            groups[index].swatch.xy = XYColor(x: xy.x, y: xy.y)
            groups[index].swatch.mirek = nil
        } else if let mirek = item.colorTemperature?.mirek {
            groups[index].swatch.mirek = mirek
        }
    }

    private func mergedLight(_ update: HueResource) -> HueResource {
        guard let existing = lights[update.id] else { return update }
        return HueResource(
            id: update.id,
            type: "light",
            metadata: update.metadata ?? existing.metadata,
            children: existing.children,
            services: existing.services,
            owner: update.owner ?? existing.owner,
            on: update.on ?? existing.on,
            dimming: update.dimming ?? existing.dimming,
            color: update.color ?? existing.color,
            colorTemperature: update.colorTemperature ?? existing.colorTemperature,
            group: existing.group,
            actions: existing.actions,
            status: existing.status
        )
    }

    private func refreshSwatches() {
        for index in groups.indices {
            let members = groups[index].lightIDs.compactMap { lights[$0] }
            if let swatch = HueSnapshot.swatch(from: members) {
                groups[index].swatch = swatch
            }
        }
    }

    private func updateSceneStatus(_ item: HueResource) {
        guard let scene = scenes.first(where: { $0.id == item.id }) else { return }
        let state = item.status?.active ?? ""
        if state == "inactive" {
            if activeSceneByGroup[scene.groupID] == scene.id {
                activeSceneByGroup[scene.groupID] = nil
                order.setActiveScenes(activeSceneByGroup)
            }
        } else if !state.isEmpty {
            activeSceneByGroup[scene.groupID] = scene.id
            order.setActiveScenes(activeSceneByGroup)
        }
    }

    private func clearActiveScene(_ groupID: String) {
        guard activeSceneByGroup[groupID] != nil else { return }
        activeSceneByGroup[groupID] = nil
        order.setActiveScenes(activeSceneByGroup)
    }

    private func schedulePush(key: String, commit: Bool, operation: @escaping () async -> Void) {
        if isPreview { return }
        if commit {
            pushTasks[key]?.cancel()
            pushTasks[key] = nil
            Task { await operation() }
            return
        }
        let now = Date()
        if let last = lastPush[key], now.timeIntervalSince(last) < 0.09 {
            guard pushTasks[key] == nil else { return }
            pushTasks[key] = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(90))
                await operation()
                self?.pushTasks[key] = nil
            }
            return
        }
        lastPush[key] = now
        Task { await operation() }
    }

    private func pushBrightness(_ groupID: String) async {
        guard let group = groups.first(where: { $0.id == groupID }) else { return }
        var body: [String: Any] = ["dimming": ["brightness": group.brightness]]
        if group.isOn {
            body["on"] = ["on": true]
        }
        await push(groupLight: group.groupedLightID, body: body)
    }

    private func pushColor(_ groupID: String) async {
        guard let group = groups.first(where: { $0.id == groupID }),
              let xy = group.swatch.xy else { return }
        await push(groupLight: group.groupedLightID, body: [
            "on": ["on": true],
            "color": ["xy": ["x": xy.x, "y": xy.y]]
        ])
    }

    private func pushTemperature(_ groupID: String) async {
        guard let group = groups.first(where: { $0.id == groupID }),
              let mirek = group.swatch.mirek else { return }
        await push(groupLight: group.groupedLightID, body: [
            "on": ["on": true],
            "color_temperature": ["mirek": mirek]
        ])
    }

    private func push(groupLight id: String, body: [String: Any]) async {
        guard !id.isEmpty, let client else { return }
        do {
            try await client.put("/clip/v2/resource/grouped_light/\(id)", body: body)
        } catch {
            await reload()
        }
    }

    private func loadPreview() {
        func group(
            _ id: String,
            _ name: String,
            _ archetype: String,
            _ icon: ClayIcon,
            _ brightness: Double,
            _ swatch: Swatch
        ) -> HueGroup {
            HueGroup(
                id: id,
                name: name,
                kind: "room",
                archetype: archetype,
                groupedLightID: id,
                lightIDs: [],
                isOn: true,
                brightness: brightness,
                swatch: swatch,
                supportsColor: true,
                supportsTemperature: true,
                mirekMin: 153,
                mirekMax: 500,
                icon: icon
            )
        }
        func scene(_ group: String, _ name: String, _ swatch: Swatch) -> HueScene {
            HueScene(
                id: "\(group)-\(name)",
                name: name,
                groupID: group,
                icon: ClayIconMap.sceneIcon(name: name),
                swatch: swatch
            )
        }
        groups = [
            group("studio", "Studio", "office", .lamp, 60, .xy(0.50, 0.38)),
            group("family", "Family Room", "living_room", .sofa, 75, .xy(0.47, 0.32)),
            group("bedroom", "Bedroom", "bedroom", .moon, 40, .xy(0.30, 0.18)),
            group("living", "Living Room", "living_room", .sofa, 65, .xy(0.51, 0.39)),
            group("downstairs", "Downstairs", "hallway", .house, 50, .xy(0.48, 0.40))
        ]
        scenes = [
            scene("studio", "Relax", .xy(0.28, 0.30)),
            scene("studio", "Focus", .xy(0.46, 0.46)),
            scene("studio", "Movie", .xy(0.55, 0.34)),
            scene("studio", "VR", .xy(0.27, 0.16)),
            scene("studio", "Party", .xy(0.45, 0.28)),
            scene("family", "Reading", .xy(0.46, 0.46)),
            scene("family", "Social", .xy(0.45, 0.28)),
            scene("family", "Bright", .xy(0.40, 0.40)),
            scene("bedroom", "Nightlight", .xy(0.30, 0.18)),
            scene("bedroom", "Reading", .xy(0.46, 0.46)),
            scene("bedroom", "Relax", .xy(0.28, 0.30)),
            scene("living", "Movie", .xy(0.55, 0.34)),
            scene("living", "Relax", .xy(0.28, 0.30)),
            scene("living", "Bright", .xy(0.40, 0.40)),
            scene("downstairs", "Dimmed", .xy(0.48, 0.40)),
            scene("downstairs", "Bright", .xy(0.40, 0.40)),
            scene("downstairs", "Nightlight", .xy(0.30, 0.18))
        ]
        selectedGroupID = "studio"
        activeSceneByGroup = ["studio": "studio-VR"]
    }
}

enum HueSnapshot {
    struct Built {
        var groups: [HueGroup]
        var scenes: [HueScene]
        var lights: [HueResource]
    }

    static func build(_ resources: [HueResource]) -> Built {
        let devices = Dictionary(uniqueKeysWithValues: resources.filter { $0.type == "device" }.map { ($0.id, $0) })
        let lights = resources.filter { $0.type == "light" }
        let lightByID = Dictionary(uniqueKeysWithValues: lights.map { ($0.id, $0) })
        var lightForDevice: [String: String] = [:]
        for device in devices.values {
            if let light = device.services?.first(where: { $0.rtype == "light" }) {
                lightForDevice[device.id] = light.rid
            }
        }
        let groupedLights = Dictionary(uniqueKeysWithValues: resources.filter { $0.type == "grouped_light" }.map { ($0.id, $0) })

        let groups: [HueGroup] = resources
            .filter { $0.type == "room" || $0.type == "zone" }
            .map { resource in
                let groupedID = resource.services?.first { $0.rtype == "grouped_light" }?.rid ?? ""
                let grouped = groupedLights[groupedID]
                var lightIDs: [String] = []
                for child in resource.children ?? [] {
                    if child.rtype == "light" {
                        lightIDs.append(child.rid)
                    } else if child.rtype == "device", let lightID = lightForDevice[child.rid] {
                        lightIDs.append(lightID)
                    }
                }
                let members = lightIDs.compactMap { lightByID[$0] }
                let name = resource.metadata?.name ?? "Room"
                let archetype = resource.metadata?.archetype ?? ""
                let supportsColor = members.contains { $0.color?.xy != nil } || grouped?.color?.xy != nil
                let supportsTemperature = members.contains { $0.colorTemperature != nil } || grouped?.colorTemperature != nil
                let minima = members.compactMap { $0.colorTemperature?.mirekSchema?.mirekMinimum }
                let maxima = members.compactMap { $0.colorTemperature?.mirekSchema?.mirekMaximum }
                let swatch = swatch(from: members) ?? swatch(from: grouped)
                return HueGroup(
                    id: resource.id,
                    name: name,
                    kind: resource.type,
                    archetype: archetype,
                    groupedLightID: groupedID,
                    lightIDs: lightIDs,
                    isOn: grouped?.on?.on ?? false,
                    brightness: grouped?.dimming?.brightness ?? 0,
                    swatch: swatch,
                    supportsColor: supportsColor,
                    supportsTemperature: supportsTemperature,
                    mirekMin: minima.min() ?? 153,
                    mirekMax: maxima.max() ?? 500,
                    icon: ClayIconMap.roomIcon(archetype: archetype, name: name)
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        let scenes: [HueScene] = resources
            .filter { $0.type == "scene" }
            .compactMap { resource in
                guard let groupID = resource.group?.rid, let name = resource.metadata?.name else { return nil }
                return HueScene(
                    id: resource.id,
                    name: name,
                    groupID: groupID,
                    icon: ClayIconMap.sceneIcon(name: name),
                    swatch: swatch(from: resource) ?? Swatch.xy(0.45, 0.41)
                )
            }

        return Built(groups: groups, scenes: scenes, lights: lights)
    }

    static func swatch(from lights: [HueResource]) -> Swatch? {
        let onLights = lights.filter { $0.on?.on == true }
        let source = onLights.isEmpty ? lights : onLights
        let points = source.compactMap { $0.color?.xy }
        if !points.isEmpty {
            let x = points.map(\.x).reduce(0, +) / Double(points.count)
            let y = points.map(\.y).reduce(0, +) / Double(points.count)
            return .xy(x, y)
        }
        if let mirek = source.compactMap({ $0.colorTemperature?.mirek }).first {
            return .temperature(mirek)
        }
        return nil
    }

    static func swatch(from grouped: HueResource?) -> Swatch {
        if let xy = grouped?.color?.xy {
            return .xy(xy.x, xy.y)
        }
        if let mirek = grouped?.colorTemperature?.mirek {
            return .temperature(mirek)
        }
        return .xy(0.46, 0.41)
    }

    static func swatch(from scene: HueResource) -> Swatch? {
        let colors = (scene.actions ?? []).compactMap { $0.action?.color?.xy }
        if !colors.isEmpty {
            let x = colors.map(\.x).reduce(0, +) / Double(colors.count)
            let y = colors.map(\.y).reduce(0, +) / Double(colors.count)
            return .xy(x, y)
        }
        if let mirek = (scene.actions ?? []).compactMap({ $0.action?.colorTemperature?.mirek }).first {
            return .temperature(mirek)
        }
        return nil
    }
}
