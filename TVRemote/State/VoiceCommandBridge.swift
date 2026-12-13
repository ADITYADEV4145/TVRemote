import Foundation
import TVRemoteCore
import TVVoice

struct VoiceExecutionOutcome: Equatable {
    let succeeded: Bool
    let summary: String
}

enum VoiceCommandBridge {
    static func mapKey(_ key: VoiceKey, platform: String? = nil) -> RemoteKey? {
        let isRoku = platform?.localizedCaseInsensitiveContains("roku") == true
        switch key {
        case .home: return .home
        case .back: return .back
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .select: return .select
        case .play: return isRoku ? .playPause : .play
        case .pause: return isRoku ? .playPause : .pause
        case .playPause: return .playPause
        case .stop: return isRoku ? nil : .stop
        case .rewind, .previous, .replay: return .rewind
        case .fastForward, .next: return .fastForward
        case .menu, .info, .settings, .search, .captions: return nil
        }
    }

    @MainActor
    static func execute(
        _ command: VoiceCommand,
        on connection: RemoteViewModel,
        catalog: AppCatalog = .standard
    ) async -> VoiceExecutionOutcome {
        let expected = command.confirmation(catalog: catalog)

        if case let .power(action) = command {
            return await executePower(action, expected: expected, on: connection)
        }

        guard connection.canControl else {
            return VoiceExecutionOutcome(
                succeeded: false,
                summary: "Connect a TV before running voice commands."
            )
        }

        connection.clearMessages()

        switch command {
        case let .key(voiceKey, times):
            guard let remoteKey = mapKey(voiceKey, platform: connection.currentDevice?.platform) else {
                return VoiceExecutionOutcome(
                    succeeded: false,
                    summary: "This TV doesn’t map \(voiceKey.rawValue) directly."
                )
            }
            let count = max(1, min(times, 10))
            for _ in 0..<count {
                await connection.send(remoteKey)
                if let error = connection.error {
                    return VoiceExecutionOutcome(succeeded: false, summary: error)
                }
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)

        case let .volume(action):
            switch action {
            case let .up(steps):
                let count = max(1, min(steps, 10))
                for _ in 0..<count {
                    await connection.send(.volumeUp)
                    if let error = connection.error {
                        return VoiceExecutionOutcome(succeeded: false, summary: error)
                    }
                }
            case let .down(steps):
                let count = max(1, min(steps, 10))
                for _ in 0..<count {
                    await connection.send(.volumeDown)
                    if let error = connection.error {
                        return VoiceExecutionOutcome(succeeded: false, summary: error)
                    }
                }
            case .mute, .unmute:
                await connection.send(.mute)
                if let error = connection.error {
                    return VoiceExecutionOutcome(succeeded: false, summary: error)
                }
            case .set:
                return VoiceExecutionOutcome(
                    succeeded: false,
                    summary: "Exact volume levels aren’t supported on this TV. Try volume up or down."
                )
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)

        case .power:
            return VoiceExecutionOutcome(succeeded: true, summary: expected)

        case let .channel(action):
            switch action {
            case .up:
                await connection.send(.channelUp)
            case .down:
                await connection.send(.channelDown)
            case .previous:
                await connection.send(.back)
            case .number:
                return VoiceExecutionOutcome(
                    succeeded: false,
                    summary: "Direct channel numbers aren’t supported on this connection. Try channel up or down."
                )
            }
            if let error = connection.error {
                return VoiceExecutionOutcome(succeeded: false, summary: error)
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)

        case let .launch(app):
            let name = catalog.entry(for: app)?.name ?? app.rawValue
            guard let targetID = await resolveAppID(for: app, fallbackName: name, on: connection) else {
                return VoiceExecutionOutcome(
                    succeeded: false,
                    summary: "This TV can’t launch \(name) directly. Use Home to open it."
                )
            }
            await connection.launch(targetID, name: name)
            if let error = connection.error {
                return VoiceExecutionOutcome(succeeded: false, summary: error)
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)

        case let .search(query, _):
            await connection.search(query)
            if let error = connection.error {
                return VoiceExecutionOutcome(succeeded: false, summary: error)
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)

        case let .seek(seconds):
            let key: RemoteKey = seconds < 0 ? .rewind : .fastForward
            await connection.send(key)
            if let error = connection.error {
                return VoiceExecutionOutcome(succeeded: false, summary: error)
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)

        case let .input(source):
            if case let .hdmi(number) = source,
               let inputs = try? await connection.loadInputs(),
               let match = inputs.first(where: { $0.name.localizedCaseInsensitiveContains("HDMI \(number)") || $0.name.localizedCaseInsensitiveContains("HDMI\(number)") }) {
                await connection.selectInput(match)
            } else {
                await connection.openTVInputMenu()
            }
            if let error = connection.error {
                return VoiceExecutionOutcome(succeeded: false, summary: error)
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)

        case let .type(text):
            await connection.typeOnTV(text)
            if let error = connection.error {
                return VoiceExecutionOutcome(succeeded: false, summary: error)
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)
        }
    }

    @MainActor
    private static func executePower(
        _ action: PowerAction,
        expected: String,
        on connection: RemoteViewModel
    ) async -> VoiceExecutionOutcome {
        switch action {
        case .on:
            if connection.canControl {
                return VoiceExecutionOutcome(succeeded: true, summary: "Your TV is already on.")
            }
            guard connection.canWake else {
                return VoiceExecutionOutcome(
                    succeeded: false,
                    summary: "Connect a TV before running voice commands."
                )
            }
            connection.clearMessages()
            await connection.send(.power)
            if let error = connection.error {
                return VoiceExecutionOutcome(succeeded: false, summary: error)
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)

        case .off:
            if connection.state == .asleep {
                return VoiceExecutionOutcome(succeeded: true, summary: "Your TV is already asleep.")
            }
            guard connection.canControl else {
                return VoiceExecutionOutcome(
                    succeeded: false,
                    summary: "Connect a TV before running voice commands."
                )
            }
            connection.clearMessages()
            await connection.send(.power)
            if let error = connection.error {
                return VoiceExecutionOutcome(succeeded: false, summary: error)
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)

        case .toggle:
            guard connection.canControl || connection.canWake else {
                return VoiceExecutionOutcome(
                    succeeded: false,
                    summary: "Connect a TV before running voice commands."
                )
            }
            connection.clearMessages()
            await connection.send(.power)
            if let error = connection.error {
                return VoiceExecutionOutcome(succeeded: false, summary: error)
            }
            return VoiceExecutionOutcome(succeeded: true, summary: expected)
        }
    }

    @MainActor
    private static func resolveAppID(
        for voiceApp: TVVoice.AppID,
        fallbackName: String,
        on connection: RemoteViewModel
    ) async -> TVRemoteCore.AppID? {
        if connection.supportsAppList, let installed = try? await connection.loadApps() {
            if let exact = installed.first(where: { $0.id.rawValue.caseInsensitiveCompare(voiceApp.rawValue) == .orderedSame }) {
                return exact.id
            }
            if let byName = installed.first(where: { $0.name.localizedCaseInsensitiveContains(fallbackName) }) {
                return byName.id
            }
        }
        if connection.supportsAppLinks && !connection.supportsAppList {
            if let link = RemoteAppItem.googleLinks.first(where: {
                $0.name.caseInsensitiveCompare(fallbackName) == .orderedSame
                || $0.name.localizedCaseInsensitiveContains(fallbackName)
            }) {
                return TVRemoteCore.AppID(rawValue: link.id)
            }
            return nil
        }
        return TVRemoteCore.AppID(rawValue: voiceApp.rawValue)
    }
}
