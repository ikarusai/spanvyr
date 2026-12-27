import Foundation

struct BuildSummary: Encodable {
    struct Item: Encodable {
        let id: UUID
        let name: String
        let instance: Int
        let mass_kg, volume_m3: Double
        let center_m: V3
        let method: String
    }
    let revision: String
    let mass_kg: Double
    let components: [Item]
}

struct SimulationSummary: Encodable {
    let revision: String
    let input: Part
    let method: String
    let peak_mm, peak_MPa, mass_g: Double
    let warnings: [String]
    init(_ p: Part, revision: String) throws {
        var part = p
        self.revision = revision
        switch Study(part:p) {
        case .none(let reason): throw StudioError(reason)
        case .beam(let b):
            part.load = b.load
            method = "Euler–Bernoulli 0.3 · small-deflection static bending, prescribed loads, no self-weight"
            peak_mm = b.peakDisplacement*1000
            peak_MPa = b.peakStress/1e6
            mass_g = b.mass*1000
            warnings = b.warnings
        case .truss(let t):
            method = "Planar stiffness 0.3 · linear pin joints, axial bars, no buckling"
            peak_mm = t.peakDisplacement*1000
            peak_MPa = t.peakStress/1e6
            mass_g = t.mass*1000
            warnings = t.warnings
        }
        input = part
    }
}

