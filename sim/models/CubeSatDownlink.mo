model CubeSatDownlink "S-band link budget from the CubeSat to the ground station it sees"
  // Which station, how far and whether it is in view is geometry, and LunCoSim's
  // link kernel computes it for every station in the scene: it gives the nearest
  // station with the CubeSat above its elevation mask. This model says what rate
  // that link carries. It knows no station by name or place.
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
  // angle from nadir: exact in nadir pointing, an estimate otherwise. The two
  // angles of the link come from its length, with Earth as a sphere.
  parameter Real earthRadius_m(unit="m") = 6371000 "Mean radius";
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

  input Real range_m(unit = "m") = 0 "Distance to the nearest station in view";
  input Real connected = 0 "1 while a station is in view, else 0";
  input Real earth_distance(unit = "m") = 6928137.0 "To Earth's centre";
  input Real earth_direction_y = -1 "Body Y component of the unit vector to Earth's centre";

  output Real elevation_deg(unit = "deg") "CubeSat's height above that station's horizon";
  output Real offBoresight_deg(unit = "deg") "Station's angle from the antenna's axis";
  output Real pathLoss_dB "Free-space loss";
  output Real cn0_dBHz "Carrier to noise density at the station";
  output Real linkRate_Mbit_s "Highest rate the link supports, before the radio's steps";
  output Real dataRate_Mbit_s "Rate the radio uses, 0 without a link";
  output Real linkMargin_dB "Margin above the need at that rate";
protected
  constant Real pi = 3.141592653589793;
  constant Real deg = pi/180;
  constant Real c = 299792458;
  Real d(unit = "m") "Length of the link";
  Real r(unit = "m") "CubeSat's distance from Earth's centre";
  Real nadirAngle "Station's angle from nadir, seen from the CubeSat";
  Real antennaAngle "Antenna axis from nadir";
  Real gain_dBi;
  Real atmosphere_dB;
  Real steps "Doublings above the lowest rate";
equation
  // The triangle Earth's centre, station, CubeSat, by the law of cosines.
  d = max(1, range_m);
  r = max(earthRadius_m, earth_distance);
  elevation_deg = asin(max(-1, min(1, (r^2 - earthRadius_m^2 - d^2)/(2*earthRadius_m*d))))/deg;
  nadirAngle = acos(max(-1, min(1, (r^2 + d^2 - earthRadius_m^2)/(2*r*d))));

  // Antenna: angle from its axis to the station.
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
  dataRate_Mbit_s = if connected > 0.5 and steps >= 0 then rateMin_Mbit_s*2^steps else 0;
  linkMargin_dB = if dataRate_Mbit_s > 0 then cn0_dBHz - 10*log10(max(dataRate_Mbit_s, rateMin_Mbit_s)*1e6) - ebn0Required_dB
    - implementationLoss_dB else 0;
end CubeSatDownlink;
