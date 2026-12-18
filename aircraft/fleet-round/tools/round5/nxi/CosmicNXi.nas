# Cosmic Industries (fgfs-mga, GPL-2.0-or-later), 2026-12-17: G1000 NXi features for FlightGear's FG1000.
#
# FlightGear's FG1000 models the original G1000. The NXi is Garmin's own software and cannot be put into
# FlightGear; this file adds, in independently written code, NXi features Garmin lists for the NXi
# (garmin.com, "Garmin introduces G1000 NXi", and the G1000 NXi Cockpit Reference Guide 190-02178-03):
#   1. Map/HSI softkey on the PFD: Layout > Map Off / Inset Map / HSI Map. HSI Map draws the moving map
#      inside the HSI compass rose (heading up, own ship in the centre), with the CDI on top.
#   2. Runway distance remaining: on the takeoff or landing roll the PFD shows the runway left,
#      at 3000, 2000, 1000 and 500 ft, and /cosmic/nxi/rwy-remaining-ft always has the value.
#   3. COM station name: when FlightGear knows the station on the active COM frequency, its name is shown
#      in the PFD bar under the frequencies (/cosmic/nxi/com1-station).
# It is a training aid, not Garmin software, and the layout is not certified or exact.
#
# Loaded by glass.nas into the fg1000 namespace after the displays exist, when /cosmic/glass/nxi is true.
# Status in /cosmic/nxi/status ("ok" or the error).

