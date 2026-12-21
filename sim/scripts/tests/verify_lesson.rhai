// Verification `CubeSat::FirstOrbitLesson`. Starts the lesson the way the
// menu does, presses the panel's buttons as a learner would, and checks that
// each step waits for its own cause: a wrong button moves nothing, and the
// eclipse steps follow the light on the panels.
fn simulation_dependencies(me, ctx) {
    let power = find_path("/CubeSatLeo/CubeSat/Power");
    #{ modelica_entities: [power], entity_reads: [power], entity_writes: [],
       query_reads: ["ReadPorts"], required_inputs: [] }
}

fn press(name) { emit("runtime.ui.action", #{ action: name, parameters: #{} }); }

fn on_start(me, ctx) {
    this.wait = 0.0;
    this.next = 0;
    this.events = [];
    this.shadow = false;
    this.done = false;
}

fn on_event(me, evt, ctx) {
    if evt.name.starts_with("first_orbit.") { this.events.push(evt.name); }
    if evt.name != "MISSION_COMPLETE" || this.done { return; }
    this.done = true;
    let light = cubesat_checks::outputs("Power", ["sunlight_percent"]).sunlight_percent;
    report_verdict([
        t_true(this.next == 7, "the lesson ends after its last button, not before: " + this.next),
        t_true(this.shadow, "the CubeSat went through the Earth's shadow"),
        t_true(cubesat_checks::within(light, 99.0, 100.0), "and came back into sunlight: " + light),
        t_true(this.events == ["first_orbit.photos", "first_orbit.whole_earth", "first_orbit.cubesat", "first_orbit.faster", "first_orbit.photos"],
            "every press reached the lesson once: " + this.events),
    ], "CUBESAT FIRST ORBIT LESSON", "CUBESAT_LESSON");
}

fn on_tick(me, ctx) {
    if this.done { return; }
    this.wait += dt();
    if this.wait > 60.0 {
        this.done = true;
        report_verdict([t_true(false, "the lesson moves on; stuck after press " + this.next)], "CUBESAT FIRST ORBIT LESSON", "CUBESAT_LESSON");
        return;
    }
    if this.next == 0 {
        this.next = 1; this.wait = 0.0;
        let started = tutorials::start(#{ scene_asset: "", source_asset: "twin://" + twin_source_identity() + "/sim/tutorials/first_orbit.rhai", reload_policy: "restart" });
        if !started.ok {
            this.done = true;
            report_verdict([t_true(false, "the lesson starts: " + started)], "CUBESAT FIRST ORBIT LESSON", "CUBESAT_LESSON");
        }
        return;
    }
    let light = cubesat_checks::outputs("Power", ["sunlight_percent"]).sunlight_percent;
    if light != () && light < 1.0 { this.shadow = true; }
    // One press a second: first the last step's button, out of turn.
    if this.next <= 5 && this.wait > 1.0 {
        press(["", "cubesat.every5", "cubesat.orbit", "cubesat.follow", "cubesat.faster", "cubesat.every30"][this.next]);
        this.next += 1; this.wait = 0.0;
        return;
    }
    if this.next == 6 && this.shadow && light != () && light > 99.0 && this.wait > 1.0 {
        this.next = 7;
        press("cubesat.every5");
    }
}
