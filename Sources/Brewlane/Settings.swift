import SwiftUI
import AppKit
import BrewlaneCore

@MainActor struct SettingsView: View {
    @ObservedObject var model: Model
    private var section: String { model.settingsSection }
    @State private var recording: ShortcutAction?
    @State private var shortcutError = ""
    @State private var proxy = ""
    @State private var proxyMode = "System"
    @State private var showLogs = false
    @State private var clear = false
    @FocusState private var proxyFocus: Bool
    let sections = [("General","gearshape"),("Appearance","circle.lefthalf.filled"),("Homebrew","shippingbox"),("Shortcuts","keyboard"),("Diagnostics","waveform.path"),("About","info.circle")]
    var body: some View {
        persistedView
            .background(Color.laneBackground)
            .alert("Brewlane",isPresented:errorPresented) {
                Button("OK",role:.cancel) { model.error=nil }
            } message:{ Text(model.error ?? "") }
            .confirmationDialog("Clear all diagnostic logs?",isPresented:$clear) { Button("Clear Logs",role:.destructive){model.clearLogs()} }
            .sheet(isPresented:$showLogs) { logsSheet }
    }

    private var errorPresented: Binding<Bool> {
        Binding(get:{model.settingsOpen && model.error != nil},set:{if !$0 { model.error=nil }})
    }

    private var persistedView: some View {
        basicSettingsView
            .onChange(of:model.interval) { _,_ in model.saveSettings() }
            .onChange(of:model.notifications) { _,_ in model.saveSettings() }
            .onChange(of:model.operationNotificationTimeout) { _,_ in model.saveSettings() }
            .onChange(of:model.greedy) { _,_ in model.saveSettings() }
            .onChange(of:model.logging) { _,_ in model.saveSettings() }
            .onChange(of:model.retention) { _,_ in model.saveSettings() }
    }

    private var basicSettingsView: some View {
        lifecycleView
            .onChange(of:model.appearance) { _,_ in model.saveSettings() }
            .onChange(of:model.menuBar) { _,_ in model.saveSettings() }
            .onChange(of:model.startupPage) { _,_ in model.saveSettings() }
            .onChange(of:model.hideDependencies) { _,_ in model.saveSettings() }
            .onChange(of:model.autoApp) { _,_ in model.saveSettings() }
    }

    private var lifecycleView: some View {
        layout
            .background(Color.laneBackground)
            .font(.system(size:Metrics.font))
            .tint(.primary)
            .buttonStyle(LaneButtonStyle())
            .onAppear { proxy=model.proxy == "System" ? "" : model.proxy; proxyMode=model.proxy == "System" ? "System" : model.proxy.isEmpty ? "Inherited" : "Custom" }
            .onExitCommand { AppController.current?.closeSettings() }
            .onDisappear { AppController.current?.cancelShortcutCapture() }
            .onChange(of:model.settingsSection) { _,_ in AppController.current?.cancelShortcutCapture(); recording=nil }
    }

