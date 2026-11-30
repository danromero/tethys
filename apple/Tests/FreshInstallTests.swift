#if os(iOS)
import Security
import XCTest
@testable import Tethys

/// Each test has its own Keychain service and folder path, and passes settings as a plain list, so
/// nothing touches the app's own sign-in, folder, or defaults.
final class FreshInstallTests: XCTestCase {
    private var service = ""
    private var folder = URL(filePath: "/")

    override func setUp() {
        super.setUp()
        service = "tethys.tests.fresh-install.\(UUID())"
        folder = FileManager.default.temporaryDirectory.appending(path: "FreshInstallTests-\(UUID())", directoryHint: .isDirectory)
    }

    override func tearDown() {
        Self.removeItems(service: service)
        try? FileManager.default.removeItem(at: folder)
        super.tearDown()
    }

    private static func removeItems(service: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        SecItemDelete(query as CFDictionary)
    }

    private func item(_ account: String, service: String? = nil) -> KeychainValue<String> {
        KeychainValue(account: account, service: service ?? self.service)
    }

    /// The sign-in and a Debug profile's connection.
    private func saveEach() throws {
        for account in ["posting-account-v1", "connection-v1-dev"] {
            try item(account).save("saved \(account)")
        }
    }

    func testANewInstallClearsWhatAnEarlierOneLeft() throws {
        try saveEach()
        XCTAssertEqual(FreshInstall.run(folder: folder, settings: [], service: service), .cleared)
        for account in ["posting-account-v1", "connection-v1-dev"] {
            XCTAssertNil(try item(account).load(), account)
        }
    }

    func testTheAppsFolderMeansAnUpdate() throws {
        try saveEach()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertEqual(FreshInstall.run(folder: folder, settings: [], service: service), .earlierInstall)
        XCTAssertEqual(try item("posting-account-v1").load(), "saved posting-account-v1")
    }

    func testEachEarlierSettingMeansAnUpdate() throws {
        try saveEach()
        let settings = FreshInstall.earlierSettings + ["launchLogLastBuild-check", "pictureCacheMoved-dev"]
        for setting in settings {
            XCTAssertEqual(FreshInstall.run(folder: folder, settings: ["AppleLanguages", setting], service: service),
                           .earlierInstall, setting)
        }
        XCTAssertEqual(try item("posting-account-v1").load(), "saved posting-account-v1")
    }

    func testUnrelatedSettingsDontCount() throws {
        try saveEach()
        XCTAssertEqual(FreshInstall.run(folder: folder, settings: ["AppleLanguages", "NSInterfaceStyle"], service: service),
                       .cleared)
    }

    func testNothingSaved() {
        XCTAssertEqual(FreshInstall.run(folder: folder, settings: [], service: service), .nothingSaved)
    }

    func testAnotherServicesItemsSurviveAClear() throws {
        let other = "tethys.tests.fresh-install.other.\(UUID())"
        defer { Self.removeItems(service: other) }
        try item("posting-account-v1", service: other).save("other")
        try saveEach()
        XCTAssertEqual(FreshInstall.run(folder: folder, settings: [], service: service), .cleared)
        XCTAssertEqual(try item("posting-account-v1", service: other).load(), "other")
    }
}
#endif
