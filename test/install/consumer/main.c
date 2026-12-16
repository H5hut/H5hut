// -----------------------------------------------------------------------------
// consumer/main.c
//
// Dummy downstream project for the h5hut_install test. It consumes the
// installed H5hut package exactly the way a third-party project would:
// find_package(H5hut), link H5hut::H5hut, and exercise a parallel/serial
// particle write + read round trip.
//
// PARALLEL_IO is not defined here explicitly: it must arrive through the
// compile definitions of the imported H5hut::H5hut target, and MPI through
// its link interface. That propagation is part of what this test verifies.
// -----------------------------------------------------------------------------

#include <H5hut.h>

#include <stdio.h>
#include <stdlib.h>

#ifdef PARALLEL_IO
#  include <mpi.h>
#endif

#define NP_PER_RANK 8

static double
value (int rank, h5_size_t i) {
	return 1000.0 * rank + (double)i;
}

int
main (
	int argc,
	char* argv[]
	) {
	int rank = 0;
	int size = 1;

#ifdef PARALLEL_IO
	// MPI must be initialized before the first H5hut call: h5_initialize()
	// inside H5hut initializes MPI as a singleton when it is not up yet,
	// which would then make our own MPI_Init fail.
	// Use MPI_Init_thread with MPI_THREAD_MULTIPLE, like the subfiling
	// smoke test: when H5HUT_VFD=subfiling selects the subfiling VFD,
	// H5OpenFile requires that thread level.
	int provided = MPI_THREAD_SINGLE;
	if (MPI_Init_thread (&argc, &argv, MPI_THREAD_MULTIPLE, &provided) != MPI_SUCCESS)
		return 1;
	MPI_Comm comm = MPI_COMM_WORLD;
	MPI_Comm_rank (comm, &rank);
	MPI_Comm_size (comm, &size);
#endif

	h5_prop_t props = H5CreateFileProp ();
	if (props == (h5_prop_t)H5_ERR) {
		fprintf (stderr, "consumer: H5CreateFileProp failed\n");
		return 1;
	}

#ifdef PARALLEL_IO
	if (H5SetPropFileMPIOCollective (props, &comm) != H5_OK) {
		fprintf (stderr, "consumer: H5SetPropFileMPIOCollective failed\n");
		return 1;
	}
#endif

	const h5_int64_t offset = (h5_int64_t)rank * NP_PER_RANK;

	// --- write pass --------------------------------------------------------
	h5_file_t f = H5OpenFile ("consumer.h5part", H5_O_WRONLY, props);
	if (f == (h5_file_t)H5_ERR) {
		fprintf (stderr, "consumer: cannot open file for writing\n");
		return 1;
	}
	// H5PartSetNumParticles takes the per-rank (local) particle count;
	// H5hut sums the local counts across ranks to size the datasets.
	// Combined with the view below, each rank writes NP_PER_RANK items.
	if (H5PartSetNumParticles (f, NP_PER_RANK) != H5_OK ||
	    H5PartSetView (f, offset, offset + NP_PER_RANK - 1) != H5_OK) {
		fprintf (stderr, "consumer: setting view failed\n");
		return 1;
	}
	double data[NP_PER_RANK];
	for (h5_size_t i = 0; i < NP_PER_RANK; i++) data[i] = value (rank, i);
	if (H5PartWriteDataFloat64 (f, "x", data) != H5_OK) {
		fprintf (stderr, "consumer: write failed\n");
		return 1;
	}
	if (H5CloseFile (f) != H5_OK) {
		fprintf (stderr, "consumer: close after write failed\n");
		return 1;
	}

	// --- read pass ---------------------------------------------------------
	f = H5OpenFile ("consumer.h5part", H5_O_RDONLY, props);
	if (f == (h5_file_t)H5_ERR) {
		fprintf (stderr, "consumer: cannot open file for reading\n");
		return 1;
	}
	if (H5SetStep (f, 0) != H5_OK ||
	    H5PartSetView (f, offset, offset + NP_PER_RANK - 1) != H5_OK) {
		fprintf (stderr, "consumer: setting view for read failed\n");
		return 1;
	}
	double readback[NP_PER_RANK];
	if (H5PartReadDataFloat64 (f, "x", readback) != H5_OK) {
		fprintf (stderr, "consumer: read failed\n");
		return 1;
	}
	if (H5CloseFile (f) != H5_OK) {
		fprintf (stderr, "consumer: close after read failed\n");
		return 1;
	}
	if (H5CloseProp (props) != H5_OK) {
		fprintf (stderr, "consumer: H5CloseProp failed\n");
		return 1;
	}

	for (h5_size_t i = 0; i < NP_PER_RANK; i++) {
		if (readback[i] != value (rank, i)) {
			fprintf (stderr,
				 "consumer: rank %d item %llu: wrote %f, read %f\n",
				 rank,
				 (unsigned long long)i,
				 value (rank, i),
				 readback[i]);
#ifdef PARALLEL_IO
			MPI_Finalize ();
#endif
			return 1;
		}
	}

	if (rank == 0)
		printf ("consumer: round trip of %d item(s) per rank verified "
			"(PARALLEL_IO=%d)\n",
			NP_PER_RANK,
#ifdef PARALLEL_IO
			1
#else
			0
#endif
		);

#ifdef PARALLEL_IO
	MPI_Finalize ();
#endif
	return 0;
}
