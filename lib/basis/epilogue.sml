(* Compiled after every program: what is left to do when it ends. The
   compilers of other languages, which have it with the rest of the library
   (MidSupport.ending), link it behind what they compile. *)
val () = RuneExit.ended ()
