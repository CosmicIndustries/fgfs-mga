# Cosmic Industries fgfs-mga (GPL-2.0-or-later), 2026-12-17.
# Engine strip settings for the Piper PA-44-180 Seminole (two Lycoming O-360-A1H6, 180 hp each).
# Loaded into the fg1000 namespace by glass.nas before CosmicTwinEIS.nas.
#
# Property paths: %d is the engine number (0 = left, 1 = right). They are the ones the Seneca II package's own
# panel gauges read (Models/FuelOilAmps.xml, EGT.xml, FuelFlow.xml), so the screen shows what the steam gauges
# showed. Alternator current: electric.nas bus[0] element[1] (left) and element[2] (right).
#
# Limits are the engine's published operating limits (Lycoming O-360-A series operator's manual): 2700 RPM
# maximum, oil pressure 25 psi minimum at idle, 60-90 psi normal, 100 psi maximum (115 psi only on a cold start),
# oil temperature 245 F maximum, cylinder head temperature 500 F maximum. Fuel: 55 US gal per side, 54 usable
# (PA-44-180 POH). Bands with no published number (manifold pressure, EGT, bus volts) get no colour: the screen shows
# the reading only, it does not invent a limit. Check these against MGA's own Seminole POH before relying on
# them in training.

var CosmicTwinEISConfig = {
  title : "ENGINE",
  engine_props : {
    RPM            : "/engines/engine[%d]/rpm",
    Man            : "/engines/engine[%d]/mp-osi",
    FuelFlowGPH    : "/engines/engine[%d]/fuel-flow-gph",
    OilPressurePSI : "/engines/engine[%d]/oil-pressure-psi",
    OilTemperatureF: "/engines/engine[%d]/oil-temperature-degf",
    CHTDegF        : "/engines/engine[%d]/cht-degf",
    EGTDegF        : "/engines/engine[%d]/egt-degf",
    FuelUSGal      : "/consumables/fuel/tank[%d]/level-gal_us",
    AltAmps        : "/systems/electrical/bus[0]/element[%d]/i",
  },
  # AltAmps is element[1]/[2], not [0]/[1]; this offset is added to the engine number for that path only.
  index_offset : { AltAmps : 1 },
  # The package's electrical model gives a charging alternator's current as a negative number (its own ammeters
  # map -70 A to full scale), so it is turned round here: the screen shows charge as a positive load in amps.
  sign : { AltAmps : -1 },
  airframe_props : {
    BusVolts : "/systems/electrical/bus[0]/u-volts",
  },
  # Scales: [field, label, min, max, digits, bands]. bands: [from, to, colour], colour g(reen) y(ellow) r(ed) w(hite).
  scales : [
    ["RPM",             "RPM",     0, 3000, "%4d",  [[500, 2700, "g"], [2700, 3000, "r"]]],
    ["Man",             "MAN IN", 10,   35, "%4.1f", []],
    ["FuelFlowGPH",     "FFLOW GPH", 0, 20, "%4.1f", []],
    ["OilPressurePSI",  "OIL PSI", 0,  120, "%3d",  [[0, 25, "r"], [25, 60, "y"], [60, 90, "g"], [90, 100, "y"], [100, 120, "r"]]],
    ["OilTemperatureF", "OIL F",  50,  260, "%3d",  [[75, 245, "g"], [245, 260, "r"]]],
    ["CHTDegF",         "CHT F", 100,  520, "%3d",  [[200, 500, "g"], [500, 520, "r"]]],
    ["EGTDegF",         "EGT F", 800, 1700, "%4d",  []],
    ["FuelUSGal",       "FUEL GAL", 0,  55, "%2d",  [[0, 1, "r"], [1, 55, "g"]]],
  ],
  # Digital-only lines under the scales.
  volts : { label : "BUS V", digits : "%4.1f" },
  amps  : { label : "ALT A", digits : "%3d" },
};
