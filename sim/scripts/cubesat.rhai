// @timing presentation
// Opens the twin focused on the satellite: the camera that rides on the CubeSat.
fn on_start(me, ctx) {
    let reply = cmd("SetActiveCamera", #{name: "FollowCam"});
    if reply.ok != true { notify_kind("Follow camera rejected: " + reply.to_string(), "error"); }
}
