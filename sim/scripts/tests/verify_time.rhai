// Verification `CubeSat::TimeRates`. The twin starts at its stated epoch and
// speed, over the right place on Earth, with the camera already on it; at every
// speed the orbit clock advances at the rate asked for, the CubeSat flies as far
// along its orbit as that clock says, the orbit keeps its size and the camera
// stays on Earth; a rate past the limit is refused and changes nothing. Then the panel's speed buttons are
// pressed one after another: the CubeSat may not turn when the speed changes.
const START_EPOCH_JD = 2461396.0;
const PERIOD_S = 5739.0;
// From one equator crossing to the next, with the drift from Earth's flattening
// (J2), from the elements in the scene and worked out apart from the twin.
const NODAL_PERIOD_S = 5746.35;
// Under the CubeSat at the epoch, from the elements in the scene by Kepler's
// equation and sidereal time, worked out apart from the twin: 73.13 S 48.38 W,
// over the Weddell Sea.
const START_LATITUDE_DEG = -73.13;
const START_LONGITUDE_DEG = -48.38;
// The camera takes photos up to 30 deg from straight down (offNadirMax_deg).
const CAMERA_LIMIT_DEG = 30.0;
// The panel's buttons and their rates, with every slowdown from 1000x. The first
// one lets the attitude settle after 100 000x.
fn buttons() {
    [["fastest", 1000.0], ["slow", 1.0], ["fastest", 1000.0], ["normal", 16.0], ["fastest", 1000.0], ["fast", 60.0],
     ["fastest", 1000.0], ["faster", 300.0], ["slow", 1.0]]
}
const TURN_LIMIT_DEG = 0.1;
const STEPS_PER_BUTTON = 40;

fn simulation_dependencies(me, ctx) {
    let orbit = find_path("/CubeSatLeo/CubeSat/OrbitInfo");
    let attitude = find_path("/CubeSatLeo/CubeSat/Attitude");
    let payload = find_path("/CubeSatLeo/CubeSat/Payload");
    let flown = find_path("/CubeSatLeo/CubeSat/Orbit");
    #{ modelica_entities: [orbit, attitude, payload, flown], entity_reads: [orbit, attitude, payload, flown, find_path("/CubeSatLeo/CubeSat"), find_path("/CubeSatLeo/CubeSat/Body/SunSensing/ToEarth"), find_path("/CubeSatLeo/CubeSat/Surroundings/ToEarth")], entity_writes: [],
       query_reads: ["ReadPorts"], required_inputs: [] }
}

fn on_start(me, ctx) {
    this.checks = [];
    this.wait = 0.0;
    this.worst = ();       // largest angle between camera and straight down, first second
    this.under = ();       // where the CubeSat was first seen
    this.at = -1;          // which rate is being measured; -1 while settling
    this.from = ();
    this.off = 0.0;        // largest angle the camera saw at this rate
    this.step = ();        // shortest step the sky clock took at this rate
    this.button = -1;      // which button is being checked; -1 before them
    this.steps = 0;        // since that button took effect, or while waiting for it
    this.pressed = false;  // the button's rate has arrived
    this.seen = ();        // Earth's direction when it was pressed
    this.done = false;
}

fn sample() {
    let c = clock_snapshot();
    let o = cubesat_checks::outputs("OrbitInfo", ["period_min", "semi_major_axis_km"]);
    let p = cubesat_checks::outputs("Orbit", ["position_x", "position_y", "position_z"]);
    #{ jd: c.celestial_epoch_jd, sim: c.world_sim_s, rate: c.celestial_rate,
       period: o.period_min, sma: o.semi_major_axis_km,
       sky_s: read_ports(find("/CubeSatLeo/CubeSat"), ["celestial_time_s"]).ports[0].value,
       place: vnorm([p.position_x, p.position_y, p.position_z]) }
}

// Degrees between two places on the orbit, 0 to 180: seen, and by the sky clock.
fn seen_angle(a, b) { 2.0 * asin(min(1.0, vlen(vsub(b.place, a.place)) / 2.0)) * 57.29578 }
fn due_angle(a, b) {
    let turned = (b.sky_s - a.sky_s) / NODAL_PERIOD_S * 360.0 % 360.0;
    min(turned, 360.0 - turned)
}

// Angle between the camera (-Y of the body) and Earth's direction, both in the
// CubeSat's parent frame, straight from the attitude and not from the goal.
fn off_nadir() {
    if clock_snapshot().world_sim_s <= 0.0 { return (); }  // the sight line reports after the first step
    let q = cubesat_checks::outputs("Attitude", ["q_x", "q_y", "q_z", "q_w"]);
    let e = cubesat_checks::outputs("Surroundings/ToEarth", ["direction_x", "direction_y", "direction_z"]);
    let up = qrot([q.q_x, q.q_y, q.q_z, q.q_w], [0.0, 1.0, 0.0]);
    vlen(vadd(up, [e.direction_x, e.direction_y, e.direction_z])) * 57.29578  // small angles
}