@main enum SpanvyrCLI {
    static let usage = """
    spanvyr validate|build|simulate|test|export|code|apply-code|parameters|configure|cases|fit|compare|diff PROJECT [options]
    diff CURRENT --against PREVIOUS   compare components, mass, primary beam results and checks
    --part UUID                 select component (default first, exports default assembly)
    --format json|md            test report
    --format stl|obj|step|drawing|report|bill|simulation|trials|variants|sweep
    --output PATH               create a new file instead of writing stdout
    --source FILE               apply-code assignments or configure parameter book JSON
    code|apply-code --scope part|project   edit component fields or all named variables
    configure --set NAME=EXPR   change a project parameter, or use --preset NAME
    cases --format json|csv|pdf analytical peaks, reactions and signed ranges
    fit --format json|csv|pdf   production contact and interference report
    fit --gap MM --kernel auto|off [--part UUID [--other UUID]]
    compare [--vary NAME --from N --to N --count 2..41] [--fit on|off]
            [--gap MM] [--kernel auto|off] [--format json|csv|pdf]
            Omit --vary to compare saved configurations. Exit 1 if none pass.
    """
    static func main() {
        do { exit(try run(Array(CommandLine.arguments.dropFirst()))) }
        catch {
            FileHandle.standardError.write(Data(("spanvyr · "+error.localizedDescription+"\n").utf8))
            exit(2)
        }
    }
    static func run(_ args:[String]) throws -> Int32 {
        if args == ["--version"] { print("IKARUS SPANVYR 0.5.0"); return 0 }
        if args == ["--help"] { print(usage); return 0 }
        try require(args.count >= 2 && args.count % 2 == 0,usage)
        var options = [String:String]()
        let command = args[0]
        for i in stride(from:2,to:args.count,by:2) {
            let key = args[i]
            try require(options[key] == nil && (key == "--output" ||
                (key == "--against" && command == "diff") ||
                (key == "--part" && ["code","apply-code","simulate","export","fit","cases"].contains(command)) ||
                (key == "--format" && ["test","export","fit","cases","compare"].contains(command)) ||
                (["--set","--preset","--source"].contains(key) && command == "configure") ||
                (["--gap","--other","--kernel"].contains(key) && command == "fit") ||
                (["--vary","--from","--to","--count","--fit","--gap","--kernel"].contains(key) && command == "compare") ||
                (key == "--scope" && ["code","apply-code"].contains(command)) ||
                (key == "--source" && command == "apply-code")),"Unexpected option "+key)
            options[key] = args[i+1]
        }
        var project = try ProjectFile.load(URL(fileURLWithPath:args[1]))
        let scene = try Scene.evaluate(project)
        let revision = try project.revision
        let scope = options["--scope"] ?? "part"
        try require(scope == "part" || (scope == "project" && options["--part"] == nil),
                    "Choose --scope part or --scope project. A project scope cannot select an individual part.")
        let selected: UUID?
        if let value = options["--part"] {
            guard let id = UUID(uuidString:value), project.part(id) != nil else { throw StudioError("Unknown component ID.") }
            selected = id
        } else { selected = project.parts.first?.id }
        func component() throws -> Part {
            guard let p = project.part(selected), !scene.tools.contains(p.id) else { throw StudioError("Select a production component.") }
            return p
        }
        var result: Int32 = 0
        let data: Data
        switch command {
        case "diff":
            guard let path = options["--against"] else { throw StudioError(usage) }
            let prior = try ProjectFile.load(URL(fileURLWithPath:path))
            data = try jsonBytes(Comparison(prior, project, scene))
        case "compare":
            let fit = options["--fit"] ?? (scene.production.count > 1 ? "on" : "off")
            let kernel = options["--kernel"] ?? "auto"
            guard ["on","off"].contains(fit), ["auto","off"].contains(kernel),
                  let gap = Double(options["--gap"] ?? "0"),
                  fit == "on" || (options["--gap"] == nil && options["--kernel"] == nil) else {
                throw StudioError("Choose --fit on to set --gap or --kernel.")
            }
            var plan = DesignPlan(minimum_mm:fit == "on" ? gap : nil,kernel:kernel == "auto")
            if let name = options["--vary"] {
                guard let a = options["--from"].flatMap(Double.init), let b = options["--to"].flatMap(Double.init),
                      let count = options["--count"].flatMap(Int.init) else { throw StudioError("Use --vary NAME --from N --to N --count N together.") }
                plan.parameter = name
                plan.lower = a
                plan.upper = b
                plan.samples = count
            } else {
                try require(["--from","--to","--count"].allSatisfy { options[$0] == nil },"Use --vary with a numeric project input.")
            }
            let format = options["--format"] ?? "json"
            try require(["json","csv","pdf"].contains(format),"Choose json, csv or pdf.")
            let comparison = try DesignStudy(project,scene,plan:plan)
            if comparison.best == nil { result = 1 }
            if format == "pdf" { data = try StudyPages.make(project.title,revision) { try $0.study(comparison) } }
            else { data = try format == "csv" ? comparison.csv() : jsonBytes(comparison) }
        case "parameters":
            let book = project.parameters ?? ParameterBook()
            data = try jsonBytes(ParameterSummary(revision:revision,book:book,values:try book.values(),
                                 links:try book.assignments(project.parts).map {
                                     .init(part:project.parts[$0.index].name,link:$0.link,mm:$0.mm)
                                 }))
        case "configure":
            try require(["--source","--set","--preset"].filter { options[$0] != nil }.count == 1,
                        "Choose one of --set NAME=EXPR, --preset NAME or --source FILE.")
            var book = project.parameters ?? ParameterBook()
            if let name = options["--preset"] { try book.restore(name) }
            if let update = options["--set"] {
                let terms = update.split(separator:"=",omittingEmptySubsequences:false)
                guard terms.count == 2, let i = book.variables.firstIndex(where:{ $0.name == terms[0] }) else {
                    throw StudioError("Choose an existing parameter with NAME=EXPR.")
                }
                book.variables[i].expression = String(terms[1])
            }
            if let path = options["--source"] {
                let bytes = try ProjectFile.readBytes(URL(fileURLWithPath:path))
                book = try ParameterBook.decode(bytes)
            }
            project = try project.applying(book)
            _ = try Scene.evaluate(project,previous:scene)
            data = try ProjectFile.data(project)
        case "cases":
            let envelope = try LoadEnvelope(component())
            switch options["--format"] ?? "json" {
            case "json": data = try jsonBytes(envelope.report(revision))
            case "csv": data = try envelope.csv(revision)
            case "pdf": data = try StudyPages.make(project.title,revision) { try $0.cases(envelope) }
            default: throw StudioError("Choose json, csv or pdf.")
            }
        case "fit":
            guard let gap = Double(options["--gap"] ?? "0"), ["auto","off"].contains(options["--kernel"] ?? "auto") else {
                throw StudioError("Set --gap in mm and --kernel auto or off.")
            }
            var settings = FitOptions(minimum_mm:gap,first:options["--part"] == nil ? nil : selected,kernel:options["--kernel"] != "off")
            if let id = options["--other"] {
                guard let uuid = UUID(uuidString:id) else { throw StudioError("Invalid second component ID.") }
                settings.second = uuid
            }
            let fit = try FitAudit(project,scene,options:settings)
            if fit.status != "PASS" { result = 1 }
            switch options["--format"] ?? "json" {
            case "json": data = try jsonBytes(fit)
            case "csv": data = try fit.csv()
            case "pdf": data = try StudyPages.make(project.title,revision) { try $0.inspection(fit) }
            default: throw StudioError("Choose json, csv or pdf.")
            }
        case "validate": data = try jsonBytes(["status":"VALID","revision":revision])
        case "build":
            let items = scene.production.map { b in
                BuildSummary.Item(id:b.part.id,name:b.part.name,instance:b.instance,mass_kg:b.mass,
                                  volume_m3:b.geometry.properties.volume,center_m:b.center,method:b.geometry.properties.source)
            }
            data = try jsonBytes(BuildSummary(revision:revision,mass_kg:scene.mass,components:items))
        case "simulate": data = try jsonBytes(SimulationSummary(component(),revision:revision))
        case "test":
            let report = try Verification(project,scene)
            if report.status != "PASS" { result = 1 }
            switch options["--format"] ?? "json" {
            case "json": data = try jsonBytes(report)
            case "md": data = Data(report.markdown.utf8)
            default: throw StudioError("Choose json or md.")
            }
        case "export":
            let formats: [String:ExportKind] = ["obj":.obj,"stl":.stl,"step":.step,"drawing":.drawing,"report":.report,"bill":.bill,"simulation":.simulation,"trials":.trials,"variants":.variants,"sweep":.sweep]
            guard let kind = formats[options["--format"] ?? ""] else { throw StudioError(usage) }
            data = try OutputSnapshot(project:project,scene:scene,selected:selected,scope:options["--part"] == nil ? .assembly : .component).generate(kind)
        case "code":
            let source = try scope == "project" ? SharedCode.source(project.parameters ?? ParameterBook()) : ParameterCode.source(component())
            data = Data(source.utf8)
        case "apply-code":
            guard let file = options["--source"],
                  let text = String(data:try ProjectFile.readBytes(URL(fileURLWithPath:file)),encoding:.utf8) else { throw StudioError(usage) }
            if scope == "project" {
                project = try project.applying(SharedCode.applying(text,to:project.parameters ?? ParameterBook()))
            } else {
                let p = try component()
                try require(!p.locked,"Unlock this part first.")
                guard let i = project.parts.firstIndex(where:{ $0.id == p.id }) else { throw StudioError(usage) }
                project.parts[i] = try ParameterCode.applying(text,to:p)
                project.updateFormat()
            }
            _ = try Scene.evaluate(project,previous:scene)
            data = try ProjectFile.data(project)
        default: throw StudioError(usage)
        }
        if let path = options["--output"] {
            try data.write(to:URL(fileURLWithPath:path),options:.withoutOverwriting)
        } else { FileHandle.standardOutput.write(data) }
        return result
    }
}
