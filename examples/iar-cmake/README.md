# IAR (iccarm) + CMake build check

Compiles the following with the IAR C/C++ Compiler for Arm and links `app.elf`
(Cortex-M4F, `IAR_ARM_CM4F` port, heap_4). This is a build check only; it has not been run on a target.

Included: FreeRTOS-Kernel, coreMQTT, coreJSON, backoffAlgorithm, coreHTTP, coreSNTP,
corePKCS11 (core only), FreeRTOS-Plus-TCP (stack only), and the AWS IoT SDKs for
Device Shadow, Jobs (with the OTA job parser), Device Defender, Fleet Provisioning and SigV4.

## Source files that are built

78 files, paths from the repository root. `examples/iar-ewarm/lts_iar.ewp` builds the same files.
The headers come from the same directories plus `examples/iar-cmake/config`.

**FreeRTOS/coreMQTT** (6)
- `FreeRTOS/coreMQTT/source/core_mqtt.c`
- `FreeRTOS/coreMQTT/source/core_mqtt_prop_deserializer.c`
- `FreeRTOS/coreMQTT/source/core_mqtt_prop_serializer.c`
- `FreeRTOS/coreMQTT/source/core_mqtt_serializer.c`
- `FreeRTOS/coreMQTT/source/core_mqtt_serializer_private.c`
- `FreeRTOS/coreMQTT/source/core_mqtt_state.c`

**FreeRTOS/coreJSON** (1)
- `FreeRTOS/coreJSON/source/core_json.c`

**FreeRTOS/backoffAlgorithm** (1)
- `FreeRTOS/backoffAlgorithm/source/backoff_algorithm.c`

**FreeRTOS/coreHTTP** (4)
- `FreeRTOS/coreHTTP/source/core_http_client.c`
- `FreeRTOS/coreHTTP/source/dependency/3rdparty/llhttp/src/api.c`
- `FreeRTOS/coreHTTP/source/dependency/3rdparty/llhttp/src/http.c`
- `FreeRTOS/coreHTTP/source/dependency/3rdparty/llhttp/src/llhttp.c`

**FreeRTOS/coreSNTP** (2)
- `FreeRTOS/coreSNTP/source/core_sntp_client.c`
- `FreeRTOS/coreSNTP/source/core_sntp_serializer.c`

**aws/device-shadow-for-aws-iot-embedded-sdk** (1)
- `aws/device-shadow-for-aws-iot-embedded-sdk/source/shadow.c`

**aws/jobs-for-aws-iot-embedded-sdk** (3)
- `aws/jobs-for-aws-iot-embedded-sdk/source/jobs.c`
- `aws/jobs-for-aws-iot-embedded-sdk/source/otaJobParser/job_parser.c`
- `aws/jobs-for-aws-iot-embedded-sdk/source/otaJobParser/ota_job_handler.c`

**aws/device-defender-for-aws-iot-embedded-sdk** (1)
- `aws/device-defender-for-aws-iot-embedded-sdk/source/defender.c`

**aws/fleet-provisioning-for-aws-iot-embedded-sdk** (1)
- `aws/fleet-provisioning-for-aws-iot-embedded-sdk/source/fleet_provisioning.c`

**aws/sigv4-for-aws-iot-embedded-sdk** (2)
- `aws/sigv4-for-aws-iot-embedded-sdk/source/sigv4.c`
- `aws/sigv4-for-aws-iot-embedded-sdk/source/sigv4_quicksort.c`

**FreeRTOS/corePKCS11** (2)
- `FreeRTOS/corePKCS11/source/core_pkcs11.c`
- `FreeRTOS/corePKCS11/source/core_pki_utils.c`

**FreeRTOS/FreeRTOS-Plus-TCP** (43)
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_ARP.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_BitConfig.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_DHCP.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_DHCPv6.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_DNS.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_DNS_Cache.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_DNS_Callback.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_DNS_Networking.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_DNS_Parser.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_ICMP.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_IP.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_IP_Timers.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_IP_Utils.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_IPv4.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_IPv4_Sockets.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_IPv4_Utils.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_IPv6.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_IPv6_Sockets.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_IPv6_Utils.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_ND.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_RA.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_Routing.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_Sockets.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_Stream_Buffer.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_IP.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_IP_IPv4.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_IP_IPv6.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_Reception.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_State_Handling.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_State_Handling_IPv4.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_State_Handling_IPv6.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_Transmission.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_Transmission_IPv4.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_Transmission_IPv6.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_Utils.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_Utils_IPv4.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_Utils_IPv6.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_TCP_WIN.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_Tiny_TCP.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_UDP_IP.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_UDP_IPv4.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/FreeRTOS_UDP_IPv6.c`
- `FreeRTOS/FreeRTOS-Plus-TCP/source/portable/BufferManagement/BufferAllocation_2.c`

**examples/iar-cmake** (1)
- `examples/iar-cmake/main.c`

**FreeRTOS/FreeRTOS-Kernel** (10)
- `FreeRTOS/FreeRTOS-Kernel/croutine.c`
- `FreeRTOS/FreeRTOS-Kernel/event_groups.c`
- `FreeRTOS/FreeRTOS-Kernel/list.c`
- `FreeRTOS/FreeRTOS-Kernel/portable/IAR/ARM_CM4F/port.c`
- `FreeRTOS/FreeRTOS-Kernel/portable/IAR/ARM_CM4F/portasm.s`
- `FreeRTOS/FreeRTOS-Kernel/portable/MemMang/heap_4.c`
- `FreeRTOS/FreeRTOS-Kernel/queue.c`
- `FreeRTOS/FreeRTOS-Kernel/stream_buffer.c`
- `FreeRTOS/FreeRTOS-Kernel/tasks.c`
- `FreeRTOS/FreeRTOS-Kernel/timers.c`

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
