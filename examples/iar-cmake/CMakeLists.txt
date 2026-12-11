cmake_minimum_required(VERSION 3.20)
project(lts_iar C ASM)

get_filename_component(LTS "${CMAKE_CURRENT_SOURCE_DIR}/../../FreeRTOS" ABSOLUTE)
set(CPU cortex-m4)

add_library(freertos_config INTERFACE)
target_include_directories(freertos_config SYSTEM INTERFACE ${CMAKE_CURRENT_SOURCE_DIR}/config)
target_compile_definitions(freertos_config INTERFACE projCOVERAGE_TEST=0)
target_compile_options(freertos_config INTERFACE --cpu=${CPU} --fpu=VFPv4_sp $<$<COMPILE_LANGUAGE:C>:--dlib_config=full>)

set(FREERTOS_PORT IAR_ARM_CM4F CACHE STRING "")
set(FREERTOS_HEAP 4 CACHE STRING "")
add_subdirectory(${LTS}/FreeRTOS-Kernel ${CMAKE_BINARY_DIR}/kernel)

include(${LTS}/coreMQTT/mqttFilePaths.cmake)
include(${LTS}/coreJSON/jsonFilePaths.cmake)
include(${LTS}/backoffAlgorithm/backoffAlgorithmFilePaths.cmake)

set(AWS "${LTS}/../aws")
include(${LTS}/coreHTTP/httpFilePaths.cmake)
include(${LTS}/coreSNTP/coreSntpFilePaths.cmake)
include(${AWS}/device-shadow-for-aws-iot-embedded-sdk/shadowFilePaths.cmake)
include(${AWS}/jobs-for-aws-iot-embedded-sdk/jobsFilePaths.cmake)
include(${AWS}/device-defender-for-aws-iot-embedded-sdk/defenderFilePaths.cmake)
include(${AWS}/fleet-provisioning-for-aws-iot-embedded-sdk/fleetprovisioningFilePaths.cmake)
include(${AWS}/sigv4-for-aws-iot-embedded-sdk/sigv4FilePaths.cmake)
include(${LTS}/corePKCS11/pkcsFilePaths.cmake)

# FreeRTOS-Plus-TCP stack sources only (no network interface driver).
set(TCP ${LTS}/FreeRTOS-Plus-TCP)
file(GLOB TCP_SOURCES ${TCP}/source/*.c)
list(APPEND TCP_SOURCES ${TCP}/source/portable/BufferManagement/BufferAllocation_2.c)
set(TCP_INCLUDE_PUBLIC_DIRS ${TCP}/source/include ${TCP}/source/portable/Compiler/IAR)


add_library(lts_libs STATIC
  ${MQTT_SOURCES} ${MQTT_SERIALIZER_SOURCES} ${JSON_SOURCES} ${BACKOFF_ALGORITHM_SOURCES}
  ${HTTP_SOURCES} ${CORE_SNTP_SOURCES}
  ${SHADOW_SOURCES} ${JOBS_SOURCES} ${OTA_HANDLER_SOURCES} ${DEFENDER_SOURCES}
  ${FLEET_PROVISIONING_SOURCES} ${SIGV4_SOURCES}
  # core only: the mbedTLS port (core_pkcs11_mbedtls.c) needs mbedTLS, which is not in this repo
  ${LTS}/corePKCS11/source/core_pkcs11.c ${LTS}/corePKCS11/source/core_pki_utils.c
  ${TCP_SOURCES})
target_include_directories(lts_libs PUBLIC
  ${MQTT_INCLUDE_PUBLIC_DIRS} ${JSON_INCLUDE_PUBLIC_DIRS} ${BACKOFF_ALGORITHM_INCLUDE_PUBLIC_DIRS}
  ${HTTP_INCLUDE_PUBLIC_DIRS} ${CORE_SNTP_INCLUDE_PUBLIC_DIRS}
  ${SHADOW_INCLUDE_PUBLIC_DIRS} ${JOBS_INCLUDE_PUBLIC_DIRS} ${OTA_HANDLER_INCLUDES}
  ${DEFENDER_INCLUDE_PUBLIC_DIRS} ${FLEET_PROVISIONING_INCLUDE_PUBLIC_DIRS} ${SIGV4_INCLUDE_PUBLIC_DIRS}
  ${PKCS_INCLUDE_PUBLIC_DIRS} ${TCP_INCLUDE_PUBLIC_DIRS})
target_compile_definitions(lts_libs PUBLIC
  MQTT_DO_NOT_USE_CUSTOM_CONFIG HTTP_DO_NOT_USE_CUSTOM_CONFIG SNTP_DO_NOT_USE_CUSTOM_CONFIG
  SHADOW_DO_NOT_USE_CUSTOM_CONFIG DEFENDER_DO_NOT_USE_CUSTOM_CONFIG
  FLEET_PROVISIONING_DO_NOT_USE_CUSTOM_CONFIG SIGV4_DO_NOT_USE_CUSTOM_CONFIG)
target_link_libraries(lts_libs PUBLIC freertos_config freertos_kernel)

add_executable(app main.c)
target_link_libraries(app PRIVATE lts_libs)
# Derive the toolkit directory (.../arm) from the compiler. Do not rely on IAR_ROOT:
# the IDE configures the project without iccarm.cmake, so IAR_ROOT is empty there.
get_filename_component(IAR_ARM_BIN_DIR "${CMAKE_C_COMPILER}" DIRECTORY)
get_filename_component(IAR_ARM_DIR "${IAR_ARM_BIN_DIR}/.." ABSOLUTE)

target_link_options(app PRIVATE --cpu=${CPU} --fpu=VFPv4_sp --semihosting
  --config "${IAR_ARM_DIR}/config/generic_cortex.icf")

# llhttp (3rd party, generated) assigns function pointers to void*; IAR rejects this as
# Pe513. Downgrade it to a warning for this file only.
set_source_files_properties(
  ${LTS}/coreHTTP/source/dependency/3rdparty/llhttp/src/llhttp.c
  PROPERTIES COMPILE_OPTIONS --diag_warning=Pe513)
