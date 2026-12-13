import SwiftUI
import TVRemoteCore

struct ScenesScreen: View {
    @AppStorage("sceneDraftName") private var name = ""
    @AppStorage("sceneDraftSteps") private var encoded = ""

    var body: some View {
        ScreenBody {
            ScreenHeading("", "Scenes", "A few actions. One familiar routine.")
            HeroCard(icon: "square.stack", title: "Run a sequence of remote actions",
                     detail: "Combine supported buttons into a repeatable routine. Each step runs in order on your active TV and stops immediately if any step fails.")
            if !name.isEmpty {
                let saved = SceneStep.decode(encoded)
                NavigationLink {
                    SceneReviewScreen(name: name, steps: saved)
                } label: {
                    Panel {
                        DetailRow(icon: "play.rectangle", title: name,
                                  detail: "Saved scene · \(saved.count) \(saved.count == 1 ? "step" : "steps")",
                                  trailing: "chevron.right")
                    }
                }.buttonStyle(.plain)
            }
            NavigationLink(name.isEmpty ? "Create a scene" : "Edit scene") { SceneEditorScreen() }
                .buttonStyle(PrimaryActionStyle())
            SupportingCopy(title: "Review before running", detail: "Scenes always run against your currently selected TV, stop at the first failure, and never replay unsent actions automatically.")
        }.modifier(TaskSurface())
    }
}

enum SceneStep: String, CaseIterable, Identifiable {
    case home, back, volumeUp, volumeDown, mute, playPause

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Go Home"
        case .back: "Back"
        case .volumeUp: "Volume up"
        case .volumeDown: "Volume down"
        case .mute: "Mute"
        case .playPause: "Play or pause"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .back: "chevron.backward"
        case .volumeUp: "speaker.plus"
        case .volumeDown: "speaker.minus"
        case .mute: "speaker.slash"
        case .playPause: "playpause"
        }
    }

    var remoteKey: RemoteKey {
        switch self {
        case .home: .home
        case .back: .back
        case .volumeUp: .volumeUp
        case .volumeDown: .volumeDown
        case .mute: .mute
        case .playPause: .playPause
        }
    }

    static func decode(_ encoded: String) -> [Self] {
        encoded.split(separator: ",").compactMap { Self(rawValue: String($0)) }
    }
}

enum SceneStepStatus: Equatable {
    case pending
    case running
    case acknowledged
    case failed(String)
    case skipped

    var detail: String {
        switch self {
        case .pending: "Ready to send"
        case .running: "Sending…"
        case .acknowledged: "Acknowledged"
        case let .failed(reason): "Failed · \(reason)"
        case .skipped: "Not sent"
        }
    }
}

enum SceneRunner {
    @MainActor
    static func run(
        steps: [SceneStep],
        on connection: RemoteViewModel,
        onStepUpdate: ((Int, SceneStepStatus) -> Void)? = nil
    ) async -> [SceneStepStatus] {
        var statuses = Array(repeating: SceneStepStatus.pending, count: steps.count)
        guard connection.canControl else {
            statuses = Array(repeating: .skipped, count: steps.count)
            return statuses
        }

        connection.clearMessages()
        for index in steps.indices {
            statuses[index] = .running
            onStepUpdate?(index, .running)

            await connection.send(steps[index].remoteKey)
            if let error = connection.error {
                statuses[index] = .failed(error)
                onStepUpdate?(index, .failed(error))
                for remaining in (index + 1)..<steps.count {
                    statuses[remaining] = .skipped
                    onStepUpdate?(remaining, .skipped)
                }
                return statuses
            }

            statuses[index] = .acknowledged
            onStepUpdate?(index, .acknowledged)
        }
        return statuses
    }
}

struct SceneEditorScreen: View {
    @AppStorage("sceneDraftName") private var savedName = ""
    @AppStorage("sceneDraftSteps") private var savedSteps = ""
    @State private var name = ""
    @State private var steps: [SceneStep] = []
    @State private var loadedDraft = false
    @Environment(\.dismiss) private var dismiss
    var sample = false

