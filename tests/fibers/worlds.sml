(* A program with fibers on several workers saves itself once they are over,
   and becomes that world again, as often as it likes (Runtime.save,
   Runtime.restore; docs/runtime.md, Workers): in each its workers run fibers
   that allocate, and what they work on is what the image had. *)
val file = OS.FileSys.tmpName ()
val kept = List.tabulate (100, fn i => Int.toString i)
fun crowd n =
  let
    val over = Atomic.new 0 and total = Atomic.new 0
    fun work 0 = 0 | work k = (List.foldl (fn (s, a) => a + size s) 0 (List.map (fn s => s ^ "!") kept) + work (k - 1)) mod 1000003
    fun one () = (ignore (Atomic.fetchAdd (total, work 3)); ignore (Atomic.fetchAdd (over, 1)))
    fun until () = if Atomic.get over < n then (Fiber.yield (); until ()) else ()
  in List.app (fn _ => ignore (Fiber.spawn one)) (List.tabulate (n, fn i => i)); until (); Atomic.get total = n * work 3 end
fun count path = let val inp = TextIO.openIn path val s = TextIO.inputAll inp in TextIO.closeIn inp; valOf (Int.fromString s) end
val counted = OS.FileSys.tmpName ()
fun put n = let val out = TextIO.openOut counted in TextIO.output (out, Int.toString n); TextIO.closeOut out end
(* a fiber that is over may be on its worker still: refused until it is not *)
fun again (_, 0) = raise Fail "refused to the last"
  | again (f, n) = f file handle OS.SysErr (_, SOME e) => if OS.errorName e = "busy" then (Fiber.yield (); again (f, n - 1)) else raise Fail "WRONG"
val () = put 0
val () = print ("before: " ^ Bool.toString (crowd 4) ^ "\n")
val () = case again (Runtime.save, 100000) of Runtime.Saved => print "saved\n" | Runtime.Restored => put (count counted + 1)
val n = count counted
val () = print ("world " ^ Int.toString n ^ ": " ^ Bool.toString (crowd 4) ^ "\n")
val () = if n < 3 then again (Runtime.restore, 100000) else ()
val () = List.app OS.FileSys.remove [file, counted]
