// Guidance: where the CubeSat points. Runs in every simulation step, so the
// flight is the same on a slow computer and on a fast one; a program that runs
// once per drawn frame would send the goal late when frames are slow. It also
// tells the models the sky clock's speed and turns the CubeSat's body to the
// attitude the model computed.
const SAT = "/CubeSatLeo/CubeSat";
const ON_CLOCK = ["Attitude", "Power", "Payload", "Thermal", "Comms"];

fn simulation_dependencies(me, ctx) {
    let models = [];
    for name in ON_CLOCK { models.push(find_path(SAT + "/" + name)); }
    let attitude = find_path(SAT + "/Attitude");
    let to_earth = find_path(SAT + "/Surroundings/ToEarth");
    #{ modelica_entities: models, entity_reads: [attitude, to_earth, find_path("/CubeSatLeo/Sun"), find_path(SAT)],
       entity_writes: models + [find_path(SAT + "/Body")], query_reads: ["ReadPorts"], required_inputs: [] }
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

fn aim_at(goal) {
    write_ports(find(SAT + "/Attitude"), [["goal_x", goal[0]], ["goal_y", goal[1]], ["goal_z", goal[2]], ["goal_w", goal[3]]]);
}

fn on_start(me, ctx) {
    this.side = ();         // orbit normal, found from the motion of Earth's direction
    this.up = ();
    this.rate = ();
    this.target = "earth";  // nadir pointing: the camera looks straight down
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
    let rate = clock_snapshot().celestial_rate;
    if rate != () && rate != this.rate {
        // The models integrate orbit time, so they need the sky clock's speed.
        for name in ON_CLOCK { write_ports(find(SAT + "/" + name), [["clock_rate", rate]]); }
        this.rate = rate;
    }

    let q = #{};
    for port in read_ports(find(SAT + "/Attitude"), ["q_x", "q_y", "q_z", "q_w"]).ports { q[port.name] = port.value; }
    if q.q_x == () || q.q_y == () || q.q_z == () || q.q_w == () { return; }
    let attitude = [q.q_x, q.q_y, q.q_z, q.q_w];
    set_local_rotation(find(SAT + "/Body"), attitude);
    // It starts pointed at Earth: hold that until the flight direction is known.
    if this.side == () { aim_at(attitude); }

    let earth = direction(find(SAT + "/Surroundings/ToEarth"), ["direction_x", "direction_y", "direction_z"]);
    if earth == () { return; }
    let up = vscale(earth, -1.0);
    if this.up == () { this.up = up; return; }
    let moved = vlen(vsub(up, this.up));
    if moved > 0.0005 {
        // A large step is a jump of the clock, not a flight direction.
        if moved < 0.1 {
            let side = vnorm(vcross(this.up, up));
            this.side = if this.side == () { side } else { vnorm(vadd(this.side, vscale(side, 0.1))) };
        }
        this.up = up;
    }
    if this.side == () { return; }

    // Guidance. Sun: panels (+Y) to the Sun. Earth: the camera (-Y) straight
    // down, which turns the CubeSat once per orbit. In both, X stays on the
    // orbit normal. The attitude model turns there with its wheels.
    let goal = pointing(if this.target == "sun" { sun_direction() } else { up }, this.side);
    aim_at(goal);
}
