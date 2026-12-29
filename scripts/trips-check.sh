#!/usr/bin/env bash
# Build and test the trip day's pure Swift on Linux, in Docker.
#
#   scripts/trips-check.sh
#
# As `home-check.sh` does for Home: the Foundation-only files of Trips/ that
# work out a running day (the solver port, progress, keeping up, what is next)
# are compiled as a throwaway module NAMED `SRAppleApp` with their tests, and
# every file under Trips/ and Alerts/ is put through `swiftc -parse`. That
# resolves no imports and checks no types: only the macOS check does.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="${TRIPS_CHECK_IMAGE:-swift:6.0-jammy}"
APP="$ROOT/ios/SRAppleApp"
PURE=(Trips/TripModels.swift Trips/TripDecisionModels.swift Trips/TripReplan.swift Trips/TripClock.swift Trips/TripProgress.swift
      Trips/TripKeepUp.swift Trips/TripOffPlanRules.swift Trips/TripPullForward.swift Trips/TripStages.swift
      Trips/TripNextStep.swift Trips/TripNextIdeas.swift)
TESTS=(TripNextStepTests.swift)

command -v docker >/dev/null || { echo "trips-check: docker is not installed" >&2; exit 2; }
docker image inspect "$IMAGE" >/dev/null 2>&1 || docker pull "$IMAGE" >/dev/null
BASE="${TRIPS_CHECK_TMP:-${TMPDIR:-/tmp}}"
mkdir -p "$BASE"
WORK="$(mktemp -d "$BASE/trips-check.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/Sources/SRAppleApp" "$WORK/Tests/SRAppleAppTests" "$WORK/parse"
for name in "${PURE[@]}"; do cp "$APP/$name" "$WORK/Sources/SRAppleApp/"; done
for name in "${TESTS[@]}"; do cp "$ROOT/ios/SRAppleAppTests/$name" "$WORK/Tests/SRAppleAppTests/"; done
cp "$APP"/Trips/*.swift "$APP"/Alerts/*.swift "$APP/SRAppleApp.swift" "$ROOT"/ios/SRAppleAppTests/{Trip,Alert}*.swift "$WORK/parse/"

cat > "$WORK/Package.swift" <<'SWIFT'
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TripsCheck",
    targets: [
        .target(name: "SRAppleApp", path: "Sources/SRAppleApp"),
        .testTarget(name: "SRAppleAppTests", dependencies: ["SRAppleApp"], path: "Tests/SRAppleAppTests"),
    ],
    swiftLanguageVersions: [.v5]
)
SWIFT

docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp/home -v "$WORK:/pkg" -w /pkg "$IMAGE" bash -c '
  set -uo pipefail
  mkdir -p "$HOME"
  status=0
  for f in ./parse/*.swift; do
    out=$(swiftc -parse "$f" 2>&1 | grep -v "warning: libc not found")
    if [ -n "$out" ]; then echo "--- parse: ${f#./parse/}"; echo "$out"; status=1; fi
  done
  [ "$status" = 0 ] && echo "trips-check: parse clean" || echo "trips-check: PARSE FAILED"
  swift build --build-tests 2>&1 | grep -v "^\[" ; build=${PIPESTATUS[0]}
  if [ "$build" != 0 ]; then echo "trips-check: BUILD FAILED"; exit 1; fi
  swift test --skip-build 2>&1; test=$?
  if [ "$test" != 0 ]; then echo "trips-check: TESTS FAILED"; exit 1; fi
  [ "$status" = 0 ] || exit 1
  echo "trips-check: OK"
'
