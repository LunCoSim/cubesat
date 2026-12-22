// Verifications `CubeSat::OrbitMatchesGmat` and `CubeSat::TwoBodyMatchesGmat`.
// Fly the twin's orbit for seven days next to the same orbit from NASA's GMAT
// R2026a, saved in tools/gmat_results.rhai (tools/gmat/README.md tells how it was made).
//
// The first day runs at 480x, 8 s a step, and also compares Earth's turning,
// passes and shadow; the other six, and all seven without J2, run at 6000x.
// With the scene's own J2 the limit is 10 km plus 4 km a day: the twin's orbit
// has J2's steady drift but not the wobble of a few km within an orbit, nor the
// second-order drift. With J2 at 0 both solve the same equations: 1 m.
//
// A GMAT run with the full forces (gravity to 20 x 20, Sun, Moon, drag, light
// pressure) is reported without a limit: it shows what the twin leaves out.
const DAY = 86400.0;
const DAYS = 7.0;
const SAMPLE_S = 1800.0;   // between GMAT's samples; its printed dates are rounded to 0.1 ms
const STATIONS = ["Svalbard", "Troll", "Inuvik"];
const PASS_S = 30.0;       // a 0.2 deg rounder Earth in the link kernel, and 8 s a step
const SHORTEST_S = 180.0;  // a lower, shorter pass moves by more than that
const SHADOW_S = 15.0;
const UTC_START = 43130.816;  // the epoch 2026-12-21 12:00 TDB in seconds of that UTC day
const TURN_KM = 2.0;       // mean against apparent sidereal time: about 0.5 km
const TURN_DEG_S = 0.0041780746;
const DEG = 0.017453292519943295;
const MU = 3.986004418e14;

fn simulation_dependencies(me, ctx) {
    let ids = [];
    for name in ["Orbit", "OrbitInfo", "Power"] { ids.push(find_path("/CubeSatLeo/CubeSat/" + name)); }
    let nodes = [find_path("/CubeSatLeo/CubeSat/Antenna")];
    for name in STATIONS { nodes.push(find_path("/CubeSatLeo/GroundStations/" + name)); }
    #{ modelica_entities: ids, entity_reads: ids + nodes, entity_writes: [],
       query_reads: ["ReadPorts", "Links", "QueryUsdPrim"], required_inputs: [] }
}

