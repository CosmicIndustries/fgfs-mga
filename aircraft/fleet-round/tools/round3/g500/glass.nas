# Cosmic Industries fleet round 3 (2026-12-05): starts the FG1000 on the glass panel bezels of MGA's Arrow and
# Seminole (G500 stand-in: PFD on device 1) and Archer (G1000: PFD on device 1, MFD on device 2).
# 2026-12-17: the Seminole G1000 NXi variant (PA44-180-nxi) gets PFD and MFD with a two-engine strip.
# 2026-12-17: /cosmic/glass/nxi adds the G1000 NXi features in CosmicNXi.nas (Archer TX, trainer, Seminole NXi).
# Loaded from the aircraft's -set.xml, because FlightGear only runs <nasal> of the top-level model XML, not
# of sub-models. The set file says whether there is an MFD with /cosmic/glass/mfd. The screens are on
# whenever the sim runs (no avionics-bus model). Reports /cosmic/glass/status = "ok" or the error.
# Readability (2026-12-09): FG1000 makes its screens with mipmapping off, so at cockpit distance the small
# text shimmered and broke up. The screens are made here instead, the same size, with mipmapping on.
var cosmic_g1000_canvas = func(name) {
    return canvas.new({"name": name, "size": [1024, 768], "view": [1024, 768], "mipmapping": 1});
};
var cosmic_glass_err = [];
var cosmic_twin_eis_publisher = nil;
call(func {
    var nasal_dir = getprop("/sim/fg-root") ~ "/Aircraft/Instruments-3d/FG1000/Nasal/";
    if (!contains(globals, "fg1000") or !contains(globals.fg1000, "FG1000")) {
        io.load_nasal(nasal_dir ~ "FG1000.nas", "fg1000");
    }
    if (!contains(globals.fg1000, "GenericInterfaceController")) {
        io.load_nasal(nasal_dir ~ "Interfaces/GenericInterfaceController.nas", "fg1000");
    }
    var ic = fg1000.GenericInterfaceController.getOrCreateInstance();
    # The stock single-engine publisher omits CHTDegF, although the C182T EIS
    # template draws it. The Archer uses JSBSim's standard cht-degf property.
    # Swap in the PA-28 publisher before the interface starts publishing.
    # Twin-engine aircraft (2026-12-17) set /cosmic/glass/eis to "twin" and name their settings file in
    # /cosmic/glass/eis-config; they get the two-engine strip below instead of a one-engine publisher.
    var twin_eis = (getprop("/cosmic/glass/eis") == "twin");
    if (getprop("/cosmic/glass/mfd") and !twin_eis) {
        var aircraft_dir = getprop("/sim/aircraft-dir");
        var pa28_eis_publisher = aircraft_dir ~ "/Models/Cosmic-G500/GenericEISPublisher-PA28.nas";
        # 2026-12-17: a board that got this glass.nas without the publisher file next to it lost both screens
        # ("No such member: GenericEISPublisher"). Without the file, keep the stock publisher (no CHT on the
        # strip) and say so in /cosmic/glass/eis-status, so the G1000 still comes on.
        if (io.stat(pa28_eis_publisher) != nil) {
            foreach (var interface; fg1000.GenericInterfaceController.INTERFACE_LIST) {
                if (interface.id == "GenericEISPublisher") interface.path = pa28_eis_publisher;
            }
            setprop("/cosmic/glass/eis-status", "pa28");
        } else {
            setprop("/cosmic/glass/eis-status", "stock (GenericEISPublisher-PA28.nas missing: no CHT)");
            print("Cosmic glass: ", pa28_eis_publisher, " missing; using the stock engine publisher");
        }
    }
    ic.start();
    var sys = nil;
    if (twin_eis) {
        # The FG1000 page base class needs EISStyles and EISOptions for a page called "EIS"; fgdata only loads
        # them with its own one-engine strip, so they are loaded here.
        io.load_nasal(nasal_dir ~ "EIS/EISStyles.nas", "fg1000");
        io.load_nasal(nasal_dir ~ "EIS/EISOptions.nas", "fg1000");
        var twin_dir = getprop("/sim/aircraft-dir") ~ "/Models/Cosmic-TwinEIS/";
        io.load_nasal(twin_dir ~ getprop("/cosmic/glass/eis-config"), "fg1000");
        io.load_nasal(twin_dir ~ "CosmicTwinEIS.nas", "fg1000");
        io.load_nasal(twin_dir ~ "CosmicTwinEISPublisher.nas", "fg1000");
        # One engine feed at a time: the stock one-engine publisher stops, the two-engine one takes over.
        ic.GenericEISPublisherInstance.stop();
        cosmic_twin_eis_publisher = fg1000.CosmicTwinEISPublisher.new();
        cosmic_twin_eis_publisher.start();
        sys = fg1000.FG1000.getOrCreateInstance(fg1000.CosmicTwinEIS, twin_dir ~ "EIS-CosmicTwin.svg");
        setprop("/cosmic/glass/eis-status", "twin");
    } else {
        sys = fg1000.FG1000.getOrCreateInstance();
    }
    sys.addPFD(1, cosmic_g1000_canvas("PFD Canvas"));
    sys.display(1);
    sys.show(1);
    if (getprop("/cosmic/glass/mfd")) {
        sys.addMFD(2, cosmic_g1000_canvas("MFD Canvas"));
        sys.display(2);
        sys.show(2);
    }
    # G1000 NXi features (2026-12-17): the NXi's Map/HSI softkey (HSI map), runway distance remaining and the
    # COM station name on the PFD (CosmicNXi.nas). On for /cosmic/glass/nxi; when a set file doesn't say, every
    # PFD-and-MFD G1000 (Archer TX, trainer, Seminole NXi) gets it and the PFD-only G500 stand-ins don't.
    var nxi = getprop("/cosmic/glass/nxi");
    if (nxi == nil) nxi = getprop("/cosmic/glass/mfd");
    var nxi_file = getprop("/sim/aircraft-dir") ~ "/Models/Cosmic-G500/CosmicNXi.nas";
    if (nxi and io.stat(nxi_file) == nil) {
        # Same lesson as the publisher above: a missing file must not cost the screens; they stay plain G1000.
        setprop("/cosmic/nxi/status", "missing: CosmicNXi.nas");
        print("Cosmic glass: ", nxi_file, " missing; G1000 without the NXi features");
    } elsif (nxi) {
        call(func {
            io.load_nasal(nxi_file, "fg1000");
            fg1000.CosmicNXi.attach(sys.getDisplay(1));
        }, nil, nil, nil, var nxi_err = []);
        if (size(nxi_err)) {
            setprop("/cosmic/nxi/status", "error: " ~ nxi_err[0]);
            print("Cosmic glass: NXi features failed: " ~ nxi_err[0]);
        }
    }
}, nil, nil, nil, cosmic_glass_err);
if (size(cosmic_glass_err)) {
    setprop("/cosmic/glass/status", "error: " ~ cosmic_glass_err[0]);
    print("Cosmic glass: FG1000 failed: " ~ cosmic_glass_err[0]);
} else {
    setprop("/cosmic/glass/status", "ok");
    print("Cosmic glass: FG1000 PFD", getprop("/cosmic/glass/mfd") ? " and MFD" : "", " running");
}

