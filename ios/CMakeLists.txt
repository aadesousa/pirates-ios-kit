# The iPhone build of the modern game: the macOS build's tree (macos/CMakeLists.txt) for arm64 iOS, as one executable
# with everything linked in. The same src/ and engine, linux/winshim, linux/d3dx, linux/miles, linux/bink and
# macos/d3d9metal. PIRATES_MACOS stays defined (this is that build, with SDL, Metal and Apple's libc) and PIRATES_IOS
# marks what differs. The app around it is shell.mm; the libraries come from build-deps.sh and the generated files from
# prepare.sh. Entry: ios/build.sh on the Mac, ios/check.sh on Linux (compiles only). With -DCMAKE_OSX_SYSROOT=iphonesimulator
# (ios/sim.sh) it is the same program for the iOS Simulator, plus the renderer's own checks as small apps.
cmake_minimum_required(VERSION 3.25)
project(pirates_ios C CXX OBJCXX)
if(NOT CMAKE_SYSTEM_NAME STREQUAL "iOS")
  message(FATAL_ERROR "configure with -DCMAKE_SYSTEM_NAME=iOS (ios/build.sh)")
endif()
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()
set(CMAKE_MACOSX_BUNDLE OFF)  # ios/build.sh lays the bundle out
set(PIRATES_SDK iphoneos)
set(PIRATES_METAL_MIN -mios-version-min=${CMAKE_OSX_DEPLOYMENT_TARGET})
if(CMAKE_OSX_SYSROOT MATCHES "[Ss]imulator")
  set(PIRATES_SDK iphonesimulator)
  add_compile_definitions(PIRATES_IOS_SIMULATOR)
  set(PIRATES_METAL_MIN -mios-simulator-version-min=${CMAKE_OSX_DEPLOYMENT_TARGET})
endif()

get_filename_component(ROOT "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
set(LINUX ${ROOT}/linux)
set(MACOS ${ROOT}/macos)
set(PIRATES_IOS_PREP ${ROOT}/build/ios-prep CACHE PATH "what ios/prepare.sh made on Linux")
set(PIRATES_IOS_DEPS ${ROOT}/build/ios-deps CACHE PATH "arm64 iOS SDL3 and FFmpeg (ios/build-deps.sh)")
set(WINE_INCLUDE ${ROOT}/build/macos-deps/wine/include/wine/windows CACHE PATH "Wine's Windows SDK headers")
set(PIRATES_EXTRA_INCLUDE "" CACHE STRING "more include folders (Linux: build/casefix, the Mac's disk ignores letter case)")
set(DEPS ${PIRATES_IOS_DEPS})
set(SDL3_PREFIX ${PIRATES_IOS_DEPS}/SDL3)
set(FFMPEG_PREFIX ${PIRATES_IOS_DEPS}/ffmpeg)
set(SDL3_LIBRARY ${SDL3_PREFIX}/lib/libSDL3.a)
# d3dx reads the API's headers from <prefix>/include/vkd3d and the archive from <prefix>/lib.
set(VKD3D_PREFIX ${CMAKE_BINARY_DIR}/vkd3d-prefix)
set(PIRATES_ASMSHADER_DIR ${PIRATES_IOS_PREP}/asmshader CACHE PATH "" FORCE)

include(${LINUX}/sources.cmake)
list(TRANSFORM GAMEBRYO_INCLUDE_DIRS PREPEND ${ROOT}/)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_EXTENSIONS ON)

add_library(win_compat INTERFACE)
target_include_directories(win_compat INTERFACE ${MACOS}/compat ${LINUX}/compat ${LINUX}/compat/include ${PIRATES_EXTRA_INCLUDE})
target_include_directories(win_compat SYSTEM INTERFACE ${WINE_INCLUDE} ${SDL3_PREFIX}/include)
target_compile_definitions(win_compat INTERFACE
  WIN32 _WINDOWS _DX9 NDEBUG PIRATES_MACOS PIRATES_IOS PIRATES_ABSOLUTE_PATHS
  WINE_UNICODE_NATIVE "__vectorcall=")
target_compile_options(win_compat INTERFACE
  -include ${MACOS}/compat/pirates_macos.h
  -fdeclspec -fshort-wchar -fno-strict-aliasing -fwrapv -fno-delete-null-pointer-checks
  -ffp-contract=off -fno-math-errno
  -ffile-prefix-map=${ROOT}=.)

