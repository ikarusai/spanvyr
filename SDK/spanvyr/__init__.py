"""Local Python 3.9+ bindings for IKARUS SPANVYR. Script execution is opt-in."""
from __future__ import annotations
from copy import deepcopy
from dataclasses import asdict, dataclass
import json
import math
import os
import stat
import unicodedata
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from typing import Any, Literal, Optional, Union
from uuid import UUID, uuid4, uuid5

ROOT = Path(__file__).resolve().parents[2]
ENGINE = ROOT / "Build" / "spanvyr"
PathLike = Union[Path, str]
Metric = Literal["length", "height", "width", "mass", "deflection", "clearance",
                 "holeU", "holeV", "holeDiameter", "assemblyX", "assemblyY", "assemblyZ", "caseTravel", "caseStress"]
Status = Literal["PASS", "FAIL", "UNSUPPORTED"]

def read_project(path: Path) -> bytes:
    """Read a bounded regular file from a user-selected directory."""
    limit = 8 * 1024 * 1024
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
        try:
            meta = os.fstat(fd)
            if not stat.S_ISREG(meta.st_mode) or not 0 < meta.st_size <= limit:
                raise ValueError("Expected a regular project up to 8 MiB")
            with os.fdopen(fd, "rb", closefd=False) as stream:
                data = stream.read(limit + 1)
            if not 0 < len(data) <= limit:
                raise ValueError("Project changed size during read")
            return data
        finally:
            os.close(fd)
    except OSError as error:
        raise ValueError("Choose a readable project without a symbolic link") from error


def write_new(path: PathLike, data: bytes) -> None:
    """Write privately and publish by exclusive link only after the write succeeds."""
    target = Path(path)
    with TemporaryDirectory(dir=target.parent) as folder:
        staged = Path(folder) / "payload"
        with staged.open("xb") as file:
            os.fchmod(file.fileno(), 0o600)
            file.write(data)
        os.link(staged, target)


def decode_json(data: bytes) -> Any:
    """Reject ambiguous JSON before a dict can hide a repeated field."""
    # Match ProjectFile before entering either the JSON decoder or deepcopy.
    # UTF-8 continuation bytes cannot contain ASCII quotes or delimiters.
    depth = 0
    quoted = escaped = False
    for byte in data:
        if quoted:
            if escaped:
                escaped = False
            elif byte == 92:
                escaped = True
            elif byte == 34:
                quoted = False
        elif byte == 34:
            quoted = True
        elif byte in (91, 123):
            depth += 1
            if depth > 64:
                raise ValueError("JSON exceeds 64 nested containers")
        elif byte in (93, 125):
            depth -= 1
            if depth < 0:
                raise ValueError("Unbalanced JSON")

    def distinct(pairs):
        result = dict(pairs)
        if len(pairs) != len({unicodedata.normalize("NFC", k) for k, _ in pairs}):
            raise ValueError("Duplicate JSON field")
        return result
    def invalid(value):
        raise ValueError("Use finite JSON numbers")
    def finite(token: str) -> float:
        value = float(token)
        if not math.isfinite(value):
            raise ValueError("Use finite JSON numbers")
        return value
    try:
        return json.loads(data.decode("utf-8-sig"), object_pairs_hook=distinct, parse_constant=invalid, parse_float=finite)
    except RecursionError as error:
        raise ValueError("JSON nesting exceeds the supported depth") from error

def encode(value: Any) -> bytes:
    return (json.dumps(value, ensure_ascii=False, sort_keys=True, allow_nan=False, indent=2)+"\n").encode()

def invoke(command: str, source: PathLike, *options: str) -> bytes:
    if ENGINE.is_symlink() or not ENGINE.is_file():
        raise RuntimeError("Run Tools/cli.sh first.")
    run = subprocess.run([str(ENGINE), command, str(source), *options], capture_output=True,
                         timeout=900 if command == "compare" else 90)
    if run.returncode and not (run.returncode == 1 and command in ("test","fit","compare") and run.stdout):
        raise ValueError(run.stderr.decode(errors="replace").strip() or f"Engine exit {run.returncode}")
    return run.stdout

@dataclass(frozen=True)
class Material:
    name: str
    density: float  # kg/m³
    modulus: float  # Pa
    poisson: float
    limit: float    # Pa

PLA = Material("PLA", 1240, 3e9, 0.35, 35e6)
ALUMINIUM = Material("Aluminium", 2700, 69e9, 0.33, 200e6)
STEEL = Material("Steel", 7850, 200e9, 0.30, 250e6)

