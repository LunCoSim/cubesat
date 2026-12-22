// Verification `CubeSat::MissionMatchesDesign`. Flies one day in orbit at
// 1000x with the camera to Earth and a photo every 30 s, and checks every
// subsystem model against the design while they run together in the twin:
// orbit, attitude control, power, thermal, payload, the three ground stations
// and the data budget, and battery health. The mission's limits are the
// requirements in requirements/cubesat.sysml; the other checks compare the
// models with their design values. Each names the value it saw.
const SAT = "/CubeSatLeo/CubeSat";
const HOURS = 24.0;

fn simulation_dependencies(me, ctx) {
    let ids = [];
    for name in ["OrbitInfo", "Attitude", "Power", "Thermal", "Payload", "Downlink", "Comms"] {
        ids.push(find_path(SAT + "/" + name));
    }
    let nodes = [find_path(SAT + "/Antenna")];
    for name in ["Svalbard", "Troll", "Inuvik"] { nodes.push(find_path("/CubeSatLeo/GroundStations/" + name)); }
    #{ modelica_entities: ids, entity_reads: ids + nodes, entity_writes: [],
       query_reads: ["ReadPorts", "Links", "AnalyzeSysml", "ReadActiveTwinContract"],
       required_inputs: [#{ owner: "sysml.twin-analysis", identity: twin_source_identity() }] }
}

// A limit owned by requirements/cubesat.sysml, judged on the value seen here.
fn meets(id, name, constraint, values) {
    cubesat_checks::requirement(id, "MissionMatchesDesign", name, constraint, values)
}

// The body's X axis with Earth's own rotation taken out: the attitude is
// measured in the axes of the turning Earth, whose pole is Y.
fn side_in_space(hours) {
    let q = cubesat_checks::outputs("Attitude", ["q_x", "q_y", "q_z", "q_w"]);
    let half = hours * 3600.0 * 7.2921159e-5 / 2.0;
    qrot([0.0, sin(half), 0.0, cos(half)], qrot([q.q_x, q.q_y, q.q_z, q.q_w], [1.0, 0.0, 0.0]))
}

// `degrees` brought into -180 to 180.
fn half_turn(degrees) { degrees - 360.0 * floor((degrees + 180.0) / 360.0) }

fn on_start(me, ctx) {
    this.source = sysml_requirements::source();
    if this.source.ok != true { throw(this.source.error); }
    this.done = false;
    this.wait = 0.0;
    this.lo = #{};
    this.hi = #{};
    this.side = ();        // the CubeSat's X axis in space, an hour in
    this.last = ();        // the step before: angle from the ascending node, and longitude
    this.crossing = ();    // longitude of the last northbound crossing of the equator
    this.passes = #{ Svalbard: 0, Troll: 0, Inuvik: 0 };
    this.seen = #{ Svalbard: false, Troll: false, Inuvik: false };
}

fn on_tick(me, ctx) {
    if this.done { return; }
    this.wait += dt();
    // The twin's own program starts the clock at 16x; speed it up after it.
    if this.wait > 1.0 && this.wait < 1.5 { cmd("SetCelestialClock", #{ scale: 1000.0 }); }
    let o = cubesat_checks::outputs("OrbitInfo", ["mission_time_h", "semi_major_axis_km", "inclination_deg", "raan_deg",
        "period_min", "ltdn_h", "beta_deg", "eclipse_min", "orbit_number", "decay_m_day", "lifetime_years", "arg_latitude_deg", "longitude_deg"]);
    if o.mission_time_h == () { return; }

    // Extremes over the day, and the passes over each station.
    let p = cubesat_checks::outputs("Power", ["battery_percent", "batteryVoltage_V", "batteryCurrent_A", "cellEfficiency_percent"]);
    let t = cubesat_checks::outputs("Thermal", ["panelTemp_degC", "structureTemp_degC", "batteryTemp_degC"]);
    let a = cubesat_checks::outputs("Attitude", ["pointingError_deg", "momentum_percent"]);
    this.lo.battery = cubesat_checks::lower(this.lo.battery, p.battery_percent);
    this.lo.voltage = cubesat_checks::lower(this.lo.voltage, p.batteryVoltage_V);
    this.hi.voltage = cubesat_checks::higher(this.hi.voltage, p.batteryVoltage_V);
    this.hi.current = cubesat_checks::higher(this.hi.current, p.batteryCurrent_A);
    for key in ["panelTemp_degC", "structureTemp_degC", "batteryTemp_degC"] {
        this.lo[key] = cubesat_checks::lower(this.lo[key], t[key]);
        this.hi[key] = cubesat_checks::higher(this.hi[key], t[key]);
    }
    this.hi.momentum = cubesat_checks::higher(this.hi.momentum, a.momentum_percent);
    // After the first hour the CubeSat has turned to Earth and tracks it.
    if o.mission_time_h > 1.0 { this.hi.error = cubesat_checks::higher(this.hi.error, a.pointingError_deg); }
    // For two orbits: the X axis keeps one direction in space. Steering by the
    // ground track instead would swing it 3.8 deg to each side.
    if o.mission_time_h > 1.0 && o.mission_time_h < 4.2 {
        let side = side_in_space(o.mission_time_h);
        if this.side == () { this.side = side; }
        this.hi.swing = cubesat_checks::higher(this.hi.swing, vlen(vsub(side, this.side)) * 57.29578);
    }
    // Earth turns under the orbit: each northbound crossing of the equator is
    // further west than the one before.
    if this.last != () && this.last.angle > 270.0 && o.arg_latitude_deg < 90.0 {
        let part = (360.0 - this.last.angle) / (360.0 - this.last.angle + o.arg_latitude_deg);
        let at = this.last.longitude + part * half_turn(o.longitude_deg - this.last.longitude);
        if this.crossing != () {
            let west = half_turn(this.crossing - at);
            this.lo.west = cubesat_checks::lower(this.lo.west, west);
            this.hi.west = cubesat_checks::higher(this.hi.west, west);
        }
        this.crossing = at;
    }
    this.last = #{ angle: o.arg_latitude_deg, longitude: o.longitude_deg };
    let graph = links();
    for name in ["Svalbard", "Troll", "Inuvik"] {
        let up = linked(graph, find_path(SAT + "/Antenna"), find_path("/CubeSatLeo/GroundStations/" + name));
        if up && !this.seen[name] { this.passes[name] += 1; }
        this.seen[name] = up;
    }
    if o.mission_time_h < HOURS { return; }
    this.done = true;

    let p = cubesat_checks::outputs("Power", ["battery_percent", "loadPower_W", "cycles", "capacity_percent"]);
    let a = cubesat_checks::outputs("Attitude", ["pointingError_deg", "rate_deg_s", "momentum_percent", "power_W"]);
    let y = cubesat_checks::outputs("Payload", ["measurements", "raw_MB_per_image", "stored_MB_per_image", "ops_per_image_G",
        "processing_s_per_image", "energy_per_image_J"]);
    let c = cubesat_checks::outputs("Comms", ["sent_MB", "stored_MB", "lost_MB", "made_MB_day", "capacity_MB_day", "contact_percent"]);
    let lo = this.lo; let hi = this.hi; let n = this.passes;
    cubesat_checks::report(this.source, [
        meets("CS-001", "localTime", "LocalTimeHeld", #{ ltdnH: o.ltdn_h }),
        meets("CS-002", "lifetime", "LifetimeReached", #{ lifetimeYears: o.lifetime_years }),
        meets("CS-003", "nadirPointing", "PointingHeld", #{ errorDeg: hi.error }),
        meets("CS-004", "wheelMargin", "MomentumMargin", #{ momentumPercent: hi.momentum }),
        meets("CS-005", "batteryReserve", "BatteryAboveReserve", #{ lowestPercent: lo.battery }),
        meets("CS-006", "energyBalance", "EnergyRecovered", #{ finalPercent: p.battery_percent }),
        meets("CS-007", "batteryTemperature", "BatteryTemperatureSafe",
            #{ coldestDegC: lo.batteryTemp_degC, warmestDegC: hi.batteryTemp_degC }),
        meets("CS-008-svalbard", "groundContacts", "PassesPerDay", #{ passes: n.Svalbard }),
        meets("CS-008-troll", "groundContacts", "PassesPerDay", #{ passes: n.Troll }),
        meets("CS-008-inuvik", "groundContacts", "PassesPerDay", #{ passes: n.Inuvik }),
        meets("CS-009", "downlinkCapacity", "DownlinkMargin",
            #{ capacityMBDay: c.capacity_MB_day, madeMBDay: c.made_MB_day }),
        meets("CS-010", "dataKept", "NothingLost", #{ lostMB: c.lost_MB }),
    ], [
        // Orbit and drag
        [cubesat_checks::within(o.semi_major_axis_km, 6926.0, 6930.0), "semi-major axis is 6928 km: " + o.semi_major_axis_km],
        [cubesat_checks::within(o.inclination_deg, 97.55, 97.65), "sun-synchronous inclination 97.6 deg: " + o.inclination_deg],
        [cubesat_checks::within(o.raan_deg, 68.3, 68.7), "J2 turns the orbit plane east 0.986 deg a day: " + o.raan_deg],
        [cubesat_checks::within(lo.west, 23.84, 24.04) && cubesat_checks::within(hi.west, 23.84, 24.04),
            "Earth turns 23.94 deg under every orbit, so the ground track moves west: " + lo.west + " to " + hi.west],
        [cubesat_checks::within(o.period_min, 95.5, 95.8), "period 95.65 min: " + o.period_min],
        [cubesat_checks::within(o.eclipse_min, 33.0, 36.0), "eclipse about 34.5 min an orbit: " + o.eclipse_min],
        [cubesat_checks::within(o.orbit_number, 15.0, 17.0), "a day is fifteen orbits: " + o.orbit_number],
        [cubesat_checks::within(o.decay_m_day, 15.0, 45.0), "drag lowers the orbit 15-45 m a day at mean solar activity: " + o.decay_m_day],
        // Attitude control
        // At 1000x the goal steps once a frame, 17 s of orbit time; the minute average reads a little low.
        [cubesat_checks::within(a.rate_deg_s, 0.055, 0.066), "turning once an orbit, 360/5739 deg/s: " + a.rate_deg_s],
        [cubesat_checks::within(hi.swing, 0.0, 1.0), "the X axis holds still in space, deg of swing: " + hi.swing],
        [cubesat_checks::within(a.momentum_percent, 0.0, 5.0), "magnetorquers keep the wheels unloaded: " + a.momentum_percent],
        [cubesat_checks::within(a.power_W, 0.5, 0.8), "wheels and coils while tracking: " + a.power_W],
        // Power
        [cubesat_checks::within(lo.voltage, 7.0, 8.4), "2S Li-ion pack above 7 V: " + lo.voltage],
        [cubesat_checks::within(hi.voltage, 7.5, 8.45), "charging stops at 4.2 V a cell: " + hi.voltage],
        [cubesat_checks::within(hi.current, 1.0, 1.46), "charge current held at the 0.5 C limit: " + hi.current],
        [cubesat_checks::within(p.loadPower_W, 4.0, 20.0), "load between the bus alone and everything on: " + p.loadPower_W],
        // Thermal
        [cubesat_checks::within(lo.panelTemp_degC, -80.0, -30.0), "solar array cold in eclipse: " + lo.panelTemp_degC],
        [cubesat_checks::within(hi.panelTemp_degC, 50.0, 90.0), "solar array hot in sunlight: " + hi.panelTemp_degC],
        [cubesat_checks::within(lo.structureTemp_degC, 0.0, 20.0), "structure coldest: " + lo.structureTemp_degC],
        [cubesat_checks::within(hi.structureTemp_degC, 15.0, 35.0), "structure warmest: " + hi.structureTemp_degC],
        [cubesat_checks::within(lo.batteryTemp_degC, 5.0, 25.0), "battery coldest, inside 0-45 C: " + lo.batteryTemp_degC],
        [cubesat_checks::within(hi.batteryTemp_degC, 10.0, 35.0), "battery warmest, inside 0-45 C: " + hi.batteryTemp_degC],
        // Payload
        [cubesat_checks::within(y.raw_MB_per_image, 25.1, 25.2), "a 2048 x 2048 x 4 band 12-bit photo is 25.2 MB: " + y.raw_MB_per_image],
        [cubesat_checks::within(y.stored_MB_per_image, 7.1, 7.3), "compressed 3.5:1 it is 7.2 MB: " + y.stored_MB_per_image],
        [cubesat_checks::within(y.ops_per_image_G, 2.5, 2.55), "processing a photo takes 2.5 G operations: " + y.ops_per_image_G],
        [cubesat_checks::within(y.processing_s_per_image, 1.2, 1.3), "1.26 s on a 2 GOPS flight computer: " + y.processing_s_per_image],
        [cubesat_checks::within(y.energy_per_image_J, 32.0, 34.0), "33 J a photo, camera and processing: " + y.energy_per_image_J],
        [cubesat_checks::within(y.measurements, 1150.0, 1400.0), "photos on the day side, every 30 s: " + y.measurements],
        // Ground stations and data
        [cubesat_checks::within(n.Svalbard, 12, 16), "Svalbard passes in a day: " + n.Svalbard],
        [cubesat_checks::within(n.Troll, 9, 14), "Troll passes in a day: " + n.Troll],
        [cubesat_checks::within(n.Inuvik, 8, 13), "Inuvik passes in a day: " + n.Inuvik],
        [cubesat_checks::within(c.contact_percent, 12.0, 30.0), "a station in view part of the time: " + c.contact_percent],
        [cubesat_checks::within(c.made_MB_day, 3800.0, 5400.0), "payload makes 4-5 GB a day: " + c.made_MB_day],
        [cubesat_checks::within(c.sent_MB, 3000.0, 6000.0), "most of the day's photos are on the ground: " + c.sent_MB],
        // Battery health
        [cubesat_checks::within(p.cycles, 2.0, 6.0), "equivalent charge cycles in a day: " + p.cycles],
        [cubesat_checks::within(p.capacity_percent, 99.95, 100.0), "ageing over a day is tiny: " + p.capacity_percent],
    ], "CUBESAT MISSION MATCHES DESIGN", "CUBESAT_MISSION");
}
