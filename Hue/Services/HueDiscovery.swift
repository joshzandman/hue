import Darwin
import Foundation

struct DiscoveredBridge: Equatable {
    var id: String
    var host: String
    var name: String
}

@MainActor
final class HueDiscovery: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
    private var browser: NetServiceBrowser?
    private var resolving: [NetService] = []
    private var found: [DiscoveredBridge] = []
    private var finish: (([DiscoveredBridge]) -> Void)?
    private var timeout: DispatchWorkItem?
    private var didFinish = false

    func findBridges() async -> [DiscoveredBridge] {
        await withCheckedContinuation { continuation in
            start(timeout: 3) { bridges in
                continuation.resume(returning: bridges)
            }
        }
    }

    private func start(timeout: TimeInterval, finish: @escaping ([DiscoveredBridge]) -> Void) {
        self.finish = finish
        didFinish = false
        found = []
        resolving = []
        let browser = NetServiceBrowser()
        browser.delegate = self
        self.browser = browser
        browser.schedule(in: .main, forMode: .common)
        browser.searchForServices(ofType: "_hue._tcp.", inDomain: "local.")
        let work = DispatchWorkItem { [weak self] in
            self?.complete()
        }
        self.timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: work)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        service.delegate = self
        resolving.append(service)
        service.resolve(withTimeout: 2)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        complete()
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        let txt = dictionary(from: sender)
        let bridgeID = (txt["bridgeid"] ?? "").uppercased()
        let hostName = (sender.hostName ?? "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let host = ipv4(from: sender) ?? hostName
        guard !bridgeID.isEmpty, !host.isEmpty else { return }
        if !found.contains(where: { $0.id.caseInsensitiveCompare(bridgeID) == .orderedSame }) {
            found.append(DiscoveredBridge(id: bridgeID, host: host, name: sender.name))
        }
        let soon = DispatchWorkItem { [weak self] in
            self?.complete()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: soon)
    }

    private func ipv4(from service: NetService) -> String? {
        guard let addresses = service.addresses else { return nil }
        for data in addresses {
            var storage = sockaddr_storage()
            guard data.count >= MemoryLayout<sockaddr_in>.size else { continue }
            _ = withUnsafeMutableBytes(of: &storage) { raw in
                data.copyBytes(to: raw)
            }
            guard Int32(storage.ss_family) == AF_INET else { continue }
            var address = withUnsafePointer(to: &storage) {
                $0.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            }
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &address, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else { continue }
            let ip = String(cString: buffer)
            if !ip.isEmpty, ip != "0.0.0.0" { return ip }
        }
        return nil
    }

    private func dictionary(from service: NetService) -> [String: String] {
        guard let data = service.txtRecordData() else { return [:] }
        let raw = NetService.dictionary(fromTXTRecord: data)
        var result: [String: String] = [:]
        for (key, value) in raw {
            result[key.lowercased()] = String(data: value, encoding: .utf8) ?? ""
        }
        return result
    }

    private func complete() {
        guard !didFinish else { return }
        didFinish = true
        timeout?.cancel()
        browser?.stop()
        browser = nil
        let bridges = found
        let callback = finish
        finish = nil
        resolving.removeAll()
        callback?(bridges)
    }
}
