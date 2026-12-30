import CFNetwork
import SwiftUI
import AppKit
import ServiceManagement
import UserNotifications
import BrewlaneCore

enum Page: String, CaseIterable, Identifiable {
    case installed = "Installed", updates = "Updates", discover = "Discover", services = "Services", taps = "Taps", maintenance = "Maintenance", history = "History"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .installed: return "shippingbox"
        case .updates: return "arrow.down.circle"
        case .discover: return "magnifyingglass"
        case .services: return "waveform.path"
        case .taps: return "point.3.connected.trianglepath.dotted"
        case .maintenance: return "wrench"
        case .history: return "clock"
        }
    }
}
struct Service: Identifiable {
    var name: String; var status: String
    var id: String { name }
}
struct Event: Codable, Identifiable {
    var id = UUID(); var time = Date(); var title: String; var success: Bool
}
struct Release: Decodable, Equatable {
    var tag_name: String; var draft: Bool; var prerelease: Bool; var html_url: String
}
struct Cache: Codable {
    var inventory: [PackageItem] = []; var catalog: [PackageItem] = []
    var checked: Date?
    var updateStatusKnown: Bool? = nil
}
struct Plan: Identifiable {
    var id = UUID(); var title: String; var message: String; var commands: [[String]]; var destructive = false
    var uninstallItems: [PackageItem] = []
    var afterUninstall: [[String]] = []
    var reviewedCleanup = false
}
@MainActor final class Model: ObservableObject {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.24"
    @Published var page: Page = .installed
    @Published var inventory: [PackageItem] = []
    @Published var catalog: [PackageItem] = []
    @Published var services: [Service] = []
    @Published var taps: [String] = []
    @Published var history: [Event] = []
    @Published var checked: Date?
    @Published var busy = false
    @Published var status = "Starting…"
    @Published var inventoryLoaded = false
    @Published var inventoryFailure = false
    @Published var updateStatusKnown = false
    @Published var catalogQuery: String?
    private var pendingSearch: String?
    private var latestSearch = ""
    private var pendingManagement: Page?
    @Published var output = ""
    @Published var operationSummary = ""
    @Published var operationSuccess: Bool?
    @Published private(set) var operationNoticeID = UUID()
    @Published private(set) var operationCanAutoDismiss = false
    @Published var error: String?
    @Published var plan: Plan?
    @Published var failedPlan: Plan?
    @Published var release: Release?
    @Published var appUpdateStatus = "Not checked yet"
    @Published var checkingApp = false
    @Published var settingsSection = "General"
    @Published var settingsOpen = false
    @Published var shortcuts: [String:LaneShortcut] = [:]
    func shortcut(_ action: ShortcutAction) -> LaneShortcut { shortcuts[action.rawValue] ?? action.standard }
    func setShortcut(_ action: ShortcutAction,_ value: LaneShortcut) -> String? {
        if value.reserved { return "This shortcut is reserved for a standard macOS action." }
        if let conflict = ShortcutAction.allCases.first(where:{$0 != action && shortcut($0) == value}) { return "Already assigned to "+conflict.title+"." }
        shortcuts[action.rawValue] = value; saveShortcuts(); return nil
    }
    func resetShortcuts() { shortcuts = [:]; saveShortcuts() }
    private func saveShortcuts() { defaults.set(try? JSONEncoder().encode(shortcuts),forKey:"shortcuts") }

