#!/usr/bin/env python3
"""mga-menu (2026-12-23, "clean up the menu bar add a back to menu button"): every MGA add-on that adds a menu
lands in a named group, not under Add-ons; mga-menu is a default add-on; Back to menu goes back to the Board
window when the Board started the flight, otherwise to FlightGear's launcher."""
import pathlib, re, unittest

REPO = pathlib.Path(__file__).resolve().parents[3]
SRC = (REPO / "launcher/addons/mga-menu/addon-main.nas").read_text()
GROUPS = re.findall(r'\["([^"]+)",\s*\[([^\]]*)\]\]', SRC)


def group_of(addon_id):
    lid = addon_id.lower()
    for g, keys in GROUPS:
        for k in re.findall(r'"([^"]+)"', keys):
            if lid.endswith(k):
                return g
    for g, keys in GROUPS:
        for k in re.findall(r'"([^"]+)"', keys):
            if k in lid:
                return g
    return "Add-ons"


class MenuContract(unittest.TestCase):
    def test_every_mga_menu_has_a_group(self):
        self.assertEqual([g for g, _ in GROUPS], ["Training", "Avionics", "World", "ATC and radio"])
        for f in sorted((REPO / "launcher/addons").glob("*/addon-menubar-items.xml")):
            ident = re.search(r"<identifier[^>]*>([^<]+)<", (f.parent / "addon-metadata.xml").read_text()).group(1)
            self.assertNotEqual(group_of(ident), "Add-ons", ident)

    def test_third_party_atc_addons_go_to_atc(self):
        for ident in ("org.flightgear.addons.ATCChatter", "org.flightgear.addons.SpokenGCA", "org.flightgear.addons.PAR",
                      "org.flightgear.addons.RedGriffinATC", "org.flightgear.addons.which-runway"):
            self.assertEqual(group_of(ident), "ATC and radio", ident)
        self.assertEqual(group_of("org.flightgear.addons.landing_rate"), "Training")

    def test_default_addon(self):
        m = re.search(r'^ADDONS="([^"]*)"', (REPO / "launcher/src/fgfs-mga").read_text(), re.M)
        self.assertIn("mga-menu", m.group(1).split())
        self.assertIn("mga-menu", (REPO / "install.sh").read_text())

    def test_back_to_menu(self):
        body = SRC[SRC.index("var backToMenu"):SRC.index("var regroup")]
        self.assertIn('if (to != "board") setprop("/sim/restart-launcher-on-exit", 1);', body)
        self.assertIn('fgcommand("exit");', body)
        self.assertIn('"Back to menu (ends this flight)"', SRC)
        self.assertIn("--prop:/sim/mga-menu/back-to=board", (REPO / "launcher/tools/fgfs-mga-board").read_text())

    def test_only_addon_menus_move(self):
        # menus are matched by the labels in each add-on's own menubar file, never by guessing
        self.assertIn('path ~ "/addon-menubar-items.xml"', SRC)
        self.assertIn('fgcommand("gui-redraw")', SRC)

    def test_kept_through_reset(self):
        # FlightGear's reset keeps /sim/menubar (PRESERVE) and adds no add-on menus again: the MGA and group menus
        # are found by their marker and reused, so a reset never makes a second MGA menu (board log 2026-12-31)
        body = SRC[SRC.index("var group_menu"):SRC.index("var regroup")]
        self.assertIn('m.getValue("mga-menu-group") == label', body)
        self.assertIn('m.setValue("mga-menu-group", label);', body)
        self.assertNotIn('bar.addChild("menu")', SRC[SRC.index("var regroup"):])
        self.assertIn('if (!kept) item(mga[0], "Back to menu (ends this flight)"', SRC)


if __name__ == "__main__":
    unittest.main()
