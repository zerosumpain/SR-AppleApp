#!/usr/bin/env bash
# Build and test jkai chat's store on Linux, in Docker.
#
#   scripts/chat-store-check.sh [a test class, or Class/testName]
#
# `chat-check.sh` covers the chat's Foundation-only files. The store itself
# (`Chat/ChatStore.swift`, `Chat/JkaiLive.swift`) needs Combine, UIKit and the
# site client, so here those three are stand-ins, in `scripts/chat-store/`,
# and the store is the real one, types checked. `ChatQuestionsTests` drives it
# through whole turns against a pretend site in about half a minute, where a
# Mac takes most of an hour.
#
#   RANDOM_THREADS=500 scripts/chat-store-check.sh
#
# Before and after a change to the store, this makes up that many threads (or
# those numbered `251-500`), with messages, cards, failures, tab switches and
# lost connections in any order, and says how many ended with something on the
# page that the site would not say. 200 of each kind take under three minutes.
# It reports rather than fails: compare it with the version before.
# `CHAT_STORE` is a ChatStore.swift to try in place of the app's:
#
#   git show origin/main:ios/SRAppleApp/Chat/ChatStore.swift > /tmp/before.swift
#   CHAT_STORE=/tmp/before.swift RANDOM_THREADS=500 scripts/chat-store-check.sh
#
# The stand-ins are only as good as what the store asks of them: when it starts
# using something new, add it there. The Macs still have the last word on
# Apple's own frameworks and on every view.
#
# Exits non-zero on any failure.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="${CHAT_CHECK_IMAGE:-swift:6.0-jammy}"
BASE="${CHAT_CHECK_TMP:-${TMPDIR:-/tmp}}"
APP="$ROOT/ios/SRAppleApp"
REAL=(Chat/DeskModels.swift Chat/PanelReducer.swift Chat/TurnStream.swift Chat/ChatLink.swift Chat/Approval.swift Chat/GateAck.swift Chat/GateFrames.swift Site/PresenceStatement.swift Keys/KeyAsk.swift Chat/SpokenText.swift Chat/JkaiEvents.swift Chat/ChatMap.swift Chat/QuickAnswer.swift Research/ResearchModels.swift Chat/ChatModels.swift Chat/ChatStore.swift Chat/JkaiLive.swift)
TESTS=(ChatQuestionsTests.swift TurnStreamTests.swift ApprovalTests.swift)

command -v docker >/dev/null || { echo "chat-store-check: docker is not installed" >&2; exit 2; }
docker image inspect "$IMAGE" >/dev/null 2>&1 || docker pull "$IMAGE" >/dev/null

mkdir -p "$BASE"
WORK="$(mktemp -d "$BASE/chat-store-check.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK"/Sources/{Combine,UIKit,SRAppleApp} "$WORK/Tests/SRAppleAppTests"

for name in "${REAL[@]}"; do cp "$APP/$name" "$WORK/Sources/SRAppleApp/"; done
if [ -n "${CHAT_STORE:-}" ]; then cp "$CHAT_STORE" "$WORK/Sources/SRAppleApp/ChatStore.swift"; fi
cp "$ROOT/scripts/chat-store/Combine.swift" "$WORK/Sources/Combine/"
cp "$ROOT/scripts/chat-store/UIKit.swift" "$WORK/Sources/UIKit/"
cp "$ROOT/scripts/chat-store/StandIns.swift" "$WORK/Sources/SRAppleApp/"

# A few plain types live in files that also hold views. They are cut out by
# their first line, so that they are the app's own and not a copy of them.
cut_from() {
  awk -v start="$2" '
    index($0, start) == 1 { on = 1; found = 1 }
    on { print }
    on && $0 == "}" { on = 0 }
    END { if (!found) { print "chat-store-check: no \"" start "\" any more" > "/dev/stderr"; exit 1 } }
  ' "$APP/$1"
}
{
  echo 'import Foundation'
  for kind in "enum ChatCell" "struct ChartAxis" "struct TableColumn" "enum ChatArtifact" "struct ChatSource"; do
    cut_from Chat/ChatRich.swift "$kind"
  done
  cut_from Alerts/AlertActions.swift "struct GateAnswer"
  cut_from Keys/KeyForm.swift "enum KeyPost"
  cut_from Chat/DeskBlocks.swift "enum DeskRedTeamOutcome"
  cut_from Site/SiteClient.swift "enum SiteError"
} > "$WORK/Sources/SRAppleApp/Cut.swift"

# On Linux, URLSession is a module of its own.
for name in "${TESTS[@]}"; do
  { printf '#if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif\n'; cat "$ROOT/ios/SRAppleAppTests/$name"; } > "$WORK/Tests/SRAppleAppTests/$name"
done

ONLY="${1:-}"
if [ -n "${RANDOM_THREADS:-}" ]; then
  cp "$ROOT"/scripts/chat-store/{MemorySite,RandomThreads}.swift "$WORK/Tests/SRAppleAppTests/"
  ONLY="${1:-RandomThreads}"
fi

cat > "$WORK/Package.swift" <<'SWIFT'
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ChatStoreCheck",
    targets: [
        .target(name: "Combine"),
        .target(name: "UIKit"),
        .target(name: "SRAppleApp", dependencies: ["Combine", "UIKit"], swiftSettings: [.define("DEBUG")]),
        .testTarget(name: "SRAppleAppTests", dependencies: ["SRAppleApp", "Combine"]),
    ],
    swiftLanguageVersions: [.v5]
)
SWIFT

docker run --rm \
  --user "$(id -u):$(id -g)" \
  -e HOME=/tmp/home -e TZ=UTC -e ONLY="$ONLY" -e RANDOM_THREADS="${RANDOM_THREADS:-}" \
  -v "$WORK:/pkg" -w /pkg \
  "$IMAGE" bash -c '
    set -uo pipefail
    mkdir -p "$HOME"
    swift build --build-tests 2>&1 | grep -v "^\[" ; build=${PIPESTATUS[0]}
    if [ "$build" != 0 ]; then echo "chat-store-check: BUILD FAILED"; exit 1; fi
    swift test --skip-build ${ONLY:+--filter "$ONLY"} 2>&1; test=$?
    if [ "$test" != 0 ]; then echo "chat-store-check: TESTS FAILED"; exit 1; fi
    echo "chat-store-check: OK"
  '
