# Agent guide for the CubeSat twin

A LunCoSim twin of a 3U CubeSat in orbit: USD scene, Modelica models, Rhai
programs, HTML panels, SysML requirements. Students download it, so `main` must
always open and pass its tests. `README.md` explains the models and the panels;
`BRIEF.md` holds the mission and its requirements. Read both before a change.

The simulator is a separate repository, <https://github.com/LunCoSim/lunco-sim>.
Its `AGENTS.md` and `skills/START-HERE.md` cover USD, Modelica, Rhai and the API.

## Who owns what

| Part | Owner |
|---|---|
| Numbers and wiring of the mission (orbit, epoch, connections) | `sim/scenes/cubesat_leo.usda` |
| Physics of a subsystem | its model in `sim/models/` |
| Where to point | `sim/scripts/guidance.rhai`, once per simulation step |
| Camera, buttons and panel texts | `sim/scripts/cubesat.rhai`, `ui/` |
| Requirements and their limits | `requirements/cubesat.sysml`; tests read the limits from there |
| Tests | `sim/scripts/tests/`, one scene each in `sim/scenes/tests/`, listed in `twin.toml` |
| Helpers shared by tests | `tools/cubesat_checks.rhai` |

## Rules

- Keep each fact in one place. No fallbacks, shims or workarounds: fix the cause.
  If the cause is in LunCoSim, fix it there, in a way that serves every twin.
- Never edit or commit `.lunco/workspace.json`. LunCoSim writes it. Stage with
  `git add -A . ':!.lunco'`.
- Change `.usda` files through LunCoSim: the editor, or `ApplyUsdOps` and
  `SaveDocument` over its API. Do not edit them as text. Modelica, Rhai, HTML,
  CSS, SysML and Markdown are edited as text.
- Write tests in Rhai, not Python, and run them in LunCoSim.
- Large pictures and maps come through `Assets.toml`, not direct downloads.
- Agent skills live in `skills/`, not in a tool's own folder such as `.claude/`.
- State what a model leaves out: `skills/mission-model-limits/SKILL.md`.
- Update `README.md` and `BRIEF.md` in the same commit as the behaviour.

## Time

The simulation makes 60 steps a second; the time rate sets how much orbit time a
step covers: 17 s at 1000x. So:

- A model that integrates orbit time multiplies its derivatives by `clock_rate`,
  and the scene connects that input to `outputs:celestial_rate` of the CubeSat:
  the rate of the very step the model is taking.
- Work that must happen in every step goes in a program like `guidance.rhai`.
  Code that runs once per drawn frame gives other results on a slow computer.
- A test that adds something up over time takes the time from the change in
  `clock_snapshot().celestial_epoch_jd`. Do not count calls of `on_tick` or add
  up `celestial_delta_s`: the hook can run twice for one moment, or find the
  clock several steps on.
- A result must not depend on the rate. `CubeSat::RatesAgree` checks this up to
  34 000x; extend it when you add a model with a budget.

## Check your work

`luncosim` is an installed LunCoSim or one built from source. From a source
checkout, set `LUNCO_ASSET_ROOT` to its `assets` folder.

    luncosim --validate sim/components/cubesat_3u.usda sim/scenes/cubesat_leo.usda sim/models/*.mo
    luncosim test-twin --twin .
    luncosim test --scene "$PWD/sim/scenes/tests/verify_time.usda" --verification CubeSat::TimeRates

The first checks that files parse, the second runs every test, the third one of
them. Run all tests before a commit. After a change to what is on the screen,
also open the twin in a window and look at it: the tests run without one.

A new test needs a script, a scene, a case in `twin.toml`, a `verification def`
with its requirement in `requirements/cubesat.sysml`, and a line in `README.md`
under Tests. Make it fail once on purpose, to see that it can.
