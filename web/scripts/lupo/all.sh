#!/bin/zsh
# Every picture of Lupo from the model, one Blender after another (about 40 minutes on an M1), then webp for the site and the app.
#   web/scripts/lupo/all.sh <folder for the big layers>
set -e
D=${0:A:h}; O=${1:?folder}; R=1680
go() { mkdir -p $O/$1; blender -b --factory-startup -P $D/render.py -- "{\"out\":\"$O/$1\",\"light\":\"$1\",\"res\":$R,\"spp\":52,$2}" 2>&1 | grep -E "RENDER|Error" ; }
for L in day dusk; do
  go $L '"layers":["head","body","arm","tail"]'
  go $L '"layers":["head","eyes"]'
  go $L '"grin":0.33,"name":0,"layers":["grin"]'
  go $L '"grin":0.66,"name":1,"layers":["grin"]'
  go $L '"grin":1,"name":2,"layers":["grin"]'
  go $L '"pose":"coin","layers":["body"]'
  go $L '"pose":"hide","layers":["cover"]'
  go $L '"layer":"grip","gripres":900'
done
go day '"gear":["scarf","boater","phones","glasses","bow","medal","chef","wreath"]'
python3 $D/pack.py $O/day $O/dusk $R
I=$D/../../../ios/Kopiyka/Resources/Lupo; setopt extendedglob   # the coat turns grey before the clothes are added: they keep their lime
python3 $D/fur.py $D/../../src/landing/lupo/*.webp $D/../../src/landing/lupo/dusk/*.webp $I/lupo-*~*gear*.webp
python3 $D/gear.py $O/day $R
python3 $D/icons.py
