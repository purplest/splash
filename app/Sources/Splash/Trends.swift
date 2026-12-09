import SwiftUI

/// The Dashboard's marks of time and state: a series' recent line, a figure with its trend under
/// it, a row with a meter under it, and the colours a state wears. The numbers carry the values;
/// these say the shape and how much a state matters.
enum Trend {
    /// A thermal state's colour: nominal's green, then the urgency rising to critical's red. The
    /// word beside the dot carries the state; the dot says how much it matters.
    static func thermal(_ state: String?) -> Color? {
        switch state {
        case "nominal": .green
        case "fair": .yellow
        case "serious": .orange
        case "critical": .red
        default: nil
        }
    }

    /// A memory pressure's colour, on the same terms.
    static func pressure(_ state: String?) -> Color? {
        switch state {
        case "normal": .green
        case "warning": .yellow
        case "critical": .red
        default: nil
        }
    }

    /// A charge's colour against its limit: aside below nine tenths, orange past it, red near the
    /// end of it.
    static func charge(_ fraction: Double?) -> Color? {
        guard let fraction else { return nil }
        if fraction >= 0.97 { return .red }
        return fraction >= 0.9 ? .orange : nil
    }

    /// The share a part makes of a whole, nil where either is unknown or the whole says nothing.
    static func share(_ part: Int64?, of whole: Int64?) -> Double? {
        guard let part, let whole, whole > 0 else { return nil }
        return Double(part) / Double(whole)
    }
}

/// A series' recent line, as a stat tile's trend: the samples left to right against a width,
/// scaled from zero with a little headroom above the tallest, the area under it a wash of its
/// colour. A series flat at zero lies along the bottom; one too short to draw says nothing, and
/// the figure beside it carries the value.
struct Sparkline: View {
    /// The samples, oldest first.
    let samples: [Double]
    /// The line's and the wash's colour.
    var tint: Color = .splash

    var body: some View {
        Canvas { context, size in
            guard samples.count > 1 else { return }
            let top = samples.max() ?? 0
            let domain = top > 0 ? top * 1.05 : 1
            var line = Path()
            var area = Path()
            for (index, sample) in samples.enumerated() {
                let point = CGPoint(x: size.width * CGFloat(index) / CGFloat(samples.count - 1),
                                    y: min(max(size.height * (1 - CGFloat(sample / domain)), 0), size.height))
                if index == 0 {
                    line.move(to: point)
                    area.move(to: point)
                } else {
                    line.addLine(to: point)
                    area.addLine(to: point)
                }
            }
            // The area closes down to the baseline; the line rides over it, thin and round.
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: 0, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(
                Gradient(colors: [tint.opacity(0.14), tint.opacity(0.02)]),
                startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(tint),
                           style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

/// A figure with its trend under it: the value large, the line of its recent samples beneath, and
/// what it is below — as a stat tile, where the value is the figure and the trend says the shape.
struct TrendTile: View {
    let value: String?
    var unit: String?
    let caption: String
    let samples: [Double]
    var help = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value ?? "–")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(AnyShapeStyle(value == nil ? .tertiary : .primary))
                    .monospacedDigit()
                    .contentTransition(.identity)
                if let unit, value != nil {
                    Text(unit).font(.callout).foregroundStyle(.secondary)
                }
            }
            Sparkline(samples: samples).frame(height: 22)
            Text(caption).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .help(help)
    }
}

/// A row with a meter under it: the label at its start, the value at its end in a control's line,
/// and the share between them as a thin bar — the track the card's own shade a step up, the fill
/// the mark's grey, or a state's colour where the share means something (`Trend.charge`).
struct MeterRow: View {
    let label: String
    let value: String?
    let fraction: Double?
    var tint: Color? = nil
    var help = ""

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                Spacer(minLength: 16)
                Text(value ?? "–")
                    .foregroundStyle(value == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.secondary))
                    .monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(scheme == .dark ? 0.08 : 0.06))
                    if let fraction, fraction > 0 {
                        Capsule().fill(tint ?? .secondary)
                            .frame(width: geo.size.width * CGFloat(min(max(fraction, 0), 1)))
                    }
                }
            }
            .frame(height: 4)
        }
        .help(help)
    }
}