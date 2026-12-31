(* The files of a program are one table: each of eight fibers writes a file of
   its own, reads it back and compares, over and over, while the others open
   and close theirs. *)
val fibers = 8 and rounds = 20
val wrong = Atomic.new 0 and over = Atomic.new 0
fun one id () =
  let
    val path = OS.FileSys.tmpName ()
    fun once j =
      let
        val text = "fiber " ^ Int.toString id ^ " round " ^ Int.toString j ^ "\n"
        val out = TextIO.openOut path
        val () = TextIO.output (out, text)
        val () = TextIO.closeOut out
        val inp = TextIO.openIn path
        val back = TextIO.inputAll inp
        val () = TextIO.closeIn inp
      in back = text end
    fun go 0 = ()
      | go j = (if once j handle _ => false then () else ignore (Atomic.fetchAdd (wrong, 1)); go (j - 1))
  in go rounds; OS.FileSys.remove path; ignore (Atomic.fetchAdd (over, 1)) end
val () = List.app (fn id => ignore (Fiber.spawn (one id))) (List.tabulate (fibers, fn id => id))
fun until () = if Atomic.get over < fibers then (Fiber.yield (); until ()) else ()
val () = until ()
val () = print ("files read back otherwise: " ^ Int.toString (Atomic.get wrong) ^ "\n")
