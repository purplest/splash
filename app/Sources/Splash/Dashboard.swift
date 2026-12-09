import Foundation
import SwiftUI

/// The width of the Dashboard screen's column, the Server's own (`ServerView`).
private let column: CGFloat = 640

/// The Dashboard screen: what the server that runs says of itself, as its status reports it — its
/// health, how it does, the requests it holds, its cache and its SSD, its memory, and what it was
/// started as. It reads the server's own status poll (`Server.askStatus`), as the Server screen's
/// Activity does; it asks nothing of its own.
struct DashboardView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if state.server.phase == .ready {
            GroupedPage(column: column) {
                InstanceSection()
                ThroughputSection()
                RequestsSection()
                CacheSection()
                MemorySection()
                SetupSection()
            }
        } else {
            ContentUnavailableView(emptyTitle, systemImage: emptySymbol, description: Text(emptyMessage))
        }
    }

    private var emptyTitle: String {
        switch state.server.phase {
        case .starting: "Starting the model…"
        case .stopping: "Stopping the model…"
        case .failed: "The server failed"
        default: "The server is not running"
        }
    }

    private var emptySymbol: String {
        switch state.server.phase {
        case .starting, .stopping: "hourglass"
        case .failed: "exclamationmark.triangle"
        default: "server.rack"
        }
    }

    private var emptyMessage: String {
        "The Dashboard gathers what the running server says of itself: its health, its speed, its requests, its cache and memory, and what it serves."
    }
}

/// A row of the Dashboard's cards: a label, and what the status says of it. `tint` gives a row
/// that says something is wrong its own colour; nil shows the value as the Server's rows show it.
private struct FactRow: View {
    let label: String
    var value: String?
    var tint: Color? = nil
    var help = ""

    var body: some View {
        LabeledContent {
            Text(value ?? "–")
                .foregroundStyle(value == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(tint ?? .secondary))
        } label: {
            Text(label)
        }
        .help(help)
    }
}

/// One request the engine holds now: when it came, how far it has got, and what it reads or writes.
private struct RunningRow: View {
    let request: ServedRequest

