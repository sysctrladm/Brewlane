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
// The formula glyph stays unchanged. The cask outline uses its layout and
// measures the native regular-weight symbol's visible ink at each used size.
@MainActor private struct PackageKindIcon: View {
    let kind: Kind
    let size: CGFloat

    private var formulaIcon: some View {
        Image(systemName:"shippingbox").font(.system(size:size)).foregroundStyle(.secondary)
    }

    var body: some View {
        if kind == .formula {
            formulaIcon
        } else {
            let geometry = size == Metrics.icon ? CaskIconGeometry.row : CaskIconGeometry.inspector
            formulaIcon.hidden()
                .overlay {
                    Canvas { context, extent in
                        let lineWidth = extent.width * geometry.strokeFraction
                        let width = extent.width * geometry.widthFraction
                        // Optically shorten the rounded window without changing its width or stroke.
                        let height = extent.height * geometry.heightFraction * 0.92
                        let bounds = CGRect(x:(extent.width-width)/2,y:(extent.height-height)/2,width:width,height:height)
                            .insetBy(dx:lineWidth/2,dy:lineWidth/2)
                        guard bounds.width > 0, bounds.height > 0 else { return }
                        let radius = min(bounds.width,bounds.height) * 0.17
                        var outline = Path(roundedRect:bounds,cornerRadius:radius)
                        let dividerY = bounds.minY + bounds.height * 0.25
                        outline.move(to:CGPoint(x:bounds.minX,y:dividerY))
                        outline.addLine(to:CGPoint(x:bounds.maxX,y:dividerY))
                        context.stroke(outline,with:.color(.secondary),
                                       style:StrokeStyle(lineWidth:lineWidth,lineCap:.round,lineJoin:.round))
                    }
                    .allowsHitTesting(false)
                }
                .accessibilityHidden(true)
        }
    }
}

private struct CaskIconGeometry {
    let widthFraction: CGFloat
    let heightFraction: CGFloat
    let strokeFraction: CGFloat

    // Only two sizes are used; do not rasterize a reference for each list row.
    @MainActor static let row = measure(size:Metrics.icon)
    @MainActor static let inspector = measure(size:36)

    @MainActor private static func measure(size:CGFloat) -> Self {
        let fallback = Self(widthFraction:0.94,heightFraction:0.94,strokeFraction:0.085)
        // Use the identical SwiftUI glyph and font that the row actually
        // displays. AppKit's symbol layout box has different proportions.
        let renderer = ImageRenderer(content:Image(systemName:"shippingbox")
            .font(.system(size:size)).foregroundStyle(Color.black))
        renderer.scale = 8
        guard let glyph = renderer.cgImage else { return fallback }
        let width = glyph.width, height = glyph.height
        guard width > 0, height > 0, width <= 512, height <= 512 else { return fallback }
        var pixels = [UInt8](repeating:0,count:width*height*4)
        return pixels.withUnsafeMutableBytes { (bytes:UnsafeMutableRawBufferPointer) -> Self in
            guard let bitmap = CGContext(data:bytes.baseAddress,width:width,height:height,
                                         bitsPerComponent:8,bytesPerRow:width*4,
                                         space:CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return fallback }
            bitmap.draw(glyph,in:CGRect(x:0,y:0,width:CGFloat(width),height:CGFloat(height)))
            bitmap.flush()

            func alpha(_ x:Int,_ y:Int) -> UInt8 { bytes[(y*width+x)*4+3] }
            var left = width, right = -1, top = height, bottom = -1
            for y in 0..<height {
                for x in 0..<width where alpha(x,y) >= 24 {
                    left = min(left,x); right = max(right,x)
                    top = min(top,y); bottom = max(bottom,y)
                }
            }
            guard right > left, bottom > top else { return fallback }
            let inkHeight = bottom-top+1
            var strokes: [CGFloat] = []
            // The cube has vertical outer edges around its midpoint. Measure
            // their opacity-weighted runs, not the diagonal/top edges.
            for y in (top+inkHeight*2/5)...min(bottom,top+inkHeight*3/5) {
                var runs: [CGFloat] = []
                var run: CGFloat = 0
                for x in 0..<width {
                    let value = alpha(x,y)
                    if value > 5 { run += CGFloat(value)/255 }
                    else if run > 0 { runs.append(run); run = 0 }
                }
                if run > 0 { runs.append(run) }
                if let first = runs.first, let last = runs.last, runs.count >= 2 {
                    for value in [first,last] {
                        let fraction = value/CGFloat(width)
                        if fraction >= 0.04 && fraction <= 0.16 { strokes.append(fraction) }
                    }
                }
            }
            strokes.sort()
            let stroke = strokes.isEmpty ? fallback.strokeFraction : strokes[strokes.count/2]
            return Self(widthFraction:CGFloat(right-left+1)/CGFloat(width),
                        heightFraction:CGFloat(inkHeight)/CGFloat(height),
                        strokeFraction:stroke)
        }
    }
}

