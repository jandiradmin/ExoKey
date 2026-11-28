#!/bin/bash
# Runs test/type_test.ps1 in the Parallels VM: run.sh "<keys as on a US keyboard>" <layout en|ru|uk>
VM=${VM:-"Windows 11"}
cp "$(dirname "$0")/type_test.ps1" ~/Downloads/ExoKeyWin/type_test.ps1
prlctl exec "$VM" --current-user powershell -NoProfile -ExecutionPolicy Bypass -File "Z:\\Downloads\\ExoKeyWin\\type_test.ps1" -keys "$1" -lang "${2:-en}" -delay "${3:-60}" 2>&1 | grep RESULT
