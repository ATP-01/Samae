#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# The fixtures use temporary directories and a fake device service on macOS.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 Tests/Stores/prepare.py "$work/Stores.swift"
xcrun swiftc "$work/Stores.swift" Sources/Core/IconLayout.swift Tests/Stores/main.swift -o "$work/check"
"$work/check"
