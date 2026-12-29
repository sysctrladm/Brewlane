import XCTest
import Foundation
@testable import BrewlaneCore

final class CoreTests: XCTestCase {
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
    func testRealHomebrewInventoryWhenEnabled() async throws {
        guard ProcessInfo.processInfo.environment["BREWLANE_INTEGRATION"] == "1" else { throw XCTSkip("Read-only Homebrew integration is opt-in.") }
        guard let path = BrewRunner.detected().first else { return XCTFail("No Homebrew on runner") }
        let data = try await BrewRunner(path:path).run(["info","--json=v2","--installed"])
        let items = try BrewParser.inventory(data.data)
        XCTAssertEqual(Set(items.map(\.id)).count,items.count)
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
