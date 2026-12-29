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
    private var aboutWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var observers = Set<AnyCancellable>()
    private var iconDark: Bool?
    private let smoke = ProcessInfo.processInfo.arguments.contains("--launch-smoke-test")
    private var launched = false
    private var rendered = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.applyAppearance()
        installMenus()
        openMain()
        syncStatusItem()
        model.$menuBar.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.syncStatusItem() }
        }.store(in:&observers)
        model.$appearance.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.model.applyAppearance(); self?.syncIcon() }
        }.store(in:&observers)
        model.$inventory.sink { [weak self] _ in
            DispatchQueue.main.async { self?.syncStatusItem() }
        }.store(in:&observers)
        launched = true
        if smoke {
            // Exercise real main/settings/about hosting views and native menu construction.
            openSettings(); openAbout(); openMain()
            Task {
                await model.start(verification:true)
                try? await Task.sleep(nanoseconds:5_000_000_000)
                guard rendered, mainWindow?.isVisible == true,
                      settingsWindow?.isVisible == true, aboutWindow?.isVisible == true,
                      NSApp.mainMenu?.items.isEmpty == false,
                      model.path.isEmpty || (model.inventoryLoaded && !model.inventoryFailure) else { exit(1) }
                print("BREWLANE_LAUNCH_OK")
                fflush(stdout)
                NSApp.terminate(nil)
            }
        } else { Task { await model.start() } }
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        guard launched, !smoke else { return }
        syncIcon()
        Task { await model.activated() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openMain(); return true
    }
    func markRendered() { rendered = true }
    func syncIcon(dark: Bool? = nil) {
        let value = dark ?? (NSApp.effectiveAppearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua)
        guard iconDark != value else { return }
        iconDark = value
        model.applyDockIcon(dark:value)
    }
    private func window<V: View>(_ title: String, size: NSSize, resizable: Bool, view: V) -> NSWindow {
        let style: NSWindow.StyleMask = resizable ? [.titled,.closable,.miniaturizable,.resizable] : [.titled,.closable]
        let w = NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:style,backing:.buffered,defer:false)
        w.title = title; w.isReleasedWhenClosed = false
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
        if mainWindow == nil {
            let w = window("Brewlane",size:NSSize(width:1060,height:640),resizable:true,view:MainView(model:model).frame(minWidth:850,minHeight:520))
            w.contentMinSize = NSSize(width:850,height:520)
            w.setFrameAutosaveName("BrewlaneMain")
            mainWindow = w
        }
        show(mainWindow)
    }
    @objc func openSettings() {
        if settingsWindow == nil || settingsWindow?.isVisible == false {
            settingsWindow = window("Brewlane Settings",size:NSSize(width:630,height:450),resizable:false,view:SettingsView(model:model).frame(width:630,height:450))
        }
        show(settingsWindow)
    }
    @objc func openAbout() {
        if aboutWindow == nil {
            aboutWindow = window("About Brewlane",size:NSSize(width:340,height:320),resizable:false,view:AboutView().frame(width:340,height:320))
        }
        show(aboutWindow)
    }
    @objc private func refresh() { NotificationCenter.default.post(name:.brewRefresh,object:nil) }
    @objc private func search() { openMain(); NotificationCenter.default.post(name:.brewSearch,object:nil) }
    @objc private func appUpdates() { openMain(); Task { await model.checkApp(manual:true) } }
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
        _ = add("Brewlane",[item("About Brewlane",#selector(openAbout)),item("Check for Updates…",#selector(appUpdates)),.separator(),item("Settings…",#selector(openSettings),","),.separator(),standard("Hide Brewlane",#selector(NSApplication.hide(_:)),"h"),standard("Quit Brewlane",#selector(NSApplication.terminate(_:)),"q")])
        _ = add("File",[item("Import Brewfile…",#selector(importFile)),item("Export Brewfile…",#selector(exportFile)),.separator(),standard("Close Window",#selector(NSWindow.performClose(_:)),"w")])
        _ = add("Edit",[standard("Undo",NSSelectorFromString("undo:"),"z"),standard("Redo",NSSelectorFromString("redo:"),"Z"),.separator(),standard("Cut",#selector(NSText.cut(_:)),"x"),standard("Copy",#selector(NSText.copy(_:)),"c"),standard("Paste",#selector(NSText.paste(_:)),"v"),standard("Select All",#selector(NSText.selectAll(_:)),"a"),item("Search Packages",#selector(search),"f")])
        _ = add("Packages",[item("Refresh",#selector(refresh),"r"),item("Check Package Updates",#selector(packageUpdates)),.separator()] + Page.allCases.map { item($0.rawValue,#selector(page(_:))) })
        NSApp.windowsMenu = add("Window",[item("Open Brewlane",#selector(openMain)),standard("Minimize",#selector(NSWindow.performMiniaturize(_:)),"m")])
        NSApp.helpMenu = add("Help",[item("Brewlane Help",#selector(help))])
        NSApp.mainMenu = bar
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
        let summary = NSMenuItem(title:"\(model.updates.count) package updates available",action:nil,keyEquivalent:"")
        menu.addItem(summary)
        for i in [item("Open Brewlane",#selector(openMain)),item("Check for Updates",#selector(packageUpdates)),item("Review Updates…",#selector(reviewUpdates)),.separator(),item("Settings…",#selector(openSettings)),NSMenuItem(title:"Quit Brewlane",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"")] { menu.addItem(i) }
        statusItem?.menu = menu
    }
}
extension Notification.Name {
    static let brewRefresh = Notification.Name("BrewlaneRefresh")
    static let brewSearch = Notification.Name("BrewlaneSearch")
}