    var body: some View {
        HStack(spacing: 8) {
            Text(request.time).font(.subheadline).foregroundStyle(.tertiary).frame(width: 56, alignment: .leading)
            ProgressView().controlSize(.mini)
            Text(stage).font(.callout)
            Spacer(minLength: 8)
            Text(tokens).font(.callout).foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .frame(height: 22)
    }

    private var stage: String {
        switch request.stage {
        case .waiting(let why): why
        case .reading(let read):
            "Reading \(Int(Double(read) / Double(max(request.input ?? 0, 1)) * 100))%"
        case .answering(let written):
            "Answering · \(written.formatted()) out"
        }
    }

    private var tokens: String {
        guard let input = request.input?.formatted() else { return "–" }
        return "\(input) in"
    }
}

/// A share as a percentage: 84%, or 8.4% under one tenth.
private func percent(_ share: Double) -> String {
    let value = share * 100
    return value.formatted(.number.precision(.fractionLength(value < 10 ? 1 : 0))) + "%"
}

/// A time in milliseconds as `Format.latency` says it: 136 ms, or 1.4 s; nil for none.
private func msParts(_ milliseconds: Double?) -> (String?, String?) {
    guard let milliseconds, milliseconds > 0 else { return (nil, nil) }
    let rounded = milliseconds.rounded()
    return rounded < 1000 ? (Format.whole(rounded), "ms")
        : ((rounded / 1000).formatted(.number.precision(.fractionLength(1))), "s")
}

/// Bytes as a Figure's value and unit, in decimal units: 152.6 and MB.
private func sizeParts(_ bytes: Int64?) -> (String?, String?) {
    guard let bytes else { return (nil, nil) }
    let parts = Format.parts(Format.size(bytes))
    return (parts.0, parts.1)
}

/// Bytes as a Figure's value and unit, in binary units: 38.2 and GB.
private func memParts(_ bytes: Int64?) -> (String?, String?) {
    guard let bytes else { return (nil, nil) }
    let parts = Format.parts(Format.memory(bytes))
    return (parts.0, parts.1)
}

/// A span as the Dashboard says it: 45s, 9m 30s, 1h, 2h 13m, 3d 4h.
private func duration(_ seconds: Double) -> String {
    guard seconds >= 0 else { return "–" }
    let minutes = Int(seconds / 60)
    if minutes < 1 { return "\(Int(seconds))s" }
    if minutes < 60 { let rest = Int(seconds) % 60; return rest == 0 ? "\(minutes)m" : "\(minutes)m \(rest)s" }
    let hours = minutes / 60
    if hours < 48 { let rest = minutes % 60; return rest == 0 ? "\(hours)h" : "\(hours)h \(rest)m" }
    return "\(hours / 24)d \(hours % 24)h"
}

/// An account's name as its row says it: `state_staging` as State staging.
private func accountName(_ name: String) -> String {
    name.replacingOccurrences(of: "_", with: " ").capitalized
}

/// What bounds the context, as the plan says it.
private func boundText(_ bound: String?) -> String? {
    switch bound {
    case "model": "the model's window"
    case "memory": "memory"
    case "disk": "the SSD cache's room"
    default: nil
    }
}

/// The instance as it is: what serves and for how long, the Mac's heat and memory pressure, the
/// engine loop's longest step, the transport, the admission queue, the console and the weights'
/// idle release.
private struct InstanceSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let server = state.server
        let dashboard = server.dashboard
        GroupedSection {
            HStack(spacing: 0) {
                Figure(value: server.serving.rawValue, caption: "Serving",
                       help: server.asleep ? "Its weights' memory is given back while it is idle"
                                           : "Answering requests")
                Figure(value: duration(Date.now.timeIntervalSince(server.since)), caption: "Up for",
                       help: "Since the server started")
                Figure(value: dashboard.thermal?.capitalized, caption: "Thermal",
                       help: "The Mac's heat as macOS reports it; the Mac slows as it heats")
                Figure(value: dashboard.pressure?.capitalized, caption: "Pressure",
                       help: "macOS's memory pressure")
                Figure(value: msParts(dashboard.loopMaxTickMs).0, unit: msParts(dashboard.loopMaxTickMs).1,
                       caption: "Loop step",
                       help: "The engine loop's longest whole step; a status must be answered within 30 s")
            }
            .padding(.vertical, 6)
            .animation(Motion.settle, value: dashboard)
            FactRow(label: "Engine", value: engine(dashboard).0, tint: engine(dashboard).1,
                    help: "The engine's health, its restarts and its queue of requests at its limit")
            if let waiting = admission(dashboard) {
                FactRow(label: "Admission", value: waiting, tint: .orange,
                        help: "Requests the server holds before the engine takes them, and the oldest's wait")
            }
            if let weights = weights(dashboard) {
                FactRow(label: "Weights", value: weights,
                        tint: (dashboard.restoreFailures ?? 0) > 0 ? .orange : nil,
                        help: "The weights give their memory back while the server is idle, and come back for a request")
            }
            if let dropped = console(dashboard) {
                FactRow(label: "Console", value: dropped, tint: .orange,
                        help: "Console lines the server dropped because stdout or stderr stopped draining")
            }
        } header: {
            SectionTitle(text: "Instance")
        }
    }

    /// The transport as a row: what went wrong, in red where it did, beside the restarts and the
    /// queue; `healthy` where nothing says otherwise.
    private func engine(_ dashboard: Server.Dashboard) -> (String?, Color?) {
        var parts: [String] = []
        var wrong = false
        if let error = dashboard.transportError {
            parts.append(error)
            wrong = true
        } else if let stopped = dashboard.transportStopped, stopped {
            parts.append("not restarting again")
            wrong = true
        }
        if let restarts = dashboard.restarts, restarts > 0 {
            parts.append("\(restarts) restart\(restarts == 1 ? "" : "s")")
        }
        if let pending = dashboard.pending, let limit = dashboard.pendingLimit {
            parts.append("queue \(pending)/\(limit)")
        }
        return (parts.isEmpty ? "healthy" : parts.joined(separator: " · "), wrong ? .red : nil)
    }

    /// The admission queue, nil where none waits.
    private func admission(_ dashboard: Server.Dashboard) -> String? {
        guard let waiting = dashboard.admissionWaiting, waiting > 0 else { return nil }
        var parts = ["\(waiting) waiting"]
        if let memory = dashboard.admissionMemory, memory > 0 { parts.append("\(memory) for memory") }
        if let lanes = dashboard.admissionConcurrency, lanes > 0 { parts.append("\(lanes) for a lane") }
        if let oldest = dashboard.oldestWaitMs, oldest > 0 {
            parts.append("oldest \(msParts(oldest).0 ?? "")\(msParts(oldest).1 ?? "")")
        }
        return parts.joined(separator: " · ")
    }

    /// The weights' idle release and its restores, nil where the release is off.
    private func weights(_ dashboard: Server.Dashboard) -> String? {
        guard let idle = dashboard.idleReleaseSeconds else { return nil }
        var parts = ["released after \(duration(idle)) idle"]
        if let restores = dashboard.restores { parts.append("\(restores) restores") }
        if let failures = dashboard.restoreFailures, failures > 0 { parts.append("\(failures) failed") }
        return parts.joined(separator: " · ")
    }

    /// The dropped console lines, nil where none dropped.
    private func console(_ dashboard: Server.Dashboard) -> String? {
        guard let dropped = dashboard.droppedLines, dropped > 0 else { return nil }
        return "\(dropped) lines dropped"
    }
}

