#!/bin/bash
# panel_fix.sh: reinstall the glass panels after the first panel shots showed the bezels sitting behind the
# panel face (only seen through the old instrument holes) and the standard AI still up on the Archer.
# Bezels move to just in front of the panel face (PA28 face x=-1.7277, hole rims -1.7245, Seneca dashboard x=-1.900), the AI and
# the option-dependent G5 are hidden and an always-on G5 goes in the VOR1 hole, and the FG1000 Nasal now
# reports /cosmic/glass/status. Backs up the current files first, then rebuilds from the pre-panel backups.
set -e
R=~/cosmic-fleet/round3; A=~/.fgfs/Aircraft
B=$R/backups/panel-fix-$(date +%Y%m%d-%H%M%S); mkdir -p $B
tar czf $B/current.tgz -C $A PA28/Models/PA28R-201.xml PA28/PA28R-201-set.xml PA28/Models/PA28-181-MGA.xml \
  PA28/Models/Cosmic-G500 SenecaII/Models/PA44-180.xml SenecaII/Models/Cosmic-G500
echo "backed up to $B"
tar xzf $R/backups/panel-20261205-122543/pa28-cosmic-files.tgz -C $A PA28/Models/PA28R-201.xml
tar xzf $R/backups/seminole-panel-20261205-122540/PA44-180-model.tgz -C $A
python3 $R/g500/arrow_panel.py $A/PA28 $R/g500
python3 $R/g500/seminole_panel.py $A/SenecaII $R/g500
cp $R/g500/PA28-181-MGA.xml $A/PA28/Models/PA28-181-MGA.xml
cp $R/g500/g1000.xml $R/g500/gdu2-scaled.xml $A/PA28/Models/Cosmic-G500/
for f in $A/PA28/Models/PA28R-201.xml $A/PA28/Models/PA28-181-MGA.xml $A/SenecaII/Models/PA44-180.xml \
         $A/PA28/Models/Cosmic-G500/*.xml $A/SenecaII/Models/Cosmic-G500/*.xml; do
  python3 -c "import xml.dom.minidom,sys; xml.dom.minidom.parse(sys.argv[1])" "$f" && echo "xml ok $f"
done
grep -c "x-m>-1.7262" $A/PA28/Models/PA28R-201.xml $A/PA28/Models/PA28-181-MGA.xml
grep -c "x-m>-1.898" $A/SenecaII/Models/PA44-180.xml
grep -c "cosmic/glass/status" $A/PA28/Models/Cosmic-G500/*.xml $A/SenecaII/Models/Cosmic-G500/g500.xml
