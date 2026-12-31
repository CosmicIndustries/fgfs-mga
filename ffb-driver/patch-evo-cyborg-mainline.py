#!/usr/bin/env python3
"""Make evo-cyborg-v2-mainline from evo-cyborg-v2 for kernels that ship their own
hid_universal_pidff (mainline 6.15 and later, e.g. the 7.4 test kernel).

Only renames the module and the HID driver so the two cannot clash:
  module hid_universal_pidff  -> hid_cyborg_evo_ff
  driver "hid-universal-pidff" -> "hid-cyborg-evo-ff"
It also claims the Evo Force only (06a3:ffb5), so it never grabs another
force-feedback device from the in-tree driver. The force-feedback code is the
same as evo-cyborg-v2.
"""
import re
from pathlib import Path
import shutil, sys

src, dst = Path("evo-cyborg-v2"), Path("evo-cyborg-v2-mainline")
if not (src / "hid-universal-pidff.c").is_file():
    sys.exit("missing evo-cyborg-v2; build it first")
if dst.exists():
    shutil.rmtree(dst)
shutil.copytree(src, dst, ignore=shutil.ignore_patterns("*.o", "*.ko", "*.mod*", ".*.cmd", "modules.order", "Module.symvers"))
kb = dst / "Kbuild"
s = kb.read_text()
for old, new in (("obj-m := hid_universal_pidff.o", "obj-m := hid_cyborg_evo_ff.o"),
                 ("hid_universal_pidff-y :=", "hid_cyborg_evo_ff-y :=")):
    if s.count(old) != 1:
        sys.exit(f"Kbuild: expected one '{old}'")
    s = s.replace(old, new)
kb.write_text(s)
c = dst / "hid-universal-pidff.c"
s = c.read_text()
old = '.name = "hid-universal-pidff",'
if s.count(old) != 1:
    sys.exit("expected one driver name")
s = s.replace(old, '.name = "hid-cyborg-evo-ff",')
table = re.compile(r"(static const struct hid_device_id universal_pidff_devices\[\] = \{\n).*?(\n\t\{\}\n\};)", re.S)
if len(table.findall(s)) != 1:
    sys.exit("expected one device table")
saitek = ("\t{ HID_USB_DEVICE(USB_VENDOR_ID_SAITEK_FFB, USB_DEVICE_ID_SAITEK_CYBORG_EVO_FORCE),\n"
          "\t  .driver_data = HID_PIDFF_QUIRK_PERMISSIVE_CONTROL },")
s = table.sub(lambda m: m.group(1) + saitek + m.group(2), s)
c.write_text(s)
print(f"prepared {dst}")
