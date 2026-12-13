#!/bin/bash
# panel_fix2.sh: start the FG1000 from the set files (glass.nas), since FlightGear ignores <nasal> in sub-models.
set -e
R=~/cosmic-fleet/round3; A=~/.fgfs/Aircraft
B=$R/backups/panel-fix2-$(date +%Y%m%d-%H%M%S); mkdir -p $B
tar czf $B/current.tgz -C $A PA28/PA28R-201-set.xml PA28/PA28-181-MGA-set.xml PA28/Models/Cosmic-G500 \
  SenecaII/PA44-180-set.xml SenecaII/Models/Cosmic-G500
echo "backed up to $B"
python3 $R/g500/arrow_panel.py $A/PA28 $R/g500
python3 $R/g500/seminole_panel.py $A/SenecaII $R/g500
cp $R/g500/PA28-181-MGA-set.xml $A/PA28/PA28-181-MGA-set.xml
cp $R/g500/g1000.xml $R/g500/gdu2-scaled.xml $R/g500/glass.nas \\
   $R/g500/GenericEISPublisher-PA28.nas $A/PA28/Models/Cosmic-G500/
for f in $A/PA28/PA28R-201-set.xml $A/PA28/PA28-181-MGA-set.xml $A/SenecaII/PA44-180-set.xml $A/PA28/Models/Cosmic-G500/*.xml $A/SenecaII/Models/Cosmic-G500/*.xml; do
  python3 -c "import xml.dom.minidom,sys; xml.dom.minidom.parse(sys.argv[1])" "$f" && echo "xml ok $f"
done
ls $A/PA28/Models/Cosmic-G500 $A/SenecaII/Models/Cosmic-G500
