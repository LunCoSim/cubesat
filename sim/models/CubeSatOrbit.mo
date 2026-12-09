model CubeSatOrbit "Circular CubeSat orbit as a closed-form function of time, outputs position and velocity in the scene's physics frame."
  // Closed form, not an integrator: the answer is exact at any time step, so it
  // stays right when time is sped up. Plain Modelica, no imports.
  //
  // Frame: the scene's physics frame. Its origin is the site anchor (above the
  // equator at lon 0, at the orbit altitude); +Y is up, so Earth's centre is at
  // (0, -a, 0). The orbit starts at the origin, heading along `heading`.

  parameter Real mu = 3.986004418e14 "gravitational parameter of Earth (m3/s2)";
  parameter Real a = 6928137.0 "orbit radius = Earth radius + 550 km (m)";
  parameter Real inclination_deg = 97.6 "inclination (deg)";
  parameter Real pi = 3.141592653589793;
  parameter Real inc = inclination_deg * pi / 180.0;
  parameter Real n = sqrt(mu / (a * a * a)) "mean motion (rad/s)";

  // In-plane unit vectors: e1 = up at start, e2 = along-track at start
  // (ground-track heading = east*cos(i) + north*sin(i); +X east, -Z north).
  parameter Real e2x = cos(inc);
  parameter Real e2z = -sin(inc);

  output Real position_x "(m)";
  output Real position_y "(m)";
  output Real position_z "(m)";
  output Real velocity_x "(m/s)";
  output Real velocity_y "(m/s)";
  output Real velocity_z "(m/s)";
  output Real altitude_m "(m), above a sphere of Earth's equatorial radius";
equation
  position_x = a * sin(n * time) * e2x;
  position_y = a * cos(n * time) - a;
  position_z = a * sin(n * time) * e2z;
  velocity_x = a * n * cos(n * time) * e2x;
  velocity_y = -a * n * sin(n * time);
  velocity_z = a * n * cos(n * time) * e2z;
  altitude_m = a - 6378137.0;
end CubeSatOrbit;
