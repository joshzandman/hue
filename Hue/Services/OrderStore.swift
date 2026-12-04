import Foundation

/// Local room and scene order. Hue does not store the user's arrangement.
final class OrderStore {
    private let persistent: Bool
    private let defaults = UserDefaults.standard
    private var memoryGroups: [String] = []
    private var memoryScenes: [String: [String]] = [:]
    private var memorySelected: String?
    private var memoryActive: [String: String] = [:]

    init(persistent: Bool) {
        self.persistent = persistent
    }

    func groupIDs() -> [String] {
        persistent ? defaults.stringArray(forKey: Key.groups) ?? [] : memoryGroups
    }

    func setGroupIDs(_ ids: [String]) {
        if persistent {
            defaults.set(ids, forKey: Key.groups)
        } else {
            memoryGroups = ids
        }
    }

    func sceneIDs(for groupID: String) -> [String] {
        sceneMap()[groupID] ?? []
    }

    func setSceneIDs(_ ids: [String], for groupID: String) {
        var map = sceneMap()
        map[groupID] = ids
        if persistent {
            defaults.set(map, forKey: Key.scenes)
        } else {
            memoryScenes = map
        }
    }

    func selectedGroupID() -> String? {
        persistent ? defaults.string(forKey: Key.selected) : memorySelected
    }

    func setSelectedGroupID(_ id: String?) {
        if persistent {
            defaults.set(id, forKey: Key.selected)
        } else {
            memorySelected = id
        }
    }

    func activeScenes() -> [String: String] {
        if persistent {
            defaults.dictionary(forKey: Key.active) as? [String: String] ?? [:]
        } else {
            memoryActive
        }
    }

    func setActiveScenes(_ map: [String: String]) {
        if persistent {
            defaults.set(map, forKey: Key.active)
        } else {
            memoryActive = map
        }
    }

    func ordered<T: Identifiable>(_ items: [T], ids: [String]) -> [T] where T.ID == String {
        let lookup = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        var result: [T] = []
        var seen = Set<String>()
        for id in ids {
            if let item = lookup[id] {
                result.append(item)
                seen.insert(id)
            }
        }
        for item in items where !seen.contains(item.id) {
            result.append(item)
        }
        return result
    }

    private func sceneMap() -> [String: [String]] {
        if !persistent { return memoryScenes }
        guard let raw = defaults.dictionary(forKey: Key.scenes) else { return [:] }
        var map: [String: [String]] = [:]
        for (key, value) in raw {
            if let ids = value as? [String] {
                map[key] = ids
            }
        }
        return map
    }

    private enum Key {
        static let groups = "groupOrder"
        static let scenes = "sceneOrder"
        static let selected = "selectedGroup"
        static let active = "activeScenes"
    }
}
