model CubeSatComms "Ground station contact and the data link: when the station sees the CubeSat, and how the readings get down"
  // The station turns with Earth; the CubeSat's state is in Earth's inertial
  // frame (centred on Earth, z along the pole). A spherical Earth is close
  // enough for when a pass starts and ends (seconds). Plain Modelica, so the
  // same file runs in OpenModelica.
  parameter Real R(unit = "m") = 6378137.0 "Earth's equatorial radius";
  parameter Real station_lat_deg(unit = "deg") = 78.229 "SvalSat, Svalbard: polar orbits pass over it every orbit";
  parameter Real station_lon_deg(unit = "deg") = 15.407;
  parameter Real station_height_m(unit = "m") = 500;
  parameter Real mask_deg(unit = "deg") = 5 "Lowest elevation the antenna works at";
  parameter Real reading_Mbit = 16 "One camera image, 2 MB";
  parameter Real downlink_Mbit_s = 2 "S-band downlink";
  parameter Real storage_Mbit = 64000 "8 GB of onboard storage";
  parameter Real transmitter_W(unit = "W") = 6 "Extra power while sending; the receiver is in the bus load";

  input Real clock_rate = 1 "Orbit seconds per simulation second";
  input Real celestial_time_s(unit = "s") = 851126400.0 "Time, seconds since J2000";
  input Real position_x(unit = "m") = 6928137.0;
  input Real position_y(unit = "m") = 0;
  input Real position_z(unit = "m") = 0;
  input Real readings_per_s(unit = "1/s") = 1/30 "Camera readings per orbit second";

  output Real elevation_deg(unit = "deg") "CubeSat's height above the station's horizon";
  output Real range_km(unit = "km") "Distance from the station";
  output Real in_contact "1 while the CubeSat is above the mask, else 0";
  output Real sending "1 while the radio sends, else 0";
  output Real stored_MB "Data on board, not yet sent, megabytes";
  output Real sent_MB "Data received on the ground, megabytes";
  output Real taken_MB "Data the camera made, megabytes";
  output Real radio_power_W(unit = "W") "Transmitter power, for the power budget";
protected
  constant Real pi = 3.141592653589793;
  constant Real deg = pi/180;
  Real theta "Station's angle from the March equinox, rad";
  Real sx "Station position, inertial";
  Real sy;
  Real sz;
  Real dx "Station to CubeSat";
  Real dy;
  Real dz;
  Real d;
  Real rs;
  Real room "Fades taking data out as the storage fills";
  Real stored(start = 0, fixed = true);
  Real sent(start = 0, fixed = true);
  Real taken(start = 0, fixed = true);
equation
  theta = (280.46061837 + 360.98564736629*celestial_time_s/86400 + station_lon_deg)*deg;
  rs = R + station_height_m;
  sx = rs*cos(station_lat_deg*deg)*cos(theta);
  sy = rs*cos(station_lat_deg*deg)*sin(theta);
  sz = rs*sin(station_lat_deg*deg);
  dx = position_x - sx;
  dy = position_y - sy;
  dz = position_z - sz;
  d = max(1, sqrt(dx^2 + dy^2 + dz^2));
  elevation_deg = asin(max(-1, min(1, (dx*sx + dy*sy + dz*sz)/(d*rs))))/deg;
  range_km = d/1000;
  in_contact = if elevation_deg > mask_deg then 1 else 0;
  // Send while there is data; the last megabit goes at a fading rate.
  sending = in_contact*min(1, stored/downlink_Mbit_s);
  room = max(0, min(1, (storage_Mbit - stored)/100));
  der(taken) = clock_rate*readings_per_s*reading_Mbit*room;
  der(sent) = clock_rate*sending*downlink_Mbit_s;
  der(stored) = clock_rate*(readings_per_s*reading_Mbit*room - sending*downlink_Mbit_s);
  stored_MB = stored/8;
  sent_MB = sent/8;
  taken_MB = taken/8;
  radio_power_W = sending*transmitter_W;
end CubeSatComms;
