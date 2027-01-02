"""From a generated checklist XML, write cases for the in-sim driver: for each tied line whose
condition reads only controls (controls/*, sim/model/*), a set of control values that should make it go green."""
import sys, xml.etree.ElementTree as ET

def solve(c, want=True):
    """Return {prop: value} making condition node c evaluate to `want`, or None if unsupported."""
    tag = c.tag
    if tag in ("condition", "and"):
        if not want and tag == "and":
            kids = list(c)
            return solve(kids[0], False) if kids else None
        out = {}
        for k in c:
            r = solve(k, want)
            if r is None: return None
            out.update(r)
        return out
    if tag == "not":
        return solve(list(c)[0], not want)
    if tag == "property":
        return {c.text: 1 if want else 0}
    p = c.findtext("property"); v = float(c.findtext("value"))
    if tag == "equals":
        return {p: v if want else (v + 1)}
    if tag == "less-than":
        if want and 0 < v <= 0.1:
            return {p: 0}  # "< 0.05" is how a tie reads off on a bool switch (0.04 would read true)
        return {p: (v - 0.01 if v > 0.01 else v / 2) if want else v + 0.01}
    if tag == "greater-than":
        if want and v == int(v) + 0.5:
            return {p: int(v) + 1}  # "> 0.5" is how a tie reads an int switch (selector 1 or 2)
        return {p: (min(v + 0.02, 1.0) if v < 1 else v + 1) if want else (v - 0.01 if v > 0.01 else 0)}
    return None

def between_fix(c, out):
    # and of greater-than + less-than on the same prop: midpoint
    gts = {e.findtext("property"): float(e.findtext("value")) for e in c.iter("greater-than")}
    lts = {e.findtext("property"): float(e.findtext("value")) for e in c.iter("less-than")}
    for p in set(gts) & set(lts):
        out[p] = (gts[p] + lts[p]) / 2
    return out

src, dst = sys.argv[1], sys.argv[2]
root = ET.parse(src).getroot()
spec = ET.Element("PropertyList"); n = 0
for cl in root.iter("checklist"):
    title = cl.findtext("title")
    for i, it in enumerate(cl.iter("item")):
        cond = it.find("condition")
        if cond is None: continue
        props = [p.text for p in cond.iter("property")]
        if not all(p.startswith(("controls/", "sim/model/")) for p in props): continue
        good = solve(cond)
        if good is None: continue
        good = between_fix(cond, good)
        case = ET.SubElement(spec, "case")
        ET.SubElement(case, "list").text = title
        ET.SubElement(case, "item").text = it.findtext("name")
        ET.SubElement(case, "value").text = it.findtext("value")
        for p, v in good.items():
            s = ET.SubElement(case, "set"); ET.SubElement(s, "p").text = p; ET.SubElement(s, "v").text = repr(v)
        n += 1
ET.ElementTree(spec).write(dst)
print(f"{n} cases -> {dst}")
