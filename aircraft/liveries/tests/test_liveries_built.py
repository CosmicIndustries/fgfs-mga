"""Static checks on the built MGA liveries (aircraft/liveries/built): run with pytest."""
import os, re
B = os.path.join(os.path.dirname(__file__), "..", "built")

def check(plane):
    d = os.path.join(B, plane, "Models")
    x = open(os.path.join(d, "Liveries", "MGA-N0MGA.xml")).read()
    assert "<name type=\"string\">MGA Aviation N0MGA</name>" in x
    tex = re.search(r"<texture[^>]*>([^<]+)</texture>", x).group(1)
    p = os.path.join(d, tex)
    assert os.path.isfile(p), p
    assert open(p, "rb").read(8) == b"\x89PNG\r\n\x1a\n"

def test_zlin():
    check("Zlin-50lx")

def test_c182s():
    check("c182s")
