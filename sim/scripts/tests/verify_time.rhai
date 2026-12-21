// Verification `CubeSat::TimeRates`. The twin starts at its stated epoch and
// speed, over the right place on Earth, with the camera already on it; at every speed the orbit clock advances at the rate asked for and the
// Modelica orbit keeps its period; a rate past the limit is refused and
// changes nothing.
const START_EPOCH_JD = 2461396.0;
const PERIOD_S = 5739.0;
// Under the CubeSat at the epoch, from the elements in the scene by Kepler's
// equation and sidereal time, worked out apart from the twin: 73.13 S 48.38 W,
// over the Weddell Sea.
const START_LATITUDE_DEG = -73.13;
const START_LONGITUDE_DEG = -48.38;

fn simulation_dependencies(me, ctx) {
    let orbit = find_path("/CubeSatLeo/CubeSat/OrbitInfo");
    let attitude = find_path("/CubeSatLeo/CubeSat/Attitude");
    #{ modelica_entities: [orbit, attitude], entity_reads: [orbit, attitude, find_path("/CubeSatLeo/CubeSat/Surroundings/ToEarth")], entity_writes: [],
       query_reads: ["ReadPorts"], required_inputs: [] }
}

fn on_start(me, ctx) {
    this.checks = [];
    this.wait = 0.0;
    this.worst = ();       // largest angle between camera and straight down, first second
    this.under = ();       // where the CubeSat was first seen
    this.at = -1;          // which rate is being measured; -1 while settling
    this.from = ();
    this.done = false;
}

fn sample() {
    let c = clock_snapshot();
    let o = cubesat_checks::outputs("OrbitInfo", ["period_min", "semi_major_axis_km"]);
    #{ jd: c.celestial_epoch_jd, sim: c.world_sim_s, rate: c.celestial_rate,
       step: c.celestial_delta_s, period: o.period_min, sma: o.semi_major_axis_km }
}

// Angle between the camera (-Y of the body) and Earth's direction, both in the
// CubeSat's parent frame, straight from the attitude and not from the goal.
fn off_nadir() {
    if clock_snapshot().world_sim_s <= 0.0 { return (); }  // the sight line reports after the first step
    let q = cubesat_checks::outputs("Attitude", ["q_x", "q_y", "q_z", "q_w"]);
    let e = cubesat_checks::outputs("Surroundings/ToEarth", ["direction_x", "direction_y", "direction_z"]);
    let up = qrot([q.q_x, q.q_y, q.q_z, q.q_w], [0.0, 1.0, 0.0]);
    let cosine = -(up[0] * e.direction_x + up[1] * e.direction_y + up[2] * e.direction_z);
    acos(if cosine > 1.0 { 1.0 } else { cosine }) * 57.29578
}

fn on_tick(me, ctx) {
    if this.done { return; }
    this.wait += dt();
    let rates = [16.0, 1.0, 1000.0, 10000.0, 100000.0];
    if this.at < 0 {
        this.worst = cubesat_checks::higher(this.worst, off_nadir());
        if this.under == () {
            let o = cubesat_checks::outputs("OrbitInfo", ["mission_time_h", "latitude_deg", "longitude_deg"]);
            if o.mission_time_h != () && o.mission_time_h > 0.0 { this.under = o; }
        }
        if this.wait < 1.0 { return; }
        let now = sample();
        this.checks.push(t_true(now.rate == 16.0, "the twin opens at 16x: " + now.rate));
        let started = (now.jd - START_EPOCH_JD) * 86400.0;
        this.checks.push(t_true(started >= 0.0 && started < 60.0,
            "and at 21 Dec 2026 12:00 TDB: " + started + " s later"));
        let u = this.under;    // in 4 s it moves a quarter of a degree south and under one west
        this.checks.push(t_true(u != () && u.mission_time_h * 3600.0 < 4.0
            && abs(u.latitude_deg - START_LATITUDE_DEG) < 0.5 && abs(u.longitude_deg - START_LONGITUDE_DEG) < 1.5,
            "over the Weddell Sea, 73.1 S 48.4 W: " + u));
        this.checks.push(t_true(this.worst != () && this.worst < 1.0, "the camera looks at Earth from the start, within 1 deg: " + this.worst));
        this.at = 0; this.from = now; this.wait = 0.0;
        return;
    }
    if this.from == () && this.wait >= 0.0 { this.from = sample(); }
    if this.wait < 2.0 { return; }
    let now = sample();
    let rate = rates[this.at];
    let measured = (now.jd - this.from.jd) * 86400.0 / (now.sim - this.from.sim);
    this.checks.push(t_true(measured > rate * 0.98 && measured < rate * 1.02,
        "at " + rate + "x the orbit clock advances " + measured + " s a second"));
    this.checks.push(t_true(cubesat_checks::within(now.step * 60.0 / rate, 0.98, 1.02),
        "one step covers a sixtieth of that: " + now.step + " s"));
    this.checks.push(t_true(cubesat_checks::outputs("Attitude", ["q_w"]).q_w.is_finite(), "the models run at this rate"));
    this.checks.push(t_true(cubesat_checks::within(now.period * 60.0, PERIOD_S - 5.0, PERIOD_S + 5.0),
        "the orbit's period is still 95.65 min: " + now.period));
    this.at += 1;
    if this.at < rates.len() {
        cmd("SetCelestialClock", #{ scale: rates[this.at] });
    } else {
        let refused = cmd("SetCelestialClock", #{ scale: 200000.0 });
        this.checks.push(t_true(!refused.ok, "200000x is refused: " + refused));
        this.checks.push(t_true(clock_snapshot().celestial_rate == 100000.0, "and the rate stays as it was"));
        this.done = true;
        report_verdict(this.checks, "CUBESAT TIME RATES", "CUBESAT_TIME");
        return;
    }
    // Measure from a few steps after the change.
    this.wait = -0.1;
    this.from = ();
}
