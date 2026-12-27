import Foundation
import CoreGraphics
import CoreText

enum PrintInk:UInt32 {
    case white = 0xFFFFFF, shade = 0xF1F5FA, faint = 0xDBE4EF, border = 0xB6C7D9
    case body = 0x162738, minor = 0x455E77, blue = 0x1356AF, teal = 0x076E62, amber = 0x8A4508
    case fail = 0xB93432, envelope = 0xD6E6F9, lightRed = 0xFCE4DE, overlap = 0xF5C674
    var color:CGColor {
        let n = rawValue
        return CGColor(red:Double(n>>16)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255,alpha:1)
    }
}

enum PaperFont:String {
    case regular = "HelveticaNeue", medium = "HelveticaNeue-Medium", heavy = "HelveticaNeue-Bold", mono = "Menlo-Regular"
}

enum Justify { case left, center, right }

/// Draw directly into a vector PDF. API coordinates start at the top left. Text positions are baselines.
/// Each instance lives exclusively in one export task and owns its own graphics context.
final class Paper {
    static let pointsPerMM = 72.0/25.4
    let width, height: Double
    let context: CGContext
    private let output = NSMutableData()
    private(set) var count = 0
    private var active = false

    init(widthMM:Double,heightMM:Double,title:String) throws {
        width = widthMM*Self.pointsPerMM
        height = heightMM*Self.pointsPerMM
        var rect = CGRect(x:0,y:0,width:width,height:height)
        let meta:[CFString:Any] = [kCGPDFContextTitle:title,kCGPDFContextCreator:"IKARUS SPANVYR 0.5"]
        guard let consumer = CGDataConsumer(data:output),
              let pdf = CGContext(consumer:consumer,mediaBox:&rect,meta as CFDictionary) else {
            throw StudioError("Could not start a PDF document.")
        }
        context = pdf
    }

    func page() {
        if active { context.endPDFPage() }
        context.beginPDFPage(nil)
        active = true
        count += 1
        context.textMatrix = .identity
        context.setLineJoin(.round)
        context.setLineCap(.round)
        box(0,0,width,height,.white)
    }

    func close() throws -> Data {
        if active { context.endPDFPage(); active = false }
        context.closePDF()
        let data = output as Data
        guard count > 0, let provider = CGDataProvider(data:data as CFData),
              let check = CGPDFDocument(provider), check.numberOfPages == count else {
            throw StudioError("Could not reopen the generated PDF.")
        }
        return data
    }

    func xy(_ x:Double,_ y:Double) -> CGPoint { CGPoint(x:x,y:height-y) }
    func box(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ color:PrintInk) {
        context.setFillColor(color.color)
        context.fill(CGRect(x:x,y:height-y-h,width:w,height:h))
    }
    func line(_ x:Double,_ y:Double,_ endX:Double,_ endY:Double,_ color:PrintInk = .border,_ stroke:Double = 0.7) {
        context.setStrokeColor(color.color)
        context.setLineWidth(stroke)
        context.move(to:xy(x,y))
        context.addLine(to:xy(endX,endY))
        context.strokePath()
    }
    func outline(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ color:PrintInk = .border,_ stroke:Double = 0.7) {
        context.setStrokeColor(color.color)
        context.setLineWidth(stroke)
        context.stroke(CGRect(x:x,y:height-y-h,width:w,height:h))
    }

    private func attributed(_ text:String,_ size:Double,_ font:PaperFont,_ color:PrintInk) -> NSAttributedString {
        let face = CTFontCreateWithName(font.rawValue as CFString,size,nil)
        let keys:[NSAttributedString.Key:Any] = [NSAttributedString.Key(kCTFontAttributeName as String):face,
                                                  NSAttributedString.Key(kCTForegroundColorAttributeName as String):color.color]
        return NSAttributedString(string:text,attributes:keys)
    }

    func text(_ text:String,_ x:Double,_ y:Double,_ size:Double = 11,_ font:PaperFont = .regular,_ color:PrintInk = .body,
              limit:Double? = nil, align:Justify = .left) {
        var line = CTLineCreateWithAttributedString(attributed(text,size,font,color))
        if let limit, CTLineGetTypographicBounds(line,nil,nil,nil)>limit {
            let ellipsis = CTLineCreateWithAttributedString(attributed("…",size,font,color))
            line = CTLineCreateTruncatedLine(line,limit,.end,ellipsis) ?? ellipsis
        }
        let length = CTLineGetTypographicBounds(line,nil,nil,nil)
        let start = x - (align == .center ? length*0.5 : align == .right ? length : 0)
        context.textPosition = xy(start,y)
        CTLineDraw(line,context)
    }

    func wrap(_ input:String, width:Double, size:Double, font:PaperFont = .regular) -> [String] {
        var lines = [String]()
        let raw = input.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
        for paragraph in raw.components(separatedBy:"\n") {
            if paragraph.isEmpty { lines.append(""); continue }
            let type = CTTypesetterCreateWithAttributedString(attributed(paragraph,size,font,.body))
            let ns = paragraph as NSString
            var offset = 0
            while offset < ns.length {
                let n = CTTypesetterSuggestLineBreak(type,offset,width)
                let length = n>0 ? n : ns.rangeOfComposedCharacterSequence(at:offset).length
                lines.append(ns.substring(with:NSRange(location:offset,length:length)).trimmingCharacters(in:.whitespaces))
                offset += length
            }
        }
        return lines
    }

    func wordmark(_ x:Double,_ y:Double) {
        box(x,y-11,5,11,.blue)
        box(x+7,y-15,5,15,.blue)
        box(x+14,y-8,5,8,.blue)
        text("SPANVYR",x+26,y,13,.heavy,.body)
    }

    func reportFooter(_ revision:String,margin:Double) {
        let end = width-margin
        line(margin,height-56,end,height-56)
        text("REV   "+revision,margin,height-42,8.7,.mono,.minor,limit:end-margin)
        text("Nominal calculations   /   No safety certification   /   SPANVYR 0.5",margin,height-26,9,.regular,.minor)
        text(String(format:"%02d",count),end,height-26,10,.heavy,.blue,align:.right)
    }
}
