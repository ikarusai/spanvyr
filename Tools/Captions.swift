// Caption strips for the recorded window. System typography, no imported assets.
import AppKit
import Foundation

let output = URL(fileURLWithPath:CommandLine.arguments[1], isDirectory:true)
let titles = try JSONDecoder().decode([[String]].self,from:FileHandle.standardInput.readDataToEndOfFile())
for (index, row) in titles.enumerated() {
    let frame = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1440,pixelsHigh:104,bitsPerSample:8,
                                 samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:frame)
    NSColor(srgbRed:0.097,green:0.129,blue:0.160,alpha:1).setFill()
    NSRect(x:0,y:0,width:1440,height:104).fill()
    let blue = NSColor(srgbRed:0.60,green:0.80,blue:0.94,alpha:1)
    func text(_ value:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ weight:NSFont.Weight,_ color:NSColor, maxWidth:CGFloat) {
        let style:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:color]
        let label = NSAttributedString(string:value,attributes:style)
        precondition(label.size().width < maxWidth,"Caption too wide: "+value)
        label.draw(at:NSPoint(x:x,y:y))
    }
    text("SPANVYR",32,52,23,.bold,.white,maxWidth:160)
    text(row[0],32,24,15,.semibold,blue,maxWidth:165)
    blue.setFill()
    NSRect(x:203,y:24,width:2,height:56).fill()
    text(row[1],237,52,23,.semibold,.white,maxWidth:1150)
    text(row[2],237,22,20,.regular,NSColor(white:0.87,alpha:1),maxWidth:1150)
    NSRect(x:0,y:0,width:1440*CGFloat(index+1)/CGFloat(titles.count),height:4).fill()
    NSGraphicsContext.restoreGraphicsState()
    try frame.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent("title-\(index).png"))
}
