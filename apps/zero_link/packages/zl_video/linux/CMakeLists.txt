cmake_minimum_required(VERSION 3.13)
project(zl_video LANGUAGES CXX)

add_library(zl_video_plugin SHARED "zl_video_plugin.cc")
apply_standard_settings(zl_video_plugin)
set_target_properties(zl_video_plugin PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(zl_video_plugin PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(zl_video_plugin INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(zl_video_plugin PRIVATE flutter PkgConfig::GTK ${CMAKE_DL_LIBS})
