// Verification `CubeSat::MissionMatchesDesign`. Runs the mission at 1000x for
// five hours of orbit time (about three orbits plus) and checks the running
// sim against the design: the orbit, the ground station link, nadir pointing,
// power and battery temperature. Each check names the value it saw.
const SAT = "/CubeSatLeo/CubeSat";
const HOURS = 5.0;

fn simulation_dependencies(me, ctx) {
    let ids = [find_path(SAT + "/OrbitInfo"), find_path(SAT + "/Comms"), find_path(SAT + "/Power")];
    #{ modelica_entities: ids, entity_reads: ids, entity_writes: [],
       query_reads: ["ReadPorts"], required_inputs: [] }
}

fn outputs(prim, names) {
    let values = #{};
    let record = query("ReadPorts", #{ api_id: find_path(SAT + "/" + prim), port_names: names });
    if record == () || record.ports == () { return values; }
    for port in record.ports {
        if port.direction == "out" { values[port.name] = port.value; }
    }
    values
}

fn within(v, lo, hi) { v != () && v >= lo && v <= hi }

fn on_start(me, ctx) {
    this.done = false;
    this.wait = 0.0;
    this.max_sent = 0.0;
    this.max_elev = -90.0;
}

fn on_tick(me, ctx) {
    if this.done { return; }
    this.wait += dt();
    // The twin's own program starts the clock at 16x; speed it up after it.
    if this.wait > 1.0 && this.wait < 1.5 { cmd("SetCelestialClock", #{ scale: 1000.0 }); }
    let c = outputs("Comms", ["elevation_deg", "sent_MB"]);
    if c.elevation_deg != () && c.elevation_deg > this.max_elev { this.max_elev = c.elevation_deg; }
    let o = outputs("OrbitInfo", ["mission_time_h", "semi_major_axis_km", "inclination_deg", "raan_deg",
        "period_min", "ltdn_h", "beta_deg", "eclipse_min", "orbit_number"]);
    if o.mission_time_h == () || o.mission_time_h < HOURS { return; }
    this.done = true;
    let p = outputs("Power", ["battery_percent", "loadPower_W", "wheelPower_W", "batteryTemp_degC",
        "capacity_percent"]);
    let c = outputs("Comms", ["sent_MB", "stored_MB"]);
    report_verdict([
        t_true(within(o.semi_major_axis_km, 6926.0, 6930.0), "semi-major axis is 6928 km: " + o.semi_major_axis_km),
        t_true(within(o.inclination_deg, 97.55, 97.65), "sun-synchronous inclination 97.6 deg: " + o.inclination_deg),
        t_true(within(o.raan_deg, 67.55, 68.0), "J2 turns the orbit plane east, ~1 deg a day: " + o.raan_deg),
        t_true(within(o.period_min, 95.5, 95.8), "period 95.65 min: " + o.period_min),
        t_true(within(o.ltdn_h, 10.4, 10.65), "local time of descending node 10:30: " + o.ltdn_h),
        t_true(within(o.eclipse_min, 33.0, 36.0), "eclipse about 34.5 min an orbit: " + o.eclipse_min),
        t_true(within(o.orbit_number, 4.0, 5.0), "five hours is the fourth orbit: " + o.orbit_number),
        t_true(this.max_elev > 5.0, "Svalbard sees the CubeSat above its 5 deg mask: " + this.max_elev),
        t_true(within(c.sent_MB, 1.0, 1.0e9), "readings reached the ground: " + c.sent_MB),
        t_true(within(c.stored_MB, 0.0, 8000.0), "storage is within 8 GB: " + c.stored_MB),
        t_true(within(p.wheelPower_W, 0.02, 0.1), "the wheels turn the CubeSat once an orbit (nadir): " + p.wheelPower_W),
        t_true(within(p.battery_percent, 20.0, 100.0), "battery above its 20 % limit: " + p.battery_percent),
        t_true(within(p.loadPower_W, 4.0, 20.0), "load between the bus alone and everything on: " + p.loadPower_W),
        t_true(within(p.batteryTemp_degC, -10.0, 40.0), "battery within its operating temperature: " + p.batteryTemp_degC),
        t_true(within(p.capacity_percent, 99.9, 100.0), "ageing over hours is tiny: " + p.capacity_percent),
    ], "CUBESAT MISSION MATCHES DESIGN", "CUBESAT_MISSION");
}
