(* A program that goes on behind the end of another, as one does that has loaded
   the units of another (Runtime.load), the epilogue that ends it among them: it
   has an end of its own. *)
fun say s = print (s ^ "\n")
val () = OS.Process.atExit (fn () => say "the first of the one before")
val () = OS.Process.atExit (fn () => (say "one that raises"; raise Fail "nobody hears"))
val () = OS.Process.atExit (fn () => OS.Process.atExit (fn () => say "WRONG: registered at the end"))
val () = say "ends"
(* what the epilogue does *)
val () = RuneExit.ended ()
val () = say "goes on"
(* nothing masks what comes behind that was not masked before, and what was is *)
val () = say ("masked: " ^ Bool.toString (Runtime.maskInterrupt true))
val () = RuneExit.ended ()
val () = say ("masked: " ^ Bool.toString (Runtime.maskInterrupt false))
val () = OS.Process.atExit (fn () => say "its own")
val _ = Unix.exit 0w3 : unit
val () = say "WRONG: after the exit"
