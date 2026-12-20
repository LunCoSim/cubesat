package CubeSatChecks "Stand-alone checks of the twin's models, run by check_models.py in OpenModelica"
  model Orbit "The twin's orbit as an exact Kepler orbit, through CubeSatOrbitInfo"
    parameter Real mu = 3.986004418e14;
    parameter Real a = 6928137, e = 0.001, i = 97.6*3.141592653589793/180, W = 67.5*3.141592653589793/180, w = 0, M = 255*3.141592653589793/180;
    Real E(start = M), nu, rr, px, py, pz, vx, vy, vz, p;
    CubeSatOrbitInfo info(celestial_time_s = 851126400.0 + time, position_x = px, position_y = py, position_z = pz,
      velocity_x = vx, velocity_y = vy, velocity_z = vz);
  equation
    E - e*sin(E) = M + sqrt(mu/a^3)*time;
    nu = 2*atan2(sqrt(1 + e)*sin(E/2), sqrt(1 - e)*cos(E/2));
    p = a*(1 - e^2);
    rr = p/(1 + e*cos(nu));
    px = rr*(cos(W)*cos(w + nu) - sin(W)*sin(w + nu)*cos(i));
    py = rr*(sin(W)*cos(w + nu) + cos(W)*sin(w + nu)*cos(i));
    pz = rr*sin(w + nu)*sin(i);
    vx = -sqrt(mu/p)*(cos(W)*(sin(w + nu) + e*sin(w)) + sin(W)*(cos(w + nu) + e*cos(w))*cos(i));
    vy = -sqrt(mu/p)*(sin(W)*(sin(w + nu) + e*sin(w)) - cos(W)*(cos(w + nu) + e*cos(w))*cos(i));
    vz = sqrt(mu/p)*(cos(w + nu) + e*cos(w))*sin(i);
  end Orbit;

  model Power "Average load for the slowest and fastest readings, and a battery through eclipses"
    CubeSatPower every5(sample_interval_s = 5, sun_visibility = 1, sun_direction_y = 1);
    CubeSatPower every60(sample_interval_s = 60, sun_visibility = 1, sun_direction_y = 1);
    CubeSatPower eclipses(sample_interval_s = 30, sun_direction_y = 0.5,
      sun_visibility = if sin(2*3.141592653589793*time/5739) > -0.35 then 1 else 0);
  end Power;

  model Link "The twin's orbit over Svalbard, with the readings of every 30 s"
    parameter Real mu = 3.986004418e14, a = 6928137;
    parameter Real i = 97.6*3.141592653589793/180, W = 67.5*3.141592653589793/180, M0 = 255*3.141592653589793/180;
    Real u, px, py, pz;
    CubeSatComms c(celestial_time_s = 851126400.0 + time, position_x = px, position_y = py, position_z = pz,
      readings_per_s = 1/30);
  equation
    u = M0 + sqrt(mu/a^3)*time;
    px = a*(cos(W)*cos(u) - sin(W)*sin(u)*cos(i));
    py = a*(sin(W)*cos(u) + cos(W)*sin(u)*cos(i));
    pz = a*sin(u)*sin(i);
  end Link;
end CubeSatChecks;
