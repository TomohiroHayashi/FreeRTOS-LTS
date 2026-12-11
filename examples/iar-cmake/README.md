# IAR (iccarm) + CMake build check

Compiles the following with the IAR C/C++ Compiler for Arm and links `app.elf`
(Cortex-M4F, `IAR_ARM_CM4F` port, heap_4). This is a build check only; it has not been run on a target.

Included: FreeRTOS-Kernel, coreMQTT, coreJSON, backoffAlgorithm, coreHTTP, coreSNTP,
corePKCS11 (core only), FreeRTOS-Plus-TCP (stack only), and the AWS IoT SDKs for
Device Shadow, Jobs (with the OTA job parser), Device Defender, Fleet Provisioning and SigV4.

Not included, because they need code that is not in this repository:
- FreeRTOS-Cellular-Interface: needs a port-specific `cellular_platform.h`.
- aws-iot-core-mqtt-file-streams-embedded-c: needs TinyCBOR (`cbor.h`).
- corePKCS11 mbedTLS port (`core_pkcs11_mbedtls.c`) and the PKCS #11 PAL: need mbedTLS.
- FreeRTOS-Plus-TCP network interface driver: hardware specific.

`llhttp.c` (coreHTTP's 3rd party parser) is compiled with `--diag_warning=Pe513`, since IAR
rejects its function-pointer to `void *` assignments.

Requirements: submodules initialized (`git submodule update --init --recursive`),
IAR Build Tools / Embedded Workbench for Arm, CMake 3.21+. Ninja ships with IAR.

```powershell
cd examples\iar-cmake
cmake --preset default
cmake --build --preset default
```

`CMakePresets.json` selects Ninja, `iccarm.cmake` and a Debug build, and builds with 4 parallel
jobs on Windows and Linux (CI). Each `iccarm` run has a fixed start-up cost of about 0.4 s, and on
a 14-thread Windows PC the full build went from 44 s (`-j1`) to about 27 s (`-j2` to `-j8`); more
jobs did not help. Override it with `cmake --build --preset default --parallel <N>`.

- IAR install path: `-DIAR_ROOT=C:/iar/ewarmc-10.10.2` (default in `iccarm.cmake`).
- Linker script: `CMakeLists.txt` uses the generic `generic_cortex.icf` shipped with IAR (device-specific ones such as `linker/ST/*.icf` are not in the Build Tools container); change it for your device.
- Add other libraries by including their `*FilePaths.cmake`.
