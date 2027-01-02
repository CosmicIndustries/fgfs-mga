# mga-menu: the MGA add-on menus grouped under a few menus, and MGA > Back to menu (fgfs-mga, GPL-2.0-or-later),
# 2026-12-23. The user: "clean up the menu bar add a back to menu button".
#
# FlightGear gives every add-on its own top-level menu (Addon::addToFGMenubar appends each add-on's
# addon-menubar-items.xml menus to /sim/menubar/default at start-up, before any add-on's main runs), so a full
# fgfs-mga setup shows a dozen or more. Here each add-on's menus are found by reading that add-on's own
# addon-menubar-items.xml (so only add-on menus move; FlightGear's and the aircraft's stay as they are), moved
# item for item into one of the GROUPS menus below a grey heading, and the menu bar is rebuilt (gui-redraw).
# Every binding is copied unchanged, so each entry does what it did before.
#
# Back to menu ends the flight. Started from the Board window (fgfs-mga sets /sim/mga-menu/back-to=board), the
# window is still open and asks how the check went. Otherwise /sim/restart-launcher-on-exit makes FlightGear
# open its own launcher again as it closes (FlightGear's --restart-launcher; needs a build with the Qt launcher).
#
# FlightGear's own reset (File > Reset, Shift-Esc, the launcher's "Reset after a crash") keeps /sim/menubar as it
# was (NewGUI marks it PRESERVE) and does not add the add-on menus again, so after a reset the grouped menus are
# already there. The MGA and group menus carry a <mga-menu-group> marker and are reused, never made twice.
var GROUPS = [
    # [menu label, add-on ids or id fragments, lower case]
    ["Training",      ["mga-lessons", "mga-checklist", "mga-fdlas", "mga-logbook", "logbook", "landing_rate", "landing-rate", "mga-career", "mga-oxygen"]],
    ["Avionics",      ["mga-gtn", "mga-wxradar", "mga-efb", "mga-lightbar"]],
    ["World",         ["mga-seasons", "mga-wildlife", "mga-ambient", "mga-carrier-live"]],
    ["ATC and radio", ["atc", "gca", "par", "runway", "radio", "chatter"]],
];
var OTHER = "Add-ons";
var SELF = "org.cosmicindustries.mga-menu";

var group_of = func(id) {
    var lid = string.lc(id);
    foreach (var g; GROUPS)
        foreach (var k; g[1]) {
            # exact id ending first (org.x.mga-lessons), then a fragment anywhere for third-party add-ons
            if (size(lid) >= size(k) and substr(lid, size(lid) - size(k)) == k) return g[0];
        }
    foreach (var g; GROUPS)
        foreach (var k; g[1])
            if (find(k, lid) >= 0) return g[0];
    return OTHER;
};

# The labels of the menus an add-on adds, read from its own addon-menubar-items.xml.
var addon_menu_labels = func(path) {
    var f = path ~ "/addon-menubar-items.xml";
    if (io.stat(f) == nil) return [];
    var n = call(io.read_properties, [f], nil, nil, var err = []);
    if (size(err) or n == nil) return [];
    var out = [];
    var mb = n.getNode("menubar-items");
    if (mb != nil) foreach (var m; mb.getChildren("menu")) append(out, m.getValue("label") or "");
    return out;
};

var item = func(menu, label, script, enabled = 1) {
    var it = menu.addChild("item");
    it.setValue("label", label);
    it.setBoolValue("enabled", enabled);
    if (script != nil) {
        var b = it.addChild("binding");
        b.setValue("command", "nasal");
        b.setValue("script", script);
    }
    return it;
};

var backToMenu = func {
    var to = getprop("/sim/mga-menu/back-to") or "launcher";
    print("mga-menu: back to menu (" ~ to ~ ")");
    if (to != "board") setprop("/sim/restart-launcher-on-exit", 1);
    fgcommand("exit");
};

# The menu this add-on made for a label, kept through a reset, or a new one.
var group_menu = func(bar, label) {
    foreach (var m; bar.getChildren("menu"))
        if (m.getValue("mga-menu-group") == label) return [m, 1];
    var m = bar.addChild("menu");
    m.setValue("label", label);
    m.setValue("mga-menu-group", label);
    return [m, 0];
};

var regroup = func {
    var bar = props.globals.getNode("/sim/menubar/default", 1);
    var menus = bar.getChildren("menu");
    var used = {};                                  # menu node index -> 1, once claimed
    var groups = {};                                # group label -> [[menu label, menu node], ...]
    var order = [];
    var ids = props.globals.getNode("/addons/by-id");
    if (ids == nil) return 0;
    foreach (var a; ids.getChildren()) {
        var id = a.getName();
        if (id == SELF) continue;
        var path = a.getValue("path");
        if (path == nil) continue;
        var g = group_of(id);
        foreach (var lab; addon_menu_labels(path)) {
            # add-on menus are appended last, so search from the end
            for (var i = size(menus) - 1; i >= 0; i -= 1) {
                if (used[i] != nil or (menus[i].getValue("label") or "") != lab) continue;
                used[i] = 1;
                if (groups[g] == nil) { groups[g] = []; append(order, g); }
                append(groups[g], [lab, menus[i]]);
                break;
            }
        }
    }
    var moved = 0;
    var mga = group_menu(bar, "MGA");
    var kept = mga[1];
    if (!kept) item(mga[0], "Back to menu (ends this flight)", "mgaMenu.backToMenu();");
    foreach (var g; [GROUPS[0][0], GROUPS[1][0], GROUPS[2][0], GROUPS[3][0], OTHER]) {
        if (groups[g] == nil) continue;
        var m = group_menu(bar, g)[0];
        foreach (var pair; groups[g]) {
            if (size(groups[g]) > 1) item(m, "-- " ~ pair[0] ~ " --", nil, 0);
            foreach (var it; pair[1].getChildren("item")) {
                var c = m.addChild("item");
                props.copy(it, c);
                c.removeChild("name", 0);       # a <name> would make the menu look the label up in the translations
            }
            pair[1].remove();
            moved += 1;
        }
    }
    setprop("/sim/mga-menu/menus-moved", moved);
    fgcommand("gui-redraw");
    if (kept) {
        var n = 0;
        foreach (var m; bar.getChildren("menu")) if (m.getValue("mga-menu-group") != nil) n += 1;
        print("mga-menu: menus already grouped before FlightGear's reset, kept as they are (" ~ (n - 1)
              ~ " group menus, plus MGA > Back to menu" ~ (moved ? "; " ~ moved ~ " more add-on menus moved in" : "") ~ ")");
    } else
        print("mga-menu: " ~ moved ~ " add-on menus grouped under " ~ size(order) ~ " menus, plus MGA > Back to menu");
    return moved;
};

var main = func(addon) {
    globals["mgaMenu"] = { backToMenu: backToMenu, regroup: regroup, group_of: group_of };
    # the add-on menus are all in place before any main() runs; regroup once the GUI is up, too, in case
    # another add-on adds a menu late
    regroup();
};
