// Verification `CubeSat::LimitsShowUp`. Drives the twin through its panel's
// actions, as a user would, and checks that the models show the trade-offs:
//  1. Panels to the Sun for three orbits: more solar power, the battery stays
//     full, the antenna faces away from the stations.
//  2. Back to Earth with a photo every 5 s for a day: the payload makes far
//     more data than the stations can take, the 8 GB store fills and photos
//     are lost, and the battery still holds above its limit.
const SAT = "/CubeSatLeo/CubeSat";
const SUN_HOURS = 5.0;
const END_HOURS = 29.0;

fn simulation_dependencies(me, ctx) {
    let ids = [];
    for name in ["OrbitInfo", "Attitude", "Power", "Thermal", "Payload", "Svalbard", "Troll", "Inuvik", "Comms"] {
        ids.push(find_path(SAT + "/" + name));
    }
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

fn action(name) { emit("runtime.ui.action", #{ action: name, parameters: #{} }); }

fn on_start(me, ctx) {
    this.done = false;
    this.wait = 0.0;
    this.phase = "start";
    this.sun_error = 0.0;
    this.sun_power = 0.0;
    this.sun_battery = 100.0;
    this.sun_rate = 0.0;
    this.fast_battery = 100.0;
    this.busy = 0.0;
}

fn on_tick(me, ctx) {
    if this.done { return; }
    this.wait += dt();
    if this.wait > 1.0 && this.phase == "start" {
        cmd("SetCelestialClock", #{ scale: 1000.0 });
        action("cubesat.sun");
        this.phase = "sun";
    }
    let h = outputs("OrbitInfo", ["mission_time_h"]).mission_time_h;
    if h == () || this.phase == "start" { return; }
    let p = outputs("Power", ["battery_percent", "solarPower_W"]);
    if this.phase == "sun" {
        if h > 0.5 {
            let a = outputs("Attitude", ["pointingError_deg"]);
            if a.pointingError_deg != () && a.pointingError_deg > this.sun_error { this.sun_error = a.pointingError_deg; }
            if p.battery_percent != () && p.battery_percent < this.sun_battery { this.sun_battery = p.battery_percent; }
        }
        if p.solarPower_W != () && p.solarPower_W > this.sun_power { this.sun_power = p.solarPower_W; }
        let r = outputs("Comms", ["dataRate_Mbit_s"]).dataRate_Mbit_s;
        if r != () && r > this.sun_rate { this.sun_rate = r; }
        if h >= SUN_HOURS {
                    action("cubesat.earth");
            action("cubesat.every5");
            this.phase = "fast";
        }
        return;
    }
    if p.battery_percent != () && p.battery_percent < this.fast_battery { this.fast_battery = p.battery_percent; }
    let busy = outputs("Payload", ["processor_percent"]).processor_percent;
    if busy != () && busy > this.busy { this.busy = busy; }
    if h < END_HOURS { return; }
    this.done = true;
    let c = outputs("Comms", ["made_MB_day", "capacity_MB_day", "stored_MB", "storage_percent", "lost_MB"]);
    report_verdict([
        t_true(within(this.sun_error, 0.0, 0.05), "panels held on the Sun, a fixed direction: " + this.sun_error),
        t_true(within(this.sun_power, 35.0, 60.0), "full sunlight on cold panels at eclipse exit, with albedo: " + this.sun_power),
        t_true(within(this.sun_battery, 80.0, 100.0), "battery stays near full with the panels to the Sun: " + this.sun_battery),
        t_true(within(this.sun_rate, 0.0, 2.0), "antenna turned away: the link drops below its 4 Mbit/s top rate: " + this.sun_rate),
        t_true(c.made_MB_day != () && c.capacity_MB_day != () && c.made_MB_day > 2.0 * c.capacity_MB_day,
            "a photo every 5 s makes over twice what the stations take: " + c.made_MB_day + " vs " + c.capacity_MB_day),
        t_true(within(c.storage_percent, 99.0, 100.1), "the 8 GB store fills: " + c.storage_percent),
        t_true(within(c.lost_MB, 1000.0, 1.0e7), "photos lost to the full store: " + c.lost_MB),
        t_true(within(this.busy, 20.0, 30.0), "processor busy a quarter of the time over the day side: " + this.busy),
        t_true(within(this.fast_battery, 20.0, 100.0), "battery still above its 20 % limit: " + this.fast_battery),
    ], "CUBESAT LIMITS SHOW UP", "CUBESAT_LIMITS");
}
