model CubeSatOrbit "Orbit of a CubeSat around Earth: two-body gravity plus J2, with an eclipse flag."
  // Inertial frame centred on Earth, z along the pole (ECI-like). Plain
  // Modelica, no imports, so the same file runs in LunCoSim (Rumoca) and OpenModelica.

  // Earth
  parameter Real mu = 3.986004418e14 "gravitational parameter (m3/s2)";
  parameter Real R_earth = 6378137.0 "equatorial radius (m)";
  parameter Real J2 = 1.08262668e-3 "second zonal harmonic (-)";

  // Orbit at t = 0: circular, starting at the ascending node
  parameter Real altitude0 = 550000.0 "initial altitude (m)";
  parameter Real inclination_deg = 97.6 "inclination (deg), sun-synchronous at this altitude";
  parameter Real raan_deg = 0.0 "right ascension of the ascending node (deg); placeholder until the scope task fixes the local time";

  // Sun direction (unit vector, constant: the Sun moves about 1 deg/day)
  parameter Real sun_x = 1.0;
  parameter Real sun_y = 0.0;
  parameter Real sun_z = 0.0;

  parameter Real a0 = R_earth + altitude0;
  parameter Real vc0 = sqrt(mu / a0) "circular speed (m/s)";
  parameter Real inc = inclination_deg * 3.141592653589793 / 180.0;
  parameter Real om = raan_deg * 3.141592653589793 / 180.0;

  Real r_x(start = a0 * cos(om), fixed = true) "position (m)";
  Real r_y(start = a0 * sin(om), fixed = true);
  Real r_z(start = 0.0, fixed = true);
  Real v_x(start = -vc0 * sin(om) * cos(inc), fixed = true) "velocity (m/s)";
  Real v_y(start = vc0 * cos(om) * cos(inc), fixed = true);
  Real v_z(start = vc0 * sin(inc), fixed = true);

  output Real radius "distance from Earth's centre (m)";
  output Real altitude "height above the equatorial radius (m)";
  output Real speed "speed (m/s)";
  output Real sun_dot "position along the Sun direction (m)";
  output Real shadow_dist "distance from the Earth-Sun axis (m)";
  output Real eclipse "1 when in Earth's cylindrical shadow, else 0";
protected
  Real k "J2 factor";
  Real zr2 "(z/r)^2";
equation
  radius = sqrt(r_x * r_x + r_y * r_y + r_z * r_z);
  zr2 = (r_z / radius) * (r_z / radius);
  k = 1.5 * J2 * mu * R_earth * R_earth / (radius ^ 5);

  der(r_x) = v_x;
  der(r_y) = v_y;
  der(r_z) = v_z;
  der(v_x) = -mu * r_x / (radius ^ 3) - k * r_x * (1.0 - 5.0 * zr2);
  der(v_y) = -mu * r_y / (radius ^ 3) - k * r_y * (1.0 - 5.0 * zr2);
  der(v_z) = -mu * r_z / (radius ^ 3) - k * r_z * (3.0 - 5.0 * zr2);

  altitude = radius - R_earth;
  speed = sqrt(v_x * v_x + v_y * v_y + v_z * v_z);
  sun_dot = r_x * sun_x + r_y * sun_y + r_z * sun_z;
  shadow_dist = sqrt(max(radius * radius - sun_dot * sun_dot, 0.0));
  eclipse = if sun_dot < 0.0 and shadow_dist < R_earth then 1.0 else 0.0;
end CubeSatOrbit;
