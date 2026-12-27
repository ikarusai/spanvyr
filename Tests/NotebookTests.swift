import Foundation

extension Checks {
    @MainActor mutating func notebookTests() throws {
        // Independent table in mm. The sign of the first residual and exact bound are deliberate.
        let cases:[(Double,Double,Double,Double,Double,Double,Double,Double?,Bool)] = [
            (-10,0,2,-15,5,-20,-5,100.0/3,true),
            (0,0,1,0,0,0,0,nil,true),
            (5,0,0.5,5,1,2.5,-2.5,50,false),
            (100,50,1,50,0,50,0,0,true),
            (100,50,0.1,9,5,5,-4,400.0/9,true)
        ]
        for (r,z,g,p,u,value,error,percent,inside) in cases {
            let gauge = Instrument(zero:z/1000,gain:g,bound:u/1000)
            let measure = MeasurementDifference(predicted:p/1000,calibrated:gauge.calibrate(r/1000),bound:gauge.bound)
            near(measure.calibrated*1e3,value,"calibrated reading")
            near(measure.residual*1e3,error,"signed residual")
            if let percent { near(try checked(measure.percent),percent,"percent over absolute prediction") }
            else { check(measure.percent == nil,"undefined when no prediction") }
            check(measure.compatible == inside,"uncertainty bound inclusivity")
        }
        check(MeasurementDifference(predicted:Double.leastNonzeroMagnitude,calibrated:1,bound:0).percent == nil,"overflow percent omitted")
        check(!MeasurementDifference(predicted:1,calibrated:1.nextUp,bound:0).compatible,"strict zero bound")

        let store = StudioStore(initial:Example.coupon.project())
        store.workspace = .experiment
        let id = store.selection
        check(store.notebook.isEmpty && store.currentReading == nil && store.readingIndex == 0,"empty first-run notebook")
        rejects("never synthesize missing input") { try store.readingPreview() }
        let fresh = ReadingDraft(name:"Case A",position:"100",raw:"0,33",zero:"0.02",gain:"2",bound:"0.02")
        store.readingDraft = fresh
        let entry = try store.readingPreview()
        let result = try entry.result()
        near(result.difference.predicted*1e3,0.60105184072,"independent coupon deflection",absTol:1e-9)
        near(result.difference.calibrated*1e3,0.62,"gauge zero then gain")
        near(result.difference.residual*1e3,0.62-0.60105184072,"analytical fixture residual",absTol:1e-9)
        check(result.difference.compatible && entry.source == .manual,"manual source and interval")
        store.record(entry,expected:id)
        check(store.currentReading == entry && store.readingDraft.raw.isEmpty && store.readingDraft.gain == "2","commit clears only trial and reading")
        store.readingDraft = fresh
        store.editPart("Change model") { $0.size.height *= 2 }
        check(store.readingDraft == ReadingDraft(),"stale draft cleared")
        store.record(entry,expected:id)
        check(store.error != nil && store.notebook.count == 1,"stale observation rejected")
        store.error = nil
        near(try checked(store.currentReading).result().difference.predicted,result.difference.predicted,"historical prediction frozen")
        near(try checked(store.beam).tip,result.difference.predicted/8,"current prediction changed")
        store.simulateReadings()
        let all = store.project
        check(store.notebook.count == 4 && store.notebook.allSatisfy { $0.source == .simulated },"separate simulated dataset")
        near(try checked(store.currentReading).result().difference.residual,0.000025,"deterministic synthetic offset")
        let first = try checked(store.notebook.first)
        near(first.input.load.force,2.5,"quarter load")
        store.selectReading(-5)
        check(store.currentReading == first,"clamp selected trial")
        store.removeReading(first.id)
        check(store.notebook.count==3 && store.currentReading?.id != first.id,"remove and reselect")
        store.undo()
        check(store.project == all,"undo removal")
        check(try ProjectFile.decode(ProjectFile.data(all)) == all,"notebook round trip")
        store.notebookSource = .manual
        check(store.notebook == [entry],"manual entries remain separate")
        store.deleteSelected()
        check(store.beam == nil && store.notebook == [entry],"detached history remains available")
        store.undo()
        store.editPart("Zero load") { $0.load = BeamCase(force:0) }
        store.simulateReadings()
        check(store.error != nil && store.project.readings.count == 5,"zero-bending demo rejected")
        store.error = nil
        store.readingDraft = fresh
        check(try store.readingPreview().result().difference.percent == nil,"no zero-load percent")
        store.readingDraft.position = "0"
        store.readingDraft.raw = "−1.5"
        near(try store.readingPreview().calibrated,-0.00304,"signed dial")
        for p in ["","na","--3","1e6","1.2.3","nan","10001","∞"] {
            store.readingDraft.raw = p
            rejects("invalid dial "+p) { try store.readingPreview() }
        }
        let mutations: [(inout Reading)->Void] = [
            { $0.name = "" },{ $0.specimen = "\n" },{ $0.station = 1.1 },{ $0.station = -.infinity },
            { $0.raw = .nan },{ $0.instrument.zero = -20 },{ $0.instrument.gain = 0 },
            { $0.instrument.bound = -0.01 },{ $0.instrument.gain = .infinity },
            { $0.input.size.length = 0 }, { $0.input.material.modulus = 0 }, { $0.input.load.fraction = -1 }
        ]
        for (j,mutation) in mutations.enumerated() {
            var bad = all
            mutation(&bad.readings[0])
            rejects("malformed reading \(j)") { try ProjectFile.data(bad) }
        }
        var duplicate = all
        duplicate.readings.append(entry)
        rejects("duplicate notebook ID") { try ProjectFile.decode(JSONEncoder().encode(duplicate)) }
        for field in ["input","instrument","station","source"] {
            var malformed = try checked(JSONSerialization.jsonObject(with:ProjectFile.data(all)) as? [String:Any])
            var rows = try checked(malformed["observations"] as? [[String:Any]])
            rows[0].removeValue(forKey:field)
            malformed["observations"] = rows
            rejects("missing notebook field") { try ProjectFile.decode(JSONSerialization.data(withJSONObject:malformed)) }
        }
        var excess = all
        excess.readings = (0...250).map { _ in var r = entry; r.id = UUID(); return r }
        rejects("oversize notebook") { try ProjectFile.data(excess) }
    }
}
