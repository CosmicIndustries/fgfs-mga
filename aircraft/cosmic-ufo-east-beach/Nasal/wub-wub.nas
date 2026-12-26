# Cosmic UFO (East Beach): "5th-dimensional" wub-wub easter egg. Press B to
# toggle. One envelope (LEVEL, 0..1, a lazy half-time dubstep wobble) drives
# three things so they stay in sync:
#   - the bass loop's volume (Sounds/wub-sound.xml)
#   - the hull's glass band: a small scale pulse and an emissive glow
#     (cosmic-ufo.xml animations, via the derived EM_R/G/B properties below)
#   - a "bass" force-feedback cue on a Saitek Evo Force, if one's plugged in
#     and fgfs-mga-ffb is running (Protocol/fgfs-mga-ffb.xml reads LEVEL)
var ON = "/sim/model/wub-wub/on";
var LEVEL = "/sim/model/wub-wub/level";
var EM_R = "/sim/model/wub-wub/em-r";
var EM_G = "/sim/model/wub-wub/em-g";
var EM_B = "/sim/model/wub-wub/em-b";
var T0 = "/sim/model/wub-wub/t0";

var RATE = 2.6; # wobbles per second

setprop(ON, 0);
setprop(LEVEL, 0);
setprop(EM_R, 0.20);
setprop(EM_G, 0.26);
setprop(EM_B, 0.32);

var tick = func {
    if (!getprop(ON)) {
        setprop(LEVEL, 0);
        setprop(EM_R, 0.20);
        setprop(EM_G, 0.26);
        setprop(EM_B, 0.32);
        return;
    }
    var t = systime() - getprop(T0);
    var phase = math.sin(t * RATE * 2 * math.pi) * 0.5 + 0.5;
    var level = phase * phase * phase; # cube it: a sharp dubstep pulse, not a smooth sine
    setprop(LEVEL, level);
    setprop(EM_R, 0.20 + level * 0.55);
    setprop(EM_G, 0.26 + level * 0.55);
    setprop(EM_B, 0.32 + level * 0.60);
    settimer(tick, 0.03);
};

var toggle = func {
    var on = !getprop(ON);
    setprop(ON, on);
    if (on) {
        setprop(T0, systime());
        tick();
    }
};
