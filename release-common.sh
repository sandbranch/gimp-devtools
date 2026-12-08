# Shared by release.sh (the Linux build, on this machine) and
# ci/pack.sh (the Windows and macOS builds, on GitHub's machines): the
# names of releases, the version of a source folder, and the licence
# files that go into every folder of a package. Plain sh, no GIMP needed.
#
# Copyright 2026 David
# SPDX-License-Identifier: GPL-3.0-or-later

# relname <repo>: the name of the releases. A GIMP 3 port of someone
# else's plug-in says so in its name, and its version goes on from the
# original's last one (BIMP 2.6 -> bimp-gimp3-2.7.0), so that it never
# looks like the original author's own next release. Our own plug-ins
# keep their repository name.
relname () {
    case $1 in
        gimp-bimp) echo bimp-gimp3 ;;
        gimp-lensfun) echo lensfun-gimp3 ;;
        gimp-lqr) echo lqr-gimp3 ;;
        gimp-wavelet-denoise) echo wavelet-denoise-gimp3 ;;
        gimp-wavelet-sharpen) echo wavelet-sharpen-gimp3 ;;
        *) echo "$1" ;;
    esac
}

# reltag <repo> <version>: v<version> for our own plug-ins; for a port,
# <relname>-<version>, since a fork also carries the original's v tags
reltag () {
    if [ "$(relname "$1")" = "$1" ]; then echo "v$2"; else echo "$(relname "$1")-$2"; fi
}

# kind <repo>: meson or python
kind () {
    case $1 in
        gimp-save-for-web|gimp-layerfx|gimp-tileset-export|gimp-uv-tools|gimp-blender-link|inkscape-xcf-export)
            echo python ;;
        *) echo meson ;;
    esac
}

# version <source folder>: x.y.z
version () {
    v=
    [ -f "$1/meson.build" ] &&
        v=$(sed -n "/^project *(/,/)/s/^ *version *: *'\([^']*\)'.*/\1/p" "$1/meson.build" | head -n 1)
    [ -n "$v" ] || [ ! -f "$1/blender/gimp_link/blender_manifest.toml" ] ||
        v=$(sed -n 's/^version = "\(.*\)"$/\1/p' "$1/blender/gimp_link/blender_manifest.toml")
    [ -n "$v" ] || v=0.1.0
    case $v in
        *[!0-9.]*) ;;          # e.g. 3.0.0-dev: as it is (build refuses it)
        *.*.*) ;;
        *.*) v=$v.0 ;;
        *) v=$v.0.0 ;;
    esac
    echo "$v"
}

copy_licences () {
    for f in COPYING COPYING.LESSER LICENSE LICENSE.txt LICENSE.md NOTICE NOTICE.txt NOTICE.md; do
        [ ! -f "$1/$f" ] || cp "$1/$f" "$2/$f"
    done
}

# third_party <source folder> <build folder> <folder>: the licences of
# libraries built into the binaries, and THIRD-PARTY-NOTICES.txt
third_party () {
    tp_src=$1 tp_out=$2
    notes=
    if [ -d "$tp_src/subprojects/lensfun" ]; then
        mkdir -p "$tp_out/third-party/lensfun"
        cp "$tp_src/subprojects/lensfun/docs/lgpl-3.0.txt" "$tp_src/subprojects/lensfun/docs/gpl-3.0.txt" \
           "$tp_src/subprojects/lensfun/docs/cc-by-sa-3.0.txt" "$tp_out/third-party/lensfun/" 2>/dev/null
        notes="$notes
lensfun $(git -C "$tp_src/subprojects/lensfun" describe --tags 2>/dev/null || echo 0.3.4)
  https://github.com/lensfun/lensfun
  The library is linked in statically: LGPL-3.0 (third-party/lensfun/lgpl-3.0.txt,
  which builds on the GPL-3.0 text, gpl-3.0.txt). Its lens database
  (the lensfun-db folders) is under CC BY-SA 3.0 (cc-by-sa-3.0.txt).
"
    fi
    if [ -d "$tp_src/subprojects/liblqr" ]; then
        mkdir -p "$tp_out/third-party/liblqr"
        for f in COPYING COPYING.LESSER AUTHORS; do
            [ ! -f "$tp_src/subprojects/liblqr/$f" ] || cp "$tp_src/subprojects/liblqr/$f" "$tp_out/third-party/liblqr/"
        done
        notes="$notes
liblqr (Liquid Rescale library, commit $(git -C "$tp_src/subprojects/liblqr" rev-parse --short HEAD 2>/dev/null))
  https://github.com/carlobaldassi/liblqr
  Linked in statically, with the two patches in subprojects/packagefiles
  of the source: LGPL-3.0 (third-party/liblqr/COPYING.LESSER, which builds
  on the GPL-3.0 text, COPYING).
"
    fi
    if [ -f "$tp_out/vendor/VERSION" ] && [ -d "$tp_out/vendor/c2pa" ]; then
        notes="$notes
c2pa-python $(cut -d' ' -f1 "$tp_out/vendor/VERSION"), with libc2pa_c.so (the C API of c2pa-rs)
  https://github.com/contentauth/c2pa-python
  From the wheel on PyPI that fetch-deps.py names (checked by SHA-256,
  see vendor/VERSION): MIT OR Apache-2.0, vendor/c2pa/LICENSE-MIT and
  vendor/c2pa/LICENSE-APACHE. libc2pa_c.so links its Rust dependencies
  statically, under their own licences, listed in the SBOM of the
  c2pa-rs release.
  The trust lists in trust/ and their licences: trust/SOURCES.txt.
"
    fi
    [ -z "$notes" ] || printf 'Libraries built into this release\n=================================\n%s' "$notes" > "$tp_out/THIRD-PARTY-NOTICES.txt"
}