    var body: some View {
        ScreenBody {
            ScreenHeading("", "Create a scene", "Order the steps your TV should run.")
            TextField("Scene name", text: $name).padding(16)
                .background(RemoteTheme.surface, in: RoundedRectangle(cornerRadius: 20))
            Text("Steps").font(.title3.weight(.semibold))
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                Panel {
                    DetailRow(icon: step.symbol, title: "\(index + 1). \(step.title)", detail: "Runs on active TV")
                    HStack {
                        Button("Move up", systemImage: "arrow.up") { move(index, by: -1) }
                            .disabled(index == 0).labelStyle(.iconOnly).frame(width: 44, height: 44)
                        Button("Move down", systemImage: "arrow.down") { move(index, by: 1) }
                            .disabled(index == steps.count - 1).labelStyle(.iconOnly).frame(width: 44, height: 44)
                        Spacer()
                        Button("Remove step", systemImage: "trash", role: .destructive) { steps.remove(at: index) }
                            .labelStyle(.iconOnly).frame(width: 44, height: 44)
                    }
                }
                .accessibilityAction(named: "Move up") { move(index, by: -1) }
                .accessibilityAction(named: "Move down") { move(index, by: 1) }
            }
            Menu("Add a step", systemImage: "plus") {
                ForEach(SceneStep.allCases) { step in Button(step.title) { steps.append(step) } }
            }.buttonStyle(SecondaryActionStyle())
            NavigationLink("Review & run") { SceneReviewScreen(name: name, steps: steps) }
                .buttonStyle(SecondaryActionStyle()).disabled(steps.isEmpty || name.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Save scene") {
                savedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                savedSteps = steps.map(\.rawValue).joined(separator: ",")
                dismiss()
            }.buttonStyle(PrimaryActionStyle()).disabled(steps.isEmpty || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || sample)
        }
        .modifier(TaskSurface())
        .onAppear {
            guard !loadedDraft else { return }
            loadedDraft = true
            name = sample ? "Movie night" : savedName
            steps = sample ? [.home, .volumeDown, .playPause] : SceneStep.decode(savedSteps)
        }
    }

    private func move(_ index: Int, by offset: Int) {
        guard steps.indices.contains(index), steps.indices.contains(index + offset) else { return }
        steps.swapAt(index, index + offset)
    }
}

struct SceneReviewScreen: View {
    var name = "Movie night"
    var steps: [SceneStep] = [.home, .volumeDown, .playPause]
    var resultPreview = false

    @Environment(RemoteViewModel.self) private var connection
    @Environment(\.isDesignPreview) private var isDesignPreview
    @State private var statuses: [SceneStepStatus] = []
    @State private var isRunning = false
    @State private var hasRun = false

    private var failed: Bool {
        statuses.contains { if case .failed = $0 { return true }; return false }
    }

    var body: some View {
        ScreenBody {
            ScreenHeading("", headingTitle, name)
            SupportingCopy(title: statusBannerTitle, detail: statusBannerDetail)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                Panel {
                    DetailRow(icon: icon(for: index, step: step),
                              title: "\(index + 1). \(step.title)",
                              detail: stepDetail(for: index))
                }
            }
            if isDesignPreview {
                Button("Run scene") {}.buttonStyle(PrimaryActionStyle()).disabled(true)
            } else {
                Button(isRunning ? "Running…" : (hasRun ? "Run again" : "Run scene")) {
                    runScene()
                }
                .buttonStyle(PrimaryActionStyle())
                .disabled(isRunning || !connection.canControl || steps.isEmpty)
            }
            SupportingCopy(title: "Individual controls always available", detail: "Return to Remote at any time to use buttons directly.")
        }
        .modifier(TaskSurface())
        .onAppear {
            if statuses.count != steps.count {
                statuses = Array(repeating: .pending, count: steps.count)
            }
        }
    }

    private var headingTitle: String {
        if resultPreview || failed { return "Scene paused" }
        if hasRun && !isRunning { return "Scene completed" }
        return "Review your scene"
    }

    private var statusBannerTitle: String {
        if resultPreview || failed { return "Stopped at the first failure" }
        if hasRun && !isRunning { return "All steps acknowledged" }
        if let tv = connection.currentDevice, connection.canControl {
            return "Target TV: \(tv.name)"
        }
        return "Connect a TV before running"
    }

    private var statusBannerDetail: String {
        if resultPreview {
            return "This preview shows a failure partway through. Review unsent steps before retrying."
        }
        if failed {
            return "Unsent steps were not replayed automatically. Check your TV connection before running again."
        }
        if hasRun && !isRunning {
            return "Every step in “\(name)” was acknowledged by \(connection.currentDevice?.name ?? "your TV")."
        }
        if connection.canControl {
            return "Steps run in order on \(connection.currentDevice?.name ?? "your TV") and stop immediately if a command fails."
        }
        return "Select and connect a TV in My TVs to run this scene."
    }

    private func icon(for index: Int, step: SceneStep) -> String {
        if resultPreview {
            return index == 0 ? "checkmark.circle" : step.symbol
        }
        guard statuses.indices.contains(index) else { return step.symbol }
        switch statuses[index] {
        case .acknowledged: return "checkmark.circle"
        case .failed: return "exclamationmark.triangle"
        default: return step.symbol
        }
    }

    private func stepDetail(for index: Int) -> String {
        if resultPreview {
            return index == 0 ? "Acknowledged" : index == 1 ? "Failed · Connection lost" : "Not sent"
        }
        guard statuses.indices.contains(index) else { return "Ready to send" }
        return statuses[index].detail
    }

    private func runScene() {
        guard !isRunning, connection.canControl else { return }
        isRunning = true
        hasRun = false
        statuses = Array(repeating: .pending, count: steps.count)
        Task {
            let finalStatuses = await SceneRunner.run(steps: steps, on: connection) { index, status in
                if statuses.indices.contains(index) {
                    statuses[index] = status
                }
            }
            statuses = finalStatuses
            isRunning = false
            hasRun = true
        }
    }
}
