"""A reviewed calculator with a narrow domain, using the existing Swift analysis."""
from spanvyr import Project
from spanvyr.plugins import Output

class TipCompliance:
    name = "example.tip-compliance"
    kind = "calculator"

    def run(self, project: Project, part_id: str) -> Output:
        study = project.simulate(project.part(part_id))
        load = study.input.get("load",{})
        if (load.get("support") != "cantilever" or load["fraction"] != 1 or
                load["couple"] or load["distributed"] or not load["force"] or study.warnings):
            raise ValueError("Requires an in-domain cantilever with only a nonzero tip load")
        return Output("Peak displacement magnitude / absolute tip load, "+study.method,
                      {"mm_per_N":study.peak_mm/abs(load["force"]),"revision":study.revision})
