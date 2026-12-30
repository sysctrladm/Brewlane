import AppKit
import SwiftUI
import Combine
import Darwin

// AppKit owns the application lifecycle and menus. Observable state is confined
// to the hosting views; no SwiftUI Scene/Commands graph can re-enter at launch.
@main @MainActor enum BrewlaneApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppController()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor final class AppController: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    static var current: AppController? { NSApp.delegate as? AppController }
    private let model = Model()
    private var mainWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var manualUpdateWindow: NSWindow?
    private var shortcutMonitor: Any?
    private var shortcutItems: [ShortcutAction:NSMenuItem] = [:]
    private var statusItem: NSStatusItem?
    private var observers = Set<AnyCancellable>()
    private let smoke = ProcessInfo.processInfo.arguments.contains("--launch-smoke-test")
    private var launched = false
    private var rendered = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.applyAppearance()
        model.applyDockIcon()
        installMenus()
        openMain()
        syncStatusItem()
        model.$menuBar.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.syncStatusItem() }
        }.store(in:&observers)
        model.$appearance.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.model.applyAppearance() }
        }.store(in:&observers)
        model.$shortcuts.sink { [weak self] _ in
            DispatchQueue.main.async { self?.syncShortcuts() }
        }.store(in:&observers)
        model.$updateStatusKnown.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.syncStatusItem() }
        }.store(in:&observers)
        model.$inventory.sink { [weak self] _ in
            DispatchQueue.main.async { self?.syncStatusItem() }
        }.store(in:&observers)
        launched = true
        if smoke {
            // Exercise real main/settings/about hosting views and native menu construction.
            openSettings(); openAbout()
            closeSettings(); openSettings(); openAbout()
            guard let parent = settingsWindow else { exit(1) }
            presentManualAppUpdate(Release(tag_name:"v99.0.0",draft:false,prerelease:false,html_url:"https://github.com/sysctrladm/brewlane/releases"),parent:parent)
            guard let updatePanel = manualUpdateWindow, updatePanel.isVisible, parent.ignoresMouseEvents,
                  abs(updatePanel.frame.width - ManualAppUpdateDialog.width) < 0.5,
                  updatePanel.frame.height >= ManualAppUpdateDialog.minimumHeight else { exit(1) }
            closeManualAppUpdate()
            guard manualUpdateWindow == nil, !parent.ignoresMouseEvents else { exit(1) }
            Task {
                await model.start(verification:true)
                try? await Task.sleep(nanoseconds:5_000_000_000)
                guard rendered, mainWindow?.isVisible == true,
                      settingsWindow?.isVisible == true, model.settingsSection == "About",
                      settingsWindow?.styleMask.contains(.titled) == false,
                      shortcutItems.count == ShortcutAction.allCases.count,
                      NSApp.mainMenu?.items.isEmpty == false,
                      model.path.isEmpty || (model.inventoryLoaded && !model.inventoryFailure) else { exit(1) }
                print("BREWLANE_LAUNCH_OK")
                fflush(stdout)
                NSApp.terminate(nil)
            }
        } else { Task { await model.start() } }
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        guard launched, !smoke, !model.settingsOpen else { return }
        Task { await model.activated() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMain(); return true
    }
    func markRendered() { rendered = true }
    private func window<V: View>(_ title: String, size: NSSize, resizable: Bool, view: V) -> NSWindow {
        let style: NSWindow.StyleMask = resizable ? [.titled,.closable,.miniaturizable,.resizable] : [.titled,.closable]
        let w = NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:style,backing:.buffered,defer:false)
        w.title = title; w.isReleasedWhenClosed = false
        w.backgroundColor = NSColor(name:nil) { a in NSColor(white:a.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? 24.0/255 : 1,alpha:1) }
        w.contentView = NSHostingView(rootView:view)
        w.setContentSize(size)
        w.center()
        return w
    }
    private func show(_ window: NSWindow?) {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    @objc func openMain() {
        if let panel = manualUpdateWindow { show(panel); return }
        if mainWindow == nil {
            let w = window("Brewlane",size:NSSize(width:1060,height:640),resizable:true,view:MainView(model:model).frame(minWidth:850,minHeight:520))
            w.contentMinSize = NSSize(width:850,height:520)
            w.setFrameAutosaveName("BrewlaneMain")
            mainWindow = w
        }
        if settingsWindow?.isVisible == true { show(settingsWindow) } else { show(mainWindow) }
    }
    @objc func openSettings() { presentSettings(section:"General") }
    @objc func openAbout() { presentSettings(section:"About") }
    private func presentSettings(section: String) {
        if let panel = manualUpdateWindow { show(panel); return }
        guard model.plan == nil else { return }
        cancelShortcutCapture()
        model.settingsSection = section
        if let window = settingsWindow, window.isVisible { show(window); return }
        openMain()
        guard let parent = mainWindow else { return }
        let size = NSSize(width:650,height:510)
        let panel = SettingsPanel(contentRect:NSRect(origin:.zero,size:size),styleMask:[.borderless],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.hasShadow = true
        panel.backgroundColor = .clear
        panel.contentView = NSHostingView(rootView:SettingsView(model:model).frame(width:size.width,height:size.height).clipShape(RoundedRectangle(cornerRadius:10)))
        panel.setFrameOrigin(NSPoint(x:parent.frame.midX-size.width/2,y:parent.frame.midY-size.height/2))
        settingsWindow = panel
        model.settingsOpen = true
        parent.addChildWindow(panel,ordered:.above)
        parent.ignoresMouseEvents = true
        show(panel)
    }
    @objc func closeSettings() {
        if let panel = manualUpdateWindow { show(panel); return }
        if let panel = settingsWindow, panel.attachedSheet != nil { return }
        cancelShortcutCapture()
        if let panel = settingsWindow {
            mainWindow?.removeChildWindow(panel); panel.orderOut(nil); settingsWindow = nil
        }
        model.saveSettings()
        model.settingsOpen = false
        mainWindow?.ignoresMouseEvents = false
        show(mainWindow)
    }
    @objc private func closeWindow() {
        if manualUpdateWindow != nil { closeManualAppUpdate(); return }
        if settingsWindow?.isVisible == true { closeSettings() }
        else { mainWindow?.performClose(nil) }
    }
    func captureShortcut(_ completion: @escaping (LaneShortcut?) -> Void) {
        cancelShortcutCapture()
        shortcutMonitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { self.cancelShortcutCapture(); completion(nil); return nil }
            guard let value = LaneShortcut.capture(event) else { NSSound.beep(); return nil }
            self.cancelShortcutCapture(); completion(value); return nil
        }
    }
    func cancelShortcutCapture() {
        if let monitor = shortcutMonitor { NSEvent.removeMonitor(monitor); shortcutMonitor = nil }
    }
    private func syncShortcuts() {
        for (action,item) in shortcutItems {
            let value = model.shortcut(action)
            item.keyEquivalent = value.key; item.keyEquivalentModifierMask = value.flags
        }
    }
    @objc private func refresh() { NotificationCenter.default.post(name:.brewRefresh,object:nil) }
    @objc private func search() { openMain(); NotificationCenter.default.post(name:.brewSearch,object:nil) }
    @objc private func appUpdates() { presentSettings(section:"General"); requestManualAppUpdate() }

    func requestManualAppUpdate() {
        if let panel = manualUpdateWindow { show(panel); return }
        guard !model.checkingApp, let parent = settingsWindow, parent.isVisible else { return }
        Task {
            guard let found = await model.checkApp(manual:true),
                  settingsWindow === parent, parent.isVisible, parent.attachedSheet == nil,
                  manualUpdateWindow == nil else { return }
            presentManualAppUpdate(found,parent:parent)
        }
    }

    private func presentManualAppUpdate(_ release: Release,parent:NSWindow) {
        cancelShortcutCapture()
        let view = ManualAppUpdateDialog(release:release,close:{ [weak self] in
            self?.closeManualAppUpdate()
        },skip:{ [weak self] in
            self?.model.skipAppUpdate(release)
            self?.closeManualAppUpdate()
        })
        let hosting = NSHostingView(rootView:view.fixedSize(horizontal:false,vertical:true)
            .clipShape(RoundedRectangle(cornerRadius:ManualAppUpdateDialog.radius)))
        let height = max(ManualAppUpdateDialog.minimumHeight,ceil(hosting.fittingSize.height))
        let size = NSSize(width:ManualAppUpdateDialog.width,height:height)
        let panel = ManualUpdatePanel(contentRect:NSRect(origin:.zero,size:size),styleMask:[.borderless],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.hasShadow = true
        panel.backgroundColor = .clear
        panel.contentView = hosting
        panel.setContentSize(size)
        panel.setFrameOrigin(NSPoint(x:parent.frame.midX-size.width/2,y:parent.frame.midY-size.height/2))
        manualUpdateWindow = panel
        parent.addChildWindow(panel,ordered:.above)
        parent.ignoresMouseEvents = true
        show(panel)
    }

    func closeManualAppUpdate() {
        guard let panel = manualUpdateWindow else { return }
        settingsWindow?.removeChildWindow(panel)
        panel.orderOut(nil)
        manualUpdateWindow = nil
        settingsWindow?.ignoresMouseEvents = false
        if let parent = settingsWindow, parent.isVisible { show(parent) }
    }
    @objc private func packageUpdates() { model.page = .updates; openMain(); Task { await model.refresh(updateMetadata:true) } }
    @objc private func reviewUpdates() { model.page = .updates; openMain() }
    @objc private func page(_ sender: NSMenuItem) { if let p = Page(rawValue:sender.title) { model.page = p; openMain() } }
    @objc private func importFile() { openMain(); model.bundle(importing:true) }
    @objc private func exportFile() { openMain(); model.bundle(importing:false) }
    @objc private func help() { NSWorkspace.shared.open(URL(string:"https://github.com/sysctrladm/brewlane#readme")!) }
    private func item(_ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title:title,action:action,keyEquivalent:key); i.target = self; return i
    }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let action = menuItem.action else { return true }
        if action == #selector(appUpdates) { return !model.checkingApp && model.plan == nil }
        if settingsWindow?.isVisible == true && [#selector(refresh),#selector(search),#selector(packageUpdates),#selector(reviewUpdates),#selector(importFile),#selector(exportFile),#selector(page(_:))].contains(action) { return false }
        return ![ #selector(refresh), #selector(packageUpdates), #selector(importFile), #selector(exportFile) ].contains(action) || (!model.busy && model.plan == nil && !model.path.isEmpty)
    }
    private func installMenus() {
        let bar = NSMenu()
        func add(_ title:String, _ entries:[NSMenuItem]) -> NSMenu {
            let top = NSMenuItem(); let menu = NSMenu(title:title)
            for e in entries { menu.addItem(e) }; top.submenu = menu; bar.addItem(top); return menu
        }
        func standard(_ title:String, _ action:Selector, _ key:String = "") -> NSMenuItem {
            NSMenuItem(title:title,action:action,keyEquivalent:key)
        }
        func shortcutItem(_ shortcut: ShortcutAction,_ i:NSMenuItem) -> NSMenuItem {
            shortcutItems[shortcut] = i; return i
        }
        _ = add("Brewlane",[item("About Brewlane",#selector(openAbout)),item("Check for Updates…",#selector(appUpdates)),.separator(),shortcutItem(.settings,item("Settings…",#selector(openSettings),",")),.separator(),standard("Hide Brewlane",#selector(NSApplication.hide(_:)),"h"),shortcutItem(.quit,standard("Quit Brewlane",#selector(NSApplication.terminate(_:)),"q"))])
        _ = add("File",[item("Import Brewfile…",#selector(importFile)),item("Export Brewfile…",#selector(exportFile)),.separator(),shortcutItem(.close,item("Close Window",#selector(closeWindow),"w"))])
        _ = add("Edit",[standard("Undo",NSSelectorFromString("undo:"),"z"),standard("Redo",NSSelectorFromString("redo:"),"Z"),.separator(),standard("Cut",#selector(NSText.cut(_:)),"x"),standard("Copy",#selector(NSText.copy(_:)),"c"),standard("Paste",#selector(NSText.paste(_:)),"v"),standard("Select All",#selector(NSText.selectAll(_:)),"a"),shortcutItem(.search,item("Search Packages",#selector(search),"f"))])
        _ = add("Packages",[shortcutItem(.refresh,item("Refresh",#selector(refresh),"r")),item("Check Package Updates",#selector(packageUpdates)),.separator()] + Page.allCases.map { item($0.rawValue,#selector(page(_:))) })
        NSApp.windowsMenu = add("Window",[item("Open Brewlane",#selector(openMain)),standard("Minimize",#selector(NSWindow.performMiniaturize(_:)),"m")])
        NSApp.helpMenu = add("Help",[item("Brewlane Help",#selector(help))])
        NSApp.mainMenu = bar
        syncShortcuts()
    }
    private func syncStatusItem() {
        guard model.menuBar else {
            if let old = statusItem { NSStatusBar.system.removeStatusItem(old); statusItem = nil }
            return
        }
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
            let image = NSImage(systemSymbolName:"shippingbox",accessibilityDescription:"Brewlane")
            image?.isTemplate = true
            statusItem?.button?.image = image
        }
        let menu = NSMenu()
        let summary = NSMenuItem(title:model.updateStatusKnown ? "\(model.updates.count) package updates available" : "Update status not verified",action:nil,keyEquivalent:"")
        menu.addItem(summary)
        for i in [item("Open Brewlane",#selector(openMain)),item("Check for Updates",#selector(packageUpdates)),item("Review Updates…",#selector(reviewUpdates)),.separator(),item("Settings…",#selector(openSettings)),NSMenuItem(title:"Quit Brewlane",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"")] { menu.addItem(i) }
        statusItem?.menu = menu
    }
}
private final class SettingsPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { AppController.current?.closeSettings() }
}
private final class ManualUpdatePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { AppController.current?.closeManualAppUpdate() }
}
extension Notification.Name {
    static let brewRefresh = Notification.Name("BrewlaneRefresh")
    static let brewSearch = Notification.Name("BrewlaneSearch")
}
