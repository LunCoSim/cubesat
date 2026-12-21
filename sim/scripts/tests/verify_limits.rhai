// Verification `CubeSat::LimitsShowUp`. Drives the twin through its panel's
// actions, as a user would, and checks that the models show the trade-offs:
//  1. Panels to the Sun for three orbits: more solar power, the battery stays
//     full, the antenna faces away from the stations, and no photo is taken
//     while the camera points away from the ground.
//  2. Back to Earth with a photo every 5 s for a day: the payload makes far
//     more data than the stations can take, the 8 GB store fills and photos
//     are lost, and the battery still holds above its limit.
const SAT = "/CubeSatLeo/CubeSat";
const SUN_HOURS = 5.0;
const END_HOURS = 29.0;

fn simulation_dependencies(me, ctx) {
    let ids = [];
    for name in ["OrbitInfo", "Attitude", "Power", "Thermal", "Payload", "Downlink", "Comms"] {
        ids.push(find_path(SAT + "/" + name));
    }
    #{ modelica_entities: ids, entity_reads: ids, entity_writes: [],
       query_reads: ["ReadPorts", "AnalyzeSysml", "ReadActiveTwinContract"],
       required_inputs: [#{ owner: "sysml.twin-analysis", identity: twin_source_identity() }] }
}

// A limit owned by requirements/cubesat.sysml, judged on the value seen here.
fn meets(id, name, constraint, values) {
    cubesat_checks::requirement(id, "LimitsShowUp", name, constraint, values)
}

fn action(name) { emit("runtime.ui.action", #{ action: name, parameters: #{} }); }

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.done = false;
    this.wait = 0.0;
    this.phase = "start";
    this.sun_error = 0.0;
    this.sun_power = 0.0;
    this.sun_battery = 100.0;
    this.sun_rate = 0.0;
    this.fast_battery = 100.0;
    this.busy = 0.0;
    this.away = 0;
    this.space_photos = 0;
}

fn on_tick(me, ctx) {
    if this.done { return; }
    this.wait += dt();
    if this.wait > 1.0 && this.phase == "start" {
        cmd("SetCelestialClock", #{ scale: 1000.0 });
        action("cubesat.sun");
        this.phase = "sun";
    }
    let h = cubesat_checks::outputs("OrbitInfo", ["mission_time_h"]).mission_time_h;
    if h == () || this.phase == "start" { return; }
    let p = cubesat_checks::outputs("Power", ["battery_percent", "solarPower_W"]);
    if this.phase == "sun" {
        if h > 0.5 {
            let a = cubesat_checks::outputs("Attitude", ["pointingError_deg"]);
            if a.pointingError_deg != () && a.pointingError_deg > this.sun_error { this.sun_error = a.pointingError_deg; }
            if p.battery_percent != () && p.battery_percent < this.sun_battery { this.sun_battery = p.battery_percent; }
        }
        if p.solarPower_W != () && p.solarPower_W > this.sun_power { this.sun_power = p.solarPower_W; }
        let r = cubesat_checks::outputs("Comms", ["dataRate_Mbit_s"]).dataRate_Mbit_s;
        if r != () && r > this.sun_rate { this.sun_rate = r; }
        let photo = cubesat_checks::outputs("Payload", ["off_nadir_deg", "readings_per_s"]);
        if photo.off_nadir_deg != () && photo.off_nadir_deg > 30.0 {
            this.away += 1;
            if photo.readings_per_s > 0.0 { this.space_photos += 1; }
        }
        if h >= SUN_HOURS {
            action("cubesat.earth");
            action("cubesat.every5");
            this.phase = "fast";
        }
        return;
    }
    if p.battery_percent != () && p.battery_percent < this.fast_battery { this.fast_battery = p.battery_percent; }
    let busy = cubesat_checks::outputs("Payload", ["processor_percent"]).processor_percent;
    if busy != () && busy > this.busy { this.busy = busy; }
    if h < END_HOURS { return; }
    this.done = true;
    let c = cubesat_checks::outputs("Comms", ["made_MB_day", "capacity_MB_day", "stored_MB", "storage_percent", "lost_MB"]);
    cubesat_checks::report(this.source, [
        meets("CS-005", "batteryReserve", "BatteryAboveReserve", #{ lowestPercent: this.fast_battery }),
        meets("CS-011", "storageLimit", "StoreBounded", #{ storagePercent: c.storage_percent }),
    ], [
        [cubesat_checks::within(this.sun_error, 0.0, 0.05), "panels held on the Sun, a fixed direction: " + this.sun_error],
        [cubesat_checks::within(this.sun_power, 35.0, 60.0), "full sunlight on cold panels at eclipse exit, with albedo: " + this.sun_power],
        [cubesat_checks::within(this.sun_battery, 80.0, 100.0), "battery stays near full with the panels to the Sun: " + this.sun_battery],
        [cubesat_checks::within(this.sun_rate, 0.0, 2.0), "antenna turned away: the link drops below its 4 Mbit/s top rate: " + this.sun_rate],
        [this.away > 100 && this.space_photos == 0,
            "no photos with the camera over 30 deg from the ground below: " + this.space_photos + " of " + this.away + " steps"],
        [c.made_MB_day != () && c.capacity_MB_day != () && c.made_MB_day > 2.0 * c.capacity_MB_day,
            "a photo every 5 s makes over twice what the stations take: " + c.made_MB_day + " vs " + c.capacity_MB_day],
        [cubesat_checks::within(c.storage_percent, 99.0, 100.1), "the 8 GB store fills: " + c.storage_percent],
        [cubesat_checks::within(c.lost_MB, 1000.0, 1.0e7), "photos lost to the full store: " + c.lost_MB],
        [cubesat_checks::within(this.busy, 20.0, 30.0), "processor busy a quarter of the time over the day side: " + this.busy],
    ], "CUBESAT LIMITS SHOW UP", "CUBESAT_LIMITS");
}
