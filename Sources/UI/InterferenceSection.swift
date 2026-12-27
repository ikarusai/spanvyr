import SwiftUI
import simd

struct InterferenceSection:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    let section:BoxOverlap
    let first,second:String
    @State private var detail = false
    var body:some View {
        let i = Ink(scheme)
        let offset = displaySigned(section.moveBToContact_mm,places:5)
        let instruction:String = "Move \(second) \(offset) mm along \(section.moveAxis.rawValue) to reach contact."
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:10) {
                Text("Interference section").fontUI(17,.semibold)
                Spacer()
                Picker("Zoom",selection:$detail) {
                    Text("Both parts").tag(false)
                    Text("Overlap").tag(true)
                }.pickerStyle(.segmented).frame(width:190).labelsHidden()
                Tool("Close section","xmark") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal,18).frame(height:52)
            Rule()
            BoxDiagram(section:section,first:first,second:second,detail:detail)
            Rule()
            HStack(alignment:.top,spacing:15) {
                VStack(alignment:.leading,spacing:6) {
                    Text(instruction)
                        .fontUI(13,.semibold)
                    Hint("The shortest translation for this pair alone, before adding a running gap. Recheck the assembly after editing the design.")
                }
                Spacer(minLength:4)
                Button("Save PNG…") {
                    store.saveArtifact("Interference section","png") {
                        let diagram = BoxDiagram(section:section,first:first,second:second,detail:detail)
                            .frame(width:830).environment(\.colorScheme,scheme)
                        let renderer = ImageRenderer(content:diagram)
                        renderer.scale = 2
                        guard let image = renderer.cgImage, let bytes = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else {
                            throw StudioError("Could not render the interference section.")
                        }
                        return bytes
                    }
                }
            }.padding(18)
        }.frame(width:810).background(i.panel).foregroundStyle(i.label)
    }
}

