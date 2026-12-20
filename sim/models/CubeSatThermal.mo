model CubeSatThermal "Three-node thermal model of the 3U CubeSat: solar array, structure with electronics, battery"
  // Each node is one temperature. Heat in: direct sunlight, sunlight reflected
  // by Earth (albedo), Earth's infrared, the electronics, the battery's losses
  // and its heater. Heat out: radiation to deep space. Conduction joins the
  // nodes. Fluxes follow the attitude through the directions to the Sun and to
  // Earth in the CubeSat's own axes (the same probes the power model uses).
  //
  // View factor from a flat surface to Earth, tilted by the angle whose cosine
  // is c from the direction to Earth: F = F0*((c + s)/(1 + s))^1.6, with
  // s = R/r and F0 = (R/r)^2. Against the exact integral over Earth's disc it
  // is within 0.03 at every tilt from 400 to 700 km (550 km: 0.848 vs 0.849
  // facing Earth, 0.261 vs 0.259 for a side wall), and zero once Earth is
  // below the surface's horizon. The structure is a 10 x 10 x 34 cm box, so sums over its six faces
  // are exact for its projected areas.
  parameter Real earthRadius(unit="m") = 6378137;
  parameter Real earthIR_W_m2(unit="W/m2") = 237 "Earth's mean outgoing infrared at the top of the atmosphere";
  parameter Real albedo = 0.30 "Earth's mean Bond albedo";
  parameter Real sigma = 5.670374e-8 "Stefan-Boltzmann constant";
  // Solar array: four panels, cells on +Y
  parameter Real panelArea_m2(unit="m2") = 0.136;
  parameter Real panelHeatCapacity_J_K(unit="J/K") = 270 "0.3 kg of aluminium substrate and cells";
  parameter Real cellAbsorptivity = 0.91;
  parameter Real cellEmissivity = 0.85;
  parameter Real backAbsorptivity = 0.60 "Panel backs";
  parameter Real backEmissivity = 0.85;
  // Structure with electronics: faces of 10 x 34 cm on X and Z, 10 x 10 cm on Y
  parameter Real faceX_m2(unit="m2") = 0.034;
  parameter Real faceY_m2(unit="m2") = 0.010;
  parameter Real faceZ_m2(unit="m2") = 0.034;
  parameter Real structureHeatCapacity_J_K(unit="J/K") = 3200 "About 3.5 kg of aluminium and circuit boards";
  parameter Real structureAbsorptivity = 0.35 "Mix of anodised rails and foil-covered faces";
  parameter Real structureEmissivity = 0.35;
  parameter Real hingeConductance_W_K(unit="W/K") = 0.1 "Panels to structure, through the hinges";
  // Battery: two 18650 cells on a board
  parameter Real batteryHeatCapacity_J_K(unit="J/K") = 150;
  parameter Real batteryConductance_W_K(unit="W/K") = 0.10 "Battery board to structure";
  parameter Real heaterPower_W(unit="W") = 1.5 "Battery heater at full power";
  parameter Real heaterSetpoint_degC = 5 "The heater works below this, fully 2 K lower";
  // Start temperatures
  parameter Real panelStart_degC = 20;
  parameter Real structureStart_degC = 15;
  parameter Real batteryStart_degC = 15;

  input Real clock_rate = 1 "Orbit seconds per simulation second";
  input Real sun_direction_x = 0 "Unit vector to the Sun, in the CubeSat frame";
  input Real sun_direction_y = 1;
  input Real sun_direction_z = 0;
  input Real earth_direction_x = 0 "Unit vector to Earth's centre, in the CubeSat frame";
  input Real earth_direction_y = -1;
  input Real earth_direction_z = 0;
  input Real sun_visibility = 1;
  input Real sun_irradiance(unit="W/m2") = 1361;
  input Real earth_distance(unit="m") = 6928137;
  input Real array_power_W(unit="W") = 0 "Electrical power taken from the array";
  input Real dissipation_W(unit="W") = 5 "Heat of the electronics inside the structure";
  input Real battery_loss_W(unit="W") = 0 "Heat in the battery's resistance";

  output Real panelTemp_degC;
  output Real structureTemp_degC;
  output Real batteryTemp_degC;
  output Real heaterPower_out_W(unit="W") "Battery heater, for the power budget";
  output Real absorbedSun_W(unit="W") "Sunlight absorbed by the whole CubeSat";
  output Real absorbedEarth_W(unit="W") "Albedo and Earth infrared absorbed by the whole CubeSat";
  output Real radiated_W(unit="W") "Heat radiated to space";
