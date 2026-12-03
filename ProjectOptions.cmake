include(cmake/LibFuzzer.cmake)
include(CMakeDependentOption)
include(CheckCXXCompilerFlag)

include(CheckCXXSourceCompiles)

macro(fheserve_supports_sanitizers)
  # Emscripten doesn't support sanitizers
  if(EMSCRIPTEN)
    set(SUPPORTS_UBSAN OFF)
    set(SUPPORTS_ASAN OFF)
  elseif((CMAKE_CXX_COMPILER_ID MATCHES ".*Clang.*" OR CMAKE_CXX_COMPILER_ID MATCHES ".*GNU.*") AND NOT WIN32)

    message(STATUS "Sanity checking UndefinedBehaviorSanitizer, it should be supported on this platform")
    set(TEST_PROGRAM "int main() { return 0; }")

    # Check if UndefinedBehaviorSanitizer works at link time
    set(CMAKE_REQUIRED_FLAGS "-fsanitize=undefined")
    set(CMAKE_REQUIRED_LINK_OPTIONS "-fsanitize=undefined")
    check_cxx_source_compiles("${TEST_PROGRAM}" HAS_UBSAN_LINK_SUPPORT)

    if(HAS_UBSAN_LINK_SUPPORT)
      message(STATUS "UndefinedBehaviorSanitizer is supported at both compile and link time.")
      set(SUPPORTS_UBSAN ON)
    else()
      message(WARNING "UndefinedBehaviorSanitizer is NOT supported at link time.")
      set(SUPPORTS_UBSAN OFF)
    endif()
  else()
    set(SUPPORTS_UBSAN OFF)
  endif()

  if((CMAKE_CXX_COMPILER_ID MATCHES ".*Clang.*" OR CMAKE_CXX_COMPILER_ID MATCHES ".*GNU.*") AND WIN32)
    set(SUPPORTS_ASAN OFF)
  else()
    if(NOT WIN32)
      message(STATUS "Sanity checking AddressSanitizer, it should be supported on this platform")
      set(TEST_PROGRAM "int main() { return 0; }")

      # Check if AddressSanitizer works at link time
      set(CMAKE_REQUIRED_FLAGS "-fsanitize=address")
      set(CMAKE_REQUIRED_LINK_OPTIONS "-fsanitize=address")
      check_cxx_source_compiles("${TEST_PROGRAM}" HAS_ASAN_LINK_SUPPORT)

      if(HAS_ASAN_LINK_SUPPORT)
        message(STATUS "AddressSanitizer is supported at both compile and link time.")
        set(SUPPORTS_ASAN ON)
      else()
        message(WARNING "AddressSanitizer is NOT supported at link time.")
        set(SUPPORTS_ASAN OFF)
      endif()
    else()
      set(SUPPORTS_ASAN ON)
    endif()
  endif()
endmacro()

