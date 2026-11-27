#!/bin/bash
# Download and verify the things we may not redistribute, on your own machine:
#   Google's Googlebook recovery image, Google's Cuttlefish virtual-device image, and the UTM 5 beta.
# Also installs three small Homebrew tools used to read and write the disk image.
. "$(dirname "$0")/lib.sh"
need curl "macOS"; need python3 "Xcode command line tools"; need hdiutil "macOS"
mkdir -p "$WORK" "$DOWNLOADS"

say "Image tools (Homebrew: erofs-utils, e2fsprogs, lz4, pkgconf)"
need brew "https://brew.sh"
for f in erofs-utils e2fsprogs lz4 pkgconf; do
  brew list --formula "$f" >/dev/null 2>&1 || brew install -q "$f"
done
# Homebrew can't pin versions: note when these differ from the tested ones.
for fv in erofs-utils:1.9.4 e2fsprogs:1.47.4 lz4:1.10.0; do
  have="$(brew list --versions "${fv%%:*}" 2>/dev/null | awk '{print $2}' || true)"
  [ "${have%%_*}" = "${fv#*:}" ] || echo "note: ${fv%%:*} is ${have:-missing}; tested with ${fv#*:}"
done

# say "UTM 5.0.7 beta (QEMU, MoltenVK, ANGLE, SPICE)"
# if [ ! -d "$UTM_BETA_APP" ]; then
#   fetch_big "$UTM_DMG_URL" "$DOWNLOADS/UTM-5.0.7.dmg" "$UTM_DMG_SHA256"
#   mnt="$(mktemp -d)"; mounted_here=1
#   if ! hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mnt" "$DOWNLOADS/UTM-5.0.7.dmg" 2>/dev/null; then
#     # Already mounted somewhere (macOS refuses a second attach): use that mount instead.
#     rmdir "$mnt"; mounted_here=0
#     mnt="$(hdiutil info -plist | python3 -c '
# import os,plistlib,sys
# want=os.path.realpath(sys.argv[1])
# for image in plistlib.loads(sys.stdin.buffer.read()).get("images",[]):
#     if os.path.realpath(image.get("image-path",""))==want:
#         for e in image.get("system-entities",[]):
#             if e.get("mount-point"): print(e["mount-point"])
# ' "$DOWNLOADS/UTM-5.0.7.dmg" | head -1)"
#     [ -d "$mnt/UTM.app" ] || die "could not mount $DOWNLOADS/UTM-5.0.7.dmg"
#   fi
#   mkdir -p "$(dirname "$UTM_BETA_APP")"; cp -R "$mnt/UTM.app" "$UTM_BETA_APP"
#   if [ "$mounted_here" = 1 ]; then hdiutil detach -quiet "$mnt"; rmdir "$mnt" 2>/dev/null || true; fi
# fi

say "UTM $UTM_VERSION (build $UTM_BUILD) (QEMU, MoltenVK, ANGLE, SPICE)"
utm_matches_version() {
  local app="$1" plist="$1/Contents/Info.plist" ver build
  [ -f "$plist" ] && [ -d "$app/Contents/Frameworks/qemu-aarch64-softmmu.framework" ] || return 1
  ver="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist" 2>/dev/null || true)"
  build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist" 2>/dev/null || true)"
  [ "$ver" = "$UTM_VERSION" ] && [ "$build" = "$UTM_BUILD" ]
}
if utm_matches_version "$UTM_BETA_APP"; then
  echo "Using existing UTM $UTM_VERSION (build $UTM_BUILD) at $UTM_BETA_APP"
else
  sys_utm=""
  for candidate in "/Applications/UTM.app" "$HOME/Applications/UTM.app"; do
    if utm_matches_version "$candidate"; then
      sys_utm="$candidate"
      break
    fi
  done
  if [ -n "$sys_utm" ]; then
    echo "Found UTM $UTM_VERSION (build $UTM_BUILD) at $sys_utm"
    mkdir -p "$(dirname "$UTM_BETA_APP")"
    if [ "$UTM_BETA_APP" != "$sys_utm" ]; then
      if [ -L "$UTM_BETA_APP" ]; then
        rm -f "$UTM_BETA_APP"
      elif [ -d "$UTM_BETA_APP" ]; then
        rm -rf "$UTM_BETA_APP"
      fi
      ln -s "$sys_utm" "$UTM_BETA_APP"
    fi
  else
    fetch_big "$UTM_DMG_URL" "$DOWNLOADS/UTM-5.0.9-2.dmg" "$UTM_DMG_SHA256"
    mnt="$(mktemp -d)"; mounted_here=1
    if ! hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mnt" "$DOWNLOADS/UTM-5.0.9-2.dmg" 2>/dev/null; then
      # Already mounted somewhere (macOS refuses a second attach): use that mount instead.
      rmdir "$mnt"; mounted_here=0
      mnt="$(hdiutil info -plist | python3 -c '
import os,plistlib,sys
want=os.path.realpath(sys.argv[1])
for image in plistlib.loads(sys.stdin.buffer.read()).get("images",[]):
    if os.path.realpath(image.get("image-path",""))==want:
        for e in image.get("system-entities",[]):
            if e.get("mount-point"): print(e["mount-point"])
