#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GAME_DIR="${REPO_ROOT}/game"
BUILDS_DIR="${REPO_ROOT}/builds"
APP_PATH="${BUILDS_DIR}/GTA_HK.app"
DMG_PATH="${BUILDS_DIR}/GTA_HK_macOS.dmg"

RAW_VER="$(godot --version | head -n 1 | tr -d '\r')"
# Extract e.g. "4.8.stable" from "4.8.stable.official.6b1d9928d"
GODOT_VER="$(echo "${RAW_VER}" | awk -F. '{print $1"."$2"."$3}')"
TAG_VER="$(echo "${RAW_VER}" | awk -F. '{print $1"."$2"-"$3}')"

TEMPLATES_ROOT="${HOME}/Library/Application Support/Godot/export_templates/${GODOT_VER}"
MACOS_TEMPLATE="${TEMPLATES_ROOT}/macos.zip"

echo "[1/6] Checking Godot export templates (${GODOT_VER})..."
if [[ ! -f "${MACOS_TEMPLATE}" ]]; then
  mkdir -p "${TEMPLATES_ROOT}"
  TPZ_URL="https://github.com/godotengine/godot/releases/download/${TAG_VER}/Godot_v${TAG_VER}_export_templates.tpz"
  TMP_TPZ_DIR="$(mktemp -d)"
  trap 'rm -rf "${TMP_TPZ_DIR}"' EXIT
  echo "      Downloading ${TPZ_URL}..."
  curl -fL --retry 3 --progress-bar "${TPZ_URL}" -o "${TMP_TPZ_DIR}/templates.tpz"
  echo "      Extracting macOS export template..."
  unzip -q -o "${TMP_TPZ_DIR}/templates.tpz" "templates/macos.zip" "templates/version.txt" -d "${TMP_TPZ_DIR}/extracted"
  mv -f "${TMP_TPZ_DIR}/extracted/templates/macos.zip" "${MACOS_TEMPLATE}"
  if [[ -f "${TMP_TPZ_DIR}/extracted/templates/version.txt" ]]; then
    mv -f "${TMP_TPZ_DIR}/extracted/templates/version.txt" "${TEMPLATES_ROOT}/version.txt"
  fi
fi

echo "[2/6] Generating game/export_presets.cfg (macOS arm64)..."
cat > "${GAME_DIR}/export_presets.cfg" << 'EOF'
[preset.0]

name="macOS"
platform="macOS"
runnable=true
advanced_options=false
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="*.json,*.icns"
exclude_filter=""
export_path="../builds/GTA_HK.app"
patches=PackedStringArray()
encryption_include_filters=""
encryption_exclude_filters=""
seed=0
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.0.options]

binary_format/architecture="arm64"
custom_template/debug=""
custom_template/release=""
application/bundle_identifier="com.gtahk.game"
application/app_category="Games"
application/short_version="1.0.0"
application/version="1.0.0"
application/copyright="GTA HK Project"
application/icon="res://assets/icon/GTA_HK.icns"
application/icon_interpolation=4
display/high_res=true
codesign/codesign=0
notarization/notarization=0
EOF

echo "[3/6] Importing Godot assets..."
godot --headless --path "${GAME_DIR}" --import --quit

echo "[4/6] Exporting ${APP_PATH}..."
rm -rf "${APP_PATH}" "${DMG_PATH}"
mkdir -p "${BUILDS_DIR}"
godot --headless --path "${GAME_DIR}" --export-release "macOS" "../builds/GTA_HK.app"

if [[ ! -d "${APP_PATH}" ]]; then
  echo "Error: Exported .app bundle not found at ${APP_PATH}" >&2
  exit 1
fi

echo "[5/6] Ad-hoc codesigning ${APP_PATH}..."
codesign --force --deep --sign - "${APP_PATH}"
codesign --verify --deep --strict "${APP_PATH}"

echo "[6/6] Packaging ${DMG_PATH}..."
STAGING_DIR="$(mktemp -d)"
cp -R "${APP_PATH}" "${STAGING_DIR}/GTA_HK.app"
ln -s /Applications "${STAGING_DIR}/Applications"
hdiutil create -volname "GTA HK" -srcfolder "${STAGING_DIR}" -ov -format UDZO "${DMG_PATH}"
rm -rf "${STAGING_DIR}"

ls -lh "${APP_PATH}" "${DMG_PATH}"
echo "Build complete: ${APP_PATH} and ${DMG_PATH}"
