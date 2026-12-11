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

add_library(lts_libs STATIC
  ${MQTT_SOURCES} ${MQTT_SERIALIZER_SOURCES} ${JSON_SOURCES} ${BACKOFF_ALGORITHM_SOURCES})
target_include_directories(lts_libs PUBLIC
  ${MQTT_INCLUDE_PUBLIC_DIRS} ${JSON_INCLUDE_PUBLIC_DIRS} ${BACKOFF_ALGORITHM_INCLUDE_PUBLIC_DIRS})
target_compile_definitions(lts_libs PUBLIC MQTT_DO_NOT_USE_CUSTOM_CONFIG)
target_link_libraries(lts_libs PUBLIC freertos_config)

add_executable(app main.c)
target_link_libraries(app PRIVATE freertos_kernel lts_libs)
target_link_options(app PRIVATE --cpu=${CPU} --fpu=VFPv4_sp --semihosting
  --config "${IAR_ROOT}/arm/config/linker/ST/stm32f407xG.icf")
