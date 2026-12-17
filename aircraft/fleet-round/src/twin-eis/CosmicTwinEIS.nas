# Cosmic Industries fgfs-mga (GPL-2.0-or-later), 2026-12-17.
# Twin-engine engine strip for FlightGear's FG1000 MFD (left edge of the MFD, 150 x 687 px, like the stock
# one-engine C182T strip it replaces). Original layout, drawn with the Canvas API; no Garmin artwork is copied.
#
# Each line is one engine value with a scale, the left engine's pointer above it (L) and the right engine's below
# it (R), and both readings in figures: left reading at the left edge, right reading at the right edge. A reading
# turns yellow in a caution band and red in a red band, like the real screen. A value with no data shows dashes.
#
# Load order (glass.nas): EISStyles.nas and EISOptions.nas from fgdata (the FG1000 page base class needs them for
# a page called "EIS"), then the aircraft's CosmicTwinEISConfig-*.nas, this file and CosmicTwinEISPublisher.nas,
# all into the fg1000 namespace. Then fg1000.FG1000.getOrCreateInstance(fg1000.CosmicTwinEIS, svg_path).

var CosmicTwinEISColours = {
  g : [0.0, 0.80, 0.0],
  y : [1.0, 0.85, 0.0],
  r : [1.0, 0.0, 0.0],
  w : [1.0, 1.0, 1.0],
  c : [0.0, 0.85, 1.0],
};

var CosmicTwinEISController =
{
  new : func (page, svg) {
    var obj = {
      parents : [ CosmicTwinEISController ],
      _recipient : nil,
      _page : page,
      transmitter : nil,
      ignored : 0,
    };
    return obj;
  },

  # Takes only the twin publisher's records (two of them, marked Twin). A one-engine record from the stock
  # publisher would put the right engine's pointers on the left engine's numbers, so it is skipped.
  handleEngineData : func (engineData) {
    if (size(engineData) < 2 or engineData[0]["Twin"] == nil or engineData[1]["Twin"] == nil) {
      me.ignored += 1;
      return emesary.Transmitter.ReceiptStatus_OK;
    }
    me._page.updateEngineData(engineData);
    return emesary.Transmitter.ReceiptStatus_OK;
  },

  RegisterWithEmesary : func(transmitter = nil) {
    if (transmitter == nil) transmitter = emesary.GlobalTransmitter;
    if (me._recipient == nil) {
      me._recipient = emesary.Recipient.new("CosmicTwinEISController_" ~ me._page.device.designation);
      var controller = me;
      me._recipient.Receive = func(notification) {
        if (notification.NotificationType == notifications.PFDEventNotification.DefaultType and
            notification.Event_Id == notifications.PFDEventNotification.EngineData and
            notification.EventParameter.Id == "EngineData") {
          return controller.handleEngineData(notification.EventParameter.Value);
        }
        return emesary.Transmitter.ReceiptStatus_NotProcessed;
      };
    }
    if (me.transmitter != nil) return;
    transmitter.Register(me._recipient);
    me.transmitter = transmitter;
  },

  DeRegisterWithEmesary : func(transmitter = nil) {
    if (me.transmitter != nil) me.transmitter.DeRegister(me._recipient);
    me.transmitter = nil;
  },

  ondisplay : func() { me.RegisterWithEmesary(); },
  offdisplay : func() { me.DeRegisterWithEmesary(); },
};

