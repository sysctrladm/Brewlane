import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// Pure timing state shared by the operation toast and regression tests.
public struct OperationNoticeCountdown: Equatable, Sendable {
    public static let choices = [5,10,15,30,0]
    public static let defaultSeconds = 10
    public let seconds: Int
    public private(set) var remaining: Double
    public init(seconds: Int) {
        self.seconds = Self.choices.contains(seconds) ? seconds : Self.defaultSeconds
        remaining = Double(self.seconds)
    }
    public var timed: Bool { seconds > 0 }
    public var fraction: Double { timed ? min(1,max(0,remaining / Double(seconds))) : 1 }
    public var expired: Bool { timed && remaining <= 0 }
    public mutating func advance(by elapsed: Double, paused: Bool) {
        guard timed, !paused, elapsed.isFinite, elapsed > 0 else { return }
        remaining = max(0,remaining-elapsed)
    }
    // Keep the existing completion message for operations without a package-specific title.
    public static func title(_ summary: String) -> String {
        guard summary.hasSuffix(" completed") else { return summary }
        let verbs = [("Install ","installed"),("Reinstall ","reinstalled"),("Upgrade ","upgraded")]
        for (prefix,verb) in verbs where summary.hasPrefix(prefix) {
            let name = summary.dropFirst(prefix.count).dropLast(" completed".count)
            if !name.isEmpty { return String(name)+" "+verb }
        }
        return summary
    }
}