# G5 standby (PA28 package only, i.e. when its g5 Nasal is loaded). Two fixes, round 3 (2026-12-05):
# 1. The package's aircraft-config dialog restores a saved /options/attitude-indicator ("standard"), which
#    leaves the G5's canvas frozen on its "G5 sim" splash. MGA's Archers and Arrows have a G5, so keep the
#    option on "Garmin G5".
# 2. A real G5 switches itself on when the avionics bus powers up; the package's G5 waits for its power
#    button. Start it (3 s boot) each time the avionics bus comes up while it is off.
# 3. (2026-12-06) The user's launcher starts the sim paused (--enable-freeze). Paused, the JSBSim electrical
#    system, the G5's own battery loop and its 50 Hz display timer all stand still (sim time), and so did the
#    3 s boot (interpolate runs on sim time), so the G5 stayed dark while the PFD and MFD were already up.
#    Now the boot runs on real time, and while paused the avionics master switch stands in for the frozen bus
#    and this timer runs the G5's battery model and display update itself. "Paused" is read from sim time
#    standing still, because that start leaves /sim/freeze/master false while sim time does not move.
var cosmic_g5_bus = 0;
var cosmic_g5_t0 = -1;
var cosmic_g5_err = [];
var cosmic_g5_nerr = 0;
var cosmic_g5_simt = -1;
var cosmic_g5_tick = func {
    if (!contains(globals, "g5")) return;
    if (getprop("/options/attitude-indicator") != "Garmin G5")
        setprop("/options/attitude-indicator", "Garmin G5");
    var simt = getprop("/sim/time/elapsed-sec") or 0;
    var frozen = (getprop("/sim/freeze/master") or 0) or simt == cosmic_g5_simt;
    cosmic_g5_simt = simt;
    var sw = (getprop("/controls/electrical/switches/battery") or 0)
         and (getprop("/controls/electrical/switches/avionics-master") or 0);
    var on = (getprop("/systems/electrical/outputs/G5") or 0) >= 9 or (frozen and sw);
    if (on and !cosmic_g5_bus and (getprop("/instrumentation/G5/start") or 0) == 0) {
        cosmic_g5_t0 = systime();
        setprop("/cosmic/glass/g5-boot", sprintf("bus %.1f sw %d frozen %d simt %.2f",
            getprop("/systems/electrical/outputs/G5") or 0, sw, frozen, simt));
    }
    cosmic_g5_bus = on;
    if (frozen and g5.last_time != nil)
        call(g5.update_electrical, [], nil, nil, cosmic_g5_err);
    if (cosmic_g5_t0 >= 0) {
        var f = (systime() - cosmic_g5_t0) / 3;
        if (f >= 1) { f = 1; cosmic_g5_t0 = -1; }
        setprop("/instrumentation/G5/start", f);
    }
    if (frozen and g5.G5_only != nil and g5.G5_start != nil)
        call(g5.canvas_G5_base.update, [], nil, nil, cosmic_g5_err);
    if (size(cosmic_g5_err)) {
        if (cosmic_g5_nerr < 3) print("Cosmic glass: G5 paused update failed: " ~ cosmic_g5_err[0]);
        cosmic_g5_nerr += 1;
        setsize(cosmic_g5_err, 0);
    }
};
var cosmic_g5_timer = maketimer(0.1, cosmic_g5_tick);
setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) cosmic_g5_timer.start(); }, 1, 0);

