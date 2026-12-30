#!/bin/sh
# Builds Spotlight Add-ons.app, signs it, installs it into /Applications, and restarts it.
set -e
cd "$(dirname "$0")"

# --no-install builds a reviewable app entirely in this worktree.
# --release does the same, stamped with the time so that the signature outlives the certificate, and packs it into the
# file a release on GitHub has. The updater in the app takes the first .zip of the latest release, and nothing not so signed.
case "${1:-}" in --no-install|--release|"") ;; *) echo "Usage: ./build.sh [--no-install|--release]" >&2; exit 2 ;; esac
./setup-astronomy.sh
app="build/Spotlight Add-ons.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
mkdir -p "$app/Contents/Resources/Astronomy"
cp Resources/Astronomy/engine.py Resources/Astronomy/methods.json Resources/Astronomy/requirements.txt "$app/Contents/Resources/Astronomy/"
cp build/astronomy-data/de440s.bsp "$app/Contents/Resources/Astronomy/"
cp -R build/astronomy-runtime "$app/Contents/Resources/Astronomy/runtime"
# Python runs with -B: bytecode writes must never invalidate the signed app's resource seal.
find "$app/Contents/Resources/Astronomy/runtime" -type d -name __pycache__ -prune -exec rm -rf {} +
cp AppIcon.icns "$app/Contents/Resources/"   # drawn by icon.swift
swiftc -O -wmo -num-threads 8 -o "$app/Contents/MacOS/SpotlightAddons" Sources/*.swift

# A real identity keeps the Accessibility permission across rebuilds; ad hoc loses it every time.
identity=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ { print $2; exit }')
stamp=--timestamp=none
[ "${1:-}" = "--release" ] && stamp=--timestamp
# Sign nested Python executables and extensions before signing the app bundle.
find "$app/Contents/Resources/Astronomy/runtime" -type f \( -name '*.so' -o -name '*.dylib' -o -name 'python3.13' \) -print0 | xargs -0 -n 20 -P 4 codesign --force $stamp --sign "${identity:--}"
codesign --force $stamp --sign "${identity:--}" "$app"
"$app/Contents/MacOS/SpotlightAddons" --astronomy-check '@redshift(500 nm,600 nm)' > build/astronomy-package-check.txt
codesign --verify --deep --strict "$app"
if [ "${1:-}" = "--release" ]; then
    version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
    zip="build/Spotlight-Add-ons-$version.zip"
    rm -f "$zip"
    # What the updater asks of it, asked here first.
    codesign --verify --deep --strict -R='anchor apple generic and identifier "com.arstoienn.spotlight-addons" and certificate leaf[subject.OU] = "QG56YM9F53"' "$app"
    ditto -c -k --keepParent "$app" "$zip"
    rm -rf "$app"
    echo "Packed $zip; release it as v$version"
    exit 0
fi
if [ "${1:-}" = "--no-install" ]; then
    echo "Built $app"
    exit 0
fi

# Spotlight Plus and Spotlight Solve are the names it had before: left running or installed, there would be two cards.
pkill -x SpotlightAddons || true
pkill -x SpotlightPlus || true
pkill -x SpotlightSolve || true
rm -rf "/Applications/Spotlight Add-ons.app" "/Applications/Spotlight Plus.app" "/Applications/Spotlight Solve.app"
cp -R "$app" /Applications/
# Left in build/, the copy would be found by Spotlight too, and listed beside the installed one.
rm -rf "$app"
open "/Applications/Spotlight Add-ons.app"
echo "Installed and started /Applications/Spotlight Add-ons.app (signed with ${identity:-ad hoc})"
