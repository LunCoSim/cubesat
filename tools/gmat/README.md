# The twin's orbit against GMAT

[GMAT](https://gmat.gsfc.nasa.gov) is NASA's open mission analysis tool. These
scripts give GMAT R2026a the orbit of `sim/scenes/cubesat_leo.usda`. Its results
are saved in `tools/gmat_results.rhai`, and `CubeSat::OrbitMatchesGmat` and
`CubeSat::TwoBodyMatchesGmat` fly the twin next to them. The tests do not need GMAT.

## The cases

| Script | Forces | Length |
|---|---|---|
| `two_body.script` | Earth as a point | 7 days |
| `j2.script` | and J2, with the twin's own constants (`twin_j2.cof`) | 7 days |
| `full.script` | gravity to 20 x 20, Sun, Moon, light pressure, drag (MSISE90) | 7 days |
| `events.script` | as `j2`: passes above 5 deg and Earth's shadow | 1 day |

All start on 2026-12-21 12:00 TDB in the twin's inertial axes: Earth's true
equator and equinox of that date (`TOEEq`). The twin's elements are mean ones,
so the cases with J2 give them to GMAT as `BrouwerMeanShort`.
`events.script` starts 1 ms late, because GMAT's event finder refuses the exact start.

## Results

Largest distance between the twin and GMAT, at samples every 30 minutes:

| Case | Day 1 | Day 7 | Limit |
|---|---|---|---|
| Two-body | 1.5 mm | 1.0 mm | 1 m |
| J2 | 6.9 km | 27.4 km | 10 km + 4 km a day |
| Full forces | 6.8 km | 124 km | none, for information |

- With J2 the twin leaves out the wobble within an orbit (about 6 km up and
  down) and the second-order drift (about 4 km a day along the track).
- With all forces the difference is almost all along the track: 124 km is about
  16 s of flight.
- On the first day, 33 passes longer than 3 minutes and all 15 shadows are in
  both. Their starts and ends agree within 12 s (limits 30 s and 15 s); the test
  sees them in steps of 8 s.
- Earth turns under the orbit as in GMAT, within 0.3 km at the equator.

## Run it again

After a change of the orbit, epoch or stations in the scene, change the scripts too.
From GMAT's `bin` folder, with `TWIN` the folder of this twin:

    cp $TWIN/tools/gmat/twin_j2.cof ../data/gravity/earth/
    for case in two_body j2 full events; do ./GmatConsole-R2026a --run $TWIN/tools/gmat/$case.script; done
    $TWIN/tools/gmat/save_results.sh ../output
