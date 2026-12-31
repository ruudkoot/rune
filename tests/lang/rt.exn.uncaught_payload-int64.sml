(* The Int64.int that an uncaught exception carries is printed as the number,
   where the value is a box of the heap as where it is not *)
exception Big of Int64.int
val () = raise Big (valOf Int64.minInt)