@dataclass(frozen=True)
class Requirement:
    id: str
    part: str
    metric: Metric
    expected: float
    tolerance: float = 0
    other: Optional[str] = None
    feature: Optional[str] = None
    axis: Optional[Literal["X","Y","Z"]] = None

@dataclass(frozen=True)
class Analysis:
    revision: str
    input: dict
    method: str
    peak_mm: float
    peak_MPa: float
    mass_g: float
    warnings: list[str]

@dataclass(frozen=True)
class Result:
    requirement: Requirement
    actual: Optional[float]
    status: Status
    unit: str
    relation: str
    method: str
    explanation: str

@dataclass(frozen=True)
class Report:
    revision: str
    status: Status
    results: list[Result]
    inputs: dict
    version: str
    scope: str
    defaultBeamLoad: dict

def dimension(key: str):
    def get(part: Part) -> float:
        return part.data["size"][key]*1000
    def set_value(part: Part, value: float) -> None:
        if isinstance(value, bool) or not math.isfinite(value) or value <= 0:
            raise ValueError("Expected a positive length in mm")
        part.edit()
        part.data["size"][key] = value/1000
    return property(get, set_value, doc=key.title()+" in millimetres")

@dataclass(frozen=True)
class Dimensions:
    length_mm: float = 40
    width_mm: float = 40
    height_mm: float = 40
    radius_mm: float = 20
    wall_mm: float = 3
    profile: Literal["solid","box","iBeam"] = "solid"

    def si(self) -> dict:
        values = asdict(self)
        profile = values.pop("profile")
        if not all(type(v) in (int,float) and math.isfinite(v) and 0.01 <= v <= 10000 for v in values.values()):
            raise ValueError("Use positive dimensions in mm, 0.01 through 10000")
        return dict(profile=profile, **{k[:-3]:v/1000 for k,v in values.items()})

@dataclass(frozen=True)
class BeamLoad:
    force: float = 10
    support: Literal["cantilever","simple"] = "cantilever"
    fraction: float = 1
    distributed: float = 0
    couple: float = 0

@dataclass(frozen=True)
class LoadCase:
    name: str
    load: BeamLoad
    factor: float = 1

@dataclass(frozen=True)
class DimensionLink:
    part: str
    field: Literal["length_mm","height_mm","width_mm","radius_mm","wall_mm","x_mm","y_mm","z_mm"]
    expression: str

@dataclass(frozen=True)
class Peak:
    name: str
    value: float
    unit: str
    x_mm: float

@dataclass(frozen=True)
class Envelope:
    revision: str
    part: dict
    method: str
    status: Literal["CALCULATED","REVIEW"]
    travel: Peak
    stress: Peak
    moment: Peak
    cases: list[dict]
    stations: list[dict]

@dataclass(frozen=True)
class FitReport:
    status: Status
    revision: str
    scope: str
    options: dict
    instances: list[dict]
    pairs: list[dict]
    overlaps: int
    insufficient: int
    touching: int
    unsupported: int

@dataclass(frozen=True)
class StudyPoint:
    id: int
    input: dict
    status: Status
    checks: list[dict]
    revision: Optional[str] = None
    values: Optional[dict[str,float]] = None
    mass_g: Optional[float] = None
    massMethods: Optional[list[str]] = None
    inspection: Optional[dict] = None
    issue: Optional[str] = None

@dataclass(frozen=True)
class DesignStudy:
    revision: str
    source: dict
    plan: dict
    baseline_g: float
    baselineChecks: list[dict]
    points: list[StudyPoint]
    passing: int
    scope: str
    bestIndex: Optional[int] = None

    @property
    def best(self) -> Optional[StudyPoint]:
        return self.points[self.bestIndex] if self.bestIndex is not None else None

    def design(self, index: int) -> Project:
        """Recover a passing candidate as a new document, checking its exact revision."""
        if not 0 <= index < len(self.points) or self.points[index].status != "PASS":
            raise ValueError("Choose a passing sample")
        point = self.points[index]
        source = Project(self.source)
        if "parameter" in self.plan:
            parameter = self.plan["parameter"]
            data = source.run("configure","--set",parameter+"="+str(float(point.input["value"])))
        else:
            data = source.run("configure","--preset",point.input["label"])
        result = Project(json.loads(data))
        if json.loads(result.run("validate"))["revision"] != point.revision:
            raise ValueError("The selected sample no longer matches its revision")
        return result