/// How the server does: its average speeds, its time to a first token and between two of a
/// request's tokens, and its drafting, as its status says them since it started.
private struct ThroughputSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let activity = state.server.activity
        let dashboard = state.server.dashboard
        GroupedSection {
            HStack(spacing: 0) {
                Figure(value: activity.generation.map(Format.whole), unit: "tok/s", caption: "Answering",
                       help: "Average since the server started")
                Figure(value: activity.reading.map(Format.whole), unit: "tok/s", caption: "Reading",
                       help: "Average since the server started")
                Figure(value: activity.firstToken.map { Format.latency($0).0 },
                       unit: activity.firstToken.map { Format.latency($0).1 }, caption: "First token",
                       help: "Median time to a first token since the server started")
                Figure(value: msParts(dashboard.ttftP95).0, unit: msParts(dashboard.ttftP95).1,
                       caption: "First token p95", help: "The 95th percentile of time to a first token")
                Figure(value: msParts(dashboard.itlP50).0, unit: msParts(dashboard.itlP50).1,
                       caption: "Between tokens",
                       help: "Median time between two of a request's tokens, as a streaming client sees it")
            }
            .padding(.vertical, 6)
            .animation(Motion.settle, value: dashboard)
            if let drafting = drafting(dashboard) {
                FactRow(label: "Drafting", value: drafting,
                        help: "The draft model's tokens since the engine started, and the share the target accepted")
            }
        } header: {
            SectionTitle(text: "Throughput")
        }
    }

    /// What the draft model drafted and what the target took, nil where no draft runs.
    private func drafting(_ dashboard: Server.Dashboard) -> String? {
        guard let drafted = dashboard.draftedTokens, drafted > 0 else { return nil }
        var parts = ["\(Format.count(drafted)) drafted", "\(Format.count(dashboard.acceptedDraftTokens ?? 0)) accepted"]
        if let rate = dashboard.draftAcceptanceRate { parts.append(percent(rate)) }
        return parts.joined(separator: " · ")
    }
}

