model CubeSatOrbitInfo "What a flight dynamics console shows about the orbit, from the CubeSat's position and velocity"
  // Input: the state of the orbit the CubeSat flies (LunCo.Orbits.SecularOrbit),
  // in Earth's inertial frame: centred on Earth, z along the pole, x towards the
  // March equinox. Everything below is computed from that state and the time;
  // plain Modelica, so the same file also runs in OpenModelica.
  parameter Real mu(unit = "m3/s2") = 3.986004418e14 "Earth's gravitational parameter";
  parameter Real R(unit = "m") = 6378137.0 "Earth's equatorial radius";
  parameter Real deltaT_s(unit = "s") = 69.184 "TDB minus UT1, near enough for sidereal time";
  parameter Real epoch_s(unit = "s") = 851126400.0 "Start of the mission, seconds since J2000 (21 Dec 2026 12:00)";
  // Drag: exponential atmosphere of Vallado (Fundamentals of Astrodynamics,
  // table 8-4, mean solar activity) and the CubeSat's ballistic coefficient.
  // The orbit itself is propagated without drag; at 550 km it lowers the
  // orbit by tens of metres a day, so the decay and lifetime are shown as
  // estimates here. Solar maximum can make the density several times higher.
  parameter Real mass_kg(unit = "kg") = 4.0 "3U CubeSat with deployed panels";
  parameter Real dragCoefficient = 2.2 "Flat plates in free molecular flow";
  parameter Real ramArea_m2(unit = "m2") = 0.037 "In nadir pointing: one long face, panels edge-on";

  input Real celestial_time_s(unit = "s") = 851126400.0 "Time, seconds since J2000";
  input Real position_x(unit = "m") = 6928137.0;
  input Real position_y(unit = "m") = 0;
  input Real position_z(unit = "m") = 0;
  input Real velocity_x(unit = "m/s") = 0;
  input Real velocity_y(unit = "m/s") = -1000;
  input Real velocity_z(unit = "m/s") = 7513;

  // Where the CubeSat is
  output Real altitude_km(unit = "km") "Height above the equatorial radius";
  output Real speed_km_s(unit = "km/s") "Speed in the inertial frame";
  output Real latitude_deg(unit = "deg") "Geocentric latitude under the CubeSat";
  output Real longitude_deg(unit = "deg") "Longitude under the CubeSat, east positive";
  output Real mission_time_h(unit = "h") "Time since the start of the mission";
  output Real orbit_number "Revolutions since the start, counted at the ascending node";

  // Osculating Keplerian elements
  output Real semi_major_axis_km(unit = "km");
  output Real eccentricity;
  output Real inclination_deg(unit = "deg");
  output Real raan_deg(unit = "deg") "Right ascension of the ascending node";
  output Real true_anomaly_deg(unit = "deg");
  output Real arg_latitude_deg(unit = "deg") "Angle from the ascending node: 0 north-bound at the equator";

  // Derived
  output Real period_min(unit = "min");
  output Real perigee_km(unit = "km") "Perigee height above the equatorial radius";
  output Real apogee_km(unit = "km") "Apogee height above the equatorial radius";
  output Real ltan_h(unit = "h") "Mean local solar time at the ascending node";
  output Real ltdn_h(unit = "h") "Mean local solar time at the descending node, as sun-synchronous orbits are quoted";
  output Real beta_deg(unit = "deg") "Sun's angle above the orbit plane";
  output Real eclipse_min(unit = "min") "Time in Earth's shadow per orbit";
  output Real in_shadow "1 inside Earth's shadow (cylinder model), else 0";
  // The orbit normal in the axes of the turning Earth that the scene uses: y
  // along the pole, x through the Greenwich meridian. The guidance lines the
  // CubeSat up with it.
  output Real normal_x;
  output Real normal_y;
  output Real normal_z;
  output Real density_kg_m3(unit = "kg/m3") "Air density at the CubeSat's height";
  output Real decay_m_day(unit = "m/d") "Fall of the semi-major axis per day from drag";
  output Real lifetime_years(unit = "a") "Estimated time to re-entry: scale height over the decay rate";
protected
  constant Real pi = 3.141592653589793;
  constant Real deg = pi/180;
  Real r;
  Real v;
  Real rv "Position dot velocity";
  Real hx "Specific angular momentum r x v";
  Real hy;
  Real hz;
  Real hn;
  Real nx "Node vector z x h";
  Real ny;
  Real ex "Eccentricity vector";
  Real ey;
  Real ez;
  Real a;
  Real d "Days since J2000";
  Real gmst "Earth's rotation angle, rad";
  Real g "Sun's mean anomaly, rad";
  Real sun_lon "Sun's ecliptic longitude, rad";
  Real obliquity;
  Real sx "Unit vector to the Sun";
  Real sy;
  Real sz;
  Real mean_sun_deg "Right ascension of the mean Sun, which clocks follow";
  Real along "Position along the Sun's direction";
  Real beta_limit "Beta above which the orbit has no eclipse";
  Real anomaly "True anomaly, -180..180 deg";
  Real latitude_arg "Argument of latitude, -180..180 deg";
  Real node "RAAN, -180..180 deg";
