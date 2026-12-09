import Foundation
import SwiftUI

/// The width of the Dashboard screen's column, the Server's own (`ServerView`).
private let column: CGFloat = 640

/// The Dashboard screen: what the server that runs says of itself, as its status reports it — its
/// health, how it does and what its engine works on now, the requests it holds, its cache and its
/// SSD, its memory, and what it was started as. It reads the server's own status poll
/// (`Server.askStatus`), as the Server screen's Activity does; it asks nothing of its own. The
/// trends it draws are its own: the polls the Server takes, kept as a history the lines draw.
struct DashboardView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if state.server.phase == .ready {
            GroupedPage(column: column) {
                InstanceSection()
                ThroughputSection()
                EngineSection()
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
        "The Dashboard gathers what the running server says of itself: its health, its speed and its engine's work, its requests, its cache and memory, and what it serves."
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

/// One request the engine holds now: when it came, how far it has got — its stage, its progress
/// and its rate — and what it reads or writes.
private struct RunningRow: View {
    let request: ServedRequest

    var body: some View {
        HStack(spacing: 8) {
            Text(request.time).font(.subheadline).foregroundStyle(.tertiary).frame(width: 56, alignment: .leading)
            indicator
            Text(stage).font(.callout)
            Spacer(minLength: 8)
            Text(tokens).font(.callout).foregroundStyle(.secondary)
            if let rate = request.rate, rate > 0 {
                Text("\(Format.whole(rate)) tok/s").font(.callout).foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .frame(height: 24)
    }

    /// Its progress: a spinner while it waits, a thin bar of what it has read or written of what
    /// it reads or may write, and a spinner where the totals say nothing.
    @ViewBuilder private var indicator: some View {
        switch (request.stage, request.input, request.maxOutput) {
        case (.reading(let read), let input?, _) where input > 0:
            bar(read, input)
        case (.answering(let written), _, let max?) where max > 0:
            bar(written, max)
        default:
            ProgressView().controlSize(.mini)
        }
    }

    private func bar(_ done: Int, _ total: Int) -> some View {
        ProgressView(value: Double(min(done, total)), total: Double(total))
            .controlSize(.mini)
            .frame(width: 64)
    }

    private var stage: String {
        switch request.stage {
        case .waiting(let why): why
        case .reading(let read):
            "Reading \(Int(Double(read) / Double(max(request.input ?? 0, 1)) * 100))%"
        case .answering(let written):
            if let max = request.maxOutput, max > 0 {
                "Answering · \(written.formatted()) of \(max.formatted(.number.notation(.compactName))) out"
            } else {
                "Answering · \(written.formatted()) out"
            }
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
                       dot: Trend.thermal(dashboard.thermal),
                       help: "The Mac's heat as macOS reports it; the Mac slows as it heats")
                Figure(value: dashboard.pressure?.capitalized, caption: "Pressure",
                       dot: Trend.pressure(dashboard.pressure),
                       help: "macOS's memory pressure")
                Figure(value: msParts(dashboard.loopMaxTickMs).0, unit: msParts(dashboard.loopMaxTickMs).1,
                       caption: "Loop step",
                       help: "The engine loop's longest whole step; a status must be answered within 30 s")
            }
            .padding(.vertical, 6)
            .animation(Motion.settle, value: dashboard)
            FactRow(label: "Engine", value: engine(dashboard).0, tint: engine(dashboard).1,
                    help: "The engine's health, its restarts and its queue of requests at its limit")
            if let queue = admission(dashboard) {
                FactRow(label: "Admission", value: queue, tint: .orange,
                        help: "Requests the server holds before the engine takes them, the oldest's wait, and those held, suspended, draining or restoring")
            }
            if let prep = preparation(dashboard) {
                FactRow(label: "Preparation", value: prep.0, tint: prep.1,
                        help: "The frontend's preparation lanes: what tokenizes and templates a request now, what waits for a lane, and the capacity")
            }
            if let weights = weights(dashboard, server.asleep) {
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
        if let stale = dashboard.statusStale, stale, let age = dashboard.statusAgeMs, age > 0 {
            parts.append("status \(msParts(age).0 ?? "")\(msParts(age).1 ?? "") old")
        }
        return (parts.isEmpty ? "healthy" : parts.joined(separator: " · "), wrong ? .red : nil)
    }

    /// The admission queue, nil where none waits and none is held, suspended, draining or
    /// restoring.
    private func admission(_ dashboard: Server.Dashboard) -> String? {
        var parts: [String] = []
        if let waiting = dashboard.admissionWaiting, waiting > 0 { parts.append("\(waiting) waiting") }
        if let memory = dashboard.admissionMemory, memory > 0 { parts.append("\(memory) for memory") }
        if let lanes = dashboard.admissionConcurrency, lanes > 0 { parts.append("\(lanes) for a lane") }
        if let oldest = dashboard.oldestWaitMs, oldest > 0 {
            parts.append("oldest \(msParts(oldest).0 ?? "")\(msParts(oldest).1 ?? "")")
        }
        if let refused = dashboard.admissionRefused, refused > 0 { parts.append("\(refused) held behind a refusal") }
        if let suspended = dashboard.admissionSuspended, suspended > 0 { parts.append("\(suspended) suspended") }
        if dashboard.admissionDraining == true { parts.append("draining") }
        if let restoring = dashboard.admissionRestoring, restoring > 0 { parts.append("\(restoring) restoring") }
        if let stalled = dashboard.stalledWaitMs, stalled > 0 {
            parts.append("stalled \(msParts(stalled).0 ?? "")\(msParts(stalled).1 ?? "")")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The frontend's preparation as a row: what it prepares, what waits and the capacity, nil
    /// where nothing is in it; orange where requests wait.
    private func preparation(_ dashboard: Server.Dashboard) -> (String, Color?)? {
        let active = dashboard.prepActive ?? 0
        let waiting = dashboard.prepWaiting ?? 0
        guard active > 0 || waiting > 0 else { return nil }
        var parts: [String] = []
        if active > 0 { parts.append("\(active) preparing") }
        if waiting > 0 { parts.append("\(waiting) waiting") }
        if let capacity = dashboard.prepCapacity { parts.append("of \(capacity) lanes") }
        return (parts.joined(separator: " · "), waiting > 0 ? .orange : nil)
    }

    /// The weights' idle release as a row: what they do now — released, restoring — the policy and
    /// its restores, nil where the release is off.
    private func weights(_ dashboard: Server.Dashboard, _ asleep: Bool) -> String? {
        guard let idle = dashboard.idleReleaseSeconds else { return nil }
        var parts: [String] = []
        if dashboard.weightsRestoring == true { parts.append("restoring now") }
        else if asleep { parts.append("released") }
        parts.append("after \(duration(idle)) idle")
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

/// How the server does: its answer and reading rates now, as the last half minute's polls say
/// them with their ten minutes' lines under, its time to a first token and between two of a
/// request's tokens, and its drafting, as its status says them since it started.
private struct ThroughputSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let server = state.server
        let activity = server.activity
        let dashboard = server.dashboard
        GroupedSection {
            HStack(spacing: 0) {
                TrendTile(value: server.decodeRate.map(Format.whole), unit: "tok/s", caption: "Answering",
                          samples: server.samples.map { $0.decodeRate ?? 0 },
                          help: rateHelp(server.decodeRate, activity.generation, "answers"))
                TrendTile(value: server.prefillRate.map(Format.whole), unit: "tok/s", caption: "Reading",
                          samples: server.samples.map { $0.prefillRate ?? 0 },
                          help: rateHelp(server.prefillRate, activity.reading, "reads"))
            }
            .padding(.vertical, 6)
            .animation(Motion.settle, value: dashboard)
            HStack(spacing: 0) {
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

    /// A tile's help: the figure as the last half minute says it, the line as the ten minutes say
    /// it, and the average since the server started beside them.
    private func rateHelp(_ now: Double?, _ sinceStart: Double?, _ verb: String) -> String {
        "The rate over the last half minute; the line shows the last ten minutes. Since the server "
            + "started it \(verb)s at \(sinceStart.map(Format.whole) ?? "–") tok/s."
    }

    /// What the draft model drafted and what the target took, nil where no draft runs.
    private func drafting(_ dashboard: Server.Dashboard) -> String? {
        guard let drafted = dashboard.draftedTokens, drafted > 0 else { return nil }
        var parts = ["\(Format.count(drafted)) drafted", "\(Format.count(dashboard.acceptedDraftTokens ?? 0)) accepted"]
        if let rate = dashboard.draftAcceptanceRate { parts.append(percent(rate)) }
        return parts.joined(separator: " · ")
    }
}

/// The engine's own work: what it reads and answers now and what queues for it, its KV page pool
/// and state cache, and anything wrong with the GPU, the spill or the table.
private struct EngineSection: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let dashboard = state.server.dashboard
        GroupedSection {
            HStack(spacing: 0) {
                Figure(value: dashboard.prefilling.map(Format.count), caption: "Prefilling",
                       help: "Requests the engine reads prompts for, now")
                Figure(value: dashboard.decoding.map(Format.count), caption: "Decoding",
                       help: "Requests the engine answers now")
                Figure(value: dashboard.queued.map(Format.count), caption: "Queued",
                       help: "Requests the scheduler queues for the engine, now")
            }
            .padding(.vertical, 6)
            .animation(Motion.settle, value: dashboard)
            if let pool = kvPool(dashboard) {
                MeterRow(label: "KV pool", value: pool.value, fraction: pool.fraction, help: pool.help)
            }
            if let states = stateCache(dashboard) {
                FactRow(label: "State cache", value: states.0, tint: states.1,
                        help: "The cached conversation states: their entries, those in use, what they hold, and what the disk and the offloads have done for them")
            }
            if let waits = waits(dashboard) {
                FactRow(label: "Waits", value: waits,
                        help: "What the scheduler's queue holds beyond admission: requests waiting for a shared prefix, for memory or for a mask")
            }
            if let spill = spill(dashboard) {
                FactRow(label: "KV spill", value: spill, tint: .orange,
                        help: "KV pages the engine has spilled to the SSD for want of memory, and those it has taken back")
            }
            if let table = table(dashboard) {
                FactRow(label: "Table reads", value: table, tint: .red,
                        help: "Reads of the streamed table that failed")
            }
            if let metal = metal(dashboard) {
                FactRow(label: "GPU", value: metal, tint: .red,
                        help: "The engine's own word on the GPU's health")
            }
        } header: {
            SectionTitle(text: "Engine")
        }
    }

    /// The KV page pool as a meter row: the pages active of those allocated, with what they hold
    /// and what the freed pages can give back in the help; nil where the status says none.
    private func kvPool(_ dashboard: Server.Dashboard) -> (value: String, fraction: Double, help: String)? {
        guard let active = dashboard.kvPagesActive, let allocated = dashboard.kvPagesAllocated,
              allocated > 0 else { return nil }
        var help = "The KV page pool: \(Format.count(active)) of \(Format.count(allocated)) pages active."
        if let bytes = dashboard.kvActiveBytes { help += " They hold \(Format.size(bytes))." }
        if let reclaimable = dashboard.kvReclaimableBytes {
            help += " The cache of freed pages can give back \(Format.size(reclaimable))."
        }
        return ("\(Format.count(active)) of \(Format.count(allocated)) pages",
                Double(active) / Double(allocated), help)
    }

    /// The state cache as a row, nil where the status says none; orange where an offload failed.
    private func stateCache(_ dashboard: Server.Dashboard) -> (String, Color?)? {
        guard let entries = dashboard.stateEntries else { return nil }
        var parts = ["\(Format.count(entries)) entries"]
        if let inUse = dashboard.stateInUse, inUse > 0 { parts.append("\(inUse) in use") }
        if let bytes = dashboard.stateBytes, bytes > 0 { parts.append(Format.memory(bytes)) }
        if let diskHits = dashboard.stateDiskHits, diskHits > 0 { parts.append("\(diskHits) disk hits") }
        if let offloads = dashboard.stateOffloads, offloads > 0 { parts.append("\(offloads) offloads") }
        if let evictions = dashboard.stateEvictions, evictions > 0 { parts.append("\(evictions) evicted") }
        return (parts.joined(separator: " · "), (dashboard.stateOffloadFailures ?? 0) > 0 ? .orange : nil)
    }

    /// What the scheduler's queue holds beyond admission, nil where nothing waits.
    private func waits(_ dashboard: Server.Dashboard) -> String? {
        var parts: [String] = []
        if let prefix = dashboard.waitingPrefix, prefix > 0 { parts.append("\(prefix) for a prefix") }
        if let memory = dashboard.waitingResources, memory > 0 { parts.append("\(memory) for memory") }
        if let mask = dashboard.waitingMask, mask > 0 { parts.append("\(mask) for a mask") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The KV spill, nil where none spilled.
    private func spill(_ dashboard: Server.Dashboard) -> String? {
        guard let moves = dashboard.spillMoves, moves > 0 else { return nil }
        var parts = ["\(moves) moves"]
        if let unspills = dashboard.spillUnspills, unspills > 0 { parts.append("\(unspills) unspilled") }
        return parts.joined(separator: " · ")
    }

    /// The streamed table's read errors, nil where none.
    private func table(_ dashboard: Server.Dashboard) -> String? {
        guard let errors = dashboard.tableReadErrors, errors > 0 else { return nil }
        return "\(errors) read \(errors == 1 ? "error" : "errors")"
    }

    /// The GPU's own word against its health, nil where it is healthy or says nothing.
    private func metal(_ dashboard: Server.Dashboard) -> String? {
        guard let healthy = dashboard.metalHealthy, !healthy else { return nil }
        return dashboard.metalFailure.flatMap { $0.isEmpty ? nil : $0 } ?? "not healthy"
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
                       tint: (dashboard.timedOut ?? 0) > 0 ? .orange : nil,
                       help: "Requests that reached their deadline")
                Figure(value: dashboard.failed.map(Format.count), caption: "Failed", compact: true,
                       tint: (dashboard.failed ?? 0) > 0 ? .red : nil,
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
            if let refusals = refusals(dashboard) {
                FactRow(label: "Refusals", value: refusals, tint: .red,
                        help: "The engine's own failures beside the requests' counts: those it turned away past its memory ledger, and those that failed on the GPU")
            }
        } header: {
            SectionTitle(text: "Requests")
        }
    }

    /// The engine's refusals past its ledger and on its GPU, nil where neither happened.
    private func refusals(_ dashboard: Server.Dashboard) -> String? {
        var parts: [String] = []
        if let capacity = dashboard.capacityFailures, capacity > 0 { parts.append("\(capacity) past capacity") }
        if let metal = dashboard.metalFailures, metal > 0 { parts.append("\(metal) on the GPU") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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
            if let tokenizer = tokenizer(dashboard) {
                FactRow(label: "Tokenizer cache", value: tokenizer,
                        help: "The tokenized prompts the cache holds: its hits and misses, the tokens it reused, what it holds, and those it evicted")
            }
            if let reason = server.cacheOff {
                FactRow(label: "SSD cache", value: reason, tint: .orange,
                        help: "Why the SSD cache the launch options ask for is off")
            } else if let cache = cacheMeter(dashboard) {
                MeterRow(label: "SSD cache", value: cache.value, fraction: cache.fraction, help: cache.help)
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
            if let kvFailures = kvFailures(dashboard) {
                FactRow(label: "KV copies", value: kvFailures, tint: .orange,
                        help: "The SSD cache's KV restores, copies and demotions that failed, each recomputed or given up, and the pages pending their copy")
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

    /// What the cache holds of its capacity as a meter row, with whether it persists and what the
    /// volume has free in the help; nil where the capacity says nothing.
    private func cacheMeter(_ dashboard: Server.Dashboard) -> (value: String, fraction: Double, help: String)? {
        guard let used = dashboard.diskUsedBytes, let capacity = dashboard.diskCapacityBytes,
              capacity > 0 else { return nil }
        var help = "What the cache holds of its capacity, and whether it persists."
        if let volume = dashboard.volumeAvailableBytes { help += " The volume has \(Format.size(volume)) free." }
        return ("\(Format.size(used)) of \(Format.size(capacity)) · \(dashboard.diskPersistent == true ? "persistent" : "not persistent")",
                Double(used) / Double(capacity), help)
    }

    /// The tokenizer cache as a row: its hits and misses, the tokens it reused, what it holds and
    /// those it evicted, nil where it has served none.
    private func tokenizer(_ dashboard: Server.Dashboard) -> String? {
        let hits = dashboard.tokenizerHits ?? 0
        let misses = dashboard.tokenizerMisses ?? 0
        guard hits + misses > 0 else { return nil }
        var parts = ["\(Format.count(hits)) hits", "\(Format.count(misses)) misses"]
        if let reused = dashboard.tokenizerReusedTokens, reused > 0 { parts.append("\(Format.count(reused)) tokens reused") }
        if let bytes = dashboard.tokenizerBytes, bytes > 0 { parts.append(Format.size(bytes)) }
        if let evictions = dashboard.tokenizerEvictions, evictions > 0 { parts.append("\(Format.count(evictions)) evicted") }
        return parts.joined(separator: " · ")
    }

    /// The SSD cache's KV failures and its pages pending their copy, nil where none.
    private func kvFailures(_ dashboard: Server.Dashboard) -> String? {
        var parts: [String] = []
        if let restores = dashboard.kvRestoreFailures, restores > 0 { parts.append("\(restores) restores failed") }
        if let copies = dashboard.kvCopyFailures, copies > 0 { parts.append("\(copies) copies failed") }
        if let demotions = dashboard.kvDemotionFailures, demotions > 0 { parts.append("\(demotions) demotions failed") }
        if let pending = dashboard.kvPendingPages, pending > 0 { parts.append("\(pending) pages pending") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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
        let server = state.server
        let activity = server.activity
        let dashboard = server.dashboard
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
            // What it held over the history's span, as a line: the figure above says now, this
            // says how it got there.
            VStack(alignment: .leading, spacing: 4) {
                Sparkline(samples: server.samples.compactMap { $0.memory.map(Double.init) }).frame(height: 26)
                Text(spanLabel(server)).font(.caption).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 6)
            if let ledger = ledger(dashboard) {
                MeterRow(label: "Ledger", value: ledger.0, fraction: ledger.1, tint: Trend.charge(ledger.1),
                         help: "What the engine's memory ledger charges against its limit, and the headroom above it; orange past nine tenths of the limit")
            }
            ForEach(dashboard.accounts) { account in
                FactRow(label: accountName(account.name), value: accountText(account),
                        help: "One account of the engine's memory ledger: what it holds and its cap")
            }
            if let denials = denials(dashboard) {
                FactRow(label: "Denials", value: denials, tint: .orange,
                        help: "The reservations the ledger has denied, and whether the engine may grow its charge")
            }
        } header: {
            SectionTitle(text: "Memory")
        }
    }

    /// The history's span as a caption's words: what the line covers, from its first poll to its
    /// last; nothing where it holds none.
    private func spanLabel(_ server: Server) -> String {
        guard let first = server.samples.first, let last = server.samples.last,
              first.at != last.at else { return "Held memory" }
        return "Held memory · last \(duration(last.at.timeIntervalSince(first.at)))"
    }

    /// The charge against the limit and the headroom above it, as a meter row's words and share;
    /// nil where the ledger says none.
    private func ledger(_ dashboard: Server.Dashboard) -> (String, Double)? {
        guard let charged = dashboard.chargedBytes, let limit = dashboard.limitBytes, limit > 0 else { return nil }
        var parts = ["\(Format.memory(charged)) charged of \(Format.memory(limit))"]
        if let headroom = dashboard.headroomBytes { parts.append("\(Format.memory(headroom)) headroom") }
        return (parts.joined(separator: " · "), Double(charged) / Double(limit))
    }

    /// The ledger's refusals, nil where it denied none and growth stands.
    private func denials(_ dashboard: Server.Dashboard) -> String? {
        var parts: [String] = []
        if let denied = dashboard.deniedReservations, denied > 0 { parts.append("\(denied) denied") }
        if dashboard.growthAllowed == false { parts.append("growth off") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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

    /// The Neural Engine split's state, why where it says one, and what the split has done: the
    /// share of the rows it takes, its time, its evaluations and its reruns.
    private func ane(_ dashboard: Server.Dashboard) -> String? {
        guard let state = dashboard.aneState else { return nil }
        let word: String = switch state {
        case "split": "Split"
        case "stopped": "Stopped"
        default: "Off"
        }
        var detail = word
        if let reason = dashboard.aneReason { detail += " — \(reason)" }
        if state == "split" {
            var numbers: [String] = []
            if let share = dashboard.aneShare, share > 0 { numbers.append("\(percent(share)) of rows") }
            if let ms = dashboard.aneMs, ms > 0 {
                let parts = msParts(ms)
                numbers.append("\(parts.0 ?? "")\(parts.1 ?? "") on the engine")
            }
            if let evaluations = dashboard.aneEvaluations, evaluations > 0 {
                numbers.append("\(Format.count(evaluations)) evaluations")
            }
            if let reruns = dashboard.aneReruns, reruns > 0 { numbers.append("\(reruns) reruns") }
            if !numbers.isEmpty { detail += " · " + numbers.joined(separator: " · ") }
        }
        return detail
    }

    /// Web search's switch, engine, rounds and results per query, nil where the status says none.
    private func webSearch(_ dashboard: Server.Dashboard) -> String? {
        guard let enabled = dashboard.webSearchEnabled else { return nil }
        guard enabled else { return "Off" }
        var parts = ["On", dashboard.webSearchEngine ?? "auto"]
        if let rounds = dashboard.webSearchRounds { parts.append("\(rounds) rounds") }
        if let results = dashboard.webSearchResults { parts.append("\(results) per query") }
        return parts.joined(separator: " · ")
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