class Part:
    """View of one project component. Changes are checked on build, save or analysis."""
    def __init__(self, data: dict):
        self.data = data

    def edit(self) -> None:
        if self.data["locked"]:
            raise ValueError("Component locked")
        self.data.pop("parameterCode", None)

    @property
    def id(self) -> str:
        return self.data["id"]

    length_mm = dimension("length")
    height_mm = dimension("height")
    width_mm = dimension("width")
    radius_mm = dimension("radius")
    wall_mm = dimension("wall")

    @property
    def material(self) -> Material:
        return Material(**self.data["material"])

    @material.setter
    def material(self, value: Material) -> None:
        self.edit()
        self.data["material"] = asdict(value)

    @property
    def density_kg_m3(self) -> float:
        return self.material.density

    @density_kg_m3.setter
    def density_kg_m3(self, value: float) -> None:
        self.edit()
        self.data["material"]["density"] = value

    @property
    def modulus_gpa(self) -> float:
        return self.material.modulus / 1e9

    @modulus_gpa.setter
    def modulus_gpa(self, value: float) -> None:
        self.edit()
        self.data["material"]["modulus"] = value * 1e9

    @property
    def force_n(self) -> float:
        return self.data.get("load",{}).get("force",10.0)

    @force_n.setter
    def force_n(self, value: float) -> None:
        if self.data["kind"] != "beam":
            raise ValueError("Select a beam")
        if self.force_n != value:
            self.edit()
            self.data.setdefault("load",dict(support="cantilever", fraction=1, distributed=0, couple=0))["force"] = value