@MainActor struct AboutView: View {
    var body: some View {
        VStack(spacing:10) {
            PackageMark()
            Text("Brewlane").font(.title.bold())
            Text("Version "+Model.version).foregroundStyle(.secondary)
            Text("Your packages. One workspace.")
            Divider().padding(.vertical,5)
            HStack { Text("Developer").foregroundStyle(.secondary); Spacer(); Text("Mohammad Naeim") }
            HStack { Text("Website").foregroundStyle(.secondary); Spacer(); Button("rootprompt.ir") { NSWorkspace.shared.open(URL(string:"https://rootprompt.ir")!) }.buttonStyle(.plain) }
            Divider()
            Text("No telemetry. All application data is stored locally.").font(.caption).foregroundStyle(.secondary)
            Text("© 2026 RootPrompt").foregroundStyle(.secondary)

        }.font(.system(size:Metrics.font)).buttonStyle(LaneButtonStyle()).tint(.primary)
    }
}
@MainActor struct MainView: View {
    @ObservedObject var model: Model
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
    var inspectionKey: String { (showInspector ? chosen.first?.id ?? "" : "")+"|"+String(model.busy)+"|"+model.path+"|"+String(model.plan == nil) }
    var body: some View {
        observedView
            .alert("Brewlane",isPresented:errorPresented) {
                Button("OK",role:.cancel) { model.error = nil }
            } message:{ Text(model.error ?? "") }
            .sheet(item:presentedPlan) { p in PlanReview(model:model,plan:p) }
            .sheet(isPresented:$addingTap) { addTapSheet }
    }

    private var errorPresented: Binding<Bool> {
        Binding(get:{model.error != nil && !model.settingsOpen},set:{if !$0 { model.error = nil }})
    }

    private var presentedPlan: Binding<Plan?> {
        Binding(get:{model.settingsOpen ? nil : model.plan},set:{model.plan=$0})
    }

    private var observedView: some View {
        navigationView
            .task(id:search) { await fetchSearchResults() }
            .onChange(of:model.operationSummary) { _,_ in showOutput=false }
            .onChange(of:model.page) { _,_ in showOutput=false }
            .task(id:inspectionKey) { await fetchInspection() }
    }

    private var navigationView: some View {
        lifecycleView
            .onChange(of:model.page) { _,p in pageChanged(p) }
            .onChange(of:items.map(\.id)) { _,ids in selected.formIntersection(ids) }
    }

    private func pageChanged(_ page: Page) {
        selected = []; anchor = nil; search = ""; filter = "All"
        Task { if page == .discover { await model.discover("") } else { await model.loadManagement(page) } }
    }

    private func fetchSearchResults() async {
        guard model.page == .discover else { return }
        do { try await Task.sleep(nanoseconds:350_000_000) } catch { return }
        guard !Task.isCancelled, model.page == .discover, model.catalogQuery != search.trimmingCharacters(in:.whitespacesAndNewlines) else { return }
        await model.discover(search)
    }

    private func fetchInspection() async {
        guard showInspector, let item = chosen.first, !model.busy, model.plan == nil else { return }
        do { try await Task.sleep(nanoseconds:250_000_000) } catch { return }
        guard !Task.isCancelled else { return }; await model.inspect(item)
    }