var CosmicTwinEIS =
{
  X0 : 12,  X1 : 138,  # scale ends
  TOP : 56, WIDTH : 150, HEIGHT : 687,
  ROW0 : 96, ROWH : 64,
  FONT : "LiberationFonts/LiberationSans-Regular.ttf",
  FONT_BOLD : "LiberationFonts/LiberationSans-Bold.ttf",

  new : func (mfd, myCanvas, device, svg) {
    var obj = {
      parents : [ CosmicTwinEIS, MFDPage.new(mfd, myCanvas, device, svg, "EIS", "") ],
    };
    obj.setController(fg1000.CosmicTwinEISController.new(obj, svg));
    obj.cfg = fg1000.CosmicTwinEISConfig;
    obj.rows = {};
    obj.updates = 0;
    obj.root = svg.getElementById("EISGroup");
    obj.layer = obj.root.createChild("group", "EISCosmicTwin");
    obj.build();
    return obj;
  },

  colour : func(name) { return CosmicTwinEISColours[name]; },

  text : func(x, y, size, align, str, bold=0) {
    var c = me.colour("w");
    return me.layer.createChild("text")
      .setFont(bold ? me.FONT_BOLD : me.FONT)
      .setFontSize(size, 1.0)
      .setAlignment(align)
      .setColor(c[0], c[1], c[2])
      .setTranslation(x, y)
      .setText(str);
  },

  xFor : func(scale, v) {
    var lo = scale[2];
    var hi = scale[3];
    if (v < lo) v = lo;
    if (v > hi) v = hi;
    return me.X0 + (v - lo) / (hi - lo) * (me.X1 - me.X0);
  },

  # Band colour letter for a value, or "w" when it sits in no band.
  bandOf : func(scale, v) {
    var hit = "w";
    foreach (var b; scale[5]) {
      if (v >= b[0] and v <= b[1]) {
        # a red or yellow band wins over the green band it touches at the boundary
        if (hit == "w" or b[2] == "r" or (b[2] == "y" and hit == "g")) hit = b[2];
      }
    }
    return hit;
  },

  build : func() {
    var bg = me.layer.createChild("path")
      .rect(0, me.TOP, me.WIDTH, me.HEIGHT)
      .setColorFill(0, 0, 0)
      .setColor(1, 1, 1)
      .setStrokeLineWidth(0.5);
    me.text(me.WIDTH / 2, me.TOP + 20, 15, "center-baseline", me.cfg.title, 1);
    me.text(6, me.TOP + 20, 12, "left-baseline", "L");
    me.text(me.WIDTH - 6, me.TOP + 20, 12, "right-baseline", "R");

    var y = me.ROW0;
    foreach (var scale; me.cfg.scales) {
      var row = { scale : scale, y : y };
      me.text(me.WIDTH / 2, y + 12, 11, "center-baseline", scale[1]);
      row.lval = me.text(3, y + 13, 14, "left-baseline", "---", 1);
      row.rval = me.text(me.WIDTH - 3, y + 13, 14, "right-baseline", "---", 1);
      var by = y + 30;
      # white scale line, then the coloured bands over it
      me.layer.createChild("path").rect(me.X0, by, me.X1 - me.X0, 6)
        .setColorFill(0.25, 0.25, 0.25).setColor(1, 1, 1).setStrokeLineWidth(0.5);
      foreach (var b; scale[5]) {
        var c = me.colour(b[2]);
        var xa = me.xFor(scale, b[0]);
        var xb = me.xFor(scale, b[1]);
        me.layer.createChild("path").rect(xa, by, xb - xa, 6)
          .setColorFill(c[0], c[1], c[2]).setColor(c[0], c[1], c[2]).setStrokeLineWidth(0.1);
      }
      # left pointer above (points down), right pointer below (points up)
      row.lptr = me.layer.createChild("group");
      row.lptr.createChild("path").moveTo(-6, -11).lineTo(6, -11).lineTo(0, 0).close()
        .setColorFill(1, 1, 1).setColor(0, 0, 0).setStrokeLineWidth(0.5);
      row.lptr.createChild("text").setFont(me.FONT_BOLD).setFontSize(10, 1.0).setAlignment("center-baseline")
        .setColor(0, 0, 0).setTranslation(0, -3).setText("L");
      row.rptr = me.layer.createChild("group");
      row.rptr.createChild("path").moveTo(-6, 11).lineTo(6, 11).lineTo(0, 0).close()
        .setColorFill(1, 1, 1).setColor(0, 0, 0).setStrokeLineWidth(0.5);
      row.rptr.createChild("text").setFont(me.FONT_BOLD).setFontSize(10, 1.0).setAlignment("center-top")
        .setColor(0, 0, 0).setTranslation(0, 2.5).setText("R");
      row.lptr.setTranslation(me.X0, by - 1).hide();
      row.rptr.setTranslation(me.X0, by + 7).hide();
      me.rows[scale[0]] = row;
      y += me.ROWH;
    }

    me.text(6, y + 16, 12, "left-baseline", me.cfg.volts.label);
    me.volts = me.text(me.WIDTH - 6, y + 16, 14, "right-baseline", "---", 1);
    me.text(me.WIDTH / 2, y + 40, 12, "center-baseline", me.cfg.amps.label);
    me.lamps = me.text(6, y + 40, 14, "left-baseline", "---", 1);
    me.ramps = me.text(me.WIDTH - 6, y + 40, 14, "right-baseline", "---", 1);
  },

  setReading : func(elem, fmt, v, band) {
    if (v == nil) {
      elem.setText("---");
      band = "w";
    } else {
      elem.setText(sprintf(fmt, v));
    }
    var c = me.colour(band);
    elem.setColor(c[0], c[1], c[2]);
  },

  # engineData: [left record, right record] from CosmicTwinEISPublisher.
  updateEngineData : func(engineData) {
    var l = engineData[0];
    var r = engineData[1];
    foreach (var key; keys(me.rows)) {
      var row = me.rows[key];
      var s = row.scale;
      var lv = l[key];
      var rv = r[key];
      me.setReading(row.lval, s[4], lv, lv == nil ? "w" : me.bandOf(s, lv));
      me.setReading(row.rval, s[4], rv, rv == nil ? "w" : me.bandOf(s, rv));
      if (lv == nil) row.lptr.hide(); else row.lptr.setTranslation(me.xFor(s, lv), row.y + 29).show();
      if (rv == nil) row.rptr.hide(); else row.rptr.setTranslation(me.xFor(s, rv), row.y + 37).show();
    }
    me.setReading(me.volts, me.cfg.volts.digits, l["BusVolts"], "w");
    me.setReading(me.lamps, me.cfg.amps.digits, l["AltAmps"], "w");
    me.setReading(me.ramps, me.cfg.amps.digits, r["AltAmps"], "w");
    me.updates += 1;
    setprop("/cosmic/glass/eis-updates", me.updates);
  },

  # The twin publisher sends fuel in the engine records; FuelData from the stock totalizer is not used.
  updateFuelData : func(fuelData) { },

  # Softkey menus. The other MFD pages open this one through pg.mfd.EIS.engineMenu (softkey 0, ENGINE).
  engineMenu : func(device, pg, menuitem) {
    pg.clearMenu();
    pg.resetMenuColors();
    pg.addMenuItem(0, "ENGINE", pg, pg.mfd.EIS.engineMenu);
    pg.addMenuItem(8, "BACK", pg, pg.topMenu);
    device.updateMenus();
  },

  # The Checklist page opens SYSTEM, and some aircraft bind LEAN; the twin strip has one page, so both
  # open the same menu.
  systemMenu : func(device, pg, menuitem) { pg.mfd.EIS.engineMenu(device, pg, menuitem); },
  leanMenu : func(device, pg, menuitem) { pg.mfd.EIS.engineMenu(device, pg, menuitem); },

  offdisplay : func() {
    me._group.setVisible(0);
    for (var i = 0; i < 12; i += 1) {
      var name = sprintf("SoftKey%d", i);
      me.device.svg.getElementById(name ~ "-bg").setColorFill(0.0, 0.0, 0.0);
      me.device.svg.getElementById(name).setColor(1.0, 1.0, 1.0);
    }
    me.getController().offdisplay();
  },

  ondisplay : func() {
    me._group.setVisible(1);
    me.getController().ondisplay();
  },
};
