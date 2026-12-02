#!/bin/sh
set -eu
# Executed before Xcode signs the Runner bundle. This is the verified Push
# project, never the separate Google Sign-In plist supplied to the auth tool.
measurement_plist="${SRCROOT}/Runner/GoogleService-Info.plist"
if [ -f "$measurement_plist" ]; then
  /usr/bin/plutil -lint "$measurement_plist" >/dev/null
  /bin/cp "$measurement_plist" "${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/GoogleService-Info.plist"
fi
