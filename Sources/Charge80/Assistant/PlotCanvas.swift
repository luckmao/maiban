import SwiftUI
import AppKit

/// Small, infrequently changing charts share AppKit's normal drawing pass.
/// Keep only the current drawing inputs. No render loop, texture pool or bitmap cache.
struct PlotCanvas<Input: Equatable>: NSViewRepresentable {
    typealias Painter = (PlotContext, CGSize) -> Void
    let input: Input
    let paint: Painter

    init(_ input: Input, paint: @escaping Painter) {
        self.input = input
        self.paint = paint
    }

    final class Surface: NSView {
        private var plot: PlotCanvas?
        override var isFlipped: Bool { true }
        // SwiftUI owns the hover, pinning, button and drag interactions.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        func update(_ next: PlotCanvas) {
            guard plot?.input != next.input else { return }
            plot = next
            needsDisplay = true
        }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            needsDisplay = true
        }

        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            needsDisplay = true
        }

        override func draw(_ dirtyRect: NSRect) {
            guard let plot, !bounds.isEmpty, let cg = NSGraphicsContext.current?.cgContext else { return }
            cg.saveGState()
            defer { cg.restoreGState() }
            cg.clip(to: bounds)
            plot.paint(PlotContext(cg: cg), bounds.size)
        }
    }

    func makeNSView(context: Context) -> Surface {
        let view = Surface(frame: .zero)
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ view: Surface, context: Context) { view.update(self) }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Surface, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

/// Preserve the paths, gradients and point coordinates used by the SwiftUI layouts.
struct PlotContext {
    let cg: CGContext

    enum Ink {
        case color(Color)
        case linearGradient(Gradient, startPoint: CGPoint, endPoint: CGPoint)
        case radialGradient(Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat)
    }

    func stroke(_ path: Path, with ink: Ink, lineWidth: CGFloat) {
        stroke(path, with: ink, style: StrokeStyle(lineWidth: lineWidth))
    }

    func stroke(_ path: Path, with ink: Ink, style: StrokeStyle) {
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.addPath(path.cgPath)
        cg.setLineWidth(style.lineWidth)
        cg.setLineCap(style.lineCap)
        cg.setLineJoin(style.lineJoin)
        if !style.dash.isEmpty { cg.setLineDash(phase: style.dashPhase, lengths: style.dash) }
        if case .color(let color) = ink {
            cg.setStrokeColor(NSColor(color).cgColor)
            cg.strokePath()
        } else {
            cg.replacePathWithStrokedPath()
            fillPath(ink)
        }
    }

    func fill(_ path: Path, with ink: Ink) {
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.addPath(path.cgPath)
        fillPath(ink)
    }

    private func fillPath(_ ink: Ink) {
        func gradient(_ value: Gradient) -> CGGradient? {
            let colors = value.stops.map { NSColor($0.color).cgColor }
            let stops = value.stops.map(\.location)
            return CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: colors as CFArray, locations: stops)
        }
        let extend: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        switch ink {
        case .color(let color):
            cg.setFillColor(NSColor(color).cgColor)
            cg.fillPath()
        case let .linearGradient(value, start, end):
            cg.clip()
            if let g = gradient(value) {
                cg.drawLinearGradient(g, start: start, end: end, options: extend)
            }
        case let .radialGradient(value, center, inner, outer):
            cg.clip()
            if let g = gradient(value) {
                cg.drawRadialGradient(g, startCenter: center, startRadius: inner,
                                      endCenter: center, endRadius: outer, options: extend)
            }
        }
    }
}
