import AppKit

// Native vector mark shared by all icon sizes. No source image or download needed.
let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for side in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = side * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        let g = context.cgContext
        MaiMark.paint(g, side: CGFloat(pixels), installed: true)
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
    }
}

// Optional exports at the actual menu bar sizes and as a high resolution master.
if CommandLine.arguments.count > 2 {
    let folder = URL(fileURLWithPath:CommandLine.arguments[2])
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for (name, pixels) in [("MaiBan",1024),("MaiBan-preview",192),
                           ("MaiBan-menu",Int(MaiMark.statusSide)),("MaiBan-menu@2x",Int(MaiMark.statusSide)*2)] {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,
            colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let context = NSGraphicsContext(bitmapImageRep:bitmap)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        MaiMark.paint(context.cgContext,side:CGFloat(pixels))
        NSGraphicsContext.restoreGraphicsState()
        try bitmap.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name+".png"))
    }
}

if CommandLine.arguments.count > 2 {
    // Preview exactly the same transparent paths over light and dark backgrounds.
    let folder = URL(fileURLWithPath:CommandLine.arguments[2])
    let preview = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:480,pixelsHigh:172,
        bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,
        colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    let graphics = NSGraphicsContext(bitmapImageRep:preview)!
    NSGraphicsContext.current = graphics
    let g = graphics.cgContext
    NSBezierPath(roundedRect:NSRect(x:0,y:0,width:480,height:172),xRadius:30,yRadius:30).addClip()
    for x: CGFloat in [0,240] {
        NSColor(white:x == 0 ? 0.945 : 0.115,alpha:1).setFill()
        NSRect(x:x,y:0,width:240,height:172).fill()
        for (size,left) in [(110,34),(44,166)] {
            g.saveGState()
            g.translateBy(x:x+CGFloat(left),y:(172-CGFloat(size))/2)
            MaiMark.paint(g,side:CGFloat(size),ink:x == 0 ? NSColor(white:0.1,alpha:1) : .white)
            g.restoreGState()
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    try preview.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent("MaiBan-light-dark.png"))
}
