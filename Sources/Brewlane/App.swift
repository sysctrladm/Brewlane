import SwiftUI
import AppKit
import BrewlaneCore

struct PackageMark: View {
    @Environment(\.colorScheme) private var scheme
    var size: CGFloat = 80
    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource:scheme == .dark ? "IconDark" : "IconLight",withExtension:"png"),
               let image = NSImage(contentsOf:url) {
                Image(nsImage:image).resizable().interpolation(.high).aspectRatio(contentMode:.fit)
            } else { Image(systemName:"shippingbox").resizable().scaledToFit().padding(12) }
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
            HStack(spacing:Metrics.gap) {
                Button("Website") { NSWorkspace.shared.open(URL(string:"https://rootprompt.ir")!) }
                Button("GitHub") { NSWorkspace.shared.open(URL(string:"https://github.com/sysctrladm/brewlane")!) }
                Button("Licenses") { let a = NSAlert(); a.messageText = "Licenses"; a.informativeText = "Brewlane uses the native macOS frameworks and no bundled third-party libraries. Homebrew is a separate installation."; a.runModal() }
            }.font(.callout)
        }.padding(Metrics.margin).font(.system(size:Metrics.font)).buttonStyle(LaneButtonStyle()).tint(.primary)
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
    @State private var anchor: String?
    @FocusState private var tapFocus: Bool
    @FocusState private var searchFocus: Bool
    @FocusState private var listFocus: Bool
    var isPackages: Bool { [.installed,.updates,.discover].contains(model.page) }
    var items: [PackageItem] {
        let source = model.page == .discover ? model.catalog : model.page == .updates ? model.updates : model.inventory
        return source.filter { p in
            (filter == "All" || p.kind.label == filter) &&
            (model.page != .installed || !model.hideDependencies || !p.dependency) &&
            (model.page == .discover && model.catalogQuery == search.trimmingCharacters(in:.whitespacesAndNewlines) || search.isEmpty || (p.name+" "+p.token+" "+p.summary).localizedCaseInsensitiveContains(search))
        }
    }
    var chosen: [PackageItem] { items.filter { selected.contains($0.id) } }
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:4) {
                Text("Packages").font(.system(size:11,weight:.semibold)).foregroundStyle(.secondary).padding(.horizontal,8)
                ForEach([Page.installed,.updates,.discover]) { sidebarRow($0) }
                Text("Manage").font(.system(size:11,weight:.semibold)).foregroundStyle(.secondary).padding(.horizontal,8).padding(.top,12)
                ForEach([Page.services,.taps,.maintenance,.history]) { sidebarRow($0) }
                Spacer()
                Divider()
                LaneNavRow(title:"Settings",symbol:"gearshape",selected:false) { AppController.current?.openSettings() }
            }.padding(Metrics.margin).frame(width:180).background(Color.laneSurface)
            Divider()
            VStack(spacing:0) {
                HStack(spacing:Metrics.gap) {
                    Text(model.page.rawValue).font(.system(size:18,weight:.semibold))
                    Spacer()
                    if model.paths.count > 1 {
                        LaneMenu(title:"Homebrew") { ForEach(model.paths,id:\.self) { path in Button(path) { model.setPath(path) } } }.help(model.path).disabled(model.busy)
                    }
                    LaneIcon(symbol:"arrow.clockwise",help:"Refresh",action:refresh).disabled(model.busy || model.path.isEmpty)
                    if isPackages { LaneIcon(symbol:"sidebar.right",help:"Toggle Inspector") { showInspector.toggle() } }
                }.padding(Metrics.margin)
                Divider()
                if let release = model.release { notice(release); Divider() }
                if model.path.isEmpty {
                    VStack(spacing:Metrics.gap) {
                        LaneEmpty(title:"Homebrew not found",subtitle:"Install Homebrew or choose your existing brew executable in Settings.")
                        HStack {
                            Button("Homebrew") { NSWorkspace.shared.open(URL(string:"https://brew.sh")!) }
                            Button("Open Settings") { AppController.current?.openSettings() }
                        }
                    }.padding(Metrics.margin)
                } else if isPackages { packageView }
                else { management.frame(maxWidth:.infinity,maxHeight:.infinity) }
                if model.busy || !model.output.isEmpty || model.failedPlan != nil { operationPanel }
                Divider()
                HStack(spacing:Metrics.gap) {
                    if model.busy { ProgressView().controlSize(.small) }
                    else { Image(systemName:model.inventoryFailure ? "exclamationmark.circle" : "checkmark.circle").foregroundStyle(.secondary) }
                    Text(model.status).lineLimit(1); Spacer()
                    if let checked = model.checked { Text("Last checked "+checked.formatted(date:.abbreviated,time:.shortened)) }
                }.font(.system(size:11)).foregroundStyle(.secondary).padding(.horizontal,Metrics.margin).frame(height:Metrics.row)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }
        .font(.system(size:Metrics.font)).tint(.primary).buttonStyle(LaneButtonStyle())
        .onAppear {
            AppController.current?.markRendered()
            DispatchQueue.main.async { AppController.current?.syncIcon(dark:scheme == .dark) }
        }
        .onChange(of:scheme) { _,value in DispatchQueue.main.async { AppController.current?.syncIcon(dark:value == .dark) } }
        .onReceive(NotificationCenter.default.publisher(for:.brewRefresh)) { _ in refresh() }
        .onReceive(NotificationCenter.default.publisher(for:.brewSearch)) { _ in if !isPackages { model.page = .installed }; searchFocus = true }
        .onChange(of:model.page) { _,p in
            selected = []; anchor = nil; search = ""; filter = "All"
            Task { if p == .discover { await model.discover("") } else { await model.loadManagement(p) } }
        }
        .onChange(of:items.map(\.id)) { _,ids in selected.formIntersection(ids) }
        .task(id:search) {
            guard model.page == .discover else { return }
            do { try await Task.sleep(nanoseconds:350_000_000) } catch { return }
            guard !Task.isCancelled, model.page == .discover, model.catalogQuery != search.trimmingCharacters(in:.whitespacesAndNewlines) else { return }
            await model.discover(search)
        }
        .alert("Brewlane",isPresented:Binding(get:{model.error != nil},set:{ if !$0 { model.error = nil } })) {
            Button("OK",role:.cancel) { model.error = nil }
        } message:{ Text(model.error ?? "") }
        .sheet(item:$model.plan) { p in
            VStack(alignment:.leading,spacing:Metrics.margin) {
                Text(p.title).font(.title2.bold())
                ScrollView { Text(p.message.isEmpty ? "No items reported by Homebrew." : p.message).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }.frame(minHeight:70,maxHeight:260)
                DisclosureGroup("Commands") { Text(p.commands.map { "brew "+$0.joined(separator:" ") }.joined(separator:"\n")).font(.system(.caption,design:.monospaced)).textSelection(.enabled) }
                HStack { Spacer(); Button("Cancel",role:.cancel) { model.plan=nil }.keyboardShortcut(.cancelAction)
                    Button(p.destructive ? "Confirm" : "Continue",role:p.destructive ? .destructive : nil) { model.plan=nil; Task { await model.execute(p) } }.disabled(model.busy)
                }
            }.padding(Metrics.margin).frame(width:500).buttonStyle(LaneButtonStyle())
        }
        .sheet(isPresented:$addingTap) {
            VStack(alignment:.leading,spacing:Metrics.margin) {
                Text("Add Tap").font(.headline)
                LaneField(title:"owner/repository",text:$tapName,focused:$tapFocus)
                HStack { Spacer(); Button("Cancel") { addingTap = false }; Button("Review") {
                    if BrewParser.validTap(tapName) {
                        addingTap = false
                        let p = Plan(title:"Add Tap",message:"Only add repositories you trust. Their packages can execute code.",commands:[["tap",tapName]])
                        DispatchQueue.main.async { model.plan = p }
                    }
                }.disabled(!BrewParser.validTap(tapName)) }
            }.padding(Metrics.margin).frame(width:360).buttonStyle(LaneButtonStyle())
        }
    }
    func refresh() {
        Task {
            if model.page == .discover { await model.discover(search) }
            else if isPackages { await model.refresh(updateMetadata:model.page == .updates) }
            else { await model.loadManagement(model.page) }
        }
    }
    func sidebarRow(_ p: Page) -> some View {
        LaneNavRow(title:p.rawValue,symbol:p.symbol,selected:model.page == p,count:p == .updates ? model.updates.count : nil) { model.page = p }
    }
    func notice(_ r: Release) -> some View {
        HStack(alignment:.center,spacing:Metrics.gap) {
            Image(systemName:"arrow.down.circle").font(.system(size:Metrics.icon))
            VStack(alignment:.leading) { Text("Brewlane \(r.tag_name) is available").fontWeight(.medium); Text("You are currently using version \(Model.version).").font(.caption).foregroundStyle(.secondary) }
            Spacer()
            Button("What’s New") { NSWorkspace.shared.open(URL(string:"https://github.com/sysctrladm/brewlane/releases")!) }
            Button("Download Update") { NSWorkspace.shared.open(URL(string:"https://github.com/sysctrladm/brewlane/releases/latest")!) }
            LaneIcon(symbol:"xmark",help:"Dismiss") { model.release = nil }
        }.padding(Metrics.margin).background(Color.laneSurface)
    }
    var packageView: some View {
        HStack(spacing:0) {
            VStack(spacing:8) {
                HStack(spacing:Metrics.gap) {
                    LaneField(title:"Search packages",text:$search,symbol:"magnifyingglass",focused:$searchFocus)
                        .onSubmit { if model.page == .discover { Task { await model.discover(search) } } }
                    LaneSegments(selection:$filter,options:[("All","All"),("Formulae","Formula"),("Casks","Cask")]).frame(width:200)
                }
                if model.page == .updates {
                    HStack {
                        Text(model.updateStatusKnown ? "\(model.updates.count) updates available" : "Update status not verified").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(chosen.isEmpty ? "Upgrade All" : "Upgrade Selected") { model.propose("upgrade",(chosen.isEmpty ? model.updates : chosen).filter { !$0.pinned }) }.disabled(model.busy || (chosen.isEmpty ? model.updates : chosen).filter{ !$0.pinned }.isEmpty)
                    }
                }
                if model.page == .installed && model.hideDependencies && model.inventory.contains(where: \.dependency) {
                    HStack { Text("Dependencies hidden").foregroundStyle(.secondary); Spacer(); Button("Show All") { model.hideDependencies = false; model.saveSettings() } }
                }
                VStack(spacing:0) {
                    HStack {
                        Text("Package").frame(maxWidth:.infinity,alignment:.leading)
                        Text("Version").frame(width:140,alignment:.leading)
                    }.font(.system(size:12,weight:.medium)).foregroundStyle(.secondary).padding(.horizontal,10).frame(height:Metrics.row)
                    Divider()
                    if items.isEmpty {
                        LaneEmpty(title:emptyTitle,subtitle:emptySubtitle)
                    } else {
                        ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing:0) {
                                ForEach(items) { p in
                                    Button { select(p); listFocus = true } label: {
                                        HStack(spacing:Metrics.gap) {
                                            Image(systemName:p.kind == .formula ? "shippingbox" : "app").font(.system(size:Metrics.icon)).foregroundStyle(.secondary)
                                            Text(p.name).lineLimit(1)
                                            if p.pinned { Image(systemName:"pin.fill").font(.caption).foregroundStyle(.secondary) }
                                            if p.deprecated { Image(systemName:"exclamationmark.triangle").foregroundStyle(.secondary) }
                                            Spacer(minLength:0)
                                            Text(model.page == .updates ? p.installed+" → "+p.available : p.installed.isEmpty ? p.available : p.installed).lineLimit(1).foregroundStyle(.secondary).frame(width:140,alignment:.leading)
                                        }.padding(.horizontal,10).frame(height:Metrics.row)
                                            .background(selected.contains(p.id) ? Color.laneSelected : .clear)
                                            .contentShape(Rectangle())
                                    }.buttonStyle(.plain).accessibilityAddTraits(selected.contains(p.id) ? .isSelected : [])
                                        .contextMenu { packageActions(p) }.id(p.id)
                                    Divider().opacity(0.5)
                                }
                            }
                        }.focusable().focusEffectDisabled().focused($listFocus)
                            .onKeyPress(.upArrow) { moveSelection(-1); return .handled }
                            .onKeyPress(.downArrow) { moveSelection(1); return .handled }
                            .onChange(of:anchor) { _,id in if let id { proxy.scrollTo(id) } }
                        }
                    }
                }.modifier(LaneFrame()).clipShape(RoundedRectangle(cornerRadius:Metrics.radius))
            }.padding(Metrics.margin)
            if showInspector {
                Divider()
                VStack(alignment:.leading) {
                    if let p = chosen.first { inspector(p) }
                    else { LaneEmpty(title:"Select a package") }
                }.frame(width:250)
            }
        }
    }
    var emptyTitle: String {
        if model.busy && !model.inventoryLoaded || model.page == .discover && model.busy { return "Loading…" }
        if model.page != .discover && model.inventoryFailure && !model.inventoryLoaded { return "Inventory unavailable" }
        if model.page != .discover && !model.inventoryLoaded { return "Loading packages…" }
        if model.page == .installed && !model.inventory.isEmpty { return "No matching packages" }
        if model.page == .updates && model.updates.isEmpty { return model.inventoryFailure || !model.updateStatusKnown ? "Update status unavailable" : "No package updates" }
        return model.page == .installed ? "No installed packages" : "No matching packages"
    }
    var emptySubtitle: String {
        if model.inventoryFailure && !model.inventoryLoaded { return "Refresh to retry the Homebrew inventory." }
        if model.page == .installed && model.hideDependencies && !model.inventory.isEmpty { return "Show all packages or change the search and filter." }
        return ""
    }
    func moveSelection(_ offset: Int) {
        guard !items.isEmpty else { return }
        let index = anchor.flatMap { id in items.firstIndex(where:{$0.id == id}) }
        let next = index.map { min(max($0+offset,0),items.count-1) } ?? (offset > 0 ? 0 : items.count-1)
        anchor = items[next].id; selected = [items[next].id]
    }
    func select(_ p: PackageItem) {
        let flags = NSEvent.modifierFlags
        if flags.contains(.shift), let anchor, let a = items.firstIndex(where:{$0.id == anchor}), let b = items.firstIndex(where:{$0.id == p.id}) {
            selected.formUnion(items[min(a,b)...max(a,b)].map(\.id))
        } else if flags.contains(.command) {
            if selected.contains(p.id) { selected.remove(p.id) } else { selected.insert(p.id) }
            anchor = p.id
        } else { selected = [p.id]; anchor = p.id }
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
            VStack(alignment:.leading,spacing:Metrics.gap) {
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
                if p.deprecated { Label("Deprecated or disabled",systemImage:"exclamationmark.triangle").foregroundStyle(.secondary) }
                if let url = URL(string:p.homepage), ["http","https"].contains(url.scheme ?? "") { Button("Homepage") { NSWorkspace.shared.open(url) } }
                Divider()
                Button(p.installed.isEmpty ? "Install" : p.outdated && !p.pinned ? "Upgrade" : "Reinstall") { model.propose(p.installed.isEmpty ? "install" : p.outdated && !p.pinned ? "upgrade" : "reinstall",[p]) }.frame(maxWidth:.infinity).disabled(model.busy)
                LaneMenu(title:"More Actions") { packageActions(p) }.disabled(model.busy)
                if p.kind == .formula && !p.installed.isEmpty {
                    Button("Security Findings") { Task { await model.report(["vulns","--json",p.token],title:"Security findings") }; showOutput = true }.disabled(model.busy)
                }
                Text("Notes").font(.caption).foregroundStyle(.secondary)
                TextEditor(text:Binding(get:{model.note(p)},set:{model.note(p,$0)})).font(.system(size:Metrics.font)).scrollContentBackground(.hidden).padding(6).frame(minHeight:62).modifier(LaneFrame())
            }.padding(Metrics.margin)
        }.id(p.id)
    }
    func field(_ title: String,_ value: String) -> some View { VStack(alignment:.leading,spacing:3) { Text(title).font(.caption).foregroundStyle(.secondary); Text(value).font(.callout).textSelection(.enabled) } }
    @ViewBuilder var management: some View {
        switch model.page {
        case .services:
            ScrollView {
                VStack(spacing:0) {
                    if model.services.isEmpty { LaneEmpty(title:model.busy ? "Loading…" : "No services",symbol:"waveform.path") }
                    ForEach(model.services) { s in
                        HStack(spacing:Metrics.gap) {
                            Image(systemName:s.status == "started" ? "checkmark.circle" : "circle").foregroundStyle(.secondary)
                            Text(s.name); Spacer(); Text(s.status.capitalized).foregroundStyle(.secondary)
                            ForEach(["start","stop","restart"],id:\.self) { action in
                                Button(action.capitalized) { model.plan = Plan(title:action.capitalized+" "+s.name,message:"Manage the current user's Homebrew service.",commands:[["services",action,s.name]]) }.disabled(model.busy || (action == "start" && s.status == "started"))
                            }
                        }.frame(minHeight:Metrics.row).padding(.vertical,2); Divider()
                    }
                }.padding(Metrics.margin)
            }
        case .taps:
            VStack(spacing:Metrics.gap) {
                HStack { Text("Additional repositories").foregroundStyle(.secondary); Spacer(); Button("Add Tap") { tapName=""; addingTap=true }.disabled(model.busy) }
                ScrollView {
                    VStack(spacing:0) {
                        if model.taps.isEmpty { LaneEmpty(title:model.busy ? "Loading…" : "No additional repositories",symbol:"point.3.connected.trianglepath.dotted") }
                        ForEach(model.taps,id:\.self) { tap in
                            HStack { Text(tap); Spacer(); Button("Remove") { model.plan = Plan(title:"Remove Tap",message:tap,commands:[["untap",tap]],destructive:true) }.disabled(model.busy) }.frame(minHeight:Metrics.row); Divider()
                        }
                    }
                }
            }.padding(Metrics.margin)
        case .maintenance:
            ScrollView {
                VStack(alignment:.leading,spacing:Metrics.margin) {
                    LaneSection(title:"Storage") {
                        Text(model.storage.isEmpty ? "Refresh to calculate download cache" : model.storage).textSelection(.enabled)
                        Button("Review All Cache and Old Versions") { Task { await model.previewCleanup("cache") } }
                        Button("Review Standard Cleanup") { Task { await model.previewCleanup("cleanup") } }
                        Button("Review Unused Dependencies") { Task { await model.previewCleanup("autoremove") } }
                    }
                    LaneSection(title:"Diagnostics") {
                        Text("Security scanning covers supported Homebrew formulae only; no findings is not proof of safety.").foregroundStyle(.secondary)
                        Button("Run Homebrew Doctor") { showOutput=true; Task { await model.report(["doctor"],title:"Homebrew Doctor") } }
                        Button("Check Security Findings") { showOutput=true; Task { await model.report(["vulns","--json"],title:"Security findings") } }
                    }
                }.padding(Metrics.margin)
            }.disabled(model.busy)
        case .history:
            ScrollView {
                VStack(spacing:0) {
                    if model.history.isEmpty { LaneEmpty(title:"No history",symbol:"clock") }
                    ForEach(model.history) { e in
                        HStack { Image(systemName:e.success ? "checkmark.circle" : "exclamationmark.circle").foregroundStyle(.secondary); Text(e.title); Spacer(); Text(e.time.formatted()).font(.caption).foregroundStyle(.secondary) }.frame(minHeight:Metrics.row); Divider()
                    }
                }.padding(Metrics.margin)
            }
        default: EmptyView()
        }
    }
    var operationPanel: some View {
        VStack(alignment:.leading,spacing:8) {
            Divider()
            HStack {
                if !model.queue.isEmpty { Text("\(model.index+1) of \(model.queue.count)"); ProgressView(value:Double(model.index),total:Double(model.queue.count)).frame(maxWidth:100) }
                Button(showOutput ? "Hide Output" : "Show Command Output") { showOutput.toggle() }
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
        }.padding(.horizontal,Metrics.margin).padding(.bottom,Metrics.gap)
    }
}
