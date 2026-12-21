// Verification `CubeSat::GroundLinks`. LunCoSim's link kernel places the
// CubeSat and the stations and decides who sees whom; this test works the same
// geometry out on its own, from the orbit model's position and each station's
// coordinates on the WGS84 ellipsoid. First at 16x: the CubeSat is drawn where
// the orbit model has it, seen from three stations at once. Then half a day at
// 240x: a link is up when the CubeSat stands above 5 degrees and down when it
// does not, and the radio has a rate exactly while there is a link.
const STATIONS = ["Svalbard", "Troll", "Inuvik"];
const FAST = 240.0;
const PLACE_S = 120.0;        // seconds of orbit spent on the first part
const DURATION_S = 43200.0;   // half a day: every station has passes
const MASK_DEG = 5.0;
// The kernel's Earth is a sphere: up to 21 km from the ellipsoid, 0.2 deg.
const PLACE_KM = 30.0;
// The link also follows the orbit a step or two later, 4 s a step at 240x.
const MARGIN_DEG = 1.0;
const DEG = 0.017453292519943295;

fn model(name) { find_path("/CubeSatLeo/CubeSat/" + name) }
fn station(name) { find_path("/CubeSatLeo/GroundStations/" + name) }
fn feed(name) { find_path("/CubeSatLeo/GroundStations/" + name + "/Antenna/YawHead/DishGimbal/DishHead/LinkAperture") }

fn simulation_dependencies(me, ctx) {
    let ids = [model("Orbit"), model("Comms")];
    let reads = ids + [model("Antenna")];
    for name in STATIONS { reads.push(station(name)); reads.push(feed(name)); }
    #{ modelica_entities: ids, entity_reads: reads, entity_writes: [],
       query_reads: ["ReadPorts", "Links", "QueryUsdPrim"], required_inputs: [] }
}

fn on_start(me, ctx) {
    this.checks = [];
    this.start = ();
    this.sites = #{};
    this.seen = #{};
    this.off_km = #{};
    for name in STATIONS {
        let at = query("QueryUsdPrim", #{ path: "/CubeSatLeo/GroundStations/" + name,
            attrs: ["lunco:anchor:lat", "lunco:anchor:lon", "lunco:anchor:height"] }).attrs;
        this.sites[name] = #{ lat: at["lunco:anchor:lat"], lon: at["lunco:anchor:lon"], height: at["lunco:anchor:height"] };
        this.seen[name] = #{ up: 0, down: 0, wrong: 0 };
        this.off_km[name] = ();
    }
    this.fast = false;
    this.steady = 0;          // steps since a link last came or went
    this.linked = ();
    this.radio_wrong = 0;
    this.samples = 0;
    this.done = false;
}

// Distance and elevation of the CubeSat at a station, on the ellipsoid.
fn seen_from(site, o) {
    let e2 = 0.0066943799901;
    let lat = site.lat * DEG;
    let sidereal = (280.46061837 + 360.98564736629 * (o.orbit_time_s - 69.184) / 86400.0) * DEG + site.lon * DEG;
    let n = 6378137.0 / sqrt(1.0 - e2 * sin(lat) * sin(lat));
    let up = [cos(lat) * cos(sidereal), cos(lat) * sin(sidereal), sin(lat)];
    let d = [o.position_x - (n + site.height) * up[0], o.position_y - (n + site.height) * up[1],
        o.position_z - (n * (1.0 - e2) + site.height) * up[2]];
    let range = sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2]);
    let sine = (d[0] * up[0] + d[1] * up[1] + d[2] * up[2]) / range;
    #{ range_m: range, elevation_deg: asin(sine) / DEG }
}

fn on_tick(me, ctx) {
    if this.done { return; }
    let jd = clock_snapshot().celestial_epoch_jd;
    if this.start == () { this.start = jd; return; }
    let flown = (jd - this.start) * 86400.0;
    if flown < 2.0 { return; }     // the first steps settle the links
    let o = cubesat_checks::outputs("Orbit", ["orbit_time_s", "position_x", "position_y", "position_z"]);

    if flown < PLACE_S {
        for name in STATIONS {
            let drawn = query("ReadPorts", #{ api_id: feed(name), port_names: ["link_satellite_range_m"] }).ports[0].value;
            let off = abs(drawn - seen_from(this.sites[name], o).range_m) / 1000.0;
            this.off_km[name] = cubesat_checks::higher(this.off_km[name], off);
        }
        return;
    }
    if !this.fast { this.fast = true; cmd("SetCelestialClock", #{ scale: FAST }); return; }

    let graph = links();
    let count = 0;
    for name in STATIONS {
        let seen = this.seen[name];
        let elevation = seen_from(this.sites[name], o).elevation_deg;
        let up = linked(graph, model("Antenna"), station(name));
        if up { seen.up += 1; count += 1; } else { seen.down += 1; }
        if (elevation > MASK_DEG + MARGIN_DEG && !up) || (elevation < MASK_DEG - MARGIN_DEG && up) { seen.wrong += 1; }
        this.seen[name] = seen;
    }
    // The radio follows its link within a step or two: skip the steps after a change.
    this.steady = if count == this.linked { this.steady + 1 } else { 0 };
    this.linked = count;
    let rate = cubesat_checks::outputs("Comms", ["dataRate_Mbit_s"]).dataRate_Mbit_s;
    if this.steady > 3 && (rate > 0.0) != (count > 0) { this.radio_wrong += 1; }
    this.samples += 1;
    if flown < DURATION_S { return; }

    for name in STATIONS {
        let seen = this.seen[name];
        this.checks.push(t_true(this.off_km[name] != () && this.off_km[name] < PLACE_KM,
            "from " + name + " the CubeSat is drawn where the orbit model has it: " + this.off_km[name] + " km off"));
        this.checks.push(t_true(seen.up > 0 && seen.down > 0, name + "'s link comes and goes: " + seen));
        this.checks.push(t_true(seen.wrong == 0, "and is up only above 5 degrees"));
    }
    this.checks.push(t_true(this.radio_wrong == 0,
        "the radio has a rate exactly while there is a link: " + this.radio_wrong + " wrong of " + this.samples));
    this.done = true;
    report_verdict(this.checks, "CUBESAT GROUND LINKS", "CUBESAT_LINKS");
}
