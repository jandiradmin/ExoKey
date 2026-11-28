#!/bin/bash
# Builds ExoKey for Windows on the Mac and puts it where the Parallels VM sees it (Z:\Downloads\ExoKeyWin).
# Usage: windows/build.sh [--run]   (RID=win-x64 for Intel/AMD PCs; default win-arm64 for the Parallels VM)
set -e
cd "$(dirname "$0")"
RID=${RID:-win-arm64}
OUT=~/Downloads/ExoKeyWin
VM=${VM:-"Windows 11"}
if [ "$1" = "--run" ]; then prlctl exec "$VM" --current-user cmd /c "taskkill /im ExoKey.exe /f" >/dev/null 2>&1 || true; sleep 1; fi
dotnet publish ExoKey.Win.csproj -c Release -r "$RID" --self-contained true -p:PublishSingleFile=true \
  -p:IncludeNativeLibrariesForSelfExtract=true -o "build/$RID" -nologo -v q
mkdir -p "$OUT"
rsync -a --delete "build/$RID/" "$OUT/"
echo "Built $OUT"
if [ "$1" = "--run" ]; then
  # explorer starts it detached (cmd's start keeps prlctl waiting)
  for i in 1 2 3; do
    prlctl exec "$VM" --current-user explorer.exe "Z:\\Downloads\\ExoKeyWin\\ExoKey.exe" >/dev/null 2>&1 || true
    sleep 3
    prlctl exec "$VM" --current-user cmd /c "tasklist /fi \"imagename eq ExoKey.exe\" | find \"ExoKey\"" >/dev/null 2>&1 && break
  done
  echo "Started in $VM"
fi
