import AppKit
import ServiceManagement
import SwiftUI
import YanboxCore

@main
enum Main {
    @MainActor static func main() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            exit(snapshot(to: args[i + 1], live: args.contains("--live")) ? 0 : 1)
        }
        let app = NSApplication.shared
        let delegate = AppDelegate(windowed: args.contains("--window"))
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    /// Renders the panel to a PNG with demo data, or with this Mac's readings when `live` is set.
    @MainActor static func snapshot(to path: String, live: Bool) -> Bool {
        let model = live ? DashboardModel() : .demo()
        // A throwaway store, so a snapshot neither reads nor changes the user's layout.
        let store = UserDefaults(suiteName: "yanbox-snapshot")!
        store.removePersistentDomain(forName: "yanbox-snapshot")
        let settings = AppSettings(store: store)
        settings.autoHideBar = CommandLine.arguments.contains("--auto-hide")
        if CommandLine.arguments.contains("--bars") { settings.toggleLimitStyle(for: CardID(.limits)) }
        if CommandLine.arguments.contains("--split") {
            for base in [CardID(.limits), CardID(.claude)] {
                settings.setFilter(.codex, for: base)
                if let copy = settings.duplicate(base) {
                    settings.setFilter(.claude, for: copy)
                    if base.kind == .limits { settings.toggleLimitStyle(for: copy) }
                }
            }
        }
        if CommandLine.arguments.contains("--nested"),
           let inner = settings.group(CardID(.memory), with: CardID(.disk)),
           let group = settings.group(CardID(.cpu), with: inner) {
            settings.setAppearance(CardAppearance(name: "System", symbol: "desktopcomputer"), for: group)
            settings.setAppearance(CardAppearance(name: "Storage & RAM"), for: inner)
            if CommandLine.arguments.contains("--slider") {
                settings.setSlider(true, for: inner)
                settings.setSlider(true, for: group)
                settings.selectSlide(inner, in: group)
            }
            settings.setWidth(2, of: group)
            settings.toggleTall(group)
        }
        if CommandLine.arguments.contains("--edit") {
            settings.isEditing = true
            settings.setShown(CardID(.disk), false)
            settings.setWidth(2, of: CardID(.claude))
            settings.selected = CardID(.claude)
        }
        if live {
            model.start(settings: settings)
            RunLoop.main.run(until: Date().addingTimeInterval(9))
        }
        let small = CommandLine.arguments.contains("--compact")
        let view = DashboardView(model: model, settings: settings)
            .frame(width: small ? 1200 : 1512, height: small ? 750 : 944)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: URL(fileURLWithPath: path))) != nil
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let windowed: Bool
    private let settings = AppSettings()
    private let model = DashboardModel()
    private var status: NSStatusItem!
    private var panel: NSPanel?

    init(windowed: Bool) { self.windowed = windowed }

    func applicationDidFinishLaunching(_ note: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "rectangle.grid.2x2", accessibilityDescription: "Yanbox")
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        settings.onLevelChange = { [weak self] in self?.refresh() }
        model.onClaudeDemand = { active in
            let flag = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Caches/io.github.yanbox.Yanbox-claude.pid")
            if active {
                let pid = String(ProcessInfo.processInfo.processIdentifier) + "\n"
                try? Data(pid.utf8).write(to: flag, options: .atomic)
            } else {
                try? FileManager.default.removeItem(at: flag)
            }
        }
        model.githubEnabled = UserDefaults.standard.bool(forKey: "githubEnabled")
        refresh()
    }

    func applicationWillTerminate(_ notification: Notification) { model.stop() }

    // MARK: Panel

    @objc private func refresh() {
        if windowed {
            if panel == nil { show(frame: NSRect(x: 0, y: 0, width: 1200, height: 750), style: [.titled, .resizable, .nonactivatingPanel]) }
            return
        }
        let screens = NSScreen.screens
        let picked = DisplayPicker.pick(from: screens.map(\.info), preferredID: settings.displayID,
                                        onlyWithSecondDisplay: settings.onlyWithSecondDisplay)
        guard let screen = screens.first(where: { $0.info.id == picked?.id }), picked != nil else {
            panel?.orderOut(nil)
            panel = nil
            model.stop()
            return
        }
        // visibleFrame keeps the cards clear of the menu bar, the notch and the Dock.
        let frame = settings.alwaysOnTop ? screen.frameBelowNotch : screen.visibleFrame
        show(frame: frame, style: [.borderless, .nonactivatingPanel])
    }

    private func show(frame: NSRect, style: NSWindow.StyleMask) {
        let p = panel ?? NSPanel(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
        if panel == nil {
            p.title = "Yanbox"
            p.isReleasedWhenClosed = false
            p.hidesOnDeactivate = false
            p.backgroundColor = .black
            let host = PanelHostingView(rootView: DashboardView(model: model, settings: settings))
            host.sizingOptions = []
            p.contentView = host
            panel = p
        }
        if windowed {
            p.setContentSize(frame.size)
            p.center()
        } else {
            p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            p.level = settings.alwaysOnTop ? .statusBar : .normal
            p.setFrame(frame, display: true)
        }
        p.orderFrontRegardless()
        model.start(settings: settings)
    }

    @objc private func toggleGitHub() {
        model.githubEnabled.toggle()
        UserDefaults.standard.set(model.githubEnabled, forKey: "githubEnabled")
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if panel == nil {
            let why = settings.displayID == nil
                ? L("Panel hidden: needs the MacBook display and a second one", "Panel gizli: MacBook ekranı ve ikinci bir ekran gerekli")
                : L("Panel hidden: the chosen display is not available", "Panel gizli: seçilen ekran kullanılamıyor")
            menu.addItem(withTitle: why, action: nil, keyEquivalent: "")
            menu.addItem(.separator())
        }

        let displays = NSMenu()
        displays.addItem(item(L("Automatic (MacBook display)", "Otomatik (MacBook ekranı)"), #selector(pickDisplay), on: settings.displayID == nil))
        for d in NSScreen.screens.map(\.info) {
            displays.addItem(item(d.name, #selector(pickDisplay), on: settings.displayID == d.id, value: d.id))
        }
        menu.addItem(submenu(L("Display", "Ekran"), displays))

        let cards = NSMenu()
        for c in settings.libraryCards {
            cards.addItem(item(settings.appearance(for: c).title(c), #selector(toggleCard), on: settings.isShown(c), value: c.rawValue))
        }
        menu.addItem(submenu(L("Cards", "Kartlar"), cards))

        menu.addItem(item(L("Sync GitHub via gh", "GitHub’ı gh ile eşitle"), #selector(toggleGitHub), on: model.githubEnabled))
        if panel != nil {
            menu.addItem(item(L("Customize on the panel", "Panelde özelleştir"), #selector(toggleEditing), on: settings.isEditing))
        }

        menu.addItem(.separator())
        menu.addItem(item(L("Only with a second display", "Yalnızca ikinci ekran bağlıyken"), #selector(toggleSecond), on: settings.onlyWithSecondDisplay))
        menu.addItem(item(L("Auto-hide bottom bar", "Alt çubuğu otomatik gizle"), #selector(toggleBar), on: settings.autoHideBar))
        menu.addItem(item(L("Keep above other windows", "Diğer pencerelerin üstünde tut"), #selector(toggleTop), on: settings.alwaysOnTop))
        if Bundle.main.bundleIdentifier != nil {
            menu.addItem(item(L("Open at login", "Oturum açılınca başlat"), #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))
        }
        menu.addItem(.separator())
        let quit = NSMenuItem(title: L("Quit Yanbox", "Yanbox'tan Çık"), action: #selector(NSApplication.terminate), keyEquivalent: "q")
        menu.addItem(quit)
    }

    private func item(_ title: String, _ action: Selector, on: Bool, value: String? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
        i.target = self
        i.state = on ? .on : .off
        i.representedObject = value
        return i
    }

    private func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.submenu = menu
        return i
    }

    @objc private func pickDisplay(_ i: NSMenuItem) { settings.displayID = i.representedObject as? String; refresh() }
    @objc private func toggleEditing() { settings.isEditing.toggle() }
    @objc private func toggleSecond() { settings.onlyWithSecondDisplay.toggle(); refresh() }
    @objc private func toggleBar() { settings.autoHideBar.toggle() }
    @objc private func toggleTop() { settings.alwaysOnTop.toggle() }
    @objc private func toggleCard(_ i: NSMenuItem) {
        guard let id = i.representedObject as? String, let card = CardID(rawValue: id) else { return }
        settings.setShown(card, !settings.isShown(card))
    }
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

/// The panel never takes keyboard focus, so its first click has to act right away.
private final class PanelHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension NSScreen {
    var info: DisplayInfo {
        let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
        // Display numbers change between connections; the UUID does not.
        let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
        let id = uuid.map { CFUUIDCreateString(nil, $0) as String } ?? String(number)
        return DisplayInfo(id: id, name: localizedName, isBuiltin: CGDisplayIsBuiltin(number) != 0)
    }

    var frameBelowNotch: NSRect {
        var f = frame
        f.size.height -= safeAreaInsets.top
        return f
    }
}