set(PIRATES_PLATFORM_ID ios)
set(PIRATES_PLATFORM_LABEL iOS)

# vkd3d-shader first: d3dx makes one object of the archive.
set(VKD3D_DIR ${PIRATES_IOS_PREP}/vkd3d)
add_subdirectory(vkd3d)
set_target_properties(vkd3d_shader PROPERTIES ARCHIVE_OUTPUT_DIRECTORY ${VKD3D_PREFIX}/lib)
file(MAKE_DIRECTORY ${VKD3D_PREFIX}/include ${VKD3D_PREFIX}/lib)
file(COPY ${VKD3D_DIR}/include/ DESTINATION ${VKD3D_PREFIX}/include/vkd3d FILES_MATCHING PATTERN "*.h" PATTERN "private" EXCLUDE)

include(${LINUX}/common.cmake)
pirates_add_libraries(EXCLUDE_FROM_ALL)
add_dependencies(d3dx vkd3d_shader)

# ---- Direct3D 9 on Metal (macos/d3d9metal), in the executable instead of a library of its own. Its two halves stay
# apart: Objective-C's BOOL and Wine's collide.
set(D3D9METAL ${MACOS}/d3d9metal)
add_library(d3d9metal_d3d STATIC
  ${D3D9METAL}/d3d9_entry.cpp ${D3D9METAL}/device.cpp ${D3D9METAL}/device_draw.cpp ${D3D9METAL}/ff_state.cpp
  ${D3D9METAL}/formats.cpp ${D3D9METAL}/resources.cpp ${D3D9METAL}/sm1_translate.cpp ${D3D9METAL}/vertex_layout.cpp)
target_link_libraries(d3d9metal_d3d PRIVATE win_compat)
target_compile_options(d3d9metal_d3d PRIVATE -fno-rtti -fexceptions -fvisibility=hidden -Wno-everything)
set_target_properties(d3d9metal_d3d PROPERTIES CXX_STANDARD 20 CXX_EXTENSIONS ON)
add_library(d3d9metal_mtl STATIC
  ${D3D9METAL}/backend.mm ${D3D9METAL}/draw.mm ${D3D9METAL}/frame.mm ${D3D9METAL}/log.cpp ${D3D9METAL}/pipelines.mm
  ${D3D9METAL}/pso_cache.cpp ${D3D9METAL}/present.mm ${D3D9METAL}/resources.mm ${D3D9METAL}/shader.mm)
target_include_directories(d3d9metal_mtl PRIVATE ${SDL3_PREFIX}/include)
target_compile_definitions(d3d9metal_mtl PRIVATE PIRATES_IOS)
target_compile_options(d3d9metal_mtl PRIVATE -fvisibility=hidden -Wall $<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>)
set_target_properties(d3d9metal_mtl PROPERTIES CXX_STANDARD 20 OBJCXX_STANDARD 20)

# ---- The app: start screen and vibration
add_library(pirates_shell STATIC shell.mm haptics.mm)
target_include_directories(pirates_shell PRIVATE ${SDL3_PREFIX}/include)
target_compile_options(pirates_shell PRIVATE -fobjc-arc -Wall)
set_target_properties(pirates_shell PROPERTIES OBJCXX_STANDARD 20)

target_link_libraries(pirates64 PRIVATE win_compat pirates_shell ${ENGINE_LIBS} winshim d3dx miles bink
  d3d9metal_d3d d3d9metal_mtl ${SDL3_LIBRARY})
foreach(framework Metal QuartzCore Foundation CoreFoundation CoreGraphics UIKit GameController AVFoundation AVFAudio AudioToolbox
        CoreAudio CoreMedia CoreVideo CoreMotion OpenGLES CoreHaptics)
  target_link_libraries(pirates64 PRIVATE "-framework ${framework}")
endforeach()
target_link_libraries(pirates64 PRIVATE "-weak_framework UniformTypeIdentifiers" iconv)
# The game was written for a main thread of 1 MB on Windows, and with bigger frames here it runs on macOS' 8 MB; iOS
# gives 1 MB unless the executable asks.
target_link_options(pirates64 PRIVATE -Wl,-stack_size,0x800000 -Wl,-dead_strip)
set_target_properties(pirates64 PROPERTIES OUTPUT_NAME Pirates)

