model CubeSatGroundStation "One ground station: where it sees the CubeSat, and the S-band link budget to it"
  // The station sits on the WGS84 ellipsoid and turns with Earth (Greenwich
  // sidereal time; polar motion and nutation, a few metres, are left out).
  // The CubeSat's state is in Earth's inertial frame, centred on Earth, z
  // along the pole. One instance per station; CubeSatComms picks the best.
  //
  // Link budget, in decibels:
  //   C/N0 = EIRP - free-space loss - atmosphere - polarisation - pointing
  //          + G/T of the station + 228.6 (Boltzmann)
  //   highest rate = C/N0 - (Eb/N0 needed + implementation loss + margin)
  // The radio picks the highest of its rates, 0.25 to 4 Mbit/s, that the
  // link supports, as adaptive S-band CubeSat radios do. Below the lowest rate
  // there is no link even with the CubeSat above the mask.
  //
  // The antenna is a patch on the camera side (-Y), pointing at nadir in the
  // default attitude. Its angle from the station is taken as
  // sqrt(a^2 + n^2), a the antenna's angle from nadir and n the station's
  // angle from nadir: exact in nadir pointing, an estimate otherwise.
  parameter Real a_WGS84(unit="m") = 6378137.0 "Equatorial radius";
  parameter Real f_WGS84 = 1/298.257223563 "Flattening";
  parameter Real deltaT_s(unit="s") = 69.184 "TDB minus UT1, near enough for sidereal time";
  parameter Real station_lat_deg(unit="deg") = 78.229 "Default SvalSat, Svalbard: polar orbits pass over it every orbit";
  parameter Real station_lon_deg(unit="deg") = 15.407;
  parameter Real station_height_m(unit="m") = 500;
  parameter Real mask_deg(unit="deg") = 5 "Lowest elevation the station tracks";
  // Spacecraft radio and antenna
  parameter Real frequency_Hz(unit="Hz") = 2.25e9 "S-band downlink";
  parameter Real txPower_dBW = 0 "1 W of radio frequency power";
  parameter Real txLineLoss_dB = 1.0 "Cables and switch";
  parameter Real antennaGain_dBi = 6.5 "Patch antenna on its axis";
  parameter Real antennaPatternExponent = 1.3 "Gain falls as cos(angle)^q";
  // Ground station and modulation
  parameter Real stationGT_dB_K = 11 "3.7 m dish at S-band, G/T";
  parameter Real zenithAtmosphereLoss_dB = 0.04 "Clear-sky loss at the zenith, S-band";
  parameter Real polarisationLoss_dB = 0.5;
  parameter Real pointingLoss_dB = 0.3;
  parameter Real ebn0Required_dB = 4.4 "QPSK with rate-1/2 convolutional coding, bit error rate 1e-5";
  parameter Real implementationLoss_dB = 1.5;
  parameter Real margin_dB = 3 "Kept in hand for fading and uncertainty";
  parameter Real rateMin_Mbit_s = 0.25 "Lowest rate of the radio; the rates double up to rateMax";
  parameter Real rateMax_Mbit_s = 4;

  input Real celestial_time_s(unit = "s") = 851126400.0 "Time, TDB seconds since J2000";
  input Real position_x(unit = "m") = 6928137.0;
  input Real position_y(unit = "m") = 0;
  input Real position_z(unit = "m") = 0;
  input Real earth_direction_y = -1 "Body Y component of the unit vector to Earth's centre";

  output Real elevation_deg(unit = "deg") "CubeSat's height above the station's horizon";
  output Real range_km(unit = "km") "Distance from the station";
  output Real in_contact "1 while the CubeSat is above the mask, else 0";
  output Real offBoresight_deg(unit = "deg") "Station's angle from the antenna's axis";
  output Real pathLoss_dB "Free-space loss";
  output Real cn0_dBHz "Carrier to noise density at the station";
  output Real linkRate_Mbit_s "Highest rate the link supports, before the radio's steps";
  output Real dataRate_Mbit_s "Rate the radio would use with this station, 0 without a link";
  output Real linkMargin_dB "Margin above the need at that rate";
