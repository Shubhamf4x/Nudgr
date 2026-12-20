#!/bin/sh
set -eu
cd "$(dirname "$0")"
file=Runner/GoogleService-Info.plist
if [ ! -f "$file" ]; then
  echo "Download the Nudgr iOS Firebase configuration to ios/$file first." >&2
  exit 1
fi
get() { /usr/libexec/PlistBuddy -c "Print :$1" "$file"; }
[ "$(get BUNDLE_ID)" = com.nudgr.nudgr ] || exit 1
client=$(get CLIENT_ID)
scheme=$(get REVERSED_CLIENT_ID)
[ -n "$client" ] && [ -n "$scheme" ] || exit 1
printf 'NUDGR_REVERSED_CLIENT_ID=%s\nNUDGR_CLIENT_ID=%s\n' "$scheme" "$client" > Flutter/GoogleSignIn.xcconfig
