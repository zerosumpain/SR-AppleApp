#!/usr/bin/env bash
# Build and test research's Swift on Linux, in Docker.
#
#   scripts/research-check.sh
#
# Like `captures-check.sh`: every Foundation-only file in Research/ (the wire
# shapes, the citations, the words, the addresses, the links), with Drive's
# graph shape and the line's sentence, compiled as a module NAMED `SRAppleApp`
# and tested with ios/SRAppleAppTests/ResearchTests.swift. The API and stores
# are compiled and driven too, over stand-ins for Combine and the site client
# (`scripts/research-store/`, as `chat-store-check.sh` does), and so is the
# demo, each of whose replies is read back. The screens are
# only parsed: no imports resolved, no types checked. The macOS check has the
# last word on every view.
#
# RESEARCH_FIXTURES=<SR-Main>/src/lib/research/native-fixtures also fails if the
# copies in the tests are not what Main writes now.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="${RESEARCH_CHECK_IMAGE:-swift:6.0-jammy}"
BASE="${RESEARCH_CHECK_TMP:-${TMPDIR:-/tmp}}"
APP="$ROOT/ios/SRAppleApp"
FIXTURES="$ROOT/ios/SRAppleAppTests/Fixtures/Research"

if [ -n "${RESEARCH_FIXTURES:-}" ]; then
  diff -r "$RESEARCH_FIXTURES" "$FIXTURES" || { echo "research-check: the fixtures differ from Main's" >&2; exit 1; }
fi

command -v docker >/dev/null || { echo "research-check: docker is not installed" >&2; exit 2; }
docker image inspect "$IMAGE" >/dev/null 2>&1 || docker pull "$IMAGE" >/dev/null

mkdir -p "$BASE"
WORK="$(mktemp -d "$BASE/research-check.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK"/Sources/{Combine,SRAppleApp} "$WORK/Tests/SRAppleAppTests/Fixtures" "$WORK/parse"

compiled=0
for file in "$APP"/Research/*.swift; do
  imports="$({ grep -E '^[[:space:]]*import[[:space:]]' "$file" || true; } | awk '{print $NF}' | sort -u | tr '\n' ' ' | sed 's/ $//')"
  case "$(basename "$file"):$imports" in
    *:Foundation | Research*Store.swift:"Combine Foundation")
      cp "$file" "$WORK/Sources/SRAppleApp/"
      compiled=$((compiled + 1)) ;;
    *) cp "$file" "$WORK/parse/" ;;
  esac
done
# The logic must stay free of UIKit and SwiftUI, or it silently stops being tested.
for name in ResearchModels ResearchCitations ResearchWords ResearchLine ResearchPaths ResearchLink ResearchRoutes ResearchAPI ResearchStore \
  ResearchMade ResearchMadeStore ResearchNewStore ResearchShareShared; do
  [ -f "$WORK/Sources/SRAppleApp/$name.swift" ] || { echo "research-check: $name.swift must import only Foundation" >&2; exit 1; }
done
cp "$APP/Design/LineModel.swift" "$APP/Drive/DriveThingsLogic.swift" "$WORK/Sources/SRAppleApp/"
# The site's error is the app's own, cut from the file it shares with URLSession.
{ echo 'import Foundation'; awk '/^enum SiteError/{on=1} on{print} on&&$0=="}"{exit}' "$APP/Site/SiteClient.swift"; } > "$WORK/Sources/SRAppleApp/SiteError.swift"
# The demo extends the app's `SRDemoFixtures`: an empty one stands for it.
echo 'enum SRDemoFixtures {}' > "$WORK/Sources/SRAppleApp/DemoStandIn.swift"
cp "$ROOT/scripts/chat-store/Combine.swift" "$WORK/Sources/Combine/"
cp "$ROOT/scripts/research-store/StandIns.swift" "$WORK/Sources/SRAppleApp/"
cp "$ROOT/ios/SRAppleAppTests/ResearchTests.swift" "$ROOT/scripts/research-store/ResearchStoreTests.swift" "$WORK/Tests/SRAppleAppTests/"
cp -r "$FIXTURES" "$WORK/Tests/SRAppleAppTests/Fixtures/"
# What research changed outside its folder, parsed.
cp "$APP"/{ContentView.swift,SRAppleApp.swift} "$APP"/More/{MoreScreen,HubTiles}.swift "$APP"/Alerts/{AlertDetail,AlertModels}.swift \
  "$APP/Access/AppAccess.swift" "$APP"/Site/{DemoFixtures,SiteClient,ReviewDemo}.swift "$APP/Drive/DriveConnectionsScreen.swift" \
  "$APP"/Home/{HomeFacts,HomeLinePage,HomeLayout,HomeBriefingCard}.swift "$APP/Today/TodayScreen.swift" "$APP/Intents/SRAppIntents.swift" \
  "$APP"/Chat/{ChatBubble,ChatModels}.swift "$APP/Access/WhatsNew.swift" "$APP"/Family/{FamilyWidgetShared,FamilyBoardStores}.swift \
  "$ROOT"/ios/SRAppleShare/*.swift "$WORK/parse/"

cat > "$WORK/Package.swift" <<'SWIFT'
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ResearchCheck",
    targets: [
        .target(name: "Combine"),
        .target(name: "SRAppleApp", dependencies: ["Combine"], swiftSettings: [.define("DEBUG")]),
        .testTarget(name: "SRAppleAppTests", dependencies: ["SRAppleApp"], exclude: ["Fixtures"]),
    ],
    swiftLanguageVersions: [.v5]
)
SWIFT

echo "research-check: $compiled source files compiled"
docker run --rm \
  --user "$(id -u):$(id -g)" \
  -e HOME=/tmp/home \
  -v "$WORK:/pkg" -w /pkg \
  "$IMAGE" bash -c '
    set -uo pipefail
    mkdir -p "$HOME"
    status=0
    for f in ./parse/*.swift; do
      out=$(swiftc -parse "$f" 2>&1 | grep -v "warning: libc not found")
      if [ -n "$out" ]; then echo "--- parse: ${f#./parse/}"; echo "$out"; status=1; fi
    done
    [ "$status" = 0 ] && echo "research-check: parse clean" || echo "research-check: PARSE FAILED"
    swift build --build-tests 2>&1 | grep -v "^\[" ; build=${PIPESTATUS[0]}
    if [ "$build" != 0 ]; then echo "research-check: BUILD FAILED"; exit 1; fi
    swift test --skip-build 2>&1; test=$?
    if [ "$test" != 0 ]; then echo "research-check: TESTS FAILED"; exit 1; fi
    [ "$status" = 0 ] || exit 1
    echo "research-check: OK"
  '