# ---- The renderer's own shaders. (ios-metal2.4: iOS 15; the same language version as the Mac's.)
set(METAL_AIR)
foreach(name clear present blit fixedfunc)
  set(air ${CMAKE_CURRENT_BINARY_DIR}/${name}.air)
  add_custom_command(OUTPUT ${air}
    COMMAND xcrun -sdk ${PIRATES_SDK} metal -c -std=ios-metal2.4 ${PIRATES_METAL_MIN}
            ${D3D9METAL}/shaders/${name}.metal -o ${air}
    DEPENDS ${D3D9METAL}/shaders/${name}.metal ${D3D9METAL}/ff_shared.h
    COMMENT "Metal ${name}" VERBATIM)
  list(APPEND METAL_AIR ${air})
endforeach()
add_custom_command(OUTPUT ${CMAKE_BINARY_DIR}/d3d9metal.metallib
  COMMAND xcrun -sdk ${PIRATES_SDK} metallib ${METAL_AIR} -o ${CMAKE_BINARY_DIR}/d3d9metal.metallib
  DEPENDS ${METAL_AIR} COMMENT "d3d9metal.metallib" VERBATIM)
add_custom_target(shaders DEPENDS ${CMAKE_BINARY_DIR}/d3d9metal.metallib)

# ---- Simulator only: the renderer's own checks (macos/tests), each as an app of its own around tests/check_app.cpp,
# because UIKit gives a window only to an app. ios/sim.sh lays them out and runs them.
if(PIRATES_SDK STREQUAL "iphonesimulator")
  add_library(sm1check_mtl OBJECT EXCLUDE_FROM_ALL ${MACOS}/tests/sm1check_mtl.mm)
  target_compile_options(sm1check_mtl PRIVATE -fobjc-arc)
  set(CHECK_FRAMEWORKS)
  foreach(framework Metal QuartzCore Foundation CoreFoundation CoreGraphics UIKit GameController AVFoundation AVFAudio AudioToolbox
          CoreAudio CoreMedia CoreVideo CoreMotion OpenGLES CoreHaptics)
    list(APPEND CHECK_FRAMEWORKS "-framework ${framework}")
  endforeach()
  add_custom_target(checks)
  foreach(check statecheck.cpp stencilcheck.cpp msaacheck.mm ffkeycheck.cpp sm1check.cpp)
    get_filename_component(name ${check} NAME_WE)
    add_library(${name}_test OBJECT EXCLUDE_FROM_ALL ${MACOS}/tests/${check} ${ROOT}/src/platform/D3DXGuids.cpp)
    target_link_libraries(${name}_test PRIVATE win_compat)
    target_compile_definitions(${name}_test PRIVATE main=PiratesCheckMain)
    target_compile_options(${name}_test PRIVATE -fno-rtti -fexceptions -fno-fast-math -Wno-everything)
    set_target_properties(${name}_test PROPERTIES CXX_STANDARD 20 OBJCXX_STANDARD 20 CXX_EXTENSIONS ON)
    add_executable(${name} EXCLUDE_FROM_ALL tests/check_app.cpp $<TARGET_OBJECTS:${name}_test>)
    target_include_directories(${name} PRIVATE ${SDL3_PREFIX}/include)
    target_compile_definitions(${name} PRIVATE CHECK_NAME="${name}")
    if(name STREQUAL "sm1check" OR name STREQUAL "msaacheck")
      target_compile_definitions(${name} PRIVATE CHECK_HAS_ARGUMENTS)
    endif()
    if(name STREQUAL "sm1check")
      target_sources(${name} PRIVATE $<TARGET_OBJECTS:sm1check_mtl>)
      target_link_libraries(${name} PRIVATE d3dx)
    endif()
    target_link_libraries(${name} PRIVATE d3d9metal_d3d d3d9metal_mtl winshim ${SDL3_LIBRARY} ${CHECK_FRAMEWORKS} iconv)
    target_link_options(${name} PRIVATE -Wl,-stack_size,0x800000 -Wl,-dead_strip)
    add_dependencies(checks ${name})
  endforeach()
endif()
