#!/usr/bin/env python3
"""CI gate for the mobile frame-budget invariants.

These numbers are coupled: shadow distance must stay inside the city
visibility range, and the lighting throttle must stay cheap. A stray edit
that breaks the coupling should fail CI instead of silently regressing FPS.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def number(pattern: str, text: str, label: str) -> float:
    m = re.search(pattern, text)
    if not m:
        raise SystemExit(f"missing {label}")
    return float(m.group(1))


def require(condition: bool, message: str, failures: list) -> None:
    if not condition:
        failures.append(message)


def main() -> None:
    failures: list = []
    project = read("project.godot")
    city = read("Scripts/city_generator.gd")
    day = read("Scripts/simple_day_night.gd")
    npc = read("Scripts/npc.gd")

    require('renderer/rendering_method="mobile"' in project,
            "project.godot: rendering method drifted from mobile", failures)
    require('"Mobile"' in project and "Forward Plus" not in project,
            "project.godot: config/features must declare Mobile", failures)

    # City: runtime distance culling wired through the single attach point.
    require("runtime_culling_enabled" in city and "_apply_visibility_range" in city,
            "city_generator.gd: runtime culling removed", failures)
    require("not Engine.is_editor_hint()" in city,
            "city_generator.gd: culling must not affect editor generation", failures)
    require("VISIBILITY_RANGE_FADE_DISABLED" in city,
            "city_generator.gd: mobile renderer ignores transparency; keep FADE_DISABLED", failures)
    require(city.count("_attach(") >= 6,
            "city_generator.gd: some spawned instances bypass _attach()", failures)

    # Lighting: zero-energy lights hidden, cheap shadow mode, throttled writes.
    require("SHADOW_PARALLEL_2_SPLITS" in day,
            "simple_day_night.gd: PSSM 4 splits is the slowest mode", failures)
    require("sun.visible = sun_active" in day and "moon.visible = moon_active" in day,
            "simple_day_night.gd: energy=0 lights are not culled by Godot (#56633)", failures)
    require("_sky_shader_mode" in day and "sun.visible = true" in day,
            "simple_day_night.gd: sky shader relies on stable LIGHT0/LIGHT1 slots", failures)
    require("moon.shadow_enabled = false" in day,
            "simple_day_night.gd: moonlight does not warrant a PSSM atlas", failures)
    require("_update_accum >= LIGHTING_UPDATE_INTERVAL" in day,
            "simple_day_night.gd: per-frame environment writes are back", failures)

    require("deactivation_distance" in npc and "animation_tree.active = not far" in npc,
            "npc.gd: distant NPC LOD removed", failures)

    shadow = number(r"SHADOW_MAX_DISTANCE\s*:\s*float\s*=\s*([\d.]+)", day, "SHADOW_MAX_DISTANCE")
    runtime_end = number(r"runtime_visibility_end\s*:\s*float\s*=\s*([\d.]+)", city, "runtime_visibility_end")
    margin = number(r"runtime_visibility_end_margin\s*:\s*float\s*=\s*([\d.]+)", city, "end margin")
    throttle = number(r"LIGHTING_UPDATE_INTERVAL\s*:\s*float\s*=\s*([\d.]+)", day, "throttle")

    require(shadow < runtime_end,
            f"shadow {shadow} must stay inside city cull {runtime_end}", failures)
    require(margin > 0.0, "visibility hysteresis margin must be positive", failures)
    require(0.0 < throttle <= 0.25, "lighting throttle must be 4-20 Hz", failures)

    if failures:
        for f in failures:
            print("FAIL:", f)
        sys.exit(1)
    print(f"frame budget ok: shadow={shadow}m city_cull={runtime_end}m "
          f"margin={margin}m throttle={throttle}s ({1.0 / throttle:.0f} Hz)")


if __name__ == "__main__":
    main()
