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

`CMakePresets.json` selects Ninja, `iccarm.cmake` and a Debug build, and builds with 2 parallel
jobs on Windows and Linux (CI). 2 is the capacity of the IAR capacity token used for the
measurements: `iccarm` and `ilinkarm` each take one unit of license capacity while they run, so
more jobs only wait for capacity. On a 14-thread Windows PC the clean build was about 1.6 times
faster with 2 jobs than with 1 (44 s to 27 s on one day, 118 s to 74 s on another; the absolute
time varies), and 3 to 8 jobs were no faster than 2. Set `--parallel` to the capacity of your own
token: `cmake --build --preset default --parallel <N>`.

- IAR install path: `-DIAR_ROOT=C:/iar/ewarmc-10.10.2` (default in `iccarm.cmake`).
- Linker script: `CMakeLists.txt` uses the generic `generic_cortex.icf` shipped with IAR (device-specific ones such as `linker/ST/*.icf` are not in the Build Tools container); change it for your device.
- Add other libraries by including their `*FilePaths.cmake`.