    private var lifecycleView: some View {
        layout
            .background(Color.laneBackground)
            .font(.system(size:Metrics.font))
            .tint(.primary)
            .buttonStyle(LaneButtonStyle())
            .onAppear {
                AppController.current?.markRendered()
            }
            .onReceive(NotificationCenter.default.publisher(for:.brewRefresh)) { _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for:.brewSearch)) { _ in if !isPackages { model.page = .installed }; searchFocus = true }
    }

    private var layout: some View {
        VStack(spacing:0) {
            HStack(spacing:0) {
                sidebar
                Divider()
                VStack(spacing:0) {
                    header
                    Divider()
                    mainContent
                    if !showsOperationNotice && (!model.operationSummary.isEmpty || !model.queue.isEmpty || model.failedPlan != nil) { operationPanel }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                    // Both notifications float above the status bar, without resizing content.
                    .overlay(alignment:.bottomTrailing) {
                        VStack(alignment:.trailing,spacing:10) {
                            if showsOperationNotice {
                                let noticeID = model.operationNoticeID
                                OperationCompletionNotice(summary:model.operationSummary,output:model.output,
                                    timeout:model.operationNotificationTimeout,paused:model.settingsOpen) {
                                    model.dismissOperationNotice(noticeID)
                                }.id(noticeID)
                                    .frame(maxWidth:.infinity,alignment:.center)
                                    .padding(.horizontal,Metrics.margin)
                                    .padding(.bottom,model.settingsOpen || model.release == nil ? 10 : 0)
                            }
                            if !model.settingsOpen, let release = model.release {
                                AppUpdateNotice(release:release) { model.release = nil }
                                    .padding(.trailing,AppUpdateNotice.edge)
                                    .padding(.bottom,AppUpdateNotice.edge)
                            }
                        }
                    }
            }
            Divider()
            HStack(spacing:0) {
                settingsFooter
                Divider().frame(height:Metrics.row)
                statusBar
            }.frame(height:Metrics.row)
        }
    }

    private var showsOperationNotice: Bool {
        model.operationCanAutoDismiss && model.operationSuccess == true &&
            !model.operationSummary.isEmpty && model.queue.isEmpty && model.failedPlan == nil
    }

    private var settingsFooter: some View {
        LaneNavRow(title:"Settings",symbol:"gearshape",selected:false) { AppController.current?.openSettings() }
            .padding(.horizontal,Metrics.margin).frame(width:180,height:Metrics.row).background(Color.laneSidebar)
    }

    private var sidebar: some View {
        VStack(alignment:.leading,spacing:4) {
            Text("Packages").font(.system(size:11,weight:.semibold)).foregroundStyle(.secondary).padding(.horizontal,8)
            ForEach([Page.installed,.updates,.discover]) { sidebarRow($0) }
            Text("Manage").font(.system(size:11,weight:.semibold)).foregroundStyle(.secondary).padding(.horizontal,8).padding(.top,12)
            ForEach([Page.services,.taps,.maintenance,.history]) { sidebarRow($0) }
            Spacer()
        }.padding(Metrics.margin).frame(width:180).background(Color.laneSidebar)
    }

    private var header: some View {
        HStack(spacing:Metrics.gap) {
            Text(model.page.rawValue).font(.system(size:18,weight:.semibold))
            Spacer()
            if model.paths.count > 1 {
                LaneMenu(title:"Homebrew",width:230,items:model.paths.map { path in LaneMenuItem(path,selected:path == model.path) { model.setPath(path) } }).help(model.path).disabled(model.busy)
            }
            LaneIcon(symbol:"arrow.clockwise",help:"Refresh",action:refresh).disabled(model.busy || model.path.isEmpty)
            if isPackages { LaneIcon(symbol:"sidebar.right",help:"Toggle Inspector") { showInspector.toggle() } }
        }.padding(Metrics.margin)
    }

    @ViewBuilder private var mainContent: some View {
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
    }

    private var statusBar: some View {
        HStack(spacing:Metrics.gap) {
            if model.busy { ProgressView().controlSize(.small) }
            else { Image(systemName:model.inventoryFailure ? "exclamationmark.circle" : "checkmark.circle").foregroundStyle(.secondary) }
            Text(model.status).lineLimit(1); Spacer()
            if let checked = model.checked { Text("Last checked "+checked.formatted(date:.abbreviated,time:.shortened)) }
        }.font(.system(size:11)).foregroundStyle(.secondary).padding(.horizontal,Metrics.margin).frame(height:Metrics.row)
    }

    private var addTapSheet: some View {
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
    var packageView: some View {
        HStack(spacing:0) {
            VStack(spacing:8) {
                HStack(spacing:Metrics.gap) {
                    LaneField(title:"Search packages",text:$search,symbol:"magnifyingglass",focused:$searchFocus)
                        .onSubmit { if model.page == .discover { Task { await model.discover(search) } } }
                    LaneSegments(selection:$filter,options:[("All","All"),("Formulae","Formula"),("Casks","Cask")])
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
                                            PackageKindIcon(kind:p.kind,size:Metrics.icon)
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
                    if model.page == .updates {
                        Divider()
                        HStack(spacing:Metrics.gap) {
                            Text(model.updateStatusKnown ? "\(model.updates.count) updates available" : "Update status not verified")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Spacer(minLength:Metrics.gap)
                            Button(chosen.isEmpty ? "Upgrade All" : "Upgrade Selected") {
                                model.propose("upgrade",(chosen.isEmpty ? model.updates : chosen).filter { !$0.pinned })
                            }.disabled(model.busy || (chosen.isEmpty ? model.updates : chosen).filter{ !$0.pinned }.isEmpty)
                        }.padding(.horizontal,10).padding(.vertical,Metrics.gap)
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
    private func primaryAction(_ p: PackageItem) -> String {
        p.installed.isEmpty ? "install" : p.outdated && !p.pinned ? "upgrade" : "reinstall"
    }

    private func copyBrewCommand(_ p: PackageItem) {
        guard BrewParser.validName(p.token) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("brew "+(p.installed.isEmpty ? "install" : "info")+" "+p.kind.flag+" "+p.token,forType:.string)
    }

    private func installedLocation(_ p: PackageItem) -> URL? {
        guard !p.installed.isEmpty,
              let location = model.detail[p.id]?.components(separatedBy:"\n").first,
              location.hasPrefix("/"), FileManager.default.fileExists(atPath:location) else { return nil }
        return URL(fileURLWithPath:location)
    }

    // Context menus retain their complete set of actions; the inspector already
    // exposes the homepage and primary action, so those are not repeated there.
    @ViewBuilder func packageActions(_ p: PackageItem) -> some View {
        if p.installed.isEmpty {
            Button("Install") { model.propose("install",[p]) }.disabled(model.busy)
        } else {
            if p.outdated && !p.pinned { Button("Upgrade") { model.propose("upgrade",[p]) }.disabled(model.busy) }
            Button("Reinstall") { model.propose("reinstall",[p]) }.disabled(model.busy)
            if p.kind == .formula { Button(p.pinned ? "Unpin Version" : "Pin Version") { model.propose(p.pinned ? "unpin" : "pin",[p]) }.disabled(model.busy) }
        }
        Divider()
        Button("Copy Brew Command") { copyBrewCommand(p) }
        if let url = URL(string:p.homepage), ["https","http"].contains(url.scheme ?? "") { Button("Open Homepage") { NSWorkspace.shared.open(url) } }
        if let location = installedLocation(p) { Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([location]) } }
        if !p.installed.isEmpty { Divider(); Button("Uninstall",role:.destructive) { model.propose("uninstall",[p]) }.disabled(model.busy) }
    }

    private func inspectorMenuItems(_ p: PackageItem) -> [LaneMenuItem] {
        var items: [LaneMenuItem] = []
        if !p.installed.isEmpty {
            items.append(LaneMenuItem("Reinstall") { model.propose("reinstall",[p]) })
            if p.kind == .formula {
                items.append(LaneMenuItem(p.pinned ? "Unpin Version" : "Pin Version") { model.propose(p.pinned ? "unpin" : "pin",[p]) })
                if primaryAction(p) == "upgrade" {
                    items.append(LaneMenuItem("Security Findings") { Task { await model.report(["vulns","--json",p.token],title:"Security findings") } })
                }
            }
            items.append(.divider)
        }
        items.append(LaneMenuItem("Copy Brew Command") { copyBrewCommand(p) })
        if let location = installedLocation(p) {
            items.append(LaneMenuItem("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([location]) })
        }
        if !p.installed.isEmpty {
            items.append(.divider)
            items.append(LaneMenuItem("Uninstall",destructive:true) { model.propose("uninstall",[p]) })
        }
        return items
    }

    private func compactInspectorMenu(_ p: PackageItem) -> some View {
        LaneMenu(title:"Actions",width:88,horizontalPadding:8,minimumPopupWidth:190,items:inspectorMenuItems(p))
            .disabled(model.busy && !p.installed.isEmpty)
    }

    @ViewBuilder private func inspectorActions(_ p: PackageItem) -> some View {
        let action = primaryAction(p)
        if action != "reinstall" {
            HStack(spacing:Metrics.gap) {
                Button(action.capitalized) { model.propose(action,[p]) }
                    .buttonStyle(LaneButtonStyle(fullWidth:true)).disabled(model.busy)
                compactInspectorMenu(p)
            }
        } else if p.kind == .formula {
            HStack(spacing:Metrics.gap) {
                Button {
                    Task { await model.report(["vulns","--json",p.token],title:"Security findings") }
                } label: {
                    Text("Security Findings").fixedSize(horizontal:true,vertical:false)
                }.buttonStyle(LaneButtonStyle(fullWidth:true,horizontalPadding:8)).disabled(model.busy)
                compactInspectorMenu(p)
            }
        } else {
            LaneMenu(title:"Actions",fullWidth:true,minimumPopupWidth:190,items:inspectorMenuItems(p)).disabled(model.busy)
        }
    }
    func inspector(_ p: PackageItem) -> some View {
        ScrollView {
            VStack(alignment:.leading,spacing:Metrics.gap) {
                PackageKindIcon(kind:p.kind,size:36)
                Text(p.name).font(.title2.bold()).textSelection(.enabled)
                Text(p.summary.isEmpty ? p.kind.label : p.summary).font(.callout).foregroundStyle(.secondary)
                Divider()
                field("Installed version",p.installed.isEmpty ? "Not installed" : p.installed)
                field("Available version",p.available.isEmpty ? (model.inspected.contains(p.id) ? "Unavailable" : "Loading…") : p.available)
                field("Source",p.tap.isEmpty ? (model.inspected.contains(p.id) ? "Unavailable" : "Loading…") : p.tap)
                if let failure = model.detailErrors[p.id] {
                    Text(failure).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    Button("Retry Details") { Task { await model.inspect(p,force:true) } }.buttonStyle(LaneButtonStyle(fullWidth:true)).disabled(model.busy)
                } else if !model.inspected.contains(p.id) {
                    HStack { ProgressView().controlSize(.small); Text("Loading details…").foregroundStyle(.secondary) }.font(.caption)
                }
                if let d = model.detail[p.id] { let parts = d.components(separatedBy:"\n"); field("Location",parts[0]); if parts.count > 1 { field("Size",parts[1]) } }
                if !p.dependencies.isEmpty { field("Dependencies",p.dependencies.joined(separator:", ")) }
                let dependents = model.inventory.filter { $0.dependencies.contains(p.token) || $0.dependencies.contains(p.name) }
                if !dependents.isEmpty { field("Required by",dependents.map(\.name).joined(separator:", ")) }
                if !p.caveats.isEmpty { field("Caveats",p.caveats) }
                if p.deprecated { Label("Deprecated or disabled",systemImage:"exclamationmark.triangle").foregroundStyle(.secondary) }
                if let url = URL(string:p.homepage), ["http","https"].contains(url.scheme ?? "") { Button("Homepage") { NSWorkspace.shared.open(url) }.buttonStyle(LaneButtonStyle(fullWidth:true)) }
                Divider()
                inspectorActions(p)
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
                                Button(action.capitalized) { model.plan = Plan(title:action.capitalized+" "+s.name,message:"Manage the current user's Homebrew service.",commands:[["services",action,s.name]]) }.buttonStyle(LaneButtonStyle(fullWidth:true)).frame(width:76).disabled(model.busy || (action == "start" && s.status == "started"))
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
                        let parts = model.storage.components(separatedBy:"\n")
                        maintenanceRow("Download cache",detail:model.storage.isEmpty ? "Refresh to calculate download cache" : parts.first ?? "",button:"Review Full Cleanup") { Task { await model.previewCleanup("cache") } }
                        if parts.count > 1 { Text(parts[1]).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
                        Divider()
                        maintenanceRow("Old versions and cache",button:"Review Standard Cleanup") { Task { await model.previewCleanup("cleanup") } }
                        Divider()
                        maintenanceRow("Unused dependencies",button:"Review Unused Dependencies") { Task { await model.previewCleanup("autoremove") } }
                    }
                    LaneSection(title:"Diagnostics") {
                        maintenanceRow("Homebrew Doctor",button:"Run Homebrew Doctor") { Task { await model.report(["doctor"],title:"Homebrew Doctor") } }
                        Divider()
                        maintenanceRow("Security Findings",button:"Check Security Findings") { Task { await model.report(["vulns","--json"],title:"Security findings") } }
                        Text("Security scanning covers supported Homebrew formulae only; no findings is not proof of safety.").font(.caption).foregroundStyle(.secondary)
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
    func maintenanceRow(_ title:String,detail:String = "",button:String,action:@escaping () -> Void) -> some View {
        HStack(spacing:Metrics.gap) {
            VStack(alignment:.leading,spacing:3) { Text(title); if !detail.isEmpty { Text(detail).foregroundStyle(.secondary).font(.caption) } }
            Spacer(minLength:8)
            Button(button,action:action).buttonStyle(LaneButtonStyle(fullWidth:true)).frame(width:226)
        }.frame(minHeight:Metrics.row)
    }
    var operationPanel: some View {
        VStack(alignment:.leading,spacing:Metrics.gap) {
            Divider()
            HStack(spacing:Metrics.gap) {
                if model.operationSuccess == nil { ProgressView().controlSize(.small) }
                else { Image(systemName:model.operationSuccess == true ? "checkmark.circle" : "exclamationmark.circle").foregroundStyle(.secondary) }
                Text(model.operationSummary).lineLimit(1)
                if !model.queue.isEmpty { Text("\(model.index+1) of \(model.queue.count)").font(.caption) }
                Spacer(minLength:0)
                LaneIcon(symbol:showOutput ? "chevron.down" : "chevron.up",help:showOutput ? "Hide Output" : "Show Command Output") { showOutput.toggle() }
                    .disabled(model.output.isEmpty)
                if !model.queue.isEmpty { Button(model.cancelQueue ? "Stopping…" : "Cancel Queue") { model.cancelQueue=true }.disabled(model.cancelQueue) }
                if !model.busy {
                    if let retry = model.failedPlan { Button("Retry") { model.plan=retry } }
                    LaneIcon(symbol:"xmark",help:"Dismiss") { showOutput=false; model.output=""; model.failedPlan=nil; model.operationSummary=""; model.operationSuccess=nil }
                }
            }
            if showOutput && !model.output.isEmpty {
                ScrollView { Text(model.output).font(.system(.caption,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }
                    .frame(height:100).padding(8).modifier(LaneFrame())
                HStack { Spacer(); Button("Copy Output") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(model.output,forType:.string) } }
            }
        }.padding(.horizontal,Metrics.margin).padding(.bottom,Metrics.gap).background(Color.laneBackground)
    }
}

@MainActor private struct OperationCompletionNotice: View {
    let summary: String
    let output: String
    let timeout: Int
    let paused: Bool
    let dismiss: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var hovered = false
    @State private var expanded = false
    @State private var countdown = OperationNoticeCountdown(seconds:OperationNoticeCountdown.defaultSeconds)
    private struct TimerKey: Equatable {
        let timeout: Int
        let paused: Bool
    }
    private var timerKey: TimerKey {
        TimerKey(timeout:timeout,paused:hovered || expanded || paused)
    }

    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:8) {
                Image(systemName:"checkmark.circle")
                    .font(.system(size:15,weight:.medium))
                    .foregroundStyle(Color(nsColor:.systemGreen))
                    .accessibilityLabel("Success")
                Text(OperationNoticeCountdown.title(summary))
                    .font(.system(size:Metrics.font,weight:.medium))
                    .lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth:380,alignment:.leading)
                    .help(OperationNoticeCountdown.title(summary))
                    .layoutPriority(1)
                Divider().frame(height:26)
                Button(expanded ? "Hide Details" : "Details") { expanded.toggle() }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .fixedSize().disabled(output.isEmpty)
                Button(action:dismiss) {
                    Image(systemName:"xmark").font(.system(size:11))
                        .foregroundStyle(.secondary).frame(width:20,height:24).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Dismiss Notification")
            }.padding(.horizontal,12).padding(.vertical,10)
            if expanded && !output.isEmpty {
                Divider()
                VStack(alignment:.leading,spacing:8) {
                    ScrollView {
                        Text(output).font(.system(.caption,design:.monospaced))
                            .textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                    }.frame(height:100)
                    HStack {
                        Spacer()
                        Button("Copy Output") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(output,forType:.string)
                        }
                    }
                }.padding(12).frame(width:460)
            }
            if timeout > 0 {
                GeometryReader { geometry in
                    ZStack(alignment:.leading) {
                        Color.laneBorder
                        Color.secondary.frame(width:geometry.size.width*CGFloat(countdown.fraction))
                    }
                }.frame(height:3).accessibilityHidden(true)
            }
        }
        .fixedSize(horizontal:true,vertical:false)
        .frame(maxWidth:560)
        .background(Color.laneSidebar,in:RoundedRectangle(cornerRadius:9))
        .clipShape(RoundedRectangle(cornerRadius:9))
        .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(Color.laneBorder,lineWidth:1).allowsHitTesting(false))
        .shadow(color:.black.opacity(scheme == .dark ? 0.32 : 0.10),radius:6,x:0,y:2)
        .onHover { hovered = $0 }
        .task(id:timerKey) { await runCountdown(timerKey) }
    }

    private func runCountdown(_ key: TimerKey) async {
        if countdown.seconds != key.timeout { countdown = OperationNoticeCountdown(seconds:key.timeout) }
        guard countdown.timed, !key.paused, !Task.isCancelled else { return }
        let clock = ContinuousClock()
        var last = clock.now
        while !Task.isCancelled {
            do { try await Task.sleep(nanoseconds:50_000_000) } catch { return }
            guard !Task.isCancelled else { return }
            let now = clock.now
            let elapsed = last.duration(to:now).components
            last = now
            countdown.advance(by:Double(elapsed.seconds)+Double(elapsed.attoseconds)/1e18,
                              paused:false)
            if countdown.expired { dismiss(); return }
        }
    }
}

@MainActor private struct PlanReview: View {
    @ObservedObject var model: Model
    let plan: Plan
    @State private var zap = true
    @State private var dependencies = true
    @State private var cache = true
    var body: some View {
        VStack(alignment:.leading,spacing:Metrics.margin) {
            Text(plan.title).font(.title2.bold())
            if !plan.uninstallItems.isEmpty {
                Text(plan.message).textSelection(.enabled)
                if plan.uninstallItems.contains(where:{$0.kind == .cask}) {
                    LaneToggle(title:"Remove application leftovers",value:$zap)
                    if zap { Text("Homebrew zap can remove preferences and shared files. Review the declarations before confirming.").font(.caption).foregroundStyle(.secondary) }
                }
                LaneToggle(title:"Remove unused dependencies",value:$dependencies)
                LaneToggle(title:"Remove package cache",value:$cache)
                Text("No files are removed until you review and confirm Homebrew’s preview.").foregroundStyle(.secondary)
                HStack {
                    Spacer(); Button("Cancel") { model.plan=nil }.keyboardShortcut(.cancelAction)
                    Button("Review") { model.plan=nil; Task { await model.prepareUninstall(plan.uninstallItems,zap:zap,dependencies:dependencies,cache:cache) } }.disabled(model.busy)
                }
            } else {
                ScrollView { Text(plan.message.isEmpty ? "No items reported by Homebrew." : plan.message).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }.frame(minHeight:70,maxHeight:260)
                DisclosureGroup("Commands") { Text(plan.commands.map { "brew "+$0.joined(separator:" ") }.joined(separator:"\n")).font(.system(.caption,design:.monospaced)).textSelection(.enabled) }
                HStack {
                    Spacer(); Button("Cancel",role:.cancel) { model.plan=nil }.keyboardShortcut(.cancelAction)
                    Button(plan.title == "Review uninstall" ? "Uninstall" : plan.destructive ? "Confirm" : "Continue",role:plan.destructive ? .destructive : nil) {
                        model.plan=nil; Task { await model.execute(plan) }
                    }.disabled(model.busy)
                }
            }
        }.padding(Metrics.margin).frame(width:500).background(Color.laneBackground).buttonStyle(LaneButtonStyle())
    }
}

// The release card follows the Mailane reference independently of standard
// outlined package controls. Its fixed width includes the padding and border.
@MainActor private struct AppUpdateNotice: View {
    static let width: CGFloat = 310
    static let edge: CGFloat = 10
    private let radius: CGFloat = 12
    @Environment(\.colorScheme) private var scheme
    let release: Release
    let dismiss: () -> Void

    private var displayVersion: String {
        release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name
    }

    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:10) {
                Image(systemName:"square.and.arrow.down")
                    .font(.system(size:15,weight:.medium))
                    .accessibilityHidden(true)
                Text("Update Available").font(.system(size:14,weight:.bold))
                Spacer(minLength:0)
                Button(action:dismiss) {
                    Image(systemName:"xmark")
                        .font(.system(size:13,weight:.regular))
                        .foregroundStyle(.secondary)
                        .frame(width:30,height:30)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .help("Dismiss Update")
                    .accessibilityLabel("Dismiss Update")
            }
            Text("Brewlane \(displayVersion) is now available.")
                .font(.system(size:13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal:false,vertical:true)
            HStack {
                Button {
                    NSWorkspace.shared.open(URL(string:"https://github.com/sysctrladm/brewlane/releases")!)
                } label: {
                    Text("Release Notes").font(.system(size:12)).underline()
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(.isLink)
                Spacer(minLength:8)
                Button("Download") {
                    NSWorkspace.shared.open(URL(string:"https://github.com/sysctrladm/brewlane/releases/latest")!)
                }.buttonStyle(UpdateDownloadStyle())
            }.padding(.top,2)
        }
        .foregroundStyle(Color.primary)
        .padding(14)
        .frame(width:Self.width,alignment:.leading)
        .fixedSize(horizontal:false,vertical:true)
        .background(Color.laneBackground,in:RoundedRectangle(cornerRadius:radius))
        .overlay(RoundedRectangle(cornerRadius:radius).strokeBorder(Color.laneBorder,lineWidth:1).allowsHitTesting(false))
        .shadow(color:.black.opacity(scheme == .dark ? 0.40 : 0.12),radius:8,x:0,y:2)
    }
}

private struct UpdateDownloadStyle: ButtonStyle {
    var height: CGFloat = 36
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size:13,weight:.semibold))
            .foregroundStyle(Color.laneBackground)
            .padding(.horizontal,12)
            .frame(height:height)
            .background(Color.primary.opacity(configuration.isPressed ? 0.78 : 0.90),
                        in:RoundedRectangle(cornerRadius:8))
            .contentShape(RoundedRectangle(cornerRadius:8))
    }
}


// Only a successful manual check that finds a newer release opens this dialog.
@MainActor struct ManualAppUpdateDialog: View {
    static let width: CGFloat = 420
    static let minimumHeight: CGFloat = 268
    static let radius: CGFloat = 14
    private let inset: CGFloat = 19 // 18-point content margin plus 1-point border.
    let release: Release
    let close: () -> Void
    let skip: () -> Void

    var body: some View {
        let version = release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name
        VStack(alignment:.leading,spacing:0) {
            Text("Update Available")
                .font(.system(size:20,weight:.bold))
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom,16)
            VStack(alignment:.leading,spacing:6) {
                Text("Brewlane \(version) is now available.").fontWeight(.semibold)
                Text("You're currently using version \(Model.version).").foregroundStyle(.secondary)
            }.fixedSize(horizontal:false,vertical:true)
            Divider().padding(.top,14).padding(.bottom,12)
            Text("What's New")
                .fontWeight(.semibold)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom,8)
            Button {
                NSWorkspace.shared.open(URL(string:"https://github.com/sysctrladm/brewlane/releases")!)
            } label: {
                Text("View Release Notes").font(.system(size:12)).underline()
                    .frame(height:36,alignment:.leading)
            }.buttonStyle(.plain).accessibilityAddTraits(.isLink)
            Spacer(minLength:28)
            HStack(spacing:8) {
                Spacer(minLength:0)
                Button("Later",action:close)
                    .buttonStyle(ManualUpdateButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Skip Version",action:skip)
                    .buttonStyle(ManualUpdateButtonStyle())
                Button("Download") {
                    if NSWorkspace.shared.open(URL(string:"https://github.com/sysctrladm/brewlane/releases/latest")!) { close() }
                }.buttonStyle(ManualUpdateButtonStyle(primary:true)).keyboardShortcut(.defaultAction)
            }
        }
        .font(.system(size:Metrics.font))
        .foregroundStyle(Color.primary)
        .padding(inset)
        .frame(width:Self.width,alignment:.leading)
        .frame(minHeight:Self.minimumHeight,alignment:.topLeading)
        .background(Color.laneBackground,in:RoundedRectangle(cornerRadius:Self.radius))
        .overlay(RoundedRectangle(cornerRadius:Self.radius).strokeBorder(Color.laneBorder,lineWidth:1).allowsHitTesting(false))
        .tint(.primary)
        .onExitCommand(perform:close)
    }
}

// Scoped to the manual dialog; the 310-point startup notification keeps its style.
private struct ManualUpdateButtonStyle: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size:13,weight:primary ? .semibold : .regular))
            .foregroundStyle(primary ? Color.laneBackground : Color.primary)
            .padding(.horizontal,primary ? 14 : 10)
            .frame(height:36)
            .background(primary ? Color.primary.opacity(configuration.isPressed ? 0.78 : 0.90) : (configuration.isPressed ? Color.laneSelected : Color.laneSurface),
                        in:RoundedRectangle(cornerRadius:8))
            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(primary ? Color.clear : Color.laneBorder,lineWidth:1))
            .contentShape(RoundedRectangle(cornerRadius:8))
    }
}
