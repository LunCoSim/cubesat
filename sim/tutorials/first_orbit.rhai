//! First orbit: a lesson for someone new to the twin. Each step waits for the
//! learner's own button press or for what the models show, never for a timer.
//! The buttons are the ones in the CubeSat panel on the right.

hud_perspectives([]);

const POWER = "/CubeSatLeo/CubeSat/Power";

fn simulation_dependencies(me, ctx) {
    let power = find_path(POWER);
    let comms = find_path("/CubeSatLeo/CubeSat/Comms");
    #{ modelica_entities: [power, comms], entity_reads: [power, comms], entity_writes: [],
       query_reads: ["ReadPorts"], required_inputs: [] }
}

fn reading(path, name) {
    let record = query("ReadPorts", #{ api_id: find_path(path), port_names: [name] });
    if record == () || record.ports == () { return (); }
    for port in record.ports { if port.name == name && port.direction == "out" { return port.value; } }
    ()
}

fn in_shadow() { let light = reading(POWER, "sunlight_percent"); light != () && light < 1.0 }
fn in_sunlight() { let light = reading(POWER, "sunlight_percent"); light != () && light > 99.0 }
fn percent(value) { if value == () { "-" } else { "" + (value * 10.0).round() / 10.0 + " %" } }

fn on_start(me, ctx) {
    this.battery_in = ();
    subscribe("runtime.ui.action");
    hint("The CubeSat is a box of 10 x 10 x 34 cm, 550 km above the Earth.\n\nIn the CubeSat panel on the right, under View, press Whole Earth.");
}

fn mission(me, ctx) {
    [
        objective("orbit", #{
            text: "See the whole orbit: press Whole Earth",
            requires_event: "first_orbit.whole_earth",
            on_complete: |m| hint("The line is the orbit; the CubeSat goes round once in 96 minutes. It passes close to both poles, so the Earth turns under it and it sees every place.\n\nPress CubeSat to fly with it again."),
        }),
        objective("follow", #{
            text: "Fly with it again: press CubeSat",
            requires: ["orbit"],
            requires_event: "first_orbit.cubesat",
            on_complete: |m| hint("96 minutes is long to wait. Under Time rate, press 60x: a minute passes every second. The line below the buttons says how much orbit time one step of the simulation covers."),
        }),
        objective("speed", #{
            text: "Speed up time: press 60x or faster",
            requires: ["follow"],
            requires_event: "first_orbit.faster",
            on_complete: |m| hint("Now watch Light and Solar power in the panel. The CubeSat is flying towards the Earth's shadow, where the solar panels give nothing."),
        }),
        objective("eclipse", #{
            text: "Wait for the Earth's shadow",
            requires: ["speed"],
            done: |m| in_shadow(),
            on_complete: |m| emit("lesson.shadow", 0),
        }),
        objective("sunrise", #{
            text: "Come out of the shadow and read the battery",
            requires: ["eclipse"],
            done: |m| in_sunlight(),
            on_complete: |m| emit("lesson.sunrise", 0),
        }),
        objective("photos", #{
            text: "Take more photos: press 5 s",
            requires: ["sunrise"],
            requires_event: "first_orbit.photos",
        }),
    ]
}

fn on_event(me, evt, ctx) {
    if tutorials::navigation(evt, ctx) { return; }
    if evt.name == "runtime.ui.action" {
        switch evt.value.action {
            "cubesat.orbit" => emit("first_orbit.whole_earth", 0),
            "cubesat.follow" => emit("first_orbit.cubesat", 0),
            "cubesat.fast" | "cubesat.faster" | "cubesat.fastest" => emit("first_orbit.faster", 0),
            "cubesat.every5" => emit("first_orbit.photos", 0),
            _ => {}
        }
    }
    if evt.name == "lesson.shadow" {
        this.battery_in = reading(POWER, "battery_percent");
        hint("This is the eclipse: about 34 minutes on every orbit. The battery is at " + percent(this.battery_in)
            + " and carries everything now. Watch it fall until the Sun comes back.");
    }
    if evt.name == "lesson.sunrise" {
        hint("The battery went from " + percent(this.battery_in) + " to " + percent(reading(POWER, "battery_percent"))
            + ". The panels now charge it for the next eclipse.\n\nWhat if the camera worked harder? Under Photo every, press 5 s.");
    }
    if evt.name == "MISSION_COMPLETE" {
        tutorials::finish(ctx, "You flew one orbit through day and night.\n\nClose this card and press Payload at the top left: a photo every 5 s makes about four times more data than the ground stations can receive. The store fills in hours, and then photos are lost.");
    }
}
