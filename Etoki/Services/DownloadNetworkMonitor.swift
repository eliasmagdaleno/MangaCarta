//
//  DownloadNetworkMonitor.swift
//  Etoki
//
//  Tells the download queue what kind of connection there is.
//

import Foundation
import Network

protocol DownloadNetworkMonitoring: AnyObject {
    @MainActor func start(_ changed: @escaping @MainActor (DownloadNetwork) -> Void)
}

final class DownloadNetworkMonitor: DownloadNetworkMonitoring {
    private let monitor = NWPathMonitor()

    @MainActor func start(_ changed: @escaping @MainActor (DownloadNetwork) -> Void) {
        monitor.pathUpdateHandler = { path in
            let network = Self.network(isSatisfied: path.status == .satisfied,
                                       isExpensive: path.isExpensive, isConstrained: path.isConstrained)
            Task { @MainActor in changed(network) }
        }
        monitor.start(queue: DispatchQueue(label: "etoki.downloads.network"))
    }

    deinit { monitor.cancel() }

    /// "Expensive" is Apple's word for cellular and for another phone's hotspot. Low Data Mode is the
    /// reader asking every app to hold back, so it wins over both.
    static func network(isSatisfied: Bool, isExpensive: Bool, isConstrained: Bool) -> DownloadNetwork {
        guard isSatisfied else { return .offline }
        if isConstrained { return .lowData }
        return isExpensive ? .mobile : .wifi
    }
}
