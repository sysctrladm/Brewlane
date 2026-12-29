import SwiftUI
import AppKit
import BrewlaneCore

@main @MainActor struct BrewlaneApp: App {
    @StateObject private var model = Model()
    @Environment(\.openWindow) private var openWindow
    var body: some Scene {
        Window("Brewlane", id:"main") {
            MainView(model:model)
                .frame(minWidth:850,minHeight:520)
                .task { await model.start() }
                .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in if !model.path.isEmpty { Task { await model.refresh() } } }
        }
        .defaultSize(width:1060,height:640)
        .commands {
            CommandGroup(replacing:.appInfo) {
                Button("About Brewlane") { openWindow(id:"about") }
                Button("Check for Updates…") { openWindow(id:"main"); Task { await model.checkApp(manual:true) } }
            }
            CommandGroup(replacing:.newItem) {
                Button("Import Brewfile…") { model.bundle(importing:true) }.disabled(model.busy)
                Button("Export Brewfile…") { model.bundle(importing:false) }.disabled(model.busy)
            }
            CommandMenu("Packages") {
                Button("Refresh") { Task { await model.refresh() } }.keyboardShortcut("r")
                Button("Check Package Updates") { model.page = .updates; Task { await model.refresh(updateMetadata:true) } }.disabled(model.busy)
                Divider()
                ForEach(Page.allCases) { page in Button(page.rawValue) { model.page = page } }
            }
            CommandGroup(replacing:.help) { Link("Brewlane Help",destination:URL(string:"https://github.com/sysctrladm/brewlane#readme")!) }
        }
        Settings { SettingsView(model:model).frame(width:590,height:410) }.windowResizability(.contentSize)
        Window("About Brewlane",id:"about") { AboutView().frame(width:340,height:320) }
            .windowResizability(.contentSize)
        MenuBarExtra("Brewlane", systemImage:"shippingbox", isInserted:$model.menuBar) {
            Text("\(model.updates.count) package updates available")
            Button("Open Brewlane") { openWindow(id:"main"); NSApp.activate(ignoringOtherApps:true) }
            Button("Check for Updates") { Task { await model.refresh(updateMetadata:true) } }.disabled(model.busy)
            Button("Review Updates…") { model.page = .updates; openWindow(id:"main"); NSApp.activate(ignoringOtherApps:true) }
            Divider()
            SettingsLink { Text("Settings…") }
            Button("Quit Brewlane") { NSApp.terminate(nil) }
        }
    }
}
struct PackageMark: View {
    @Environment(\.colorScheme) private var scheme
    var size: CGFloat = 80
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius:size*0.22).fill(scheme == .dark ? Color.white : Color(white:0.08))
            Path { p in
                let s = size/128
                func pt(_ x:CGFloat,_ y:CGFloat)->CGPoint { CGPoint(x:x*s,y:y*s) }
                p.move(to:pt(30,44)); p.addLine(to:pt(64,26)); p.addLine(to:pt(98,44)); p.addLine(to:pt(98,83)); p.addLine(to:pt(64,102)); p.addLine(to:pt(30,83)); p.closeSubpath()
                p.move(to:pt(30,44)); p.addLine(to:pt(64,63)); p.addLine(to:pt(98,44))
                p.move(to:pt(64,63)); p.addLine(to:pt(64,102)); p.move(to:pt(47,35)); p.addLine(to:pt(81,54))
            }.stroke(scheme == .dark ? Color.black : Color.white,style:StrokeStyle(lineWidth:size*0.035,lineCap:.round,lineJoin:.round))
        }.frame(width:size,height:size).accessibilityHidden(true)
    }
}
@MainActor struct AboutView: View {
    var body: some View {
        VStack(spacing:12) {
            PackageMark()
            Text("Brewlane").font(.title.bold())
            Text("Version "+Model.version).foregroundStyle(.secondary)
            Text("Your packages. One workspace.")
            Divider().padding(.vertical,5)
            Text("Developed by Mohammad Naeim")
            Text("© 2026 RootPrompt").foregroundStyle(.secondary)
            HStack(spacing:15) {
                Link("Website",destination:URL(string:"https://rootprompt.ir")!)
                Link("GitHub",destination:URL(string:"https://github.com/sysctrladm/brewlane")!)
                Button("Licenses") { let a = NSAlert(); a.messageText = "Licenses"; a.informativeText = "Brewlane uses the native macOS frameworks and no bundled third-party libraries. Homebrew is a separate installation."; a.runModal() }.buttonStyle(.link)
            }.font(.callout)
        }.padding(24)
    }
}
@MainActor struct MainView: View {
    @ObservedObject var model: Model
    @Environment(\.colorScheme) private var scheme
    @State private var selected = Set<String>()
    @State private var filter = "All"
    @State private var search = ""
    @State private var showInspector = true
    @State private var showOutput = false
    @State private var tapName = ""
    @State private var addingTap = false
    @FocusState private var searchFocus: Bool
    var isPackages: Bool { [.installed,.updates,.discover].contains(model.page) }
    var items: [PackageItem] {
        let source = model.page == .discover ? model.catalog : model.page == .updates ? model.updates : model.inventory
        return source.filter { p in
            (filter == "All" || p.kind.label == filter) &&
            (model.page != .installed || !model.hideDependencies || !p.dependency) &&
            (search.isEmpty || (p.name+" "+p.token+" "+p.summary).localizedCaseInsensitiveContains(search))
        }
    }
    var chosen: [PackageItem] { items.filter { selected.contains($0.id) } }
    var body: some View {
        NavigationSplitView {
            VStack(spacing:0) {
            List(selection:Binding<Page?>(get:{model.page},set:{ if let p = $0 { model.page = p } })) {
                Section("Packages") { ForEach([Page.installed,.updates,.discover]) { sidebarRow($0) } }
                Section("Manage") { ForEach([Page.services,.taps,.maintenance,.history]) { sidebarRow($0) } }
            }.listStyle(.sidebar).navigationSplitViewColumnWidth(min:150,ideal:175,max:210)
            VStack { Divider(); SettingsLink { Label("Settings",systemImage:"gearshape") }.buttonStyle(.plain).frame(maxWidth:.infinity,alignment:.leading).padding(12) }
            }
        } detail: {
            VStack(spacing:0) {
                if let release = model.release { notice(release); Divider() }
                if model.path.isEmpty {
                    ContentUnavailableView("Homebrew not found",systemImage:"shippingbox",description:Text("Install Homebrew or select your existing brew executable in Settings."))
                    Link("Homebrew",destination:URL(string:"https://brew.sh")!).padding()
                    SettingsLink { Text("Open Settings") }.padding(.bottom)
                } else if isPackages { packageView }
                else { management }
                Spacer(minLength:0)
                if model.busy || !model.output.isEmpty || model.failedPlan != nil { operationPanel }
                Divider()
                HStack {
                    if model.busy { ProgressView().controlSize(.small) } else { Image(systemName:model.status == "Homebrew ready" ? "checkmark.circle" : "exclamationmark.circle").foregroundStyle(model.status == "Homebrew ready" ? Color.green : Color.orange) }
                    Text(model.status).lineLimit(1); Spacer()
                    if let checked = model.checked { Text("Last checked "+checked.formatted(date:.abbreviated,time:.shortened)) }
                }.font(.caption).foregroundStyle(.secondary).padding(9)
            }
            .navigationTitle(model.page.rawValue)
            .toolbar {
                ToolbarItemGroup(placement:.primaryAction) {
                    if model.paths.count > 1 {
                        Menu { ForEach(model.paths,id:\.self) { path in Button(path) { model.setPath(path) } } } label:{ Image(systemName:"externaldrive") }.help(model.path).disabled(model.busy)
                    }
                    Button { Task { if isPackages { if model.page == .discover { await model.discover(search) } else { await model.refresh(updateMetadata:model.page == .updates) } } else { await model.loadManagement(model.page) } } } label:{ Image(systemName:"arrow.clockwise") }.help("Refresh").disabled(model.busy)
                    if isPackages { Button { showInspector.toggle() } label:{ Image(systemName:"sidebar.right") }.help("Toggle Inspector") }
                }
            }
        }
        .onAppear { model.applyDockIcon(dark:scheme == .dark) }
        .onChange(of:scheme) { _,value in model.applyDockIcon(dark:value == .dark) }
        .onChange(of:model.page) { _,p in
            selected = []; search = ""; filter = "All"
            Task { if p == .discover && model.catalog.isEmpty { await model.discover("") } else { await model.loadManagement(p) } }
        }
        .alert("Brewlane",isPresented:Binding(get:{model.error != nil},set:{ if !$0 { model.error = nil } })) {
            Button("OK",role:.cancel) { model.error = nil }
        } message:{ Text(model.error ?? "") }
        .sheet(item:$model.plan) { p in
            VStack(alignment:.leading,spacing:15) {
                Text(p.title).font(.title2.bold())
                ScrollView { Text(p.message.isEmpty ? "No items reported by Homebrew." : p.message).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }.frame(minHeight:70,maxHeight:260)
                DisclosureGroup("Commands") { Text(p.commands.map { "brew "+$0.joined(separator:" ") }.joined(separator:"\n")).font(.system(.caption,design:.monospaced)).textSelection(.enabled) }
                HStack { Spacer(); Button("Cancel",role:.cancel) { model.plan=nil }.keyboardShortcut(.cancelAction)
                    Button(p.destructive ? "Confirm" : "Continue",role:p.destructive ? .destructive : nil) { model.plan=nil; Task { await model.execute(p) } }.disabled(model.busy)
                }
            }.padding(24).frame(width:500)
        }
        .alert("Add Tap",isPresented:$addingTap) {
            TextField("owner/repository",text:$tapName)
            Button("Cancel",role:.cancel) {}
            Button("Review") {
                if BrewParser.validTap(tapName) { model.plan = Plan(title:"Add Tap",message:"Only add repositories you trust. Their packages can execute code.",commands:[["tap",tapName]]) }
                else { model.error = "Enter a valid owner/repository." }
            }
        }
    }
    func sidebarRow(_ p: Page) -> some View {
        HStack { Label(p.rawValue,systemImage:p.symbol); Spacer(); if p == .updates && !model.updates.isEmpty { Text("\(model.updates.count)").font(.caption).foregroundStyle(.secondary) } }.tag(p)
    }
    func notice(_ r: Release) -> some View {
        HStack(alignment:.center,spacing:12) {
            Image(systemName:"arrow.down.circle").font(.title2)
            VStack(alignment:.leading) { Text("Brewlane \(r.tag_name) is available").fontWeight(.medium); Text("You are currently using version \(Model.version).").font(.caption).foregroundStyle(.secondary) }
            Spacer()
            Link("What's New",destination:URL(string:"https://github.com/sysctrladm/brewlane/releases")!)
            Link("Download Update",destination:URL(string:"https://github.com/sysctrladm/brewlane/releases/latest")!)
            Button { model.release = nil } label:{ Image(systemName:"xmark").font(.caption) }.buttonStyle(.plain).help("Dismiss")
        }.padding(12).background(.quaternary.opacity(0.3))
    }
    var packageView: some View {
        HStack(spacing:0) {
            VStack(spacing:8) {
                HStack {
                    TextField("Search packages",text:$search).textFieldStyle(.roundedBorder).focused($searchFocus).onSubmit { if model.page == .discover { Task { await model.discover(search) } } }
                    Button("Search") { if model.page == .discover { Task { await model.discover(search) } } else { searchFocus=true } }.keyboardShortcut("f",modifiers:.command).disabled(model.busy && model.page == .discover)
                }
                Picker("Type",selection:$filter) { Text("All").tag("All"); Text("Formulae").tag("Formula"); Text("Casks").tag("Cask") }.pickerStyle(.segmented).labelsHidden()
                if model.page == .updates {
                    HStack {
                        Text("\(model.updates.count) updates available").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(chosen.isEmpty ? "Upgrade All" : "Upgrade Selected") { model.propose("upgrade",(chosen.isEmpty ? model.updates : chosen).filter { !$0.pinned }) }.disabled(model.busy || model.updates.filter{ !$0.pinned }.isEmpty)
                    }
                }
                Table(items,selection:$selected) {
                    TableColumn("Package") { p in
                        HStack(spacing:8) {
                            Image(systemName:p.kind == .formula ? "shippingbox" : "app").foregroundStyle(.secondary)
                            VStack(alignment:.leading,spacing:2) { Text(p.name); Text(p.kind.label).font(.caption).foregroundStyle(.secondary) }
                            if p.pinned { Image(systemName:"pin.fill").font(.caption).foregroundStyle(.secondary) }
                            if p.deprecated { Image(systemName:"exclamationmark.triangle").foregroundStyle(.orange) }
                        }.contextMenu { packageActions(p) }
                    }
                    TableColumn("Version") { p in Text(model.page == .updates ? p.installed+" → "+p.available : p.installed.isEmpty ? p.available : p.installed).foregroundStyle(.secondary) }.width(min:75,ideal:130,max:280)
                }
                if items.isEmpty { Text(model.busy ? "Loading…" : "No packages to show").foregroundStyle(.secondary).padding(10) }
            }.padding(12)
            if showInspector {
                Divider()
                VStack(alignment:.leading) {
                    if let p = chosen.first { inspector(p) }
                    else { ContentUnavailableView("Select a package",systemImage:"shippingbox") }
                }.frame(width:245)
            }
        }
    }
    @ViewBuilder func packageActions(_ p: PackageItem) -> some View {
        if p.installed.isEmpty { Button("Install") { model.propose("install",[p]) }.disabled(model.busy) }
        else {
            if p.outdated && !p.pinned { Button("Upgrade") { model.propose("upgrade",[p]) }.disabled(model.busy) }
            Button("Reinstall") { model.propose("reinstall",[p]) }.disabled(model.busy)
            if p.kind == .formula { Button(p.pinned ? "Unpin Version" : "Pin Version") { model.propose(p.pinned ? "unpin" : "pin",[p]) }.disabled(model.busy) }
        }
        Divider()
        Button("Copy Brew Command") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString("brew "+(p.installed.isEmpty ? "install" : "info")+" "+p.kind.flag+" "+p.token,forType:.string) }
        if let url = URL(string:p.homepage), ["https","http"].contains(url.scheme ?? "") { Button("Open Homepage") { NSWorkspace.shared.open(url) } }
        if let location = model.detail[p.id]?.components(separatedBy:"\n").first { Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:location)]) } }
        if !p.installed.isEmpty { Divider(); Button("Uninstall",role:.destructive) { model.propose("uninstall",[p]) }.disabled(model.busy) }
    }
    func inspector(_ p: PackageItem) -> some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                Image(systemName:p.kind == .formula ? "shippingbox" : "app").font(.system(size:36)).foregroundStyle(.secondary)
                Text(p.name).font(.title2.bold()).textSelection(.enabled)
                Text(p.summary.isEmpty ? p.kind.label : p.summary).font(.callout).foregroundStyle(.secondary)
                Divider()
                field("Installed version",p.installed.isEmpty ? "Not installed" : p.installed)
                field("Available version",p.available.isEmpty ? "Not loaded" : p.available)
                field("Source",p.tap.isEmpty ? "Not loaded" : p.tap)
                Button("Load Details") { Task { await model.inspect(p) } }.disabled(model.busy)
                if let d = model.detail[p.id] { field("Location / Size",d) }
                if !p.dependencies.isEmpty { field("Dependencies",p.dependencies.joined(separator:", ")) }
                let dependents = model.inventory.filter { $0.dependencies.contains(p.token) || $0.dependencies.contains(p.name) }
                if !dependents.isEmpty { field("Required by",dependents.map(\.name).joined(separator:", ")) }
                if !p.caveats.isEmpty { field("Caveats",p.caveats) }
                if p.deprecated { Label("Deprecated or disabled",systemImage:"exclamationmark.triangle").foregroundStyle(.orange) }
                if let url = URL(string:p.homepage), ["http","https"].contains(url.scheme ?? "") { Link("Homepage",destination:url) }
                Divider()
                Button(p.installed.isEmpty ? "Install" : p.outdated && !p.pinned ? "Upgrade" : "Reinstall") { model.propose(p.installed.isEmpty ? "install" : p.outdated && !p.pinned ? "upgrade" : "reinstall",[p]) }.frame(maxWidth:.infinity).disabled(model.busy)
                Menu("More Actions") { packageActions(p) }.disabled(model.busy)
                if p.kind == .formula && !p.installed.isEmpty {
                    Button("Security Findings") { Task { await model.report(["vulns","--json",p.token],title:"Security findings") }; showOutput = true }.disabled(model.busy)
                }
                Text("Notes").font(.caption).foregroundStyle(.secondary)
                TextEditor(text:Binding(get:{model.note(p)},set:{model.note(p,$0)})).frame(minHeight:62).border(Color.secondary.opacity(0.2))
            }.padding(14)
        }.id(p.id)
    }
    func field(_ title: String,_ value: String) -> some View { VStack(alignment:.leading,spacing:3) { Text(title).font(.caption).foregroundStyle(.secondary); Text(value).font(.callout).textSelection(.enabled) } }
    @ViewBuilder var management: some View {
        switch model.page {
        case .services:
            List(model.services) { s in
                HStack { Image(systemName:"circle.fill").font(.caption).foregroundStyle(s.status == "started" ? Color.green : Color.secondary); Text(s.name); Spacer(); Text(s.status.capitalized).foregroundStyle(.secondary)
                    ForEach(["start","stop","restart"],id:\.self) { action in Button(action.capitalized) { model.plan = Plan(title:action.capitalized+" "+s.name,message:"Manage the current user's Homebrew service.",commands:[["services",action,s.name]]) }.buttonStyle(.borderless).disabled(model.busy || (action == "start" && s.status == "started")) }
                }
            }
        case .taps:
            VStack { HStack { Text("Additional repositories").foregroundStyle(.secondary); Spacer(); Button("Add Tap") { tapName=""; addingTap=true }.disabled(model.busy) }.padding(12)
                List(model.taps,id:\.self) { tap in HStack { Text(tap); Spacer(); Button("Remove") { model.plan = Plan(title:"Remove Tap",message:tap,commands:[["untap",tap]],destructive:true) }.disabled(model.busy) } }
            }
        case .maintenance:
            Form {
                Section("Storage") {
                    Text(model.storage.isEmpty ? "Refresh to calculate download cache" : model.storage).textSelection(.enabled)
                    Button("Review All Cache and Old Versions") { Task { await model.previewCleanup("cache") } }
                    Button("Review Standard Cleanup") { Task { await model.previewCleanup("cleanup") } }
                    Button("Review Unused Dependencies") { Task { await model.previewCleanup("autoremove") } }
                }
                Section("Diagnostics") {
                    Text("Security scanning covers supported Homebrew formulae only; no findings is not proof of safety.").font(.caption).foregroundStyle(.secondary)
                    Button("Run Homebrew Doctor") { showOutput=true; Task { await model.report(["doctor"],title:"Homebrew Doctor") } }
                    Button("Check Security Findings") { showOutput=true; Task { await model.report(["vulns","--json"],title:"Security findings") } }
                }
            }.formStyle(.grouped).disabled(model.busy)
        case .history:
            List(model.history) { e in HStack { Image(systemName:e.success ? "checkmark.circle" : "exclamationmark.circle").foregroundStyle(e.success ? Color.green : Color.orange); Text(e.title); Spacer(); Text(e.time.formatted()).font(.caption).foregroundStyle(.secondary) } }
        default: EmptyView()
        }
    }
    var operationPanel: some View {
        VStack(alignment:.leading,spacing:8) {
            Divider()
            HStack {
                if !model.queue.isEmpty { Text("\(model.index+1) of \(model.queue.count)"); ProgressView(value:Double(model.index),total:Double(model.queue.count)).frame(maxWidth:100) }
                Button(showOutput ? "Hide Output" : "Show Command Output") { showOutput.toggle() }.buttonStyle(.borderless)
                Spacer()
                if !model.queue.isEmpty { Button(model.cancelQueue ? "Stopping after current" : "Cancel Queue") { model.cancelQueue=true }.disabled(model.cancelQueue) }
                if !model.busy {
                    if let retry = model.failedPlan { Button("Retry") { model.plan=retry } }
                    Button("Dismiss") { model.output=""; model.failedPlan=nil }
                }
            }
            if showOutput { ScrollView { Text(model.output.isEmpty ? "Waiting for Homebrew…" : model.output).font(.system(.caption,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }.frame(height:120)
                Button("Copy Output") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(model.output,forType:.string) }
            }
        }.padding(.horizontal,12).padding(.bottom,8)
    }
}
