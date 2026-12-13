#!/bin/bash
# Accuracy of CaretEstimate against a real browser (needs tools/.venv with Playwright and Google Chrome).
set -euo pipefail
cd "$(dirname "$0")/../../.."
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
xcrun swiftc -O -o "$T/caret" tools/test/caret/main.swift Sources/ExoKey/CaretEstimate.swift
tools/.venv/bin/python tools/test/caret/measure.py > "$T/cases.json"
"$T/caret" < "$T/cases.json"
