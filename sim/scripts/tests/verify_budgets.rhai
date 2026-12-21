// Verification `CubeSat::RatesAgree`. Speeding up time may not change what the
// mission costs. Whole orbits are flown at each speed, and what one orbit gives
// (energy, shadow, heat, photos and data) is compared with the slowest speed.
//
// Each orbit gets almost the same sunlight, because the orbit plane turns with
// the Sun. The first orbits let the battery and the temperatures settle into
// their cycle. The radio's power depends on which stations an orbit passes, so
// the transmitter draws nothing in this scene.
//
// How far a speed may differ follows from its step. The orbit crosses the edge
// of the shadow twice, and each crossing is known to one step: two steps in an
// orbit, plus 1 % for photos and orbits that do not fit a whole number. That is
// 1.2 % at 300x and 6.8 % at 10 000x, the fastest speed compared. Above
// 28 000x a step turns the orbit by more than the 30 deg the camera may look
// away from straight down, so no photo is taken there.
const SAT = "/CubeSatLeo/CubeSat";
const PERIOD_S = 5739.0;
const SETTLE_ORBITS = 5.0;
// From CubeSatPower.mo
const TRACKER = 0.94;        // mpptEfficiency
const CONVERTERS = 0.90;     // converterEfficiency
const CAPACITY_AH = 2.9;     // cellCapacity_Ah
const COULOMBIC = 0.995;     // coulombicEfficiency

fn simulation_dependencies(me, ctx) {
    let ids = [];
    for name in ["Power", "Thermal", "Payload", "Comms"] { ids.push(find_path(SAT + "/" + name)); }
    #{ modelica_entities: ids, entity_reads: ids, entity_writes: [], query_reads: ["ReadPorts"], required_inputs: [] }
}

// Speeds, and how many orbits to fly at each: more when a step is longer, so
// that where the steps fall on the edge of the shadow averages out.
fn legs() {
    [#{ rate: 60.0, orbits: 1.0 }, #{ rate: 300.0, orbits: 1.0 }, #{ rate: 1000.0, orbits: 3.0 },
     #{ rate: 3000.0, orbits: 5.0 }, #{ rate: 10000.0, orbits: 10.0 }]
}

fn on_start(me, ctx) {
    this.done = false;
    this.leg = -1;         // -1 while settling
    this.left = SETTLE_ORBITS * PERIOD_S;
    this.sums = #{};
    this.last = ();        // the models' counters a step ago
    this.asked = ();
    this.results = [];
}

// Everything one step of the flight tells: powers, temperatures, and what the
// models have counted so far. `()` until every model reports.
fn sample() {
    let s = cubesat_checks::outputs("Power", ["solarPower_W", "arrayUsed_W", "loadPower_W", "batteryPower_W", "batteryCurrent_A",
        "battery_percent", "capacity_percent", "sunlight_percent", "cycles"]);
    s += cubesat_checks::outputs("Thermal", ["panelTemp_degC", "structureTemp_degC", "batteryTemp_degC"]);
    s += cubesat_checks::outputs("Payload", ["measurements"]);
    s += cubesat_checks::outputs("Comms", ["taken_MB", "lost_MB", "radio_power_W"]);
    if s.len() < 16 { return (); }
    let current = s.batteryCurrent_A;
    #{ jd: clock_snapshot().celestial_epoch_jd,
       // Averaged over the orbit
       mean: #{ solar_W: s.solarPower_W, used_W: s.arrayUsed_W, load_W: s.loadPower_W,
           charging_W: if s.batteryPower_W > 0.0 { s.batteryPower_W } else { 0.0 },
           discharging_W: if s.batteryPower_W < 0.0 { -s.batteryPower_W } else { 0.0 },
           stored_A: if current > 0.0 { COULOMBIC * current } else { current },
           shadow: 1.0 - s.sunlight_percent / 100.0, radio_W: s.radio_power_W,
           array_degC: s.panelTemp_degC, structure_degC: s.structureTemp_degC, battery_degC: s.batteryTemp_degC },
       // Counted by the models
       count: #{ charge_Ah: CAPACITY_AH * s.battery_percent / 100.0 * s.capacity_percent / 100.0, cycles: s.cycles,
           photos: s.measurements, data_MB: s.taken_MB + s.lost_MB },
       battery: s.battery_percent, array: s.panelTemp_degC }
}

