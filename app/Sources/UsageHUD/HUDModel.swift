import Foundation
import SwiftUI
import UsageCore
import UsageUI

@MainActor
final class HUDModel: ObservableObject {
    @Published var snapshot: Snapshot?
    @Published var isRefreshing = false
    @Published var error: String?
    @Published var history: [HistorySample] = []
    private let store = UsageStore()
    private var watcher: DispatchSourceFileSystemObject?
    private var refreshing = false

    func onShow() {
        Task {
            await store.load()
            await publish()
            if await store.needsFallback { await runRefresh() }
        }
    }

    func refresh() { Task { await runRefresh() } }

    private func runRefresh() async {
        guard !refreshing else { return }
        refreshing = true
        isRefreshing = true
        await store.refresh()
        refreshing = false
        await publish()
    }

    private func publish() async {
        snapshot = await store.snapshot
        error = await store.lastError
        history = await store.history
        isRefreshing = refreshing
    }

    // The file is replaced atomically, so watch the directory.
    func startWatching() {
        guard watcher == nil else { return }
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/UsageHUD")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fd = open(dir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        src.setEventHandler { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                await self.store.load()
                await self.publish()
            }
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        watcher = src
    }

    func stopWatching() {
        watcher?.cancel()
        watcher = nil
    }
}

struct HUDRootView: View {
    @ObservedObject var model: HUDModel
    var body: some View {
        HUDView(snapshot: model.snapshot, isRefreshing: model.isRefreshing,
                error: model.error, history: model.history, onRefresh: { model.refresh() })
    }
}
