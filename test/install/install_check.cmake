#--------------------------------------------------------
# install_check.cmake
#
# Script-mode driver for the h5hut_install ctest entry. Invoked from
# test/install/CMakeLists.txt as
#
#   cmake -DH5HUT_SOURCE_DIR=<src> -DH5HUT_BINARY_DIR=<build> \
#         -DH5HUT_CONSUMER_SRC=<dir> -DH5HUT_TEST_STAGE=<dir> \
#         [-DH5HUT_PARALLEL_IO=<bool>] [-DH5HUT_MPIEXEC=<path>] \
#         [-DH5HUT_BUILD_TYPE=<type>] -P install_check.cmake
#
# Steps:
#   1. install the build tree into a throwaway staging prefix
#   2. check the install manifest
#   3. configure + build a dummy downstream consumer (find_package(H5hut))
#   4. assert the consumer resolved H5hut from the staging prefix and picked
#      up no build-tree paths
#   5. run the consumer (1 rank; 2 ranks for parallel builds)
#--------------------------------------------------------
cmake_minimum_required(VERSION 3.23)

# ---- required arguments --------------------------------------------------------
foreach(_var IN ITEMS H5HUT_SOURCE_DIR H5HUT_BINARY_DIR H5HUT_CONSUMER_SRC H5HUT_TEST_STAGE)
  if(NOT DEFINED ${_var})
    message(FATAL_ERROR "h5hut_install: -D${_var}=<...> is required")
  endif()
endforeach()

# Config forwarded from the ctest entry ($<CONFIG>). Empty when the parent
# build has no build type; single-config generators ignore --config anyway.
set(_config_args "")
if(H5HUT_CONFIG)
  set(_config_args "--config" "${H5HUT_CONFIG}")
endif()

if(NOT EXISTS "${H5HUT_BINARY_DIR}/CMakeCache.txt")
  message(FATAL_ERROR "h5hut_install: ${H5HUT_BINARY_DIR} is not a configured CMake build tree")
endif()

set(_stage "${H5HUT_TEST_STAGE}")
set(_consumer_build "${_stage}/consumer-build")
set(_log_file "${H5HUT_TEST_STAGE}/install-check.log")
file(REMOVE_RECURSE "${_stage}")
file(MAKE_DIRECTORY "${_stage}" "${_consumer_build}")

# h5hut_step(NAME <label> COMMAND <cmd...> [WORKING_DIRECTORY <dir>] [ALLOW_FAIL])
#
# Runs a command, appends its output to the log, and aborts with the output
# tail if the command fails (unless ALLOW_FAIL is given).
function(h5hut_step)
  cmake_parse_arguments(STEP "ALLOW_FAIL" "NAME;WORKING_DIRECTORY" "COMMAND" ${ARGN})
  if(STEP_WORKING_DIRECTORY)
    set(_wd WORKING_DIRECTORY "${STEP_WORKING_DIRECTORY}")
  else()
    set(_wd "")
  endif()
  execute_process(
    COMMAND ${STEP_COMMAND}
    ${_wd}
    RESULT_VARIABLE _rc
    OUTPUT_VARIABLE _out
    ERROR_VARIABLE _out
    TIMEOUT 1200)
  file(APPEND "${_log_file}" "=== ${STEP_NAME} (exit code ${_rc}) ===\n${_out}\n")
  if(NOT _rc EQUAL 0 AND NOT STEP_ALLOW_FAIL)
    string(REGEX REPLACE "\n" "\n  " _tail "${_out}")
    message(FATAL_ERROR
      "h5hut_install: step '${STEP_NAME}' failed (exit ${_rc}).\n  ${_tail}\nFull log: ${_log_file}")
  endif()
  if(NOT _rc EQUAL 0)
    message(WARNING "h5hut_install: step '${STEP_NAME}' failed (exit ${_rc}); continuing")
  endif()
endfunction()

# h5hut_expect(<description> <ok-var>)
#
# <ok-var> must name a variable whose value is TRUE or FALSE (pre-evaluated by
# the caller, since a path is never a truthy if() value).
function(h5hut_expect DESCRIPTION OK_VAR)
  if(NOT "${${OK_VAR}}")
    message(FATAL_ERROR "h5hut_install: FAILED check: ${DESCRIPTION}\nFull log: ${_log_file}")
  endif()
  message(STATUS "h5hut_install: OK - ${DESCRIPTION}")
endfunction()

# ---- 1. build (only if needed) and install into a staging prefix ---------------

file(GLOB_RECURSE _h5hut_libs LIST_DIRECTORIES FALSE "${H5HUT_BINARY_DIR}/libH5hut.*"
                                                   "${H5HUT_BINARY_DIR}/*/libH5hut.*")
list(FILTER _h5hut_libs EXCLUDE REGEX "/_deps/")
list(FILTER _h5hut_libs EXCLUDE REGEX "/stage/")

if(NOT _h5hut_libs)
  # No artifacts: the build is mandatory (fresh build tree).
  h5hut_step(NAME "build H5hut"
    COMMAND "${CMAKE_COMMAND}" --build "${H5HUT_BINARY_DIR}" ${_config_args})
