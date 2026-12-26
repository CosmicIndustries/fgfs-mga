# Stubs so mga-career/Nasal/progress.nas runs in nasal-run (no property tree). GPL-2.0-or-later.
var Fake = {
    new: func { return {parents: [Fake], v: {}, kids: {}}; },
    getNode: func(n, create = 0) { if (!contains(me.kids, n)) me.kids[n] = Fake.new(); return me.kids[n]; },
    getValue: func(n = nil) { return n == nil ? nil : (contains(me.v, n) ? me.v[n] : nil); },
    setValue: func(n, x) { me.v[n] = x; }, setBoolValue: func(n, x) { me.v[n] = x ? 1 : 0; },
};
var stateN = Fake.new(); var careerN = Fake.new();
var ON = 1; var PROFILE = ""; var OPEN = 0; var TOLD = []; var SAVES = 0;
var enabled = func ON; var profileName = func PROFILE;
var getprop = func(p) { return p == "/sim/mga-career/all-open" ? OPEN : nil; };
var tell = func(s, secs = 6) { append(TOLD, s); };
var saveState = func { SAVES += 1; };
var later = func(secs, f) { f(); };
