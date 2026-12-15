// SPDX-License-Identifier: AGPL-3.0-only
import SwiftUI

@main
struct FeresaSlicerApp: App {
    @StateObject private var appModel = AppModel()

    @StateObject private var job = SliceJob()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appModel)
                .environmentObject(job)
                .task { await job.start() }
                .task(id: appModel.selectedModel?.id) { await job.prepare(appModel.selectedModel) }
                .alert("Slicing failed", isPresented: Binding(get: { job.failure != nil }, set: { if !$0 { job.failure = nil } })) {
                    Button("OK") { job.failure = nil }
                } message: { Text(job.failure ?? "") }
                .onOpenURL { url in
                    Task { await appModel.importDocuments(from: [url]) }
                }
        }
    }
}
