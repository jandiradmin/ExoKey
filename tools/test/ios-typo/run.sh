#!/bin/bash
# The iPhone keyboard's automatic correction on 101 sentences and on random slips, on the Mac. OLD=1: only the quick rules.
cd "$(dirname "$0")/../../.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sed 's|^import UIKit|import Foundation|' ios/Keyboard/Suggester.swift > "$T/Suggester.swift"
sed -n '/^enum KeyboardLang/,/^}/p' ios/Keyboard/Layouts.swift | sed '1i\
import Foundation
' > "$T/Lang.swift"
echo "enum LanguagePack { static let folder: URL? = nil }" >> "$T/Lang.swift"
for l in es pt fr; do ln -s "$PWD/data/dict/$l.unverified" "$T/$l.unv"; ln -s "$PWD/data/dict/$l.names" "$T/$l.nam"; done
# the keyboard splits a sentence into words in NGrams; only that function is needed here
{ echo "import Foundation"; echo "enum NGrams {"; sed -n '/static func sentenceWords/,/^    }/p' ios/Keyboard/NGrams.swift; echo "}"; } > "$T/Words.swift"
for l in ru uk en es pt fr; do ln -s "$PWD/data/dict/$l.exd" "$T/"; for x in unv nam ngr; do [ -f "ios/Resources/$l.$x" ] && ln -s "$PWD/ios/Resources/$l.$x" "$T/"; done; done
xcrun swiftc -O -o "$T/t" tools/test/ios-typo/main.swift "$T/Suggester.swift" "$T/Lang.swift" ios/Keyboard/WordSet.swift ios/Keyboard/NGramBase.swift Sources/ExoKey/SpellChoice.swift Sources/ExoKey/Decency.swift "$T/Words.swift" Sources/ExoKey/WordDictionary.swift \
  || exit 1
for l in es pt fr; do "$T/t" tools/test/ios-typo/$l.tsv cases > "$T/$l-cases.txt" & done
for p in cases ru uk en es pt fr; do "$T/t" "${1:-tools/test/typo/cases.tsv}" $p > "$T/$p.txt" & done; wait
cat "$T"/{cases,es-cases,pt-cases,fr-cases,ru,uk,en,es,pt,fr}.txt
