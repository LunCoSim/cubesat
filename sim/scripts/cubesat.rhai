// @timing presentation
// The camera, the buttons and the texts of the twin's panels. Where the CubeSat
// points is set in every simulation step by `guidance.rhai`. The orbit, attitude control, power, payload, thermal, ground
// stations and radio are Modelica models in sim/models, wired in the scene.
const SPEED = 16.0;
const SAT = "/CubeSatLeo/CubeSat";
// The follow camera: 2.3 m off, a little above and to the side, horizon level.
const FRAMING = #{ mode: "stabilized", distance_m: 2.3, height_m: 0.0, yaw_rad: 0.6, pitch_rad: -0.3 };
const STEPS_PER_S = 60.0;     // simulation steps in a second at 1x
const EPOCH_JD = 2461396.0;   // start of the mission, 21 Dec 2026 12:00 TDB

fn check(what, reply) {
    if reply.ok != true { notify_kind(what + " rejected: " + reply.to_string(), "error"); }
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

// The station the antenna's shortest link goes to: the one the radio uses. Its
// name is in the path of the link's far end: a placed station sits under Earth,
// so it is not among the children of GroundStations.
fn station_in_use() {
    let graph = links();
    let antenna = link_ids(graph, find(SAT + "/Antenna"));
    let nearest = ();
    for edge in graph.edges {
        let peer = if edge.a in antenna { edge.b } else if edge.b in antenna { edge.a } else { continue; };
        if nearest == () || edge.range_m < nearest.range_m { nearest = #{ node: peer, range_m: edge.range_m }; }
    }
    if nearest == () { return "in contact"; }
    usd_path(nearest.node).split("/")[3]
}

// Ground station passes: count them, time the current or the last one, and say
// how much data it brought down.
fn show_passes() {
    if is_unattended() { return; }
    let radio = #{};
    for port in read_ports(find(SAT + "/Comms"), ["in_contact", "sent_MB"]).ports { radio[port.name] = port.value; }
    let jd = clock_snapshot().celestial_epoch_jd;
    if radio.in_contact == () || radio.sent_MB == () || jd == () { return; }
    let now = radio.in_contact > 0.5;
    if now && !this.contact {
        this.passes += 1;
        this.aos = jd;
        // The total before the link came up: at a high rate this first look
        // already holds the data of a step or more.
        this.pass_start_MB = this.sent_MB;
    }
    if now || this.contact { this.pass_MB = radio.sent_MB - this.pass_start_MB; }
    this.sent_MB = radio.sent_MB;
    if !now && this.contact && this.aos != () {
        this.last_pass = `last ${((jd - this.aos) * 1440.0 * 10.0).round() / 10.0} min`;
    }
    this.contact = now;
    let state = if now {
        let s = ((jd - this.aos) * 86400.0).to_int();
        `${station_in_use()} ${s / 60}:${two(s % 60)}`
    } else if this.last_pass == "" { "none yet" } else { this.last_pass };
    let data = if this.passes == 0 { "-" } else { `${(this.pass_MB * 10.0).round() / 10.0} MB` };
    let shown = `${state}/${data}`;
    if shown == this.pass_shown { return; }
    this.pass_shown = shown;
    check("Pass text", cmd("SetRuntimeUiValues", #{ namespace: "link", values: #{
        contact: #{ Text: state }, pass_data: #{ Text: data }, passes: #{ Number: this.passes } } }));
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
// where EarthCam is and moves out until Earth fits, about 42 000 km up: the mouse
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
    this.rate = ();
    this.target = "earth";  // the attitude mode shown; `guidance.rhai` flies it
    this.shown = "";
    this.opened = false;   // the opening view and panel are set
    this.loaded_at = clock_snapshot().world_sim_s;
    this.aim = -1;         // frames since the Earth view was asked for; -1 when done
    this.clock = "";
    this.step = "";        // the step-size line of the panel
    this.interval = 30.0;  // seconds between readings
    this.orbit = ();       // orbit number the counters started on
    this.orbit_start = 0;  // readings when this orbit began
    this.lowest = ();      // lowest battery so far, %
    this.counts = "";
    this.contact = false;  // the ground station sees the CubeSat
    this.passes = 0;
    this.aos = ();         // Julian date the current pass began
    this.last_pass = "";
    this.sent_MB = 0.0;        // sent in all, when last looked at
    this.pass_start_MB = 0.0;  // sent before the current pass
    this.pass_MB = 0.0;        // sent in the current or the last pass
    this.pass_shown = "";
    subscribe("runtime.ui.action");
    set_speed(SPEED);
}

fn on_tick(me, ctx) {
    let rate = clock_snapshot().celestial_rate;
    if rate != () { this.rate = rate; }
    // This program follows the window's time, which runs while the scene loads.
    // The simulation's clock starts once the window has drawn the whole scene:
    // then the camera and the panels are there to be set.
    if !this.opened && clock_snapshot().world_sim_s > this.loaded_at {
        this.opened = true;
        if !is_unattended() { show_panel("orbit"); follow(); }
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
}

fn on_event(me, evt, ctx) {
    if evt.name != "runtime.ui.action" { return; }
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
