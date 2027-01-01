#!/usr/bin/env python3
"""Gear impact test for the FGAddon PA28 Warrior in standalone JSBSim (fgfs-mga, GPL-2.0-or-later).

  python3 -I gear_impact.py PATCHED_PA28 [STOCK_PA28]

Needs the jsbsim Python package (pip install jsbsim). Flies each case below onto flat ground from just above it
(initial sink and pitch held by a simple pitch hold until contact), with the stock crash-stress.nas listeners and
the warrior-cockpit mga-cockpit.nas gear handling done here at the FDM rate. Prints one line per case and exits 0
only if: no leg breaks below 1.5 x the certified limit descent velocity (and, with STOCK_PA28, those cases end
exactly as the stock aircraft does), every lawn dart breaks the nose gear, and no lawn dart with the stick
forward or the pilot's cruise trim climbs back up more than 10 ft.
"""
import jsbsim, sys, math, json, os, re, tempfile
NAMES=['NOSE','LEFT_MAIN','RIGHT_MAIN','NOSE_1','NOSE_2','BOTTOM_1','BOTTOM_2','TOP_1','TOP_2','ENG','TAIL_1','TAIL_2',
       'WING_TIP_1','WING_TIP_2','STAB_TIP_1','STAB_TIP_2','BODY_1','BODY_2','BODY_3','BODY_4','BODY_5','BODY_6']
def unit(i): return ('gear/unit[%d]'%i) if i<3 else ('contact/unit[%d]'%i)
def run(P, agl=40, kt=90, gamma=-6.0, theta=-4.0, hold=None, elev_after=None, secs=12, throttle=0.0, emulate_nasal=True, quiet=True, trim=0.0):
    missing=[]
    while True:
        AC=tempfile.mkdtemp(prefix='gear-impact-'); os.symlink(P, AC+'/PA28-161-160')
        fdm=jsbsim.FGFDMExec(AC, None); fdm.set_debug_level(0)
        fdm.set_aircraft_path(AC); fdm.set_engine_path(P+'/Engines'); fdm.set_systems_path(P+'/Systems')
        fdm.load_model('PA28-161-160')
        for m in missing: fdm[m]=0
        try:
            fdm['ic/h-agl-ft']=10; fdm.run_ic(); break
        except Exception as ex:
            import re; m=re.search(r'property (\S+) does not exist', str(ex))
            if not m or m.group(1) in missing: raise
            missing.append(m.group(1))
    fdm['ic/terrain-elevation-ft']=0; fdm['ic/h-agl-ft']=agl; fdm['ic/vc-kts']=kt
    fdm['ic/psi-true-deg']=0; fdm['ic/gamma-deg']=gamma; fdm['ic/alpha-deg']=theta-gamma
    fdm['/controls/engines/engine[0]/magnetos-switch']=3; fdm['/controls/engines/engine[0]/mixture']=1
    fdm['/controls/flight/elevator-trim']=trim; fdm['/controls/engines/engine[0]/throttle']=throttle; fdm['fcs/throttle-cmd-norm[0]']=throttle
    fdm.run_ic(); fdm['propulsion/set-running']=0
    dt=fdm.get_delta_t(); t=0; first=None; log=[]; maxup=0; airborne_after=0.0; peak_agl_after=None
    nose_dmg_t=None; maxcv={}; broken_t={}; ever=[False]*22; maxload={}
    e=0.0
    while t<secs:
        wow=[fdm[unit(i)+'/WOW']>0 for i in range(22)]
        anyw=any(wow)
        if anyw and first is None: first=t; vs_at=fdm['velocities/v-down-fps']; pitch_at=fdm['attitude/theta-deg']; kt_at=fdm['velocities/vc-kts']
        if first is None and hold is not None:   # pilot holds a pitch until contact
            err=hold-fdm['attitude/theta-deg']; e=max(-1,min(1,-0.15*err+0.05*fdm['velocities/q-rad_sec']*57.3))
            fdm['/controls/flight/elevator']=e
        elif first is not None and elev_after is not None:
            fdm['/controls/flight/elevator']=elev_after
        if emulate_nasal:
            for i in (3,4,9):
                if wow[i] and not ever[i]:
                    fdm['/fdm/jsbsim/crash-stress/nose-damaged']=1; fdm['contact/unit[9]/pos-norm']=0; fdm['gear/unit[0]/pos-norm']=0
                    if nose_dmg_t is None: nose_dmg_t=t
            for i,(flag,cs,g) in {10:('htail',(14,15),None),11:('vtail',(11,),None),12:('lwing',(12,),1),13:('rwing',(13,),2),
                                  14:('htail',(14,15),None),15:('htail',(14,15),None)}.items():
                if wow[i] and not ever[i]:
                    fdm['/fdm/jsbsim/crash-stress/%s-damaged'%flag]=1
                    for c in cs: fdm['contact/unit[%d]/pos-norm'%c]=0
                    if g is not None: fdm['gear/unit[%d]/pos-norm'%g]=0
            # fgfs-mga mga-cockpit.nas: a broken leg is taken away, as the stock nose-gear damage does
            for g,flag in ((0,'nose'),(1,'left'),(2,'right')):
                try: b=fdm['crash-stress/mga-%s-gear-broken'%flag]
                except KeyError: b=0
                if b>0 and fdm['gear/unit[%d]/pos-norm'%g]>0:
                    fdm['gear/unit[%d]/pos-norm'%g]=0; broken_t.setdefault(flag, round(t,2))
                    if g==0: fdm['/fdm/jsbsim/crash-stress/nose-damaged']=1; fdm['contact/unit[9]/pos-norm']=0
        for i in range(22): ever[i]=ever[i] or wow[i]
        fdm.run(); t+=dt
        for i in range(3):
            c=fdm['gear/unit[%d]/compression-ft'%i]; maxload[i]=max(maxload.get(i,0),c)
            if fdm['gear/unit[%d]/pos-norm'%i]>0: maxcv[i]=max(maxcv.get(i,0),fdm['gear/unit[%d]/compression-velocity-fps'%i])
        agl=fdm['position/h-agl-ft']
        if first is not None:
            up=-fdm['velocities/v-down-fps']; maxup=max(maxup,up)
            if not any(fdm[unit(i)+'/WOW']>0 for i in range(22)) and t-first>0.05: airborne_after+=dt
            peak_agl_after=agl if peak_agl_after is None else max(peak_agl_after,agl)
        if int(t/dt)%12==0: log.append((round(t,2),round(agl,2),round(fdm['velocities/v-down-fps'],1),round(fdm['attitude/theta-deg'],1),
                              round(fdm['velocities/vc-kts'],1),[round(fdm['gear/unit[%d]/compression-ft'%i],2) for i in range(3)],
                              ''.join('1' if fdm[unit(i)+'/WOW']>0 else '.' for i in range(22))))
    res=dict(first=first, vs_at_fps=None if first is None else round(vs_at,1), pitch_at=None if first is None else round(pitch_at,1),
             kt_at=None if first is None else round(kt_at,1),
             max_up_fps=round(maxup,1), airborne_after_s=round(airborne_after,2), end_kt=round(fdm['velocities/vc-kts'],1),
             end_pitch=round(fdm['attitude/theta-deg'],1), end_agl=round(fdm['position/h-agl-ft'],2),
             max_comp_ft={k:round(v,2) for k,v in maxload.items()}, nose_dmg_t=nose_dmg_t,
             broken=broken_t, max_cv={k:round(v,1) for k,v in maxcv.items()}, touched=[NAMES[i] for i in range(22) if ever[i]], crashed=fdm['simulation/terminate'] if True else 0,
             damage={k:fdm['/fdm/jsbsim/crash-stress/%s-damaged'%k] for k in ('nose','lwing','rwing','htail','vtail')})
    if not quiet:
        for l in log: print(l)
    return res

