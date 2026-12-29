import AppKit

/// Transparent line art shared by the status bar and the in-app wordmark.
/// The status item uses a template image so macOS can pick the ink color.
enum MaiMark {
    static let statusSide: CGFloat = 22

    static func paint(_ g: CGContext, side: CGFloat, installed: Bool = false, ink: NSColor = .black) {
        g.saveGState()
        defer { g.restoreGState() }
        g.scaleBy(x: side / 100, y: side / 100)
        g.setShouldAntialias(true)
        if installed {
            // Finder uses a static bitmap rather than a template. A neutral
            // backing there keeps the outline legible against any wallpaper.
            let tile = NSBezierPath(roundedRect: .init(x:9.5,y:9.5,width:81,height:81),
                                    xRadius:18.5,yRadius:18.5)
            g.saveGState()
            g.setShadow(offset:.init(width:0,height:-2),blur:4,color:NSColor.black.withAlphaComponent(0.25).cgColor)
            NSColor(white:0.97,alpha:0.96).setFill()
            tile.fill()
            g.restoreGState()
            NSColor.white.withAlphaComponent(0.7).setStroke()
            tile.lineWidth = 0.8
            tile.stroke()
            g.translateBy(x:17.5,y:18)
            g.scaleBy(x:0.65,y:0.65)
        }

        (installed ? NSColor(white:0.09,alpha:1) : ink).set()
        let outline = NSBezierPath()
        outline.move(to:.init(x:50,y:13))
        outline.curve(to:.init(x:9,y:44),controlPoint1:.init(x:26,y:13),controlPoint2:.init(x:9,y:23))
        outline.curve(to:.init(x:14,y:61),controlPoint1:.init(x:9,y:51),controlPoint2:.init(x:10,y:55))
        outline.curve(to:.init(x:16,y:84),controlPoint1:.init(x:13,y:69),controlPoint2:.init(x:13,y:79))
        outline.curve(to:.init(x:38,y:72),controlPoint1:.init(x:19,y:89),controlPoint2:.init(x:32,y:78))
        outline.curve(to:.init(x:62,y:72),controlPoint1:.init(x:45,y:74),controlPoint2:.init(x:55,y:74))
        outline.curve(to:.init(x:84,y:84),controlPoint1:.init(x:68,y:78),controlPoint2:.init(x:81,y:89))
        outline.curve(to:.init(x:86,y:61),controlPoint1:.init(x:87,y:79),controlPoint2:.init(x:87,y:69))
        outline.curve(to:.init(x:91,y:44),controlPoint1:.init(x:90,y:55),controlPoint2:.init(x:91,y:51))
        outline.curve(to:.init(x:50,y:13),controlPoint1:.init(x:91,y:23),controlPoint2:.init(x:74,y:13))
        outline.close()
        outline.lineWidth = 8
        outline.lineJoinStyle = .round
        outline.stroke()

        NSBezierPath(roundedRect:.init(x:27,y:43,width:10,height:15),xRadius:5,yRadius:5).fill()
        let wink = NSBezierPath()
        wink.move(to:.init(x:60,y:47))
        wink.curve(to:.init(x:74,y:47),controlPoint1:.init(x:63,y:55),controlPoint2:.init(x:71,y:55))
        wink.lineWidth = 7.2
        wink.lineCapStyle = .round
        wink.stroke()
        let smile = NSBezierPath()
        smile.move(to:.init(x:43.5,y:36))
        smile.curve(to:.init(x:56.5,y:36),controlPoint1:.init(x:46,y:30),controlPoint2:.init(x:54,y:30))
        smile.lineWidth = 6.3
        smile.lineCapStyle = .round
        smile.stroke()
    }

    private static func makeImage(_ side: CGFloat) -> NSImage {
        let image = NSImage(size:.init(width:side,height:side),flipped:false) { rect in
            guard let g = NSGraphicsContext.current?.cgContext else { return false }
            g.saveGState()
            g.translateBy(x:rect.minX,y:rect.minY)
            paint(g,side:rect.width)
            g.restoreGState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "麦伴"
        return image
    }
    static let image = makeImage(100)
    static let statusImage = makeImage(statusSide)
}
