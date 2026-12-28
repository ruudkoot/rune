(* What the collector keeps of a frame that waits for a call, in the world of
   an image that a program takes in its own place (Runtime.restore): as in the
   world before (dead-roots.sml, which says what is kept and why). The loop
   that runs goes on there and is not entered again, so that whatever it gives
   the runtime as it is entered has to go along (runtime/image.c, vm_become);
   once what is live in a frame did not, and everything was kept from then on.
   tests/runner/oracles.sml (register) runs this at every tier. *)
fun many (0, acc) = acc
  | many (n, acc) = many (n - 1, n :: acc)
fun liveNow 0 = (Runtime.collect (); #live (Runtime.stats ()))
  | liveNow n = liveNow (n - 1)
fun say l = if l < 1000000 then "dropped" else "kept"
fun deadBefore 0 = []
  | deadBefore k =
      let val xs = many (100000, [])
          val n = length xs
          val l = liveNow 3
      in (Int.toString n ^ " " ^ say l) :: deadBefore (k - 1) end
fun liveAfter 0 = []
  | liveAfter k =
      let val xs = many (100000, [])
          val l = liveNow 3
      in (Int.toString (length xs) ^ " " ^ say l) :: liveAfter (k - 1) end
fun both what = print (what ^ ": " ^ String.concatWith ", " (deadBefore 1 @ liveAfter 1) ^ "\n")

val () = both "before"
val image = OS.FileSys.tmpName ()
val () = case Runtime.save image of
           Runtime.Saved => (print "saved\n"; Runtime.restore image)
         | Runtime.Restored => (OS.FileSys.remove image; print "restored\n")
val () = both "after"
