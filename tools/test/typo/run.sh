#!/bin/bash
# ExoKey must be running with the model loaded
cd "$(dirname "$0")/../../.." && xcrun swiftc -O -o /tmp/exokey-typo tools/test/typo/main.swift Sources/ExoKey/{SpellChoice,SpellIndex,WordDictionary,Log}.swift && /tmp/exokey-typo data/dict tools/test/typo/cases.tsv
