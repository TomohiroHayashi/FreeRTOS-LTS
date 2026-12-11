# IAR (iccarm) + CMake build check

Compiles FreeRTOS-Kernel (Cortex-M4F, `IAR_ARM_CM4F`, heap_4), coreMQTT, coreJSON and
backoffAlgorithm with the IAR C/C++ Compiler for Arm and links `app.elf`.
This is a build check only; it has not been run on a target.

Requirements: submodules initialized (`git submodule update --init --recursive`),
IAR Build Tools / Embedded Workbench for Arm, CMake 3.21+. Ninja ships with IAR.

```powershell
cd examples\iar-cmake
cmake -S . -B build -G Ninja --toolchain iccarm.cmake -DCMAKE_BUILD_TYPE=Debug
cmake --build build
```

- IAR install path: `-DIAR_ROOT=C:/iar/ewarmc-10.10.2` (default in `iccarm.cmake`).
- Linker script: `CMakeLists.txt` uses the ST `stm32f407xG.icf` shipped with IAR; change it for your device.
- Add other libraries by including their `*FilePaths.cmake`.
