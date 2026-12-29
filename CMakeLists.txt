cmake_minimum_required(VERSION 3.23)

#--------------------------------------------------------
# Project
#--------------------------------------------------------
project(
  H5hut 
  VERSION 2.0.0
  LANGUAGES C
)

cmake_policy(SET CMP0074 NEW)

#--------------------------------------------------------
# options
#--------------------------------------------------------
option(H5hut_WITH_MPI "Enable Parallel IO support" ON)
option(H5hut_WITH_FORTRAN "Enable fortran support, currently unimplemented" OFF)
option(H5hut_WITH_TESTS "Build the H5hut test programs" OFF)
option(H5hut_ENABLE_INSTALL "Generate install rules (superprojects embedding H5hut may turn this off)" ON)

#--------------------------------------------------------
# dependencies
#--------------------------------------------------------
# HDF5: try the HDF5 package config first (prefix installs, spack), falling
# back to CMake's FindHDF5 module (e.g. distributions without a CMake
# package). Module mode alone is not reliable for prefix-installed HDF5: its
# heuristics regularly find the headers but not the libraries. A superproject
# that already found HDF5 is honoured.
if(NOT HDF5_FOUND AND NOT TARGET HDF5::HDF5 AND NOT TARGET hdf5::hdf5)
  find_package(HDF5 COMPONENTS C CONFIG QUIET)
  if(NOT HDF5_FOUND)
    find_package(HDF5 REQUIRED COMPONENTS C MODULE)
  endif()
endif()

# Parallel capability of the HDF5 in use. The variable name depends on how
# HDF5 was found and on its version (HDF5 2.x publishes HDF5_PROVIDES_PARALLEL,
# the 1.x package config uses HDF5_ENABLE_PARALLEL and the FindHDF5 module
# reports HDF5_IS_PARALLEL), so accept all of them.
set(H5hut_HDF5_PARALLEL OFF)
foreach(_h5hut_hdf5_parallel_var HDF5_ENABLE_PARALLEL HDF5_IS_PARALLEL HDF5_PROVIDES_PARALLEL)
  if(${_h5hut_hdf5_parallel_var})
    set(H5hut_HDF5_PARALLEL ON)
    break()
  endif()
endforeach()
unset(_h5hut_hdf5_parallel_var)

if(H5hut_HDF5_PARALLEL)
  find_package(MPI REQUIRED COMPONENTS C)
endif()

#--------------------------------------------------------
# Source files
#--------------------------------------------------------
set(H5hut_SRCS
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5t_model.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5_attachments.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5_syscall.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5_err.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5t_store.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_adjacencies_tetm.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_core.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_model_tetm.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_retrieve_tetm.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5_hdf5.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5_qsort.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5_lustre.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5_io.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5_fcmp.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_access_trim.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_store_trim.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5_qsort_r.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_core_tetm.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_ref_elements.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_adjacencies_trim.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_retrieve_trim.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_store_tetm.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_access_tetm.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5_hsearch.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5_maps.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_io_trim.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_model_trim.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_io_tetm.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/private/h5t_core_trim.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5b_attribs.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5b_model.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5_log.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5_init.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5t_map.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5t_retrieve.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5t_octree.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5b_io.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5_model.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5u_io.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5u_model.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5t_io.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5t_adjacencies.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5_file.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5t_tags.c
  ${CMAKE_CURRENT_SOURCE_DIR}/src/h5core/h5_attribs.c
)

set(PUBLIC_INCLUDE  src/include)
set(PRIVATE_INCLUDE src/h5core)

