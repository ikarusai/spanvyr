import Foundation
import CoreGraphics

/// Local wall-clock measurements, not display refresh rates or promises for another machine.
@MainActor enum Benchmarks {
    static func rank(_ p:Double,_ series:[Double]) -> Double? {
        guard !series.isEmpty, p.isFinite, p>0, p<=1 else { return nil }
        let position = max(1,Int(ceil(p*Double(series.count))))
        return series[position-1]
    }

    static func sample(_ title:String,_ count:Int, operation:(Int)throws->Double) throws {
        _ = try operation(0)
        var samples = [Double]()
        var total = 0.0
        let clock = ContinuousClock()
        for i in 0..<count {
            let start = clock.now
            let value = try operation(i)
            let elapsed = start.duration(to:clock.now).components
            samples.append(Double(elapsed.seconds)*1000 + Double(elapsed.attoseconds)/1e15)
            total += value
        }
        let times = samples.sorted()
        try require(total.isFinite && total>0 && times.allSatisfy { $0>0 && $0.isFinite },"Invalid benchmark result")
        let p50 = try checked(rank(0.5,times)), p95 = try checked(rank(0.95,times))
        print("Timing · \(title) · \(count) samples · p50 \(fixed(p50,3)) ms · p95 \(fixed(p95,3)) ms")
    }

    static func run() throws {
        let a = (1...20).map { Double($0) }, b = a + [21]
        try require(rank(0.5,a)==10 && rank(0.95,a)==19 && rank(1,a)==20 &&
                    rank(0.5,b)==11 && rank(0.95,b)==20 && rank(1,b)==21 &&
                    rank(0.5,[])==nil && rank(.nan,a)==nil,"Percentile definition")
        let rig = Example.rig.project(), scene = try Scene.evaluate(rig), beam = rig.parts[0]
        let bridge = Example.bridge.project().parts[0]
        let study = Study(part:beam)
        let output = OutputSnapshot(project:rig,scene:scene,selected:beam.id,scope:.assembly)
        let gpu = try MetalEngine()
        print("Timing · device \(gpu.device.name), one warmup per operation, nearest-rank percentiles")
        try sample("Rig geometry and mass after changing depth",100) { step in
            var updated = rig
            updated.parts[0].size.height = 0.018 + 0.0001*Double(step)
            return try Scene.evaluate(updated,previous:scene).mass
        }
        try sample("Beam analysis plus diagram stations",100) { step in
            var input = try BeamInput(beam)
            input.load.fraction = (Double(step)+1)/100
            input.load.distributed = 45
            let b = try BeamSolution(input)
            return b.peakDisplacement + Double(b.samples(jumps:true).count)
        }
        try sample("Warren 13 joints, 23 bars",100) { step in
            var part = bridge
            part.truss?.nodes[3].load.y = -120-Double(step)
            return try TrussSolution(part).peakStress
        }
        try sample("Light span grid, 2925 candidates",21) { _ in
            let result = try Sweep(Challenge.light.input,Challenge.light.spec)
            try require(result.feasibleCount==232,"Grid consistency")
            return Double(result.frontier.count)
        }
        try sample("Rig three-view drawing PDF",21) { _ in
            Double(try output.generate(.drawing).count)
        }
        var camera = Camera()
        camera.fit(points:scene.framingPoints)
        let size = V2(1440,900)
        let cfg = DisplaySettings()
        try sample("Rig orbit and GPU readback, 1440 by 900",60) { _ in
            camera.orbit(V2(5,0))
            let image = try gpu.image(scene:scene,selection:beam.id,camera:camera,config:cfg,dark:true,size:size)
            return Double(image.width)
        }
        let view = try study.scene(part:beam,field:.stress,factor:study.gain)
        camera.fit(points:view.framingPoints)
        try sample("Beam shape, field, buffers, render and readback, 1440 by 900",60) { i in
            let drawn = try study.scene(part:beam,field:.stress,factor:study.gain*Double(i)/59)
            let image = try gpu.image(scene:drawn,selection:beam.id,camera:camera,config:cfg,dark:true,size:size)
            return Double(image.height)
        }
    }
}
