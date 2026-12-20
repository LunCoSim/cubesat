model CubeSatPower "Solar panels, battery and loads of the CubeSat over its orbit"
  // Electronics and sensor use the numbers of CubeSatObservation, the workshop
  // exercise. Energy is counted in orbit time: clock_rate says how many orbit
  // seconds pass per simulation second.
  parameter Real panelArea_m2(unit="m2") = 0.136 "Four deployed panels of 10 x 34 cm";
  parameter Real cellCoverage = 0.85 "Part of a panel covered by solar cells";
  parameter Real cellEfficiency = 0.28 "Typical triple-junction cell";
  parameter Real batteryCapacity_Wh(unit="W.h") = 20 "Typical 3U pack";
  parameter Real batteryStart = 0.9 "Charge at the start, 0..1";
  parameter Real chargeLimit_W(unit="W") = 10 "Most power the battery accepts";
  parameter Real busPower_W(unit="W") = 4 "Electronics, always on";
  parameter Real sensorOnPower_W(unit="W") = 6 "Sensor during a reading";
  parameter Real sensorOnTime_s(unit="s") = 5 "Length of one reading";
  parameter Real wheelsTurning_W(unit="W") = 1.5 "Reaction wheels at the full turn rate; holding is in the bus load";
  parameter Real turnRateMax_deg_s(unit="deg/s") = 2 "Fastest turn of the attitude control";
  parameter Real heaterPower_W(unit="W") = 1.5 "Battery heater at full power";
  parameter Real heaterSetpoint_degC = 5 "The heater works below this, fully 2 degC lower";
  parameter Real batteryHeatCapacity_J_K(unit="J/K") = 360 "0.4 kg of cells";
  parameter Real batteryCoupling_W_K(unit="W/K") = 0.06 "To the CubeSat's structure";
  parameter Real structureSunlit_degC = 20 "Structure temperature in sunlight";
  parameter Real structureEclipse_degC = -15 "Structure temperature in Earth's shadow";
  parameter Real batteryResistanceShare = 0.05 "Part of the battery power lost as heat";
  parameter Real batteryStart_degC = 15;
  parameter Real fadePerCycle = 0.2/5000 "Capacity lost per full cycle: 20 % after 5000 cycles";
  // No self-shading term: all cells lie in the top plane and only 5 mm parts
  // stand above it, worth at most 0.15 % of full power (README, Self-shading).
  parameter Real panelNormal_x = 0 "Direction the cells face, in the CubeSat frame";
  parameter Real panelNormal_y = 1;
  parameter Real panelNormal_z = 0;

  input Real clock_rate = 1 "Orbit seconds per simulation second";
  input Real turn_rate_deg_s(unit="deg/s") = 0 "How fast the CubeSat is turning";
  input Real radio_power_W(unit="W") = 0 "Transmitter, while sending to the ground";
  input Real sample_interval_s(unit="s") = 30 "Time between readings, set from the twin's panel; at least one reading long";
  input Real sun_direction_x = 0 "Unit vector to the Sun, in the CubeSat frame";
  input Real sun_direction_y = 1;
  input Real sun_direction_z = 0;
  input Real sun_visibility = 1 "Visible part of the Sun: 1 in sunlight, 0 in Earth's shadow";
  input Real sun_irradiance(unit="W/m2") = 1361 "Sunlight at this distance from the Sun";
  input Real earth_distance(unit="m") = 6928137 "Distance to Earth's centre";

  output Real altitude_km(unit="km") "Height above the equatorial radius";
  output Real sunlight_percent "Visible part of the Sun";
  output Real sun_angle_deg(unit="deg") "Angle between the panels' normal and the Sun";
  output Real solarPower_W(unit="W") "Power the panels can deliver";
  output Real loadPower_W(unit="W") "Average power the CubeSat uses";
  output Real batteryPower_W(unit="W") "Into the battery when positive, out of it when negative";
  output Real battery_percent "State of charge";
  output Real measurements "Readings taken since the start (whole readings: round down)";
  output Real readings_per_s(unit="1/s") "Camera readings per orbit second";
  output Real wheelPower_W(unit="W") "Extra power of the reaction wheels while turning";
  output Real heaterPower_out_W(unit="W") "Battery heater";
  output Real batteryTemp_degC "Battery temperature";
  output Real cycles "Equivalent full charge cycles so far";
  output Real capacity_percent "Capacity left after ageing";
protected
  Real energy_Wh(start = batteryStart*batteryCapacity_Wh, fixed = true);
  Real T(start = batteryStart_degC, fixed = true) "Battery temperature, degC";
  Real throughput_Wh(start = 0, fixed = true) "Energy in and out of the battery";
  Real capacity_Wh "Capacity after ageing";
  Real structure_degC;
  Real facing "Cosine between the panels' normal and the Sun";
  Real surplus_W;
  Real room "Fades charging out over the last percent";
  Real reserve "Fades discharging out over the last percent";
  Real interval_s "Time between readings, never shorter than one reading";
  Real readings(start = 0, fixed = true) "Readings since the start, counted continuously";
equation
  altitude_km = (earth_distance - 6378137)/1000;
  sunlight_percent = 100*sun_visibility;
  facing = max(-1, min(1, sun_direction_x*panelNormal_x + sun_direction_y*panelNormal_y
    + sun_direction_z*panelNormal_z));
  sun_angle_deg = acos(facing)*180/3.141592653589793;
  solarPower_W = panelArea_m2*cellCoverage*cellEfficiency*sun_irradiance*sun_visibility*max(0, facing);
  interval_s = max(sensorOnTime_s, sample_interval_s);
  readings_per_s = 1/interval_s;
  wheelPower_W = wheelsTurning_W*min(1, abs(turn_rate_deg_s)/turnRateMax_deg_s);
  heaterPower_out_W = heaterPower_W*max(0, min(1, (heaterSetpoint_degC - T)/2));
  loadPower_W = busPower_W + sensorOnPower_W*sensorOnTime_s/interval_s + wheelPower_W
    + radio_power_W + heaterPower_out_W;
  surplus_W = solarPower_W - loadPower_W;
  capacity_Wh = batteryCapacity_Wh*(1 - fadePerCycle*cycles);
  room = max(0, min(1, 100*(1 - energy_Wh/capacity_Wh)));
  reserve = max(0, min(1, 100*energy_Wh/capacity_Wh));
  batteryPower_W = if surplus_W > 0 then room*min(surplus_W, chargeLimit_W) else reserve*surplus_W;
  der(energy_Wh) = clock_rate*batteryPower_W/3600;
  battery_percent = 100*energy_Wh/capacity_Wh;
  der(throughput_Wh) = clock_rate*abs(batteryPower_W)/3600;
  cycles = throughput_Wh/(2*batteryCapacity_Wh);
  capacity_percent = 100*capacity_Wh/batteryCapacity_Wh;
  // Battery temperature: one lump, coupled to a structure that is warm in
  // sunlight and cold in Earth's shadow, warmed by its own losses and the heater.
  structure_degC = structureEclipse_degC + (structureSunlit_degC - structureEclipse_degC)*sun_visibility;
  der(T) = clock_rate*(batteryCoupling_W_K*(structure_degC - T) + batteryResistanceShare*abs(batteryPower_W)
    + heaterPower_out_W)/batteryHeatCapacity_J_K;
  batteryTemp_degC = T;
  der(readings) = clock_rate/interval_s;
  measurements = readings;
end CubeSatPower;
