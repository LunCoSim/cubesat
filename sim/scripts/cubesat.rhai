// @timing presentation
// Guidance (where the CubeSat points), the camera and the buttons of the
// twin's panel. The orbit, attitude control, power, payload, thermal, ground
// stations and radio are Modelica models in sim/models, wired in the scene.
const SPEED = 16.0;
const SAT = "/CubeSatLeo/CubeSat";
// The follow camera: 2.3 m off, a little above and to the side, horizon level.
const FRAMING = #{ mode: "stabilized", distance_m: 2.3, height_m: 0.0, yaw_rad: 0.6, pitch_rad: -0.3 };
const STEPS_PER_S = 60.0;     // simulation steps in a second at 1x
const EPOCH_JD = 2461396.0;   // start of the mission, 21 Dec 2026 12:00 TDB

// Quaternion [x, y, z, w] of the frame whose axes are the unit vectors x, y, z.
fn frame(x, y, z) {
    let t = x[0] + y[1] + z[2];
    if t > 0.0 {
        let s = 2.0 * sqrt(t + 1.0);
        return [(y[2] - z[1]) / s, (z[0] - x[2]) / s, (x[1] - y[0]) / s, 0.25 * s];
    }
    if x[0] > y[1] && x[0] > z[2] {
        let s = 2.0 * sqrt(1.0 + x[0] - y[1] - z[2]);
        return [0.25 * s, (y[0] + x[1]) / s, (z[0] + x[2]) / s, (y[2] - z[1]) / s];
    }
    if y[1] > z[2] {
        let s = 2.0 * sqrt(1.0 + y[1] - x[0] - z[2]);
        return [(y[0] + x[1]) / s, 0.25 * s, (z[1] + y[2]) / s, (z[0] - x[2]) / s];
    }
    let s = 2.0 * sqrt(1.0 + z[2] - x[0] - y[1]);
    [(z[0] + x[2]) / s, (z[1] + y[2]) / s, 0.25 * s, (x[1] - y[0]) / s]
}

// Frame with +Y along `up` and +X as close as possible to `side`.
fn pointing(up, side) {
    let x = vnorm(vsub(side, vscale(up, vdot(side, up))));
    frame(x, up, vcross(x, up))
}

fn direction(prim, names) {
    let values = #{};
    for port in read_ports(prim, names).ports { values[port.name] = port.value; }
    let v = [];
    for name in names {
        let value = values[name];
        if value == () { return (); }
        v.push(value);
    }
    if vlen(v) < 0.5 { () } else { vnorm(v) }
}

fn check(what, reply) {
    if reply.ok != true { notify_kind(what + " rejected: " + reply.to_string(), "error"); }
}

// Unit vector to the Sun in the CubeSat's parent-aligned axes, from the sunlight itself.
fn sun_direction() {
    let light = qrot(world_rotation_quat(find("/CubeSatLeo/Sun")), [0.0, 0.0, 1.0]);
    qrot(quat_inverse(world_rotation_quat(find(SAT))), light)
}

