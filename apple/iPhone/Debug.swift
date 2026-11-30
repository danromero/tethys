import SwiftUI

// Debug, at the bottom of Settings: Run Checks and the Launch Log. One button copies a short report
// to paste into a message.

/// Where Debug goes.
enum DebugRoute: Hashable {
    case checks, log
}

/// The last group in Settings: Debug, with the build under it.
struct DebugSettingsEntry: View {
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CastDivider()
            Button(action: open) { SettingsRow(symbol: "ladybug", title: "Debug") }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings-debug")
            CastDivider()
            Text(verbatim: FeedModel.versionLine)
                .font(TethysStyle.meta)
                .foregroundStyle(TethysStyle.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, TethysStyle.textColumn)
                .padding(.trailing, TethysStyle.gutter)
                .padding(.top, TethysStyle.itemGap)
        }
        .padding(.top, TethysStyle.sectionGap)
    }
}

/// Debug itself: Run Checks and the Launch Log.
struct DebugView: View {
    /// The Launch Log's scope, `LaunchLog.farcaster`.
    let scope: String
    let open: (DebugRoute) -> Void

    var body: some View {
        let launches = LaunchLog.launches(scope: scope).count
        ScrollView {
            VStack(spacing: 0) {
                CastDivider()
                Button { open(.checks) } label: { SettingsRow(symbol: "checklist", title: "Run Checks") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("debug-run-checks")
                TextColumnDivider()
                Button { open(.log) } label: {
                    SettingsRow(symbol: "clock", title: "Launch Log", value: launches == 1 ? "1 launch" : "\(launches) launches")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("debug-launch-log")
                CastDivider()
                Text("Checks only read. A report leaves out keys, tokens, post text, drafts, and your recovery phrase.")
                    .font(TethysStyle.meta)
                    .foregroundStyle(TethysStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, TethysStyle.textColumn)
                    .padding(.trailing, TethysStyle.gutter)
                    .padding(.top, TethysStyle.itemGap)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(TethysStyle.ink)
        .background(TethysStyle.paper.ignoresSafeArea())
        .tethysTitle("Debug")
    }
}

/// Runs the checks as soon as it opens: a row while they run, then problems first and every group
/// folded to one row, which opens on a tap. Copy Report sits at the bottom.
struct ChecksView: View {
    @State private var run: CheckRun
    /// Groups opened by a tap. The group being checked is open while the run is under way.
    @State private var opened: Set<Int> = []
    @State private var copied = false

    init(_ target: CheckRun.Target) {
        _run = State(initialValue: CheckRun(target))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                summary
                CastDivider()
                if !run.running && !run.problems.isEmpty {
                    SectionLabel(text: "Problems")
                    CastDivider()
                    rows(run.problems, named: true)
                    CastDivider()
                    SectionLabel(text: "All checks")
                    CastDivider()
                }
                ForEach(run.groups.indices, id: \.self) { group in
                    let checks = run.checks.filter { $0.group == group }
                    let open = opened.contains(group) || run.currentGroup == group
                    if group > 0 { TextColumnDivider() }
                    Button { toggle(group) } label: { CheckGroupRow(name: run.groups[group], checks: checks, open: open) }
                        .buttonStyle(.plain)
                        .accessibilityHint(open ? "Hides its checks" : "Shows its checks")
                    if open {
                        TextColumnDivider()
                        rows(checks, named: false)
                    }
                }
                CastDivider()
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { copyBar }
        .foregroundStyle(TethysStyle.ink)
        .background(TethysStyle.paper.ignoresSafeArea())
        .tethysTitle("Run Checks")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if run.running {
                    Button("Stop") { run.stop() }
                        .accessibilityIdentifier("debug-stop")
                } else {
                    Button {
                        opened = []
                        run.start()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Run Again")
                    .accessibilityIdentifier("debug-run-again")
                }
            }
        }
        .task { run.start() }
        .onDisappear { run.stop() }
        .task(id: copied) {
            guard copied else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            copied = false
        }
    }

    private var summary: some View {
        let finished = run.finishedAt != nil && !run.running
        let problems = run.problems.count
        let title = finished ? DebugReport.summary(problems: problems) : "Checking \(run.groups[run.currentGroup ?? 0])…"
        let detail = finished
            ? "\(DebugReport.count(run.checks.count)) in \(String(format: "%.1f", run.seconds)) s"
            : "\(run.done) of \(run.checks.count)"
        return HStack(alignment: .firstTextBaseline, spacing: TethysStyle.avatarGap) {
            CheckGlyph(kind: finished ? (problems == 0 ? .passed : .failed) : .running)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(TethysStyle.bodyStrong)
                Text(detail).font(TethysStyle.meta).foregroundStyle(TethysStyle.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, TethysStyle.gutter)
        .padding(.vertical, TethysStyle.rowPadding)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func rows(_ checks: [DebugCheck], named: Bool) -> some View {
        ForEach(Array(checks.enumerated()), id: \.element.id) { offset, check in
            if offset > 0 { TextColumnDivider() }
            CheckRow(check: check, title: named ? "\(run.groups[check.group]): \(check.title)" : check.title)
        }
    }

    /// Copy Report, with where to paste it under it. It waits for the run to finish.
    private var copyBar: some View {
        VStack(spacing: TethysStyle.itemGap) {
            Button(action: copy) {
                Group {
                    if copied {
                        Label("Copied", systemImage: "checkmark")
                    } else {
                        Text("Copy Report")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(TethysPrimaryButton())
            .disabled(run.running)
            .accessibilityIdentifier("copy-report")
            Text("Paste it into a message or an issue.")
                .font(TethysStyle.meta)
                .foregroundStyle(TethysStyle.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, TethysStyle.gutter)
        .padding(.vertical, TethysStyle.groupGap)
        .background(TethysStyle.paper)
        .overlay(alignment: .top) { CastDivider() }
    }

    private func toggle(_ group: Int) {
        if opened.remove(group) == nil { opened.insert(group) }
    }

    private func copy() {
        Platform.copyToClipboard(run.report)
        Platform.haptic(.tap)
        Platform.announce("Report copied")
        copied = true
    }
}

/// Every event kept for this place, newest launch first. Copy copies the report's log part.
struct LaunchLogView: View {
    let place: String
    let scope: String
    @State private var copied = false

    var body: some View {
        let launches = LaunchLog.launches(scope: scope)
        ScrollView {
            LazyVStack(spacing: 0) {
                if launches.isEmpty {
                    Text("Nothing yet")
                        .font(TethysStyle.body)
                        .foregroundStyle(TethysStyle.secondary)
                        .padding(.top, TethysStyle.sectionGap)
                }
                // One lazy child per launch. Events keyed by their place would share keys across
                // launches in one lazy stack, and rows with a repeated key draw blank.
                ForEach(Array(launches.enumerated()), id: \.element.id) { index, launch in
                    VStack(spacing: 0) {
                        SectionLabel(text: heading(index, launch))
                        CastDivider()
                        ForEach(Array(launch.events.enumerated()), id: \.offset) { offset, event in
                            if offset > 0 { TextColumnDivider() }
                            LaunchEventRow(event: event)
                        }
                        CastDivider()
                    }
                }
            }
        }
        .foregroundStyle(TethysStyle.ink)
        .background(TethysStyle.paper.ignoresSafeArea())
        .tethysTitle("Launch Log")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: copy) { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
                    .accessibilityLabel(copied ? "Copied" : "Copy Log")
                    .accessibilityIdentifier("copy-log")
            }
        }
        .task(id: copied) {
            guard copied else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            copied = false
        }
    }

    private func heading(_ index: Int, _ launch: LaunchRecord) -> String {
        switch index {
        case 0: "This launch · " + launch.started.formatted(date: .omitted, time: .shortened)
        case 1: "Previous launch · " + launch.started.formatted(date: .omitted, time: .shortened)
        default: "Earlier · " + launch.started.formatted(date: .abbreviated, time: .shortened)
        }
    }

    private func copy() {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let lines = ["Tethys launch log · \(place)", "\(FeedModel.versionLine) · \(Platform.systemName) \(system.majorVersion).\(system.minorVersion)", ""]
            + LaunchLog.reportLines(scope: scope) + ["", DebugReport.leavesOut]
        Platform.copyToClipboard(lines.joined(separator: "\n"))
        Platform.haptic(.tap)
        Platform.announce("Log copied")
        copied = true
    }
}

/// A group of checks folded to one row: its mark, its name, and how many passed.
private struct CheckGroupRow: View {
    let name: String
    let checks: [DebugCheck]
    let open: Bool

    var body: some View {
        HStack(spacing: TethysStyle.avatarGap) {
            CheckGlyph(kind: kind)
                .frame(height: TethysStyle.avatarSize)
            Text(name)
                .font(TethysStyle.body)
                .lineLimit(1)
            Spacer(minLength: TethysStyle.itemGap)
            Text(value)
                .font(TethysStyle.meta)
                .foregroundStyle(TethysStyle.secondary)
                .lineLimit(1)
            Image(systemName: open ? "chevron.up" : "chevron.down")
                .font(TethysStyle.metaStrong)
                .foregroundStyle(TethysStyle.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, TethysStyle.gutter)
        .frame(minHeight: TethysStyle.listRowHeight)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var kind: CheckGlyph.Kind {
        if checks.contains(where: { $0.state == .failed }) { return .failed }
        if checks.contains(where: { $0.state == .running }) { return .running }
        if checks.allSatisfy({ $0.state == .waiting }) { return .waiting }
        if checks.allSatisfy({ $0.state == .passed }) { return .passed }
        return .skipped
    }

    private var value: String {
        if checks.contains(where: { $0.state == .running }) { return "Checking…" }
        if checks.allSatisfy({ $0.state == .waiting }) { return "Waiting" }
        return "\(checks.filter { $0.state == .passed }.count) of \(checks.count)"
    }
}

/// One check: its mark, its name, and what it found, with how long it took on the right.
private struct CheckRow: View {
    let check: DebugCheck
    let title: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TethysStyle.avatarGap) {
            CheckGlyph(kind: CheckGlyph.Kind(check.state))
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title)
                    .font(TethysStyle.body)
                    .foregroundStyle(check.state == .waiting ? TethysStyle.secondary : TethysStyle.ink)
                Text(verbatim: check.detail)
                    .font(TethysStyle.meta)
                    .foregroundStyle(TethysStyle.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let milliseconds = check.milliseconds {
                Text("\(milliseconds) ms")
                    .font(TethysStyle.meta)
                    .monospacedDigit()
                    .foregroundStyle(TethysStyle.secondary)
            }
        }
        .padding(.horizontal, TethysStyle.gutter)
        .padding(.vertical, TethysStyle.rowPadding)
        .accessibilityElement(children: .combine)
    }
}

/// One event in the Launch Log, with its time on the right, as a post's time sits.
private struct LaunchEventRow: View {
    let event: LaunchEvent

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TethysStyle.avatarGap) {
            CheckGlyph(kind: CheckGlyph.Kind(event.outcome))
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: event.title)
                    .font(TethysStyle.body)
                if !detail.isEmpty {
                    Text(verbatim: detail)
                        .font(TethysStyle.meta)
                        .foregroundStyle(TethysStyle.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(event.time.formatted(date: .omitted, time: .standard))
                .font(TethysStyle.meta)
                .monospacedDigit()
                .foregroundStyle(TethysStyle.secondary)
        }
        .padding(.horizontal, TethysStyle.gutter)
        .padding(.vertical, TethysStyle.rowPadding)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let times = event.count > 1 ? "\(event.count) times" : ""
        return [times, event.detail].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// The mark in the avatar's column: a check, a cross, a spinner, or an empty circle while waiting.
private struct CheckGlyph: View {
    enum Kind {
        case passed, failed, warning, waiting, running, skipped, event

        init(_ state: DebugCheckState) {
            switch state {
            case .passed: self = .passed
            case .failed: self = .failed
            case .waiting: self = .waiting
            case .running: self = .running
            case .skipped: self = .skipped
            }
        }

        init(_ outcome: LaunchEvent.Outcome) {
            switch outcome {
            case .info: self = .event
            case .done: self = .passed
            case .failed: self = .failed
            case .cancelled, .skipped: self = .warning
            }
        }
    }

    let kind: Kind

    var body: some View {
        Group {
            switch kind {
            case .running:
                ProgressView()
                    .controlSize(.small)
            case .passed:
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(TethysStyle.ink)
            case .failed:
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(TethysStyle.danger)
            case .warning:
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(TethysStyle.danger)
            case .waiting:
                Image(systemName: "circle")
                    .foregroundStyle(TethysStyle.outline)
            case .skipped:
                Image(systemName: "minus.circle")
                    .foregroundStyle(TethysStyle.secondary)
            case .event:
                Image(systemName: "circle.fill")
                    .imageScale(.small)
                    .foregroundStyle(TethysStyle.ink)
            }
        }
        .font(TethysStyle.rowGlyph)
        .frame(width: TethysStyle.avatarSize)
        .accessibilityLabel(label)
    }

    private var label: String {
        switch kind {
        case .passed: "Passed"
        case .failed: "Failed"
        case .warning: "Warning"
        case .waiting: "Waiting"
        case .running: "Checking"
        case .skipped: "Skipped"
        case .event: ""
        }
    }
}
