#!/usr/bin/env python3
"""Run the existing Godot checks with isolated preferences and strict completion checks."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time


CHECKS = {
    "startup": (["--quit-after", "30"], [], "metahuman head on w3"),
    "performance": (["--script", "res://tools/performance_check.gd"], [], "15 checks, 0 failures"),
    "ui-layout": (["--script", "res://tools/ui_layout_check.gd"], [], "LAYOUT CHECK COMPLETE; failures=0"),
    "bed": ([], ["--bedtest"], "[bed] PASS"),
    "battery": ([], ["--batterytest"], "[bat] PASS"),
    "designer": ([], ["--designtest"], "[des] PASS"),
    "steering": ([], ["--steertest"], "[steer] PASS"),
    "story": ([], ["--autotest"], "[auto] ended: The Machine Falls Apart"),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument("--output", type=Path, help="Parent directory for a new isolated result directory")
    parser.add_argument("--only", nargs="+", choices=list(CHECKS), help="Run selected checks")
    parser.add_argument("--timeout", type=float, default=240, help="Seconds allowed per check")
    args = parser.parse_args()
    engine = shutil.which(args.godot)
    if not engine:
        parser.error("Godot not found; pass --godot /path/to/Godot or set GODOT")
    project = args.project.resolve()
    if not (project / "project.godot").is_file() or not (project / "assets").is_dir():
        parser.error("Supply the game assets first; see docs/ASSETS.md")
    if args.timeout <= 0:
        parser.error("--timeout must be positive")
    output = (args.output or project / "qa-output").resolve()
    output.mkdir(parents=True, exist_ok=True)
    output = Path(tempfile.mkdtemp(prefix="run-", dir=output))
    viewport = output / "viewport.gd"
    viewport.write_text('''extends SceneTree
func _initialize() -> void:
 call_deferred("_start_game")
func _start_game() -> void:
 root.size = Vector2i(1440, 900)
 root.content_scale_size = Vector2i(1440, 900)
 root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
 change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
''', encoding="utf-8")
    results = []
    for name in args.only or CHECKS:
        engine_args, game_args, marker = CHECKS[name]
        command = [engine, "--headless", "--path", str(project), "--max-fps", "60",
                   "--log-file", str(output / (name + "-engine.log"))] + engine_args
        if not engine_args:
            command += ["--script", str(viewport)]
        command += ["--", "--quality=0", "--prefs=" + str(output / (name + "-prefs.cfg"))] + game_args
        log = output / (name + ".log")
        print("Running " + name, flush=True)
        started = time.monotonic()
        with log.open("w", encoding="utf-8") as stream:
            try:
                code = subprocess.run(command, stdout=stream, stderr=subprocess.STDOUT,
                                      timeout=args.timeout).returncode
            except subprocess.TimeoutExpired:
                code = -999
        lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
        environment_notes = [line for line in lines if 'Condition "ret != noErr"' in line]
        errors = [line for line in lines if ("SCRIPT ERROR" in line or line.startswith("ERROR:"))
                  and line not in environment_notes]
        warnings = [line for line in lines if line.startswith("WARNING:")]
        failures = [line for line in lines if "FAIL:" in line or "] FAIL" in line]
        passed = code == 0 and any(marker in line for line in lines) and not (errors or warnings or failures)
        results.append({"name": name, "passed": passed, "exit_code": code,
                        "seconds": round(time.monotonic() - started, 2),
                        "errors": errors, "warnings": warnings, "failed_assertions": failures,
                        "environment_notes": environment_notes,
                        "completion_marker": marker, "log": log.name})
        (output / "results.json").write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
        print(("PASS " if passed else "FAIL ") + name + " (" + str(results[-1]["seconds"]) + "s)", flush=True)
    print("Results: " + str(output / "results.json"))
    return 0 if all(result["passed"] for result in results) else 1


if __name__ == "__main__":
    sys.exit(main())
