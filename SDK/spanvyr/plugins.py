"""Explicit in-process registry for reviewed Python modules. Never scans project paths."""
from dataclasses import dataclass
from typing import Any, Protocol, Literal, Optional
from . import Project

@dataclass(frozen=True)
class Output:
    method: str
    values: dict[str,Any]
    artifact: bytes = b""
    # Geometry plugins may return a separate validated project. The caller decides whether to save.
    candidate: Optional[Project] = None

class Plugin(Protocol):
    name: str
    kind: Literal["geometry","calculator","solver","export"]
    def run(self, project: Project, part_id: str) -> Output: ...

class Registry:
    def __init__(self, *extensions: Plugin):
        self.plugins: dict[str, Plugin] = {}
        for p in extensions:
            if not p.name or p.name in self.plugins or p.kind not in ("geometry","calculator","solver","export"):
                raise ValueError("Missing, duplicate or unsupported plugin")
            self.plugins[p.name] = p

    def run(self, key: str, project: Project, part_id: str) -> Output:
        plugin = self.plugins[key]
        result = plugin.run(Project(project.data),part_id)
        if not result.method.strip():
            raise ValueError("State the calculation or transformation method")
        if result.candidate is not None:
            if plugin.kind != "geometry":
                raise ValueError("Only geometry plugins return a candidate")
            result.candidate.run("validate")
        return result
