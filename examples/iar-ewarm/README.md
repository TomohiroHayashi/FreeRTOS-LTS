# iar-ewarm

EWARM project (`lts_iar.ewp`) that builds the same sources as [`../iar-cmake`](../iar-cmake): Cortex-M4 with VFPv4 single-precision FPU, DLIB full, Low optimization, debug info, the same defines and include paths, and `generic_cortex.icf` with semihosting. It exists so the CI can compare `iarbuild` with `cmake`.

Build it from this directory:

    iarbuild lts_iar.ewp -build Debug

The output is `Debug/Exe/lts_iar.out`.

## Regenerate

`lts_iar.ewp` is generated from the CMake project. Run the generator again only when `../iar-cmake/CMakeLists.txt` changes (a new source or define).

    cd ../iar-cmake
    cmake --preset default -B <dir> -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
    cd ../iar-ewarm
    python gen_ewp.py <dir>/compile_commands.json <IAR>/arm/src/stackusage/StackUsage.ewp

`StackUsage.ewp` ships with the IAR tools and has every option at its default; the generator patches the options that matter and lists the sources.

Differences from the CMake build: the include paths and defines are set once for all files (CMake sets them per target, and every target gets the same list), and `--diag_warning=Pe513` applies to all files instead of `llhttp.c` only. The EWARM project links one executable from the objects, where CMake builds `lts_libs` as a static library first.
