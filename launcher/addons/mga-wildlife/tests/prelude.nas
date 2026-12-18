# FlightGear pieces the add-on's pure files use, for nasal-run (FlightGear has them built in).
var lc = func(s) {
    var out = "";
    for (var i = 0; i < size(s); i += 1) {
        var c = s[i];
        out ~= chr(c >= 65 and c <= 90 ? c + 32 : c);
    }
    return out;
};