else()
  # Artifacts exist: rebuild if possible, but a stale/cross-runner build tree
  # (dead compiler/ninja paths in the cache) must not fail the test on a
  # separate test runner - the existing artifacts are what the install needs.
  h5hut_step(NAME "build H5hut"
    COMMAND "${CMAKE_COMMAND}" --build "${H5HUT_BINARY_DIR}" ${_config_args}
    ALLOW_FAIL)
endif()

h5hut_step(NAME "install H5hut"
  COMMAND "${CMAKE_COMMAND}" --install "${H5HUT_BINARY_DIR}"
          --prefix "${_stage}" ${_config_args})

# ---- 2. manifest ----------------------------------------------------------------
#
# The install destinations are passed in from the parent build so that
# non-standard layouts (e.g. Debian multiarch lib/x86_64-linux-gnu) are
# checked where the files actually are, not where they usually land.
set(_libdir "${H5HUT_INSTALL_LIBDIR}")
set(_includedir "${H5HUT_INSTALL_INCLUDEDIR}")
if(NOT _libdir)
  set(_libdir "lib")
endif()
if(NOT _includedir)
  set(_includedir "include")
endif()

set(_ok FALSE)
if(EXISTS "${_stage}/${_includedir}/H5hut.h")
  set(_ok TRUE)
endif()
h5hut_expect("public headers installed under ${_includedir}/" _ok)

file(GLOB _manifest_libs "${_stage}/${_libdir}/lib[Hh]5[Hh]ut.*")
if(NOT _manifest_libs)
  # Fallback for unusual layouts (e.g. absolute or arch-injected libdir).
  file(GLOB_RECURSE _manifest_libs LIST_DIRECTORIES FALSE
    "${_stage}/lib*/lib[Hh]5[Hh]ut.*")
endif()
list(LENGTH _manifest_libs _nlibs)
set(_ok FALSE)
if(_nlibs GREATER 0)
  set(_ok TRUE)
endif()
h5hut_expect("H5hut library installed (${_manifest_libs})" _ok)

file(GLOB _manifest_cfg "${_stage}/${_libdir}/cmake/H5hut/H5hutConfig.cmake")
if(NOT _manifest_cfg)
  file(GLOB_RECURSE _manifest_cfg LIST_DIRECTORIES FALSE
    "${_stage}/H5hutConfig.cmake")
endif()
list(LENGTH _manifest_cfg _ncfg)
set(_ok FALSE)
if(_ncfg EQUAL 1)
  set(_ok TRUE)
endif()
h5hut_expect("H5hutConfig.cmake installed exactly once (found ${_ncfg})" _ok)

# ---- 3. configure + build the downstream consumer -------------------------------

# Tools are resolved at test-run time; the parent build tree's compiler is
# preferred (same ABI as the installed library) when it exists on this runner.
set(_consumer_c_compiler "")
file(STRINGS "${H5HUT_BINARY_DIR}/CMakeCache.txt" _lines REGEX "^CMAKE_C_COMPILER:")
if(_lines)
  list(GET _lines -1 _line)
  string(REGEX REPLACE "^CMAKE_C_COMPILER:[^=]*=" "" _cached_cc "${_line}")
  if(EXISTS "${_cached_cc}")
    set(_consumer_c_compiler "${_cached_cc}")
  endif()
endif()

set(_cfg_args
  "${CMAKE_COMMAND}"
  -S "${H5HUT_CONSUMER_SRC}"
  -B "${_consumer_build}"
  -DCMAKE_PREFIX_PATH=${_stage})
# Point the consumer at the HDF5 this build used, so it cannot silently pick
# up a different one from the ambient environment.
if(H5HUT_HDF5_PREFIX)
  list(APPEND _cfg_args "-DH5HUT_HDF5_PREFIX=${H5HUT_HDF5_PREFIX}")
endif()
if(_consumer_c_compiler)
  list(APPEND _cfg_args -DCMAKE_C_COMPILER=${_consumer_c_compiler})
endif()
if(H5HUT_BUILD_TYPE)
  list(APPEND _cfg_args -DCMAKE_BUILD_TYPE=${H5HUT_BUILD_TYPE})
endif()

h5hut_step(NAME "configure consumer" COMMAND ${_cfg_args})
h5hut_step(NAME "build consumer"
  COMMAND "${CMAKE_COMMAND}" --build "${_consumer_build}" ${_config_args})

# ---- 4. assertions --------------------------------------------------------------

set(_info_file "${_consumer_build}/consumer_info.cmake")
set(_targets_file "${_consumer_build}/consumer_targets.cmake")
if(NOT EXISTS "${_info_file}" OR NOT EXISTS "${_targets_file}")
  message(FATAL_ERROR
    "h5hut_install: consumer did not produce verification files\nFull log: ${_log_file}")
endif()
include("${_info_file}")
include("${_targets_file}")

cmake_path(IS_PREFIX _stage "${H5hut_DIR}" _ok)
h5hut_expect("find_package(H5hut) resolved H5hut_DIR inside the install tree (${H5hut_DIR})"
  _ok)

