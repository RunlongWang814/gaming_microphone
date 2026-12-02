cmake_minimum_required(VERSION 3.22)

#
# This file is generated only once,
# and is not re-generated if converter is called multiple times.
#
# User is free to modify the file as much as necessary
#

# Setup compiler settings
set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS ON)


# Define the build type
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE "Debug")
endif()

# Set the project name
set(CMAKE_PROJECT_NAME gaming_mic_fw)

# Enable compile command to ease indexing with e.g. clangd
set(CMAKE_EXPORT_COMPILE_COMMANDS TRUE)

# Core project settings
project(${CMAKE_PROJECT_NAME})
message("Build type: " ${CMAKE_BUILD_TYPE})

# Enable CMake support for ASM and C languages
enable_language(C ASM)

# gaming_mic：生成代码和第三方库的位置
set(TUSB ${CMAKE_CURRENT_SOURCE_DIR}/Middlewares/Third_Party/tinyusb)
set(GEN_DSP ${CMAKE_CURRENT_SOURCE_DIR}/Generated/endfire_dsp)
set(GEN_CAL ${CMAKE_CURRENT_SOURCE_DIR}/Generated/endfire_cal)
file(GLOB DSP_SOURCES ${GEN_DSP}/*.c)
file(GLOB CAL_SOURCES ${GEN_CAL}/*.c)

# Create an executable object type
add_executable(${CMAKE_PROJECT_NAME})

# Add STM32CubeMX generated sources
add_subdirectory(cmake/stm32cubemx)

# Link directories setup
target_link_directories(${CMAKE_PROJECT_NAME} PRIVATE
    # Add user defined library search paths
)

# Add sources to executable
target_sources(${CMAKE_PROJECT_NAME} PRIVATE
    # Add user sources here
    # gaming_mic 应用层（main.c 的 USER CODE 段里调 app_early_init / app_init / app_loop）
    App/Src/app.c
    App/Src/audio_in.c
    App/Src/dsp_chain.c
    App/Src/controls.c
    App/Src/level_meter.c
    App/Src/cal_store.c
    App/Src/cal_mode.c
    App/Src/usb_audio.c
    App/Src/usb_descriptors.c
    # MATLAB / Simulink 生成的代码（仿真/endfire_codegen.m、endfire_cal_codegen.m）
    ${DSP_SOURCES}
    ${CAL_SOURCES}
    # TinyUSB 0.21.0（只用设备端：USB 核心 + 音频类 + Synopsys DWC2 驱动）
    ${TUSB}/tusb.c
    ${TUSB}/common/tusb_fifo.c
    ${TUSB}/device/usbd.c
    ${TUSB}/class/audio/audio_device.c
    ${TUSB}/portable/synopsys/dwc2/dcd_dwc2.c
    ${TUSB}/portable/synopsys/dwc2/dwc2_common.c
)

# Add include paths
target_include_directories(${CMAKE_PROJECT_NAME} PRIVATE
    # Add user defined include paths
    App/Inc
    ${TUSB}
)

# Add project symbols (macros)
target_compile_definitions(${CMAKE_PROJECT_NAME} PRIVATE
    # Add user defined symbols
)

# gaming_mic：两份生成代码各带一个不一样的 rtwtypes.h，不能放进同一个包含路径，
# 所以按文件分别加：处理链只看 endfire_dsp，校准只看 endfire_cal
set_property(SOURCE ${DSP_SOURCES} App/Src/dsp_chain.c APPEND PROPERTY INCLUDE_DIRECTORIES ${GEN_DSP})
set_property(SOURCE ${CAL_SOURCES} App/Src/cal_mode.c APPEND PROPERTY INCLUDE_DIRECTORIES ${GEN_CAL})
# 生成代码和 TinyUSB 不改，关掉它们的警告；应用层保留
set_source_files_properties(${DSP_SOURCES} ${CAL_SOURCES} PROPERTIES COMPILE_OPTIONS "-w")
target_compile_options(${CMAKE_PROJECT_NAME} PRIVATE $<$<COMPILE_LANGUAGE:C>:-Wall>)

# Remove wrong libob.a library dependency when using cpp files
list(REMOVE_ITEM CMAKE_C_IMPLICIT_LINK_LIBRARIES ob)

# Add linked libraries
target_link_libraries(${CMAKE_PROJECT_NAME}
    stm32cubemx

    # Add user defined libraries
)
