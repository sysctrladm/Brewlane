import AppKit
let directory = CommandLine.arguments[1]
for scale in [1,2] {
    let b = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:600*scale,pixelsHigh:270*scale,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:b)
    let t = NSAffineTransform(); t.scale(by:CGFloat(scale)); t.concat()
    NSColor(white:0.96,alpha:1).setFill()
    NSBezierPath(rect:NSRect(x:0,y:0,width:600,height:270)).fill()
    NSColor(white:0.50,alpha:1).setStroke()
    let p = NSBezierPath(); p.move(to:NSPoint(x:278,y:165)); p.line(to:NSPoint(x:322,y:165)); p.move(to:NSPoint(x:307,y:180)); p.line(to:NSPoint(x:322,y:165)); p.line(to:NSPoint(x:307,y:150)); p.lineWidth=3; p.lineCapStyle = .round; p.lineJoinStyle = .round; p.stroke()
    NSGraphicsContext.restoreGraphicsState()
    try b.representation(using:NSBitmapImageRep.FileType.png,properties:[:])!.write(to:URL(fileURLWithPath:directory+"/background-\(scale).png"))
}