protected
  Real Tp(start = panelStart_degC + 273.15, fixed = true);
  Real Ts(start = structureStart_degC + 273.15, fixed = true);
  Real Tb(start = batteryStart_degC + 273.15, fixed = true);
  Real s "Sine of Earth's angular radius";
  Real F0 "View factor to Earth of a surface facing it";
  Real S "Direct sunlight";
  Real A "Albedo flux scale: sunlight times the Sun's height under the CubeSat";
  Real cPanel "Cosine to the Sun of the cells' side";
  Real ePanel "Cosine to Earth of the cells' side";
  Real panelSun, panelEarth, structureSun, structureEarth;
  Real fCells, fBack, fXp, fXm, fYp, fYm, fZp, fZm;
equation
  s = earthRadius/max(earth_distance, earthRadius + 1);
  F0 = s^2;
  S = sun_irradiance*sun_visibility;
  A = albedo*sun_irradiance*max(0, -(sun_direction_x*earth_direction_x + sun_direction_y*earth_direction_y
    + sun_direction_z*earth_direction_z));

  // Solar array (cells face +Y)
  cPanel = sun_direction_y;
  ePanel = earth_direction_y;
  fCells = F0*max(0, (ePanel + s)/(1 + s))^1.6;
  fBack = F0*max(0, (-ePanel + s)/(1 + s))^1.6;
  panelSun = panelArea_m2*S*(cellAbsorptivity*max(0, cPanel) + backAbsorptivity*max(0, -cPanel));
  panelEarth = panelArea_m2*(earthIR_W_m2*(cellEmissivity*fCells + backEmissivity*fBack)
    + A*(cellAbsorptivity*fCells + backAbsorptivity*fBack));

  // Structure: six faces
  fXp = F0*max(0, (earth_direction_x + s)/(1 + s))^1.6;
  fXm = F0*max(0, (-earth_direction_x + s)/(1 + s))^1.6;
  fYp = F0*max(0, (earth_direction_y + s)/(1 + s))^1.6;
  fYm = F0*max(0, (-earth_direction_y + s)/(1 + s))^1.6;
  fZp = F0*max(0, (earth_direction_z + s)/(1 + s))^1.6;
  fZm = F0*max(0, (-earth_direction_z + s)/(1 + s))^1.6;
  structureSun = structureAbsorptivity*S*(faceX_m2*abs(sun_direction_x) + faceY_m2*abs(sun_direction_y)
    + faceZ_m2*abs(sun_direction_z));
  structureEarth = (faceX_m2*(fXp + fXm) + faceY_m2*(fYp + fYm) + faceZ_m2*(fZp + fZm))
    *(structureEmissivity*earthIR_W_m2 + structureAbsorptivity*A);

  heaterPower_out_W = heaterPower_W*max(0, min(1, (heaterSetpoint_degC + 273.15 - Tb)/2));

  der(Tp) = clock_rate*(panelSun + panelEarth - array_power_W
    - (cellEmissivity + backEmissivity)*sigma*panelArea_m2*Tp^4
    - hingeConductance_W_K*(Tp - Ts))/panelHeatCapacity_J_K;
  der(Ts) = clock_rate*(structureSun + structureEarth + dissipation_W
    - structureEmissivity*sigma*2*(faceX_m2 + faceY_m2 + faceZ_m2)*Ts^4
    + hingeConductance_W_K*(Tp - Ts) - batteryConductance_W_K*(Ts - Tb))/structureHeatCapacity_J_K;
  der(Tb) = clock_rate*(battery_loss_W + heaterPower_out_W
    + batteryConductance_W_K*(Ts - Tb))/batteryHeatCapacity_J_K;

  panelTemp_degC = Tp - 273.15;
  structureTemp_degC = Ts - 273.15;
  batteryTemp_degC = Tb - 273.15;
  absorbedSun_W = panelSun + structureSun;
  absorbedEarth_W = panelEarth + structureEarth;
  radiated_W = (cellEmissivity + backEmissivity)*sigma*panelArea_m2*Tp^4
    + structureEmissivity*sigma*2*(faceX_m2 + faceY_m2 + faceZ_m2)*Ts^4;
end CubeSatThermal;