// One speed's orbit `s` against the slowest speed's orbit `slow`.
fn judge(rate, s, slow) {
    let part = 0.01 + 2.0 * rate / 60.0 / PERIOD_S;
    let at = "at " + rate + "x ";
    let checks = [];
    for item in [["solar_W", "the array can give, W"], ["used_W", "taken from the array, W"], ["load_W", "the loads use, W"],
            ["charging_W", "into the battery, W"], ["discharging_W", "out of the battery, W"], ["cycles", "battery cycles an orbit"],
            ["shadow", "part of the orbit in shadow"], ["photos", "photos an orbit"], ["data_MB", "data made an orbit, MB"]] {
        let v = s[item[0]]; let want = slow[item[0]];
        checks.push(t_true(want > 0.0 && abs(v - want) <= part * want, at + item[1] + ": " + v + ", slowest " + want));
    }
    // Temperatures and charge against how far each one swings over an orbit.
    for item in [["array_degC", 130.0], ["coldest", 130.0], ["warmest", 130.0], ["structure_degC", 20.0], ["battery_degC", 20.0], ["lowest", 20.0]] {
        let v = s[item[0]]; let want = slow[item[0]];
        checks.push(t_true(abs(v - want) <= part * item[1], at + item[0] + ": " + v + ", slowest " + want));
    }
    // Nothing is made or lost: what the array gives is used or stored, and the
    // charge the battery counts is the current that went in and out.
    let given = s.used_W * TRACKER;
    let spent = s.load_W / CONVERTERS + s.charging_W - s.discharging_W;
    checks.push(t_true(abs(given - spent) <= 0.01 * given, at + "array gives " + given + " W, used and stored " + spent + " W"));
    let flow = s.stored_A * PERIOD_S / 3600.0;
    checks.push(t_true(abs(s.charge_Ah - flow) <= part * s.cycles * 2.0 * CAPACITY_AH,
        at + "the charge changes by " + s.charge_Ah + " Ah, the current brings " + flow + " Ah"));
    checks.push(t_true(s.radio_W == 0.0, at + "the radio draws nothing in this scene: " + s.radio_W));
    checks
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let legs = legs();
    let rate = if this.leg < 0 { 1000.0 } else { legs[this.leg].rate };
    if clock_snapshot().world_sim_s < 1.0 { return; }     // the twin's own program sets 16x first
    if this.asked != rate { cmd("SetCelestialClock", #{ scale: rate }); this.asked = rate; this.last = (); return; }
    let now = sample();
    if now == () { return; }
    let before = this.last;
    if before == () { this.last = now; return; }
    // The hook can run more than once for one moment, or find the clock
    // several steps on, so time comes from the epoch and not from the calls.
    let step = (now.jd - before.jd) * 86400.0;
    if step <= 0.0 { return; }
    this.last = now;

    let part = if step < this.left { 1.0 } else { this.left / step };   // the last step passes the end of the orbit
    this.left -= step;
    let s = this.sums;
    let length = if this.leg < 0 { SETTLE_ORBITS } else { legs[this.leg].orbits } ;
    for key in now.mean.keys() {
        let v = (before.mean[key] + now.mean[key]) / 2.0 * part * step / (PERIOD_S * length);
        s[key] = if s[key] == () { v } else { s[key] + v };
    }
    for key in now.count.keys() {
        let v = (now.count[key] - before.count[key]) * part / length;
        s[key] = if s[key] == () { v } else { s[key] + v };
    }
    s.lowest = cubesat_checks::lower(s.lowest, now.battery);
    s.coldest = cubesat_checks::lower(s.coldest, now.array);
    s.warmest = cubesat_checks::higher(s.warmest, now.array);
    this.sums = s;
    if this.left > 0.0 { return; }

    if this.leg >= 0 { this.results.push(s); }
    this.leg += 1;
    this.sums = #{};
    if this.leg < legs.len() { this.left = legs[this.leg].orbits * PERIOD_S; return; }
    this.done = true;
    let checks = [];
    for i in 0..legs.len() { checks += judge(legs[i].rate, this.results[i], this.results[0]); }
    report_verdict(checks, "CUBESAT RATES AGREE", "CUBESAT_BUDGETS");
}