    private var layout: some View {
        VStack(spacing:0) {
            HStack { Text("Settings").font(.system(size:18,weight:.semibold)); Spacer() }.padding(Metrics.margin)
            Divider()
            HStack(spacing:0) {
                sidebar
                Divider()
                VStack(alignment:.leading,spacing:0) {
                    Text(section).font(.system(size:18,weight:.semibold)).padding(Metrics.margin)
                    Divider()
                    ScrollView { selectedPage.padding(Metrics.margin) }
                        .id(section)
                        .defaultScrollAnchor(.top)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            Divider()
            HStack { Spacer(); Button("OK") { AppController.current?.closeSettings() }.buttonStyle(LaneButtonStyle(fullWidth:true)).frame(width:100) }
                .padding(Metrics.margin)
        }
    }

    private var sidebar: some View {
        VStack(alignment:.leading,spacing:4) {
            ForEach(sections.indices,id:\.self) { index in
                let entry = sections[index]
                LaneNavRow(title:entry.0,symbol:entry.1,selected:section == entry.0) { AppController.current?.cancelShortcutCapture(); recording=nil; model.settingsSection = entry.0 }
            }
            Spacer()
        }.padding(Metrics.margin).frame(width:166).background(Color.laneSidebar)
    }

    @ViewBuilder private var selectedPage: some View {
        switch section {
        case "General": generalPage
        case "Appearance": appearancePage
        case "Homebrew": homebrewPage
        case "Shortcuts": shortcutsPage
        case "About": aboutPage
        default: diagnosticsPage
        }
    }

    private var generalPage: some View {
        VStack(alignment:.leading,spacing:Metrics.margin) {
            generalPreferences
            softwareUpdatePreferences
            packageUpdatePreferences
            notificationPreferences
        }
    }

    private var generalPreferences: some View {
        LaneSection(title:"") {
            LaneToggle(title:"Launch at login",value:Binding<Bool>(get:{model.launchAtLogin},set:{model.setLogin($0)}))
            Divider()
            LaneToggle(title:"Show menu bar icon",value:$model.menuBar)
            Divider()
            setting("Startup page") {
                LaneMenu(title:model.startupPage,width:150,items:Page.allCases.map { p in LaneMenuItem(p.rawValue,selected:model.startupPage == p.rawValue) { model.startupPage = p.rawValue } })
            }
            Divider()
            LaneToggle(title:"Hide dependencies in Installed",value:$model.hideDependencies)
        }
    }

    private var softwareUpdatePreferences: some View {
        LaneSection(title:"Software Update") {
            LaneToggle(title:"Automatically check for updates",value:$model.autoApp)
            Divider()
            // Use natural text heights here rather than the generic 32-point
            // settings row. Add two points to each existing gap, retaining
            // the optical compensation for differing text and button edges.
            VStack(alignment:.leading,spacing:10) {
                VStack(alignment:.leading,spacing:8) {
                    HStack(spacing:Metrics.gap) {
                        Text("Current version")
                        Spacer()
                        Text(Model.version).foregroundStyle(.secondary)
                    }
                    Text(model.appUpdateStatus).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                }.padding(.leading,2)
                Button("Check for Updates") { AppController.current?.requestManualAppUpdate() }
                    .buttonStyle(LaneButtonStyle(horizontalPadding:Metrics.compactHorizontalPadding)).disabled(model.checkingApp)
            }.padding(.top,Metrics.gap)
        }
    }

    private var packageUpdatePreferences: some View {
        LaneSection(title:"Package updates") {
            setting("Check every") {
                LaneMenu(title:model.interval == 0 ? "Manually" : "\(model.interval) hour"+(model.interval == 1 ? "" : "s"),width:150,
                         items:[1,6,12,24,0].map { value in
                    LaneMenuItem(value == 0 ? "Manually" : "\(value) hour"+(value == 1 ? "" : "s"),selected:model.interval == value) { model.interval=value }
                })
            }
            Divider()
            LaneToggle(title:"Package update notifications",value:$model.notifications)
            Divider()
            LaneToggle(title:"Include auto-updating casks",value:$model.greedy)
        }
    }

    private var notificationPreferences: some View {
        LaneSection(title:"Notifications") {
            setting("Operation notification timeout") {
                LaneMenu(title:timeoutTitle(model.operationNotificationTimeout),width:150,
                         items:OperationNoticeCountdown.choices.map { value in
                    LaneMenuItem(timeoutTitle(value),selected:model.operationNotificationTimeout == value) {
                        model.operationNotificationTimeout = value
                    }
                })
            }
        }
    }

    private func timeoutTitle(_ seconds: Int) -> String {
        seconds == 0 ? "Never" : "\(seconds) seconds"
    }

    private var appearancePage: some View {
        VStack(alignment:.leading,spacing:Metrics.margin) {
            LaneSection(title:"") {
                setting("Appearance") { LaneMenu(title:model.appearance,width:150,items:["System","Light","Dark"].map { value in LaneMenuItem(value,selected:model.appearance == value) { model.appearance = value } }) }
            }
        }
    }

    private var homebrewPage: some View {
        let executableFound = !model.path.isEmpty && FileManager.default.isExecutableFile(atPath:model.path)
        let confirmation = executableFound ? "Executable found at this path" : nil
        return VStack(alignment:.leading,spacing:Metrics.margin) {
            LaneSection(title:"Installation") {
                Text("Homebrew executable").padding(.leading,2)
                HStack(spacing:Metrics.gap) {
                    if model.paths.count > 1 {
                        LaneMenu(title:model.path.isEmpty ? "Not found" : model.path,fullWidth:true,confirmation:confirmation,horizontalPadding:Metrics.compactHorizontalPadding,items:model.paths.map { path in
                            LaneMenuItem(path,selected:path == model.path) { model.setPath(path) }
                        }).disabled(model.busy).help(confirmation.map { model.path + "\n" + $0 } ?? model.path)
                    } else {
                        HStack(spacing:Metrics.gap) {
                            Text(model.path.isEmpty ? "Not found" : model.path)
                                .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                                .frame(maxWidth:.infinity,alignment:.leading)
                                .help(model.path)
                            if let confirmation {
                                Image(systemName:"checkmark.circle")
                                    .font(.system(size:13)).foregroundStyle(.secondary)
                                    .help(confirmation).accessibilityLabel(confirmation)
                            }
                        }.padding(.horizontal,Metrics.compactHorizontalPadding).frame(height:Metrics.control)
                            .frame(maxWidth:.infinity,alignment:.leading).modifier(LaneFrame())
                    }
                    Button("Browse") {
                        let p = NSOpenPanel(); p.canChooseDirectories=false; p.canChooseFiles=true
                        if p.runModal() == .OK, let url = p.url { model.setPath(url.path) }
                    }.disabled(model.busy)
                }
            }
            LaneSection(title:"Proxy") {
                setting("Mode") {
                    LaneMenu(title:proxyMode == "Inherited" ? "Inherited environment" : proxyMode,width:180,items:["System","Inherited","Custom"].map { mode in
                        LaneMenuItem(mode == "Inherited" ? "Inherited environment" : mode,selected:proxyMode == mode) { proxyMode = mode }
                    })
                }.onChange(of:proxyMode) { _,mode in
                    if mode == "System" { model.proxy="System"; model.saveSettings() }
                    else if mode == "Inherited" { model.proxy=""; model.saveSettings() }
                    else if proxy.isEmpty { proxy = "http://" }
                }
                if proxyMode == "Custom" {
                    HStack(spacing:Metrics.gap) {
                        LaneField(title:"http://host:port",text:$proxy,focused:$proxyFocus).disabled(proxyMode != "Custom")
                        Button("Apply") {
                            if let u = URLComponents(string:proxy), ["http","https"].contains(u.scheme ?? ""), u.host != nil, u.port != nil, u.user == nil, u.password == nil, u.path.isEmpty, u.query == nil, u.fragment == nil {
                                model.proxy=proxy; model.saveSettings()
                            } else { model.error="Enter an HTTP(S) proxy URL without credentials."; AppController.current?.openMain() }
                        }.disabled(model.busy || proxyMode != "Custom")
                    }
                }
            }
        }
    }

    private var shortcutsPage: some View {
        VStack(alignment:.leading,spacing:Metrics.margin) {
            LaneSection(title:"") {
                ForEach(ShortcutAction.allCases) { action in
                    setting(action.title) {
                        Button(recording == action ? "Press keys…" : model.shortcut(action).title) {
                            shortcutError = ""; recording = action
                            AppController.current?.captureShortcut { value in
                                recording = nil
                                if let value { shortcutError = model.setShortcut(action,value) ?? "" }
                            }
                        }.buttonStyle(LaneButtonStyle(fullWidth:true)).frame(width:110)
                        LaneIcon(symbol:"arrow.counterclockwise",help:"Reset "+action.title) { AppController.current?.cancelShortcutCapture(); recording=nil; shortcutError = model.setShortcut(action,action.standard) ?? "" }
                    }
                    if action != .quit { Divider() }
                }
            }
            if !shortcutError.isEmpty { Text(shortcutError).foregroundStyle(.red) }
            HStack { Spacer(); Button("Reset to Defaults") { AppController.current?.cancelShortcutCapture(); recording=nil; model.resetShortcuts(); shortcutError="" } }
        }
    }

    private var aboutPage: some View {
        VStack(alignment:.leading,spacing:Metrics.margin) {
            AboutView().frame(maxWidth:.infinity)
        }
    }

    private var diagnosticsPage: some View {
        VStack(alignment:.leading,spacing:Metrics.margin) {
            LaneSection(title:"Logging") {
                LaneToggle(title:"Diagnostic logging",value:$model.logging)
                Divider()
                setting("Keep logs for") {
                    LaneMenu(title:"\(model.retention) "+(model.retention == 1 ? "day" : "days"),width:150,
                             items:[1,3,7,14,30].map { value in
                        LaneMenuItem("\(value) "+(value == 1 ? "day" : "days"),selected:model.retention == value) { model.retention=value }
                    })
                }
            }
            LaneSection(title:"Diagnostics") {
                HStack(spacing:Metrics.gap) {
                    Button("View Logs") { showLogs=true }
                    Button("Copy Logs") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(model.logText(),forType:.string) }
                }.buttonStyle(LaneButtonStyle(fullWidth:true))
                HStack(spacing:Metrics.gap) {
                    Button("Export Report") {
                        let p = NSSavePanel(); p.nameFieldStringValue="Brewlane-Diagnostics.txt"
                        if p.runModal() == .OK, let url = p.url {
                            do { try ("Brewlane "+Model.version+"\n"+ProcessInfo.processInfo.operatingSystemVersionString+"\n"+model.logText()).write(to:url,atomically:true,encoding:.utf8) }
                            catch { model.error=error.localizedDescription; AppController.current?.openMain() }
                        }
                    }
                    Button("Clear Logs") { clear=true }
                }.buttonStyle(LaneButtonStyle(fullWidth:true))
            }
        }
    }

    private var logsSheet: some View {
        VStack(alignment:.leading) {
            Text("Diagnostics").font(.title2.bold())
            ScrollView { Text(model.logText()).font(.system(.caption,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }
            HStack { Spacer(); Button("Copy Logs") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(model.logText(),forType:.string) }; Button("Done") { showLogs=false } }
        }.padding(Metrics.margin).frame(width:520,height:350).buttonStyle(LaneButtonStyle())
    }

    func setting<Content:View>(_ title:String,@ViewBuilder content:() -> Content) -> some View {
        HStack(spacing:Metrics.gap) { Text(title); Spacer(); content() }.frame(minHeight:Metrics.row)
    }
}
