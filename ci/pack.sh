#!/bin/bash
# Packs a Windows or macOS build of a sandbranch plug-in or filter, on
# GitHub's machines (the workflow of the plug-in's repository calls it;
# the Linux build is release.sh's). Same rules as release.sh: every
# folder gets INSTALL.txt, the licence files and THIRD-PARTY-NOTICES.txt.
#
#   ci/pack.sh <repo> <os> <arch> <source folder> <stage> <out folder>
#
# <os> is windows or macos, <arch> x86_64 or arm64. <stage> holds the
# files as they go below the user's home folder:
#
#   windows: AppData/Roaming/GIMP/3.2/plug-ins/<plug-in>/
#            AppData/Local/gegl-0.4/plug-ins/<folder>/
#   macos:   Library/Application Support/GIMP/3.2/plug-ins/<plug-in>/
#            .local/share/gegl-0.4/plug-ins/<folder>/
#
# (GIMP's plug-in folder, and GLib's user data folder, where GEGL looks
# for operations: %LOCALAPPDATA% on Windows, ~/.local/share on macOS,
# as GIMP itself reports there.)
#
# Writes <out>/<release name>-<version>-<os>-<arch>.zip (Windows) or
# .tar.gz (macOS), to be extracted into the home folder, and prints its
# name. GIMP_VERSION is the GIMP it was built against and checked with.
#
# Copyright 2026 David
# SPDX-License-Identifier: GPL-3.0-or-later

set -eu
here=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
. "$here/release-common.sh"

repo=$1 os=$2 arch=$3 src=$4 stage=$5 out=$6
series=$(echo "${GIMP_VERSION:?}" | cut -d. -f1,2)
ver=$(version "$src")
commit=$(git -C "$src" rev-parse HEAD)
url=https://github.com/sandbranch/$repo
mkdir -p "$out"
out=$(CDPATH='' cd -- "$out" && pwd)

case $os in
    windows)
        gimp_rel=AppData/Roaming/GIMP/$series/plug-ins
        gegl_rel=AppData/Local/gegl-0.4/plug-ins
        asset=$(relname "$repo")-$ver-windows-$arch.zip ;;
    macos)
        gimp_rel="Library/Application Support/GIMP/$series/plug-ins"
        gegl_rel=.local/share/gegl-0.4/plug-ins
        asset=$(relname "$repo")-$ver-macos-$arch.tar.gz ;;
    *) echo "pack.sh: unknown os $os" >&2; exit 2 ;;
esac

# the folders of the package, relative to the home
folders=()
for parent in "$gegl_rel" "$gimp_rel"; do
    [ -d "$stage/$parent" ] || continue
    for d in "$stage/$parent"/*/; do
        [ -d "$d" ] && folders+=("$parent/$(basename "$d")")
    done
done
[ ${#folders[@]} -gt 0 ] || { echo "pack.sh: nothing in $stage" >&2; exit 1; }

user_path () {
    case $os in
        windows)
            case $1 in
                AppData/Roaming/*) p="%APPDATA%/${1#AppData/Roaming/}" ;;
                AppData/Local/*) p="%LOCALAPPDATA%/${1#AppData/Local/}" ;;
            esac
            echo "${p//\//\\}\\" ;;
        macos) echo "~/$1/" ;;
    esac
}

install_txt () {
    echo "$(relname "$repo") $ver"
    echo
    case $os in
    windows)
        [ "$arch" = arm64 ] && what="Windows on ARM (arm64)" || what="Windows (x86_64)"
        echo "For GIMP $series on $what. Source: $url"
        echo "Built from commit $commit (tag $(reltag "$repo" "$ver"))."
        echo
        [ "$arch" = arm64 ] && env=CLANGARM64 || env=CLANG64
        echo "Built on GitHub's Windows machines with MSYS2 $env, the toolchain"
        echo "of GIMP's own Windows installer, against GIMP $GIMP_VERSION, and checked"
        echo "there inside GIMP $GIMP_VERSION as its official installer installs it."
        echo
        echo "Install"
        echo "-------"
        echo
        echo "Close GIMP. Extract the zip into your user folder (C:\\Users\\<you>), so"
        echo "that its AppData folder goes into yours. In PowerShell:"
        echo
        echo "    Expand-Archive $asset -DestinationPath \$HOME -Force"
        echo
        echo "Then start GIMP. That puts these folders in place:"
        echo ;;
    macos)
        [ "$arch" = arm64 ] && what="Apple Silicon (arm64)" || what="Intel (x86_64)"
        echo "For GIMP $series on macOS, $what: the official GIMP.app from"
        echo "gimp.org, in /Applications. Source: $url"
        echo "Built from commit $commit (tag $(reltag "$repo" "$ver"))."
        echo
        echo "Built on GitHub's macOS machines against GIMP.app $GIMP_VERSION itself (its"
        echo "libraries are found in /Applications/GIMP.app), and checked there inside"
        echo "that GIMP.app."
        echo
        echo "Install"
        echo "-------"
        echo
        echo "Quit GIMP. In Terminal, extract the archive into your home folder:"
        echo
        echo "    tar -xzf $asset -C ~"
        echo
        echo "The files are not signed with an Apple developer certificate, so take"
        echo "away the mark macOS puts on downloaded files:"
        echo
        for d in "${folders[@]}"; do echo "    xattr -dr com.apple.quarantine \"\$HOME/$d\""; done
        echo
        echo "Then start GIMP. That puts these folders in place:"
        echo ;;
    esac
    for d in "${folders[@]}"; do echo "    $(user_path "$d")"; done
    echo
    echo "Uninstall by removing those folders."
    echo
    echo "Licence: see the licence files next to this one (COPYING and the"
    echo "others), and THIRD-PARTY-NOTICES.txt where there is one."
}

for d in "${folders[@]}"; do
    # (not into the database of lensfun:correct)
    case $d in */lensfun-db) continue ;; esac
    copy_licences "$src" "$stage/$d"
    third_party "$src" "$stage/$d"
    install_txt | if [ "$os" = windows ]; then sed 's/$/\r/'; else cat; fi > "$stage/$d/INSTALL.txt"
done

rm -f "$out/$asset"
case $os in
    windows) (cd "$stage" && zip -q -r -X "$out/$asset" "${folders[@]}") ;;
    # (no ._ files for the extended attributes of the build machine)
    macos) COPYFILE_DISABLE=1 tar -C "$stage" -czf "$out/$asset" "${folders[@]}" ;;
esac
echo "$asset"
