# OrbitVM native backend sources

This directory pins the upstream source trees used by OrbitVM's native backend work.

| Component | Pinned upstream | Purpose |
| --- | --- | --- |
| Crate engine | `oneamendez/crate` at `cca0da32f559fbfa5adecc09635279d920f5db5a` | ARM64 Linux engine and C API |
| Crate iOS reference | `oneamendez/crate-ios` at `c20ac9f127190f7041c64cf2221d3a036520bec6` | iOS JIT region, display, networking and framework build references; its app/UI is not embedded |
| Henge | `Leviidev/Henge` at `86c81d05745541f23ee6d1bc8c253d2c689aa5ba` | ARM64 macOS engine, restore/install stack, Metal renderer and VM API |
| Husk | `Leviidev/Husk` at `c693e439ac36cae9ac2883e048a9d7446dd02094` | Henge's iOS networking and JIT-helper dependencies |

Run `git submodule update --init --recursive` after cloning OrbitVM.

## Build artifacts

`scripts/build_native_backends.sh` builds the upstream native libraries into
`NativeBackends/BuildArtifacts/`. Those artifacts are not committed.

**This is the source/build foundation, not a claim that the backends are already
launchable from OrbitVM.** The app still needs its OrbitVM-owned configuration,
storage, session/display, input, and lifecycle adapters before the backends can be
offered as working choices. The existing QEMU VM loader and `.UTM` import path
remain the compatibility baseline.

## Runtime constraints found upstream

- Crate's current C API is draft 0.1. It requires an iOS dual-mapped JIT region,
  supports one machine per process, and does not implement pause/resume yet.
- Crate's 3D GPU path is optional; the engine can run without those GPU frameworks
  but then uses its 2D display path.
- Henge uses its own Mac-machine files (ROM, disk and auxiliary storage) and
  Apple's restore workflow. It is not a QEMU machine or an existing `.UTM`
  package. OrbitVM needs a native Henge machine type while retaining QEMU
  `.UTM` import/export support.
- Henge is GPL-2.0-or-later and its documented build includes GPL components
  from Husk/usbmuxd. A distributed combined app must satisfy the resulting
  copyleft/source and notice obligations. Crate is MPL-2.0; its notices and
  modifications must be retained.

See the pinned upstream repositories and their licensing files for full terms.
