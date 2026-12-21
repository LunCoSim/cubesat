model CubeSatComms "S-band radio and onboard storage: sends to the ground station in view and keeps the data budget"
  // The link budget (CubeSatDownlink) says what rate the link to the station in
  // view carries now. The radio has one antenna and one channel. Images come in
  // from the payload (CubeSatPayload) and wait in storage until a pass.
  //
  // The data budget compares, per day of orbit time, what the payload makes
  // with what the network could have taken (the link's rate whenever a
  // station is in view, whether or not there was data to send).
  parameter Real transmitter_W(unit="W") = 6 "DC power while sending: 1 W out at 17 % efficiency";
  parameter Real storage_Mbit = 64000 "8 GB of onboard storage";

  input Real clock_rate = 1 "Orbit seconds per simulation second";
  input Real data_in_Mbit_s = 0 "Processed images from the payload, megabits per orbit second";
  input Real transmit_allowed = 1 "0 when the power system sheds the transmitter at low charge";
  input Real rate_Mbit_s = 0 "Rate the link carries, 0 without one";

  output Real in_contact "1 while there is a link, else 0";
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
  Real room "Fades taking data out as the storage fills";
  Real elapsed(start = 0, fixed = true) "Orbit seconds since the start";
  Real stored(start = 0, fixed = true);
  Real sent(start = 0, fixed = true);
  Real taken(start = 0, fixed = true);
  Real made(start = 0, fixed = true);
  Real offered(start = 0, fixed = true) "Megabits the network could have taken";
  Real inView(start = 0, fixed = true) "Orbit seconds with a link";
equation
  in_contact = if rate_Mbit_s > 0 then 1 else 0;
  dataRate_Mbit_s = rate_Mbit_s;

  // Storage: images in, the link out. The last megabit goes at a fading rate.
  sending = if rate_Mbit_s > 0 and transmit_allowed > 0.5 then min(1, stored/max(rate_Mbit_s, 1e-3)) else 0;
  room = max(0, min(1, (storage_Mbit - stored)/100));
  der(elapsed) = clock_rate;
  der(made) = clock_rate*data_in_Mbit_s;
  der(taken) = clock_rate*data_in_Mbit_s*room;
  der(sent) = clock_rate*sending*rate_Mbit_s;
  der(stored) = clock_rate*(data_in_Mbit_s*room - sending*rate_Mbit_s);
  der(offered) = clock_rate*rate_Mbit_s;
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