// Date, time since the start and the orbit count, once per shown second.
fn show_clock() {
    if is_unattended() { return; }
    let jd = clock_snapshot().celestial_epoch_jd;
    if jd == () { return; }
    // The sky clock counts TDB; UTC is 69.184 s behind it.
    let utc = calendar(jd - 69.184 / 86400.0);
    if utc == this.clock { return; }
    this.clock = utc;
    let s = ((jd - EPOCH_JD) * 86400.0).to_int();
    let met = if s < 0 { "-" } else { `T+ ${s / 86400} d ${two((s / 3600) % 24)}:${two((s / 60) % 60)}:${two(s % 60)}` };
    let info = #{};
    for port in read_ports(find(SAT + "/OrbitInfo"), ["orbit_number", "ltdn_h"]).ports { info[port.name] = port.value; }
    let orbit = if info.orbit_number == () { "-" } else { "" + info.orbit_number.to_int() };
    let ltdn = if info.ltdn_h == () { "-" } else {
        let m = (info.ltdn_h * 60.0).round().to_int();
        `${m / 60}:${if m % 60 < 10 { "0" } else { "" }}${m % 60}`
    };
    check("Clock text", cmd("SetRuntimeUiValues", #{ namespace: "cubesat", values: #{
        utc: #{ Text: utc }, met: #{ Text: met }, orbit: #{ Text: orbit } } }));
    check("Orbit text", cmd("SetRuntimeUiValues", #{ namespace: "orbit", values: #{ ltdn: #{ Text: ltdn } } }));
}

// How much orbit time one simulation step covers, and what that still shows.
// The Sun sets over about 8 s of orbit time and an orbit lasts about 5740 s;
// ten steps across either draw it well.
fn show_step() {
    if is_unattended() { return; }
    if this.rate == () || this.rate <= 0.0 { return; }
    let step = this.rate / STEPS_PER_S;
    let size = if step < 10.0 { (step * 100.0).round() / 100.0 } else { step.round() };
    let detail = if step <= 0.8 { "eclipse edges smooth" }
        else if step <= 8.0 { "eclipse edges coarse" }
        else if step <= 574.0 { "eclipse edges skipped" }
        else { "too coarse for one orbit" };
    let shown = `${size} s a step, ${detail}`;
    if shown == this.step { return; }
    this.step = shown;
    check("Step text", cmd("SetRuntimeUiValues", #{ namespace: "cubesat", values: #{ step: #{ Text: shown } } }));
}

// Seconds between camera images (the payload model prices each one).
fn set_interval(seconds) {
    write_ports(find(SAT + "/Payload"), [["sample_interval_s", seconds]]);
    this.interval = seconds;
    this.shown = "";
}

// Readings this orbit and in all, and the lowest battery so far.
fn show_counts() {
    if is_unattended() { return; }
    let p = #{};
    for port in read_ports(find(SAT + "/Power"), ["battery_percent"]).ports { p[port.name] = port.value; }
    for port in read_ports(find(SAT + "/Payload"), ["measurements"]).ports { p[port.name] = port.value; }
    let orbit = read_ports(find(SAT + "/OrbitInfo"), ["orbit_number"]).ports[0].value;
    if p.measurements == () || p.battery_percent == () || orbit == () { return; }
    let total = p.measurements.floor().to_int();
    if orbit != this.orbit { this.orbit = orbit; this.orbit_start = total; }
    if this.lowest == () || p.battery_percent < this.lowest { this.lowest = p.battery_percent; }
    let lowest = (this.lowest * 10.0).round() / 10.0;
    let shown = `${total}/${lowest}`;
    if shown == this.counts { return; }
    this.counts = shown;
    check("Counts", cmd("SetRuntimeUiValues", #{ namespace: "cubesat", values: #{
        readings_orbit: #{ Number: total - this.orbit_start }, readings_total: #{ Number: total },
        battery_low: #{ Number: lowest } } }));
}

// The ground stations, in the order the radio model numbers them from 1.
fn stations() { ["Svalbard", "Troll", "Inuvik"] }

// Ground station passes: count them and time the current or the last one.
fn show_passes() {
    if is_unattended() { return; }
    let c = #{};
    for port in read_ports(find(SAT + "/Comms"), ["in_contact", "station"]).ports { c[port.name] = port.value; }
    let index = if c.station == () { 0 } else { c.station.round().to_int() };
    let station = if index >= 1 && index <= stations().len() { stations()[index - 1] } else { "in contact" };
    let c = c.in_contact;
    let jd = clock_snapshot().celestial_epoch_jd;
    if c == () || jd == () { return; }
    let now = c > 0.5;
    if now && !this.contact { this.passes += 1; this.aos = jd; }
    if !now && this.contact && this.aos != () {
        this.last_pass = `last ${((jd - this.aos) * 1440.0 * 10.0).round() / 10.0} min`;
    }
    this.contact = now;
    let state = if now {
        let s = ((jd - this.aos) * 86400.0).to_int();
        `${station} ${s / 60}:${two(s % 60)}`
    } else if this.last_pass == "" { "none yet" } else { this.last_pass };
    if state == this.pass_shown { return; }
    this.pass_shown = state;
    check("Pass text", cmd("SetRuntimeUiValues", #{ namespace: "link", values: #{
        contact: #{ Text: state }, passes: #{ Number: this.passes } } }));
}

// On the globe, the station the radio sends to turns green. The lines to the
// stations in view are the scene's links and need no help.
fn show_receiver() {
    let c = #{};
    for port in read_ports(find(SAT + "/Comms"), ["station", "sending"]).ports { c[port.name] = port.value; }
    if c.station == () || c.sending == () { return; }
    let receiver = if c.sending > 0.0 { c.station.round().to_int() } else { 0 };
    if receiver == this.receiver { return; }
    this.receiver = receiver;
    let batches = [];
    let names = stations();
    for i in 0..names.len() {
        let marker = find("/CubeSatLeo/GroundStations/" + names[i] + "/Receiving");
        batches.push(#{ target: marker, writes: [#{ property: "visibility", value: #{ Bool: #{ value: i + 1 == receiver } } }] });
    }
    check("Receiving station", cmd("SetSceneView", #{ batches: batches }));
}

fn aim_at(goal) {
    write_ports(find(SAT + "/Attitude"), [["goal_x", goal[0]], ["goal_y", goal[1]], ["goal_z", goal[2]], ["goal_w", goal[3]]]);
}

fn set_speed(speed) { check("Sky clock rate", cmd("SetCelestialClock", #{ scale: speed })); }
fn view(camera) { check("Camera", cmd("SetActiveCamera", #{ name: camera })); }

// The avatar camera flies with the CubeSat: Earth below, the mouse looks around.
fn follow() {
    view("Avatar");
    check("Follow", cmd("FollowTarget", #{ target: find(SAT) }));
    check("Framing", cmd("SetCameraFollow", FRAMING));
}

// The whole Earth, the orbit line and the CubeSat as a dot. The avatar starts
// where EarthCam is, 20 000 km out, and orbits Earth from there: the mouse
// turns the view, the wheel zooms in to the CubeSat's height or out past the Moon.
fn earth_view() {
    check("Earth view", cmd("MoveAvatarToCamera", #{ camera: find("/CubeSatLeo/EarthCam") }));
    view("Avatar");
    this.aim = 0;          // focus on Earth once the avatar is out there
}

// The three readout panels share one place on the left; one shows at a time.
fn show_panel(shown) {
    for id in ["orbit", "data", "link"] {
        check("Panel", cmd("SetRuntimeHudVisibility", #{ id: id, visible: id == shown }));
    }
}

fn two(n) { if n < 10 { "0" + n } else { "" + n } }

// Calendar date and time of a Julian date, to the second (Meeus, ch. 7).
fn calendar(jd) {
    let z = floor(jd + 0.5);
    let f = jd + 0.5 - z;
    let alpha = floor((z - 1867216.25) / 36524.25);
    let a = z + 1.0 + alpha - floor(alpha / 4.0);
    let b = a + 1524.0;
    let c = floor((b - 122.1) / 365.25);
    let d = floor(365.25 * c);
    let e = floor((b - d) / 30.6001);
    let day = (b - d - floor(30.6001 * e)).to_int();
    let month = if e < 14.0 { e - 1.0 } else { e - 13.0 };
    let year = if month > 2.0 { c - 4716.0 } else { c - 4715.0 };
    let s = (f * 86400.0).to_int();
    `${year.to_int()}-${two(month.to_int())}-${two(day)} ${two(s / 3600)}:${two((s / 60) % 60)}:${two(s % 60)}`
}

fn on_start(me, ctx) {
    this.side = ();        // orbit normal, found from the motion of Earth's direction
    this.up = ();
    this.rate = ();
    this.target = "earth";  // nadir pointing: the camera looks straight down
    this.shown = "";
    this.opening = 0;      // frames while the opening view is set; -1 once it is
    this.aim = -1;         // frames since the Earth view was asked for; -1 when done
    this.panels = 0;       // frames while the first readout panel is chosen; -1 once it is
    this.clock = "";
    this.step = "";        // the step-size line of the panel
    this.interval = 30.0;  // seconds between readings
    this.orbit = ();       // orbit number the counters started on
    this.orbit_start = 0;  // readings when this orbit began
    this.lowest = ();      // lowest battery so far, %
    this.counts = "";
    this.contact = false;  // the ground station sees the CubeSat
    this.passes = 0;
    this.receiver = ();    // number of the station shown as receiving, 0 for none
    this.aos = ();         // Julian date the current pass began
    this.last_pass = "";
    this.pass_shown = "";
    subscribe("runtime.ui.action");
    set_speed(SPEED);
}

fn on_tick(me, ctx) {
    let rate = clock_snapshot().celestial_rate;
    if rate != () && rate != this.rate {
        // The models integrate orbit time, so they need the sky clock's speed.
        for name in ["Attitude", "Power", "Payload", "Thermal", "Comms"] { write_ports(find(SAT + "/" + name), [["clock_rate", rate]]); }
        this.rate = rate;
    }
    // Like the view below, the panels arrive late and say nothing back.
    if this.panels >= 0 && !is_unattended() {
        this.panels += 1;
        if this.panels % 30 == 0 { show_panel("orbit"); }
        if this.panels >= 360 { this.panels = -1; }
    }
    if this.opening >= 0 && !is_unattended() {
        // The window and the avatar arrive a little after this program starts
        // and say nothing back: ask for the follow view a few times while the
        // scene opens, and stop at once when the user picks a view.
        this.opening += 1;
        if this.opening % 90 == 0 { follow(); }
        if this.opening >= 360 { this.opening = -1; }
    }
    if this.aim >= 0 {
        this.aim += 1;
        if this.aim == 10 {
            check("Earth focus", cmd("FocusTarget", #{ target: find("/CubeSatLeo/SolarSystem/Earth") }));
            this.aim = -1;
        }
    }
    this.show_clock();
    this.show_step();
    this.show_counts();
    this.show_passes();
    this.show_receiver();
    let light = read_ports(find(SAT + "/Power"), ["sunlight_percent"]).ports[0].value;
    let light = if light == () { "" } else if light > 99.0 { "sunlight" }
        else if light < 1.0 { "Earth's shadow" } else { "partial shadow" };
    let shown = this.target + this.rate + light + this.interval;
    if shown != this.shown && !is_unattended() {
        let pointing = if this.target == "sun" { "panels to the Sun" } else { "camera to Earth (nadir)" };
        check("Panel text", cmd("SetRuntimeUiValues", #{ namespace: "cubesat", values: #{
            light: #{ Text: light }, pointing: #{ Text: pointing }, speed: #{ Number: this.rate },
            interval: #{ Number: this.interval } } }));
        this.shown = shown;
    }

    // The attitude model turns the body.
    let q = #{};
    for port in read_ports(find(SAT + "/Attitude"), ["q_x", "q_y", "q_z", "q_w"]).ports { q[port.name] = port.value; }
    if q.q_x == () || q.q_y == () || q.q_z == () || q.q_w == () { return; }
    let attitude = [q.q_x, q.q_y, q.q_z, q.q_w];
    set_local_rotation(find(SAT + "/Body"), attitude);
    // It starts pointed at Earth: hold that until the flight direction is known.
    if this.side == () { aim_at(attitude); }

    let earth = direction(find(SAT + "/Surroundings/ToEarth"), ["direction_x", "direction_y", "direction_z"]);
    if earth == () { return; }
    let up = vscale(earth, -1.0);
    if this.up == () { this.up = up; return; }
    let moved = vlen(vsub(up, this.up));
    if moved > 0.0005 {
        // A large step is a jump of the clock, not a flight direction.
        if moved < 0.1 {
            let side = vnorm(vcross(this.up, up));
            this.side = if this.side == () { side } else { vnorm(vadd(this.side, vscale(side, 0.1))) };
        }
        this.up = up;
    }
    if this.side == () { return; }

    // Guidance. Sun: panels (+Y) to the Sun. Earth: the camera (-Y) straight
    // down, which turns the CubeSat once per orbit. In both, X stays on the
    // orbit normal. The attitude model turns there with its wheels.
    let goal = pointing(if this.target == "sun" { sun_direction() } else { up }, this.side);
    aim_at(goal);
}

fn on_event(me, evt, ctx) {
    if evt.name != "runtime.ui.action" { return; }
    // The user is in charge of the panels or of the view now.
    if evt.value.action.starts_with("panel.") { this.panels = -1; } else { this.opening = -1; }
    switch evt.value.action {
        "cubesat.sun" => this.target = "sun",
        "cubesat.earth" => this.target = "earth",
        "panel.orbit" => { show_panel("orbit"); },
        "panel.data" => { show_panel("data"); },
        "panel.link" => { show_panel("link"); },
        "cubesat.slow" => set_speed(1.0),
        "cubesat.normal" => set_speed(SPEED),
        "cubesat.fast" => set_speed(60.0),
        "cubesat.faster" => set_speed(300.0),
        "cubesat.fastest" => set_speed(1000.0),
        "cubesat.follow" => follow(),
        "cubesat.orbit" => this.earth_view(),
        "cubesat.every5" => this.set_interval(5.0),
        "cubesat.every10" => this.set_interval(10.0),
        "cubesat.every30" => this.set_interval(30.0),
        "cubesat.every60" => this.set_interval(60.0),
        _ => {}
    }
}
