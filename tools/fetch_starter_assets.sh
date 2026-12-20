#!/usr/bin/env bash
set -euo pipefail

DEST="assets/humanizer_data"
BASE_URL="https://github.com/NitroxNova/humanizer_assets/raw/main"
mkdir -p "$DEST"

PACKS=(
  "Skin_Generator.zip"
  "System_BodyParts.zip"
  "System_Clothes.zip"
)

for pack in "${PACKS[@]}"; do
  target="$DEST/$pack"
  if [ -f "$target" ]; then
    echo "Already exists: $target"
  else
    echo "Downloading $pack ..."
    curl -fL --retry 3 --connect-timeout 15 -o "$target" "$BASE_URL/$pack"
  fi
done

echo "Done fetching starter CC0 humanizer_assets."