CASES = [  # name, kt, initial sink fpm, pitch deg, elevator after contact (None: keep the hold), elevator trim, dart
    ("normal mains first", 62, 250, 4, None, 0, False),
    ("firm mains first", 65, 800, 1, None, 0, False),
    ("firmer mains first", 65, 950, 1, None, 0, False),
    ("hard mains first", 65, 1150, 1, None, 0, False),
    ("flat nose and mains", 70, 650, 0, None, 0, False),
    ("nose-first pitch -3", 75, 650, -3, 0.3, 0, False),
    ("nose-first pitch -3 harder", 75, 900, -3, 0.3, 0, False),
    ("lawn dart pitch -7, stick forward", 91, 1300, -7, 1, 0, True),
    ("lawn dart pitch -5, stick forward", 85, 1000, -5, 1, 0, True),
    ("lawn dart pitch -7, hands off, cruise trim", 91, 1300, -7, 0, 0.18, True),
]


def fly(P, kt, fpm, pitch, ea, trim):
    g = -math.degrees(math.asin(fpm / 60 / (kt * 1.6878)))
    return run(P, agl=3.7 + fpm / 60 * 0.32, kt=kt, gamma=g, theta=pitch, hold=pitch, elev_after=ea, secs=8, trim=trim)


def main(argv):
    if len(argv) < 2:
        print(__doc__); return 64
    new, stock = argv[1], (argv[2] if len(argv) > 2 else None)
    bad = 0
    for name, kt, fpm, pitch, ea, trim, dart in CASES:
        r = fly(new, kt, fpm, pitch, ea, trim)
        cv = r["max_cv"]; lim = 1.5 * 4.4 * (2325 / 170) ** 0.25
        rise = r["end_agl"] - 3.5
        if dart:
            ok = "nose" in r["broken"] and rise < 10
        else:
            over = any(cv.get(i, 0) > lim for i in range(3))
            ok = over or not r["broken"]
            if ok and stock and not over:
                s = fly(stock, kt, fpm, pitch, ea, trim)
                ok = (s["end_kt"], s["end_agl"], s["max_up_fps"]) == (r["end_kt"], r["end_agl"], r["max_up_fps"])
        bad += not ok
        print("%s %-44s sink %4.1f ft/s  legs %-15s broken %-16s end %5.1f kt %6.1f ft" % (
            "PASS" if ok else "FAIL", name, r["vs_at_fps"] or 0, "/".join("%.1f" % cv.get(i, 0) for i in range(3)),
            ",".join(r["broken"]) or "none", r["end_kt"], r["end_agl"]), flush=True)
    print("DONE fail=%d" % bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
