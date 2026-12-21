// Shared by the verification cases in sim/scripts/tests: read the subsystem
// models' outputs, judge a requirement of requirements/cubesat.sysml, and
// report the requirements and the model checks as one verdict.

/// The outputs `names` of the CubeSat's subsystem model `prim`.
fn outputs(prim, names) {
    let values = #{};
    let record = query("ReadPorts", #{ api_id: find_path("/CubeSatLeo/CubeSat/" + prim), port_names: names });
    if record == () || record.ports == () { return values; }
    for port in record.ports {
        if port.direction == "out" { values[port.name] = port.value; }
    }
    values
}

fn within(v, lo, hi) { v != () && v >= lo && v <= hi }

/// The smaller or larger of the extreme so far and a new sample.
fn lower(old, v) { if v == () { old } else if old == () || v < old { v } else { old } }
fn higher(old, v) { if v == () { old } else if old == () || v > old { v } else { old } }

/// Judge `values` with the limit that the SysML requirement owns.
fn requirement(id, verification, name, constraint, values) {
    sysml_requirements::constraint_check(id, "cubesat", "CubeSat::" + name,
        "CubeSat::" + verification, "CubeSat::" + constraint, values, "derived", 0.0)
}

/// Report `requirements`, and `model`: `[ok, text]` pairs that compare the
/// models with their design values. One failed pair fails the verdict.
fn report(source, requirements, model, title, channel) {
    let result = sysml_requirements::evaluate(source, requirements);
    if result.non_pass_results == () { result.non_pass_results = []; }
    for check in model {
        if check[0] == true { continue; }
        result.non_pass_results.push("model check: " + check[1]);
        result.ok = false;
        if result.verdict == "pass" { result.verdict = "fail"; }
    }
    report_structured_verdict(result, title, channel);
}
