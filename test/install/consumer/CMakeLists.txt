#--------------------------------------------------------
# consumer/CMakeLists.txt
#
# Dummy downstream project for the h5hut_install test: consumes the H5hut
# package installed into the staging prefix exactly as a third-party project
# would, and dumps the resolved package/library locations into the build dir
# where install_check.cmake verifies them.
#
# Note that PARALLEL_IO (compile definition) and MPI::MPI_C (link interface)
# must arrive through H5hut::H5hut; they are deliberately NOT set here.
#--------------------------------------------------------
cmake_minimum_required(VERSION 3.23)
project(H5hutConsumer LANGUAGES C)

# The install test points the consumer at the HDF5 that H5hut was built
# against; without it, an ambient environment (spack view etc.) could supply
# a different HDF5 than the one this H5hut needs. It is appended after the
# staging prefix so that the package under test keeps priority even when the
# HDF5 prefix also contains an H5hut installation.
if(H5HUT_HDF5_PREFIX)
  list(APPEND CMAKE_PREFIX_PATH "${H5HUT_HDF5_PREFIX}")
endif()

# Exercises the version file too.
find_package(H5hut 2.0 REQUIRED CONFIG)

add_executable(consumer main.c)
target_link_libraries(consumer PRIVATE H5hut::H5hut)

if(H5hut_PARALLEL_IO)
  # MPI must already be resolvable: H5hutConfig.cmake was required to find it
  # before the H5hut::H5hut target could be used.
  if(NOT TARGET MPI::MPI_C)
    message(FATAL_ERROR "H5hut package is parallel but MPI::MPI_C was not provided by it")
  endif()
endif()

# ---- verification data consumed by install_check.cmake -------------------------
set(_hdf5_include "${HDF5_INCLUDE_DIRS}")
if(NOT _hdf5_include)
  set(_hdf5_include "${HDF5_INCLUDE_DIR}")
endif()

file(WRITE "${CMAKE_BINARY_DIR}/consumer_info.cmake"
  "set(H5hut_DIR \"${H5hut_DIR}\")\n"
  "set(H5HUT_PARALLEL \"${H5hut_PARALLEL_IO}\")\n"
  "set(H5HUT_VERSION \"${H5hut_VERSION}\")\n"
  "set(H5HUT_HDF5_INCLUDE \"${_hdf5_include}\")\n")

# Actual library file behind the imported target, recorded at generate time so
# that generator expressions are evaluated.
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/consumer_targets.cmake"
  CONTENT "set(H5HUT_LIB \"$<TARGET_FILE:H5hut::H5hut>\")\n")
