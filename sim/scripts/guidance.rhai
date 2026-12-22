// Guidance: where the CubeSat points. Runs in every simulation step, so the
// flight is the same on a slow computer and on a fast one; a program that runs
// once per drawn frame would send the goal late when frames are slow. It also
// turns the CubeSat's body to the attitude the model computed.
const SAT = "/CubeSatLeo/CubeSat";

fn simulation_dependencies(me, ctx) {
    let attitude = find_path(SAT + "/Attitude");
    let orbit = find_path(SAT + "/OrbitInfo");
    let to_earth = find_path(SAT + "/Surroundings/ToEarth");
    #{ modelica_entities: [attitude, orbit], entity_reads: [attitude, orbit, to_earth, find_path("/CubeSatLeo/Sun"), find_path(SAT)],
       entity_writes: [attitude, find_path(SAT + "/Body")], query_reads: ["ReadPorts"], required_inputs: [] }
}

// Quaternion [x, y, z, w] of the frame whose axes are the unit vectors x, y, z.
fn frame(x, y, z) {
    let t = x[0] + y[1] + z[2];
    if t > 0.0 {
        let s = 2.0 * sqrt(t + 1.0);
        return [(y[2] - z[1]) / s, (z[0] - x[2]) / s, (x[1] - y[0]) / s, 0.25 * s];
    }
    if x[0] > y[1] && x[0] > z[2] {
        let s = 2.0 * sqrt(1.0 + x[0] - y[1] - z[2]);
        return [0.25 * s, (y[0] + x[1]) / s, (z[0] + x[2]) / s, (y[2] - z[1]) / s];
    }
    if y[1] > z[2] {
        let s = 2.0 * sqrt(1.0 + y[1] - x[0] - z[2]);
        return [(y[0] + x[1]) / s, 0.25 * s, (z[1] + y[2]) / s, (z[0] - x[2]) / s];
    }
    let s = 2.0 * sqrt(1.0 + z[2] - x[0] - y[1]);
    [(z[0] + x[2]) / s, (z[1] + y[2]) / s, 0.25 * s, (x[1] - y[0]) / s]
}

// Frame with +Y along `up` and +X as close as possible to `side`.
fn pointing(up, side) {
    let x = vnorm(vsub(side, vscale(up, vdot(side, up))));
    frame(x, up, vcross(x, up))
}

fn direction(prim, names) {
    let values = #{};
    for port in read_ports(prim, names).ports { values[port.name] = port.value; }
    let v = [];
    for name in names {
        let value = values[name];
        if value == () { return (); }
        v.push(value);
    }
    if vlen(v) < 0.5 { () } else { vnorm(v) }
}

// Unit vector to the Sun in the CubeSat's parent-aligned axes, from the sunlight itself.
fn sun_direction() {
    let light = qrot(world_rotation_quat(find("/CubeSatLeo/Sun")), [0.0, 0.0, 1.0]);
    qrot(quat_inverse(world_rotation_quat(find(SAT))), light)
}

// How far ahead of the target to aim, in orbit seconds. A loop that chases a
// steadily turning goal trails it by 1/gain; one that settles within a step of
// `step` seconds does not trail. This holds for both and for all between.
fn aim_ahead(step, gain) {
    if step <= 0.0 { return 0.0; }
    let left = exp(-gain * step);
    step * left / (1.0 - left)
}

// `v` turned by `angle` radians about the unit vector `axis` across it.
fn turned(v, axis, angle) { vadd(vscale(v, cos(angle)), vscale(vcross(axis, v), sin(angle))) }

fn aim_at(goal) {
    write_ports(find(SAT + "/Attitude"), [["goal_x", goal[0]], ["goal_y", goal[1]], ["goal_z", goal[2]], ["goal_w", goal[3]]]);
}

fn on_start(me, ctx) {
    this.aimed = false;     // a goal has been set from the orbit
    this.target = "earth";  // nadir pointing: the camera looks straight down
    this.flown = ();        // the frame the attitude model last steered to
    this.flown_target = "earth";
    subscribe("runtime.ui.action");
}

fn on_event(me, evt, ctx) {
    if evt.name != "runtime.ui.action" { return; }
    switch evt.value.action {
        "cubesat.sun" => this.target = "sun",
        "cubesat.earth" => this.target = "earth",
        _ => {}
    }
}

fn on_tick(me, ctx) {
    // The rate of this very step. `clock_snapshot` is as old as the last frame.
    let rate = read_ports(find(SAT), ["celestial_rate"]).ports[0].value;
    if rate == () { return; }

    let q = #{};
    for port in read_ports(find(SAT + "/Attitude"), ["q_x", "q_y", "q_z", "q_w", "loop_gain"]).ports { q[port.name] = port.value; }
    if q.q_x == () || q.q_y == () || q.q_z == () || q.q_w == () || q.loop_gain == () { return; }
    let attitude = [q.q_x, q.q_y, q.q_z, q.q_w];
    // It starts pointed at Earth: hold that until the orbit is known.
    if !this.aimed { aim_at(attitude); set_local_rotation(find(SAT + "/Body"), attitude); }

    let earth = direction(find(SAT + "/Surroundings/ToEarth"), ["direction_x", "direction_y", "direction_z"]);
    if earth == () { return; }
    // The orbit normal comes from the orbit's own velocity. The path over the
    // ground would not do: Earth turns under it, up to 4 deg off the orbit.
    let started = read_ports(find(SAT + "/OrbitInfo"), ["mission_time_h"]).ports[0].value;
    if started == () || started <= 0.0 { return; }
    let normal = direction(find(SAT + "/OrbitInfo"), ["normal_x", "normal_y", "normal_z"]);
    if normal == () { return; }

    // Guidance. Sun: panels (+Y) to the Sun. Earth: the camera (-Y) straight
    // down, which turns the CubeSat once per orbit. In both, X stays on the
    // orbit normal. The attitude model turns there with its wheels.
    let orbit_rate = 2.0 * PI() / (read_ports(find(SAT + "/OrbitInfo"), ["period_min"]).ports[0].value * 60.0);
    let step = rate * dt();
    let sun = this.target == "sun";
    // Where to point `seconds` of orbit time from this step.
    let target = |seconds| pointing(if sun { sun_direction() } else {
        turned(vscale(earth, -1.0), normal, orbit_rate * seconds)
    }, normal);

    // The attitude and the sight line are from the start of this step. The model
    // flies to its end, and the sensors and the window meet the CubeSat with the
    // sky of that moment: at 1000x a degree of orbit later, at 34 000x 35. So aim
    // at the end of the step, and show the attitude carried there with its target.
    let now = target.call(step);
    let shown = attitude;
    if this.flown != () && this.flown_target == this.target {
        shown = quat_array(quat_from(now) * quat_inverse(quat_from(this.flown)) * quat_from(attitude));
    }
    set_local_rotation(find(SAT + "/Body"), shown);
    this.flown = now;
    this.flown_target = this.target;

    aim_at(target.call(step + aim_ahead(step, q.loop_gain)));
    this.aimed = true;
}
