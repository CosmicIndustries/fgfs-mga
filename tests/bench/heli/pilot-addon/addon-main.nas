# Bench pilot: a simple helicopter pilot model run every frame. Controlled through /bench/*.
var main = func(addon) {
  var B = props.globals.getNode("/bench", 1);
  foreach (var k; ["kp", "kd", "ki", "hkp", "hkd", "on", "mode", "hover-ft", "lever", "ramp", "kv"]) B.initNode(k, 0.0, "DOUBLE");
  setprop("/bench/kp", 0.03); setprop("/bench/kd", 0.02); setprop("/bench/hover-ft", 4); setprop("/bench/ramp", 0.03);
  var st = {t0: 0, hdg0: 0, agl0: 0, trim_r: 0, ia: 0, ie: 0, air: 0, fh: nil, last: 0, lever: 0, ia0: 0};
  var r = func(p) { var v = getprop(p); return v == nil ? 0 : v; };
  var clamp = func(x, a, b) { x < a ? a : (x > b ? b : x) };
  var loop = func {
    var on = r("/bench/on");
    if (on < 0.5) { if (st.fh != nil) { io.close(st.fh); st.fh = nil; } return; }
    var now = r("/sim/time/elapsed-sec");
    if (st.fh == nil) {
      st.fh = io.open(getprop("/bench/file") or "bench.csv", "w");
      io.write(st.fh, "t,lever,ail,ele,rud,roll,pitch,hdg,agl,rpm,p,q,r,vs,u,v\n");
      st.t0 = now; st.hdg0 = r("/orientation/heading-deg"); st.agl0 = r("/position/altitude-agl-ft");
      st.trim_r = 0; st.air = 0; st.lever = r("/bench/lever"); st.last = now; st.ia = 0; st.ie = 0;
    }
    var dt = now - st.last; st.last = now; var t = now - st.t0;
    if (dt <= 0) return;
    var roll = r("/orientation/roll-deg");
    var pitch = r("/orientation/pitch-deg");
    var hdg = r("/orientation/heading-deg");
    var agl = r("/position/altitude-agl-ft");
    var rpm = r("/rotors/main/rpm");
    var p = r("/orientation/roll-rate-degps");
    var q = r("/orientation/pitch-rate-degps");
    var yr = r("/orientation/yaw-rate-degps");
    var vs = r("/velocities/vertical-speed-fps");
    var u = r("/velocities/uBody-fps");
    var v = r("/velocities/vBody-fps");
    var mode = r("/bench/mode");   # 0 = full pilot, 1 = cyclic hands off (pedal + collective only), 2 = everything frozen
    var kp = r("/bench/kp");
    var kd = r("/bench/kd");
    var ki = r("/bench/ki");
    var e = math.mod(hdg - st.hdg0 + 540, 360) - 180;
    st.trim_r += -0.01 * e * dt;
    var rud = clamp(-0.04 * e - 0.01 * yr + st.trim_r, -1, 1);
    # outer loop: hold zero ground speed (body axes) by asking for an attitude
    var kv = r("/bench/kv");
    var roll_t = clamp(-kv * v, -10, 10); var pitch_t = clamp(kv * u, -10, 10);
    st.ia += (roll - roll_t) * dt; st.ie += (pitch - pitch_t) * dt;
    var ail = clamp(-kp * (roll - roll_t) - kd * p - ki * st.ia, -1, 1);
    var ele = clamp(kp * (pitch - pitch_t) + kd * q + ki * st.ie, -1, 1);
    if (mode >= 1) { ail = r("/controls/flight/aileron"); ele = r("/controls/flight/elevator"); }
    var hup = agl - st.agl0;
    if (!st.air) {
      st.lever = clamp(st.lever + r("/bench/ramp") * dt, 0, 1);
      if (hup > 1.0) st.air = 1;
    } else {
      st.lever = clamp(st.lever + (-0.02 * (hup - r("/bench/hover-ft")) - 0.01 * vs) * dt, 0, 1);
    }
    if (mode < 2) {
      setprop("/controls/engines/engine/throttle", 1 - st.lever);
      setprop("/controls/flight/rudder", rud);
      setprop("/controls/flight/aileron", ail); setprop("/controls/flight/elevator", ele);
    }
    io.write(st.fh, sprintf("%.3f,%.4f,%.3f,%.3f,%.3f,%.2f,%.2f,%.2f,%.2f,%.1f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f\n",
      t, st.lever, ail, ele, rud, roll, pitch, hdg, agl, rpm, p, q, yr, vs, u, v));
  };
  var tm = maketimer(0, loop); tm.simulatedTime = 1; tm.start();
};
