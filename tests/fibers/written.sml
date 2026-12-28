(* What fibers write lies in the heap, and what goes to the file before it is
   written while another worker may collect: a string that has moved is
   written as it was (docs/runtime.md, In C). Every line here is made anew, of
   one letter over and over, and the file is a regular one, which makes nobody
   wait, so that its writes are done in place. *)
val opened = _prim "file_open" : string * int -> int option
val write = _prim "file_write" : int * string -> bool
val tried = _prim "file_try_write" : int * string -> int
val close = _prim "file_close" : int -> bool
val fibers = 4 and rounds = 100 and length = 300
fun line (k, n) =
  let val c = Char.chr (97 + (k * 7 + n) mod 26)
  in CharVector.tabulate (length, fn i => if i = length - 1 then #"\n" else c) end
(* f (k, n) for each round n of each fiber k, all of them over *)
fun all f =
  let
    val over = Atomic.new 0
    fun go (k, n) = if n = rounds then ignore (Atomic.fetchAdd (over, 1)) else (f (k, n); go (k, n + 1))
    fun until () = if Atomic.get over < fibers then (Fiber.yield (); until ()) else ()
  in
    List.app (fn k => ignore (Fiber.spawn (fn () => go (k, 0)))) (List.tabulate (fibers, fn k => k));
    until ()
  end
fun right l = size l = length andalso CharVector.all (fn c => c = String.sub (l, 0) orelse c = #"\n") l
fun lines (f, n, wrong) =
  case TextIO.inputLine f of
    NONE => (TextIO.closeIn f; Int.toString n ^ " lines, " ^ Int.toString wrong ^ " wrong")
  | SOME l => lines (f, n + 1, if right l then wrong else wrong + 1)
fun test (what, f) =
  let val path = OS.FileSys.tmpName ()
  in f path; print (what ^ ": " ^ lines (TextIO.openIn path, 0, 0) ^ "\n"); OS.FileSys.remove path end

val () = test ("a file of the VM's", fn path =>
  let val h = valOf (opened (path, 1))
  in all (fn at => ignore (write (h, line at))); ignore (close h) end)
(* one letter of a line waits in the file's buffer, and the rest is written
   without a wait: behind it *)
val () = test ("and what does not wait", fn path =>
  let
    val h = valOf (opened (path, 1))
    val held = Atomic.new false
    fun one at =
      let val l = line at
      in
        ignore (write (h, String.substring (l, 0, 1)));
        if tried (h, String.extract (l, 1, NONE)) = length - 1 then () else print "WRONG: not all of it\n"
      end
    fun alone f = if Atomic.exchange (held, true) then (Fiber.yield (); alone f) else (f (); Atomic.set (held, false))
  in all (fn at => alone (fn () => one at)); ignore (close h) end)
(* a stream has a buffer in the heap, which the VM writes *)
val () = test ("a stream", fn path =>
  let val f = TextIO.openOut path
  in all (fn (k, n) => (TextIO.output (f, line (k, n)); if n mod 3 = k mod 3 then TextIO.flushOut f else ())); TextIO.closeOut f end)
