#!/usr/bin/env bash
# Superset Run script — builds and reinstalls onto the ALREADY-BOOTED simulator.
# Like `npm run dev`: it does not open a new simulator, it refreshes the one
# that's currently running. Boot a simulator once (Xcode or Simulator.app),
# then hit the Run button — re-run to pick up changes.
set -euo pipefail

# Run from the workspace worktree when invoked by Superset; fall back to script dir.
cd "${SUPERSET_WORKSPACE_PATH:-$(cd "$(dirname "$0")/.." && pwd)}"

SCHEME="UI Experiments"
BUNDLE_ID="Personal.UI-Experiments"
CONFIG="Debug"

# Find the currently booted simulator UDID.
BOOTED=$(xcrun simctl list devices booted -j | /usr/bin/python3 -c '
import json,sys
d=json.load(sys.stdin)["devices"]
for runtime in d.values():
    for dev in runtime:
        if dev.get("state")=="Booted":
            print(dev["udid"]); raise SystemExit
')

if [ -z "${BOOTED:-}" ]; then
  echo "No booted simulator found. Open one first (Simulator.app or Xcode), then re-run." >&2
  exit 1
fi

echo "▸ Building for booted simulator ($BOOTED)…"
# Per-workspace persistent build dir → incremental rebuilds, no cross-workspace clobber.
DERIVED="$HOME/.cache/ui-experiments-dev/${SUPERSET_WORKSPACE_NAME:-local}"
xcodebuild \
  -scheme "$SCHEME" \
  -configuration "$CONFIG" \
  -destination "id=$BOOTED" \
  -derivedDataPath "$DERIVED" \
  OTHER_LDFLAGS="\$(inherited) -Xlinker -interposable" \
  build | tail -n 20

APP=$(/usr/bin/find "$DERIVED/Build/Products" -maxdepth 2 -name '*.app' -type d | head -1)
if [ -z "$APP" ]; then
  echo "Build produced no .app" >&2
  exit 1
fi

echo "▸ Installing $(basename "$APP")…"
xcrun simctl install "$BOOTED" "$APP"

echo "▸ Relaunching ${BUNDLE_ID}…"
xcrun simctl terminate "$BOOTED" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl launch "$BOOTED" "$BUNDLE_ID"

echo "✓ Done."