fn on_start(me, ctx) {
    let orbit = query("QueryUsdPrim", #{ path: "/CubeSatLeo/CubeSat/Orbit", attrs: ["parameters:j2", "parameters:epoch_s"] }).attrs;
    this.two_body = orbit["parameters:j2"] == 0.0;
    this.epoch = orbit["parameters:epoch_s"];
    this.gmat = if this.two_body { #{ two_body: track(gmat_results::two_body()) } }
        else { #{ j2: track(gmat_results::j2()), full: track(gmat_results::full()) } };
    this.before = ();      // the step before
    this.next = 0;         // GMAT sample to meet
    this.off = #{ two_body: #{}, j2: #{}, full: #{} };  // per case and day: largest radial, along-track, cross-track and total distance, speed
    this.turn_km = 0.0;    // at the equator
    this.up = #{}; this.passes = #{};
    for name in STATIONS { this.passes[name] = []; }
    this.shadows = []; this.dark = ();
    this.fast = false;
    this.done = false;
}

fn words(line) { line.split().filter(|w| w != "") }

// Rows of numbers of a GMAT report: day, position km, velocity km/s, latitude, longitude.
fn track(text) {
    let rows = [];
    for line in text.split("\n") {
        let w = words(line);
        if w.len() < 9 || w[0].starts_with("Sat") { continue; }
        rows.push(w.map(|v| parse_float(v)));
    }
    rows
}

// Seconds after the epoch of GMAT's "21 Dec 2026 12:47:40.912" (UTC).
fn seconds(day, clock) {
    let hms = clock.split(":");
    (parse_int(day) - 21) * DAY + parse_int(hms[0]) * 3600.0 + parse_int(hms[1]) * 60.0 + parse_float(hms[2]) - UTC_START
}

// Start and end of each event in a GMAT event report.
fn events(text, kind) {
    let found = [];
    for line in text.split("\n") {
        let w = words(line);
        if w.len() < 9 || w[1] != "Dec" || (kind != "" && !(kind in w)) { continue; }
        found.push([seconds(w[0], w[3]), seconds(w[4], w[7])]);
    }
    found
}

// GMAT's sample moved by `t` seconds, at most half a step: position m, velocity m/s.
fn moved(row, t) {
    let r = [row[1] * 1e3, row[2] * 1e3, row[3] * 1e3];
    let v = [row[4] * 1e3, row[5] * 1e3, row[6] * 1e3];
    let d2 = vdot(r, r); let k = MU / (d2 * sqrt(d2));
    // Series of f and g for Kepler motion, to the fifth order in t.
    let s = vdot(r, v) / d2; let w = vdot(v, v) / d2 - k;
    let f = 1.0 - k * t * t / 2.0 + k * s * t ** 3.0 / 2.0 + k * (3.0 * w - 15.0 * s * s + k) * t ** 4.0 / 24.0;
    let g = t - k * t ** 3.0 / 6.0 + k * s * t ** 4.0 / 4.0 + k * (9.0 * w - 45.0 * s * s + k) * t ** 5.0 / 120.0;
    let df = -k * t + 1.5 * k * s * t * t + k * (3.0 * w - 15.0 * s * s + k) * t ** 3.0 / 6.0;
    let dg = 1.0 - k * t * t / 2.0 + k * s * t ** 3.0 + k * (9.0 * w - 45.0 * s * s + k) * t ** 4.0 / 24.0;
    [vadd(vscale(r, f), vscale(v, g)), vadd(vscale(r, df), vscale(v, dg))]
}

fn compare(name, row, t, o, day) {
    let m = moved(row, t);
    let d = vsub([o.position_x, o.position_y, o.position_z], m[0]);
    let up = vnorm(m[0]); let side = vnorm(vcross(m[0], m[1])); let along = vcross(side, up);
    let seen = [abs(vdot(d, up)), abs(vdot(d, along)), abs(vdot(d, side)), vlen(d),
        vlen(vsub([o.velocity_x, o.velocity_y, o.velocity_z], m[1]))];
    let key = "day " + day;
    let most = if key in this.off[name] { this.off[name][key] } else { [0.0, 0.0, 0.0, 0.0, 0.0] };
    for i in 0..5 { most[i] = max(most[i], seen[i]); }
    this.off[name][key] = most;
    seen[3]
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let o = cubesat_checks::outputs("Orbit", ["orbit_time_s", "position_x", "position_y", "position_z", "velocity_x", "velocity_y", "velocity_z"]);
    if o.orbit_time_s == () { return; }
    let t = o.orbit_time_s - this.epoch;
    if this.before == () { this.before = t; cmd("SetCelestialClock", #{ scale: if this.two_body { 6000.0 } else { 480.0 } }); return; }
    let step = t - this.before;
    if step <= 0.0 { return; }
    this.before = t;

    // The step nearest to GMAT's next sample is compared with that sample.
    let main = if this.two_body { "two_body" } else { "j2" };
    let rows = this.gmat[main];
    while this.next < rows.len() && this.next * SAMPLE_S <= t + step / 2.0 {
        let at = this.next * SAMPLE_S;
        if abs(t - at) <= step / 2.0 + 0.001 {
            let day = max(1, floor((at - 1.0) / DAY).to_int() + 1);
            for name in this.gmat.keys() { this.compare(name, this.gmat[name][this.next], t - at, o, day); }
            if !this.two_body && at <= DAY {
                // How far Earth has turned under the orbit, here and in GMAT.
                // The longitude belongs to the moment OrbitInfo names.
                let g = this.gmat[main][this.next];
                let info = cubesat_checks::outputs("OrbitInfo", ["longitude_deg", "mission_time_h"]);
                let then = info.mission_time_h * 3600.0;
                let r = moved([0.0, o.position_x / 1e3, o.position_y / 1e3, o.position_z / 1e3,
                    o.velocity_x / 1e3, o.velocity_y / 1e3, o.velocity_z / 1e3], then - t)[0];
                let turned = atan(r[1], r[0]) / DEG - info.longitude_deg - TURN_DEG_S * (then - at);
                let apart = turned - (atan(g[2], g[1]) / DEG - g[8]);
                let km = abs(apart - 360.0 * floor((apart + 180.0) / 360.0)) * 111.32;
                this.turn_km = max(this.turn_km, km);
            }
        }
        this.next += 1;
    }

    if !this.two_body && t < DAY {
        // A change seen now happened between two steps, and what follows from the
        // orbit describes the step before this one.
        let when = t - 1.5 * step;
        let graph = links();
        for name in STATIONS {
            let up = linked(graph, find_path("/CubeSatLeo/CubeSat/Antenna"), find_path("/CubeSatLeo/GroundStations/" + name));
            if up && !(name in this.up) { this.up[name] = when; }
            if !up && name in this.up { this.passes[name].push([this.up.remove(name), when]); }
        }
        let dark = cubesat_checks::outputs("Power", ["sunlight_percent"]).sunlight_percent < 50.0;
        if dark && this.dark == () { this.dark = when; }
        if !dark && this.dark != () { this.shadows.push([this.dark, when]); this.dark = (); }
    }
    if t >= DAY && !this.fast { this.fast = true; cmd("SetCelestialClock", #{ scale: 6000.0 }); }
    if t < DAYS * DAY + 60.0 { return; }
    this.done = true;
    this.judge(main);
}

// Every GMAT event of the first day has its own in the twin: the largest
// difference of a start or an end, s.
fn matched(ours, theirs, shortest) {
    let worst = 0.0; let count = 0; let missing = 0;
    for event in theirs {
        if event[0] < 60.0 || event[1] > DAY - 60.0 || event[1] - event[0] < shortest { continue; }
        let near = ours.filter(|e| e[0] < event[1] && e[1] > event[0]);
        if near.len() != 1 { missing += 1; continue; }
        count += 1;
        worst = max(worst, max(abs(near[0][0] - event[0]), abs(near[0][1] - event[1])));
    }
    #{ worst: worst, count: count, missing: missing }
}

fn judge(main) {
    let checks = [];
    for name in this.gmat.keys() {
        for day in 1..=7 {
            let key = "day " + day;
            if !(key in this.off[name]) { checks.push(t_true(false, name + " has samples on " + key)); continue; }
            let m = this.off[name][key];
            print(`GMAT ${name} ${key}: radial ${m[0]} m, along-track ${m[1]} m, cross-track ${m[2]} m, total ${m[3]} m, velocity ${m[4]} m/s`);
            if name == "full" { continue; }
            let limit = if name == "two_body" { 1.0 } else { 10000.0 + 4000.0 * day };
            checks.push(t_true(m[3] < limit, `${name}, ${key}: ${m[3]} m from GMAT, limit ${limit} m`));
        }
    }
    if !this.two_body {
        print("GMAT Earth rotation, km at the equator: " + this.turn_km);
        checks.push(t_true(this.turn_km > 0.0 && this.turn_km < TURN_KM, "Earth turns under the orbit as in GMAT: " + this.turn_km + " km apart at the equator"));
        let reports = #{ Svalbard: gmat_results::pass_Svalbard(), Troll: gmat_results::pass_Troll(), Inuvik: gmat_results::pass_Inuvik() };
        for name in STATIONS {
            let m = matched(this.passes[name], events(reports[name], ""), SHORTEST_S);
            print(`GMAT passes over ${name}: ${m}`);
            checks.push(t_true(m.count > 5 && m.missing == 0 && m.worst < PASS_S, name + "'s passes start and end when GMAT's do: " + m));
        }
        let half = [];     // GMAT's umbra with half the penumbra on each side
        for umbra in events(gmat_results::shadow(), "Umbra") { half.push([umbra[0] - 4.8, umbra[1] + 4.8]); }
        let m = matched(this.shadows, half, 0.0);
        print(`GMAT shadows: ${m}`);
        checks.push(t_true(m.count > 12 && m.missing == 0 && m.worst < SHADOW_S, "Earth's shadow starts and ends when GMAT's does: " + m));
    }
    report_verdict(checks, "CUBESAT ORBIT AGAINST GMAT", "CUBESAT_GMAT");
}
