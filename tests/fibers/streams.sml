(* The streams of the Basis Library and print on descriptors that are not
   ready (runtime/files.c, Writes that wait as their fiber alone): the fiber
   that writes or reads waits alone, and what the streams give is what they
   give where nothing else runs. The standard output is a pipe while a part
   runs whose other end the program reads itself. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
structure IO = Posix.IO
structure FS = Posix.FileSys
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun write (fd, s) = IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s))
(* two fibers that each write one thing and then read the other's: a call of
   the runtime between, so that of two workers' at least one sees both *)
fun met () = ignore ((_prim "fiber_stat" : int -> int) 0)
fun later f =
  let
    val got = ref NONE and who = ref NONE
    fun get () =
      case !got of
        SOME (SOME s) => s
      | SOME NONE => "WRONG: it raised"
      | NONE => let val w = Fiber.wait () in who := SOME w; met (); if isSome (!got) then () else Fiber.park w; get () end
  in
    ignore (Fiber.spawn (fn () =>
      let val s = SOME (f ()) handle _ => NONE
      in got := SOME s; met (); case !who of SOME w => ignore (Fiber.unpark (w, ())) | NONE => () end));
    get
  end

(* what is said is kept until the standard output is itself again *)
val said = ref ([] : string list)
fun say s = said := s :: !said
(* f with the standard output a pipe, whose other end it is given; what it
   leaves in the pipe is read to its end meanwhile *)
val itself = IO.dup FS.stdout
fun piped f =
  let
    val () = TextIO.flushOut TextIO.stdOut
    val {infd, outfd} = IO.pipe ()
    val () = IO.dup2 {old = outfd, new = FS.stdout}
    val () = IO.close outfd
    val () = f infd
    val () = TextIO.flushOut TextIO.stdOut
    val () = IO.dup2 {old = itself, new = FS.stdout}
  in IO.close infd end

fun pad (w, n) = StringCvt.padLeft #"0" w (Int.toString n)
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
fun lines s = String.tokens (fn c => c = #"\n") s

(* Fifty fibers, each of which writes four lines of 2,000 bytes by output or
   outputSubstr: more than a pipe holds. Each line has the number it was
   written as, so the pipe has them whole and in the order of the calls, none
   lost and none twice. Others run while they wait. *)
val () =
  piped (fn from =>
    let
      val written = ref 0 and ran = ref 0 and left = ref 50
      val fill = again ("abcdefghij", 1990)
      fun line k = let val n = !written in written := n + 1; pad (6, n) ^ " " ^ str (Char.chr (65 + k mod 26)) ^ fill ^ "\n" end
      fun writes (_, 4) = (left := !left - 1; TextIO.flushOut TextIO.stdOut)
        | writes (k, i) =
            (if k mod 2 = 0 then TextIO.output (TextIO.stdOut, line k) else TextIO.outputSubstr (TextIO.stdOut, Substring.full (line k));
             if i mod 2 = 1 then Fiber.yield () else (); writes (k, i + 1))
      val () = List.app (fn k => ignore (Fiber.spawn (fn () => writes (k, 0)))) (List.tabulate (50, fn k => k))
      val () = drain ()
      val waiting = !left
      val _ = Fiber.spawn (fn () => ran := !ran + 1)
      val () = drain ()
      val () = say ("a full pipe: " ^ Bool.toString (waiting > 0 andalso !written < 200) ^ ", another runs: " ^ Int.toString (!ran))
      fun take (n, got) = if n <= 0 then String.concat (List.rev got) else let val s = read (from, 10000) in take (n - size s, s :: got) end
      val got = lines (take (200 * 1999, []))
      fun good (_, []) = true
        | good (n, l :: ls) = size l = 1998 andalso String.isPrefix (pad (6, n) ^ " ") l andalso String.isSuffix fill l andalso good (n + 1, ls)
    in
      say ("lines: " ^ Int.toString (List.length got) ^ ", in order and whole: " ^ Bool.toString (good (0, got)))
    end)

(* one string that is larger than a pipe, others before and behind it, one
   character at a time too, and a flush that waits until all has gone *)
val () =
  piped (fn from =>
    let
      val big = again ("0123456789abcdef", 300000)
      val flushed = ref false
      val _ = Fiber.spawn (fn () => (print "first\n"; TextIO.output (TextIO.stdOut, big); flushed := true))
      val _ = Fiber.spawn (fn () => (TextIO.output (TextIO.stdOut, "\nsecond\n"); TextIO.output1 (TextIO.stdOut, #"x"); TextIO.output1 (TextIO.stdOut, #"\n")))
      val done = later (fn () => (TextIO.output (TextIO.stdOut, "third\n"); TextIO.flushOut TextIO.stdOut; "flushed"))
      val () = drain ()
      val before' = !flushed
      val whole = "first\n" ^ big ^ "\nsecond\nx\nthird\n"
      fun take (n, got) = if n <= 0 then String.concat (List.rev got) else let val s = read (from, 50000) in take (n - size s, s :: got) end
      val got = take (size whole, [])
    in say ("a large one: " ^ Bool.toString (got = whole) ^ ", waited: " ^ Bool.toString (not before') ^ ", " ^ done ()) end)

(* print, by the only fiber there is: it waits though no other is there to
   run meanwhile, and the file is never more than a buffer behind it *)
val () =
  let
    (* the primitive, which waits at the poll after it where TextIO.print
       waits before it returns *)
    val print = _prim "print" : string -> unit
    val out = IO.pipe () and told = IO.pipe ()
    (* (few and made before, so that a collection at each allocation is not the test) *)
    val n = 300
    val lines = Vector.tabulate (7, fn i => again (str (Char.chr (97 + i)), 999) ^ "\n")
    fun line i = Vector.sub (lines, i mod 7)
  in
    case Posix.Process.fork () of
      NONE =>
        (IO.dup2 {old = #outfd out, new = FS.stdout};
         List.app IO.close [#infd out, #outfd out, #infd told];
         let fun go i = if i = n then () else (print (line i); go (i + 1)) in go 0 end;
         ignore (write (#outfd told, "x"));
         TextIO.flushOut TextIO.stdOut;
         Posix.Process.exit 0w0)
    | SOME pid =>
        let
          val () = List.app IO.close [#outfd out, #outfd told]
          val desc = OS.IO.pollIn (valOf (OS.IO.pollDesc (FS.fdToIOD (#infd told))))
          val early = not (List.null (OS.IO.poll ([desc], SOME (Time.fromMilliseconds 300))))
          fun all got = case read (#infd out, 50000) of "" => String.concat (List.rev got) | s => all (s :: got)
          val whole = all [] = String.concat (List.tabulate (n, line))
        in
          ignore (Posix.Process.waitpid (Posix.Process.W_CHILD pid, []));
          List.app IO.close [#infd out, #infd told];
          say ("print, alone: " ^ (if early then "DID NOT WAIT" else "waits") ^ ", " ^ Bool.toString whole)
        end
  end

(* a stream on a file of its own: a pipe opened by its name *)
fun name fd = "/dev/fd/" ^ SysWord.fmt StringCvt.DEC (FS.fdToWord fd)
val () =
  let
    val p = IO.pipe ()
    val out = TextIO.openOut (name (#outfd p)) and inp = TextIO.openIn (name (#infd p))
    val () = List.app IO.close [#infd p, #outfd p]
    val n = 300 and tail = again (" and more", 360)
    fun writes i = if i = n then TextIO.closeOut out else (TextIO.output (out, "line " ^ Int.toString i ^ tail); TextIO.output1 (out, #"\n"); writes (i + 1))
    val _ = Fiber.spawn (fn () => writes 0)
    fun reads (i, ok) = case TextIO.inputLine inp of NONE => (i, ok) | SOME l => reads (i + 1, ok andalso l = "line " ^ Int.toString i ^ tail ^ "\n")
    val (k, ok) = reads (0, true)
  in TextIO.closeIn inp; say ("a file's stream: " ^ Int.toString k ^ " " ^ Bool.toString ok) end

(* and bytes, all at once *)
val () =
  let
    val p = IO.pipe ()
    val out = BinIO.openOut (name (#outfd p)) and inp = BinIO.openIn (name (#infd p))
    val () = List.app IO.close [#infd p, #outfd p]
    val v = Word8Vector.tabulate (90000, fn i => Word8.fromInt (i * 7 mod 251))
    val _ = Fiber.spawn (fn () => (BinIO.output1 (out, 0w7); BinIO.output (out, v); BinIO.output1 (out, 0w9); BinIO.closeOut out))
    val got = BinIO.inputAll inp
  in
    BinIO.closeIn inp;
    say ("bytes: " ^ Bool.toString (Word8Vector.length got = 90002 andalso Word8Vector.sub (got, 0) = 0w7 andalso Word8Vector.sub (got, 90001) = 0w9
                                    andalso Word8VectorSlice.vector (Word8VectorSlice.slice (got, 1, SOME 90000)) = v))
  end

(* two that read lines of one file: there is one read of it at a time, so
   what that brings is found by both, and none waits for more; and the end is
   told to both *)
val () =
  let
    val p = IO.pipe ()
    val h = valOf ((_prim "file_open" : string * int -> int option) (name (#infd p), 0))
    val () = IO.close (#infd p)
    fun line () = case (_prim "file_read_line" : int -> string option) h of SOME l => String.toString l | NONE => "the end"
    fun both () = let val a = later line val b = later line in drain (); fn () => a () ^ " " ^ b () end
    val first = both ()
    val _ = write (#outfd p, "one\ntw")
    val () = drain ()
    val _ = write (#outfd p, "o\nthree\n")
    val first = first ()
    val second = both ()
    val () = IO.close (#outfd p)
    val second = second ()
  in
    ignore ((_prim "file_close" : int -> bool) h);
    say ("two readers: " ^ first ^ ", " ^ second)
  end

(* the standard input: a question is seen before its answer is waited for,
   and the others run meanwhile, one of which answers *)
val () =
  let
    val input = IO.dup FS.stdin
    val p = IO.pipe ()
    val () = IO.dup2 {old = #infd p, new = FS.stdin}
    val () = IO.close (#infd p)
  in
    piped (fn from =>
      let
        val _ = Fiber.spawn (fn () =>
          let
            val q = read (from, 100)
            val _ = write (#outfd p, "Ada\n")
            val r = read (from, 100)
          in say ("asked: " ^ q ^ "/ " ^ String.toString r); ignore (write (#outfd p, "x\nrest")); IO.close (#outfd p) end)
        val () = TextIO.output (TextIO.stdOut, "name? ")   (* (which the stream keeps, as print would not) *)
        val name = TextIO.inputLine TextIO.stdIn
        val () = print ("hello " ^ getOpt (name, "nobody\n"))
        val c = TextIO.input1 TextIO.stdIn
        val rest = TextIO.inputAll TextIO.stdIn
      in say ("read: " ^ (case c of SOME c => str c | NONE => "none") ^ " " ^ String.toString rest) end);
    IO.dup2 {old = input, new = FS.stdin};
    IO.close input
  end

(* a read that fails is no end of the file, beside others too *)
val () =
  let
    val _ = Fiber.spawn (fn () => ())
    val got = later (fn () => TextIO.inputAll (TextIO.openIn ".") handle e => exnName e)
  in say ("a directory: " ^ got ()) end
val () = drain ()
val () = List.app (fn s => print (s ^ "\n")) (List.rev (!said))
val () = print (Int.toString (stat live) ^ " fiber is left, " ^ Int.toString (stat outside) ^ " waits\n")
