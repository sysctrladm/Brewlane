import AppKit

let output = CommandLine.arguments[1]
func draw(_ size: Int, dark: Bool, path: String) throws {
    let d = CGFloat(size)
    guard let b = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0) else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:b)
    NSGraphicsContext.current?.imageInterpolation = .high
    let t = NSAffineTransform()
    t.scale(by:d/137.9310344828); t.translateX(by:8.9655172414,yBy:8.9655172414); t.concat()
    func grey(_ value: CGFloat) -> NSColor { NSColor(white:dark ? 1-value : value,alpha:1) }
    func shell(_ x:CGFloat,_ width:CGFloat,_ radius:CGFloat,_ top:CGFloat,_ bottom:CGFloat,_ border:CGFloat) {
        let p = NSBezierPath(roundedRect:NSRect(x:x,y:x,width:width,height:width),xRadius:radius,yRadius:radius)
        NSGradient(starting:grey(top),ending:grey(bottom))?.draw(in:p,angle:-90)
        grey(border).setStroke(); p.lineWidth=0.8; p.stroke()
    }
    // Portlane Onyx: same canvas, shell, inset screen and edge treatment.
    shell(4,112,27,0.188,0.063,0.282)
    let highlight = NSBezierPath(roundedRect:NSRect(x:5.1,y:5.1,width:109.8,height:109.8),xRadius:26,yRadius:26)
    grey(1).withAlphaComponent(0.08).setStroke(); highlight.lineWidth=0.7; highlight.stroke()
    shell(10,100,22,0.098,0.047,0.031)
    // Cube uses a slightly larger outline and uniform thin strokes to match the optical weight of the other Lane icons.
    let p = NSBezierPath()
    func pt(_ x:CGFloat,_ y:CGFloat)->NSPoint { NSPoint(x:x,y:120-y) }
    p.move(to:pt(31,44)); p.line(to:pt(60,28)); p.line(to:pt(89,44)); p.line(to:pt(89,76)); p.line(to:pt(60,92)); p.line(to:pt(31,76)); p.close()
    grey(0.98).setStroke(); p.lineWidth=4.8; p.lineCapStyle = .round; p.lineJoinStyle = .round; p.stroke(); p.removeAllPoints()
    p.move(to:pt(31,44)); p.line(to:pt(60,60)); p.line(to:pt(89,44))
    p.move(to:pt(60,60)); p.line(to:pt(60,92))
    p.move(to:pt(45.5,36)); p.line(to:pt(74.5,52))
    grey(0.98).setStroke()
    p.lineWidth=4.8; p.lineCapStyle = .round; p.lineJoinStyle = .round; p.stroke()
    NSGraphicsContext.restoreGraphicsState()
    guard let data = b.representation(using:.png,properties:[:]) else { throw CocoaError(.fileWriteUnknown) }
    try data.write(to:URL(fileURLWithPath:path))
}
try FileManager.default.createDirectory(atPath:output+"/AppIcon.iconset",withIntermediateDirectories:true)
for s in [16,32,128,256,512] {
    try draw(s,dark:false,path:output+"/AppIcon.iconset/icon_\(s)x\(s).png")
    try draw(s*2,dark:false,path:output+"/AppIcon.iconset/icon_\(s)x\(s)@2x.png")
}
try draw(512,dark:false,path:output+"/IconLight.png")
try draw(512,dark:true,path:output+"/IconDark.png")
