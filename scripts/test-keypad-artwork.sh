#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Real macOS path/writer fixtures and synthetic transactions; no iOS cache is accessed.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
  echo "These checks need macOS and Xcode Command Line Tools." >&2
  exit 2
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun --sdk macosx swiftc -parse-as-library \
  Sources/Core/KeypadThemeStore.swift Sources/Core/PasscodeThemeErrorText.swift Tests/KeypadThemeStoreTests.swift \
  -framework ImageIO -framework CoreGraphics -framework UniformTypeIdentifiers -framework CryptoKit \
  -o "$work/keypad-artwork-tests"
"$work/keypad-artwork-tests"