var CosmicNXi = {
    HSI_CENTRE : [459.5, 586.5],   # centre of the FG1000 PFD compass rose (PFDInstruments.svg)
    HSI_MAP_HALF : 100,            # half side of the map square; its corners stay inside the 145 px rose disk
    HSI_MAP_RING_PX : 126,         # distance from centre to the inside of the tick ring: the map's range
    HSI_DEFAULT_ZOOM : 10,         # 4 nm (fg1000.RANGES index)
    CALLOUTS_FT : [3000, 2000, 1000, 500],

    attach : func(pfd) {
        var pg = pfd.PFDInstruments;
        var c = CosmicNXi.HSI_CENTRE;

        # --- HSI map: a group behind the rose markings, holding a dark disk and the map.
        var compass = pg.getElement("Compass");
        var grp = compass.createChild("group", "cosmic-nxi-hsi-map");
        grp.setInt("z-index", -1);
        grp.createChild("path").circle(145, c[0], c[1]).setColorFill(0.243, 0.243, 0.243).setStrokeLineWidth(0);
        var holder = grp.createChild("group");
        var h = CosmicNXi.HSI_MAP_HALF;
        pg._cosmicHsiMap = fg1000.NavMap.new(pg, holder, c,
            sprintf("rect(%dpx, %dpx, %dpx, %dpx)", -h, h, h, -h), 0, 2);
        pg._cosmicHsiMapZoom = CosmicNXi.HSI_DEFAULT_ZOOM;
        pg._cosmicHsiRange = grp.createChild("text")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf")
            .setFontSize(16).setColor(1, 1, 1).setAlignment("right-bottom")
            .setTranslation(c[0] + h - 4, c[1] + h - 2);
        pg._cosmicHsiGroup = grp;
        pg._cosmicRoseBg = pg.getSVG().getElementById("path4209");   # the rose's own grey disk
        pg._cosmicLayout = "OFF";
        grp.setVisible(0);

        # --- Runway distance remaining: a boxed message above the HSI.
        var ann = pg.getGroup().createChild("group", "cosmic-nxi-rwy");
        ann.setInt("z-index", 30);
        ann.createChild("path").rect(c[0] - 115, 392, 230, 30).setColorFill(0, 0, 0).setColor(1, 1, 1).setStrokeLineWidth(1);
        pg._cosmicRwyText = ann.createChild("text")
            .setFont("LiberationFonts/LiberationSans-Bold.ttf")
            .setFontSize(20).setColor(1, 1, 1).setAlignment("center-center")
            .setTranslation(c[0], 407);
        pg._cosmicRwyGroup = ann;
        ann.setVisible(0);

        # --- COM station name under the frequencies in the PFD's top bar.
        pg._cosmicComText = pg.getGroup().createChild("text", "cosmic-nxi-com-station")
            .setFont("LiberationFonts/LiberationSans-Regular.ttf")
            .setFontSize(15).setColor(0, 1, 1).setAlignment("right-top")
            .setTranslation(1018, 54);
        pg._cosmicComText.setInt("z-index", 30);

        pg.topMenu(pfd._MFDDevice, pg, nil);
        CosmicNXi._timer = maketimer(0.5, func CosmicNXi.tick(pg));
        CosmicNXi._timer.start();
        setprop("/cosmic/nxi/status", "ok");
        setprop("/cosmic/nxi/hsi-layout", "OFF");
    },

    # Layout: "OFF", "INSET" or "HSI". The inset map and the HSI map are never both on (as on the NXi).
    setLayout : func(pg, layout) {
        pg.setInsetMapVisible(layout == "INSET");
        var hsi = (layout == "HSI");
        pg._cosmicHsiGroup.setVisible(hsi);
        if (pg._cosmicRoseBg != nil) pg._cosmicRoseBg.setVisible(!hsi);
        pg._cosmicHsiMap.setVisible(hsi);
        if (hsi) CosmicNXi.setHsiZoom(pg, pg._cosmicHsiMapZoom);
        pg._cosmicLayout = layout;
        setprop("/cosmic/nxi/hsi-layout", layout);
    },

    setHsiZoom : func(pg, zoom) {
        zoom = math.clamp(zoom, 5, 18);      # 0.5 nm to 30 nm inside the rose
        pg._cosmicHsiMapZoom = zoom;
        pg._cosmicHsiMap.setZoom(zoom);
        # NavMap draws its range over 344.5 px; inside the rose the range is the distance to the tick ring.
        pg._cosmicHsiMap.setScreenRange(CosmicNXi.HSI_MAP_RING_PX);
        pg._cosmicHsiRange.setText(fg1000.RANGES[zoom].label);
        setprop("/cosmic/nxi/hsi-range", fg1000.RANGES[zoom].label);
    },

    activeMap : func(pg) {
        return (pg._cosmicLayout == "HSI") ? pg._cosmicHsiMap : pg.insetMap;
    },

    # --- softkeys (replace the FG1000's INSET with the NXi's MAP/HSI)
    topMenu : func(device, pg, menuitem) {
        pg.clearMenu();
        pg.resetMenuColors();
        pg.addMenuItem(1, "MAP/HSI", pg, fg1000.CosmicNXi.mapHsiMenu);
        pg.addMenuItem(3, "PFD OPT", pg, pg.mfd.PFDInstruments.PFDMenu);
        pg.addMenuItem(4, "OBS", pg);
        pg.addMenuItem(5, "CDI", pg,  func(dev, pg, mi) { pg.getController().incrCDISource(); } );
        pg.addMenuItem(7, "XPDR", pg, pg.mfd.PFDInstruments.transponderMenu);
        pg.addMenuItem(8, "IDENT", pg, pg.mfd.PFDInstruments.setIdent);
        pg.addMenuItem(9, "TMR/REF", pg);
        pg.addMenuItem(10, "NRST", pg, pg.mfd.PFDInstruments.toggleNRST,
            func(svg, mi) { pg.mfd.PFDInstruments.toggleNRSTDisplay(device, pg, svg, mi); });
        pg.addMenuItem(11, "ALERTS", pg);
        device.updateMenus();
    },

    mapHsiMenu : func(device, pg, menuitem) {
        pg.clearMenu();
        pg.resetMenuColors();
        pg.addMenuItem(0, "LAYOUT", pg, fg1000.CosmicNXi.layoutMenu);
        pg.addMenuItem(1, "DCLTR", pg,
            func(dev, pg, mi) { fg1000.CosmicNXi.activeMap(pg).incrDCLTR(dev, mi); device.updateMenus(); },
            func(svg, mi) { mi.title = fg1000.CosmicNXi.activeMap(pg).getDCLTRTitle(); svg.setText(mi.title); svg.setVisible(1); });
        pg.addMenuItem(3, "TRAFFIC", pg,
            func(dev, pg, mi) { fg1000.CosmicNXi.activeMap(pg).toggleLayer("TFC"); device.updateMenus(); },
            func(svg, mi) { pg.display_toggle(device, svg, mi, "TFC"); });
        pg.addMenuItem(4, "TOPO", pg,
            func(dev, pg, mi) { fg1000.CosmicNXi.activeMap(pg).toggleLayer("OSM"); device.updateMenus(); },
            func(svg, mi) { pg.display_toggle(device, svg, mi, "OSM"); });
        pg.addMenuItem(10, "BACK", pg, fg1000.CosmicNXi.topMenu);
        pg.addMenuItem(11, "ALERTS", pg);
        device.updateMenus();
    },

    layoutMenu : func(device, pg, menuitem) {
        pg.clearMenu();
        pg.resetMenuColors();
        var item = func(id, title, layout) {
            pg.addMenuItem(id, title, pg,
                func(dev, pg, mi) { fg1000.CosmicNXi.setLayout(pg, layout); device.updateMenus(); },
                func(svg, mi) {
                    var bg = device.svg.getElementById(sprintf("SoftKey%d-bg", mi.menu_id));
                    if (pg._cosmicLayout == layout) { bg.setColorFill(0.5, 0.5, 0.5); svg.setColor(0, 0, 0); }
                    else { bg.setColorFill(0, 0, 0); svg.setColor(1, 1, 1); }
                    svg.setText(mi.title); svg.setVisible(1);
                });
        };
        item(0, "MAP OFF", "OFF");
        item(1, "INSET MAP", "INSET");
        item(2, "HSI MAP", "HSI");
        pg.addMenuItem(10, "BACK", pg, fg1000.CosmicNXi.mapHsiMenu);
        pg.addMenuItem(11, "ALERTS", pg);
        device.updateMenus();
    },

    # The range knob zooms whichever map is shown.
    handleRange : func(val) {
        var pg = me.page;
        if (contains(pg, "_cosmicLayout") and pg._cosmicLayout == "HSI") {
            fg1000.CosmicNXi.setHsiZoom(pg, pg._cosmicHsiMapZoom + (val > 0 ? 1 : -1));
        } else {
            if (val > 0) pg.insetMap.zoomOut() else pg.insetMap.zoomIn();
        }
        return emesary.Transmitter.ReceiptStatus_Finished;
    },

    # --- runway distance remaining and COM station name, twice a second
    _rwy : nil,
    _lastCallout : 99999,
    _lastOnRunway : -100,
    _rwyId : "",
    _annUntil : 0,

    onRunway : func(apt, pos, track) {
        if (apt == nil) return nil;
        foreach (var id; keys(apt.runways)) {
            var r = apt.runways[id];
            var thr = geo.Coord.new().set_latlon(r.lat, r.lon);
            var d = thr.distance_to(pos);
            var brg = thr.course_to(pos);
            var off = geo.normdeg180(brg - r.heading);
            var along = d * math.cos(off * D2R);
            var cross = d * math.sin(off * D2R);
            if (along < -30 or along > r.length + 30) continue;
            if (abs(cross) > r.width / 2 + 15) continue;
            if (abs(geo.normdeg180(track - r.heading)) > 30) continue;
            return { id: id, remaining_m: r.length - along };
        }
        return nil;
    },

    tick : func(pg) {
        call(func {
            var now = getprop("/sim/time/elapsed-sec");
            var gs = getprop("/velocities/groundspeed-kt") or 0;
            var agl = getprop("/position/altitude-agl-ft") or 9999;
            var hit = nil;
            if (gs > 20 and agl < 60) {
                var pos = geo.aircraft_position();
                var track = getprop("/orientation/heading-deg") or 0;
                hit = CosmicNXi.onRunway(airportinfo(), pos, track);
            }
            if (hit == nil) {
                setprop("/cosmic/nxi/rwy-remaining-ft", -1);
                # A new roll starts the calls again, but not a one-tick drop-out mid-roll.
                if (now - CosmicNXi._lastOnRunway > 10) CosmicNXi._lastCallout = 99999;
            } else {
                var ft = hit.remaining_m * M2FT;
                if (hit.id != CosmicNXi._rwyId) CosmicNXi._lastCallout = 99999;
                CosmicNXi._rwyId = hit.id;
                CosmicNXi._lastOnRunway = now;
                setprop("/cosmic/nxi/rwy-remaining-ft", int(ft));
                setprop("/cosmic/nxi/rwy-id", hit.id);
                # The call is the last mark passed: the smallest one at or above what is left.
                var co = nil;
                foreach (var c; CosmicNXi.CALLOUTS_FT) if (ft <= c) co = c;
                if (co != nil and co < CosmicNXi._lastCallout) {
                    CosmicNXi._lastCallout = co;
                    pg._cosmicRwyText.setText(sprintf("%d FT REMAINING", co));
                    setprop("/cosmic/nxi/rwy-callout", co);
                    CosmicNXi._annUntil = now + 4;
                }
            }
            pg._cosmicRwyGroup.setVisible(now < CosmicNXi._annUntil);

            # COM1 station name, if this FlightGear publishes one for the active frequency.
            var name = getprop("/instrumentation/comm[0]/station-name") or "";
            var type = getprop("/instrumentation/comm[0]/station-type") or "";
            var apt = getprop("/instrumentation/comm[0]/airport-id") or "";
            var label = string.uc(string.trim(apt ~ " " ~ type));
            if (label == "") label = string.uc(name);
            pg._cosmicComText.setText(label);
            setprop("/cosmic/nxi/com1-station", label);
        }, nil, nil, nil, var err = []);
        if (size(err)) setprop("/cosmic/nxi/status", "error: " ~ err[0]);
    },
};

# Install the softkeys and range handling on the FG1000 classes (the PFD page is already made).
fg1000.PFDInstruments.topMenu = CosmicNXi.topMenu;
fg1000.PFDInstrumentsController.handleRange = CosmicNXi.handleRange;
