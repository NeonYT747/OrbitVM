#!/bin/bash
# Build pinned Crate and Henge iOS engine dependencies for OrbitVM.
# This stages native libraries only. It does not by itself add launch/session
# integration to OrbitVM or produce an IPA.
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NATIVE="$ROOT/NativeBackends"
CRATE="$NATIVE/Crate"
CRATE_IOS="$NATIVE/CrateIOSReference"
HENGE="$NATIVE/Henge"
HUSK="$NATIVE/Husk"
OUT="$NATIVE/BuildArtifacts"
JOBS="${NCPU:-2}"

require() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "ERROR: '$1' is required but was not found in PATH." >&2
        exit 1
    }
}

for tool in git xcodebuild xcrun make cmake meson ninja pkg-config zsh bash rustup cargo; do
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

mkdir -p "$OUT"
export PATH="$HOME/.cargo/bin:$PATH"
export CARGO_BUILD_JOBS="$JOBS"

echo "==> Installing Rust iOS targets needed by Crate"
for target in aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin; do
    rustup target add "$target"
done

echo "==> Building CrateEngine.xcframework"
"$CRATE/tools/xcframework.sh" "$OUT/Crate.xcframework"

echo "==> Building Crate's iOS libslirp and GLib frameworks"
# Uses the pinned upstream Crate iOS build recipe. Its current upstream recipe
# targets iOS 18.0; OrbitVM's final deployment target must be checked before
# these frameworks are linked into the app.
(
    cd "$CRATE_IOS"
    bash Scripts/build-slirp.sh
)
ditto "$CRATE_IOS/Frameworks/Slirp.xcframework" "$OUT/Slirp.xcframework"
ditto "$CRATE_IOS/Frameworks/GLib.xcframework" "$OUT/GLib.xcframework"

echo "==> Fetching Husk sources required by Henge"
(
    cd "$HUSK"
    bash scripts/fetch_sources.sh
)

echo "==> Building Henge's iOS libraries from Husk"
(
    cd "$HUSK"
    NCPU="$JOBS" bash scripts/build_ios.sh libffi glib libslirp
    bash scripts/build_rppairing_ios.sh
)

echo "==> Preparing Henge iOS dependencies"
(
    cd "$HENGE"
    HUSK="$HUSK" zsh ios/scripts/fetch_deps.sh
)

echo "==> Building Henge restore/install stack"
(
    cd "$HENGE"
    zsh tools/build_ios_restore.sh
)

echo "==> Building Henge VM and Metal display libraries"
(
    cd "$HENGE"
    IOS_DEPS="$HUSK/build/ios-arm64/sysroot" \
      make -j"$JOBS" ios-lib build/henge-agent.gz build/tl-samples.dmg
)

mkdir -p "$OUT/Henge/deps/lib"
# Preserve Henge's JIT and networking dependencies beside its static libraries.
ditto "$HENGE/ios/deps/StikJIT.xcframework" "$OUT/Henge/StikJIT.xcframework"
for dependency in libhusk_rppairing.a libslirp.a libglib-2.0.a libintl.a libpcre2-8.a; do
    [[ -s "$HENGE/ios/deps/lib/$dependency" ]] || {
        echo "ERROR: Expected Henge dependency missing: $HENGE/ios/deps/lib/$dependency" >&2
        exit 1
    }
    cp -f "$HENGE/ios/deps/lib/$dependency" "$OUT/Henge/deps/lib/"
done

mkdir -p "$OUT/Henge"
for artifact in \
    "$HENGE/build/ios/libhengevm.a" \
    "$HENGE/build/ios/libhengetl.a" \
    "$HENGE/build/ios/libhengerestore.a" \
    "$HENGE/build/henge-agent.gz" \
    "$HENGE/build/tl-samples.dmg"; do
    [[ -s "$artifact" ]] || {
        echo "ERROR: Expected Henge build output missing: $artifact" >&2
        exit 1
    }
    cp -f "$artifact" "$OUT/Henge/"
done

echo
echo "Native backend libraries were built and staged in:"
echo "$OUT"
echo
echo "NOTE: These are engine artifacts only. OrbitVM still requires runtime"
echo "adapters and Xcode target wiring before Crate/Henge can be launched."
