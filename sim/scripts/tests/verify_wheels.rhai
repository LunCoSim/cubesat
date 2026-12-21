// Verification `CubeSat::WheelsKeepMomentum`. The attitude model alone, with
// Earth too far away to pull on it. The CubeSat starts turning with its orbit,
// turns to the goal and stops, so its wheels hold all the momentum. Then only
// the magnetorquers may take momentum out, at 2e-3 of it per second: after
// time t the part left is exp(-0.002 t). Bearing friction only passes momentum
// between a wheel and the body, so it must not show.
const RATE = 60.0;
const FROM_S = 300.0;
const TO_S = 900.0;

fn simulation_dependencies(me, ctx) {
    let ids = [find_path("/CubeSatLeo/CubeSat/Attitude")];
    #{ modelica_entities: ids, entity_reads: ids, entity_writes: [], query_reads: ["ReadPorts"], required_inputs: [] }
}

fn on_start(me, ctx) {
    this.done = false;
    this.t = 0.0;
    this.first = ();
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let a = cubesat_checks::outputs("Attitude", ["totalMomentum_uNms", "pointingError_deg", "wheelSpeedX_rpm"]);
    if a.totalMomentum_uNms == () { return; }
    this.t += dt() * RATE;
    if this.t < FROM_S { return; }
    if this.first == () {
        this.first = #{ h: a.totalMomentum_uNms, t: this.t, error: a.pointingError_deg };
        return;
    }
    if this.t < TO_S { return; }
    this.done = true;
    let left = a.totalMomentum_uNms / this.first.h;
    let expected = (-0.002 * (this.t - this.first.t)).exp();
    report_verdict([
        t_true(this.first.error < 0.05, "the CubeSat has stopped at its goal: " + this.first.error + " deg"),
        t_true(this.first.h > 50.0, "the wheels hold the momentum it had: " + this.first.h + " uN m s"),
        t_true((left - expected).abs() < 0.01 * expected,
            "only the magnetorquers take momentum out: " + left + " left, " + expected + " expected"),
    ], "CUBESAT WHEELS KEEP MOMENTUM", "CUBESAT_WHEELS");
}