/// The requests: the counts since the server started, and the ones the engine holds now.
private struct RequestsSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let activity = state.server.activity
        let dashboard = state.server.dashboard
        let running = state.server.requests.filter(\.running)
        GroupedSection {
            HStack(spacing: 0) {
                Figure(value: dashboard.submitted.map(Format.count), caption: "Submitted", compact: true,
                       help: "Since the server started")
                Figure(value: activity.served.formatted(), caption: "Answered", compact: true,
                       help: "Since the server started; one a stop sequence ended counts here, not as cancelled")
                Figure(value: dashboard.cancelled.map(Format.count), caption: "Cancelled", compact: true)
                Figure(value: dashboard.timedOut.map(Format.count), caption: "Timed out", compact: true,
                       help: "Requests that reached their deadline")
                Figure(value: dashboard.failed.map(Format.count), caption: "Failed", compact: true,
                       help: "The engine's own failures, not deadlines")
            }
            .padding(.vertical, 6)
            .animation(Motion.settle, value: dashboard)
            ForEach(running) { request in
                RunningRow(request: request)
            }
            if running.isEmpty {
                Text("None running.").font(.callout).foregroundStyle(.tertiary).frame(height: 22)
            }
        } header: {
            SectionTitle(text: "Requests")
        }
    }
}

