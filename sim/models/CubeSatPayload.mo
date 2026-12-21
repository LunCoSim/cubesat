model CubeSatPayload "Earth-observation camera and onboard image processing: images, computing, energy and data volume"
  // A multispectral camera takes an image every sample interval while it points
  // at the ground below and that ground is in daylight. The flight computer processes each image
  // before storing it:
  //   radiometric correction -> cloud detection -> compression (CCSDS 123)
  // Cloudy images are dropped; the rest are compressed into storage
  // (CubeSatComms). The work per image is counted in operations per sample
  // (pixel and band), run on a CubeSat processor board (dual Cortex-A9 with
  // NEON, Zynq-7020 class).
  //
  // Values are typical of 3U Earth-observation CubeSats (Dove / Simera
  // MultiScape class sensors). The camera's and the processor's idle power is
  // in the power model's bus load; this model adds what an image costs.

  // Camera
  parameter Real pixelsAcross = 2048;
  parameter Real pixelsAlong = 2048;
  parameter Real bands = 4 "Blue, green, red, near infrared";
  parameter Real bitsPerSample = 12;
  parameter Real cameraOn_W(unit="W") = 6 "Sensor and readout during an image";
  parameter Real cameraOnTime_s(unit="s") = 5 "Warm-up, exposure and readout";
  parameter Real sunZenithMax_deg(unit="deg") = 80 "Images only with the Sun at least 10 deg above the ground's horizon";
  parameter Real offNadirMax_deg(unit="deg") = 30 "Images only with the camera this close to straight down";
  // Onboard processing
  parameter Real opsPerSample = 150 "Correction, cloud detection and compression, operations per sample";
  parameter Real processorRate_GOPS = 2.0 "Sustained rate of the flight computer, 1e9 operations per second";
  parameter Real processing_W(unit="W") = 2.5 "Extra power of the processor while busy";
  parameter Real cloudyDropped = 0.5 "Part of the images dropped as too cloudy";
  parameter Real compressionRatio = 3.5 "Near-lossless CCSDS 123 on 12-bit samples";

  input Real clock_rate = 1 "Orbit seconds per simulation second";
  input Real sample_interval_s(unit="s") = 30 "Time between images, set from the twin's panel; at least one image long";
  input Real duty = 1 "Payload duty the power system allows (low-charge shedding), 0..1";
  input Real sun_direction_x = 0 "Unit vector to the Sun, body axes; the camera looks along -Y";
  input Real sun_direction_y = 1;
  input Real sun_direction_z = 0;
  input Real earth_direction_x = 0 "Unit vector to Earth's centre, body axes";
  input Real earth_direction_y = -1;
  input Real earth_direction_z = 0;

  output Real imaging "1 while the camera sees the ground below in daylight and the payload is on";
  output Real off_nadir_deg(unit="deg") "Angle between the camera and straight down";
  output Real readings_per_s(unit="1/s") "Images per orbit second";
  output Real measurements "Images taken since the start (whole images: round down)";
  output Real kept "Images kept after cloud detection";
  output Real raw_MB_per_image "Size of one image from the sensor";
  output Real stored_MB_per_image "Size of a kept image after compression";
  output Real ops_per_image_G "Operations to process one image, 1e9";
  output Real processing_s_per_image(unit="s") "Processor time for one image";
  output Real energy_per_image_J(unit="J") "Camera plus processing";
  output Real compute_GOPS "Average processing load, 1e9 operations per second";
  output Real processor_percent "Part of the time the processor is busy with images";
  output Real payload_power_W(unit="W") "Average extra power for the power budget";
  output Real data_out_Mbit_s "Processed data to storage, megabits per orbit second";
protected
  constant Real pi = 3.141592653589793;
  Real interval_s;
  Real sunZenith "Cosine of the Sun's zenith angle on the ground below";
  Real taken(start = 0, fixed = true);
  Real samples "Samples in one image";
equation
  interval_s = max(cameraOnTime_s, sample_interval_s);
  sunZenith = -(sun_direction_x*earth_direction_x + sun_direction_y*earth_direction_y + sun_direction_z*earth_direction_z);
  off_nadir_deg = acos(max(-1, min(1, -earth_direction_y)))*180/pi;
  imaging = if sunZenith > cos(sunZenithMax_deg*pi/180) and off_nadir_deg < offNadirMax_deg and duty > 0 then 1 else 0;
  readings_per_s = imaging*duty/interval_s;
  der(taken) = clock_rate*readings_per_s;
  measurements = taken;
  kept = taken*(1 - cloudyDropped);

  samples = pixelsAcross*pixelsAlong*bands;
  raw_MB_per_image = samples*bitsPerSample/8e6;
  stored_MB_per_image = raw_MB_per_image/compressionRatio;
  ops_per_image_G = samples*opsPerSample/1e9;
  processing_s_per_image = ops_per_image_G/processorRate_GOPS;
  energy_per_image_J = cameraOn_W*cameraOnTime_s + processing_W*processing_s_per_image;
  compute_GOPS = readings_per_s*ops_per_image_G;
  processor_percent = 100*readings_per_s*processing_s_per_image;
  payload_power_W = readings_per_s*energy_per_image_J;
  data_out_Mbit_s = readings_per_s*(1 - cloudyDropped)*stored_MB_per_image*8;
end CubeSatPayload;
