(* A primitive that waits is called again once what it waited for is over, and
   raises then: a fiber reads from a pipe, and what comes finds no room in the
   heap, whose limit the options give (.vmargs). It is its own handler that
   takes the Size, with what the frame had. *)
exception Blocked and Refused
fun spawn (f : unit -> unit) = ignore ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked))
fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
val stat : int -> int = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (yield (); drain ()) else ()
(* and what waits for something outside *)
fun over () = if stat 1 + stat 10 > 0 then (yield (); over ()) else ()
val read = _prim "posix_read" : int * int -> string
val write = _prim "posix_write" : int * string -> int
fun ends () = let val {infd, outfd} = Posix.IO.pipe () in (Posix.FileSys.fdToWord infd, Posix.FileSys.fdToWord outfd) end
fun pair () = let val (i, out) = ends () in (SysWord.toInt i, SysWord.toInt out) end
val (from, to) = pair ()
val (some, more) = pair ()
val said = ref "nothing"
fun reads (fd, l : int list, x : real) =
  "read " ^ Int.toString (size (read (fd, 60000)))
  handle Size => "Size, beside " ^ Int.toString (foldl op+ 0 l) ^ " " ^ Real.toString (x * 2.0)
val () = spawn (fn () => said := reads (from, List.tabulate (20, fn k => k), 1.25))
val () = drain ()
(* a page at a time: where the system has no pwritev2 (under qemu) a pipe that
   is given more takes a page, the writer waits, and the reader goes on with
   that page, which there is room for *)
val page = CharVector.tabulate (4096, fn k => chr (k mod 256))
fun pages (_, 0) = () | pages (fd, n) = (ignore (write (fd, page)); pages (fd, n - 1))
(* room that is given back, for what is printed *)
val spare = ref (CharVector.tabulate (8000, fn _ => #"s"))
fun fill l = let val s = (pages (more, 12); read (some, 60000)) in fill (s :: l) end handle Size => l
val kept = fill []
val () = spare := ""
val () = pages (to, 15)
val () = over ()
val () = print (!said ^ "\n")
val () = print ("filled: " ^ Bool.toString (length kept > 20) ^ "\n")
