# libvkd3d-shader.a for iOS (the HLSL compiler behind linux/d3dx). vkd3d's own build wants autoconf, widl, bison 3 and
# flex; ios/prepare.sh runs that once on Linux and leaves the sources with everything generated in VKD3D_DIR, so here it
# is only C files. The archive holds vkd3d-common too; link_vkd3d_macos.cmake makes one object of it whose only global
# symbols are the API.
file(GLOB VKD3D_SHADER_C ${VKD3D_DIR}/libs/vkd3d-shader/*.c)
file(GLOB VKD3D_COMMON_C ${VKD3D_DIR}/libs/vkd3d-common/*.c)
if(NOT VKD3D_SHADER_C OR NOT VKD3D_COMMON_C)
  message(FATAL_ERROR "no vkd3d sources in ${VKD3D_DIR}: run ios/prepare.sh on Linux")
endif()
add_library(vkd3d_shader STATIC ${VKD3D_SHADER_C} ${VKD3D_COMMON_C})
target_include_directories(vkd3d_shader PRIVATE ${CMAKE_CURRENT_SOURCE_DIR} ${VKD3D_DIR}/include/private
  ${VKD3D_DIR}/include ${VKD3D_DIR}/libs/vkd3d-shader ${VKD3D_DIR}/khronos)
target_compile_definitions(vkd3d_shader PRIVATE _WIN32_WINNT=0x0600 LIBVKD3D_SHADER_SOURCE VKD3D_DEBUG_ENV=VKD3D_SHADER_DEBUG)
target_compile_options(vkd3d_shader PRIVATE -std=gnu99 -fvisibility=hidden -Wno-everything)
set_target_properties(vkd3d_shader PROPERTIES OUTPUT_NAME vkd3d-shader)
