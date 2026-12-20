model CubeSatPower "Electrical power system of the 3U CubeSat: solar array, power conditioning, Li-ion battery and loads"
  // Plain Modelica, one file, so it runs in LunCoSim and OpenModelica alike.
  // Energy is counted in orbit time: clock_rate says how many orbit seconds
  // pass per simulation second.
  //
  // Solar array -> peak power tracker -> bus <- battery (2S Li-ion)
  //                                       \-> DC-DC converters -> loads
  //
  // Values are typical of flown 3U CubeSats (Azur Space 3G30 cells, 18650
  // Li-ion cells, GomSpace/EnduroSat class power boards). Temperatures come
  // from CubeSatThermal.mo; the heater power from there too.
  //
  // No self-shading term: all cells lie in the top plane and only 5 mm parts
  // stand above it, worth at most 0.15 % of full power (README, Self-shading).

  // Solar array
  parameter Real panelArea_m2(unit="m2") = 0.136 "Four deployed panels of 10 x 34 cm";
  parameter Real cellCoverage = 0.85 "Part of a panel covered by solar cells";
  parameter Real cellEfficiency = 0.295 "Triple-junction GaAs at 28 degC, beginning of life, AM0";
  parameter Real cellTempCoeff(unit="1/K") = -0.0024 "Relative change of cell power per kelvin";
  parameter Real arrayLosses = 0.93 "Cover glass, wiring, mismatch and blocking diodes";
  parameter Real albedo = 0.30 "Earth's mean Bond albedo";
  parameter Real panelNormal_x = 0 "Direction the cells face, in the CubeSat frame";
  parameter Real panelNormal_y = 1;
  parameter Real panelNormal_z = 0;
  // Power conditioning
  parameter Real mpptEfficiency = 0.94 "Peak power tracker, array to bus";
  parameter Real converterEfficiency = 0.90 "DC-DC converters, bus to loads";
  // Battery: 2S1P Li-ion 18650 cells
  parameter Integer cellsInSeries = 2;
  parameter Real cellCapacity_Ah(unit="A.h") = 2.9 "One 18650 cell, so the pack holds about 21 Wh";
  parameter Real packResistance_Ohm(unit="Ohm") = 0.12 "Two cells plus protection and wiring, at 25 degC";
  parameter Real resistanceActivation_K(unit="K") = 3000 "Internal resistance rises in the cold (Arrhenius)";
  parameter Real coulombicEfficiency = 0.995 "Charge stored per charge put in";
  parameter Real chargeCurrentMax_A(unit="A") = 1.45 "0.5 C constant-current limit";
  parameter Real cellVoltageMax_V(unit="V") = 4.2 "Constant-voltage limit per cell";
  parameter Real batteryStart = 0.9 "Charge at the start, 0..1";
  parameter Real fadePerCycle = 0.2/5000 "Capacity lost per equivalent full cycle at 25 degC: 20 % after 5000";
  parameter Real fadeTempFactor(unit="1/K") = 0.03 "Ageing speeds up about 3 % per kelvin above 25 degC";
  parameter Real shedStart = 0.20 "Below this charge the payload is switched off step by step";
  parameter Real shedEnd = 0.15 "At and below this charge the payload is off";
  // Loads, at their own input
  parameter Real busPower_W(unit="W") = 4 "Flight computer, power board, receiver, attitude sensors, camera standby, always on";
  parameter Real earthRadius(unit="m") = 6378137;

  input Real clock_rate = 1 "Orbit seconds per simulation second";
  input Real adcs_power_W(unit="W") = 0.54 "Reaction wheels and magnetorquers, from the attitude model";
  input Real radio_power_W(unit="W") = 0 "Transmitter, while sending to the ground";
  input Real heater_power_W(unit="W") = 0 "Battery heater, from the thermal model";
  input Real payload_power_W(unit="W") = 0 "Camera and image processing, from the payload model";
  input Real sun_direction_x = 0 "Unit vector to the Sun, in the CubeSat frame";
  input Real sun_direction_y = 1;
  input Real sun_direction_z = 0;
  input Real earth_direction_x = 0 "Unit vector to Earth's centre, in the CubeSat frame";
  input Real earth_direction_y = -1;
  input Real earth_direction_z = 0;
  input Real sun_visibility = 1 "Visible part of the Sun: 1 in sunlight, 0 in Earth's shadow";
  input Real sun_irradiance(unit="W/m2") = 1361 "Sunlight at this distance from the Sun";
  input Real earth_distance(unit="m") = 6928137 "Distance to Earth's centre";
  input Real panel_temp_degC = 28 "Solar array temperature, from the thermal model";
  input Real battery_temp_degC = 20 "Battery temperature, from the thermal model";

  output Real altitude_km(unit="km") "Height above the equatorial radius";
  output Real sunlight_percent "Visible part of the Sun";
  output Real sun_angle_deg(unit="deg") "Angle between the panels' normal and the Sun";
  output Real solarPower_W(unit="W") "Power the array can deliver now";
  output Real arrayUsed_W(unit="W") "Power taken from the array; the rest stays on it as heat";
  output Real cellEfficiency_percent "Cell efficiency at the array's temperature";
  output Real loadPower_W(unit="W") "Power the loads use";
  output Real busPower_out_W(unit="W") "Power the converters take from the bus for the loads";
  output Real batteryPower_W(unit="W") "Into the battery when positive, out of it when negative";
  output Real batteryVoltage_V(unit="V");
  output Real batteryCurrent_A(unit="A") "Charging when positive";
  output Real battery_percent "State of charge of the aged capacity";
  output Real batteryLoss_W(unit="W") "Heat in the battery's resistance";
  output Real dissipation_W(unit="W") "Heat the electronics leave inside the structure";
  output Real payload_percent "Payload duty left by low-charge shedding";
  output Real payload_duty "The same, 0..1, for the payload model";
  output Real transmit_allowed "1 while the charge allows the transmitter, else 0; the same shedding as the camera";
  output Real cycles "Equivalent full charge cycles so far";
  output Real capacity_percent "Capacity left after ageing";
