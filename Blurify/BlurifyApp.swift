import SwiftUI

/// Quit when the one window is closed, which is what you'd expect from a single-purpose utility.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct BlurifyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var doc = PhotoDocument()

    init() {
        // Defaults used by the Settings window and the blur renderer.
        UserDefaults.standard.register(defaults: [
            "blurPercent": 1.5,
            "stripGPS": false
        ])
    }

    var body: some Scene {
        // A single Window (not WindowGroup) so Finder's "Open With", dropping a file on the
        // Dock icon, and ⌘O all reuse this one window instead of spawning copies.
        Window("Blurify", id: "main") {
            ContentView(doc: doc)
                .onOpenURL { url in
                    guard url.isFileURL else { return }
                    doc.open(url: url)
                }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Photo…") { doc.openWithPanel() }
                    .keyboardShortcut("o")
            }
            CommandGroup(replacing: .saveItem) {
                Button("Overwrite Original") { doc.overwriteOriginal() }
                    .keyboardShortcut("s")
                    .disabled(!doc.canOverwrite || doc.rects.isEmpty)
                Button("Save as New Image…") { doc.saveAsNew() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(doc.rects.isEmpty)
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo Last Blur") { doc.undoLast() }
                    .keyboardShortcut("z")
                    .disabled(doc.rects.isEmpty)
            }
        }

        Settings {
            SettingsView()
        }
    }
}
