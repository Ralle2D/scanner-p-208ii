import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let model = AppModel.shared
        if !model.pages.isEmpty {
            let alert = NSAlert()
            alert.messageText = t("Gescannte Seiten verwerfen?", "Discard scanned pages?")
            alert.informativeText = t("Nicht gespeichert: \(pageCount(model.pages.count))", "Not saved: \(pageCount(model.pages.count))")
            alert.addButton(withTitle: t("Abbrechen", "Cancel"))
            alert.addButton(withTitle: t("Verwerfen und beenden", "Discard and Quit"))
            alert.alertStyle = .warning
            if alert.runModal() == .alertFirstButtonReturn { return .terminateCancel }
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppModel.shared.cleanup()
    }
}

@main
struct ScannerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        WindowGroup("Scanner P-208II") {
            ContentView()
                .environmentObject(model)
        }
        .defaultSize(width: 1040, height: 720)
        .windowToolbarStyle(.unified)
    }
}
