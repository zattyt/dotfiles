#!/bin/bash
# Build all resources as the desktop user before touching system alternatives.
set -euo pipefail
source_theme=$1
out=$2
cd "$(dirname "$0")"
mkdir -p "$out/ares"
cp ares.script ares.plymouth "$out/ares/"
im=convert
if command -v magick >/dev/null; then im=magick; fi
"$im" fracture.webp -resize 640x640 -crop 640x40 +repage "PNG32:$out/ares/band-%d.png"
"$im" -size 8x4 xc:'#343745' "PNG32:$out/ares/track.png"
"$im" -size 8x4 xc:'#ff6257' "PNG32:$out/ares/coral.png"
"$im" -size 80x80 radial-gradient:'#ffae56dc-#ff160000' "PNG32:$out/ares/eye.png"
"$im" -size 400x80 xc:none -gravity center -fill '#f7ead9' -font DejaVu-Serif \
    -pointsize 54 -annotate 0 'A   R   E   S' "PNG32:$out/ares/word.png"
"$im" medallion.webp "PNG32:$out/medallion.png"
# Contain the whole canvas even on a 4:3 VM screen. Leave the center for GDM.
"$im" -size 1920x1200 xc:'#090b12' \( fracture.webp -resize 800x800 \) \
    -gravity east -composite "PNG24:$out/login.png"
for n in {0..15}; do test -s "$out/ares/band-$n.png"; done
/usr/bin/python3 - "$source_theme" "$out" <<'PY'
from pathlib import Path
from subprocess import check_output, run
import sys, xml.etree.ElementTree as ET
source, dest = map(Path,sys.argv[1:])
root = ET.Element('gresources')
group = ET.SubElement(root,'gresource',prefix='/')
target = dest/'gdm.gresource'
css = '/org/gnome/shell/theme/gdm.css'
def entries(path):
    return check_output(['gresource','list',path],text=True).splitlines()
def read(path,key):
    return check_output(['gresource','extract',path,key])
keys = entries(source)
if css not in keys or b'#lockDialogGroup' not in read(source,css):
    sys.exit('Unsupported GDM theme. Expected Ubuntu Yaru with gdm.css.')
for index,key in enumerate(keys):
    item = dest/str(index)
    data = read(source,key)
    if key == css:
        data += b"""
#lockDialogGroup {
  background: #090b12 url("file:///usr/local/share/ares/login.png");
  background-size: contain;
}
.login-dialog .login-dialog-prompt-entry:focus {
  box-shadow: inset 0 0 0 2px #ff9182 !important;
}
"""
    item.write_bytes(data)
    ET.SubElement(group,'file',alias=key[1:]).text=item.name
ET.ElementTree(root).write(dest/'theme.xml')
run(['glib-compile-resources','theme.xml','--target',target],cwd=dest,check=True)
if entries(target)!=keys or b'ares/login.png' not in read(target,css):
    sys.exit('GDM resource verification failed')
PY
