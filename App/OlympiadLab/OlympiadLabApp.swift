import AppKit
import SwiftUI

@main
struct OlympiadLabApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("OlympiadLab", id: "main") {
            WorkspaceView(model: model)
                .frame(minWidth: 1024, minHeight: 728)
                .task { await model.open() }
                .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in
                    Task { await model.checkClock() }
                }
        }
        .defaultSize(width: 1120, height: 780)
        .commands {
            CommandMenu("OlympiadLab") {
                Button("Lock Workspace") { Task { await model.lock() } }
                    .keyboardShortcut("l", modifiers: [.command, .shift])
                    .disabled(model.role == nil)
            }
        }
    }
}
