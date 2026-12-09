// @timing presentation
// Opens the twin on the camera that rides on the CubeSat and runs the sky clock 16x.
const SPEED = 16.0;

fn on_start(me, ctx) {
    let reply = cmd("SetActiveCamera", #{name: "FollowCam"});
    if reply.ok != true { notify_kind("Follow camera rejected: " + reply.to_string(), "error"); }
    let rate = cmd("SetCelestialClock", #{scale: SPEED});
    if rate.ok != true { notify_kind("Sky clock rate rejected: " + rate.to_string(), "error"); }
}
