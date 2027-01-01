#!/bin/bash
# Fetch the checksum-verified Crate iOS engine/graphics release and build the
# pinned Henge iOS VM + restore libraries for OrbitVM.
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NATIVE="$ROOT/NativeBackends"
CRATE="$NATIVE/Crate"
CRATE_IOS="$NATIVE/CrateIOSReference"
HENGE="$NATIVE/Henge"
HUSK="$NATIVE/Husk"
OUT="$NATIVE/BuildArtifacts"
PACKAGE="$NATIVE/OrbitVMNativeBackends"
JOBS="${NCPU:-2}"

require() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "ERROR: '$1' is required but was not found in PATH." >&2
        exit 1
    }
}

for tool in git xcodebuild xcrun make cmake meson ninja pkg-config python3 zsh bash perl ditto install_name_tool otool; do
    require "$tool"
done

for dir in "$CRATE" "$CRATE_IOS" "$HENGE" "$HUSK"; do
    [[ -d "$dir/.git" || -f "$dir/.git" ]] || {
        echo "ERROR: Missing submodule $dir. Run: git submodule update --init --recursive" >&2
        exit 1
    }
done

pin_check() {
    local dir="$1" expected="$2" actual
    actual="$(git -C "$dir" rev-parse HEAD)"
    if [[ "$actual" != "$expected" ]]; then
        echo "ERROR: $dir is at $actual; expected pinned revision $expected." >&2
        exit 1
    fi
}

pin_check "$CRATE" "cca0da32f559fbfa5adecc09635279d920f5db5a"
pin_check "$CRATE_IOS" "c20ac9f127190f7041c64cf2221d3a036520bec6"
pin_check "$HENGE" "86c81d05745541f23ee6d1bc8c253d2c689aa5ba"
pin_check "$HUSK" "c693e439ac36cae9ac2883e048a9d7446dd02094"

mkdir -p "$OUT" "$PACKAGE/Artifacts"

echo "==> Fetching Crate's pinned, checksum-verified iOS engine"
(
    cd "$CRATE_IOS"
    bash Scripts/fetch-crate.sh
    bash Scripts/fetch-frameworks.sh
)

echo "==> Staging Crate engine and required networking frameworks"
source="$CRATE_IOS/Frameworks/Crate.xcframework"
[[ -d "$source" ]] || { echo "Missing Crate framework: $source" >&2; exit 1; }
rm -rf "$PACKAGE/Artifacts/Crate.xcframework"
ditto "$source" "$PACKAGE/Artifacts/Crate.xcframework"

echo "==> Staging Crate's 3D GPU stack with unique framework IDs"
GPU_OUT="$OUT/CrateGPU"
mkdir -p "$GPU_OUT"

# These are loaded by Crate at runtime, rather than linked into the OrbitVM
# executable, so their iOS 18 deployment requirement does not prevent OrbitVM
# itself from retaining its older iOS deployment target.
for framework in Slirp GLib; do
    source="$CRATE_IOS/Frameworks/$framework.xcframework/ios-arm64/$framework.framework"
    [[ -d "$source" ]] || { echo "Missing Crate runtime framework: $source" >&2; exit 1; }
    rm -rf "$GPU_OUT/$framework.framework"
    ditto "$source" "$GPU_OUT/$framework.framework"
done

rename_crate_framework() {
    local source="$1" destination="$2" source_binary executable
    [[ -d "$source" ]] || { echo "Missing Crate GPU framework: $source" >&2; exit 1; }
    rm -rf "$GPU_OUT/$destination.framework"
    ditto "$source" "$GPU_OUT/$destination.framework"
    executable="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$GPU_OUT/$destination.framework/Info.plist")"
    source_binary="$GPU_OUT/$destination.framework/$executable"
    [[ -f "$source_binary" ]] || { echo "Missing framework binary: $source_binary" >&2; exit 1; }
    if [[ "$executable" != "$destination" ]]; then
        mv "$source_binary" "$GPU_OUT/$destination.framework/$destination"
        /usr/libexec/PlistBuddy -c "Set :CFBundleExecutable $destination" "$GPU_OUT/$destination.framework/Info.plist"
    fi
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.neonyt747.orbitvm.crate.$destination" "$GPU_OUT/$destination.framework/Info.plist"
    install_name_tool -id "@rpath/$destination.framework/$destination" "$GPU_OUT/$destination.framework/$destination"
}

