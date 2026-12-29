import AppKit
let output = CommandLine.arguments[1]
func draw(_ size: Int, dark: Bool, path: String) throws {
    let d = CGFloat(size)
    let b = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:b)
    let t = NSAffineTransform(); t.scale(by:d/128); t.concat()
    (dark ? NSColor.white : NSColor(white:0.08,alpha:1)).setFill()
    NSBezierPath(roundedRect:NSRect(x:5,y:5,width:118,height:118),xRadius:27,yRadius:27).fill()
    let p = NSBezierPath()
    func pt(_ x:CGFloat,_ y:CGFloat)->NSPoint { NSPoint(x:x,y:128-y) }
    p.move(to:pt(30,44)); p.line(to:pt(64,26)); p.line(to:pt(98,44)); p.line(to:pt(98,83)); p.line(to:pt(64,102)); p.line(to:pt(30,83)); p.close()
    p.move(to:pt(30,44)); p.line(to:pt(64,63)); p.line(to:pt(98,44)); p.move(to:pt(64,63)); p.line(to:pt(64,102)); p.move(to:pt(47,35)); p.line(to:pt(81,54))
    (dark ? NSColor.black : NSColor.white).setStroke()
    p.lineWidth=4.5; p.lineCapStyle = .round; p.lineJoinStyle = .round; p.stroke()
    NSGraphicsContext.restoreGraphicsState()
    try b.representation(using:NSBitmapImageRep.FileType.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
}
try FileManager.default.createDirectory(atPath:output+"/AppIcon.iconset",withIntermediateDirectories:true)
for s in [16,32,128,256,512] {
    try draw(s,dark:false,path:output+"/AppIcon.iconset/icon_\(s)x\(s).png")
    try draw(s*2,dark:false,path:output+"/AppIcon.iconset/icon_\(s)x\(s)@2x.png")
}
try draw(512,dark:false,path:output+"/IconLight.png")
try draw(512,dark:true,path:output+"/IconDark.png")
