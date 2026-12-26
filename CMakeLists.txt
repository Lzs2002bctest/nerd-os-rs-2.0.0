# The following lines of boilerplate have to be in your project's CMakeLists
# in this exact order for cmake to work correctly
#cmake_minimum_required(VERSION 3.5)
cmake_minimum_required(VERSION 3.8)
set(CMAKE_CXX_STANDARD 17)

add_definitions(-DLV_LVGL_H_INCLUDE_SIMPLE)

# Check if the environment variable BOARD is defined
if(DEFINED ENV{BOARD})
    add_compile_definitions($ENV{BOARD})
else()
    message(FATAL_ERROR "Environment variable BOARD is not set")
endif()

message(STATUS "Selected board: $ENV{BOARD}")

# Optional 480x320 display build (LilyGO T-Display-S3 3.5").
# The UI is authored for 320x170 and scaled by the Rust display code.
# Every board below ships a bigscreen/ artwork variant (generated from its
# 320x170 artwork with tools/png_to_bigscreen_c.py --theme <Theme> --resize).
# Stored in the CMake cache so a later `idf.py build` without the environment
# variable keeps the configured display mode.
set(BIGSCREEN_BOARDS NERDQAXEPLUS2 NERDQX NERDEKO NERDOCTAXEGAMMA Q1370)
if(DEFINED ENV{BIGSCREEN} AND "$ENV{BIGSCREEN}" STREQUAL "1")
    if(NOT "$ENV{BOARD}" IN_LIST BIGSCREEN_BOARDS)
        message(FATAL_ERROR
            "BIGSCREEN=1 is only supported with BOARD=${BIGSCREEN_BOARDS} (got $ENV{BOARD})")
    endif()
    set(DISPLAY_BIGSCREEN ON)
else()
    set(DISPLAY_BIGSCREEN OFF)
endif()
set(DISPLAY_BIGSCREEN "${DISPLAY_BIGSCREEN}" CACHE BOOL "480x320 display layout" FORCE)
if(DISPLAY_BIGSCREEN)
    add_compile_definitions(BIGSCREEN_480x320)
    message(STATUS "Display: 480x320 bigscreen mode")
else()
    message(STATUS "Display: 320x170 standard mode")
endif()

set(ENV{SOURCE_DATE_EPOCH} 0)


add_compile_definitions(LV_MEM_CUSTOM=1)
add_compile_definitions(LV_MEM_CUSTOM_INCLUDE=<lvgl_psram.h>)
add_compile_definitions(LV_MEM_CUSTOM_ALLOC=lv_psram_alloc)
add_compile_definitions(LV_MEM_CUSTOM_FREE=lv_psram_free)
add_compile_definitions(LV_MEM_CUSTOM_REALLOC=lv_psram_realloc)

#add_compile_definitions(CONFIG_FREERTOS_USE_TRACE_FACILITY=1)
#add_compile_definitions(CONFIG_FREERTOS_USE_STATS_FORMATTING_FUNCTIONS=1)

# adds -I./main: LVGL finds lvgl_psram.h (LV_MEM_CUSTOM_INCLUDE above)
include_directories("./main")

# (Not part of the boilerplate)
# This example uses an extra component for common functions such as Wi-Fi and Ethernet connection.
# set(EXTRA_COMPONENT_DIRS $ENV{IDF_PATH}/examples/common_components/protocol_examples_common)

include($ENV{IDF_PATH}/tools/cmake/project.cmake)

# Software version shown by the firmware (Web UI / system info / app descriptor).
# Set before project() so ESP-IDF uses it as PROJECT_VER.
if(DISPLAY_BIGSCREEN)
    set(PROJECT_VER "2.0.0 480*320")
else()
    set(PROJECT_VER "2.0.0")
endif()

project(esp-miner)

# Existing sdkconfig files override sdkconfig.defaults, including revoked roots.
if(NOT CONFIG_MBEDTLS_CERTIFICATE_BUNDLE
   OR NOT CONFIG_MBEDTLS_CERTIFICATE_BUNDLE_DEFAULT_NONE
   OR NOT CONFIG_MBEDTLS_CUSTOM_CERTIFICATE_BUNDLE
   OR CONFIG_MBEDTLS_CERTIFICATE_BUNDLE_DEPRECATED_LIST
   OR NOT CONFIG_MBEDTLS_CUSTOM_CERTIFICATE_BUNDLE_PATH STREQUAL "certificates/cacert-2026-10-20.pem")
    message(FATAL_ERROR "NerdQAxe requires its pinned CA bundle. Update the certificate bundle settings in sdkconfig to match sdkconfig.defaults; see certificates/README.md.")
endif()