protected
  constant Real pi = 3.141592653589793;
  Real Q_Ah(start = batteryStart*cellCapacity_Ah, fixed = true) "Charge in the battery";
  Real fade(start = 0, fixed = true) "Part of the capacity lost";
  Real throughput_Ah(start = 0, fixed = true) "Charge in and out";
  Real capacity_Ah;
  Real soc;
  Real ocv_V "Open-circuit voltage of the pack";
  Real R_Ohm "Internal resistance at the battery's temperature";
  Real facing "Cosine between the panels' normal and the Sun";
  Real earthFacing "Cosine between the panels' normal and the direction to Earth";
  Real sunZenith "Cosine of the Sun's zenith angle under the CubeSat";
  Real viewEarth "View factor from the cells to Earth";
  Real irradiance_W_m2 "Sunlight plus albedo on the cells";
  Real tempFactor;
  Real duty "Payload duty after shedding";
  Real fromArray_W "Power the tracker could give the bus";
  Real request_W "Bus surplus (+) or deficit (-) the battery would take";
  Real chargeMax_A;
  Real chargeMax_W;
  Real reserve "Fades discharging out over the last percent";
equation
  altitude_km = (earth_distance - earthRadius)/1000;
  sunlight_percent = 100*sun_visibility;

  // Solar array: direct sunlight on the cells, Earth albedo when the cells
  // see the sunlit Earth, efficiency falling as the array warms.
  facing = max(-1, min(1, sun_direction_x*panelNormal_x + sun_direction_y*panelNormal_y + sun_direction_z*panelNormal_z));
  earthFacing = max(-1, min(1, earth_direction_x*panelNormal_x + earth_direction_y*panelNormal_y + earth_direction_z*panelNormal_z));
  sunZenith = max(0, -(sun_direction_x*earth_direction_x + sun_direction_y*earth_direction_y + sun_direction_z*earth_direction_z));
  viewEarth = (earthRadius/max(earth_distance, earthRadius + 1))^2*max(0, earthFacing);
  sun_angle_deg = acos(facing)*180/pi;
  irradiance_W_m2 = sun_irradiance*(sun_visibility*max(0, facing) + albedo*sunZenith*viewEarth);
  tempFactor = max(0.5, min(1.25, 1 + cellTempCoeff*(panel_temp_degC - 28)));
  cellEfficiency_percent = 100*cellEfficiency*tempFactor;
  solarPower_W = panelArea_m2*cellCoverage*cellEfficiency*tempFactor*arrayLosses*irradiance_W_m2;

  // Loads. The payload is shed between shedStart and shedEnd of charge.
  duty = max(0, min(1, (soc - shedEnd)/(shedStart - shedEnd)));
  payload_percent = 100*duty;
  payload_duty = duty;
  transmit_allowed = if duty > 0.5 then 1 else 0;
  loadPower_W = busPower_W + payload_power_W + adcs_power_W
    + radio_power_W + heater_power_W;
  busPower_out_W = loadPower_W/converterEfficiency;

  // Battery: open-circuit voltage from the charge, resistance from the temperature.
  capacity_Ah = cellCapacity_Ah*(1 - fade);
  soc = Q_Ah/capacity_Ah;
  ocv_V = cellsInSeries*(3.0 + 0.45*(1 - exp(-25*max(0, soc))) + 0.6*soc + 0.15*max(0, soc)^8);
  R_Ohm = packResistance_Ohm*exp(resistanceActivation_K*(1/(battery_temp_degC + 273.15) - 1/298.15));
  // The battery takes the bus surplus up to its constant-current limit, and
  // less near full, where the cell voltage reaches its limit (constant voltage).
  fromArray_W = mpptEfficiency*solarPower_W;
  request_W = fromArray_W - busPower_out_W;
  chargeMax_A = max(0, min(chargeCurrentMax_A, (cellsInSeries*cellVoltageMax_V - ocv_V)/R_Ohm));
  chargeMax_W = (ocv_V + chargeMax_A*R_Ohm)*chargeMax_A;
  reserve = max(0, min(1, 100*soc));
  batteryPower_W = if request_W > 0 then min(request_W, chargeMax_W) else reserve*request_W;
  batteryCurrent_A = (-ocv_V + sqrt(ocv_V^2 + 4*R_Ohm*batteryPower_W))/(2*R_Ohm);
  batteryVoltage_V = ocv_V + batteryCurrent_A*R_Ohm;
  batteryLoss_W = batteryCurrent_A^2*R_Ohm;
  der(Q_Ah) = clock_rate*(if batteryCurrent_A > 0 then coulombicEfficiency*batteryCurrent_A else batteryCurrent_A)/3600;
  battery_percent = 100*soc;
  // What the bus does not use or store stays on the array (the tracker moves
  // off the peak power point).
  arrayUsed_W = (batteryPower_W + busPower_out_W)/mpptEfficiency*(if solarPower_W > 0 then 1 else 0);
  // Heat left inside: every load except the radio's 1 W radiated and the
  // battery heater (counted in the battery), plus the conversion losses.
  dissipation_W = loadPower_W - heater_power_W - (if radio_power_W > 0 then 1 else 0)
    + (busPower_out_W - loadPower_W) + (1 - mpptEfficiency)*arrayUsed_W;

  // Ageing: equivalent full cycles, faster when warm.
  der(throughput_Ah) = clock_rate*abs(batteryCurrent_A)/3600;
  cycles = throughput_Ah/(2*cellCapacity_Ah);
  der(fade) = clock_rate*fadePerCycle*exp(fadeTempFactor*max(0, battery_temp_degC - 25))
    *abs(batteryCurrent_A)/(2*cellCapacity_Ah*3600);
  capacity_percent = 100*(1 - fade);

end CubeSatPower;