equation
  // Guarded: before the orbit's first output arrives the inputs may be zero.
  r = max(1, sqrt(position_x^2 + position_y^2 + position_z^2));
  v = sqrt(velocity_x^2 + velocity_y^2 + velocity_z^2);
  rv = position_x*velocity_x + position_y*velocity_y + position_z*velocity_z;
  hx = position_y*velocity_z - position_z*velocity_y;
  hy = position_z*velocity_x - position_x*velocity_z;
  hz = position_x*velocity_y - position_y*velocity_x;
  hn = max(1e-9, sqrt(hx^2 + hy^2 + hz^2));
  nx = -hy;
  ny = hx;
  ex = ((v^2 - mu/r)*position_x - rv*velocity_x)/mu;
  ey = ((v^2 - mu/r)*position_y - rv*velocity_y)/mu;
  ez = ((v^2 - mu/r)*position_z - rv*velocity_z)/mu;
  a = 1/max(1e-12, 2/r - v^2/mu);

  altitude_km = (r - R)/1000;
  density_kg_m3 = if altitude_km < 450 then 3.725e-12*exp(-(altitude_km - 400)/58.515)
    else if altitude_km < 500 then 1.585e-12*exp(-(altitude_km - 450)/60.828)
    else if altitude_km < 600 then 6.967e-13*exp(-(altitude_km - 500)/63.822)
    else if altitude_km < 700 then 1.454e-13*exp(-(altitude_km - 600)/71.835)
    else if altitude_km < 800 then 3.614e-14*exp(-(altitude_km - 700)/88.667)
    else 1.170e-14*exp(-(altitude_km - 800)/124.64);
  // Circular orbit: da/dt = -rho * (Cd A / m) * sqrt(mu a).
  decay_m_day = density_kg_m3*dragCoefficient*ramArea_m2/mass_kg*sqrt(mu*max(a, R))*86400;
  lifetime_years = (if altitude_km < 500 then 60.828 else if altitude_km < 600 then 63.822 else 71.835)*1000
    /max(1e-9, decay_m_day)/365.25;
  speed_km_s = v/1000;
  d = celestial_time_s/86400;
  gmst = (280.46061837 + 360.98564736629*(d - deltaT_s/86400))*deg;
  latitude_deg = asin(max(-1, min(1, position_z/r)))/deg;
  longitude_deg = atan2(sin(atan2(position_y, position_x) - gmst), cos(atan2(position_y, position_x) - gmst))/deg;
  normal_x = (hx*cos(gmst) + hy*sin(gmst))/hn;
  normal_y = hz/hn;
  normal_z = (hx*sin(gmst) - hy*cos(gmst))/hn;
  mission_time_h = (celestial_time_s - epoch_s)/3600;

  semi_major_axis_km = a/1000;
  eccentricity = sqrt(ex^2 + ey^2 + ez^2);
  inclination_deg = acos(max(-1, min(1, hz/hn)))/deg;
  node = atan2(ny, nx)/deg;
  raan_deg = if node < 0 then node + 360 else node;
  // Angles in the orbit plane, signed about h: atan2((a x b).h/|h|, a.b)
  anomaly = atan2(((ey*position_z - ez*position_y)*hx + (ez*position_x - ex*position_z)*hy
    + (ex*position_y - ey*position_x)*hz)/hn, ex*position_x + ey*position_y + ez*position_z)/deg;
  true_anomaly_deg = if anomaly < 0 then anomaly + 360 else anomaly;
  latitude_arg = atan2((ny*position_z*hx - nx*position_z*hy + (nx*position_y - ny*position_x)*hz)/hn,
    nx*position_x + ny*position_y)/deg;
  arg_latitude_deg = if latitude_arg < 0 then latitude_arg + 360 else latitude_arg;

  period_min = 2*pi*sqrt(a^3/mu)/60;
  perigee_km = (a*(1 - eccentricity) - R)/1000;
  apogee_km = (a*(1 + eccentricity) - R)/1000;
  orbit_number = max(1, floor(mission_time_h*60/max(1, period_min) + 255/360) + 1);

  // The Sun, low-precision almanac (about 0.01 deg until 2050)
  g = (357.529 + 0.98560028*d)*deg;
  sun_lon = (280.459 + 0.98564736*d)*deg + (1.915*sin(g) + 0.020*sin(2*g))*deg;
  obliquity = (23.439 - 0.00000036*d)*deg;
  sx = cos(sun_lon);
  sy = cos(obliquity)*sin(sun_lon);
  sz = sin(obliquity)*sin(sun_lon);
  // The true Sun runs up to 16 min ahead of or behind the mean one over the year
  mean_sun_deg = 280.459 + 0.98564736*d;
  ltan_h = mod(12 + (raan_deg - mean_sun_deg)/15, 24);
  ltdn_h = mod(ltan_h + 12, 24);
  beta_deg = asin(max(-1, min(1, (hx*sx + hy*sy + hz*sz)/hn)))/deg;

  // Eclipse: Earth's shadow as a cylinder; length per orbit of a circular orbit
  beta_limit = asin(min(1, R/a));
  eclipse_min = if abs(beta_deg*deg) < beta_limit then
    period_min/pi*acos(min(1, sqrt(max(0, (a - R)^2 + 2*R*(a - R)))/max(1, a*cos(beta_deg*deg)))) else 0;
  along = position_x*sx + position_y*sy + position_z*sz;
  in_shadow = if along < 0 and r^2 - along^2 < R^2 then 1 else 0;
end CubeSatOrbitInfo;
