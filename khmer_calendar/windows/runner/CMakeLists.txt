cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

add_executable(${BINARY_NAME} WIN32
  "flutter_window.cpp"
  "main.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "autostart.cpp"
  "windows_notify.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

apply_standard_settings(${BINARY_NAME})

set(khmer_version_file "${CMAKE_CURRENT_SOURCE_DIR}/../../../version.txt")
if(EXISTS "${khmer_version_file}")
  file(STRINGS "${khmer_version_file}" khmer_name_line REGEX "^versionName=")
  file(STRINGS "${khmer_version_file}" khmer_code_line REGEX "^versionCode=")
  string(REGEX REPLACE "^versionName=([0-9.]+).*" "\\1" khmer_name "${khmer_name_line}")
  string(REGEX REPLACE "^versionCode=([0-9]+).*" "\\1" khmer_code "${khmer_code_line}")
  string(REPLACE "." ";" khmer_parts "${khmer_name}")
  list(LENGTH khmer_parts khmer_count)
  if(khmer_count GREATER 2)
    list(GET khmer_parts 0 khmer_major)
    list(GET khmer_parts 1 khmer_minor)
    list(GET khmer_parts 2 khmer_patch)
    if(khmer_count GREATER 3)
      list(GET khmer_parts 3 khmer_build)
    else()
      set(khmer_build "${khmer_code}")
    endif()
    set(FLUTTER_VERSION "${khmer_name}")
    set(FLUTTER_VERSION_MAJOR "${khmer_major}")
    set(FLUTTER_VERSION_MINOR "${khmer_minor}")
    set(FLUTTER_VERSION_PATCH "${khmer_patch}")
    set(FLUTTER_VERSION_BUILD "${khmer_build}")
  endif()
endif()
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")

target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib" "ole32.lib" "shell32.lib" "uuid.lib" "propsys.lib")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

add_dependencies(${BINARY_NAME} flutter_assemble)
