import Foundation

/// One profile per sketch, authored in the XY plane in metres.
struct SketchDraft: Equatable {
    var sketch = Sketch()
    var selected = 0
    var tool = SketchKind.line
    var snap = true
    var placingPoints = false
    var spacing = 0.005
    var pending: V2?
    var cursor: V2?
    var message: String?
    var zoom = 1.0
    var center = V2.zero
    var depth = 0.018

    var solved: [SketchEntity] { (try? sketch.solve()) ?? [] }
    var nextStart: V2? {
        if let last = solved.last, !last.kind.closed && !last.closesLoop { return last.end }
        return pending
    }
    var validLoop: [V2]? { try? sketch.outline() }
    var info: String? {
        if let message { return message }
        if sketch.entities.isEmpty { return nil }
        do { _ = try sketch.outline(); return nil } catch { return error.localizedDescription }
    }

    static func bracket() -> Self {
        let xy = [V2(-35,-28),V2(35,-28),V2(35,-12),V2(-17,-12),V2(-17,28),V2(-35,28)]
        let loop = xy.map { $0 * 0.001 }
        var draft = Self()
        for j in loop.indices {
            let a = loop[j], b = loop[(j+1)%loop.count]
            let vertical = abs(b.x-a.x) < 1e-8
            let closing = j == loop.count-1
            let e = SketchEntity(kind:.line,start:a,end:b,joinPrevious:j>0,closesLoop:closing,
                                 direction:closing ? .free : (vertical ? .vertical : .horizontal),
                                 reverse:!closing && (vertical ? b.y<a.y : b.x<a.x),
                                 fixedLength:closing ? nil : (b-a).norm)
            draft.sketch.entities.append(e)
        }
        return draft
    }

    func scale(_ size: V2) -> Double { max(1,min(size.x/0.16,size.y/0.13)*zoom) }
    func screen(_ p: V2, size: V2) -> V2 { size/2 + (p - center)*V2(1,-1)*scale(size) }
    func point(_ pixel: V2, size: V2) -> V2 {
        let world = center + (pixel-size/2)*V2(1,-1)/scale(size)
        if let first = sketch.entities.first?.start, (world - first).norm*scale(size) < 8 { return first }
        if snap && !placingPoints, let nearest = sketch.points.min(by:{ ($0-world).norm < ($1-world).norm }),
           (nearest-world).norm*scale(size) < 8 { return nearest }
        return snap ? (world / spacing).rounded(.toNearestOrAwayFromZero)*spacing : world
    }

    mutating func fit() {
        let pts = solved.flatMap(\.points) + sketch.points
        guard !pts.isEmpty else { center = .zero; zoom = 1; return }
        var lo = pts[0], hi = lo
        for p in pts {
            lo = V2(min(lo.x,p.x),min(lo.y,p.y))
            hi = V2(max(hi.x,p.x),max(hi.y,p.y))
        }
        center = (lo+hi)/2
        let extent = hi - lo
        zoom = min(0.115/max(extent.x,0.00001),0.093/max(extent.y,0.00001)).clamped(0.006,200)
    }

    mutating func addPoint(_ point:V2) {
        guard sketch.points.count < 64 && point.finite && point.norm <= 5 else {
            message = "Use at most 64 construction points within 5 m."
            return
        }
        sketch.points.append(point)
        message = nil
    }

    mutating func finishStroke(from pixel: V2, to final: V2, size: V2) {
        defer { cursor = nil }
        if placingPoints { addPoint(point(final,size:size)); return }
        guard validLoop == nil else { message = "This loop is closed. Edit its dimensions, remove an edge or clear the sketch."; return }
        if tool.closed && !sketch.entities.isEmpty { message = "Clear the open chain before drawing a closed shape."; return }
        let start: V2
        if let first = nextStart { start = first }
        else if (pixel - final).norm < 3 { pending = point(pixel,size:size); message = nil; return }
        else { start = point(pixel,size:size) }
        let end = point(final,size:size)
        add(start:start, end:end)
    }

    mutating func add(start: V2, end: V2) {
        let chain = solved
        let closing = !chain.isEmpty && end == chain.first?.start
        let e = SketchEntity(kind: tool, start:start,end:end,rise:max(0.001,(end-start).norm*0.3),
                             joinPrevious:!chain.isEmpty,closesLoop:closing)
        do {
            var copy = sketch
            copy.entities.append(e)
            _ = try copy.solve()
            sketch = copy
            selected = copy.entities.count-1
            pending = nil
            message = nil
        } catch { message = error.localizedDescription }
    }

    mutating func close() {
        let sequence = solved
        guard let first = sequence.first, let last = sequence.last, !first.kind.closed, !last.closesLoop else { return }
        tool = .line
        add(start:last.end,end:first.start)
    }

    mutating func removeLast() {
        if pending != nil { pending = nil }
        else if !sketch.entities.isEmpty { sketch.entities.removeLast() }
        selected = max(0,sketch.entities.count - 1)
        message = nil
    }

    mutating func edit(_ operation: (inout SketchEntity) -> Void) {
        guard sketch.entities.indices.contains(selected) else { return }
        var next = sketch
        operation(&next.entities[selected])
        do {
            _ = try next.solve()
            sketch = next
            message = nil
        } catch { message = error.localizedDescription }
    }
}
