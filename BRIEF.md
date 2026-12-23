# CubeSat mission brief

A 3U CubeSat photographs the Earth's day side from a sun-synchronous orbit and
sends the photos to three ground stations. The twin exists to teach mission
design: change a choice, speed up time, and see what it does to power, data,
heat and pointing.

## What the twin shows

- the orbit, with the Sun, day and night, and an eclipse on every orbit;
- power: solar array, battery and every load;
- pointing: reaction wheels that turn the CubeSat to the Earth or to the Sun;
- heat: solar array, structure and battery;
- the payload: what one photo costs in energy, computing and storage;
- the ground link: passes over Svalbard, Troll and Inuvik, and the data budget.

## Orbit

| Element | Value | Where it comes from |
|---|---|---|
| Altitude, semi-major axis | 550 km, 6928.137 km | Common for Earth observation CubeSats; low enough to fall back within years |
| Eccentricity | 0.001 | Nearly circular |
| Inclination | 97.6 deg | Makes the Earth's bulge turn the orbit plane 0.986 deg a day, following the Sun |
| Right ascension of the ascending node | 67.5 deg | Gives a 10:30 local time of the descending node at the epoch |
| Epoch | JD 2461396.0 TDB, 21 Dec 2026 12:00 | The day of the workshop |

These are study values, not the orbit of a real satellite. The scene
`sim/scenes/cubesat_leo.usda` owns the numbers that the simulation uses.

## Operating modes

| Mode | Pointing | Camera | Radio |
|---|---|---|---|
| Observe (the start) | Camera to Earth | A photo every 5 to 60 s on the day side | Sends when a station is in view |
| Charge | Panels to the Sun | Keeps its interval | Slower: the antenna faces away from the stations |
| Low battery | Unchanged | Fewer photos below 20 % charge, none at 15 % | Off below 17.5 % charge |

## Requirements

`requirements/cubesat.sysml` holds the requirements and their limits. The tests
read the limits from there, so a limit is changed in one place.

| ID | Requirement | Test |
|---|---|---|
| CS-001 | Descending node stays between 10:15 and 10:45 mean local solar time | one day |
| CS-002 | The orbit lasts at least 3 years without propulsion | one day, from the drag |
| CS-003 | Camera within 1 deg of straight down | one day |
| CS-004 | Wheel momentum at most 80 % of capacity | one day |
| CS-005 | Battery never below 20 %, with photos every 5 s to 30 s | one day, overload |
| CS-006 | Battery at least 80 % after a day with a photo every 30 s | one day |
| CS-007 | Battery between 0 and 45 deg C | one day |
| CS-008 | At least 8 passes a day over each station | one day |
| CS-009 | The stations can receive more than the payload makes, at 30 s | one day |
| CS-010 | At most 0.5 MB lost in a day, at 30 s | one day |
| CS-011 | The 8 GB store never overfills, at 5 s | overload |
| CS-012 | Every model runs and the camera stays on Earth at each time rate from 1x to 100 000x; the CubeSat turns by less than 0.1 deg when the speed changes | time rates |
| CS-013 | The lesson moves on only when the learner acts or the event happens | lesson |
| CS-014 | The CubeSat is drawn where the orbit model has it; a link is up only while a station sees it | ground links |
| CS-015 | Only the magnetorquers and outside torques change the momentum the wheels hold | wheels |
| CS-016 | The energy, heat, photos and data of an orbit are the same at every time rate up to 34 000x, within the length of a step | rates agree |
| CS-017 | The orbit stays within 10 km plus 4 km a day of NASA's GMAT for seven days, and within 1 m without J2; passes and shadow agree within 30 s and 15 s | GMAT |
| CS-018 | The store drops below 100 MB on every day, at 25 s | store empties |

Run them with `luncosim test-twin --twin .`, or open **Editor > SysML
Requirements** in LunCoSim and press **Run mapped**.

What the models leave out is listed in `skills/mission-model-limits/SKILL.md`.
