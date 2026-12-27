// Rebuild from the source root with xcrun swift Tools/Icon.swift.
// All coordinates and colors are intrinsic. No artwork, fonts or symbols are imported.
import AppKit

let fm = FileManager.default
let folder = fm.temporaryDirectory.appendingPathComponent("Spanvyr-\(UUID().uuidString).iconset")
try fm.createDirectory(at:folder,withIntermediateDirectories:false)
defer { try? fm.removeItem(at:folder) }
func ink(_ rgb: Int) -> NSColor {
    NSColor(srgbRed:CGFloat(rgb >> 16)/255,green:CGFloat(rgb >> 8 & 255)/255,blue:CGFloat(rgb & 255)/255,alpha:1)
}
func plate(_ inset: CGFloat, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect:NSRect(x:inset,y:inset,width:1024-2*inset,height:1024-2*inset),xRadius:radius,yRadius:radius)
}
func face(_ rgb: Int, _ points: [(Int,Int)]) {
    let path = NSBezierPath()
    for (index,pt) in points.enumerated() {
        let point = NSPoint(x:192+16*pt.0, y:832-16*pt.1)
        if index == 0 { path.move(to:point) } else { path.line(to:point) }
    }
    path.close()
    ink(rgb).setFill()
    path.fill()
}
for edge in [16,32,128,256,512] {
    for multiplier in 1...2 {
        let n = edge * multiplier
        let image = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:image)
        NSGraphicsContext.current!.cgContext.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        ink(0xAAB6BC).setFill()
        plate(87,194).fill()
        NSGradient(starting:ink(0xDBE3E9),ending:ink(0xFFFFFF))!.draw(in:plate(94,187),angle:75)
        face(0x25445C, [(0,5),(9,5),(20,26),(31,5),(40,5),(24,36),(16,36)])
        face(0x427798, [(20,26),(31,5),(40,5),(24,36),(20,36)])
        face(0x8E304E, [(13,5),(27,5),(23,13),(17,13)])
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(edge)x\(edge)" + (multiplier == 2 ? "@2x" : "") + ".png"
        try image.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
    }
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath:"/usr/bin/iconutil")
iconutil.arguments = ["-c","icns",folder.path,"-o","Assets/Studio.icns"]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