macro(fheserve_setup_options)
  option(fheserve_ENABLE_HARDENING "Enable hardening" ON)
  option(fheserve_ENABLE_COVERAGE "Enable coverage reporting" OFF)
  cmake_dependent_option(
    fheserve_ENABLE_GLOBAL_HARDENING
    "Attempt to push hardening options to built dependencies"
    ON
    fheserve_ENABLE_HARDENING
    OFF)

  fheserve_supports_sanitizers()

  if(NOT PROJECT_IS_TOP_LEVEL OR fheserve_PACKAGING_MAINTAINER_MODE)
    option(fheserve_ENABLE_IPO "Enable IPO/LTO" OFF)
    option(fheserve_WARNINGS_AS_ERRORS "Treat Warnings As Errors" OFF)
    option(fheserve_ENABLE_SANITIZER_ADDRESS "Enable address sanitizer" OFF)
    option(fheserve_ENABLE_SANITIZER_LEAK "Enable leak sanitizer" OFF)
    option(fheserve_ENABLE_SANITIZER_UNDEFINED "Enable undefined sanitizer" OFF)
    option(fheserve_ENABLE_SANITIZER_THREAD "Enable thread sanitizer" OFF)
    option(fheserve_ENABLE_SANITIZER_MEMORY "Enable memory sanitizer" OFF)
    option(fheserve_ENABLE_UNITY_BUILD "Enable unity builds" OFF)
    option(fheserve_ENABLE_CLANG_TIDY "Enable clang-tidy" OFF)
    option(fheserve_ENABLE_CPPCHECK "Enable cpp-check analysis" OFF)
    option(fheserve_ENABLE_PCH "Enable precompiled headers" OFF)
    option(fheserve_ENABLE_CACHE "Enable ccache" OFF)
  else()
    option(fheserve_ENABLE_IPO "Enable IPO/LTO" ON)
    option(fheserve_WARNINGS_AS_ERRORS "Treat Warnings As Errors" ON)
    option(fheserve_ENABLE_SANITIZER_ADDRESS "Enable address sanitizer" ${SUPPORTS_ASAN})
    option(fheserve_ENABLE_SANITIZER_LEAK "Enable leak sanitizer" OFF)
    option(fheserve_ENABLE_SANITIZER_UNDEFINED "Enable undefined sanitizer" ${SUPPORTS_UBSAN})
    option(fheserve_ENABLE_SANITIZER_THREAD "Enable thread sanitizer" OFF)
    option(fheserve_ENABLE_SANITIZER_MEMORY "Enable memory sanitizer" OFF)
    option(fheserve_ENABLE_UNITY_BUILD "Enable unity builds" OFF)
    option(fheserve_ENABLE_CLANG_TIDY "Enable clang-tidy" ON)
    option(fheserve_ENABLE_CPPCHECK "Enable cpp-check analysis" ON)
    option(fheserve_ENABLE_PCH "Enable precompiled headers" OFF)
    option(fheserve_ENABLE_CACHE "Enable ccache" ON)
  endif()

  if(NOT PROJECT_IS_TOP_LEVEL)
    mark_as_advanced(
      fheserve_ENABLE_IPO
      fheserve_WARNINGS_AS_ERRORS
      fheserve_ENABLE_SANITIZER_ADDRESS
      fheserve_ENABLE_SANITIZER_LEAK
      fheserve_ENABLE_SANITIZER_UNDEFINED
      fheserve_ENABLE_SANITIZER_THREAD
      fheserve_ENABLE_SANITIZER_MEMORY
      fheserve_ENABLE_UNITY_BUILD
      fheserve_ENABLE_CLANG_TIDY
      fheserve_ENABLE_CPPCHECK
      fheserve_ENABLE_COVERAGE
      fheserve_ENABLE_PCH
      fheserve_ENABLE_CACHE)
  endif()

  fheserve_check_libfuzzer_support(LIBFUZZER_SUPPORTED)
  if(LIBFUZZER_SUPPORTED
     AND (fheserve_ENABLE_SANITIZER_ADDRESS
          OR fheserve_ENABLE_SANITIZER_THREAD
          OR fheserve_ENABLE_SANITIZER_UNDEFINED))
    set(DEFAULT_FUZZER ON)
  else()
    set(DEFAULT_FUZZER OFF)
  endif()

  option(fheserve_BUILD_FUZZ_TESTS "Enable fuzz testing executable" ${DEFAULT_FUZZER})

endmacro()

macro(fheserve_global_options)
  if(fheserve_ENABLE_IPO)
    include(cmake/InterproceduralOptimization.cmake)
    fheserve_enable_ipo()
  endif()

  fheserve_supports_sanitizers()

  if(fheserve_ENABLE_HARDENING AND fheserve_ENABLE_GLOBAL_HARDENING)
    include(cmake/Hardening.cmake)
    if(NOT SUPPORTS_UBSAN
       OR fheserve_ENABLE_SANITIZER_UNDEFINED
       OR fheserve_ENABLE_SANITIZER_ADDRESS
       OR fheserve_ENABLE_SANITIZER_THREAD
       OR fheserve_ENABLE_SANITIZER_LEAK)
      set(ENABLE_UBSAN_MINIMAL_RUNTIME FALSE)
    else()
      set(ENABLE_UBSAN_MINIMAL_RUNTIME TRUE)
    endif()
    message("${fheserve_ENABLE_HARDENING} ${ENABLE_UBSAN_MINIMAL_RUNTIME} ${fheserve_ENABLE_SANITIZER_UNDEFINED}")
    fheserve_enable_hardening(fheserve_options ON ${ENABLE_UBSAN_MINIMAL_RUNTIME})
  endif()