class Project:
    def __init__(self, data: dict):
        self.data = deepcopy(data)

    @classmethod
    def open(cls, path: PathLike) -> Project:
        data = decode_json(read_project(Path(path)))
        if not isinstance(data, dict):
            raise ValueError("Expected a project object")
        project = cls(data)
        project.run("validate")
        return project

    @classmethod
    def new(cls, title: str, uid: str) -> Project:
        """Use a stable UUID to keep repeated builds comparable."""
        return cls({"title":title,"id":str(UUID(uid)).upper(),"note":"","parts":[],"version":2})

    def add(self, name: str, kind: Literal["beam","block","plate","cylinder","cone","sphere","tube"],
            size: Dimensions, material: Material = PLA, origin_mm: tuple[float,float,float] = (0,0,0),
            load: Optional[BeamLoad] = None) -> Part:
        if kind not in ("beam","block","plate","cylinder","cone","sphere","tube") or (load and kind != "beam"):
            raise ValueError("Use a primitive shape and only assign loads to beams")
        if any(p["name"] == name for p in self.data["parts"]) or len(origin_mm) != 3:
            raise ValueError("Choose a unique name and an XYZ position")
        row = dict(id=str(uuid5(UUID(self.data["id"]),name)).upper(),name=name,kind=kind,
                   size=size.si(),material=asdict(material),pose=dict(angles=[0,0,0],origin=[n/1000 for n in origin_mm]),
                   finish="cobalt",group="Components",hidden=False,locked=False)
        if load:
            row["load"] = asdict(load)
        self.data["parts"].append(row)
        return Part(row)

    def part(self, name_or_id: str) -> Part:
        rows = [p for p in self.data["parts"] if name_or_id in (p["name"],p["id"])]
        if len(rows) != 1:
            raise ValueError("Choose a unique component name or UUID")
        return Part(rows[0])

    def duplicate(self, source: Part, name: str, *, uid: Optional[str] = None) -> Part:
        data = deepcopy(source.data)
        data.update(name=name,id=uid or str(uuid4()).upper())
        self.data["parts"].append(data)
        return Part(data)

    def require(self, rule: Requirement) -> None:
        self.data["version"] = max(self.data["version"],3 if rule.metric in ("caseTravel","caseStress") else 2)
        self.data.setdefault("requirements",[]).append({k:v for k,v in asdict(rule).items() if v is not None})

    def parameters(self) -> dict[str,float]:
        return json.loads(self.run("parameters"))["values"]

    def parameter_source(self) -> str:
        """Get shared numeric assignments in dependency order, or the saved source."""
        return self.run("code", "--scope", "project").decode("utf-8")

    def with_parameter_source(self, source: str) -> Project:
        """Parse shared assignments into a new validated model without executing Python."""
        with TemporaryDirectory() as directory:
            path = Path(directory)/"shared.py"
            path.write_bytes(source.encode("utf-8"))
            return Project(json.loads(self.run("apply-code", "--scope", "project", "--source", str(path))))

    def with_parameters(self, definitions: dict[str,Union[str,float]], links: list[DimensionLink],
                        presets: Optional[dict[str,dict[str,float]]] = None) -> Project:
        """Return a new validated model with a complete project-wide parameter book."""
        book = dict(variables=[dict(name=k,expression=str(v)) for k,v in definitions.items()],
                    links=[asdict(link) for link in links],
                    presets=[dict(name=k,inputs=v) for k,v in (presets or {}).items()])
        with TemporaryDirectory() as directory:
            file = Path(directory)/"parameters.json"
            file.write_bytes(encode(book))
            return Project(json.loads(self.run("configure","--source",str(file))))

    def configured(self, *, preset: Optional[str] = None, **values: Union[str,float]) -> Project:
        """Return a copy, updating several inputs atomically. Presets apply before overrides."""
        base = self if preset is None else Project(json.loads(self.run("configure","--preset",preset)))
        if not values:
            return Project(base.data)
        book = base.data.get("parameters",{})
        variables = {v["name"]:v["expression"] for v in book.get("variables",[])}
        if set(values)-set(variables):
            raise ValueError("Unknown project parameter")
        if len(values) == 1:
            key, expression = next(iter(values.items()))
            return Project(json.loads(base.run("configure", "--set", key+"="+str(expression))))
        variables.update(values)
        return base.with_parameters(variables,[DimensionLink(**item) for item in book.get("links",[])],
                                    {p["name"]:p["inputs"] for p in book.get("presets",[])})

    def add_case(self, part: Part, case: LoadCase) -> None:
        target = self.part(part.id)
        if target.data["locked"] or target.data["kind"] != "beam":
            raise ValueError("Select an unlocked beam")
        candidate = Project(self.data)
        candidate.data["version"] = 3
        candidate.part(part.id).data.setdefault("loadCases",[]).append(asdict(case))
        candidate.run("validate")
        self.data["version"] = 3
        target.data.setdefault("loadCases",[]).append(asdict(case))

    def envelope(self, part: Part) -> Envelope:
        response = json.loads(self.run("cases","--part",part.id))
        for key in ("travel","stress","moment"):
            response[key] = Peak(**response[key])
        return Envelope(**response)

    def inspect_fit(self, minimum_mm: float = 0, first: Optional[Part] = None,
                    second: Optional[Part] = None, *, kernel: bool = True) -> FitReport:
        options = ["--gap",str(minimum_mm),"--kernel","auto" if kernel else "off"]
        if first is not None:
            options += ["--part",first.id]
        if second is not None:
            options += ["--other",second.id]
        return FitReport(**json.loads(self.run("fit",*options)))

    def compare(self, *, vary: Optional[str] = None, start: Optional[float] = None,
                stop: Optional[float] = None, count: Optional[int] = None,
                fit: Optional[bool] = None, minimum_mm: Optional[float] = None,
                kernel: Optional[bool] = None) -> DesignStudy:
        """Compare saved inputs or sweep a single literal. No edits are made to this model."""
        options = []
        if any(v is not None for v in (vary,start,stop,count)):
            if not vary or start is None or stop is None or count is None:
                raise ValueError("Use vary, start, stop and count together")
            options += ["--vary",vary,"--from",str(start),"--to",str(stop),"--count",str(count)]
        if fit is not None:
            options += ["--fit","on" if fit else "off"]
        if minimum_mm is not None:
            options += ["--gap",str(minimum_mm)]
        if kernel is not None:
            options += ["--kernel","auto" if kernel else "off"]
        obj = json.loads(self.run("compare",*options))
        obj["points"] = [StudyPoint(**row) for row in obj["points"]]
        return DesignStudy(**obj)

    def run(self, command: str, *options: str) -> bytes:
        if "--output" in options:
            raise ValueError("Use save or export")
        with TemporaryDirectory() as directory:
            file = Path(directory) / "model.spanvyr"
            file.write_bytes(encode(self.data))
            return invoke(command, file, *options)

    def diff(self, previous: Project) -> dict[str, Any]:
        """Return native revision changes without writing either document."""
        with TemporaryDirectory() as directory:
            prior = Path(directory) / "prior.spanvyr"
            prior.write_bytes(encode(previous.data))
            return json.loads(self.run("diff", "--against", str(prior)))

    def save(self, path: PathLike) -> None:
        self.run("validate")
        write_new(path, encode(self.data))

    def simulate(self, part: Part) -> Analysis:
        return Analysis(**json.loads(self.run("simulate","--part",part.id)))

    def verify(self) -> Report:
        report = json.loads(self.run("test"))
        report["results"] = [Result(requirement=Requirement(**row.pop("requirement")),
                                    actual=row.pop("actual",None), **row) for row in report["results"]]
        return Report(**report)

    def export(self, format: str, path: PathLike, part: Optional[Part] = None) -> None:
        opts = ["--part",part.id] if part else []
        output = self.run("export","--format",format,*opts)
        write_new(path, output)