/// The cache and the SSD: what resumed and from where, what the cache read and wrote, the
/// write-behind queue, and any damage it saw.
private struct CacheSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let server = state.server
        let activity = server.activity
        let dashboard = server.dashboard
        GroupedSection {
            HStack(spacing: 0) {
                Figure(value: dashboard.tokenHitRate.map { percent($0) }, caption: "Token hits",
                       help: "The prompt tokens resumed from the cache over all that started")
                Figure(value: dashboard.requestHitRate.map { percent($0) }, caption: "Request hits",
                       help: "The requests that resumed from any cached prefix over all that started")
                Figure(value: activity.cached > 0 ? Format.count(activity.cached) : nil, caption: "From cache",
                       help: "The tokens resumed from the cache since the server started")
                Figure(value: sizeParts(dashboard.diskReadBytes).0, unit: sizeParts(dashboard.diskReadBytes).1,
                       caption: "Disk read", help: "Bytes the SSD cache served since the server started")
                Figure(value: sizeParts(dashboard.diskWrittenLastHour).0,
                       unit: sizeParts(dashboard.diskWrittenLastHour).1, caption: "Written 1h",
                       help: "Bytes the SSD cache wrote over the last hour the Mac was awake")
            }
            .padding(.vertical, 6)
            .animation(Motion.settle, value: dashboard)
            if let prompts = prompts(dashboard, activity) {
                FactRow(label: "Prompts", value: prompts,
                        help: "The prompt tokens that started, and of them those the cache resumed — from RAM and from the SSD")
            }
            if let reason = server.cacheOff {
                FactRow(label: "SSD cache", value: reason, tint: .orange,
                        help: "Why the SSD cache the launch options ask for is off")
            } else if let cache = cache(dashboard) {
                FactRow(label: "SSD cache", value: cache,
                        help: "What the cache holds of its capacity, and whether it persists")
            }
            if let writes = writes(dashboard) {
                FactRow(label: "Writes", value: writes,
                        tint: dashboard.writesGated != nil && dashboard.writesGated != "no" ? .orange : nil,
                        help: "What the SSD cache wrote, and whether its write budget gates it")
            }
            if let behind = writeBehind(dashboard) {
                FactRow(label: "Write-behind", value: behind,
                        help: "The restore points the SSD cache has still to copy and has copied; with the persistent cache a point is written once it falls due")
            }
            if let damage = damage(dashboard) {
                FactRow(label: "Damage", value: damage, tint: .orange,
                        help: "Copies taken back whose first read failed their checksums, each given up and recomputed")
            }
        } header: {
            SectionTitle(text: "Cache and SSD")
        }
    }

    /// The prompts and their reuse, nil where the status says none.
    private func prompts(_ dashboard: Server.Dashboard, _ activity: Server.Activity) -> String? {
        guard let prompt = dashboard.promptTokens else { return nil }
        var parts = ["\(Format.count(prompt)) in"]
        if activity.cached > 0 {
            parts.append("\(Format.count(activity.cached)) resumed")
            if let disk = dashboard.reusedDiskTokens, disk > 0 { parts.append("\(Format.count(disk)) from SSD") }
        }
        return parts.joined(separator: " · ")
    }

    /// What the cache holds of its capacity, and whether it persists.
    private func cache(_ dashboard: Server.Dashboard) -> String? {
        guard let capacity = dashboard.diskCapacityBytes else { return nil }
        var parts: [String] = []
        if let used = dashboard.diskUsedBytes { parts.append("\(Format.size(used)) of \(Format.size(capacity))") }
        parts.append(dashboard.diskPersistent == true ? "persistent" : "not persistent")
        return parts.joined(separator: " · ")
    }

    /// What the cache wrote this hour and day, and whether its writes are gated.
    private func writes(_ dashboard: Server.Dashboard) -> String? {
        var parts: [String] = []
        if let hour = dashboard.diskWrittenLastHour { parts.append("\(Format.size(hour)) this hour") }
        if let day = dashboard.diskWrittenLastDay { parts.append("\(Format.size(day)) this day") }
        if let gated = dashboard.writesGated, gated != "no" { parts.append("writes gated (\(gated))") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The write-behind queue, nil where the cache reports none.
    private func writeBehind(_ dashboard: Server.Dashboard) -> String? {
        guard let waiting = dashboard.writeBehindWaiting else { return nil }
        return "\(waiting) waiting · \(dashboard.writeBehindDurable ?? 0) copied"
    }

    /// The copies whose checksums failed, nil where none did.
    private func damage(_ dashboard: Server.Dashboard) -> String? {
        guard let failures = dashboard.checksumFailures, failures > 0 else { return nil }
        return "\(failures) copies recomputed"
    }
}

/// The memory: what the engine holds and its peak, the ledger's charge, headroom and limit, what
/// the host has free, and each account's current against its cap.
private struct MemorySection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let activity = state.server.activity
        let dashboard = state.server.dashboard
        GroupedSection {
            HStack(spacing: 0) {
                Figure(value: memParts(activity.memory).0, unit: memParts(activity.memory).1, caption: "Held",
                       help: "What the engine holds in memory now")
                Figure(value: memParts(dashboard.peakBytes).0, unit: memParts(dashboard.peakBytes).1,
                       caption: "Peak", help: "What it has held since the engine started")
                Figure(value: memParts(dashboard.headroomBytes).0, unit: memParts(dashboard.headroomBytes).1,
                       caption: "Headroom", help: "The ledger's headroom above its charge")
                Figure(value: memParts(dashboard.hostAvailableBytes).0,
                       unit: memParts(dashboard.hostAvailableBytes).1, caption: "Host free",
                       help: "What the host has available, as macOS counts it")
            }
            .padding(.vertical, 6)
            .animation(Motion.settle, value: dashboard)
            if let ledger = ledger(dashboard) {
                FactRow(label: "Ledger", value: ledger,
                        help: "What the engine's memory ledger charges against its limit")
            }
            ForEach(dashboard.accounts) { account in
                FactRow(label: accountName(account.name), value: accountText(account),
                        help: "One account of the engine's memory ledger: what it holds and its cap")
            }
        } header: {
            SectionTitle(text: "Memory")
        }
    }

    /// The charge against the limit and the headroom above it.
    private func ledger(_ dashboard: Server.Dashboard) -> String? {
        guard let charged = dashboard.chargedBytes, let limit = dashboard.limitBytes else { return nil }
        var parts = ["\(Format.memory(charged)) charged of \(Format.memory(limit))"]
        if let headroom = dashboard.headroomBytes { parts.append("\(Format.memory(headroom)) headroom") }
        return parts.joined(separator: " · ")
    }

    /// An account's current against its cap.
    private func accountText(_ account: Server.Dashboard.Account) -> String? {
        guard let current = account.current else { return nil }
        guard let cap = account.cap else { return Format.memory(current) }
        return "\(Format.memory(current)) of \(Format.memory(cap))"
    }
}

