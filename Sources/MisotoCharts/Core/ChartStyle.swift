import MisotoTheme
import SwiftUI

/// The colours a chart gives its series, in order. An app sets its own once at the root with
/// ``SwiftUI/View/chartPalette(_:)``; without one the palette is derived from the theme's roles.
public struct ChartPalette: Sendable {
    public var series: [Color]
    /// The colour of the one mark a chart sets apart: the peak column, today's ring, the median's rule, the dot
    /// where a share peaked, the "now" rule across a chart of spans. Nil keeps the ink each chart gave that mark
    /// before the role existed (its series colour for a column, the theme's ink for a ring or a rule), so a
    /// palette without one draws exactly as it always has.
    public var accent: Color?
    /// The accent as text: the figure on the peak column, the median's label. Nil uses ``accent``; set it when
    /// the accent that reads as a fill does not reach text contrast on the app's paper.
    public var accentText: Color?

    public init(series: [Color], accent: Color? = nil, accentText: Color? = nil) {
        self.series = series
        self.accent = accent
        self.accentText = accentText
    }

    /// The colour of series `index`, cycling when a chart has more series than the palette has colours.
    public func color(_ index: Int) -> Color {
        guard !series.isEmpty else { return .primary }
        return series[((index % series.count) + series.count) % series.count]
    }

    /// The palette a theme implies: its accent first, then ink tones and its status hues. Two tones of one ink
    /// stay apart when a brand's accent is its ink.
    public static func themed(_ theme: Theme) -> ChartPalette {
        ChartPalette(series: [
            theme.colors.accent,
            theme.colors.ink.opacity(ChartMetrics.secondTone),
            theme.colors.warning,
            theme.colors.error,
            theme.colors.ink.opacity(ChartMetrics.thirdTone),
            theme.colors.success,
        ])
    }
}

extension EnvironmentValues {
    /// The app's chart palette; nil derives one from the theme.
    @Entry public var chartPalette: ChartPalette?
}

extension View {
    /// The series colours of every chart below.
    nonisolated public func chartPalette(_ palette: ChartPalette?) -> some View {
        environment(\.chartPalette, palette)
    }
}

/// The few measures the chart family shares that no theme role names. One place, so no chart picks its own.
enum ChartMetrics {
    /// The second and third ink tones of the default palette.
    static let secondTone: Double = 0.55
    static let thirdTone: Double = 0.28

    /// A line's stroke, and the stroke of a selected or emphasised line.
    static let lineWidth: CGFloat = 2
    /// The dash of a dashed line: drawn, then clear.
    static let dash: [CGFloat] = [5, 4]
    /// The radius of a point on a line, and of the ring drawn round a selected one.
    static let dotRadius: CGFloat = 3
    static let selectedDotRadius: CGFloat = 5
    /// The blur of a glowing line's halo, and the share of the series colour the halo keeps.
    static let glowRadius: CGFloat = 6
    static let glowOpacity: Double = 0.55

    /// The share of the series colour a gradient keeps at the baseline, and an area's wash keeps under its line.
    static let gradientFloor: Double = 0.25
    static let areaOpacity: Double = 0.32
    /// The wash under a hatched fill, the spacing between its strokes and their width.
    static let hatchWash: Double = 0.14
    static let hatchSpacing: CGFloat = 5
    static let hatchLine: CGFloat = 1.5

    /// The thickness of a strip, a range track and a horizontal bar.
    static let trackHeight: CGFloat = 8
    /// Between two slices of a ring, and the rounding of a slice's corners.
    static let sliceGap: CGFloat = 3
    static let sliceCorner: CGFloat = 3
    /// The gap between two cells of a heat grid.
    static let cellGap: CGFloat = 3
    /// The steps of a heat grid's shade.
    static let heatLevels: Int = 4

    /// The largest text size labels drawn inside chart geometry take. The geometry is laid out by the width, not
    /// by the text, so a label past this would overprint its neighbour; the callout, the legend and VoiceOver
    /// carry the full reading at any size.
    static let geometryTextCeiling: DynamicTypeSize = .accessibility1
}

/// The resolved colours and type a chart draws with: the theme's roles, read once per body.
struct ChartInk {
    let theme: Theme
    let palette: ChartPalette

    init(theme: Theme, palette: ChartPalette?) {
        self.theme = theme
        self.palette = palette ?? .themed(theme)
    }

    func series(_ index: Int, explicit: Color? = nil) -> Color {
        explicit ?? palette.color(index)
    }

    /// The colour of an emphasised mark: the palette's accent, or `fallback`, the ink the chart gave the mark
    /// before a palette could name one.
    func accent(_ fallback: Color) -> Color {
        palette.accent ?? fallback
    }

