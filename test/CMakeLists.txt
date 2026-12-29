#--------------------------------------------------------
# CMake test driver for H5hut.
# The historical autotools test suite in this directory is not wired up
# here; only tests added for the CMake build live in this file.
#--------------------------------------------------------

#--------------------------------------------------------
# subfiling VFD smoke test: compiles against any parallel HDF5 >= 1.14
# and skips at runtime if HDF5 was built without subfiling support.
#--------------------------------------------------------
if (H5hut_PARALLEL_IO)
  add_executable (h5u_subfiling h5u_subfiling.c)
  target_link_libraries (h5u_subfiling H5hut::H5hut)

  if (MPIEXEC_EXECUTABLE)
    add_test (
      NAME h5u_subfiling
      COMMAND ${MPIEXEC_EXECUTABLE} ${MPIEXEC_NUMPROC_FLAG} 4
              $<TARGET_FILE:h5u_subfiling>)
  endif ()
endif ()

#--------------------------------------------------------
# end-to-end install / find_package / downstream-consumer test
#--------------------------------------------------------
add_subdirectory (install)
