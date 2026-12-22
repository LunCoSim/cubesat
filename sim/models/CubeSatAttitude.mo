model CubeSatAttitude
  "Attitude determination and control of a 3U CubeSat: rigid body, three reaction wheels, magnetorquer momentum dumping"
  // Frames. The attitude q = [q_x, q_y, q_z, q_w] turns the body axes into the
  // CubeSat's parent frame, which keeps a fixed orientation in space (it does
  // not turn with the orbit). Body axes: +Y the solar panels' side, -Y the
  // camera, X along the orbit normal when pointing. Rates and torques are in
  // body axes.
  //
  // Guidance (where to point: Earth or the Sun) is the flight software's mode
  // logic and comes in as the goal attitude. This model is the control and the
  // physics: a rate-limited quaternion feedback controller (eigenaxis turns,
  // Wie, Space Vehicle Dynamics and Control, ch. 7), Euler's equations with the
  // wheels' momentum, the gravity-gradient torque, wheel saturation and power.
  //
  // Simplifications: perfect attitude knowledge (no sensor noise); the
  // magnetorquers unload the wheels with a torque along any axis, where a real
  // one acts only across the geomagnetic field; no aerodynamic or solar torque
  // (both under 1e-8 N m at 550 km, below the gravity gradient).

  // Mass properties: 4 kg, 10 x 10 x 34 cm body plus four deployed panels at +Y
  parameter Real Jxx(unit="kg.m2") = 0.055;
  parameter Real Jyy(unit="kg.m2") = 0.030;
  parameter Real Jzz(unit="kg.m2") = 0.055;

  // Reaction wheels, one on each body axis (a typical CubeSat wheel class)
  parameter Real torqueMax(unit="N.m") = 2.0e-3 "Largest wheel torque";
  parameter Real momentumMax(unit="N.m.s") = 20e-3 "Wheel momentum at its top speed";
  parameter Real wheelInertia(unit="kg.m2") = 2.4e-5 "So the top speed is about 8000 rpm";
  parameter Real wheelIdle_W(unit="W") = 0.18 "Electronics of one wheel";
  parameter Real motorEfficiency = 0.6;
  parameter Real friction(unit="N.m.s") = 1.0e-8 "Viscous bearing friction";

  // Controller: rotation-angle error to a rate request, rate error to torque
  parameter Real slewRateMax(unit="deg/s") = 2.0 "Fastest turn";
  parameter Real angleGain(unit="1/s") = 0.3;
  parameter Real rateGain(unit="1/s") = 1.0;

  // Magnetorquers unload the wheels
  parameter Real dumpGain(unit="1/s") = 2e-3;
  parameter Real dumpTorqueMax(unit="N.m") = 5e-6 "0.2 A m2 in a 25 uT field";
  parameter Real dumpPower_W(unit="W") = 0.25 "All three coils at full current";

  // Start: camera to Earth at the scene's epoch, 21 Dec 2026 12:00 TDB, already
  // turning with the orbit. Another epoch or orbit needs another attitude;
  // CubeSat::TimeRates checks it.
  parameter Real q0[4] = {0.80947, 0.01789, -0.56853, 0.14563} "Start attitude quaternion";
  parameter Real orbitRate(unit="rad/s") = 1.0947e-3 "Turn rate about X, the orbit normal";

  parameter Real mu(unit="m3/s2") = 3.986004418e14;
  // The goal arrives once a frame; at 1000x that is every 17 s of orbit time
  // and the wheels finish each small turn within it, so the rate is shown as
  // an average that reads the same at every time rate.
  parameter Real rateWindow(unit="s") = 60;

  // The pointing loop settles in seconds. Above this rate one step of the
  // simulation spans minutes, which the solver cannot follow, and the loop has
  // settled within the step anyway.
  parameter Real paceMax = 6000 "Fastest rate the pointing loop itself is run at";

  input Real clock_rate = 1 "Orbit seconds per second of simulation";
  input Real goal_x = 0 "Goal attitude quaternion";
  input Real goal_y = 0;
  input Real goal_z = 0;
  input Real goal_w = 1;
  input Real earth_direction_x = 0 "Unit vector to Earth's centre, parent frame";
  input Real earth_direction_y = -1;
  input Real earth_direction_z = 0;
  input Real earth_distance(unit="m") = 6928137;

  output Real q_x(start = q0[1], fixed = true) "Attitude quaternion, body to parent";
  output Real q_y(start = q0[2], fixed = true);
  output Real q_z(start = q0[3], fixed = true);
  output Real q_w(start = q0[4], fixed = true);
  output Real rate_deg_s(unit="deg/s") "How fast the body turns, averaged over a minute of orbit time";
  output Real pointingError_deg(unit="deg") "Angle between the attitude and the goal";
  output Real wheelSpeedX_rpm(unit="rpm");
  output Real wheelSpeedY_rpm(unit="rpm");
  output Real wheelSpeedZ_rpm(unit="rpm");
  output Real momentum_percent(unit="1") "Fullest wheel, of its capacity";
  output Real totalMomentum_uNms(unit="uN.m.s") "Body and wheels together: only an outside torque changes it";
  output Real gravityTorque_uNm(unit="uN.m") "Gravity-gradient torque";
  output Real power_W(unit="W") "Wheels and magnetorquers";
  output Real loop_gain(unit="1/s") "The pointing loop's gain; guidance aims ahead by its lag";

  Real wx(start = orbitRate, fixed = true) "Body rate, rad/s";
  Real wy(start = 0, fixed = true);
  Real wz(start = 0, fixed = true);
  Real hx(start = 0, fixed = true) "Wheel momentum along each body axis";
  Real hy(start = 0, fixed = true);
  Real hz(start = 0, fixed = true);
  Real rateMean(start = orbitRate, fixed = true) "Turn rate averaged over rateWindow, rad/s";

