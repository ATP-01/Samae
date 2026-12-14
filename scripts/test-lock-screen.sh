#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Build the passcode theme model and importer on macOS, outside the iOS target.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/Sources/LockScreenChecks"
cp Sources/Core/{LockScreenDesign,KeypadThemeImportSession,PasscodeThemeErrorText}.swift \
   Tests/{LockScreenTests,KeypadImportStateTests}.swift "$work/Sources/LockScreenChecks/"
cp Facet.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved "$work/"
cat > "$work/Package.swift" <<'SWIFT'
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LockScreenChecks",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.21")
    ],
    targets: [
        .executableTarget(name: "LockScreenChecks", dependencies: ["ZIPFoundation"])
    ]
)
SWIFT
swift run --package-path "$work" --disable-automatic-resolution LockScreenChecks
