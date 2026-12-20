model CubeSatObservation
 parameter Real sampleInterval_s(unit="s", min=5) = 10;
 parameter Real busPower_W(unit="W") = 4;
 parameter Real sensorOnPower_W(unit="W") = 6;
 parameter Real sensorOnTime_s(unit="s") = 5;
 output Real averagePower_W(unit="W");
 output Real energyUsed_Wh(unit="W.h", start=0, fixed=true);
equation
 averagePower_W = busPower_W + sensorOnPower_W * sensorOnTime_s / sampleInterval_s;
 der(energyUsed_Wh) = averagePower_W / 3600;
end CubeSatObservation;
