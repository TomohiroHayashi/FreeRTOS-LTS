set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR arm)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)

# Locate the IAR toolchain: -DIAR_ROOT=<dir>, then iccarm on PATH (e.g. the
# ghcr.io/iarsystems/arm container), then the default install locations.
set(IAR_ROOT "" CACHE PATH "IAR toolchain root (the directory that contains arm/bin)")
find_program(CMAKE_C_COMPILER NAMES iccarm iccarm.exe
  HINTS ${IAR_ROOT}
  PATHS C:/iar/ewarmc-10.10.2 /opt/iar/cxarm /opt/iar/ewarmc
  PATH_SUFFIXES arm/bin REQUIRED)
get_filename_component(_iar_bin ${CMAKE_C_COMPILER} DIRECTORY)
get_filename_component(IAR_ROOT ${_iar_bin}/../.. ABSOLUTE CACHE FORCE)
set(CMAKE_CXX_COMPILER ${CMAKE_C_COMPILER})
find_program(CMAKE_ASM_COMPILER NAMES iasmarm iasmarm.exe HINTS ${_iar_bin} NO_DEFAULT_PATH REQUIRED)
find_program(CMAKE_MAKE_PROGRAM NAMES ninja ninja.exe HINTS ${IAR_ROOT}/common/bin)

set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