# Transponder (2026-12-09). MGA's G1000 Archers hide the GTX 327 head (it sits behind the G1000 panel), so
# nothing could move the transponder off STANDBY, and Red Griffin ATC, which needs it in ON or ALT, kept
# asking the pilot to check the transponder. Like the GTX 33 in a real G1000, it now goes to GND on the
# ground and to ALT once airborne by itself. The GTX 327 script keeps its own mode and puts the knob back to
# it every frame, so its mode is set here (gtx327.mode), not the knob. Only for G1000 set files
# (/cosmic/glass/mfd), since the Arrow and Seminole keep a GTX 327 the pilot can reach.
var cosmic_xpdr_tick = func {
    if (!getprop("/cosmic/glass/mfd") or !contains(globals, "gtx327")) return;
    var ground = (getprop("/gear/gear[0]/wow") or 0) or (getprop("/gear/gear[1]/wow") or 0)
              or (getprop("/gear/gear[2]/wow") or 0);
    var want = ground ? 3 : 5;
    if (gtx327.mode != want) {
        gtx327.mode = want;
        setprop("/cosmic/glass/xpdr-auto", want == 5 ? "ALT" : "GND");
    }
};
var cosmic_xpdr_timer = maketimer(1, cosmic_xpdr_tick);
setlistener("/sim/signals/fdm-initialized", func(n) { if (n.getBoolValue()) cosmic_xpdr_timer.start(); }, 1, 0);
