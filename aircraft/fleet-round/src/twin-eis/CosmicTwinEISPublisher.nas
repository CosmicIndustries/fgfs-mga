# Cosmic Industries fgfs-mga (GPL-2.0-or-later), 2026-12-17.
# Twin-engine data feed for the FG1000 engine strip (CosmicTwinEIS.nas).
#
# FlightGear's stock GenericEISPublisher sends one engine record. This publisher sends one record per engine,
# read straight from the property paths in fg1000.CosmicTwinEISConfig (set per aircraft), so the left and right
# engines are measured independently. Fuel quantity comes from each wing tank's own level (the real airplane
# has fuel quantity senders), not from a fuel-flow totalizer.
#
# Every record carries Twin = 1 and Engine = 0 or 1, so the twin page can ignore a stray single-engine record.
# A value whose property is missing is sent as nil; the page then shows dashes for it instead of a made-up zero.
# Works with the FG1000 in FlightGear 2020.3 and 2024.1 (it only uses PeriodicPropertyPublisher's
# start/stop and _transmitter, which both versions have).

var CosmicTwinEISPublisher =
{
  new : func (period=0.25) {
    var obj = {
      parents : [
        CosmicTwinEISPublisher,
        PeriodicPropertyPublisher.new(notifications.PFDEventNotification.EngineData, period)
      ],
    };
    obj._cfg = fg1000.CosmicTwinEISConfig;
    obj._nodes = [{}, {}];
    obj._airframe = {};
    for (var e = 0; e < 2; e += 1) {
      foreach (var name; keys(obj._cfg.engine_props)) {
        var offset = 0;
        if (contains(obj._cfg, "index_offset") and contains(obj._cfg.index_offset, name))
          offset = obj._cfg.index_offset[name];
        var path = sprintf(obj._cfg.engine_props[name], e + offset);
        obj._nodes[e][name] = props.globals.getNode(path, 1);
      }
    }
    foreach (var name; keys(obj._cfg.airframe_props)) {
      obj._airframe[name] = props.globals.getNode(obj._cfg.airframe_props[name], 1);
    }
    return obj;
  },

  # A number, or nil when the property holds nothing usable.
  _num : func(node) {
    # num() of a string that is not a number is nil; 0 is a real reading (a stopped engine), so test for nil,
    # not for truth.
    var v = num(node.getValue());
    if (v == nil) return nil;
    return v;
  },

  # One record per engine, as the FG1000 EngineData notification expects (a vector of hashes).
  records : func() {
    var engineData = [];
    for (var e = 0; e < 2; e += 1) {
      var rec = { Twin : 1, Engine : e };
      foreach (var name; keys(me._nodes[e])) {
        var v = me._num(me._nodes[e][name]);
        if (v != nil and contains(me._cfg, "sign") and contains(me._cfg.sign, name)) v = v * me._cfg.sign[name];
        rec[name] = v;
      }
      foreach (var name; keys(me._airframe)) rec[name] = me._num(me._airframe[name]);
      append(engineData, rec);
    }
    return engineData;
  },

  publish : func() {
    var notification = notifications.PFDEventNotification.new(
      "MFD",
      1,
      notifications.PFDEventNotification.EngineData,
      { Id: "EngineData", Value: me.records() } );
    me._transmitter.NotifyAll(notification);
  },
};
