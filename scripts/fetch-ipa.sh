#!/usr/bin/env bash
# Fetches a decrypted TikTok IPA and proves it is one, or explains why not.
#
#   scripts/fetch-ipa.sh <url> <dest.ipa>   fetch, then validate
#   scripts/fetch-ipa.sh --check <file>     validate a file already on disk
#
# Validation is by structure, never mime type: file hosts serve HTML landing
# pages with a 200 and an .ipa name. A file passes when it starts with the
# zip magic and lists Payload/<App>.app/Info.plist. The URL is never printed:
# in CI it is a masked secret.
set -uo pipefail

UA="Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Mobile/15E148 Safari/604.1"

size_of() { wc -c < "$1" | tr -d ' '; }

head_kind() {
  local magic
  magic="$(head -c 4 "$1" | od -An -tx1 | tr -d ' \n')"
  case "$magic" in
    504b0304) echo zip; return ;;
  esac
  if head -c 512 "$1" | grep -qiE '<!doctype|<html|<head'; then echo html; else echo other; fi
}

zip_list() {
  if command -v unzip >/dev/null 2>&1; then
    unzip -Z1 "$1" 2>/dev/null
  else
    python3 -c 'import sys, zipfile; print("\n".join(zipfile.ZipFile(sys.argv[1]).namelist()))' "$1" 2>/dev/null
  fi
}

check_ipa() {
  local f="$1" size kind list
  [ -f "$f" ] || { echo "Not an IPA: no such file: $f" >&2; return 1; }
  size="$(size_of "$f")"
  if [ "$size" -eq 0 ]; then
    echo "Not an IPA: the file is empty (0 bytes). The link probably expired or needs a login." >&2
    return 1
  fi
  kind="$(head_kind "$f")"
  if [ "$kind" = html ]; then
    echo "Not an IPA: the link returned a web page, not the IPA file." >&2
    echo "Use a direct link (one that starts sending the file itself)." >&2
    echo "Google Drive: share as 'anyone with the link', then use https://drive.google.com/uc?export=download&id=FILE_ID" >&2
    echo "Dropbox: the link must end in dl=1, not dl=0." >&2
    return 1
  fi
  if [ "$kind" != zip ]; then
    echo "Not an IPA: the file is not a zip archive (an IPA is a zip with a Payload folder)." >&2
    return 1
  fi
  list="$(zip_list "$f")"
  if [ -z "$list" ]; then
    echo "Not an IPA: the zip directory cannot be read, so the file is truncated or corrupted ($size bytes)." >&2
    return 1
  fi
  if ! printf '%s\n' "$list" | grep -qE '^Payload/[^/]+\.app/Info\.plist$'; then
    echo "Not an IPA: it is a zip, but there is no Payload/<App>.app/Info.plist inside." >&2
    echo "That is some other zip, not a decrypted TikTok IPA." >&2
    return 1
  fi
  if command -v unzip >/dev/null 2>&1; then
    local plist
    plist="$(printf '%s\n' "$list" | grep -E '^Payload/[^/]+\.app/Info\.plist$' | head -1)"
    unzip -p "$f" "$plist" >/dev/null 2>&1 || {
      echo "Not an IPA: $plist does not decompress, so the file is truncated or corrupted ($size bytes)." >&2
      return 1
    }
  fi
  echo "IPA ok: $size bytes, $(printf '%s\n' "$list" | grep -oE '^Payload/[^/]+\.app' | head -1)"
}

normalize_url() {
  local url="$1" id
  case "$url" in
    *drive.google.com/file/d/*)
      id="$(printf '%s' "$url" | sed -E 's#.*drive\.google\.com/file/d/([^/?#]+).*#\1#')"
      [ -n "$id" ] && [ "$id" != "$url" ] && url="https://drive.google.com/uc?export=download&id=$id" ;;
    *drive.google.com/open?id=*|*drive.google.com/uc?id=*)
      id="$(printf '%s' "$url" | sed -E 's#.*[?&]id=([^&#]+).*#\1#')"
      [ -n "$id" ] && [ "$id" != "$url" ] && url="https://drive.google.com/uc?export=download&id=$id" ;;
    *dropbox.com/*dl=0*)
      url="$(printf '%s' "$url" | sed 's/dl=0/dl=1/')" ;;
    *dropbox.com/*)
      case "$url" in
        *dl=1*) ;;
        *\?*) url="$url&dl=1" ;;
        *) url="$url?dl=1" ;;
      esac ;;
    *drive.google.com/uc?export=view*)
      url="$(printf '%s' "$url" | sed 's/export=view/export=download/')" ;;
    *1drv.ms/*|*onedrive.live.com/*)
      case "$url" in
        *download=1*) ;;
        *\?*) url="$url&download=1" ;;
        *) url="$url?download=1" ;;
      esac ;;
  esac
  printf '%s' "$url"
}

fetch() { curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 20 -A "$UA" -o "$2" "$1"; }

main() {
  if [ "${1:-}" = "--check" ]; then
    [ -n "${2:-}" ] || { echo "usage: fetch-ipa.sh --check <file>" >&2; exit 2; }
    check_ipa "$2"
    exit $?
  fi
  local url="${1:-}" dest="${2:-}"
  [ -n "$url" ] && [ -n "$dest" ] || { echo "usage: fetch-ipa.sh <url> <dest.ipa>" >&2; exit 2; }
  url="$(normalize_url "$url")"
  mkdir -p "$(dirname "$dest")"
  if ! fetch "$url" "$dest.part"; then
    rm -f "$dest.part"
    echo "IPA fetch failed: the link did not return a file (HTTP error or network failure)." >&2
    echo "Check the link is direct and has not expired." >&2
    exit 1
  fi
  if [ "$(head_kind "$dest.part")" = html ]; then
    case "$url" in
      *drive.google.com/uc*)
        if fetch "$url&confirm=t" "$dest.part.confirm" && [ "$(head_kind "$dest.part.confirm")" = zip ]; then
          mv "$dest.part.confirm" "$dest.part"
        else
          rm -f "$dest.part.confirm"
        fi ;;
    esac
  fi
  mv "$dest.part" "$dest"
  check_ipa "$dest"
}

main "$@"