    @Published var queue: [String] = []
    @Published var index = 0
    @Published var cancelQueue = false
    @Published var notes: [String:String] = [:]
    @Published var security = ""
    @Published var detail: [String:String] = [:]
    @Published var inspected = Set<String>()
    @Published var detailErrors: [String:String] = [:]
    @Published var inspecting: String?
    private var requestedInspection: PackageItem?
    private var detailGeneration = 0
    @Published var storage = ""
    @Published var path: String
    @Published var proxy: String
    @Published var appearance: String
    @Published var menuBar: Bool
    @Published var autoApp: Bool
    @Published var interval: Int
    @Published var hideDependencies: Bool
    @Published var logging: Bool
    @Published var notifications: Bool
    @Published var operationNotificationTimeout: Int
    @Published var greedy: Bool
    @Published var startupPage: String
    @Published var retention: Int
    @Published var launchAtLogin: Bool
    private let defaults = UserDefaults.standard
    private var started = false
    private var lastPackageCheck = Date.distantPast
    private let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Brewlane", isDirectory: true)
    var paths: [String] { Array(Set(BrewRunner.detected() + (path.isEmpty ? [] : [path]))).sorted() }
    var runner: BrewRunner { BrewRunner(path: path, proxy: proxy == "System" ? systemProxy() : proxy) }
    var updates: [PackageItem] { inventory.filter(\.outdated) }
    init() {
        let d = UserDefaults.standard
        d.register(defaults: ["appearance":"System","proxy":"System","autoApp":true,"interval":24,"hideDependencies":true,"logging":true,"notifications":true,"startupPage":"Installed","retention":7,"operationNotificationTimeout":OperationNoticeCountdown.defaultSeconds])
        let saved = d.string(forKey:"path") ?? ""
        path = FileManager.default.isExecutableFile(atPath:saved) ? saved : BrewRunner.detected().first ?? ""
        proxy = d.string(forKey:"proxy") ?? "System"; appearance = d.string(forKey:"appearance") ?? "System"
        menuBar = d.bool(forKey:"menuBar"); autoApp = d.bool(forKey:"autoApp"); interval = d.integer(forKey:"interval")
        hideDependencies = d.bool(forKey:"hideDependencies"); logging = d.bool(forKey:"logging"); notifications = d.bool(forKey:"notifications")
        operationNotificationTimeout = OperationNoticeCountdown(seconds:d.integer(forKey:"operationNotificationTimeout")).seconds
        greedy = d.bool(forKey:"greedy"); startupPage = d.string(forKey:"startupPage") ?? "Installed"; retention = d.integer(forKey:"retention")
        launchAtLogin = SMAppService.mainApp.status == .enabled
        page = Page(rawValue: startupPage) ?? .installed
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let data = d.data(forKey:"shortcuts"), let saved = try? JSONDecoder().decode([String:LaneShortcut].self,from:data) { shortcuts = saved }
        loadCache()
        history = read("history.json", as: [Event].self) ?? []
        notes = read("notes.json", as: [String:String].self) ?? [:]
    }
    private func systemProxy() -> String {
        // Use macOS static HTTPS/HTTP proxy settings for brew. PAC is not evaluated here.
        let settings = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String:Any] ?? [:]
        for prefix in ["HTTPS","HTTP"] {
            if settings[prefix+"Enable"] as? Int == 1, let host = settings[prefix+"Proxy"] as? String, let port = settings[prefix+"Port"] as? Int {
                var components = URLComponents(); components.scheme = "http"; components.host = host; components.port = port
                if let url = components.string { return url }
            }
        }
        return ""
    }
    func saveSettings() {
        for (key,value) in [("path",path),("proxy",proxy),("appearance",appearance),("startupPage",startupPage)] { defaults.set(value, forKey:key) }
        for (key,value) in [("menuBar",menuBar),("autoApp",autoApp),("hideDependencies",hideDependencies),("logging",logging),("notifications",notifications),("greedy",greedy)] { defaults.set(value, forKey:key) }
        defaults.set(interval,forKey:"interval"); defaults.set(retention,forKey:"retention")
        defaults.set(operationNotificationTimeout,forKey:"operationNotificationTimeout")
        pruneLogs()
    }
    func applyAppearance() {
        let target = appearance == "System" ? nil : NSAppearance(named: appearance == "Dark" ? .darkAqua : .aqua)
        if NSApp.appearance?.name != target?.name { NSApp.appearance = target }
    }
    func applyDockIcon() {
        // IconLight is the black shell with white cube, also used by AppIcon.icns.
        if let location = Bundle.main.url(forResource:"IconLight",withExtension:"png"),
           let image = NSImage(contentsOf:location) { NSApplication.shared.applicationIconImage = image }
    }
    func setLogin(_ enabled: Bool) {
        do { if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { self.error = error.localizedDescription }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
    func setPath(_ value: String) {
        guard !busy, plan == nil else { return }
        guard value.hasPrefix("/"), FileManager.default.isExecutableFile(atPath:value) else { error = "Select an executable brew file."; return }
        guard value != path else { return }
        pendingSearch = nil; pendingManagement = nil; requestedInspection = nil; failedPlan = nil
        path = value; saveSettings(); inventoryLoaded = false; inventoryFailure = false; updateStatusKnown = false; catalogQuery = nil; inventory = []; catalog = []; services = []; taps = []; checked = nil; detail = [:]; inspected = []; detailErrors = [:]; detailGeneration += 1; security = ""; storage = ""; loadCache()
        Task { await refresh(); await loadManagement(page); if page == .discover { await discover("") } }
    }
    private var key: String { Data(path.utf8).base64EncodedString().replacingOccurrences(of:"/",with:"_") }
    private func loadCache() {
        if let cache = read("cache-"+key+".json",as:Cache.self) {
            inventory = cache.inventory; catalog = BrewParser.reconcileCatalog(cache.catalog,installed:cache.inventory); checked = cache.checked
            inventoryLoaded = cache.checked != nil || !cache.inventory.isEmpty
            updateStatusKnown = cache.updateStatusKnown ?? (cache.checked != nil)
        }
    }
    private func read<T: Decodable>(_ name: String, as: T.Type) -> T? {
        guard let data = try? Data(contentsOf:folder.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self,from:data)
    }
    private func write<T: Encodable>(_ value: T, _ name: String) {
        do { try JSONEncoder().encode(value).write(to:folder.appendingPathComponent(name),options:.atomic) }
        catch { self.error = "Could not save local data: " + error.localizedDescription }
    }
    private func saveCache() { write(Cache(inventory:inventory,catalog:catalog,checked:checked,updateStatusKnown:updateStatusKnown),"cache-"+key+".json") }
    func note(_ item: PackageItem, _ value: String) { notes[key+item.id] = value; write(notes,"notes.json") }
    func note(_ item: PackageItem) -> String { notes[key+item.id] ?? "" }
    func pruneLogs() {
        let cutoff = Date().addingTimeInterval(-Double(retention)*86400)
        if let old = read("logs.json",as:[Event].self) { write(Array(old.filter { $0.time >= cutoff }.suffix(2000)),"logs.json") }
    }
    func record(_ title: String, _ success: Bool, operation: Bool = false) {
        let event = Event(title:title,success:success)
        if operation { history.insert(event,at:0); history = Array(history.prefix(1000)); write(history,"history.json") }
        if logging {
            let cutoff = Date().addingTimeInterval(-Double(retention)*86400)
            var events = read("logs.json",as:[Event].self) ?? []
            events.append(operation ? Event(title:"Package or management operation",success:success) : event)
            write(Array(events.filter { $0.time >= cutoff }.suffix(2000)),"logs.json")
        }
    }
    func logText() -> String {
        (read("logs.json",as:[Event].self) ?? []).map { "\($0.time.formatted())  \($0.success ? "INFO" : "ERROR")  \($0.title)" }.joined(separator:"\n")
    }
    func clearLogs() { write([Event](),"logs.json") }
    func start(verification: Bool = false) async {
        guard !started else { return }; started = true
        pruneLogs(); record("Brewlane started",true)
        if autoApp && !verification { Task { await checkApp(manual:false) } }
        if !path.isEmpty { await refresh(); if page == .discover { await discover("") } else { await loadManagement(page) } } else { status = "Homebrew not found" }
        if verification { return }
        if interval > 0 && !path.isEmpty { await refresh(updateMetadata:true) }
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds:60_000_000_000)
                guard let self else { return }; await self.tick()
            }
        }
    }
    func activated() async {
        guard started, !busy, plan == nil, !path.isEmpty else { return }
        await refresh()
    }
    private func finishWork() {
        busy = false
        if let query = pendingSearch { pendingSearch = nil; let installation = path; if page == .discover && plan == nil { Task { if path == installation && page == .discover && latestSearch == query { await discover(query) } } } }
        if let item = requestedInspection { requestedInspection = nil; let installation = path; Task { if path == installation { await inspect(item) } } }
        if let p = pendingManagement { pendingManagement = nil; let installation = path; if page == p { Task { if path == installation && page == p { await loadManagement(p) } } } }
    }
    func tick() async {
        if !path.isEmpty && interval > 0 && Date().timeIntervalSince(lastPackageCheck) >= Double(interval)*3600 { await refresh(updateMetadata:true) }
    }
    private func inventoryRefresh(_ r: BrewRunner) async throws -> Bool {
        // An inspection already in flight must not overwrite refreshed inventory.
        detailGeneration += 1
        let previousItems = Dictionary(inventory.map { ($0.id,$0.installed) },uniquingKeysWith:{ first,_ in first })
        var result: [PackageItem] = []
        var infoError: Error?
        do {
            result = try BrewParser.installedInventory((try await r.run(["info","--json=v2","--installed"])).data)
        } catch { infoError = error }
        // Publish valid details immediately; use independent list commands to catch
        // missing rows and recover on JSON errors. Never report a failed query as empty.
        if infoError == nil && !result.isEmpty { inventory = result; inventoryLoaded = true; inventoryFailure = false; updateStatusKnown = false }
        do {
            let formulas = try await r.run(["list","--formula","--versions"])
            let casks = try await r.run(["list","--cask","--versions"])
            let listed = try BrewParser.listedInventory(formulas.stdout,kind:.formula) + BrewParser.listedInventory(casks.stdout,kind:.cask)
            result = BrewParser.mergeInstalled(result,listed:listed)
            if infoError != nil { record("Inventory recovered from Homebrew list",true) }
        } catch {
            if let infoError { throw infoError }
            if result.isEmpty { throw error }
            record("Installed list cross-check unavailable; JSON inventory retained",false)
        }
        let currentItems = Dictionary(result.map { ($0.id,$0.installed) },uniquingKeysWith:{ first,_ in first })
        for id in Array(inspected) where previousItems[id] != currentItems[id] { inspected.remove(id); detail[id]=nil; detailErrors[id]=nil }
        inventory = result; inventoryLoaded = true; inventoryFailure = false; updateStatusKnown = false
        var args = ["outdated","--json=v2"]; if greedy { args.append("--greedy") }
        do { try BrewParser.applyOutdated((try await r.run(args,allowed:[0,1])).data,to:&result) }
        catch {
            updateStatusKnown = false
            record("Outdated query failed; inventory flags retained",false)
            inventory = result; reconcileCatalog(); saveCache(); return false
        }
        inventory = result; checked = Date(); updateStatusKnown = true; reconcileCatalog(); saveCache(); return true
    }
    private func reconcileCatalog() {
        let next = BrewParser.reconcileCatalog(catalog,installed:inventory)
        let prior = Dictionary(catalog.map { ($0.id,$0.installed) },uniquingKeysWith:{ first,_ in first })
        for item in next where prior[item.id] != item.installed {
            inspected.remove(item.id); detail[item.id] = nil; detailErrors[item.id] = nil
        }
        if next != catalog { catalog = next }
    }
    func refresh(updateMetadata: Bool = false) async {
        guard !busy, plan == nil, !path.isEmpty else { return }; busy = true; status = updateMetadata ? "Checking for updates…" : "Refreshing…"
        defer { finishWork() }
        let r = runner; let previous = Set(updates.map(\.id))
        var metadataFailed = false
        if updateMetadata {
            lastPackageCheck = Date()
            do { _ = try await r.run(["update"]); record("Package metadata updated",true) }
            catch { metadataFailed = true; status = "Update check failed"; self.error = error.localizedDescription; record("Package metadata update failed",false) }
        }
        do {
            let current = try await inventoryRefresh(r); status = metadataFailed ? "Inventory refreshed; metadata update failed" : current ? "Homebrew ready" : "Inventory refreshed; update status unavailable"; record("Inventory refreshed",true)
            if current && !metadataFailed && updateMetadata && notifications && !Set(updates.map(\.id)).subtracting(previous).isEmpty {
                let center = UNUserNotificationCenter.current()
                if (try? await center.requestAuthorization(options:[.alert,.sound,.badge])) == true, notifications {
                    let n = UNMutableNotificationContent(); n.title = "Brewlane"; n.body = "\(updates.count) package updates available"
                    try? await center.add(UNNotificationRequest(identifier:"package-updates",content:n,trigger:nil))
                }
            }
        } catch { inventoryFailure = true; updateStatusKnown = false; saveCache(); status = "Inventory unavailable"; self.error = error.localizedDescription; record("Inventory refresh failed",false) }
    }
    func discover(_ search: String) async {
        guard !path.isEmpty, plan == nil else { return }
        latestSearch = search
        if busy { pendingSearch = search; return }; pendingSearch = nil; busy = true; status = "Searching packages…"; defer { if status == "Searching packages…" { status = "Homebrew ready" }; finishWork() }
        do {
            let query = search.trimmingCharacters(in:.whitespacesAndNewlines)
            guard query.isEmpty || !query.hasPrefix("-") else { throw BrewError.invalidName }
            var result: [PackageItem] = []
            let r = runner
            for k in Kind.allCases {
                guard !Task.isCancelled, latestSearch == search, page == .discover else { return }
                let a = query.isEmpty ? [k == .formula ? "formulae" : "casks"] : ["search",k.flag,query]
                let response = try await r.run(a,allowed:query.isEmpty ? [0] : [0,1])
                for token in response.stdout.split(whereSeparator: \.isNewline).filter({ !$0.hasPrefix("==>") }).flatMap({ $0.split(whereSeparator: \.isWhitespace) }).map(String.init) where BrewParser.validName(token) {
                    let p = PackageItem(token:token,name:token,kind:k)
                    result.append(p)
                }
            }
            guard latestSearch.trimmingCharacters(in:.whitespacesAndNewlines) == query, page == .discover else { return }
            guard !Task.isCancelled else { return }
            let previous = Dictionary(catalog.map { ($0.id,$0) },uniquingKeysWith:{ first,_ in first })
            // Repeated searches shouldn't replace inspected entries with empty placeholders.
            let candidates = result.map { previous[$0.id] ?? $0 }
            catalog = BrewParser.reconcileCatalog(candidates,installed:inventory).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            for item in catalog where item.installed.isEmpty && item.summary.isEmpty && item.available.isEmpty && item.tap.isEmpty {
                inspected.remove(item.id)
            }
            catalogQuery = query; saveCache(); status = "Homebrew ready"
        } catch { if !Task.isCancelled && latestSearch == search && page == .discover { self.error = error.localizedDescription; status = "Search unavailable" } }
    }
    func inspect(_ p: PackageItem, force: Bool = false) async {
        if force { inspected.remove(p.id); detailErrors[p.id] = nil }
        guard !inspected.contains(p.id), !path.isEmpty, plan == nil else { return }
        if busy || inspecting != nil { requestedInspection = p; return }
        requestedInspection = nil
        inspecting = p.id; detailErrors[p.id] = nil
        let generation = detailGeneration, installation = path, r = runner
        defer {
            inspecting = nil
            if let next = requestedInspection, plan == nil { requestedInspection = nil; let installation = path; Task { if path == installation { await inspect(next) } } }
        }
        do {
            let data = try await r.run(["info","--json=v2",p.kind.flag,p.token])
            guard installation == path, generation == detailGeneration else { return }
            guard var item = try BrewParser.inventory(data.data).first(where:{$0.kind == p.kind}) else { throw BrewError.malformed }
            // Preserve the selected identity even when Homebrew returns a qualified name.
            item.token = p.token
            if let i = inventory.firstIndex(where:{$0.id == p.id}) {
                if item.installed.isEmpty { item.installed = inventory[i].installed }
                item.outdated = inventory[i].outdated; inventory[i] = item
            }
            if let i = catalog.firstIndex(where:{$0.id == p.id}) { catalog[i] = item }
            if !item.installed.isEmpty {
                let result = try await r.run([p.kind == .formula ? "--cellar" : "--caskroom",p.token])
                let location = result.stdout.trimmingCharacters(in:.whitespacesAndNewlines)
                guard location.hasPrefix("/") else { throw BrewError.malformed }
                var text = location
                if FileManager.default.fileExists(atPath:location) {
                    let size = try await BrewRunner(path:"/usr/bin/du").run(["-sh",location])
                    text += "\n" + (size.stdout.split(separator:"\t").first.map(String.init) ?? "")
                }
                guard installation == path, generation == detailGeneration else { return }
                detail[p.id] = text
            }
            inspected.insert(p.id)
        } catch { if installation == path, generation == detailGeneration { detailErrors[p.id] = error.localizedDescription } }
    }
    func loadManagement(_ p: Page) async {
        guard [.services,.taps,.maintenance].contains(p), plan == nil, !path.isEmpty else { return }
        if busy { pendingManagement = p; return }; busy = true; defer { finishWork() }
        do {
            switch p {
            case .services:
                let data = try await runner.run(["services","list","--json"])
                guard let rows = try JSONSerialization.jsonObject(with:data.data) as? [[String:Any]] else { throw BrewError.malformed }
                services = rows.compactMap { row in
                    guard let name = row["name"] as? String, BrewParser.validName(name) else { return nil }
                    return Service(name:name,status:row["status"] as? String ?? "unknown")
                }
            case .taps:
                taps = try await runner.run(["tap"]).stdout.split(whereSeparator: \.isNewline).map(String.init).filter(BrewParser.validTap)
            case .maintenance:
                let cache = try await runner.run(["--cache"]).stdout.trimmingCharacters(in:.whitespacesAndNewlines)
                if cache.hasPrefix("/"), FileManager.default.fileExists(atPath:cache) {
                    let result = try await BrewRunner(path:"/usr/bin/du").run(["-sh",cache])
                    let size = result.stdout.split(separator:"\t").first.map(String.init) ?? "Unknown"
                    storage = size+"\n"+cache
                } else { storage = "Cache not present" }
            default: break
            }
        } catch { self.error = error.localizedDescription }
    }
    func propose(_ action: String,_ items: [PackageItem]) {
        guard !busy, plan == nil else { return }
        if action == "uninstall" {
            guard !items.isEmpty else { return }
            plan = Plan(title:"Uninstall "+(items.count == 1 ? items[0].name : "\(items.count) packages"),message:items.map(\.name).joined(separator:", "),commands:[],destructive:true,uninstallItems:items); return
        }
        do {
            let commands = try items.map { try BrewParser.packageCommand(action,$0) }
            guard !commands.isEmpty else { return }
            let dependents = items.flatMap { item in inventory.filter { $0.dependencies.contains(item.token) || $0.dependencies.contains(item.name) }.map(\.name) }
            let extra = action == "uninstall" && !dependents.isEmpty ? "\nRequired by: " + Set(dependents).sorted().joined(separator:", ") : ""
            plan = Plan(title:action.capitalized+" "+(items.count == 1 ? items[0].name : "\(items.count) packages"),message:items.map(\.name).joined(separator:", ")+extra,commands:commands,destructive:action == "uninstall")
        } catch { self.error = error.localizedDescription }
    }
    func prepareUninstall(_ items:[PackageItem],zap:Bool,dependencies:Bool,cache:Bool) async {
        guard !busy, plan == nil else { return }; busy=true; defer { finishWork() }
        status = "Preparing uninstall review…"
        do {
            let commands = try items.map { try BrewParser.uninstallCommand($0,zap:zap) }
            let selectedIDs = Set(items.map(\.id))
            let dependents = inventory.filter { installed in !selectedIDs.contains(installed.id) && items.contains { installed.dependencies.contains($0.token) || installed.dependencies.contains($0.name) } }
            let followup = try BrewParser.cleanupCommands(items,dependencies:dependencies,cache:cache)
            let r = runner
            var review: [String] = []
            if !dependents.isEmpty { review.append("Required by: "+dependents.map(\.name).joined(separator:", ")) }
            for (item,command) in zip(items,commands) {
                let preview = try await r.run(command+["--dry-run"])
                review.append(item.name+"\n"+preview.stdout+"\n"+preview.stderr)
                if zap && item.kind == .cask {
                    let info = try await r.run(["info","--json=v2","--cask",item.token])
                    review.append("Declared zap data (may include preferences or shared files):\n"+(try BrewParser.zapDeclarations(info.data)))
                }
            }
            if !followup.isEmpty { review.append("After uninstall, Brewlane will preview the requested cleanup and ask for separate confirmation. Unused dependencies may include other orphaned packages.") }
            plan = Plan(title:"Review uninstall",message:review.joined(separator:"\n\n"),commands:commands,destructive:true,afterUninstall:followup)
            status = "Review uninstall"
        } catch { self.error = "Uninstall preview failed; nothing was removed. "+error.localizedDescription; status = "Uninstall preview failed" }
    }
    private func cleanupReview(_ commands:[[String]],runner:BrewRunner) async throws -> Plan {
        var review: [String] = []
        for command in commands {
            let preview = try await runner.run(command+["--dry-run"])
            review.append("brew "+command.joined(separator:" ")+"\n"+preview.stdout+"\n"+preview.stderr)
        }
        return Plan(title:"Review cleanup",message:review.joined(separator:"\n\n"),commands:commands,destructive:true,reviewedCleanup:true)
    }
    func previewCleanup(_ action: String) async {
        guard !busy, plan == nil else { return }; busy = true; defer { finishWork() }
        do {
            let args = action == "autoremove" ? ["autoremove"] : action == "cache" ? ["cleanup","--prune=all"] : ["cleanup"]
            plan = try await cleanupReview([args],runner:runner)
        } catch { self.error = error.localizedDescription }
    }
    func dismissOperationNotice(_ id: UUID) {
        guard operationNoticeID == id, operationCanAutoDismiss, operationSuccess == true else { return }
        operationCanAutoDismiss = false
        operationSummary = ""; operationSuccess = nil; output = ""
    }
    func report(_ command: [String], title: String) async {
        guard !busy, plan == nil else { return }
        operationCanAutoDismiss = false; operationNoticeID = UUID()
        busy = true; status = title; output = ""; operationSummary=title; operationSuccess=nil; defer { finishWork(); status = inventoryFailure ? "Inventory unavailable" : "Homebrew ready" }
        do {
            let result = try await runner.run(command,allowed: ["Homebrew Doctor","Security findings"].contains(title) ? [0,1] : [0])
            output = result.stdout+"\n"+result.stderr
            if title == "Security findings" { guard (try? JSONSerialization.jsonObject(with:result.data)) != nil else { throw BrewError.failed(result.status,result.stderr+"\n"+result.stdout) }; security = output; output = "Coverage: supported formulae only; casks are not scanned.\n"+output }
            operationSuccess = result.status == 0
            operationSummary = result.status == 0 ? title+" completed" : title+" reported findings"
            if title == "Homebrew Doctor",result.status == 0,let line = result.stdout.split(whereSeparator:\.isNewline).first ?? result.stderr.split(whereSeparator:\.isNewline).first { operationSummary = String(line.prefix(180)) }
            record(title,result.status == 0)
        } catch { operationSuccess=false; operationSummary=title+" failed"; self.error = error.localizedDescription; record(title,false) }
    }
    func execute(_ p: Plan) async {
        guard !busy, plan == nil else { return }
        operationCanAutoDismiss = false; operationNoticeID = UUID()
        busy = true; failedPlan=nil; cancelQueue = false; index = 0; output = ""; operationSuccess=nil; operationSummary=p.title; detailGeneration += 1; inspected=[]; detailErrors=[:]; detail=[:]; queue = p.commands.map { $0.prefix(1).joined(separator:" ")+" "+($0.last ?? "") }
        let r = runner
        if p.reviewedCleanup {
            do {
                let fresh = try await cleanupReview(p.commands,runner:r)
                if fresh.message != p.message {
                    plan = fresh; queue=[]; operationSummary="Cleanup preview changed"; operationSuccess=nil; finishWork(); return
                }
            } catch {
                queue=[]; operationSummary="Cleanup preview failed"; operationSuccess=false; self.error=error.localizedDescription; finishWork(); return
            }
        }
        var completed = true
        for (i,args) in p.commands.enumerated() {
            if cancelQueue { completed=false; break }; index = i; status = queue[i]
            do {
                _ = try await r.run(args,captureFullOutput:false,onOutput:{ text in Task { @MainActor in self.output = text } })
                record(queue[i],true,operation:true)
            } catch {
                completed=false; self.error = error.localizedDescription; record(queue[i],false,operation:true)
                if !args.contains("cleanup") && !args.contains("autoremove") && !args.contains("uninstall") { failedPlan = Plan(title:"Retry "+p.title,message:"Review the failed and remaining commands before retrying.",commands:Array(p.commands[i...]),destructive:p.destructive,afterUninstall:p.afterUninstall) }; break
            }
        }
        operationSuccess = completed && !cancelQueue
        operationSummary = cancelQueue ? "Queue stopped" : completed ? p.title+" completed" : p.title+" failed"
        queue = []; status = "Refreshing…"
        do { let current = try await inventoryRefresh(r); status = current ? "Homebrew ready" : "Inventory refreshed; update status unavailable" }
        catch { inventoryFailure = true; updateStatusKnown = false; saveCache(); self.error = error.localizedDescription; status = "Refresh failed" }
        if completed && !cancelQueue && !p.afterUninstall.isEmpty {
            do { plan = try await cleanupReview(p.afterUninstall,runner:r) }
            catch { self.error = "Uninstall completed, but cleanup preview failed. No cleanup was run. "+error.localizedDescription }
        }
        // Only fully completed mutating operations become timed notifications.
        // Reports, retryable failures, refresh failures, and follow-up reviews remain inline.
        operationCanAutoDismiss = completed && !cancelQueue && !inventoryFailure && plan == nil && error == nil
        finishWork()
        if plan == nil { await loadManagement(page) }
    }
    func skipAppUpdate(_ found: Release) {
        defaults.set(found.tag_name,forKey:"skippedAppUpdateVersion")
        if release?.tag_name == found.tag_name { release = nil }
    }
    @discardableResult
    func checkApp(manual: Bool) async -> Release? {
        guard !checkingApp else { return nil }
        if manual { release = nil }
        checkingApp = true; appUpdateStatus = "Checking for updates…"; defer { checkingApp = false }
        do {
            let url = URL(string:"https://api.github.com/repos/sysctrladm/brewlane/releases/latest")!
            var req = URLRequest(url:url,timeoutInterval:15); req.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
            let (data,response) = try await URLSession.shared.data(for:req)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let found = try JSONDecoder().decode(Release.self,from:data)
            guard manual || autoApp else { appUpdateStatus = "Automatic checking disabled"; return nil }
            if !found.prerelease && !found.draft && BrewParser.newer(found.tag_name,than:Self.version) {
                appUpdateStatus = "Brewlane "+found.tag_name+" is available."
                if manual {
                    record("Application update checked",true)
                    return found
                }
                let version = defaults.string(forKey:"noticeVersion")
                let when = defaults.object(forKey:"noticeTime") as? Date ?? .distantPast
                if defaults.string(forKey:"skippedAppUpdateVersion") != found.tag_name &&
                    (version != found.tag_name || Date().timeIntervalSince(when) >= 86400) {
                    release = found; defaults.set(found.tag_name,forKey:"noticeVersion"); defaults.set(Date(),forKey:"noticeTime")
                }
            } else { appUpdateStatus = "You’re using the latest version."; release = nil }
            record("Application update checked",true)
        } catch { appUpdateStatus = "Could not check for updates. "+error.localizedDescription; record("Application update check failed",false) }
        return nil
    }
    func bundle(importing: Bool) {
        guard !busy, plan == nil else { return }
        if importing {
            let panel = NSOpenPanel(); panel.canChooseDirectories = false; panel.allowsMultipleSelection = false
            if panel.runModal() == .OK, let url = panel.url {
                plan = Plan(title:"Import Brewfile",message:"Only import a trusted Brewfile. Brewfiles can execute Ruby code. Existing packages will not be removed.\n"+url.path,commands:[["bundle","install","--no-upgrade","--file="+url.path]])
            }
        } else {
            let panel = NSSavePanel(); panel.nameFieldStringValue = "Brewfile"
            if panel.runModal() == .OK, let url = panel.url { Task { await report(["bundle","dump","--force","--file="+url.path],title:"Export Brewfile") } }
        }
    }
}
