"""The studios in MGA Studio's one window, beside Panel Studio: Weather, Model, Hangar, Demo and Sound.

Each studio keeps its pure logic in its own module (tested without Qt) and a small QObject bridge for QML.
They share one place for saved files (store.py) and work offline: whatever came from the network last is
kept in the cache and shown with its age when the network is gone.
"""