rename_crate_framework "$CRATE_IOS/Frameworks/GPU/virglrenderer.1.framework" "CrateVirgl"
rename_crate_framework "$CRATE_IOS/Frameworks/GPU/epoxy.framework" "CrateEpoxy"
rename_crate_framework "$CRATE_IOS/Frameworks/GPU/EGL.framework" "CrateEGL"
rename_crate_framework "$CRATE_IOS/Frameworks/GPU/GLESv2.framework" "CrateGLESv2"
rename_crate_framework "$CRATE_IOS/Frameworks/GPU/MoltenVK.framework" "CrateMoltenVK"

# Crate resolves its renderer/EGL entry points using explicit file paths;
# patch each framework's transitive @rpath dependencies to the isolated names.
for binary in "$GPU_OUT"/*.framework/*; do
    [[ -f "$binary" && ! "$binary" == */Info.plist ]] || continue
    for mapping in \
        "@rpath/virglrenderer.1.framework/virglrenderer.1|@rpath/CrateVirgl.framework/CrateVirgl" \
        "@rpath/epoxy.framework/epoxy|@rpath/CrateEpoxy.framework/CrateEpoxy" \
        "@rpath/EGL.framework/EGL|@rpath/CrateEGL.framework/CrateEGL" \
        "@rpath/GLESv2.framework/GLESv2|@rpath/CrateGLESv2.framework/CrateGLESv2" \
        "@rpath/MoltenVK.framework/MoltenVK|@rpath/CrateMoltenVK.framework/CrateMoltenVK"; do
        old_name="${mapping%%|*}"
        new_name="${mapping#*|}"
        if otool -L "$binary" 2>/dev/null | grep -Fq "$old_name"; then
            install_name_tool -change "$old_name" "$new_name" "$binary"
        fi
    done
done
echo "==> Fetching Husk source dependencies for Henge"
(
    cd "$HUSK"
    bash scripts/fetch_sources.sh
)

# The upstream script defaults to every logical CPU. Respect OrbitVM's
# low-memory build setting instead (the pinned submodule is modified only in
# this disposable local checkout, never in the OrbitVM commit).
perl -0pi -e 's/NCPU="\$\(sysctl -n hw\.ncpu\)"/NCPU="\${NCPU:-2}"/' "$HUSK/scripts/build_ios.sh"
export NCPU="$JOBS"
export CARGO_BUILD_JOBS="$JOBS"

echo "==> Building Henge's iOS networking dependencies with $JOBS jobs"
(
    cd "$HUSK"
    bash scripts/build_ios.sh libffi glib libslirp
)

echo "==> Building Henge's iOS restore/install stack with $JOBS jobs"
# The upstream helper hardcodes -j4 for libzip; lower it for an 8 GB Mac.
perl -0pi -e 's/cmake --build "\$DEPS\/libzip" -j4/cmake --build "\$DEPS\/libzip" -j'"$JOBS"'/g' "$HENGE/tools/build_ios_restore.sh"
(
    cd "$HENGE"
    zsh tools/build_ios_restore.sh
)

echo "==> Building Henge's iOS VM engine and Metal renderer"
(
    cd "$HENGE"
    IOS_DEPS="$HUSK/build/ios-arm64/sysroot" make -j"$JOBS" build/ios/libhengevm.a
)

echo "==> Staging Henge libraries and their static dependencies"
HENGE_OUT="$OUT/Henge"
mkdir -p "$HENGE_OUT"
for artifact in "$HENGE/build/ios/libhengevm.a" "$HENGE/build/ios/libhengerestore.a"; do
    [[ -s "$artifact" ]] || { echo "Missing Henge output: $artifact" >&2; exit 1; }
    cp -f "$artifact" "$HENGE_OUT/"
done

SYSROOT="$HUSK/build/ios-arm64/sysroot"
for library in libslirp.a libglib-2.0.a libintl.a libpcre2-8.a; do
    [[ -s "$SYSROOT/lib/$library" ]] || { echo "Missing Henge dependency: $SYSROOT/lib/$library" >&2; exit 1; }
    cp -f "$SYSROOT/lib/$library" "$HENGE_OUT/"
done

rm -rf "$PACKAGE/.build"
echo
echo "Native backend artifacts staged in:"
echo "  $PACKAGE/Artifacts"
echo "  $HENGE_OUT"
echo "  $GPU_OUT"
echo "Next, Xcode builds the OrbitVM app against these pinned engines."
