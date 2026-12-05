import Foundation
import XCTest
@testable import DragonCodexBootCore

final class LauncherConfigurationTests: XCTestCase {
    func testExampleConfigurationDecodesAndValidates() throws {
        let json = #"{"DisplayName":"Dragon Codex Boot","Video":"media/startup.mp4","AppBundleIdentifier":"com.openai.codex","AppPath":"","HoldAt":11.3,"TransitionStart":12.7,"TransitionEnd":13.65,"MaxWaitSeconds":60,"Volume":1,"Fullscreen":true,"PlayerWidth":1920,"PlayerHeight":1080}"#
        let configuration = try LauncherConfiguration.decode(from: Data(json.utf8))
        XCTAssertEqual(configuration.appBundleIdentifier, "com.openai.codex")
        XCTAssertEqual(configuration.animationMode, .webView)
        XCTAssertTrue(configuration.fullscreen)
    }

    func testExplicitMP4ModeDecodesAndRequiresVideo() throws {
        var configuration = LauncherConfiguration(animationMode: .mp4)
        let encoded = try JSONEncoder().encode(configuration)
        XCTAssertEqual(try LauncherConfiguration.decode(from: encoded).animationMode, .mp4)
        configuration.video = ""
        XCTAssertThrowsError(try configuration.validate())
        configuration.animationMode = .webView
        XCTAssertNoThrow(try configuration.validate())
    }

    func testPlayerFadesSmoothlyAcrossConfiguredTransition() {
        let configuration = LauncherConfiguration()
        XCTAssertEqual(configuration.playerOpacity(at: 12), 1, accuracy: 0.0001)
        XCTAssertEqual(configuration.playerOpacity(at: 12.7), 1, accuracy: 0.0001)
        XCTAssertEqual(configuration.playerOpacity(at: 13.175), 0.5, accuracy: 0.0001)
        XCTAssertEqual(configuration.playerOpacity(at: 13.65), 0, accuracy: 0.0001)
        XCTAssertEqual(configuration.playerOpacity(at: 20), 0, accuracy: 0.0001)
    }

    func testRelativeVideoPathIsResolvedAgainstApplicationSupportDirectory() {
        let root = URL(fileURLWithPath: "/tmp/DragonCodexBoot", isDirectory: true)
        XCTAssertEqual(LauncherConfiguration().videoURL(relativeTo: root).path, "/tmp/DragonCodexBoot/media/startup.mp4")
    }

    func testInvalidTimingAndMissingAppAreRejected() {
        var invalidTiming = LauncherConfiguration()
        invalidTiming.transitionEnd = invalidTiming.transitionStart
        XCTAssertThrowsError(try invalidTiming.validate())

        var missingApp = LauncherConfiguration()
        missingApp.appBundleIdentifier = ""
        XCTAssertThrowsError(try missingApp.validate())
    }
}
