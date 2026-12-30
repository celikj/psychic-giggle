#!/usr/bin/env bash

set -euo pipefail

ENTITLEMENT="com.apple.developer.family-controls"
SCREEN_TIME_RE="FamilyControls|ManagedSettings|ManagedSettingsUI|DeviceActivity"
APTABASE_KEY_RE='^A-(US|EU)-[A-Za-z0-9]+$'

REQUIRE_SDK_KEYS=no
IPA=""
for arg in "$@"; do
  case "$arg" in
    --require-sdk-keys) REQUIRE_SDK_KEYS=yes ;;
    *) if [ -z "$IPA" ]; then IPA="$arg"; fi ;;
  esac
done
if [ -z "$IPA" ] || [ ! -f "$IPA" ]; then
  echo "usage: $0 [--require-sdk-keys] path/to/App.ipa" >&2
  exit 2
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
unzip -q "$IPA" -d "$WORK"

APP="$(find "$WORK/Payload" -maxdepth 1 -name '*.app' | head -1)"
if [ -z "$APP" ]; then
  echo "No .app found inside $IPA" >&2
  exit 1
fi

failures=0
sdk_failures=0
push_failures=0

check_sdk_keys() {
  local key value
  for key in RevenueCatAPIKey AptabaseAppKey; do
    value="$(/usr/libexec/PlistBuddy -c "Print :$key" "$APP/Info.plist" 2>/dev/null || true)"
    if [ -n "${value//[[:space:]]/}" ]; then
      if [ "$key" = AptabaseAppKey ] && ! [[ "$value" =~ $APTABASE_KEY_RE ]]; then
        echo "  ✗ $key is not of the form A-US-… or A-EU-…: the app would send nothing to Aptabase"
        echo "      Correct the APTABASE_APP_KEY secret, and archive again."
        sdk_failures=$((sdk_failures + 1))
        continue
      fi
      echo "  ✓ $key is set"
      continue
    fi
    if [ "$key" = RevenueCatAPIKey ]; then
      echo "  ✗ $key is empty in the app's Info.plist: this build would show every subscriber as free"
      echo "      Fill the entry when the build is made, and archive again."
      sdk_failures=$((sdk_failures + 1))
    else
      echo "  ! $key is empty in the app's Info.plist: this build sends nothing to Aptabase"
    fi
  done
}

check_bundle() {
  local bundle="$1"
  local name
  name="$(basename "$bundle")"

  local exe
  exe="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$bundle/Info.plist" 2>/dev/null || true)"
  if [ -z "$exe" ] || [ ! -f "$bundle/$exe" ]; then
    echo "  ? $name: no executable found, skipping"
    return
  fi

  local frameworks
  frameworks="$(otool -L "$bundle/$exe" | grep -oE "$SCREEN_TIME_RE" | sort -u | tr '\n' ' ' || true)"

  local ents
  ents="$(codesign -d --entitlements :- --xml "$bundle" 2>/dev/null || true)"
  [ -n "$ents" ] || ents="$(codesign -d --entitlements :- "$bundle" 2>/dev/null | tr -d '\0' || true)"

  local has_entitlement=no
  printf '%s' "$ents" > "$WORK/ents.plist"
  if /usr/libexec/PlistBuddy -c "Print :$ENTITLEMENT" "$WORK/ents.plist" 2>/dev/null | grep -qi true; then
    has_entitlement=yes
  elif printf '%s' "$ents" | grep -A1 "$ENTITLEMENT" | grep -q '<true/>'; then
    has_entitlement=yes
  fi

  if [ -n "${frameworks// /}" ]; then
    if [ "$has_entitlement" = yes ]; then
      echo "  ✓ $name links ${frameworks%% } and is signed with $ENTITLEMENT"
    else
      echo "  ✗ $name links ${frameworks%% } but the SIGNED binary has no $ENTITLEMENT"
      echo "      Enable Family Controls on the App ID for this bundle in Certificates,"
      echo "      Identifiers & Profiles, regenerate the profile, and re-archive."
      failures=$((failures + 1))
    fi
  else
    echo "  · $name links no Screen Time framework$([ "$has_entitlement" = yes ] && echo " (but carries $ENTITLEMENT)")"
  fi
}

echo "Checking signed entitlements in $(basename "$IPA"):"
if [ "$REQUIRE_SDK_KEYS" = yes ]; then
  check_sdk_keys
fi
check_bundle "$APP"
app_exe="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Info.plist" 2>/dev/null || true)"
codesign -d --entitlements :- --xml "$APP" > "$WORK/app-ents.plist" 2>/dev/null || true
if [ -z "$app_exe" ] || [ ! -f "$APP/$app_exe" ]; then
  echo "  ? $(basename "$APP"): no executable found, push entitlement not checked"
elif [ "$(/usr/libexec/PlistBuddy -c 'Print :aps-environment' "$WORK/app-ents.plist" 2>/dev/null || true)" = production ]; then
  echo "  ✓ $(basename "$APP") is signed for production pushes"
else
  echo "  ✗ $(basename "$APP") is not signed with aps-environment = production"
  echo "      Enable Push Notifications on the App ID, regenerate the profile, and re-archive."
  push_failures=1
fi
for appex in "$APP"/PlugIns/*.appex "$APP"/Extensions/*.appex; do
  [ -d "$appex" ] && check_bundle "$appex"
done

if [ "$failures" -gt 0 ]; then
  echo
  echo "$failures binary/binaries would be rejected by App Review for using Screen Time" >&2
  echo "APIs without the Family Controls entitlement. Not uploading." >&2
  exit 1
fi

if [ "$push_failures" -gt 0 ]; then
  echo
  echo "The app lost its push entitlement at signing. Not uploading." >&2
  exit 1
fi

if [ "$sdk_failures" -gt 0 ]; then
  echo
  echo "The archive was built without the SDK keys it needs. Not uploading." >&2
  exit 1
fi

echo
echo "✓ Signed entitlements match the Screen Time frameworks each binary links."