/// What the server serves: the model, the Mac, the context and what bounds it, the precision, the
/// Neural Engine, web search, vision and reasoning.
private struct SetupSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let server = state.server
        let dashboard = server.dashboard
        GroupedSection {
            FactRow(label: "Model", value: server.model)
            FactRow(label: "Mac", value: mac(dashboard), help: "The Mac and its memory as the engine's plan says it")
            FactRow(label: "Context", value: context(server, dashboard),
                    help: "The tokens a conversation can hold, and what bounds it")
            FactRow(label: "Precision", value: precision(dashboard),
                    help: "The KV format and the precisions the cached states and the activations run at")
            if let ane = ane(dashboard) {
                FactRow(label: "Neural Engine", value: ane,
                        help: "The prefill FFN's Neural Engine split, and why it is off where it is")
            }
            if let search = webSearch(dashboard) {
                FactRow(label: "Web search", value: search,
                        help: "The server's built-in web search, as its status says it")
            }
            FactRow(label: "Vision", value: server.acceptsImages ? "Images and PDFs" : "Text only")
            if let reasoning = reasoning(server.reasoning) {
                FactRow(label: "Reasoning", value: reasoning,
                        help: "What a reasoning effort does to the model, as `/v1/models` says it")
            }
        } header: {
            SectionTitle(text: "Setup")
        }
    }

    /// The Mac as the engine's plan says it.
    private func mac(_ dashboard: Server.Dashboard) -> String? {
        var parts: [String] = []
        if let name = dashboard.deviceName { parts.append(name) }
        if let cores = dashboard.gpuCores { parts.append("\(cores) GPU cores") }
        if let memory = dashboard.physicalMemoryBytes { parts.append(Format.memory(memory)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The context it serves and what bounds it.
    private func context(_ server: Server, _ dashboard: Server.Dashboard) -> String? {
        guard let tokens = server.context else { return nil }
        var parts = [ContextLength.title(tokens)]
        if let bound = boundText(dashboard.contextBound) { parts.append("bounded by \(bound)") }
        return parts.joined(separator: " · ")
    }

    /// The KV format and the precisions beside it.
    private func precision(_ dashboard: Server.Dashboard) -> String? {
        var parts: [String] = []
        if let kv = dashboard.kvFormat { parts.append("KV \(kv)") }
        if let states = dashboard.cachedStates { parts.append("states \(states)") }
        if let activations = dashboard.activations { parts.append("activations \(activations)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The Neural Engine split's state, and why where it says one.
    private func ane(_ dashboard: Server.Dashboard) -> String? {
        guard let state = dashboard.aneState else { return nil }
        let word: String = switch state {
        case "split": "Split"
        case "stopped": "Stopped"
        default: "Off"
        }
        if let reason = dashboard.aneReason { return "\(word) — \(reason)" }
        return word
    }

    /// Web search's switch and engine, nil where the status says none.
    private func webSearch(_ dashboard: Server.Dashboard) -> String? {
        guard let enabled = dashboard.webSearchEnabled else { return nil }
        return enabled ? "On · \(dashboard.webSearchEngine ?? "auto")" : "Off"
    }

    /// What a reasoning effort does to the model.
    private func reasoning(_ reasoning: Server.Reasoning?) -> String? {
        guard let reasoning else { return nil }
        var parts: [String] = []
        if let effort = reasoning.`default` { parts.append("default \(effort)") }
        if !reasoning.efforts.isEmpty { parts.append(reasoning.efforts.joined(separator: ", ")) }
        if reasoning.thinks == false { parts.append("the model decides") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}