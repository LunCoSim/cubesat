#!/usr/bin/env python3
"""Checks the twin's Modelica models against known values in OpenModelica.

Run from anywhere: python3 sim/models/tests/check_models.py
Needs `omc` (OpenModelica) on PATH. Prints one line per check, exits 1 on any failure.
"""
import csv, subprocess, sys, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
MODELS = HERE.parent
CASES = {  # model: stop time in seconds (six orbits for the battery and the link)
    "CubeSatChecks.Orbit": 5739,
    "CubeSatChecks.Power": 6 * 5739,
    "CubeSatChecks.Link": 6 * 5739,
}


def simulate(work, model, stop):
    files = ["CubeSatOrbitInfo.mo", "CubeSatPower.mo", "CubeSatComms.mo"]
    script = "".join(f'loadFile("{MODELS / f}");\n' for f in files)
    script += f'loadFile("{HERE / "CubeSatChecks.mo"}");\n'
    script += f'simulate({model}, stopTime={stop}, numberOfIntervals=4000, outputFormat="csv");\ngetErrorString();\n'
    (work / "run.mos").write_text(script)
    out = subprocess.run(["omc", "run.mos"], cwd=work, capture_output=True, text=True).stdout
    result = work / f"{model}_res.csv"
    if not result.exists():
        sys.exit(f"{model} did not simulate:\n{out}")
    return list(csv.DictReader(result.open()))


def main():
    failures = 0

    def check(text, value, lo, hi):
        nonlocal failures
        ok = lo <= value <= hi
        failures += not ok
        print(f"{'PASS' if ok else 'FAIL'}  {text}: {value:.4g} (expected {lo:g} to {hi:g})")

    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        rows = {m: simulate(work, m, s) for m, s in CASES.items()}

    end = rows["CubeSatChecks.Orbit"][-1]
    v = lambda r, k: float(r[k])
    check("semi-major axis, km", v(end, "info.semi_major_axis_km"), 6927, 6929)
    check("inclination, deg", v(end, "info.inclination_deg"), 97.59, 97.61)
    check("RAAN, deg (no J2 in this Kepler orbit)", v(end, "info.raan_deg"), 67.49, 67.51)
    check("period, min", v(end, "info.period_min"), 95.6, 95.7)
    check("local time of descending node, h", v(end, "info.ltdn_h"), 10.4, 10.65)
    check("beta angle, deg", v(end, "info.beta_deg"), 22, 25)
    check("eclipse an orbit, min", v(end, "info.eclipse_min"), 33, 36)
    check("altitude stays between perigee and apogee, km",
          min(v(r, "info.altitude_km") for r in rows["CubeSatChecks.Orbit"]), 540, 560)

    p = rows["CubeSatChecks.Power"]
    check("load with a reading every 5 s, W", v(p[-1], "every5.loadPower_W"), 10.0, 10.2)
    check("load with a reading every 60 s, W", v(p[-1], "every60.loadPower_W"), 4.5, 4.6)
    check("readings every 5 s over six orbits", v(p[-1], "every5.measurements"), 6886, 6890)
    low = min(v(r, "eclipses.battery_percent") for r in p)
    check("battery through six eclipses stays above the 20 % limit, %", low, 20, 100)
    temps = [v(r, "eclipses.batteryTemp_degC") for r in p]
    check("battery temperature, lowest, degC", min(temps), -10, 40)
    check("battery temperature, highest, degC", max(temps), -10, 40)

    link = rows["CubeSatChecks.Link"]
    passes, start, longest, prev = 0, 0.0, 0.0, 0.0
    for r in link:
        c, t = v(r, "c.in_contact"), v(r, "time")
        if c > 0.5 and prev < 0.5:
            passes, start = passes + 1, t
        if c < 0.5 and prev > 0.5:
            longest = max(longest, (t - start) / 60)
        prev = c
    check("Svalbard passes in six orbits", passes, 5, 7)
    check("longest pass, min", longest, 8, 13)
    check("data sent in six orbits, MB", v(link[-1], "c.sent_MB"), 300, 2000)
    check("data never below zero on board, MB", min(v(r, "c.stored_MB") for r in link), -0.01, 1e9)
    print(f"{'PASS' if failures == 0 else 'FAIL'}  {failures} of the checks failed")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
