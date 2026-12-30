import XCTest
import Foundation
@testable import BrewlaneCore

final class CoreTests: XCTestCase {
    func testOperationNoticeCountdown() {
        var timer = OperationNoticeCountdown(seconds:10)
        timer.advance(by:4,paused:false)
        XCTAssertEqual(timer.fraction,0.6,accuracy:0.0001)
        timer.advance(by:60,paused:true)
        XCTAssertEqual(timer.remaining,6)
        timer.advance(by:6,paused:false)
        XCTAssertTrue(timer.expired)
        XCTAssertEqual(timer.fraction,0)
        var never = OperationNoticeCountdown(seconds:0)
        never.advance(by:100,paused:false)
        XCTAssertFalse(never.expired)
        XCTAssertEqual(never.fraction,1)
        XCTAssertEqual(OperationNoticeCountdown(seconds:42).seconds,10)
        XCTAssertEqual(OperationNoticeCountdown.title("Install pi-coding-agent completed"),"pi-coding-agent installed")
        XCTAssertEqual(OperationNoticeCountdown.title("Upgrade 2 packages completed"),"2 packages upgraded")
        XCTAssertEqual(OperationNoticeCountdown.title("Review cleanup completed"),"Review cleanup completed")
    }

    func testVersions() {
        XCTAssertTrue(BrewParser.newer("v0.1.10",than:"0.1.8"))
        XCTAssertFalse(BrewParser.newer("0.1.0",than:"0.1.0"))
        XCTAssertFalse(BrewParser.newer("0.1.2-beta",than:"0.1.0"))
        XCTAssertFalse(BrewParser.newer("0.0.8",than:"0.1.0"))
    }
    func testArguments() throws {
        XCTAssertTrue(BrewParser.validName("postgresql@17"))
        XCTAssertTrue(BrewParser.validName("vendor/tools/my-package"))
        for name in ["--force","foo;touch","a b","a/../b","/bin/sh","foo\nbar"] { XCTAssertFalse(BrewParser.validName(name),name) }
        XCTAssertTrue(BrewParser.validTap("homebrew/core"))
        XCTAssertFalse(BrewParser.validTap("homebrew/core/foo"))
        let p = PackageItem(token:"jq",name:"jq",kind:.formula)
        XCTAssertEqual(try BrewParser.packageCommand("uninstall",p),["uninstall","--formula","jq"])
        XCTAssertThrowsError(try BrewParser.packageCommand("uninstall",PackageItem(token:"--force",name:"bad",kind:.formula)))
        XCTAssertThrowsError(try BrewParser.packageCommand("pin",PackageItem(token:"test",name:"test",kind:.cask)))
    }
    func testUninstallAndCleanupCommands() throws {
        let cask = PackageItem(token:"example",name:"Example",kind:.cask)
        let formula = PackageItem(token:"jq",name:"jq",kind:.formula)
        XCTAssertEqual(try BrewParser.uninstallCommand(cask,zap:true),["uninstall","--cask","--zap","example"])
        XCTAssertEqual(try BrewParser.uninstallCommand(cask,zap:false),["uninstall","--cask","example"])
        XCTAssertEqual(try BrewParser.uninstallCommand(formula,zap:true),["uninstall","--formula","jq"])
        XCTAssertEqual(try BrewParser.cleanupCommands([cask,formula],dependencies:true,cache:true),[["cleanup","--scrub","--prune=all","example"],["cleanup","--scrub","--prune=all","jq"],["autoremove"]])
        XCTAssertEqual(try BrewParser.cleanupCommands([formula],dependencies:false,cache:false),[])
        XCTAssertThrowsError(try BrewParser.cleanupCommands([PackageItem(token:"--force",name:"bad",kind:.formula)],dependencies:true,cache:true))
        let zap = try BrewParser.zapDeclarations(Data(#"{"casks":[{"artifacts":[{"zap":[{"trash":["~/Library/Preferences/example.plist"]}]}]}]}"#.utf8))
        XCTAssertTrue(zap.contains("example.plist"))
        XCTAssertThrowsError(try BrewParser.zapDeclarations(Data("{}".utf8)))
    }
    func testReadOnlyTimeout() async throws {
        do {
            _ = try await BrewRunner(path:"/bin/sleep").run(["10"],timeout:0.1)
            XCTFail("Expected timeout")
        } catch BrewError.timedOut { }
        catch { XCTFail("Unexpected error: "+error.localizedDescription) }
    }
    func testInventoryAndOutdated() throws {
        let json = """
        {"formulae":[{"full_name":"jq","name":"jq","installed":[{"version":"1.7","installed_on_request":true}],"versions":{"stable":"1.8"},"revision":1,"dependencies":["oniguruma"],"pinned":false},{"name":"oniguruma","installed":[{"version":"1","installed_on_request":false,"installed_as_dependency":true}]}],"casks":[{"token":"test","name":["Test App"],"installed":"1","version":"2","depends_on":{"formula":["jq"]}}]}
        """
        var p = try BrewParser.inventory(Data(json.utf8))
        XCTAssertEqual(p.count,3)
        XCTAssertEqual(p.first{$0.token=="jq"}?.available,"1.8_1")
        XCTAssertEqual(p.first{$0.token=="test"}?.installed,"1")
        XCTAssertEqual(p.first{$0.token=="oniguruma"}?.dependency,true)
        try BrewParser.applyOutdated(Data(#"{"formulae":[{"name":"jq","current_version":"1.8_1"}],"casks":[{"name":"test","current_version":"2"}]}"#.utf8),to:&p)
        XCTAssertEqual(p.filter(\.outdated).count,2)
        XCTAssertThrowsError(try BrewParser.inventory(Data("{}".utf8)))
    }
    func testInstalledInventoryIncludesDependenciesAndDeduplicates() throws {
        let json = """
        {"formulae":[{"name":"dep","full_name":"dep","installed":[{"version":"1","installed_on_request":false,"installed_as_dependency":true}]},{"name":"dep","installed":[{"version":"1"}]},{"name":"uninstalled","installed":[]}],"casks":[{"token":"example","name":["Example"],"installed":["2"]},{"token":"missing","installed":null}]}
        """
        let result = try BrewParser.installedInventory(Data(json.utf8))
        XCTAssertEqual(Set(result.map(\.id)),Set(["formula:dep","cask:example"]))
        XCTAssertEqual(result.first{$0.token=="dep"}?.dependency,true)
        XCTAssertThrowsError(try BrewParser.installedInventory(Data("{}".utf8)))
    }
    func testListFallbackAndQualifiedNames() throws {
        let details = try BrewParser.installedInventory(Data(#"{"formulae":[{"name":"tool","full_name":"vendor/repo/tool","installed":[{"version":"1"}]}],"casks":[]}"#.utf8))
        let list = try BrewParser.listedInventory("tool 1\nother 2 3\n",kind:.formula)
        let merged = BrewParser.mergeInstalled(details,listed:list)
        XCTAssertEqual(Set(merged.map(\.id)),Set(["formula:vendor/repo/tool","formula:other"]))
        XCTAssertEqual(merged.first{$0.token=="other"}?.installed,"2, 3")
        XCTAssertThrowsError(try BrewParser.listedInventory("malformed",kind:.formula))
    }
    func testCatalogReconciliation() {
        let original = PackageItem(token:"tool",name:"tool",kind:.formula)
        var installed = PackageItem(token:"vendor/repo/tool",name:"tool",kind:.formula)
        installed.installed = "1"; installed.outdated = true; installed.pinned = true
        let result = BrewParser.reconcileCatalog([original,installed],installed:[installed])
        XCTAssertEqual(result,[installed])
        let removed = BrewParser.reconcileCatalog(result,installed:[])
        XCTAssertEqual(removed.first?.installed,"")
        XCTAssertEqual(removed.first?.outdated,false)
        XCTAssertEqual(removed.first?.pinned,false)
        let other = PackageItem(token:"other/repo/tool",name:"tool",kind:.formula)
        XCTAssertEqual(BrewParser.reconcileCatalog([original],installed:[installed,other]),[original])
        XCTAssertEqual(BrewParser.reconcileCatalog([PackageItem(token:"tool",name:"tool",kind:.cask)],installed:[installed]).first?.installed,"")
    }
    func testOutdatedUnqualifiedTapName() throws {
        var items = [PackageItem(token:"vendor/repo/tool",name:"tool",kind:.formula)]
        let data = Data(#"{"formulae":[{"name":"tool","current_version":"2"}],"casks":[]}"#.utf8)
        try BrewParser.applyOutdated(data,to:&items)
        XCTAssertTrue(items[0].outdated)
        XCTAssertEqual(items[0].available,"2")
        items.append(PackageItem(token:"other/repo/tool",name:"tool",kind:.formula))
        try BrewParser.applyOutdated(data,to:&items)
        XCTAssertFalse(items.contains(where: \.outdated))
    }
    func testIndexedInventoryMergeKeepsKindsAndQualifiedNames() {
        let a = PackageItem(token:"vendor/repo/tool",name:"tool",kind:.formula)
        let b = PackageItem(token:"tool",name:"tool",kind:.cask)
        let c = PackageItem(token:"tool",name:"tool",kind:.formula)
        let result = BrewParser.mergeInstalled([a],listed:[b,c,b])
        XCTAssertEqual(Set(result.map(\.id)),Set([a.id,b.id]))
        XCTAssertEqual(result.count,2)
    }
    func testOutdatedExactIdentityWins() throws {
        var items = [
            PackageItem(token:"vendor/repo/tool",name:"tool",kind:.formula),
            PackageItem(token:"tool",name:"tool",kind:.cask)
        ]
        let data = Data(#"{"formulae":[{"name":"tool","current_version":"2"},{"full_name":"vendor/repo/tool","current_version":"3"}],"casks":[{"name":"tool","current_version":"4"}]}"#.utf8)
        try BrewParser.applyOutdated(data,to:&items)
        XCTAssertEqual(items.map(\.available),["3","4"])
    }
    func testBoundedCommandCaptureRetainsTail() async throws {
        let payload = String(repeating:"a",count:80000)+"END"
        let r = BrewRunner(path:"/usr/bin/printf")
        let args = ["%s",payload]
        let full = try await r.run(args)
        XCTAssertEqual(full.stdout,payload)
        let bounded = try await r.run(args,captureFullOutput:false)
        XCTAssertEqual(bounded.stdout.count,65536)
        XCTAssertTrue(bounded.stdout.hasSuffix("END"))
        XCTAssertEqual(bounded.stderr,"")
    }
    func testRealHomebrewInventoryWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["BREWLANE_INTEGRATION"] == "1" else { throw XCTSkip("Read-only Homebrew integration is opt-in.") }
        guard let path = BrewRunner.detected().first else { return XCTFail("No Homebrew on runner") }
        let data = try await BrewRunner(path:path).run(["info","--json=v2","--installed"])
        let items = try BrewParser.installedInventory(data.data)
        XCTAssertEqual(Set(items.map(\.id)).count,items.count)
        let formulae = try await BrewRunner(path:path).run(["list","--formula","-1"])
        let casks = try await BrewRunner(path:path).run(["list","--cask","-1"])
        for (kind, output) in [(Kind.formula,formulae.stdout),(.cask,casks.stdout)] {
            for token in output.split(whereSeparator: \.isNewline).map(String.init) {
                XCTAssertTrue(items.contains { $0.kind == kind && ($0.token == token || $0.token.split(separator:"/").last.map(String.init) == token) }, "Missing installed package: "+token)
            }
        }
    }
    func testProcessOutputAndExitStatus() async throws {
        let result = try await BrewRunner(path:"/usr/bin/printf").run(["%s","hello; world"])
        XCTAssertEqual(result.stdout,"hello; world")
        do { _ = try await BrewRunner(path:"/usr/bin/false").run([]); XCTFail("Expected failure") }
        catch { XCTAssertTrue(error is BrewError) }
        let bad = try await BrewRunner(path:"/usr/bin/false").run([],allowed:[1])
        XCTAssertEqual(bad.status,1)
    }
}