file(GLOB_RECURSE PUBLIC_HDRS  ${PUBLIC_INCLUDE}/*.h)
file(GLOB_RECURSE PRIVATE_HDRS ${PRIVATE_INCLUDE}/*.h)

#--------------------------------------------------------
# define library
#--------------------------------------------------------
add_library(H5hut ${H5hut_SRCS})
add_library(H5hut::H5hut ALIAS H5hut)

#--------------------------------------------------------
# immediate dependencies
#--------------------------------------------------------
# Use a namespaced HDF5 target when one is available. Prefer HDF5::HDF5
# (the aggregate target FindHDF5 provides): it carries the complete
# dependency list (zlib, libaec, ...), while the per-library targets may
# not. The link dependency is guarded with $<BUILD_INTERFACE:> so the
# exported target never references a target that only exists in this build
# scope: H5hutConfig.cmake resolves the HDF5 dependency for consumers
# instead (see cmake/h5hut_config.cmake.in).
set(H5hut_HDF5_TARGET "")
foreach(_h5hut_hdf5_target
    HDF5::HDF5 hdf5::hdf5-shared hdf5::hdf5-static hdf5-shared hdf5-static hdf5::hdf5)
  if(TARGET ${_h5hut_hdf5_target})
    set(H5hut_HDF5_TARGET ${_h5hut_hdf5_target})
    break()
  endif()
endforeach()
unset(_h5hut_hdf5_target)

if(H5hut_HDF5_TARGET)
  target_link_libraries(H5hut PUBLIC $<BUILD_INTERFACE:${H5hut_HDF5_TARGET}>)
elseif(HDF5_LIBRARIES)
  target_link_libraries(H5hut PUBLIC $<BUILD_INTERFACE:${HDF5_LIBRARIES}>)
  if(HDF5_INCLUDE_DIRS)
    # Build-tree only: exported include paths pointing into this build's
    # HDF5 prefix would break relocated installations (nonexistent path).
    target_include_directories(H5hut SYSTEM PUBLIC
      $<BUILD_INTERFACE:${HDF5_INCLUDE_DIRS}>)
  endif()
else()
  message(FATAL_ERROR "HDF5 was found, but neither a target nor libraries were provided")
endif()

#--------------------------------------------------------
# Subfiling capability of the HDF5 in use.
#
# H5hut's subfiling code paths are compiled in when the HDF5 headers
# define H5_HAVE_SUBFILING_VFD; the symbols they reference end up in
# libH5hut even when an application never requests the subfiling VFD, so
# static consumers must be linked against a subfiling-enabled HDF5. This
# is detected the same way the compiler sees it: from H5_HAVE_SUBFILING_VFD
# in the HDF5 headers (the HDF5 package config's
# HDF5_ENABLE_SUBFILING_VFD is used as a fast path when available). The
# result is exported through H5hutConfig.cmake.
#--------------------------------------------------------
set(H5hut_WITH_SUBFILING OFF)
if(HDF5_ENABLE_SUBFILING_VFD)
  set(H5hut_WITH_SUBFILING ON)
else()
  set(_h5hut_hdf5_incdirs ${HDF5_INCLUDE_DIRS})
  if(H5hut_HDF5_TARGET)
    get_target_property(_h5hut_target_incdirs ${H5hut_HDF5_TARGET}
      INTERFACE_INCLUDE_DIRECTORIES)
    list(APPEND _h5hut_hdf5_incdirs ${_h5hut_target_incdirs})
    unset(_h5hut_target_incdirs)
  endif()
  foreach(_h5hut_incdir IN LISTS _h5hut_hdf5_incdirs)
    if(NOT EXISTS "${_h5hut_incdir}/H5pubconf.h")
      continue()
    endif()
    file(READ "${_h5hut_incdir}/H5pubconf.h" _h5hut_pubconf)
    if(_h5hut_pubconf MATCHES "#define H5_HAVE_SUBFILING_VFD")
      set(H5hut_WITH_SUBFILING ON)
    endif()
    break()
  endforeach()
  unset(_h5hut_pubconf)
  unset(_h5hut_incdir)
  unset(_h5hut_hdf5_incdirs)
endif()

#--------------------------------------------------------
# Parallel compilation settings
#--------------------------------------------------------
# Parallel I/O follows the HDF5 in use: H5hut's parallel code paths need an
# MPI-enabled HDF5, so PARALLEL_IO is enabled whenever HDF5 is parallel, even
# if H5hut_WITH_MPI was not requested. The definition is PUBLIC: consumers
# compile against the same API variant as the library they link.
set(H5hut_PARALLEL_IO OFF)
if(H5hut_HDF5_PARALLEL)
  set(H5hut_PARALLEL_IO ON)
  if(NOT H5hut_WITH_MPI)
    message(STATUS "HDF5 is parallel: MPI support enabled although H5hut_WITH_MPI is OFF")
  endif()
  target_compile_definitions(H5hut PUBLIC PARALLEL_IO)
  target_link_libraries(H5hut PUBLIC MPI::MPI_C)
else()
  if(H5hut_WITH_MPI)
    message(WARNING
      "H5hut_WITH_MPI is ON, but the HDF5 found is serial (or its parallel capability "
      "could not be determined). Building without parallel I/O. Install a parallel HDF5, "
      "or point HDF5_DIR / CMAKE_PREFIX_PATH at one.")
  else()
    message(STATUS "Serial HDF5 found, parallel IO will not be enabled")
  endif()
endif()

#--------------------------------------------------------
# API compatibility setting, support 1.12 onwards
#--------------------------------------------------------
if ("${HDF5_VERSION}" VERSION_GREATER_EQUAL 1.12)
  target_compile_definitions(H5hut PUBLIC H5_USE_120_API)
endif()

#--------------------------------------------------------
# Install destinations
# (needed here because the exported include directory must match the
# directory the headers are installed to)
#--------------------------------------------------------
include(GNUInstallDirs)

#--------------------------------------------------------
# Includes, configuration headers
#--------------------------------------------------------
target_include_directories(H5hut
  PRIVATE ${PRIVATE_INCLUDE} ${CMAKE_CURRENT_BINARY_DIR}
  PUBLIC
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/${PUBLIC_INCLUDE}>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>  # <prefix>/<includedir>
)

#--------------------------------------------------------
# tests
#--------------------------------------------------------
if (H5hut_WITH_TESTS)
  enable_testing()
  add_subdirectory(test)
endif()
target_sources(H5hut
  PUBLIC
      FILE_SET public_headers
      TYPE HEADERS
      BASE_DIRS ${PUBLIC_INCLUDE}
      FILES ${PUBLIC_HDRS})

#--------------------------------------------------------
# Make sure static lib can be linked into dynamic one
#--------------------------------------------------------
set_property(TARGET H5hut PROPERTY POSITION_INDEPENDENT_CODE ON)

#--------------------------------------------------------
# Generate config.h
#--------------------------------------------------------
configure_file(
  ${CMAKE_CURRENT_SOURCE_DIR}/cmake/config.h.in.cmake 
  ${CMAKE_CURRENT_BINARY_DIR}/config.h)

#--------------------------------------------------------
# Install rules
#--------------------------------------------------------
include(CMakePackageConfigHelpers)

# Package files live in their own directory so find_package(H5hut) locates
# them via the standard <prefix>/lib*/cmake/H5hut/ search path.
set(H5hut_INSTALL_CMAKEDIR "${CMAKE_INSTALL_LIBDIR}/cmake/H5hut")

# Configuration exported to consumers through H5hutConfig.cmake.
set(H5hut_HDF5_VERSION "${HDF5_VERSION}")

configure_package_config_file(
  ${CMAKE_CURRENT_SOURCE_DIR}/cmake/h5hut_config.cmake.in
  ${CMAKE_CURRENT_BINARY_DIR}/H5hutConfig.cmake
    INSTALL_DESTINATION ${H5hut_INSTALL_CMAKEDIR})

write_basic_package_version_file(
    ${CMAKE_CURRENT_BINARY_DIR}/H5hutConfigVersion.cmake
    VERSION ${PROJECT_VERSION}
    COMPATIBILITY SameMajorVersion)

if (H5hut_ENABLE_INSTALL)
  install(TARGETS H5hut
          EXPORT  h5hut-targets
          LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
          ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
          RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
          FILE_SET public_headers DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})

  install(EXPORT h5hut-targets
      FILE h5hut-targets.cmake
      NAMESPACE H5hut::
      DESTINATION ${H5hut_INSTALL_CMAKEDIR})

  install(
      FILES
          ${CMAKE_CURRENT_BINARY_DIR}/H5hutConfig.cmake
          ${CMAKE_CURRENT_BINARY_DIR}/H5hutConfigVersion.cmake
      DESTINATION
          ${H5hut_INSTALL_CMAKEDIR})

  install(
      FILES "${PROJECT_SOURCE_DIR}/license.txt"
      DESTINATION ${CMAKE_INSTALL_DATADIR}/h5hut
      COMPONENT license
  )
endif()

#--------------------------------------------------------
# Build-tree package: lets consumers use find_package(H5hut) directly against
# this build directory (H5hut_DIR=<build-dir> or CMAKE_PREFIX_PATH). Used by
# the install test and useful for superprojects that manage installation
# themselves.
#--------------------------------------------------------
if(H5hut_ENABLE_INSTALL)
  export(EXPORT h5hut-targets
      NAMESPACE H5hut::
      FILE "${CMAKE_CURRENT_BINARY_DIR}/h5hut-targets.cmake")
else()
  # No install(EXPORT) was generated: create the export set inline.
  export(TARGETS H5hut
      NAMESPACE H5hut::
      FILE "${CMAKE_CURRENT_BINARY_DIR}/h5hut-targets.cmake")
endif()

