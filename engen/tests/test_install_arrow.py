#!/usr/bin/env python3
"""install-engen-arrow.sh in a throwaway aircraft folder: it adds the loops and the EnGen sound file, keeps
the Arrow's own sound file as it was, and --undo takes everything it added away again."""
import hashlib
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from paths import REPO  # noqa: E402
sys.path.insert(0, os.path.join(REPO, "aircraft", "real-sounds", "src"))
import gen_sounds  # noqa: E402

SCRIPT = os.path.join(REPO, "engen", "fg", "install-engen-arrow.sh")


def md5(p):
    return hashlib.md5(open(p, "rb").read()).hexdigest()


def test_install_and_undo():
    with tempfile.TemporaryDirectory() as ac:
        pa28 = os.path.join(ac, "PA28")
        os.makedirs(pa28)
        own = os.path.join(pa28, "PA28R-201-sound.xml")
        with open(own, "w") as fh:
            fh.write(gen_sounds.sound_xml([(0, "piston")], d="PA28"))
        before = md5(own)
        env = dict(os.environ, FG_AIRCRAFT_DIR=ac)
        r = subprocess.run(["bash", SCRIPT], env=env, capture_output=True, text=True)
        assert r.returncode == 0, r.stderr
        loops = sorted(f for f in os.listdir(os.path.join(pa28, "Sounds", "engen")) if f.endswith(".wav"))
        assert len(loops) == 16, loops
        xml = open(os.path.join(pa28, "PA28R-201-engen-sound.xml")).read()
        assert xml.count("<name>engen-0-") == 16 and "Aircraft/PA28/Sounds/engen/engen-2300.wav" in xml
        assert md5(own) == before, "the Arrow's own sound file was changed"
        r = subprocess.run(["bash", SCRIPT, "--undo"], env=env, capture_output=True, text=True)
        assert r.returncode == 0, r.stderr
        assert not os.path.exists(os.path.join(pa28, "PA28R-201-engen-sound.xml"))
        assert not os.path.exists(os.path.join(pa28, "Sounds", "engen"))
        assert md5(own) == before
        print("install-engen-arrow.sh: 16 loops and the EnGen file added, Arrow's own file untouched, --undo clean")


def test_refuses_without_the_arrow_sound_file():
    with tempfile.TemporaryDirectory() as ac:
        r = subprocess.run(["bash", SCRIPT], env=dict(os.environ, FG_AIRCRAFT_DIR=ac), capture_output=True, text=True)
        assert r.returncode == 1 and "install the real engine sounds first" in r.stderr
        print("install-engen-arrow.sh: refuses when the Arrow's sound file is missing")


if __name__ == "__main__":
    test_install_and_undo()
    test_refuses_without_the_arrow_sound_file()