// What the camera sees: its angle from straight down, from the CubeSat's own sensors.
fn camera_off() { cubesat_checks::outputs("Payload", ["off_nadir_deg"]).off_nadir_deg }

// Earth's direction in the CubeSat's own axes, from its sensors: it moves only when
// the CubeSat turns against Earth.
fn earth_seen() {
    let e = cubesat_checks::outputs("Body/SunSensing/ToEarth", ["direction_x", "direction_y", "direction_z"]);
    [e.direction_x, e.direction_y, e.direction_z]
}

// Press the buttons and watch how far the CubeSat turns, in every step from the
// press on. A press takes effect at the next frame, some steps later. The first
// button only lets the attitude settle after 100 000x.
fn press_buttons() {
    let buttons = buttons();
    if this.button >= 0 {
        let button = buttons[this.button];
        this.steps += 1;
        if !this.pressed && read_ports(find("/CubeSatLeo/CubeSat"), ["celestial_rate"]).ports[0].value == button[1] {
            this.pressed = true; this.steps = 0;
        }
        this.off = cubesat_checks::higher(this.off, vlen(vsub(earth_seen(), this.seen)) * 57.29578);  // small angles
        if this.steps < STEPS_PER_BUTTON { return; }
        if this.button > 0 {
            this.checks.push(t_true(this.pressed && this.off < TURN_LIMIT_DEG, "the button for " + button[1]
                + "x turns the CubeSat by less than 0.1 deg: " + this.off));
        }
    }
    this.button += 1; this.steps = 0; this.off = 0.0; this.pressed = false; this.seen = earth_seen();
    if this.button < buttons.len() {
        emit("runtime.ui.action", #{ action: "cubesat." + buttons[this.button][0], parameters: #{} });
        return;
    }
    this.done = true;
    report_verdict(this.checks, "CUBESAT TIME RATES", "CUBESAT_TIME");
}

fn on_tick(me, ctx) {
    if this.done { return; }
    if this.at >= 5 { this.press_buttons(); return; }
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
    if this.wait >= 0.0 {
        this.off = cubesat_checks::higher(this.off, camera_off());
        // The hook can run twice for one moment, or find the clock several steps on.
        let step = clock_snapshot().celestial_delta_s;
        if step > 0.0 { this.step = cubesat_checks::lower(this.step, step); }
    }
    if this.wait < 2.0 { return; }
    let now = sample();
    let rate = rates[this.at];
    let measured = (now.jd - this.from.jd) * 86400.0 / (now.sim - this.from.sim);
    this.checks.push(t_true(measured > rate * 0.98 && measured < rate * 1.02,
        "at " + rate + "x the orbit clock advances " + measured + " s a second"));
    this.checks.push(t_true(this.step != () && cubesat_checks::within(this.step * 60.0 / rate, 0.98, 1.02),
        "one step covers a sixtieth of that: " + this.step + " s"));
    this.checks.push(t_true(cubesat_checks::outputs("Attitude", ["q_w"]).q_w.is_finite(), "the models run at this rate"));
    this.checks.push(t_true(cubesat_checks::within(now.period * 60.0, PERIOD_S - 5.0, PERIOD_S + 5.0),
        "the orbit's size still gives a period of 95.65 min: " + now.period));
    // The orbit is not quite a circle, and its plane turns a degree a day.
    let seen = seen_angle(this.from, now);
    let due = due_angle(this.from, now);
    this.checks.push(t_true(abs(seen - due) < 0.3 + (now.sky_s - this.from.sky_s) / 86400.0,
        "and the CubeSat flies as far as the sky clock says: " + seen + " of " + due + " deg"));
    this.checks.push(t_true(this.off < CAMERA_LIMIT_DEG, "and the camera stays on Earth: " + this.off + " deg off"));
    this.off = 0.0;
    this.step = ();
    this.at += 1;
    if this.at < rates.len() {
        cmd("SetCelestialClock", #{ scale: rates[this.at] });
    } else {
        let refused = cmd("SetCelestialClock", #{ scale: 200000.0 });
        this.checks.push(t_true(!refused.ok, "200000x is refused: " + refused));
        this.checks.push(t_true(clock_snapshot().celestial_rate == 100000.0, "and the rate stays as it was"));
        this.wait = 0.0;
        return;
    }
    // Measure from a few steps after the change.
    this.wait = -0.1;
    this.from = ();
}
