# Stand-ins for FlightGear's built-ins that ambient.nas's Layer uses, for nasal-run (records what it plays).
globals.props_set = {};
globals.played = [];
globals.setprop = func(path, v) { props_set[path] = v; };
globals.getprop = func(path) { contains(props_set, path) ? props_set[path] : nil };
globals.fgcommand = func(name, node) { append(played, node); 1 };
globals.props = { Node: { new: func(h) { h } }, globals: nil };
globals.maketimer = func { { start: func {}, stop: func {} } };
globals.systime = func { 0 };
