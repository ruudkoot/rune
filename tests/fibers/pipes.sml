(* Descriptors (posix_read, posix_write; runtime/prims.c): a fiber that reads
   or writes one that is not ready waits alone. What the calls give is what
   they give in place: the bytes there are of a read, all bytes of a write,
   the end of a stream, and errors. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
structure IO = Posix.IO
structure FS = Posix.FileSys
fun write (fd, s) = IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s))
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun why f = (f ()) handle OS.SysErr (_, SOME e) => "error " ^ OS.errorName e | OS.SysErr (_, NONE) => "an error"
(* two fibers that each write one thing and then read the other's: a call of
   the runtime between, so that of two workers' at least one sees both *)
fun met () = ignore ((_prim "fiber_stat" : int -> int) 0)
(* f in a fiber of its own, and what waits for what it gives *)
fun later f =
  let
    val got = ref NONE and who = ref NONE
    fun get () = case !got of SOME s => s | NONE => let val w = Fiber.wait () in who := SOME w; met (); case !got of SOME s => s | NONE => Fiber.park w end
  in
    ignore (Fiber.spawn (fn () => let val s = why f in got := SOME s; met (); case !who of SOME w => ignore (Fiber.unpark (w, s)) | NONE => () end));
    get
  end
fun result f = later f ()

(* an echo through two pipes *)
val () =
  let
    val a = IO.pipe () and b = IO.pipe ()
    fun echo n = case read (#infd a, 100) of "" => (IO.close (#outfd b); IO.close (#infd a)) | s => (ignore (write (#outfd b, s ^ "!")); echo (n + 1))
    val _ = Fiber.spawn (fn () => echo 0)
    fun ask (0, n) = n
      | ask (k, n) = let val s = Int.toString k in ignore (write (#outfd a, s)); if read (#infd b, 100) = s ^ "!" then ask (k - 1, n + 1) else n end
    val n = ask (100, 0)
    val () = IO.close (#outfd a)
    val last = read (#infd b, 100)
  in IO.close (#infd b); say ("echoes: " ^ Int.toString n ^ ", and the end: " ^ Bool.toString (last = "")) end

(* a chain of ten fibers, each from one pipe to the next, and more bytes than
   all pipes hold; one of them writes while another of them reads *)
(* n bytes of a text said again and again, made of few objects *)
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val seed = CharVector.tabulate (997, fn i => Char.chr (97 + (i div 7 + i) mod 26))
fun text n = again (seed, n)
val bytes = 1500000
val () =
  let
    val pipes = List.tabulate (11, fn _ => IO.pipe ())
    fun copy (from, to) () = case read (from, 50000) of "" => (IO.close from; IO.close to) | s => (ignore (write (to, s)); copy (from, to) ())
    fun chain (p :: (q :: rest)) = (ignore (Fiber.spawn (copy (#infd p, #outfd q))); chain (q :: rest))
      | chain _ = ()
    val () = chain pipes
    val first = #outfd (hd pipes) and last = #infd (List.last pipes)
    val _ = Fiber.spawn (fn () => (if write (first, text bytes) = bytes then () else say "WRONG: not all written"; IO.close first))
    fun take got = case read (last, 65536) of "" => String.concat (List.rev got) | s => take (s :: got)
    val all = take []
  in IO.close last; say ("through ten: " ^ Int.toString (size all) ^ " " ^ Bool.toString (all = text bytes)) end

(* many readers of one pipe: each write goes to one of them, whole *)
val () =
  let
    val {infd, outfd} = IO.pipe ()
    val got = List.tabulate (20, fn _ => later (fn () => read (infd, 4)))
    val () = drain ()
    val held = stat outside
    val () = List.app (fn i => ignore (write (outfd, "n" ^ StringCvt.padLeft #"0" 3 (Int.toString i)))) (List.tabulate (20, fn i => i))
    fun put (s, []) = [s] | put (s, t :: ts) = if String.< (s, t) then s :: t :: ts else t :: put (s, ts)
    val all = List.foldl put [] (List.map (fn get => get ()) got)
  in
    IO.close infd; IO.close outfd;
    say (Int.toString held ^ " wait, and each has one: " ^ Bool.toString (all = List.tabulate (20, fn i => "n" ^ StringCvt.padLeft #"0" 3 (Int.toString i))))
  end

(* errors: of what is no descriptor, of one that cannot be read or written,
   of a pipe that nobody reads (the signal is not the matter here), of one
   that is closed while a fiber waits for it *)
val () =
  let
    val {infd, outfd} = IO.pipe ()
    val bad = FS.wordToFD (SysWord.fromInt 999)
  in
    say ("of none: " ^ result (fn () => read (bad, 1)) ^ ", " ^ result (fn () => Int.toString (write (bad, "x"))));
    say ("the wrong end: " ^ result (fn () => read (outfd, 1)) ^ ", " ^ result (fn () => Int.toString (write (infd, "x"))));
    let
      val get = later (fn () => read (infd, 1))
      val () = drain ()
    in IO.close infd; say ("closed: " ^ get ()) end;
    IO.close outfd
  end

(* the number of a descriptor that was closed is another's soon: what waited
   for the one says nothing of the other *)
val () =
  let
    fun round 0 = true
      | round n =
          let
            val p = IO.pipe ()
            val get = later (fn () => read (#infd p, 10))
            val () = drain ()
            val _ = write (#outfd p, "a")
            val a = get ()
            val get = later (fn () => read (#infd p, 10))
            val () = drain ()
            val () = IO.close (#infd p)
            val b = get ()
          in IO.close (#outfd p); a = "a" andalso b = "error badf" andalso round (n - 1) end
  in say ("again and again: " ^ Bool.toString (round 100)) end

(* dup2 onto a descriptor that a fiber reads closes that *)
val () =
  let
    val p = IO.pipe () and q = IO.pipe ()
    val get = later (fn () => read (#infd p, 10))
    val () = drain ()
    val () = IO.dup2 {old = #infd q, new = #infd p}
    val a = get ()
    val get = later (fn () => read (#infd p, 10))
    val () = drain ()
    val _ = write (#outfd q, "the new one's")
  in say ("dup2: " ^ a ^ ", " ^ get ()); List.app IO.close [#infd p, #outfd p, #infd q, #outfd q] end

(* a descriptor that the program asked not to wait does not *)
val () =
  let
    val {infd, outfd} = IO.pipe ()
    val () = IO.setfl (infd, IO.O.nonblock) and () = IO.setfl (outfd, IO.O.nonblock)
    val a = result (fn () => read (infd, 1))
    (* what there is room for, or on Windows none of it *)
    val b = case result (fn () => Bool.toString (write (outfd, text 1000000) < 1000000)) of "error again" => "true" | s => s
    fun fill n = if n = 0 then "WRONG: it holds all" else (ignore (write (outfd, text 4096)); fill (n - 1))
    val c = result (fn () => fill 1000)
  in IO.close infd; IO.close outfd; say ("not to wait: " ^ a ^ ", " ^ b ^ ", " ^ c) end

(* a file is read and written where it is, from its position on *)
val () =
  let
    val name = OS.FileSys.tmpName ()
    val fd = FS.openf (name, FS.O_RDWR, FS.O.trunc)
    val a = result (fn () => Int.toString (write (fd, "a file's bytes")))
    val _ = IO.lseek (fd, 0, IO.SEEK_SET)
    val b = result (fn () => read (fd, 6))
    val c = result (fn () => read (fd, 100))
    val d = result (fn () => read (fd, 100))
  in IO.close fd; OS.FileSys.remove name; say ("a file: " ^ a ^ " " ^ b ^ "," ^ c ^ "," ^ Bool.toString (d = "")) end

(* a read of nothing, and of more than there is *)
val () =
  let val {infd, outfd} = IO.pipe ()
      val _ = write (outfd, "abc")
      val a = result (fn () => Int.toString (size (read (infd, 0))))
      val b = result (fn () => read (infd, 1000000))
  in IO.close infd; IO.close outfd; say ("a read of nothing: " ^ a ^ ", of more: " ^ b) end
val () = drain ()
val () = say (Int.toString (stat live) ^ " fiber is left, " ^ Int.toString (stat outside) ^ " waits")