private struct BoxDiagram:View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.studioScale) private var scale
    let section:BoxOverlap
    let first,second:String
    let detail:Bool
    private var station:String {
        let axis = section.normal
        return "Section at "+axis.rawValue+" = "+number(section.center[axis.index],places:5)+" mm"
    }
    private var volume:String {
        let d = section.common_mm
        return [d.x,d.y,d.z].map { number($0,places:6) }.joined(separator:" × ")+" mm  =  "+magnitude(section.volume,places:5)+" mm³"
    }
    var body:some View {
        let i = Ink(scheme)
        let a = Color(rgb:Finish.coral.rgb), b = Color(rgb:Finish.cobalt.rgb)
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:8) {
                Circle().fill(a).frame(width:10,height:10)
                Text(first).fontUI(13,.semibold).lineLimit(1)
                Circle().fill(b).frame(width:10,height:10).padding(.leading,10)
                Text(second).fontUI(13,.semibold).lineLimit(1)
                Spacer()
                Text(station).fontUI(12,mono:true).foregroundStyle(i.muted)
            }
            Canvas { context,size in draw(&context,size,i,a,b) }
                .frame(height:315)
                .accessibilityLabel("Shared volume at "+station).accessibilityValue(volume)
            HStack(spacing:9) {
                Text("Shared XYZ").fontUI(12,.medium).foregroundStyle(i.muted)
                Text(volume).fontUI(13,.semibold,mono:true).lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                if detail { Text("Cropped detail").fontUI(12).foregroundStyle(i.muted) }
            }
        }.padding(18).foregroundStyle(i.label).background(i.base)
    }
    private func draw(_ ctx:inout GraphicsContext,_ size:CGSize,_ ink:Ink,_ a:Color,_ b:Color) {
        let h = section.moveAxis, v = section.vertical, u = h.index, w = v.index
        let lo = simd_min(section.aLow_mm,section.bLow_mm), hi = simd_max(section.aHigh_mm,section.bHigh_mm)
        let ext = hi-lo
        let shared = section.common_mm
        let focus = detail ? section.center : (lo+hi)*0.5
        let frame = CGRect(x:44,y:17,width:size.width-66,height:size.height-84)
        let overview = min(frame.width/ext[u],frame.height/ext[w])*0.90
        let unit = detail ? max(overview,frame.width/(shared[u]*6)) : overview
        func x(_ n:Double) -> Double { frame.midX+(n-focus[u])*unit }
        func y(_ n:Double) -> Double { frame.midY-(n-focus[w])*unit }
        func body(_ l:V3,_ r:V3) -> CGRect {
            CGRect(x:x(l[u]),y:y(r[w]),width:(r[u]-l[u])*unit,height:(r[w]-l[w])*unit)
        }
        func line(_ p:CGPoint,_ q:CGPoint,_ color:Color,width:Double = 1) {
            var path = Path()
            path.move(to:p)
            path.addLine(to:q)
            ctx.stroke(path,with:.color(color),lineWidth:width)
        }
        func label(_ str:String,_ color:Color) -> Text {
            Text(str).font(.system(size:11.5*scale,weight:.medium,design:.monospaced)).foregroundStyle(color)
        }
        let common = body(simd_max(section.aLow_mm,section.bLow_mm),simd_min(section.aHigh_mm,section.bHigh_mm))
        let aBox = body(section.aLow_mm,section.aHigh_mm)
        let bBox = body(section.bLow_mm,section.bHigh_mm)
        let visible = frame.insetBy(dx:-2,dy:-2)
        ctx.drawLayer { layer in
            layer.clip(to:Path(visible))
            for (area,color) in [(aBox,a),(bBox,b)] {
                let clipped = area.intersection(visible)
                if clipped.isNull { continue }
                layer.fill(Path(clipped),with:.color(color.opacity(ink.dark ? 0.38 : 0.16)))
                // Only draw actual faces. The crop boundary is not a face.
                for edge in [area.minX,area.maxX] where edge >= visible.minX && edge <= visible.maxX {
                    var path = Path()
                    path.move(to:CGPoint(x:edge,y:clipped.minY))
                    path.addLine(to:CGPoint(x:edge,y:clipped.maxY))
                    layer.stroke(path,with:.color(color),lineWidth:2)
                }
                for edge in [area.minY,area.maxY] where edge >= visible.minY && edge <= visible.maxY {
                    var path = Path()
                    path.move(to:CGPoint(x:clipped.minX,y:edge))
                    path.addLine(to:CGPoint(x:clipped.maxX,y:edge))
                    layer.stroke(path,with:.color(color),lineWidth:2)
                }
            }
            let hatched = common.intersection(visible)
            if hatched.isNull { return }
            layer.clip(to:Path(hatched))
            layer.fill(Path(hatched),with:.color(ink.orange.opacity(0.30)))
            for k in stride(from:hatched.minX-hatched.height,through:hatched.maxX,by:8.0) {
                var stripe = Path()
                stripe.move(to:CGPoint(x:k,y:hatched.maxY))
                stripe.addLine(to:CGPoint(x:k+hatched.height,y:hatched.minY))
                layer.stroke(stripe,with:.color(ink.orange),lineWidth:1.35)
            }
        }
        let level = frame.maxY+22
        for edge in [common.minX,common.maxX] {
            line(CGPoint(x:edge,y:min(common.maxY,frame.maxY)),CGPoint(x:edge,y:level+6),ink.orange)
            line(CGPoint(x:edge-4,y:level+4),CGPoint(x:edge+4,y:level-4),ink.orange,width:1.6)
        }
        line(CGPoint(x:common.minX-10,y:level),CGPoint(x:common.maxX+10,y:level),ink.orange)
        let measurement = h.rawValue+" overlap  "+magnitude(shared[u],places:6)+" mm"
        ctx.draw(label(measurement,ink.orange),at:CGPoint(x:min(size.width-118,max(118,common.midX)),y:level+23))
        let origin = CGPoint(x:22,y:frame.maxY+9)
        line(origin,CGPoint(x:58,y:origin.y),ink.quiet)
        line(origin,CGPoint(x:origin.x,y:origin.y-36),ink.quiet)
        ctx.draw(label("+"+h.rawValue,ink.muted),at:CGPoint(x:72,y:origin.y))
        ctx.draw(label("+"+v.rawValue,ink.muted),at:CGPoint(x:origin.x,y:origin.y-48))
    }
}
