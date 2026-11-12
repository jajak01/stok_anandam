cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME} WIN32
  "flutter_window.cpp"
  "main.cpp"
  "startup_log.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

# === Kompatibilitas PC lama (Windows) ===
# Flutter 3.47+ mengaktifkan Impeller secara default di Windows. Pada PC/GPU
# lama Impeller gagal membuat surface sehingga aplikasi tampil blank saat start.
# API untuk mematikannya (ImpellerSwitch) belum ada di SDK Flutter lama, jadi
# deteksi dulu apakah SDK yang dipakai mendukungnya.
if(EXISTS "${CMAKE_SOURCE_DIR}/flutter/ephemeral/generated_config.cmake")
  include("${CMAKE_SOURCE_DIR}/flutter/ephemeral/generated_config.cmake")
endif()

set(FLUTTER_DART_PROJECT_HEADER
  "${FLUTTER_ROOT}/bin/cache/artifacts/engine/windows-x64/cpp_client_wrapper/include/flutter/dart_project.h")
if(EXISTS "${FLUTTER_DART_PROJECT_HEADER}")
  file(READ "${FLUTTER_DART_PROJECT_HEADER}" FLUTTER_DART_PROJECT_HEADER_CONTENTS)
  if(FLUTTER_DART_PROJECT_HEADER_CONTENTS MATCHES "set_impeller_switch")
    target_compile_definitions(${BINARY_NAME} PRIVATE FLUTTER_HAS_IMPELLER_SWITCH)
  endif()
endif()

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the build version.
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")

# Disable Windows macros that collide with C++ standard library functions.
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)
