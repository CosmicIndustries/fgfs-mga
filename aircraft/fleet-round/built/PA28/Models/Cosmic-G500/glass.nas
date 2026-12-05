# Cosmic Industries fleet round 3 (2026-12-05): starts the FG1000 on the glass panel bezels of MGA's Arrow and
# Seminole (G500 stand-in: PFD on device 1) and Archer (G1000: PFD on device 1, MFD on device 2).
# Loaded from the aircraft's -set.xml, because FlightGear only runs <nasal> of the top-level model XML, not
# of sub-models. The set file says whether there is an MFD with /cosmic/glass/mfd. The screens are on
# whenever the sim runs (no avionics-bus model). Reports /cosmic/glass/status = "ok" or the error.
var cosmic_glass_err = [];
call(func {
    var nasal_dir = getprop("/sim/fg-root") ~ "/Aircraft/Instruments-3d/FG1000/Nasal/";
    if (!contains(globals, "fg1000") or !contains(globals.fg1000, "FG1000")) {
        io.load_nasal(nasal_dir ~ "FG1000.nas", "fg1000");
    }
    if (!contains(globals.fg1000, "GenericInterfaceController")) {
        io.load_nasal(nasal_dir ~ "Interfaces/GenericInterfaceController.nas", "fg1000");
    }
    var ic = fg1000.GenericInterfaceController.getOrCreateInstance();
    ic.start();
    var sys = fg1000.FG1000.getOrCreateInstance();
    sys.addPFD(1);
    sys.display(1);
    sys.show(1);
    if (getprop("/cosmic/glass/mfd")) {
        sys.addMFD(2);
        sys.display(2);
        sys.show(2);
    }
}, nil, nil, nil, cosmic_glass_err);
if (size(cosmic_glass_err)) {
    setprop("/cosmic/glass/status", "error: " ~ cosmic_glass_err[0]);
    print("Cosmic glass: FG1000 failed: " ~ cosmic_glass_err[0]);
} else {
    setprop("/cosmic/glass/status", "ok");
    print("Cosmic glass: FG1000 PFD", getprop("/cosmic/glass/mfd") ? " and MFD" : "", " running");
}
