"""Windows + WSL verification runner; every invocation retains its own evidence."""
import argparse
import hashlib
import json
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "evidence"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--quartus-bin", type=Path, default=Path("E:/quartus/bin"))
    parser.add_argument("--distro", default="Ubuntu-24.04")
    args = parser.parse_args()
    run_dir = EVIDENCE / "runs" / datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    run_dir.mkdir(parents=True)
    record = {"started": datetime.now().astimezone().isoformat(),
              "status": "running", "steps": [], "sha256": {}}
    for folder in ("rtl", "sim", "scripts"):
        for path in sorted((ROOT / folder).glob("*")):
            if path.is_file():
                relative = path.relative_to(ROOT)
                record["sha256"][relative.as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()
                saved = run_dir / "sources" / relative
                saved.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(path, saved)

    def persist():
        (run_dir / "run.json").write_text(json.dumps(record, indent=2), encoding="utf-8")

    def run(name, command, cwd=ROOT):
        step = {"name": name, "command": [str(arg) for arg in command],
                "cwd": str(cwd), "started": datetime.now().astimezone().isoformat()}
        record["steps"].append(step)
        persist()
        try:
            result = subprocess.run(step["command"], cwd=cwd, stdout=subprocess.PIPE,
                                    stderr=subprocess.PIPE, check=False)
            (run_dir / f"{name}.log").write_bytes(result.stdout)
            if result.stderr:
                # WSL startup diagnostics may be UTF-16 while tool diagnostics
                # are UTF-8. Preserve stderr bytes separately from clean stdout.
                (run_dir / f"{name}.stderr.log").write_bytes(result.stderr)
                step["stderr"] = f"{name}.stderr.log"
            shutil.copy2(run_dir / f"{name}.log", EVIDENCE / f"{name}.log")
            step["exit_code"] = result.returncode
            print(f"{name}: exit={result.returncode}", flush=True)
            if result.returncode:
                raise RuntimeError(f"{name} failed; inspect {run_dir / (name+'.log')}")
        except Exception as error:
            step["error"] = str(error)
            raise
        finally:
            step["finished"] = datetime.now().astimezone().isoformat()
            persist()

    try:
        script = ROOT / "scripts" / "run_sim.sh"
        wsl_script = "/mnt/" + script.drive[0].lower() + script.as_posix()[2:]
        run("rtl_sim", ["wsl.exe", "-d", args.distro, "--", "sh", wsl_script])
        sh = args.quartus_bin / "quartus_sh.exe"
        run("create_projects", [sh, "-t", ROOT / "scripts" / "create_quartus.tcl"])
        project = ROOT / "quartus"
        for entity in ("core", "top"):
            run(f"{entity}_compile", [sh, "--flow", "compile", f"traffic_{entity}"], project)
        run("vectors", [sys.executable, ROOT / "scripts" / "verify_quartus_sim.py"])
        run("functional_netlist", [args.quartus_bin / "quartus_map.exe", "traffic_core",
                                   "--generate_functional_sim_netlist"], project)
        run("quartus_sim", [args.quartus_bin / "quartus_sim.exe", "traffic_core",
                            "--mode=functional", "--vector_source=../evidence/core_stimulus.vwf",
                            "--simulation_results_format=VCD"], project)
        shutil.copy2(project / "db" / "traffic_core.sim.vcd", EVIDENCE / "quartus_core.vcd")
        run("quartus_compare", [sys.executable, ROOT / "scripts" / "verify_quartus_sim.py",
                                "--compare", EVIDENCE / "quartus_core.vcd"])
        run("plots", [sys.executable, ROOT / "scripts" / "plot_evidence.py"])
        record["status"] = "passed"
    except Exception as error:
        record["status"] = "failed"
        record["error"] = str(error)
        print(str(error), file=sys.stderr)
    finally:
        for pattern in ("*.vcd", "*.csv", "*.vwf"):
            for path in EVIDENCE.glob(pattern):
                shutil.copy2(path, run_dir / path.name)
        for folder, entity in (("build", "core"), ("build_top", "top")):
            for suffix in ("fit.summary", "tan.summary", "flow.rpt", "map.rpt"):
                path = ROOT / "quartus" / folder / f"traffic_{entity}.{suffix}"
                if path.exists():
                    shutil.copy2(path, run_dir / path.name)
        record["finished"] = datetime.now().astimezone().isoformat()
        persist()
        print(f"Evidence: {run_dir}")
    return 0 if record["status"] == "passed" else 1


if __name__ == "__main__":
    sys.exit(main())
