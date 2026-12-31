(* The string that an uncaught exception carries is printed whole, past a NUL *)
val () = raise Fail "before\000after"