endmacro()

macro(fheserve_local_options)
  if(PROJECT_IS_TOP_LEVEL)
    include(cmake/StandardProjectSettings.cmake)
  endif()

  add_library(fheserve_warnings INTERFACE)
  add_library(fheserve_options INTERFACE)

  include(cmake/CompilerWarnings.cmake)
  fheserve_set_project_warnings(
    fheserve_warnings
    ${fheserve_WARNINGS_AS_ERRORS}
    ""
    ""
    ""
    "")

  include(cmake/Linker.cmake)
  # Must configure each target with linker options, we're avoiding setting it globally for now

  if(NOT EMSCRIPTEN)
    include(cmake/Sanitizers.cmake)
    fheserve_enable_sanitizers(
      fheserve_options
      ${fheserve_ENABLE_SANITIZER_ADDRESS}
      ${fheserve_ENABLE_SANITIZER_LEAK}
      ${fheserve_ENABLE_SANITIZER_UNDEFINED}
      ${fheserve_ENABLE_SANITIZER_THREAD}
      ${fheserve_ENABLE_SANITIZER_MEMORY})
  endif()

  set_target_properties(fheserve_options PROPERTIES UNITY_BUILD ${fheserve_ENABLE_UNITY_BUILD})

  if(fheserve_ENABLE_PCH)
    target_precompile_headers(
      fheserve_options
      INTERFACE
      <vector>
      <string>
      <utility>)
  endif()

  if(fheserve_ENABLE_CACHE)
    include(cmake/Cache.cmake)
    fheserve_enable_cache()
  endif()

  include(cmake/StaticAnalyzers.cmake)
  if(fheserve_ENABLE_CLANG_TIDY)
    fheserve_enable_clang_tidy(fheserve_options ${fheserve_WARNINGS_AS_ERRORS})
  endif()

  if(fheserve_ENABLE_CPPCHECK)
    fheserve_enable_cppcheck(${fheserve_WARNINGS_AS_ERRORS} "" # override cppcheck options
    )
  endif()

  if(fheserve_ENABLE_COVERAGE)
    include(cmake/Tests.cmake)
    fheserve_enable_coverage(fheserve_options)
  endif()

  if(fheserve_WARNINGS_AS_ERRORS)
    check_cxx_compiler_flag("-Wl,--fatal-warnings" LINKER_FATAL_WARNINGS)
    if(LINKER_FATAL_WARNINGS)
      # This is not working consistently, so disabling for now
      # target_link_options(fheserve_options INTERFACE -Wl,--fatal-warnings)
    endif()
  endif()

  if(fheserve_ENABLE_HARDENING AND NOT fheserve_ENABLE_GLOBAL_HARDENING)
    include(cmake/Hardening.cmake)
    if(NOT SUPPORTS_UBSAN
       OR fheserve_ENABLE_SANITIZER_UNDEFINED
       OR fheserve_ENABLE_SANITIZER_ADDRESS
       OR fheserve_ENABLE_SANITIZER_THREAD
       OR fheserve_ENABLE_SANITIZER_LEAK)
      set(ENABLE_UBSAN_MINIMAL_RUNTIME FALSE)
    else()
      set(ENABLE_UBSAN_MINIMAL_RUNTIME TRUE)
    endif()
    fheserve_enable_hardening(fheserve_options OFF ${ENABLE_UBSAN_MINIMAL_RUNTIME})
  endif()

endmacro()