set(_ok FALSE)
if(EXISTS "${H5HUT_LIB}")
  cmake_path(IS_PREFIX _stage "${H5HUT_LIB}" _ok)
endif()
h5hut_expect("H5hut::H5hut library lives inside the install tree (${H5HUT_LIB})" _ok)
if(NOT EXISTS "${H5HUT_LIB}")
  message(FATAL_ERROR
    "h5hut_install: H5hut::H5hut points at missing file ${H5HUT_LIB}\nFull log: ${_log_file}")
endif()

set(_ok TRUE)
if(H5HUT_PARALLEL)
  set(_ok FALSE)
endif()
if(H5HUT_PARALLEL_IO)
  set(_ok FALSE)
  if(H5HUT_PARALLEL)
    set(_ok TRUE)
  endif()
  h5hut_expect("consumer saw the parallel build configuration (PARALLEL_IO)" _ok)
else()
  h5hut_expect("consumer saw the serial build configuration" _ok)
endif()

# The consumer must have resolved the same HDF5 package this build used.
if(H5HUT_HDF5_PREFIX AND H5HUT_HDF5_INCLUDE)
  list(REMOVE_ITEM H5HUT_HDF5_INCLUDE "")
  list(GET H5HUT_HDF5_INCLUDE 0 _hdf5_inc)
  set(_ok FALSE)
  if(EXISTS "${_hdf5_inc}")
    cmake_path(IS_PREFIX H5HUT_HDF5_PREFIX "${_hdf5_inc}" _ok)
  endif()
  h5hut_expect(
    "consumer resolved the HDF5 this build used (${_hdf5_inc} under ${H5HUT_HDF5_PREFIX})"
    _ok)
endif()

# The consumer must not be fed anything from the parent build tree or from
# FetchContent (_deps) directories. References to the staging prefix are
# legitimate (that is the package under test); everything else from the build
# tree is a leak. Scan whichever compile/link description files the generator
# produced (Ninja: build.ninja; Makefiles: flags.make / link.txt).
set(_leak_files "${_consumer_build}/build.ninja")
file(GLOB_RECURSE _gen_files LIST_DIRECTORIES FALSE
  "${_consumer_build}/CMakeFiles/*/flags.make"
  "${_consumer_build}/CMakeFiles/*/link.txt")
list(APPEND _leak_files ${_gen_files})
string(REGEX REPLACE "([.${}()*+?|^\\\\])" "\\\\\\1" _build_dir_re "${H5HUT_BINARY_DIR}")
set(_leaked "")
foreach(_f IN LISTS _leak_files)
  if(NOT EXISTS "${_f}")
    continue()
  endif()
  file(STRINGS "${_f}" _hits REGEX "/_deps/|${_build_dir_re}/")
  foreach(_hit IN LISTS _hits)
    # References to the staging prefix (which lives inside the parent build
    # tree) are legitimate - that is the package under test. Strip them and
    # re-check the remainder of the line.
    string(REPLACE "${_stage}/" "" _hit_clean "${_hit}")
    if(_hit_clean MATCHES "/_deps/|${_build_dir_re}/")
      list(APPEND _leaked "${_f}: ${_hit}")
    endif()
  endforeach()
endforeach()
if(_leaked)
  string(REGEX REPLACE ";" "\n  " _leaked_fmt "${_leaked}")
  message(FATAL_ERROR
    "h5hut_install: consumer build inputs reference the parent build tree:\n  ${_leaked_fmt}\n"
    "Full log: ${_log_file}")
endif()
set(_ok TRUE)
h5hut_expect("consumer compile/link inputs contain no build-tree or FetchContent paths" _ok)

# ---- 5. run the consumer ---------------------------------------------------------

set(_consumer_exe "${_consumer_build}/consumer")
if(NOT EXISTS "${_consumer_exe}")
  file(GLOB _consumer_exe "${_consumer_build}/*/consumer")
  if(NOT _consumer_exe)
    message(FATAL_ERROR "h5hut_install: consumer executable was not produced\n"
      "Full log: ${_log_file}")
  endif()
  list(GET _consumer_exe 0 _consumer_exe)
endif()

set(_scratch "${_consumer_build}/run")
file(MAKE_DIRECTORY "${_scratch}")

# 1 rank always; a parallel build is additionally exercised with 2 ranks.
if(H5HUT_MPIEXEC AND EXISTS "${H5HUT_MPIEXEC}")
  set(_mpiexec "${H5HUT_MPIEXEC}")
else()
  find_program(_mpiexec NAMES mpiexec mpirun)
endif()

h5hut_step(NAME "run consumer (1 rank)"
  WORKING_DIRECTORY "${_scratch}"
  COMMAND "${_consumer_exe}")

if(H5HUT_PARALLEL_IO AND _mpiexec)
  h5hut_step(NAME "run consumer (2 ranks)"
    WORKING_DIRECTORY "${_scratch}"
    COMMAND "${_mpiexec}" -n 2 "${_consumer_exe}")
endif()

message(STATUS "h5hut_install: PASSED (staging: ${_stage}, log: ${_log_file})")
