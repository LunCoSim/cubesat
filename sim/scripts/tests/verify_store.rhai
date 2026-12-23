// Verification `CubeSat::StoreEmpties`. The stations can only just take a photo
// every 20 s: a little faster loses nothing for weeks, while the store fills
// day by day. So this looks at the lowest level of each whole day:
//  1. Four days at the recommended 25 s: the store empties every day.
//  2. Two days at 18 s: the lowest level climbs. This is what the
//     first part must be able to see, long before a photo is lost.
const SAT = "/CubeSatLeo/CubeSat";
const DAYS = 4;
const TOO_MANY_DAYS = 2;

fn simulation_dependencies(me, ctx) {
    let payload = find_path(SAT + "/Payload");
    let ids = [find_path(SAT + "/OrbitInfo"), find_path(SAT + "/Comms"), payload];
    #{ modelica_entities: ids, entity_reads: ids, entity_writes: [payload],
       query_reads: ["ReadPorts", "AnalyzeSysml", "ReadActiveTwinContract"],
       required_inputs: [#{ owner: "sysml.twin-analysis", identity: twin_source_identity() }] }
}

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.day = ();       // whole days flown
    this.low = ();       // lowest level of this day, MB
    this.lows = [];
    this.done = false;
}

fn every(seconds) { write_ports(find_path(SAT + "/Payload"), [["sample_interval_s", seconds]]); }

fn on_tick(me, ctx) {
    if this.done { return; }
    let h = cubesat_checks::outputs("OrbitInfo", ["mission_time_h"]).mission_time_h;
    let c = cubesat_checks::outputs("Comms", ["stored_MB", "lost_MB"]);
    if h == () || c.stored_MB == () { return; }
    if this.day == () { this.day = 0; every(25.0); cmd("SetCelestialClock", #{ scale: 2000.0 }); return; }
    this.low = cubesat_checks::lower(this.low, c.stored_MB);
    if h < 24.0 * (this.day + 1) { return; }
    this.day += 1;
    this.lows.push(this.low);
    this.low = ();
    if this.day == DAYS { every(18.0); }
    if this.day < DAYS + TOO_MANY_DAYS { return; }
    this.done = true;
    let highest = 0.0;
    for i in 0..DAYS { highest = max(highest, this.lows[i]); }
    let climbs = true;
    for i in DAYS + 1..this.lows.len() { climbs = climbs && this.lows[i] > this.lows[i - 1] + 200.0; }
    print("lowest level of each day, MB: " + this.lows);
    cubesat_checks::report(this.source, [
        cubesat_checks::requirement("CS-018", "StoreEmpties", "storeEmptiesDaily", "StoreEmptied", #{ highestDailyLowMB: highest }),
    ], [
        [climbs, "with a photo every 18 s the store does not empty, and holds more every day: " + this.lows],
        [cubesat_checks::within(c.lost_MB, 0.0, 0.001), "and still no photo is lost: " + c.lost_MB],
    ], "CUBESAT STORE EMPTIES", "CUBESAT_STORE");
}
