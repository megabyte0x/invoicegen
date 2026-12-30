import AppKit
import SwiftUI
import InvoiceCore

@main
struct InvoiceGenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("Local Invoice", id: "main") {
            ContentView()
                .environmentObject(model)
        }
        .defaultSize(width: 1180, height: 760)
        .commands {
            SidebarCommands()

            CommandGroup(after: .newItem) {
                Button("New Invoice") {
                    model.requestNavigation(to: .newInvoice)
                }
                .keyboardShortcut("n", modifiers: [.command])
            }

            DraftCommands(model: model)
        }

        Settings {
            SettingsSceneRoot(model: model)
        }
        .defaultSize(width: 680, height: 560)
    }
}

/// The settings window is a scene of its own, so it needs its own alerts and identifier.
private struct SettingsSceneRoot: View {
    @ObservedObject var model: AppModel
    @State private var sceneID = UUID()

    var body: some View {
        SettingsView(sceneID: sceneID, presentation: .dedicated)
            .environmentObject(model)
            .modifier(FocusedDraftCancellationAlert(model: model))
            .modifier(StoreReplacementFeedbackAlert(model: model, sceneID: sceneID))
    }
}

/// Makes the app come to the front with a Dock icon when `swift run` starts it, which starts a
/// plain program and not an app bundle.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}
