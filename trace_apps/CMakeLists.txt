cmake_minimum_required(VERSION 3.24)

project(cutlass_trace_apps LANGUAGES CXX CUDA)

if(NOT CMAKE_CUDA_ARCHITECTURES)
  set(CMAKE_CUDA_ARCHITECTURES 80;86;89 CACHE STRING "CUDA architectures" FORCE)
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CUDA_STANDARD 17)
set(CMAKE_CUDA_STANDARD_REQUIRED ON)

set(CMAKE_CUDA_RUNTIME_LIBRARY Static)

set(CUTLASS_SOURCE_DIR "${CMAKE_CURRENT_LIST_DIR}/.." CACHE PATH "Path to CUTLASS source tree used for headers")
set(AMPERE_SUITE_SOURCE_DIR "" CACHE PATH "Path to prepared Ampere suite directory")

if(NOT EXISTS "${CUTLASS_SOURCE_DIR}/include/cutlass/gemm/device/gemm.h")
  message(FATAL_ERROR "CUTLASS_SOURCE_DIR is not a CUTLASS checkout: ${CUTLASS_SOURCE_DIR}")
endif()

if(NOT EXISTS "${AMPERE_SUITE_SOURCE_DIR}/accepted_sources.txt")
  message(FATAL_ERROR "AMPERE_SUITE_SOURCE_DIR is missing accepted_sources.txt: ${AMPERE_SUITE_SOURCE_DIR}")
endif()

file(STRINGS "${AMPERE_SUITE_SOURCE_DIR}/accepted_sources.txt" AMPERE_SUITE_SOURCES)
list(FILTER AMPERE_SUITE_SOURCES EXCLUDE REGEX "^[ \t]*$")

if(AMPERE_SUITE_SOURCES STREQUAL "")
  message(FATAL_ERROR "No accepted Ampere suite sources listed in ${AMPERE_SUITE_SOURCE_DIR}/accepted_sources.txt")
endif()

add_library(trace_app_common INTERFACE)
target_include_directories(trace_app_common INTERFACE
  "${CUTLASS_SOURCE_DIR}/include"
  "${CUTLASS_SOURCE_DIR}/tools/util/include"
  "${AMPERE_SUITE_SOURCE_DIR}/common"
  "${AMPERE_SUITE_SOURCE_DIR}"
)

target_compile_options(trace_app_common INTERFACE
  $<$<COMPILE_LANGUAGE:CUDA>:--expt-relaxed-constexpr>
)

target_link_options(trace_app_common INTERFACE
  -static-libgcc
  -static-libstdc++
)

set(AMPERE_SUITE_TARGETS "")

function(add_ampere_suite_app relative_source)
  set(source "${AMPERE_SUITE_SOURCE_DIR}/${relative_source}")
  if(NOT EXISTS "${source}")
    message(FATAL_ERROR "Missing source listed in accepted_sources.txt: ${source}")
  endif()

  get_filename_component(source_dir "${relative_source}" DIRECTORY)
  get_filename_component(source_stem "${relative_source}" NAME_WE)
  string(REPLACE "-" "_" source_stem "${source_stem}")
  string(REGEX REPLACE "^([0-9]+)_.*" "\\1" example_id "${source_dir}")
  if(source_stem MATCHES "^${example_id}_")
    set(output_name "${source_stem}")
  else()
    set(output_name "${example_id}_${source_stem}")
  endif()
  set(target_name "suite_${output_name}")

  add_executable(${target_name} "${source}")
  set_target_properties(${target_name} PROPERTIES
    CUDA_ARCHITECTURES "${CMAKE_CUDA_ARCHITECTURES}"
    OUTPUT_NAME "${output_name}"
  )
  target_link_libraries(${target_name} PRIVATE trace_app_common)

  list(APPEND AMPERE_SUITE_TARGETS "${target_name}")
  set(AMPERE_SUITE_TARGETS "${AMPERE_SUITE_TARGETS}" PARENT_SCOPE)
endfunction()

foreach(source_rel IN LISTS AMPERE_SUITE_SOURCES)
  add_ampere_suite_app("${source_rel}")
endforeach()

install(TARGETS ${AMPERE_SUITE_TARGETS} RUNTIME DESTINATION .)

message(STATUS "Configured Ampere suite targets: ${AMPERE_SUITE_TARGETS}")
