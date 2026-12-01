#!/bin/bash
# Builds the inline calculator check against the ExoCalcCore checkout SwiftPM fetched (or EXOCALC=path).
set -euo pipefail
cd "$(dirname "$0")/../../.."
CORE="${EXOCALC:-.build/checkouts/ExoCalc}/Sources/ExoCalcCore"
xcrun swiftc -O -o /tmp/exokey-calc tools/test/calc/main.swift Sources/ExoKey/SmartCalc.swift "$CORE"/*.swift
/tmp/exokey-calc
