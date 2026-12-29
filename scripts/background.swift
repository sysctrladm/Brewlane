import AppKit
import Foundation

let directory = CommandLine.arguments[1]
let width = 600, height = 346
try FileManager.default.createDirectory(atPath:directory,withIntermediateDirectories:true)
func render(scale:Int,name:String) throws {
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width*scale,pixelsHigh:height*scale,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
          let context = NSGraphicsContext(bitmapImageRep:bitmap) else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let transform = NSAffineTransform(); transform.scale(by:CGFloat(scale)); transform.concat()
    let bounds = NSRect(x:0,y:0,width:CGFloat(width),height:CGFloat(height))
    let top = NSColor(srgbRed:0.949,green:0.957,blue:0.961,alpha:1)
    let bottom = NSColor(srgbRed:0.918,green:0.929,blue:0.933,alpha:1)
    NSGradient(starting:top,ending:bottom)?.draw(in:bounds,angle:-90)
    func line(_ title:String,topY:CGFloat,size:CGFloat,weight:NSFont.Weight,color:NSColor) {
        let text = NSAttributedString(string:title,attributes:[.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:color])
        let extent = text.size()
        text.draw(at:NSPoint(x:(CGFloat(width)-extent.width)/2,y:CGFloat(height)-topY-extent.height))
    }
    let primary = NSColor(srgbRed:0.12,green:0.13,blue:0.14,alpha:1)
    let secondary = NSColor(srgbRed:0.35,green:0.37,blue:0.38,alpha:1)
    line("Install Brewlane",topY:29,size:23,weight:.bold,color:primary)
    line("Drag Brewlane into your Applications folder.",topY:57,size:12,weight:.regular,color:secondary)
    // Finder's icon centers are at x=150 and 450, y=153 from the top.
    let arrow = NSBezierPath()
    let y = CGFloat(height)-153
    arrow.move(to:NSPoint(x:265,y:y)); arrow.line(to:NSPoint(x:335,y:y))
    arrow.move(to:NSPoint(x:322,y:y+13)); arrow.line(to:NSPoint(x:335,y:y)); arrow.line(to:NSPoint(x:322,y:y-13))
    arrow.lineWidth=2.2; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
    NSColor(white:0.61,alpha:1).setStroke(); arrow.stroke()
    let rule = NSBezierPath(); rule.move(to:NSPoint(x:242,y:92)); rule.line(to:NSPoint(x:358,y:92))
    rule.lineWidth=0.8; NSColor(white:0.79,alpha:1).setStroke(); rule.stroke()
    line("macOS 14+ · Apple Silicon & Intel",topY:267,size:10.5,weight:.medium,color:secondary)
    line("Designed for your Mac.",topY:284,size:9.5,weight:.regular,color:NSColor(white:0.46,alpha:1))
    NSGraphicsContext.restoreGraphicsState()
    // PNG pixel sizes remain 1x and 2x; tiffutil records Finder's resolution variants.
    guard let data = bitmap.representation(using:.png,properties:[:]) else { throw CocoaError(.fileWriteUnknown) }
    try data.write(to:URL(fileURLWithPath:directory).appendingPathComponent(name))
}
try render(scale:1,name:"background.png")
try render(scale:2,name:"background@2x.png")
