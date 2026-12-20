model CubeSatComms "S-band radio and onboard storage: sends to the best ground station in view and keeps the data budget"
  // Three ground stations (CubeSatGroundStation, one each) say what rate the
  // link to them would carry now. The radio has one antenna and one channel:
  // it sends to the station with the highest rate. Images come in from the
  // payload (CubeSatPayload) and wait in storage until a pass.
  //
  // The data budget compares, per day of orbit time, what the payload makes
  // with what the network could have taken (the best station's rate whenever
  // one is in view, whether or not there was data to send).
  parameter Real transmitter_W(unit="W") = 6 "DC power while sending: 1 W out at 17 % efficiency";
  parameter Real storage_Mbit = 64000 "8 GB of onboard storage";

  input Real clock_rate = 1 "Orbit seconds per simulation second";
  input Real data_in_Mbit_s = 0 "Processed images from the payload, megabits per orbit second";
  input Real transmit_allowed = 1 "0 when the power system sheds the transmitter at low charge";
  input Real rate_1 = 0 "Rate the link to each station would carry, Mbit/s";
  input Real rate_2 = 0;
  input Real rate_3 = 0;
  input Real elevation_1(unit="deg") = -90 "Elevation of the CubeSat at each station";
  input Real elevation_2(unit="deg") = -90;
  input Real elevation_3(unit="deg") = -90;

  output Real station "Station in use: 1, 2 or 3; 0 with none in view";
  output Real elevation_deg(unit="deg") "Elevation at the station in use, or the highest when none";
  output Real in_contact "1 while any station has a link, else 0";
  output Real dataRate_Mbit_s "Rate of the link in use";
  output Real sending "1 while the radio sends, else 0";
  output Real stored_MB "Data on board, not yet sent, megabytes";
  output Real storage_percent "Part of the storage in use";
  output Real sent_MB "Data received on the ground, megabytes";
  output Real taken_MB "Data the payload stored, megabytes";
  output Real lost_MB "Data the payload made with the storage full";
  output Real radio_power_W(unit="W") "Transmitter power, for the power budget";
  output Real contact_percent "Part of the time with a station in view";
  output Real made_MB_day "Payload data per day, averaged so far";
  output Real capacity_MB_day "What the station network could take per day, averaged so far";
  output Real needed_kbit_s "Average downlink rate the payload needs, kbit/s";
protected
  Real best "Highest rate on offer";
  Real room "Fades taking data out as the storage fills";
  Real elapsed(start = 0, fixed = true) "Orbit seconds since the start";
  Real stored(start = 0, fixed = true);
  Real sent(start = 0, fixed = true);
  Real taken(start = 0, fixed = true);
  Real made(start = 0, fixed = true);
  Real offered(start = 0, fixed = true) "Megabits the network could have taken";
  Real inView(start = 0, fixed = true) "Orbit seconds with a link";
equation
  best = max(rate_1, max(rate_2, rate_3));
  station = if best <= 0 then 0 else if rate_1 >= best then 1 else if rate_2 >= best then 2 else 3;
  elevation_deg = if best <= 0 then max(elevation_1, max(elevation_2, elevation_3))
    else if rate_1 >= best then elevation_1 else if rate_2 >= best then elevation_2 else elevation_3;
  in_contact = if best > 0 then 1 else 0;
  dataRate_Mbit_s = best;

  // Storage: images in, the link out. The last megabit goes at a fading rate.
  sending = if best > 0 and transmit_allowed > 0.5 then min(1, stored/max(best, 1e-3)) else 0;
  room = max(0, min(1, (storage_Mbit - stored)/100));
  der(elapsed) = clock_rate;
  der(made) = clock_rate*data_in_Mbit_s;
  der(taken) = clock_rate*data_in_Mbit_s*room;
  der(sent) = clock_rate*sending*best;
  der(stored) = clock_rate*(data_in_Mbit_s*room - sending*best);
  der(offered) = clock_rate*best;
  der(inView) = clock_rate*in_contact;
  stored_MB = stored/8;
  storage_percent = 100*stored/storage_Mbit;
  sent_MB = sent/8;
  taken_MB = taken/8;
  lost_MB = (made - taken)/8;
  radio_power_W = (if sending > 0 then 1 else 0)*transmitter_W;
  contact_percent = 100*inView/max(1, elapsed);
  made_MB_day = made/8*86400/max(600, elapsed);
  capacity_MB_day = offered/8*86400/max(600, elapsed);
  needed_kbit_s = 1000*made/max(600, elapsed);
end CubeSatComms;