' "$DOWNLOADS/UTM-5.0.9-2.dmg" | head -1)"
      [ -d "$mnt/UTM.app" ] || die "could not mount $DOWNLOADS/UTM-5.0.9-2.dmg"
    fi
    if [ "$UTM_BETA_APP" != "/Applications/UTM.app" ] && [ "$UTM_BETA_APP" != "$HOME/Applications/UTM.app" ]; then
      if [ -L "$UTM_BETA_APP" ]; then
        rm -f "$UTM_BETA_APP"
      elif [ -d "$UTM_BETA_APP" ]; then
        rm -rf "$UTM_BETA_APP"
      fi
    fi
    mkdir -p "$(dirname "$UTM_BETA_APP")"; cp -R "$mnt/UTM.app" "$UTM_BETA_APP"
    if [ "$mounted_here" = 1 ]; then hdiutil detach -quiet "$mnt"; rmdir "$mnt" 2>/dev/null || true; fi
  fi
fi

say "Cuttlefish virtual-device image (Android CI build $CUTTLEFISH_BUILD)"
if [ ! -f "$DOWNLOADS/$CUTTLEFISH_ZIP" ]; then
  # The public CI page hands out a short-lived storage URL for the artifact.
  url="$(python3 - <<PY
import json,re,sys,urllib.parse,urllib.request
html=urllib.request.urlopen('https://ci.android.com/builds/submitted/$CUTTLEFISH_BUILD/aosp_cf_arm64_only_phone-userdebug/latest/$CUTTLEFISH_ZIP',timeout=30).read(1<<20).decode()
url=json.loads(re.search(r'var JSVariables = (\{.*?\});',html).group(1))['artifactUrl']
# Only accept a Google host (the download is checksum pinned too).
u=urllib.parse.urlsplit(url); host=(u.hostname or '').lower()
if u.scheme!='https' or not any(host==d or host.endswith('.'+d) for d in ('googleapis.com','googleusercontent.com','google.com','android.com')):
    sys.exit('unexpected Cuttlefish artifact URL: '+url)
print(url)
PY
)"
  fetch_big "$url" "$DOWNLOADS/$CUTTLEFISH_ZIP" "$CUTTLEFISH_SHA256"
fi
if [ ! -f "$WORK/cuttlefish/manifest.json" ] || [ ! -f "$WORK/cuttlefish/bluetooth/android.hardware.bluetooth-service.cuttlefish" ] || [ ! -f "$WORK/cuttlefish/camera/com.google.emulated.camera.provider.hal.v4l2.apex" ]; then
  PATH="$(brew --prefix erofs-utils)/bin:$(brew --prefix e2fsprogs)/sbin:$PATH" \
    python3 "$ROOT/tools/unpack_cuttlefish.py" "$DOWNLOADS/$CUTTLEFISH_ZIP" "$WORK/cuttlefish"
fi

# say "Googlebook recovery image (7.6 GB download, 19 GB unpacked)"
# if [ ! -f "$WORK/googlebook/mica-recovery.raw" ] && [ ! -f "$WORK/googlebook/quartz-recovery.raw" ]; then
#   fetch_big "$GOOGLEBOOK_URL" "$DOWNLOADS/quartz-recovery.zip" "$GOOGLEBOOK_ZIP_SHA256"
#   mkdir -p "$WORK/googlebook"
#   python3 - "$DOWNLOADS/quartz-recovery.zip" "$WORK/googlebook/quartz-recovery.raw" "$GOOGLEBOOK_RAW_SHA256" <<'PY'
# import hashlib,os,sys,zipfile
# src,dst,want=sys.argv[1:4];h=hashlib.sha256()
# with zipfile.ZipFile(src) as z, z.open('android-desktop_signed_recovery_image.bin') as f, open(dst+'.part','wb') as out:
#     while b:=f.read(8<<20): out.write(b);h.update(b)
# if h.hexdigest()!=want: os.unlink(dst+'.part'); sys.exit('extracted image does not match the pinned checksum')
# os.rename(dst+'.part',dst)
# PY
#   ln -sf quartz-recovery.raw "$WORK/googlebook/mica-recovery.raw"
# fi

say "Googlebook recovery image (local: $GOOGLEBOOK_LOCAL_IMAGE)"
[ -f "$GOOGLEBOOK_LOCAL_IMAGE" ] || die "local recovery image not found: $GOOGLEBOOK_LOCAL_IMAGE"
python3 - "$GOOGLEBOOK_LOCAL_IMAGE" <<'PY'
import sys
with open(sys.argv[1], 'rb') as f:
    f.seek(512)
    sig = f.read(8)
if sig != b'EFI PART':
    sys.exit(f'expected uncompressed raw GPT image (EFI PART at offset 512) in {sys.argv[1]}, got {sig!r}')
PY
mkdir -p "$WORK/googlebook"
ln -sfn "$GOOGLEBOOK_LOCAL_IMAGE" "$WORK/googlebook/quartz-recovery.raw"
ln -sfn quartz-recovery.raw "$WORK/googlebook/mica-recovery.raw"
say "Fetch complete"
