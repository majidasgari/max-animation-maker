#!/usr/bin/env bash
set -euo pipefail

DEST="assets/humanizer_data"
BASE_URL="https://github.com/NitroxNova/humanizer_assets/raw/main"
MH2_URL="https://github.com/Makehuman-2/MH2_Asset_Repository_CCO/releases/download/CC0"
GODOT_BIN="${GODOT:-godot4}"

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

COMMUNITY_ZIPS=(
  "Community_Hair_CC0.zip"
  "Community_Clothes_CC0.zip"
  "Community_Footwear_CC0.zip"
  "Community_Accessories_CC0.zip"
)

need_community=false
for cz in "${COMMUNITY_ZIPS[@]}"; do
  if [ ! -f "$DEST/$cz" ]; then
    need_community=true
    break
  fi
done

if [ "$need_community" = true ]; then
  CACHE="$DEST/_mh2_cache"
  mkdir -p "$CACHE"
  MH2_PACKS=(
    "legacy-community_hair_pack1_CC0.zip"
    "hm08-dresses_pk1_CC0.zip"
    "hm08-crude_kit_CC0.zip"
    "hm08-RP_Viking_set_CC0.zip"
    "hm08-Glasses_CC0.zip"
    "hm08-CC0_Footwear_pk.zip"
    "hm08-jewelery_pack_CC0.zip"
    "hm08-bth_football_kit_CC0.zip"
  )
  for mp in "${MH2_PACKS[@]}"; do
    zfile="$CACHE/$mp"
    pdir="$CACHE/${mp%.zip}"
    if [ ! -d "$pdir" ]; then
      echo "Downloading CC0 pack $mp ..."
      curl -fL --retry 3 --connect-timeout 20 -o "$zfile" "$MH2_URL/$mp"
      mkdir -p "$pdir"
      unzip -q -o "$zfile" -d "$pdir"
      rm -f "$zfile"
    fi
  done
  echo "Converting CC0 MakeHuman packs into Godot Humanizer resource packs..."
  "$GODOT_BIN" --headless --path . --script tools/import_cc0_mh_packs.gd
  rm -rf "$CACHE"
else
  echo "Community CC0 packs already built."
fi

echo "Done fetching starter & community CC0 humanizer_assets."