public enum Kind: String, Codable, CaseIterable, Sendable {
    case formula, cask
    public var label: String { self == .formula ? "Formula" : "Cask" }
    public var flag: String { "--" + rawValue }
}
public struct PackageItem: Codable, Identifiable, Hashable, Sendable {
    public var id: String { kind.rawValue + ":" + token }
    public var token: String
    public var name: String
    public var kind: Kind
    public var installed: String = ""
    public var available: String = ""
    public var summary: String = ""
    public var homepage: String = ""
    public var tap: String = ""
    public var dependencies: [String] = []
    public var caveats: String = ""
    public var pinned = false
    public var dependency = false
    public var deprecated = false
    public var outdated = false
    public init(token: String, name: String, kind: Kind) {
        self.token = token; self.name = name; self.kind = kind
    }
}
public enum BrewError: LocalizedError {
    case invalidName, missing, malformed, timedOut, failed(Int32, String)
    public var errorDescription: String? {
        switch self {
        case .invalidName: return "Invalid package or tap name."
        case .missing: return "Homebrew was not found. Choose an existing brew executable in Settings."
        case .malformed: return "Homebrew returned unexpected data."
        case .timedOut: return "The read-only command timed out. Try refreshing again."
        case .failed(let code, let output): return "Homebrew exited with status \(code).\n" + String(output.suffix(6000))
        }
    }
}
public enum BrewParser {
    static func string(_ value: Any?) -> String { value as? String ?? "" }
    static func strings(_ value: Any?) -> [String] { value as? [String] ?? [] }
    public static func inventory(_ data: Data) throws -> [PackageItem] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let formulae = root["formulae"] as? [[String: Any]],
              let casks = root["casks"] as? [[String: Any]] else { throw BrewError.malformed }
        var items: [PackageItem] = []
        for (kind, rows) in [(Kind.formula, formulae), (.cask, casks)] {
            for row in rows {
                let key = kind == .formula ? "full_name" : "full_token"
                let short = string(row[kind == .formula ? "name" : "token"])
                let token = string(row[key]).isEmpty ? short : string(row[key])
                guard validName(token) else { continue }
                var p = PackageItem(token: token, name: kind == .cask ? (strings(row["name"]).first ?? short) : short, kind: kind)
                if kind == .formula {
                    let versions = row["installed"] as? [[String: Any]] ?? []
                    p.installed = versions.map { string($0["version"]) }.filter { !$0.isEmpty }.joined(separator: ", ")
                    p.dependency = !versions.isEmpty && versions.allSatisfy { ($0["installed_on_request"] as? Bool) == false && ($0["installed_as_dependency"] as? Bool) == true }
                    p.available = string((row["versions"] as? [String: Any])?["stable"])
                    let revision = row["revision"] as? Int ?? 0
                    if revision > 0 && !p.available.isEmpty { p.available += "_\(revision)" }
                    p.dependencies = strings(row["dependencies"])
                } else {
                    p.installed = string(row["installed"])
                    if p.installed.isEmpty { p.installed = strings(row["installed"]).joined(separator: ", ") }
                    p.available = string(row["version"])
                    if let deps = row["depends_on"] as? [String: Any] { p.dependencies = strings(deps["formula"]) + strings(deps["cask"]) }
                }
                p.summary = string(row["desc"]); p.homepage = string(row["homepage"]); p.tap = string(row["tap"])
                p.caveats = string(row["caveats"]); p.pinned = row["pinned"] as? Bool ?? false
                p.deprecated = (row["deprecated"] as? Bool ?? false) || (row["disabled"] as? Bool ?? false)
                p.outdated = row["outdated"] as? Bool ?? false
                items.append(p)
            }
        }
        return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    public static func installedInventory(_ data: Data) throws -> [PackageItem] {
        let items = try inventory(data).filter { !$0.installed.isEmpty }
        var seen = Set<String>()
        return items.filter { seen.insert($0.id).inserted }
    }
    // brew list --versions is an independent view of installed formulae/casks.
    // It can recover inventory when info JSON fails or omits an installed item.
    public static func listedInventory(_ output: String, kind: Kind) throws -> [PackageItem] {
        try output.split(whereSeparator: \.isNewline).map { line in
            let parts = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard let token = parts.first, validName(token), parts.count > 1 else { throw BrewError.malformed }
            var item = PackageItem(token:token,name:token.split(separator:"/").last.map(String.init) ?? token,kind:kind)
            item.installed = parts.dropFirst().joined(separator:", ")
            return item
        }
    }
    public static func mergeInstalled(_ details: [PackageItem], listed: [PackageItem]) -> [PackageItem] {
        var items = details
        var identities = Set(details.map(\.id))
        var shortCounts = Dictionary(grouping:details) { $0.kind.rawValue + ":" + shortToken($0.token) }.mapValues { $0.count }
        for candidate in listed {
            let key = candidate.kind.rawValue + ":" + shortToken(candidate.token)
            let qualified = !candidate.token.contains("/") && shortCounts[key] == 1
            if !identities.contains(candidate.id) && !qualified {
                items.append(candidate)
                identities.insert(candidate.id)
                shortCounts[key,default:0] += 1
            }
        }
        return items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    private static func shortToken(_ token: String) -> String {
        token.split(separator:"/").last.map(String.init) ?? token
    }

    // Exact identity wins. An unqualified catalog token may refer to a tapped
    // installation only when there is exactly one matching package of its kind.
    public static func reconcileCatalog(_ catalog: [PackageItem], installed: [PackageItem]) -> [PackageItem] {
        let exact = Dictionary(installed.map { ($0.id,$0) },uniquingKeysWith:{ first,_ in first })
        let short = Dictionary(grouping:installed) { $0.kind.rawValue + ":" + shortToken($0.token) }
        var seen = Set<String>()
        return catalog.compactMap { original in
            let candidates = original.token.contains("/") ? [] : short[original.id] ?? []
            var item = exact[original.id] ?? (candidates.count == 1 ? candidates.first : nil) ?? original
            if exact[item.id] == nil {
                item.installed = ""; item.outdated = false; item.pinned = false; item.dependency = false
            }
            return seen.insert(item.id).inserted ? item : nil
        }
    }

    public static func applyOutdated(_ data: Data, to items: inout [PackageItem]) throws {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let f = root["formulae"] as? [[String: Any]], let c = root["casks"] as? [[String: Any]] else { throw BrewError.malformed }
        let shortCounts = Dictionary(grouping:items) { $0.kind.rawValue + ":" + shortToken($0.token) }.mapValues { $0.count }
        // Index rows once instead of scanning every outdated row for every package.
        var byID: [String:[String:Any]] = [:]
        for (kind,rows) in [(Kind.formula,f),(.cask,c)] {
            for row in rows {
                let full = string(row["full_name"]).isEmpty ? string(row["full_token"]) : string(row["full_name"])
                let name = string(row["name"]).isEmpty ? string(row["token"]) : string(row["name"])
                let token = full.isEmpty ? name : full
                let id = kind.rawValue + ":" + token
                if !token.isEmpty && byID[id] == nil { byID[id] = row }
            }
        }
        for i in items.indices {
            let p = items[i]
            let key = p.kind.rawValue + ":" + shortToken(p.token)
            let row = byID[p.id] ?? (shortCounts[key] == 1 ? byID[key] : nil)
            items[i].outdated = row != nil
            if let row, let version = row["current_version"] as? String { items[i].available = version }
        }
    }
    public static func validName(_ name: String) -> Bool {
        name.range(of: #"\A[A-Za-z0-9][A-Za-z0-9+_.@-]*(/[A-Za-z0-9][A-Za-z0-9+_.@-]*){0,2}\z"#, options: .regularExpression) != nil
    }
    public static func validTap(_ name: String) -> Bool { validName(name) && name.split(separator: "/").count == 2 }
    public static func newer(_ remote: String, than local: String) -> Bool {
        func parse(_ value: String) -> [Int]? {
            let s = value.hasPrefix("v") ? String(value.dropFirst()) : value
            let parts = s.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
            let n = parts.compactMap { Int($0) }; return n.count == 3 ? n : nil
        }
        guard let a = parse(remote), let b = parse(local) else { return false }
        return b.lexicographicallyPrecedes(a)
    }
    public static func uninstallCommand(_ item: PackageItem,zap: Bool) throws -> [String] {
        let command = try packageCommand("uninstall",item)
        return zap && item.kind == .cask ? ["uninstall","--cask","--zap",item.token] : command
    }
    public static func cleanupCommands(_ items: [PackageItem],dependencies: Bool,cache: Bool) throws -> [[String]] {
        guard items.allSatisfy({validName($0.token)}) else { throw BrewError.invalidName }
        var commands: [[String]] = []
        if cache {
            for token in Set(items.map(\.token)).sorted() { commands.append(["cleanup","--scrub","--prune=all",token]) }
        }
        if dependencies { commands.append(["autoremove"]) }
        return commands
    }
    public static func zapDeclarations(_ data: Data) throws -> String {
        guard let root = try JSONSerialization.jsonObject(with:data) as? [String:Any],
              let casks = root["casks"] as? [[String:Any]], !casks.isEmpty else { throw BrewError.malformed }
        let zaps = casks.flatMap { ($0["artifacts"] as? [[String:Any]] ?? []).compactMap { $0["zap"] } }
        guard !zaps.isEmpty else { return "No zap declarations returned by Homebrew." }
        return String(decoding:try JSONSerialization.data(withJSONObject:zaps,options:[.prettyPrinted,.sortedKeys]),as:UTF8.self)
    }
    public static func packageCommand(_ action: String, _ item: PackageItem) throws -> [String] {
        guard validName(item.token), ["install","upgrade","reinstall","uninstall","pin","unpin"].contains(action),
              !(["pin","unpin"].contains(action) && item.kind == .cask) else { throw BrewError.invalidName }
        return ["pin","unpin"].contains(action) ? [action,item.token] : [action,item.kind.flag,item.token]
    }
}
public struct CommandResult: Sendable {
    public var status: Int32
    public var stdout: String
    public var stderr: String
    public var data: Data { Data(stdout.utf8) }
}
public struct BrewRunner: Sendable {
    public var path: String
    public var proxy: String
    public init(path: String, proxy: String = "") { self.path = path; self.proxy = proxy }
    public static func detected() -> [String] {
        #if arch(arm64)
        let paths = ["/opt/homebrew/bin/brew","/usr/local/bin/brew"]
        #else
        let paths = ["/usr/local/bin/brew","/opt/homebrew/bin/brew"]
        #endif
        return paths.filter { FileManager.default.isExecutableFile(atPath: $0) }
    }
    public func run(_ arguments: [String], allowed: Set<Int32> = [0], timeout: TimeInterval? = nil, captureFullOutput: Bool = true, onOutput: (@Sendable (String) -> Void)? = nil) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    guard self.path.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: self.path) else { throw BrewError.missing }
                    let fm = FileManager.default
                    let directory = fm.temporaryDirectory.appendingPathComponent("brewlane-" + UUID().uuidString)
                    try fm.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                    defer { try? fm.removeItem(at: directory) }
                    let out = directory.appendingPathComponent("stdout"), err = directory.appendingPathComponent("stderr")
                    fm.createFile(atPath: out.path, contents: nil); fm.createFile(atPath: err.path, contents: nil)
                    let oh = try FileHandle(forWritingTo: out), eh = try FileHandle(forWritingTo: err)
                    defer { try? oh.close(); try? eh.close() }
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: self.path)
                    process.arguments = arguments
                    var env = ProcessInfo.processInfo.environment
                    env["PATH"] = URL(fileURLWithPath: self.path).deletingLastPathComponent().path + ":/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
                    env["HOMEBREW_NO_AUTO_UPDATE"] = "1"; env["HOMEBREW_NO_INSTALL_CLEANUP"] = "1"; env["HOMEBREW_NO_ANALYTICS"] = "1"; env["HOMEBREW_NO_COLOR"] = "1"; env["NONINTERACTIVE"] = "1"; env["HOMEBREW_NO_EMOJI"] = "1"; env["TERM"] = "dumb"
                    if ["uninstall","cleanup"].contains(arguments.first ?? "") { env["HOMEBREW_NO_AUTOREMOVE"] = "1" }
                    if !self.proxy.isEmpty { for k in ["http_proxy","https_proxy","HTTP_PROXY","HTTPS_PROXY"] { env[k] = self.proxy } }
                    process.environment = env; process.standardInput = FileHandle.nullDevice
                    process.standardOutput = oh; process.standardError = eh
                    try process.run()
                    // Read only newly appended bytes, keeping a bounded display tail.
                    let or = try FileHandle(forReadingFrom:out), er = try FileHandle(forReadingFrom:err)
                    defer { try? or.close(); try? er.close() }
                    var tail = Data()
                    // The writer can accumulate megabytes between polls. Seek directly to
                    // the latest bytes instead of allocating all appended output.
                    func readTail(_ handle: FileHandle, limit: UInt64 = 65536) throws -> Data {
                        let previous = try handle.offset()
                        let end = try handle.seekToEnd()
                        let start = max(min(previous,end),end > limit ? end-limit : 0)
                        try handle.seek(toOffset:start)
                        guard end > start else { return Data() }
                        return try handle.read(upToCount:Int(end-start)) ?? Data()
                    }
                    var deadline = timeout.map { ProcessInfo.processInfo.systemUptime + $0 }
                    if deadline == nil && (arguments.contains("--dry-run") || ["info","list","outdated","search","formulae","casks","--cache","--cellar","--caskroom","doctor","vulns"].contains(arguments.first ?? "") || arguments == ["services","list","--json"] || arguments == ["tap"] || self.path == "/usr/bin/du") {
                        deadline = ProcessInfo.processInfo.systemUptime + 120
                    }
                    var timedOut = false
                    while process.isRunning {
                        if let deadline, ProcessInfo.processInfo.systemUptime >= deadline {
                            timedOut = true; process.terminate(); break
                        }
                        if let onOutput {
                            let a = (try? readTail(or)) ?? Data(), b = (try? readTail(er)) ?? Data()
                            if !a.isEmpty || !b.isEmpty {
                                tail.append(a); tail.append(b)
                                if tail.count > 65536 { tail = Data(tail.suffix(65536)) }
                                onOutput(String(decoding:tail,as:UTF8.self))
                            }
                        }
                        Thread.sleep(forTimeInterval: 0.35)
                    }
                    if timedOut {
                        // Read-only checks can be killed if they ignore SIGTERM.
                        let grace = ProcessInfo.processInfo.systemUptime + 3
                        while process.isRunning && ProcessInfo.processInfo.systemUptime < grace { Thread.sleep(forTimeInterval:0.1) }
                        if process.isRunning { kill(process.processIdentifier,SIGKILL) }
                        process.waitUntilExit(); throw BrewError.timedOut
                    }
                    process.waitUntilExit()
                    func captured(_ url: URL, handle: FileHandle) throws -> String {
                        if captureFullOutput { return String(decoding:try Data(contentsOf:url),as:UTF8.self) }
                        try handle.seek(toOffset:0)
                        return String(decoding:try readTail(handle),as:UTF8.self)
                    }
                    let result = CommandResult(status:process.terminationStatus,stdout:try captured(out,handle:or),stderr:try captured(err,handle:er))
                    onOutput?(String((result.stdout + "\n" + result.stderr).suffix(16000)))
                    guard allowed.contains(result.status) else { throw BrewError.failed(result.status, result.stderr + "\n" + result.stdout) }
                    continuation.resume(returning: result)
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
}
