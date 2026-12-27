#!/bin/bash
# Holt echte Fotos für den Motivtest: aus frei verfügbaren Python-Paketen und die Bilder, die macOS mitbringt. Nichts davon kommt ins Repo.
#   mac/testbilder.sh ordner     Danach: mac/bauen.sh test --motive ordner
set -euo pipefail
z="$1"; mkdir -p "$z"; t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
python3 -m pip download -q --no-deps --only-binary=:all: --disable-pip-version-check scikit-learn scikit-image ultralytics -d "$t"
for w in "$t"/*.whl; do unzip -qo "$w" 2>/dev/null '*.jpg' '*.png' -d "$t/aus" || [ $? = 11 ]; done
nimm() { cp "$t/aus/$1" "$z/$2"; }
nimm sklearn/datasets/images/china.jpg gebaeude_tempel.jpg
nimm sklearn/datasets/images/flower.jpg pflanzen_blume.jpg
nimm skimage/data/astronaut.png person_astronautin.png
nimm skimage/data/chelsea.png tiere_katze.png
nimm skimage/data/coffee.png essen_kaffee.png
nimm skimage/data/motorcycle_left.png fahrzeuge_motorrad.png
nimm skimage/data/page.png dokumente_seite.png
nimm ultralytics/assets/zidane.jpg gruppe_zwei.jpg
nimm ultralytics/assets/bus.jpg gruppe+fahrzeuge_bus.jpg
nimm skimage/data/brick.png nichts_mauer.png
nimm skimage/data/moon.png nichts_mond.png
# Landschaften und reine Farbflächen aus macOS. Auf anderen Rechnern fehlen sie.
q="/System/Library/Desktop Pictures/.thumbnails"
if [ -d "$q" ]; then
  for n in "Big Sur Mountains" "Big Sur Road" "Big Sur Light" "Catalina Light" "Catalina Sunset" "Catalina Shoreline" "Catalina Evening" "Catalina Silhouette"; do cp "$q/$n.heic" "$z/landschaft_${n// /-}.heic"; done
  for n in "Chroma Blue" "Grid Green" "Ventura Graphic" "Monterey Graphic"; do cp "$q/$n.heic" "$z/nichts_${n// /-}.heic"; done
  cp "$q/Black.png" "$z/nichts_schwarz.png"
fi
ls "$z" | wc -l