protected
  constant Real pi = 3.141592653589793;
  constant Real deg = pi/180;
  constant Real c = 299792458;
  Real e2 "Eccentricity squared of the ellipsoid";
  Real N "Prime vertical radius";
  Real gmst "Greenwich sidereal angle, rad";
  Real lam "Station's angle from the March equinox, rad";
  Real sx, sy, sz "Station position, inertial";
  Real ux, uy, uz "Station's local vertical (geodetic)";
  Real dx, dy, dz, d;
  Real r "CubeSat's distance from Earth's centre";
  Real nadirAngle "Station's angle from nadir, seen from the CubeSat";
  Real antennaAngle "Antenna axis from nadir";
  Real gain_dBi;
  Real atmosphere_dB;
  Real steps "Doublings above the lowest rate";
equation
  // Station on the ellipsoid, in Earth-fixed axes turned by sidereal time.
  e2 = f_WGS84*(2 - f_WGS84);
  N = a_WGS84/sqrt(1 - e2*sin(station_lat_deg*deg)^2);
  gmst = (280.46061837 + 360.98564736629*(celestial_time_s - deltaT_s)/86400)*deg;
  lam = gmst + station_lon_deg*deg;
  sx = (N + station_height_m)*cos(station_lat_deg*deg)*cos(lam);
  sy = (N + station_height_m)*cos(station_lat_deg*deg)*sin(lam);
  sz = (N*(1 - e2) + station_height_m)*sin(station_lat_deg*deg);
  ux = cos(station_lat_deg*deg)*cos(lam);
  uy = cos(station_lat_deg*deg)*sin(lam);
  uz = sin(station_lat_deg*deg);
  dx = position_x - sx;
  dy = position_y - sy;
  dz = position_z - sz;
  d = max(1, sqrt(dx^2 + dy^2 + dz^2));
  elevation_deg = asin(max(-1, min(1, (dx*ux + dy*uy + dz*uz)/d)))/deg;
  range_km = d/1000;
  in_contact = if elevation_deg > mask_deg then 1 else 0;

  // Antenna: angle from its axis to the station.
  r = max(1, sqrt(position_x^2 + position_y^2 + position_z^2));
  // Both nadir (-position) and the line of sight (-d) point away from the CubeSat.
  nadirAngle = acos(max(-1, min(1, (position_x*dx + position_y*dy + position_z*dz)/(r*d))));
  antennaAngle = acos(max(-1, min(1, -earth_direction_y)));
  offBoresight_deg = sqrt(nadirAngle^2 + antennaAngle^2)/deg;
  gain_dBi = antennaGain_dBi + 10*antennaPatternExponent*log10(max(0.02, cos(min(1.55, offBoresight_deg*deg))));

  // Link budget.
  pathLoss_dB = 20*log10(4*pi*d*frequency_Hz/c);
  atmosphere_dB = zenithAtmosphereLoss_dB/max(0.05, sin(max(0, elevation_deg)*deg));
  cn0_dBHz = txPower_dBW - txLineLoss_dB + gain_dBi - pathLoss_dB - atmosphere_dB - polarisationLoss_dB
    - pointingLoss_dB + stationGT_dB_K + 228.6;
  linkRate_Mbit_s = 10^((cn0_dBHz - ebn0Required_dB - implementationLoss_dB - margin_dB)/10)/1e6;
  steps = min(log(rateMax_Mbit_s/rateMin_Mbit_s)/log(2), floor(log(max(1e-6, linkRate_Mbit_s)/rateMin_Mbit_s)/log(2)));
  dataRate_Mbit_s = if in_contact > 0.5 and steps >= 0 then rateMin_Mbit_s*2^steps else 0;
  linkMargin_dB = if dataRate_Mbit_s > 0 then cn0_dBHz - 10*log10(max(dataRate_Mbit_s, rateMin_Mbit_s)*1e6) - ebn0Required_dB
    - implementationLoss_dB else 0;
end CubeSatGroundStation;
