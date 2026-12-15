program test1
USE MPI
implicit none
integer :: ierr
print *, MPI_IN_PLACE
call MPI_INIT(ierr)
call MPI_FINALIZE(ierr)
end program
