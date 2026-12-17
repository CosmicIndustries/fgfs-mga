#!/bin/bash
# air_check.sh: 20 s hands-off from an in-air start (FlightGear already running on telnet 5401, started with
# --in-air --altitude=1000 --vc=60 and the engine running). Prints rotor rpm, altitude, speed and heading every 4 s.
T=$(dirname "$0")/../../../tests/bench-tn.sh; [[ -x "$T" ]] || T=/home/claude/bench/tn.sh
for i in 1 2 3 4 5; do sleep 4; echo "$($T 'get /rotors/main/rpm' 'get /position/altitude-ft' 'get /velocities/airspeed-kt' 'get /orientation/heading-deg' 'get /orientation/roll-deg' | sed 's/ (.*//; s/.*= //' | tr '\n' ' ')"; done
