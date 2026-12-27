# MobileGlues vendoring note

Vendored: 2026-12-27 (replaces MobileGlues 1.3.3.0, old `src/main/cpp` layout).

- Upstream: https://github.com/MobileGL-Dev/MobileGlues
- Commit: `e341beb88fea57e9e4153d36efa0ba1333f77dc0` (main, 2026-12-05, merge of PR #71)
- Renderer version: **2.0.1** (`MobileGlues-cpp/version.h`, VERSION_RELEASE).
  Identical renderer to upstream release **V2.0.1.1** (that hotfix only touched the
  Android plugin UI). V2.0.1 restored the iOS build and fixes GLSL uniform /
  EGL / ANGLE-fallback issues needed by recent Minecraft versions (26.x).

## Layout

Upstream moved the C++ root from `src/main/cpp/` to `MobileGlues-cpp/`.
`Makefile` target `dep_mg` points at the new path.

## Nested dependencies (vendored at the exact gitlink SHAs of the commit above)

| Path | Repo | SHA |
| --- | --- | --- |
| `MobileGlues-cpp/3rdparty/glslang` | KhronosGroup/glslang | `f5f664dee8146676b04a332a7233959fc3ce9681` |
| `MobileGlues-cpp/3rdparty/SPIRV-Cross` | KhronosGroup/SPIRV-Cross | `a0fba56c34a6700f1724bf9b751da5b488a3775c` |
| `MobileGlues-cpp/3rdparty/xxhash` | stbrumme/xxhash | `c2866db364b6ea3a11933e62235ddc166ba18565` |
| `MobileGlues-cpp/include/ska` | MobileGL-Dev/flat_hash_map | `21c1cec95abee1beef827e4a7c95f692875d9594` |

`3rdparty/perfetto` is intentionally empty: `PROFILING` is hard-coded `OFF` in
`MobileGlues-cpp/CMakeLists.txt`, so perfetto is never compiled.

## Trims (test assets only, no source changes)

- SPIRV-Cross: removed `shaders*/`, `reference/`, `tests-other/`, `samples/`,
  `.github/`, `.reuse/`, `gn/`.
- glslang: removed `Test/`, `gtests/`, `kokoro/`, `ndk_test/`, `.github/`.
- `dep_mg` passes `-DGLSLANG_TESTS=OFF -DSPIRV_CROSS_ENABLE_TESTS=OFF`
  (glslang also auto-disables tests when consumed via `add_subdirectory`).

## iOS specifics

- Link-time MetalANGLE stubs are vendored upstream at
  `MobileGlues-cpp/external/libEGL.framework/libEGL.tbd` and
  `libGLESv2.framework/libGLESv2.tbd`; the real runtime binaries still ship from
  `Natives/resources/Frameworks/`.
- SPIRV-Cross is built **static** (`SPIRV_CROSS_STATIC=ON`) and linked into
  `libmobileglues.dylib`; the old prebuilt `libspirv-cross-c-shared.0.dylib`
  (previously under `src/main/cpp/libraries/ios/`) is no longer needed or shipped.
- On Apple, EGL/GLES symbols resolve through `RTLD_DEFAULT` against the bundled
  MetalANGLE frameworks (`gles/loader.cpp`), same mechanism as 1.x.
- `libmobileglues.dylib` still self-initializes via a static constructor
  (`init.cpp` → `proc_init()`), so `Natives/egl_bridge.m` needs no changes.