protected
  Real gs "Sign that takes the short way to the goal";
  Real ex, ey, ez, ew "Error quaternion: goal conjugate times attitude";
  Real ax, ay, az, angle "Rotation-vector error, rad";
  Real rateLimit "Scale that caps the requested rate";
  Real rx, ry, rz "Requested body rate";
  Real cx, cy, cz "Torque the controller asks of the body";
  Real torqueScale "Scale that keeps the torque within the wheels' limit";
  Real tx, ty, tz "Torque the wheels put on the body";
  Real fx, fy, fz "Bearing friction: slows a wheel and drags the body the same way";
  Real dx, dy, dz "Magnetorquer torque";
  Real dumpScale;
  Real nx, ny, nz "Earth's direction in body axes";
  Real gg "3 mu / r^3";
  Real gx, gy, gz "Gravity-gradient torque";
  Real Hx, Hy, Hz "Total angular momentum in body axes";
  Real norm2;
  Real pace "Rate this model runs at";
equation
  loop_gain = angleGain;
  pace = min(clock_rate, paceMax);

  // Error quaternion e = conj(goal) * q, taken the short way round
  gs = if goal_x*q_x + goal_y*q_y + goal_z*q_z + goal_w*q_w < 0 then -1 else 1;
  ew = gs*(goal_w*q_w + goal_x*q_x + goal_y*q_y + goal_z*q_z);
  ex = gs*(goal_w*q_x - q_w*goal_x - (goal_y*q_z - goal_z*q_y));
  ey = gs*(goal_w*q_y - q_w*goal_y - (goal_z*q_x - goal_x*q_z));
  ez = gs*(goal_w*q_z - q_w*goal_z - (goal_x*q_y - goal_y*q_x));
  // atan2, not acos: acos near 1 turns the solver tolerance into tenths of a degree
  angle = 2*atan2(sqrt(ex^2 + ey^2 + ez^2), abs(ew));
  ax = 2*ex; ay = 2*ey; az = 2*ez;

  // Outer loop: turn back at angleGain, no faster than the slew limit
  rateLimit = max(1, angleGain*sqrt(ax^2 + ay^2 + az^2)/(slewRateMax*3.141592653589793/180));
  rx = -angleGain*ax/rateLimit;
  ry = -angleGain*ay/rateLimit;
  rz = -angleGain*az/rateLimit;

  fx = friction*hx/wheelInertia; fy = friction*hy/wheelInertia; fz = friction*hz/wheelInertia;

  // Inner loop: rate error to torque, with the known torques cancelled
  Hx = Jxx*wx + hx; Hy = Jyy*wy + hy; Hz = Jzz*wz + hz;
  cx = Jxx*rateGain*(rx - wx) + (wy*Hz - wz*Hy) - gx - dx - fx;
  cy = Jyy*rateGain*(ry - wy) + (wz*Hx - wx*Hz) - gy - dy - fy;
  cz = Jzz*rateGain*(rz - wz) + (wx*Hy - wy*Hx) - gz - dz - fz;
  torqueScale = max(1, max(abs(cx), max(abs(cy), abs(cz)))/torqueMax);
  // A wheel at its top speed cannot push further the same way
  tx = cx/torqueScale*(if hx*cx < 0 then 1 - min(1, (abs(hx)/momentumMax)^8) else 1);
  ty = cy/torqueScale*(if hy*cy < 0 then 1 - min(1, (abs(hy)/momentumMax)^8) else 1);
  tz = cz/torqueScale*(if hz*cz < 0 then 1 - min(1, (abs(hz)/momentumMax)^8) else 1);

  // Gravity gradient: 3 mu / r^3 (n x J n), n the nadir in body axes (R(q)^T e)
  nx = (1 - 2*(q_y^2 + q_z^2))*earth_direction_x + 2*(q_x*q_y + q_z*q_w)*earth_direction_y + 2*(q_x*q_z - q_y*q_w)*earth_direction_z;
  ny = 2*(q_x*q_y - q_z*q_w)*earth_direction_x + (1 - 2*(q_x^2 + q_z^2))*earth_direction_y + 2*(q_y*q_z + q_x*q_w)*earth_direction_z;
  nz = 2*(q_x*q_z + q_y*q_w)*earth_direction_x + 2*(q_y*q_z - q_x*q_w)*earth_direction_y + (1 - 2*(q_x^2 + q_y^2))*earth_direction_z;
  gg = 3*mu/max(6.4e6, earth_distance)^3;
  gx = gg*(Jzz - Jyy)*ny*nz;
  gy = gg*(Jxx - Jzz)*nz*nx;
  gz = gg*(Jyy - Jxx)*nx*ny;

  // Magnetorquers pull the stored wheel momentum out
  dumpScale = max(1, dumpGain*sqrt(hx^2 + hy^2 + hz^2)/dumpTorqueMax);
  dx = -dumpGain*hx/dumpScale;
  dy = -dumpGain*hy/dumpScale;
  dz = -dumpGain*hz/dumpScale;

  // Euler's equations with wheels (body gets t + f, wheels get -t - f), and kinematics
  Jxx*der(wx) = pace*(tx + fx + gx + dx - (wy*Hz - wz*Hy));
  Jyy*der(wy) = pace*(ty + fy + gy + dy - (wz*Hx - wx*Hz));
  Jzz*der(wz) = pace*(tz + fz + gz + dz - (wx*Hy - wy*Hx));
  der(hx) = pace*(-tx - fx);
  der(hy) = pace*(-ty - fy);
  der(hz) = pace*(-tz - fz);
  norm2 = q_x^2 + q_y^2 + q_z^2 + q_w^2;
  der(q_x) = pace*(0.5*(q_w*wx + q_y*wz - q_z*wy) + 0.5*(1 - norm2)*q_x);
  der(q_y) = pace*(0.5*(q_w*wy + q_z*wx - q_x*wz) + 0.5*(1 - norm2)*q_y);
  der(q_z) = pace*(0.5*(q_w*wz + q_x*wy - q_y*wx) + 0.5*(1 - norm2)*q_z);
  der(q_w) = pace*(-0.5*(q_x*wx + q_y*wy + q_z*wz) + 0.5*(1 - norm2)*q_w);

  der(rateMean) = pace*(sqrt(wx^2 + wy^2 + wz^2) - rateMean)/rateWindow;
  rate_deg_s = rateMean*180/3.141592653589793;
  pointingError_deg = angle*180/3.141592653589793;
  wheelSpeedX_rpm = hx/wheelInertia*60/(2*3.141592653589793);
  wheelSpeedY_rpm = hy/wheelInertia*60/(2*3.141592653589793);
  wheelSpeedZ_rpm = hz/wheelInertia*60/(2*3.141592653589793);
  momentum_percent = 100*max(abs(hx), max(abs(hy), abs(hz)))/momentumMax;
  totalMomentum_uNms = 1e6*sqrt(Hx^2 + Hy^2 + Hz^2);
  gravityTorque_uNm = 1e6*sqrt(gx^2 + gy^2 + gz^2);
  power_W = 3*wheelIdle_W + (abs(tx*hx) + abs(ty*hy) + abs(tz*hz))/wheelInertia/motorEfficiency
    + friction*(hx^2 + hy^2 + hz^2)/wheelInertia^2
    + dumpPower_W*sqrt(dx^2 + dy^2 + dz^2)/dumpTorqueMax;
end CubeSatAttitude;
