program test2
implicit none
include 'mpif.h'
integer :: ierr
print *, MPI_IN_PLACE
call MPI_INIT(ierr)
call MPI_FINALIZE(ierr)
end program
