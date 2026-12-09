# CubeSat twin

A [LunCoSim](https://github.com/LunCoSim/lunco-sim) digital twin of a 3U CubeSat
in a sun-synchronous orbit (about 550 km) around Earth. It shows the orbit, sun
and eclipse, the power budget and telemetry.

Install a [nightly build](https://github.com/LunCoSim/lunco-sim-updates/releases),
clone this repository and open it with File -> Open Folder/Twin...

Status: work in progress. The plan and its tasks are on the LunCo board
(task "Create a demo twin of a CubeSat orbiting Earth").

## Layout

- `twin.toml`: the Twin manifest
- `sim/scenes/`: scenes
- `sim/components/`: the CubeSat and its parts
- `sim/tests/`: Rhai tests
