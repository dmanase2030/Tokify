#!/usr/bin/env bash
# Builds the Tokify tweak and injects it into a decrypted TikTok IPA.
#
#   scripts/pipeline.sh <decrypted.ipa> [-o out.ipa]
#   (or: make build / make release)
#
# The IPA is yours to supply: drop a decrypted TikTok .ipa in ipa/ and the
# Makefile finds it, or point Codemagic's IPA_URL at one (group: tokify).
# Optional BUNDLE_ID env is baked in as the app's bundle id; leave it unset
# to keep TikTok's.
#
# Needs: Theos in $THEOS (default ~/theos), an iPhoneOS SDK from the selected
# Xcode or in $THEOS/sdks, gmake, ldid, dpkg-deb (brew) and cyan
# (pip install git+https://github.com/asdfzxcvbn/pyzule-rw).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
THEOS="${THEOS:-$HOME/theos}"
BUNDLE_ID="${BUNDLE_ID:-}"
mkdir -p "$ROOT/out"

IN="" OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) OUT="$2"; shift 2 ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) IN="$1"; shift ;;
  esac
done
[ -n "$IN" ] || { echo "no IPA: put a decrypted TikTok .ipa in ipa/, or pass one (make build IPA=path.ipa)" >&2; exit 1; }
[ -f "$IN" ] || { echo "no such file: $IN" >&2; exit 1; }
"$ROOT/scripts/fetch-ipa.sh" --check "$IN" || exit 1

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing $1 -> $2" >&2; exit 1; }; }
need gmake "brew install make"
need ldid "brew install ldid"
need dpkg-deb "brew install dpkg"
need cyan "pip install git+https://github.com/asdfzxcvbn/pyzule-rw"

APP_DIR="$(unzip -Z1 "$IN" | grep -oE '^Payload/[^/]+\.app/' | sort -u | head -1)"
[ -n "$APP_DIR" ] || { echo "no Payload/*.app in $IN" >&2; exit 1; }
TIKTOK_VERSION="$(unzip -p "$IN" "${APP_DIR}Info.plist" > "$ROOT/out/.info.plist" \
  && plutil -extract CFBundleShortVersionString raw -o - "$ROOT/out/.info.plist" 2>/dev/null || echo unknown)"
rm -f "$ROOT/out/.info.plist"
MOD_VERSION="$(cat "$ROOT/version.txt" 2>/dev/null || true)"
: "${MOD_VERSION:=0.0.0}"
OUT="${OUT:-$ROOT/out/tokify-$MOD_VERSION.ipa}"
echo "==> Tokify $MOD_VERSION on TikTok $TIKTOK_VERSION -> $OUT"

echo "==> building tweak"
export THEOS
if ! xcrun -sdk iphoneos --find clang >/dev/null 2>&1; then
  export TARGET_CC=clang TARGET_CXX=clang++ TARGET_LD=clang++ \
         TARGET_STRIP=strip TARGET_LIPO=lipo TARGET_CODESIGN_ALLOCATE=codesign_allocate TARGET_LIBTOOL=libtool
fi
env -u MAKELEVEL gmake -C "$ROOT/tweak" clean package >/dev/null
TWEAK_DEB="$(ls -t "$ROOT"/tweak/packages/*.deb | head -1)"
echo "    $TWEAK_DEB"

echo "==> injecting"
# -w drops the Watch app if present; -s fakesigns for TrollStore-style installs.
cyan -i "$IN" -o "$OUT" -f "$TWEAK_DEB" ${BUNDLE_ID:+-b "$BUNDLE_ID"} -n "Tokify" -w -s --overwrite

# Beta 19 bundled fonts (OFL): cyan only injects the dylib, so add the
# font files into the app bundle as TokifyFonts/ where TKSettings
# registers them from. The IPA is re-signed by ESign/Feather after
# this, same as the injected dylib already required.
if [ -d "$ROOT/tweak/Fonts" ]; then
  echo "==> adding bundled fonts"
  python3 - "$OUT" "$APP_DIR" "$ROOT/tweak/Fonts" <<'PYEOF'
import base64, glob, os, sys, zipfile
out, app_dir, fonts = sys.argv[1], sys.argv[2], sys.argv[3]
# Fonts are stored base64 (.ttf.b64) in the repo so they survive
# text-only upload paths; decode them into the app bundle here.
with zipfile.ZipFile(out, "a", zipfile.ZIP_DEFLATED) as z:
    existing = set(z.namelist())
    for path in sorted(glob.glob(os.path.join(fonts, "*.ttf.b64"))):
        arc = app_dir + "TokifyFonts/" + os.path.basename(path)[:-4]
        if arc not in existing:
            with open(path, "rb") as f:
                z.writestr(arc, base64.b64decode(f.read()))
PYEOF
fi
echo "==> done: $OUT"
