import XCTest
@testable import TVRemote
import TVRemoteCore
import TVRemoteKit
import TVVoice

@MainActor
final class VoiceAndScenesTests: XCTestCase {
    private func connectedViewModel() async -> RemoteViewModel {
        let vm = RemoteViewModel(driver: MockTVDriver())
        await vm.prepareDesignPreview(state: .ready)
        return vm
    }

    func testVoiceBridgeExecutesKeyAndVolumeCommands() async {
        let vm = await connectedViewModel()
        XCTAssertTrue(vm.canControl)

        let homeOutcome = await VoiceCommandBridge.execute(.key(.home), on: vm)
        XCTAssertTrue(homeOutcome.succeeded)
        XCTAssertEqual(vm.recentCommands.first?.title, "Home")

        let volumeOutcome = await VoiceCommandBridge.execute(.volume(.down(2)), on: vm)
        XCTAssertTrue(volumeOutcome.succeeded)
        XCTAssertEqual(vm.recentCommands.prefix(2).map(\.title), ["Volume down", "Volume down"])
    }

    func testVoiceBridgeRejectsWhenDisconnected() async {
        let vm = RemoteViewModel(driver: MockTVDriver())
        XCTAssertFalse(vm.canControl)

        let outcome = await VoiceCommandBridge.execute(.key(.home), on: vm)
        XCTAssertFalse(outcome.succeeded)
        XCTAssertTrue(outcome.summary.contains("Connect a TV"))
    }

    func testVoicePipelineToBridgeEndToEnd() async {
        let vm = await connectedViewModel()
        let pipeline = VoicePipeline()

        let result = await pipeline.interpret("turn the volume down")
        guard case let .command(command) = result.interpretation else {
            return XCTFail("Expected a parsed command, got \(result.interpretation)")
        }
        let outcome = await VoiceCommandBridge.execute(command, on: vm)
        XCTAssertTrue(outcome.succeeded)
        XCTAssertEqual(vm.recentCommands.first?.title, "Volume down")
    }

    func testVoicePipelineParsesNaturalPhrasing() async {
        let pipeline = VoicePipeline()
        let result = await pipeline.interpret("turn it down")
        XCTAssertEqual(result.interpretation, .command(.volume(.down(1))))
    }

    func testSceneRunnerExecutesAllStepsInOrder() async {
        let vm = await connectedViewModel()
        let steps: [SceneStep] = [.home, .volumeDown, .playPause]

        let statuses = await SceneRunner.run(steps: steps, on: vm)
        XCTAssertEqual(statuses, [.acknowledged, .acknowledged, .acknowledged])
        XCTAssertEqual(vm.recentCommands.prefix(3).map(\.title), ["Play or pause", "Volume down", "Home"])
    }

    func testSceneRunnerSkipsAllStepsWhenDisconnected() async {
        let vm = RemoteViewModel(driver: MockTVDriver())
        let statuses = await SceneRunner.run(steps: [.home, .mute], on: vm)
        XCTAssertEqual(statuses, [.skipped, .skipped])
        XCTAssertTrue(vm.recentCommands.isEmpty)
    }

    func testVoiceBridgeUsesDedicatedPlaybackKeys() {
        XCTAssertEqual(VoiceCommandBridge.mapKey(.play, platform: "Google TV"), .play)
        XCTAssertEqual(VoiceCommandBridge.mapKey(.pause, platform: "Google TV"), .pause)
        XCTAssertEqual(VoiceCommandBridge.mapKey(.stop, platform: "Google TV"), .stop)
        XCTAssertEqual(VoiceCommandBridge.mapKey(.play, platform: "Roku TV"), .playPause)
        XCTAssertEqual(VoiceCommandBridge.mapKey(.pause, platform: "Roku TV"), .playPause)
        XCTAssertNil(VoiceCommandBridge.mapKey(.stop, platform: "Roku TV"))
        XCTAssertEqual(VoiceCommandBridge.mapKey(.rewind), .rewind)
        XCTAssertEqual(VoiceCommandBridge.mapKey(.fastForward), .fastForward)
    }

    func testVoiceBridgePowerOnSendsExplicitPowerOnAndWakesSleepingTV() async {
        let vm = await connectedViewModel()
        let explicitOn = await VoiceCommandBridge.execute(.power(.on), on: vm)
        XCTAssertTrue(explicitOn.succeeded)
        XCTAssertEqual(vm.recentCommands.first?.title, "Power on")

        await vm.prepareDesignPreview(state: .asleep)
        let wake = await VoiceCommandBridge.execute(.power(.on), on: vm)
        XCTAssertTrue(wake.succeeded)
        XCTAssertEqual(vm.recentCommands.first?.title, "Wake TV")
    }
}