    /// The colour of an emphasised mark's figure or label.
    func accentText(_ fallback: Color) -> Color {
        palette.accentText ?? palette.accent ?? fallback
    }

    var grid: Color { theme.colors.hairline }
    var baseline: Color { theme.colors.tertiaryInk }
    var label: Color { theme.colors.secondaryInk }
    var value: Color { theme.colors.ink }
    var track: Color { theme.colors.skeleton }
    var hairline: CGFloat { theme.elevation.strokeWidth }

    /// Axis and in-plot labels: the caption role with tabular digits.
    var labelFont: Font { theme.typography.caption.font.monospacedDigit() }
    /// A printed value that is the point of the mark.
    var valueFont: Font { theme.typography.caption.font.monospacedDigit().weight(.medium) }
}

extension GraphicsContext {
    /// Fills `path` in `color` by `fill`: flat, fading from `from` towards `to` (the mark's value end to its
    /// baseline end), or hatched over a wash.
    func fill(_ path: Path, color: Color, style: ChartFill, from: CGPoint, to: CGPoint, opacity: Double = 1) {
        switch style {
        case .solid:
            fill(path, with: .color(color.opacity(opacity)))
        case .gradient:
            fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(opacity), color.opacity(opacity * ChartMetrics.gradientFloor)]),
                    startPoint: from,
                    endPoint: to
                )
            )
        case .hatched:
            fill(path, with: .color(color.opacity(opacity * ChartMetrics.hatchWash)))
            var layer = self
            layer.clip(to: path)
            let box = path.boundingRect
            var hatch = Path()
            var offset = -box.height
            while offset < box.width {
                hatch.move(to: CGPoint(x: box.minX + offset, y: box.maxY))
                hatch.addLine(to: CGPoint(x: box.minX + offset + box.height, y: box.minY))
                offset += ChartMetrics.hatchSpacing
            }
            layer.stroke(hatch, with: .color(color.opacity(opacity)), lineWidth: ChartMetrics.hatchLine)
        }
    }

    /// Strokes a series line by `stroke`.
    func stroke(_ path: Path, color: Color, style: ChartStroke, opacity: Double = 1) {
        let dash = style == .dashed ? ChartMetrics.dash : []
        let line = StrokeStyle(lineWidth: ChartMetrics.lineWidth, lineCap: .round, lineJoin: .round, dash: dash)
        if style == .glowing {
            var halo = self
            halo.addFilter(.shadow(color: color.opacity(opacity * ChartMetrics.glowOpacity), radius: ChartMetrics.glowRadius))
            halo.stroke(path, with: .color(color.opacity(opacity)), style: line)
        } else {
            stroke(path, with: .color(color.opacity(opacity)), style: line)
        }
    }

    /// Draws `string` as a chart label and returns nothing; `anchor` is the point of the text placed at `point`.
    func label(_ string: String, at point: CGPoint, anchor: UnitPoint, font: Font, color: Color) {
        draw(resolve(Text(verbatim: string).font(font).foregroundStyle(color)), at: point, anchor: anchor)
    }

    /// A hollow ring: the marks already drawn under it are cut away, so whatever the chart stands on shows
    /// through. A fill in the paper colour would be a patch of the wrong ground on a card.
    func ring(at centre: CGPoint, radius: CGFloat, color: Color, lineWidth: CGFloat = ChartMetrics.lineWidth) {
        let dot = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
        var hole = self
        hole.blendMode = .destinationOut
        hole.fill(dot, with: .color(.black))
        stroke(dot, with: .color(color), lineWidth: lineWidth)
    }

    func measure(_ string: String, font: Font) -> CGSize {
        resolve(Text(verbatim: string).font(font)).measure(in: CGSize(width: CGFloat.infinity, height: .infinity))
    }
}

/// A bar's shape: square on its baseline, rounded on its value end.
func barPath(_ rect: CGRect, radius: CGFloat, roundsTop: Bool = true, horizontal: Bool = false) -> Path {
    let radius = min(radius, rect.width / 2, rect.height / 2)
    guard radius > 0 else { return Path(rect) }
    let radii = horizontal
        ? RectangleCornerRadii(topLeading: 0, bottomLeading: 0, bottomTrailing: radius, topTrailing: radius)
        : roundsTop
            ? RectangleCornerRadii(topLeading: radius, bottomLeading: 0, bottomTrailing: 0, topTrailing: radius)
            : RectangleCornerRadii(topLeading: 0, bottomLeading: radius, bottomTrailing: radius, topTrailing: 0)
    return Path(roundedRect: rect, cornerRadii: radii, style: .continuous)
}
