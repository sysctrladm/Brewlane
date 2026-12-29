import SwiftUI
import AppKit
import BrewlaneCore

@MainActor struct SettingsView: View {
    @ObservedObject var model: Model
    @State private var section = "General"
    @State private var proxy = ""
    @State private var proxyMode = "System"
    @State private var showLogs = false
    @State private var clear = false
    let sections = [("General","gearshape"),("Appearance","circle.lefthalf.filled"),("Updates","arrow.down.circle"),("Homebrew","shippingbox"),("Shortcuts","keyboard"),("Diagnostics","waveform.path")]
    var body: some View {
        HStack(spacing:0) {
            List(selection:Binding<String?>(get:{section},set:{if let value = $0 { section=value }})) { ForEach(sections.map { $0.0 },id:\.self) { name in Label(name,systemImage:sections.first { $0.0 == name }?.1 ?? "gearshape").tag(name) } }
                .listStyle(.sidebar).frame(width:158)
            Divider()
            VStack(alignment:.leading,spacing:8) {
                Text(section).font(.title2.bold()).padding([.top,.leading],18)
                Form {
                    switch section {
                    case "General":
                        Section {
                            Toggle("Launch at login",isOn:Binding(get:{model.launchAtLogin},set:{model.setLogin($0)}))
                            Toggle("Show menu bar icon",isOn:$model.menuBar)
                            Picker("Startup page",selection:$model.startupPage) { ForEach(Page.allCases) { p in Text(p.rawValue).tag(p.rawValue) } }
                            Toggle("Hide dependencies in Installed",isOn:$model.hideDependencies)
                        }
                    case "Appearance":
                        Picker("Appearance",selection:$model.appearance) { ForEach(["System","Light","Dark"],id:\.self) { Text($0) } }
                    case "Updates":
                        Section("Application updates") {
                            Toggle("Automatically check for updates",isOn:$model.autoApp)
                            LabeledContent("Current version",value:Model.version)
                            Button("Check for Updates") { Task { await model.checkApp(manual:true) } }
                        }
                        Section("Package updates") {
                            Picker("Check every",selection:$model.interval) { Text("1 hour").tag(1); Text("6 hours").tag(6); Text("12 hours").tag(12); Text("24 hours").tag(24); Text("Manually").tag(0) }
                            Toggle("Package update notifications",isOn:$model.notifications)
                            Toggle("Include auto-updating casks",isOn:$model.greedy)
                        }
                    case "Homebrew":
                        Section("Installation") {
                            LabeledContent("Executable") { Text(model.path.isEmpty ? "Not found" : model.path).textSelection(.enabled).lineLimit(2) }
                            Button("Choose Homebrew…") {
                                let p = NSOpenPanel(); p.canChooseDirectories=false; p.canChooseFiles=true
                                if p.runModal() == .OK, let url = p.url { model.setPath(url.path) }
                            }.disabled(model.busy)
                            ForEach(model.paths,id:\.self) { path in Button(path) { model.setPath(path) }.disabled(model.busy || path == model.path) }
                        }
                        Section("Proxy") {
                            Picker("Mode",selection:$proxyMode) { Text("System").tag("System"); Text("Inherited environment").tag("Inherited"); Text("Custom").tag("Custom") }.onChange(of:proxyMode) { _,mode in
                                if mode == "System" { model.proxy="System"; model.saveSettings() }
                                else if mode == "Inherited" { model.proxy=""; model.saveSettings() }
                                else if proxy.isEmpty { proxy = "http://" }
                            }
                            HStack { TextField("http://host:port",text:$proxy); Button("Apply") {
                                if let u = URLComponents(string:proxy), ["http","https"].contains(u.scheme ?? ""), u.host != nil, u.port != nil, u.user == nil, u.password == nil, u.path.isEmpty, u.query == nil, u.fragment == nil {
                                    model.proxy=proxy; model.saveSettings()
                                } else { model.error="Enter an HTTP(S) proxy URL without credentials." }
                            }.disabled(model.busy || proxyMode != "Custom") }
                            Text("Static system proxy or custom HTTP(S) proxy. Credentials and PAC are not supported.").font(.caption).foregroundStyle(.secondary)
                        }
                    case "Shortcuts":
                        LabeledContent("Search packages",value:"⌘ F")
                        LabeledContent("Refresh",value:"⌘ R")
                        LabeledContent("Settings",value:"⌘ ,")
                        LabeledContent("Close window",value:"⌘ W")
                        LabeledContent("Quit",value:"⌘ Q")
                    default:
                        Toggle("Diagnostic logging",isOn:$model.logging)
                        Picker("Keep logs for",selection:$model.retention) { ForEach([1,3,7,14,30],id:\.self) { Text("\($0) days").tag($0) } }
                        Button("View Logs") { showLogs=true }
                        Button("Copy Logs") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(model.logText(),forType:.string) }
                        Button("Export Report") {
                            let p = NSSavePanel(); p.nameFieldStringValue="Brewlane-Diagnostics.txt"
                            if p.runModal() == .OK, let url = p.url {
                                do { try ("Brewlane "+Model.version+"\n"+ProcessInfo.processInfo.operatingSystemVersionString+"\n"+model.logText()).write(to:url,atomically:true,encoding:.utf8) }
                                catch { model.error=error.localizedDescription }
                            }
                        }
                        Button("Clear Logs",role:.destructive) { clear=true }
                    }
                }.formStyle(.grouped)
            }
        }
        .onAppear { section="General"; proxy=model.proxy == "System" ? "" : model.proxy; proxyMode=model.proxy == "System" ? "System" : model.proxy.isEmpty ? "Inherited" : "Custom" }
        .onChange(of:model.appearance) { _,_ in model.saveSettings() }
        .onChange(of:model.menuBar) { _,_ in model.saveSettings() }
        .onChange(of:model.startupPage) { _,_ in model.saveSettings() }
        .onChange(of:model.hideDependencies) { _,_ in model.saveSettings() }
        .onChange(of:model.autoApp) { _,_ in model.saveSettings() }
        .onChange(of:model.interval) { _,_ in model.saveSettings() }
        .onChange(of:model.notifications) { _,_ in model.saveSettings() }
        .onChange(of:model.greedy) { _,_ in model.saveSettings() }
        .onChange(of:model.logging) { _,_ in model.saveSettings() }
        .onChange(of:model.retention) { _,_ in model.saveSettings() }
        .confirmationDialog("Clear all diagnostic logs?",isPresented:$clear) { Button("Clear Logs",role:.destructive){model.clearLogs()} }
        .sheet(isPresented:$showLogs) {
            VStack(alignment:.leading) {
                Text("Diagnostics").font(.title2.bold())
                ScrollView { Text(model.logText()).font(.system(.caption,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }
                HStack { Spacer(); Button("Copy Logs") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(model.logText(),forType:.string) }; Button("Done") { showLogs=false } }
            }.padding(20).frame(width:520,height:350)
        }
    }
}
