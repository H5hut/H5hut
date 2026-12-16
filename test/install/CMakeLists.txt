#--------------------------------------------------------
# End-to-end install / find_package / downstream-consumer test.
#
# Registered as ctest test 'h5hut_install' (label: install). The driver
# (install_check.cmake):
#
#   1. installs this build tree into a throwaway staging prefix
#      (cmake --install --prefix; the build tree is never touched)
#   2. checks the install manifest (headers, library, package files)
#   3. configures and builds a dummy downstream consumer project that uses
#      find_package(H5hut) the way any external project would
#   4. asserts that the consumer resolved H5hut from the staging prefix and
#      that no compile/link input leaks from the parent build tree
#   5. runs the consumer at 1 (and, for parallel builds, 2) MPI ranks
#
# This is what catches the failure modes seen downstream: package files
# installed where find_package cannot find them, missing HDF5/MPI
# dependencies in the link interface, parallel/serial HDF5 mismatches, and
# build-tree paths leaking into the exported package.
#--------------------------------------------------------
set(H5HUT_INSTALL_TEST_STAGE "${CMAKE_CURRENT_BINARY_DIR}/stage")

# The test relies on `cmake --install --prefix <stage>` relocating the
# installation. That only works for relative install destinations: an
# absolute destination ignores the prefix, and the install would write into
# the real configured location (possibly overwriting an existing
# installation) instead of the disposable stage. Skip the test rather than
# risk that. Covers all destinations the install rules use.
foreach(_h5hut_dest_var
    CMAKE_INSTALL_LIBDIR CMAKE_INSTALL_INCLUDEDIR
    CMAKE_INSTALL_BINDIR CMAKE_INSTALL_DATADIR)
  if(IS_ABSOLUTE "${${_h5hut_dest_var}}")
    message(STATUS "h5hut_install: skipped (absolute ${_h5hut_dest_var} "
      "cannot be relocated into the staging prefix)")
    return()
  endif()
endforeach()

# The test installs the build tree and consumes the installed package; when
# the embedding superproject opted out of H5hut's install rules there is no
# package to test.
if(NOT H5hut_ENABLE_INSTALL)
  return()
endif()

# HDF5 used by this build, so the driver can point the consumer at the same
# package. Without this, a consumer running in an environment that carries a
# different HDF5 (e.g. a spack view with a parallel HDF5) would silently
# configure against the wrong one - the mismatch the H5hutConfig consistency
# check exists to catch, and which this test must not trip over itself.
set(H5HUT_HDF5_PREFIX "")
set(H5HUT_HDF5_INCLUDE "")
if(H5hut_HDF5_TARGET)
  get_target_property(_hdf5_incdirs ${H5hut_HDF5_TARGET} INTERFACE_INCLUDE_DIRECTORIES)
  foreach(_d IN LISTS _hdf5_incdirs)
    if(_d MATCHES "^\\$<")
      continue()
    endif()
    if(NOT H5HUT_HDF5_INCLUDE)
      set(H5HUT_HDF5_INCLUDE "${_d}")
      cmake_path(GET _d PARENT_PATH H5HUT_HDF5_PREFIX)
    endif()
  endforeach()
elseif(HDF5_INCLUDE_DIRS)
  list(GET HDF5_INCLUDE_DIRS 0 H5HUT_HDF5_INCLUDE)
  cmake_path(GET H5HUT_HDF5_INCLUDE PARENT_PATH H5HUT_HDF5_PREFIX)
endif()

# The driver is invoked through a plain `cmake` command name rather than
# ${CMAKE_COMMAND}: that bakes the configure-time absolute cmake path into
# CTestTestfile, which breaks on CI systems where the test stage runs in a
# different environment (e.g. a uenv build stage and a baremetal test stage).
# ctest resolves a plain name from PATH at run time.
add_test(
  NAME h5hut_install
  COMMAND cmake
    -DH5HUT_SOURCE_DIR:PATH=${H5hut_SOURCE_DIR}
    -DH5HUT_BINARY_DIR:PATH=${CMAKE_BINARY_DIR}
    -DH5HUT_CONSUMER_SRC:PATH=${CMAKE_CURRENT_SOURCE_DIR}/consumer
    -DH5HUT_TEST_STAGE:PATH=${H5HUT_INSTALL_TEST_STAGE}
    -DH5HUT_PARALLEL_IO:BOOL=${H5hut_PARALLEL_IO}
    -DH5HUT_MPIEXEC:FILEPATH=${MPIEXEC_EXECUTABLE}
    -DH5HUT_HDF5_PREFIX:PATH=${H5HUT_HDF5_PREFIX}
    -DH5HUT_HDF5_INCLUDE:PATH=${H5HUT_HDF5_INCLUDE}
    -DH5HUT_BUILD_TYPE:STRING=${CMAKE_BUILD_TYPE}
    -DH5HUT_CONFIG:STRING=$<CONFIG>
    -DH5HUT_INSTALL_LIBDIR:STRING=${CMAKE_INSTALL_LIBDIR}
    -DH5HUT_INSTALL_INCLUDEDIR:STRING=${CMAKE_INSTALL_INCLUDEDIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/install_check.cmake)

set_tests_properties(h5hut_install PROPERTIES
  TIMEOUT 900
  RUN_SERIAL TRUE
  LABELS "install")
