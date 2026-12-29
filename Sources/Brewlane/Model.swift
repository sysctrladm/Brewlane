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
}
struct Plan: Identifiable {
    var id = UUID(); var title: String; var message: String; var commands: [[String]]; var destructive = false
}
@MainActor final class Model: ObservableObject {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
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
    private var pendingManagement: Page?
    @Published var output = ""
    @Published var error: String?
    @Published var plan: Plan?
    @Published var failedPlan: Plan?
    @Published var release: Release?
    @Published var queue: [String] = []
    @Published var index = 0
    @Published var cancelQueue = false
    @Published var notes: [String:String] = [:]
    @Published var security = ""
    @Published var detail: [String:String] = [:]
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
    @Published var greedy: Bool
    @Published var startupPage: String
    @Published var retention: Int
    @Published var launchAtLogin: Bool
    private let defaults = UserDefaults.standard
    private var started = false
    private var checkingApp = false
    private var lastAppCheck = Date.distantPast
    private var lastPackageCheck = Date.distantPast
    private let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Brewlane", isDirectory: true)
    var paths: [String] { Array(Set(BrewRunner.detected() + (path.isEmpty ? [] : [path]))).sorted() }
    var runner: BrewRunner { BrewRunner(path: path, proxy: proxy == "System" ? systemProxy() : proxy) }
    var updates: [PackageItem] { inventory.filter(\.outdated) }
    init() {
        let d = UserDefaults.standard
        d.register(defaults: ["appearance":"System","proxy":"System","autoApp":true,"interval":24,"hideDependencies":true,"logging":true,"notifications":true,"startupPage":"Installed","retention":7])
        let saved = d.string(forKey:"path") ?? ""
        path = FileManager.default.isExecutableFile(atPath:saved) ? saved : BrewRunner.detected().first ?? ""
        proxy = d.string(forKey:"proxy") ?? "System"; appearance = d.string(forKey:"appearance") ?? "System"
        menuBar = d.bool(forKey:"menuBar"); autoApp = d.bool(forKey:"autoApp"); interval = d.integer(forKey:"interval")
        hideDependencies = d.bool(forKey:"hideDependencies"); logging = d.bool(forKey:"logging"); notifications = d.bool(forKey:"notifications")
        greedy = d.bool(forKey:"greedy"); startupPage = d.string(forKey:"startupPage") ?? "Installed"; retention = d.integer(forKey:"retention")
        launchAtLogin = SMAppService.mainApp.status == .enabled
        page = Page(rawValue: startupPage) ?? .installed
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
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
        pruneLogs()
    }
    func applyAppearance() {
        let target = appearance == "System" ? nil : NSAppearance(named: appearance == "Dark" ? .darkAqua : .aqua)
        if NSApp.appearance?.name != target?.name { NSApp.appearance = target }
    }
    func applyDockIcon(dark: Bool) {
        if let location = Bundle.main.url(forResource:dark ? "IconDark" : "IconLight",withExtension:"png"),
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
        path = value; saveSettings(); inventoryLoaded = false; inventoryFailure = false; updateStatusKnown = false; catalogQuery = nil; inventory = []; catalog = []; services = []; taps = []; checked = nil; detail = [:]; security = ""; storage = ""; loadCache()
        Task { await refresh(); await loadManagement(page); if page == .discover { await discover("") } }
    }
    private var key: String { Data(path.utf8).base64EncodedString().replacingOccurrences(of:"/",with:"_") }
    private func loadCache() {
        if let cache = read("cache-"+key+".json",as:Cache.self) {
            inventory = cache.inventory; catalog = cache.catalog; checked = cache.checked
            inventoryLoaded = cache.checked != nil || !cache.inventory.isEmpty
            updateStatusKnown = cache.checked != nil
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
    private func saveCache() { write(Cache(inventory:inventory,catalog:catalog,checked:checked),"cache-"+key+".json") }
    func note(_ item: PackageItem, _ value: String) { notes[key+item.id] = value; write(notes,"notes.json") }
    func note(_ item: PackageItem) -> String { notes[key+item.id] ?? "" }
    func pruneLogs() {
        let cutoff = Date().addingTimeInterval(-Double(retention)*86400)
        if let old = read("logs.json",as:[Event].self) { write(Array(old.filter { $0.time >= cutoff }.suffix(2000)),"logs.json") }
    }
    func record(_ title: String, _ success: Bool, operation: Bool = false) {
        let event = Event(title:title,success:success)
        if operation { history.insert(event,at:0); history = Array(history.prefix(1000)); write(history,"history.json") }
        if logging { var events = read("logs.json",as:[Event].self) ?? []; events.append(operation ? Event(title:"Package or management operation",success:success) : event); write(Array(events.suffix(2000)),"logs.json"); pruneLogs() }
    }
    func logText() -> String {
        (read("logs.json",as:[Event].self) ?? []).map { "\($0.time.formatted())  \($0.success ? "INFO" : "ERROR")  \($0.title)" }.joined(separator:"\n")
    }
    func clearLogs() { write([Event](),"logs.json") }
    func start(verification: Bool = false) async {
        guard !started else { return }; started = true
        pruneLogs(); record("Brewlane started",true)
        if !path.isEmpty { await refresh(); if page == .discover { await discover("") } else { await loadManagement(page) } } else { status = "Homebrew not found" }
        if verification { return }
        if autoApp { Task { await checkApp(manual:false) } }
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
        if let query = pendingSearch { pendingSearch = nil; if page == .discover { Task { await discover(query) } } }
        if let p = pendingManagement { pendingManagement = nil; if page == p { Task { await loadManagement(p) } } }
    }
    func tick() async {
        if autoApp && Date().timeIntervalSince(lastAppCheck) >= 86400 { await checkApp(manual:false) }
        if !path.isEmpty && interval > 0 && Date().timeIntervalSince(lastPackageCheck) >= Double(interval)*3600 { await refresh(updateMetadata:true) }
    }
    private func inventoryRefresh(_ r: BrewRunner) async throws -> Bool {
        var result: [PackageItem] = []
        var infoError: Error?
        do {
            result = try BrewParser.installedInventory((try await r.run(["info","--json=v2","--installed"])).data)
        } catch { infoError = error }
        // Publish valid details immediately; use independent list commands to catch
        // missing rows and recover on JSON errors. Never report a failed query as empty.
        if infoError == nil && !result.isEmpty { inventory = result; inventoryLoaded = true; inventoryFailure = false; saveCache() }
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
        inventory = result; inventoryLoaded = true; inventoryFailure = false; saveCache()
        var args = ["outdated","--json=v2"]; if greedy { args.append("--greedy") }
        do { try BrewParser.applyOutdated((try await r.run(args,allowed:[0,1])).data,to:&result) }
        catch {
            updateStatusKnown = false
            record("Outdated query failed; inventory flags retained",false)
            inventory = result; saveCache(); return false
        }
        inventory = result; checked = Date(); updateStatusKnown = true; saveCache(); return true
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
                if (try? await center.requestAuthorization(options:[.alert,.sound,.badge])) == true {
                    let n = UNMutableNotificationContent(); n.title = "Brewlane"; n.body = "\(updates.count) package updates available"
                    try? await center.add(UNNotificationRequest(identifier:"package-updates",content:n,trigger:nil))
                }
            }
        } catch { inventoryFailure = true; status = "Inventory unavailable"; self.error = error.localizedDescription; record("Inventory refresh failed",false) }
    }
    func discover(_ search: String) async {
        guard !path.isEmpty else { return }
        if busy { pendingSearch = search; return }; pendingSearch = nil; busy = true; status = "Searching packages…"; defer { finishWork() }
        do {
            let query = search.trimmingCharacters(in:.whitespacesAndNewlines)
            guard query.isEmpty || !query.hasPrefix("-") else { throw BrewError.invalidName }
            var result: [PackageItem] = []
            for k in Kind.allCases {
                let a = query.isEmpty ? [k == .formula ? "formulae" : "casks"] : ["search",k.flag,query]
                let response = try await runner.run(a,allowed:[0,1])
                for token in response.stdout.split(whereSeparator: \.isNewline).filter({ !$0.hasPrefix("==>") }).flatMap({ $0.split(whereSeparator: \.isWhitespace) }).map(String.init) where BrewParser.validName(token) {
                    let p = PackageItem(token:token,name:token,kind:k)
                    result.append(inventory.first(where:{$0.id == p.id}) ?? p)
                }
            }
            var seen = Set<String>(); catalog = result.filter { seen.insert($0.id).inserted }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            catalogQuery = query; saveCache(); status = "Homebrew ready"
        } catch { self.error = error.localizedDescription; status = "Search unavailable" }
    }
    func inspect(_ p: PackageItem) async {
        guard !busy else { return }; busy = true; defer { finishWork() }
        do {
            let r = runner
            let data = try await r.run(["info","--json=v2",p.kind.flag,p.token])
            if let item = try BrewParser.inventory(data.data).first {
                if let i = catalog.firstIndex(where:{$0.id == p.id}) { catalog[i] = item }
                if let i = inventory.firstIndex(where:{$0.id == p.id}) {
                    var enriched = item; enriched.outdated = inventory[i].outdated; inventory[i] = enriched
                }
            }
            if !p.installed.isEmpty {
                let result = try await r.run([p.kind == .formula ? "--cellar" : "--caskroom",p.token])
                let location = result.stdout.trimmingCharacters(in:.whitespacesAndNewlines)
                var text = location
                if FileManager.default.fileExists(atPath:location) {
                    let size = try await BrewRunner(path:"/usr/bin/du").run(["-sh",location])
                    text += "\n" + (size.stdout.split(separator:"\t").first.map(String.init) ?? "")
                }
                detail[p.id] = text
            }
        } catch { self.error = error.localizedDescription }
    }
    func loadManagement(_ p: Page) async {
        guard [.services,.taps,.maintenance].contains(p), !path.isEmpty else { return }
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
                    storage = try await BrewRunner(path:"/usr/bin/du").run(["-sh",cache]).stdout
                } else { storage = "Cache not present" }
            default: break
            }
        } catch { self.error = error.localizedDescription }
    }
    func propose(_ action: String,_ items: [PackageItem]) {
        do {
            let commands = try items.map { try BrewParser.packageCommand(action,$0) }
            guard !commands.isEmpty else { return }
            let dependents = items.flatMap { item in inventory.filter { $0.dependencies.contains(item.token) || $0.dependencies.contains(item.name) }.map(\.name) }
            let extra = action == "uninstall" && !dependents.isEmpty ? "\nRequired by: " + Set(dependents).sorted().joined(separator:", ") : ""
            plan = Plan(title:action.capitalized+" "+(items.count == 1 ? items[0].name : "\(items.count) packages"),message:items.map(\.name).joined(separator:", ")+extra,commands:commands,destructive:action == "uninstall")
        } catch { self.error = error.localizedDescription }
    }
    func previewCleanup(_ action: String) async {
        guard !busy else { return }; busy = true; defer { finishWork() }
        do {
            let args = action == "autoremove" ? ["autoremove"] : action == "cache" ? ["cleanup","--prune=all"] : ["cleanup"]
            let preview = try await runner.run(args+["--dry-run"])
            plan = Plan(title:"Review cleanup",message:preview.stdout+"\n"+preview.stderr,commands:[args],destructive:true)
        } catch { self.error = error.localizedDescription }
    }
    func report(_ command: [String], title: String) async {
        guard !busy else { return }; busy = true; status = title; output = ""; defer { finishWork(); status = inventoryFailure ? "Inventory unavailable" : "Homebrew ready" }
        do {
            let result = try await runner.run(command,allowed: ["Homebrew Doctor","Security findings"].contains(title) ? [0,1] : [0])
            output = result.stdout+"\n"+result.stderr
            if title == "Security findings" { guard (try? JSONSerialization.jsonObject(with:result.data)) != nil else { throw BrewError.failed(result.status,result.stderr+"\n"+result.stdout) }; security = output; output = "Coverage: supported formulae only; casks are not scanned.\n"+output }
            record(title,result.status == 0)
        } catch { self.error = error.localizedDescription; record(title,false) }
    }
    func execute(_ p: Plan) async {
        guard !busy else { return }
        busy = true; failedPlan=nil; cancelQueue = false; index = 0; output = ""; queue = p.commands.map { $0.prefix(1).joined(separator:" ")+" "+($0.last ?? "") }
        let r = runner
        for (i,args) in p.commands.enumerated() {
            if cancelQueue { break }; index = i; status = queue[i]
            do {
                _ = try await r.run(args,onOutput:{ text in Task { @MainActor in self.output = text } })
                record(queue[i],true,operation:true)
            } catch {
                self.error = error.localizedDescription; record(queue[i],false,operation:true)
                if !args.contains("cleanup") && !args.contains("autoremove") { failedPlan = Plan(title:"Retry "+p.title,message:"Review the failed and remaining commands before retrying.",commands:Array(p.commands[i...]),destructive:p.destructive) }; break
            }
        }
        queue = []; status = "Refreshing…"
        do { let current = try await inventoryRefresh(r); status = current ? "Homebrew ready" : "Inventory refreshed; update status unavailable" }
        catch { inventoryFailure = true; self.error = error.localizedDescription; status = "Refresh failed" }
        finishWork()
        await loadManagement(page)
    }
    func checkApp(manual: Bool) async {
        guard !checkingApp else { return }; checkingApp = true; lastAppCheck = Date(); defer { checkingApp = false }
        do {
            let url = URL(string:"https://api.github.com/repos/sysctrladm/brewlane/releases/latest")!
            var req = URLRequest(url:url,timeoutInterval:15); req.setValue("application/vnd.github+json",forHTTPHeaderField:"Accept")
            let (data,response) = try await URLSession.shared.data(for:req)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let found = try JSONDecoder().decode(Release.self,from:data)
            if !found.prerelease && !found.draft && BrewParser.newer(found.tag_name,than:Self.version) {
                let version = defaults.string(forKey:"noticeVersion")
                let when = defaults.object(forKey:"noticeTime") as? Date ?? .distantPast
                if manual || version != found.tag_name || Date().timeIntervalSince(when) >= 86400 {
                    release = found; defaults.set(found.tag_name,forKey:"noticeVersion"); defaults.set(Date(),forKey:"noticeTime")
                }
            } else if manual { error = "Brewlane is up to date." }
            record("Application update checked",true)
        } catch { if manual { self.error = "Could not check for application updates: "+error.localizedDescription }; record("Application update check failed",false) }
    }
    func bundle(importing: Bool) {
        guard !busy else { return }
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
