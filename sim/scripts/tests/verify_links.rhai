// Verification `CubeSat::GroundLinks`. The stations on the globe stand where the
// link models put them; the line to a station is there while the model has the
// CubeSat above 5 degrees and gone when it does not; the station the radio
// sends to, and no other, is shown as receiving.
const STATIONS = ["Svalbard", "Troll", "Inuvik"];
const RATE = 240.0;
const DURATION_S = 43200.0;   // half a day: every station has passes
const MASK_DEG = 5.0;
// The globe is a sphere and the model an ellipsoid: up to 0.2 deg of elevation.
// The line also follows a step or two later, under 0.5 deg at 4 s a step.
const MARGIN_DEG = 1.0;

fn model(name) { find_path("/CubeSatLeo/CubeSat/" + name) }
fn place(name) { find_path("/CubeSatLeo/GroundStations/" + name) }

fn simulation_dependencies(me, ctx) {
    let ids = [model("Comms")];
    for name in STATIONS { ids.push(model(name)); }
    let shown = [model("Antenna")];
    for name in STATIONS { shown.push(place(name)); shown.push(place(name + "/Receiving")); }
    #{ modelica_entities: ids, entity_reads: ids + shown, entity_writes: [],
       query_reads: ["ReadPorts", "Links", "QueryUsdPrim"], required_inputs: [] }
}

fn on_start(me, ctx) {
    this.checks = [];
    this.start = ();
    this.seen = #{};
    for name in STATIONS { this.seen[name] = #{ up: 0, down: 0, wrong: 0, receiving: 0 }; }
    this.wrong_marker = 0;
    this.samples = 0;
    this.receiver = ();
    this.steady = 0;       // steps since the receiving station last changed
    this.done = false;
    cmd("SetCelestialClock", #{ scale: RATE });
}

fn same_place(name) {
    let at = query("QueryUsdPrim", #{ path: "/CubeSatLeo/GroundStations/" + name,
        attrs: ["lunco:anchor:lat", "lunco:anchor:lon", "lunco:anchor:height"] }).attrs;
    let used = query("QueryUsdPrim", #{ path: "/CubeSatLeo/CubeSat/" + name,
        attrs: ["parameters:station_lat_deg", "parameters:station_lon_deg", "parameters:station_height_m"] }).attrs;
    t_true(at["lunco:anchor:lat"] != () && at["lunco:anchor:lat"] == used["parameters:station_lat_deg"]
        && at["lunco:anchor:lon"] == used["parameters:station_lon_deg"]
        && at["lunco:anchor:height"] == used["parameters:station_height_m"],
        name + " is drawn where the link model puts it: " + at + " " + used)
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let jd = clock_snapshot().celestial_epoch_jd;
    if this.start == () { this.start = jd; return; }
    let flown = (jd - this.start) * 86400.0;
    if flown < 60.0 { return; }     // the first steps settle the links

    let c = cubesat_checks::outputs("Comms", ["station", "sending"]);
    let receiver = if c.sending > 0.0 { c.station.round().to_int() } else { 0 };
    // A marker follows its model within a step or two: skip the steps after a change.
    this.steady = if receiver == this.receiver { this.steady + 1 } else { 0 };
    this.receiver = receiver;
    let graph = links();
    for i in 0..STATIONS.len() {
        let name = STATIONS[i];
        let seen = this.seen[name];
        let elevation = cubesat_checks::outputs(name, ["elevation_deg"]).elevation_deg;
        let line = linked(graph, model("Antenna"), place(name));
        if line { seen.up += 1; } else { seen.down += 1; }
        if (elevation > MASK_DEG + MARGIN_DEG && !line) || (elevation < MASK_DEG - MARGIN_DEG && line) { seen.wrong += 1; }
        let green = !get(place(name + "/Receiving"), "Visibility").to_string().contains("Hidden");
        if green { seen.receiving += 1; }
        if this.steady > 3 && green != (i + 1 == receiver) { this.wrong_marker += 1; }
        this.seen[name] = seen;
    }
    this.samples += 1;
    if flown < DURATION_S { return; }

    for name in STATIONS {
        let seen = this.seen[name];
        this.checks.push(same_place(name));
        this.checks.push(t_true(seen.up > 0 && seen.down > 0, name + "'s line comes and goes: " + seen));
        this.checks.push(t_true(seen.wrong == 0, "and agrees with the link model"));
    }
    let received = 0;
    for name in STATIONS { if this.seen[name].receiving > 0 { received += 1; } }
    this.checks.push(t_true(received == 3, "every station is shown receiving: " + this.seen));
    this.checks.push(t_true(this.wrong_marker == 0, "and only the one the radio sends to: " + this.wrong_marker + " of " + this.samples));
    this.done = true;
    report_verdict(this.checks, "CUBESAT GROUND LINKS", "CUBESAT_LINKS");
}
