(* The streams of the Basis Library where the fiber that waits in one is
   interrupted, by the alarm it has set (runtime/files.c): what it gave a file
   is written, once and whole; what it was to read is the next reader's; and
   those that wait beside it wait on. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
structure IO = Posix.IO
structure FS = Posix.FileSys
structure P = Posix.Process
fun read (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
fun write (fd, s) = IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes s))
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
fun take (fd, n, got) = if n <= 0 then String.concat (List.rev got) else let val s = read (fd, 50000) in take (fd, n - size s, s :: got) end
(* two fibers that each write one thing and then read the other's: a call of
   the runtime between, so that of two workers' at least one sees both *)
fun met () = ignore ((_prim "fiber_stat" : int -> int) 0)
fun apart f =
  let
    val got = ref NONE and who = ref NONE
    fun get () = case !got of SOME s => s | NONE => let val w = Fiber.wait () in who := SOME w; met (); if isSome (!got) then () else Fiber.park w; get () end
  in
    ignore (Fiber.spawn (fn () =>
      let val s = f () handle SML90.Interrupt => "interrupted" | e => exnName e
      in got := SOME s; met (); case !who of SOME w => ignore (Fiber.unpark (w, ())) | NONE => () end));
    get
  end
fun soon f = (ignore (P.alarm (Time.fromSeconds 1)); f ())
val said = ref ([] : string list)
fun say s = said := s :: !said
val () = say ("catches: " ^ Bool.toString (Runtime.catchInterrupt ()))

(* one that writes to a full pipe, and another behind it *)
val itself = IO.dup FS.stdout
val () =
  let
    val () = TextIO.flushOut TextIO.stdOut
    val {infd, outfd} = IO.pipe ()
    val () = IO.dup2 {old = outfd, new = FS.stdout}
    val () = IO.close outfd
    val big = again ("0123456789", 300000)
    val a = apart (fn () => soon (fn () => (TextIO.output (TextIO.stdOut, big); "printed")))
    val () = drain ()   (* (it has the stream, on any number of workers, before the next asks for it) *)
    val b = apart (fn () => (TextIO.output (TextIO.stdOut, "behind\n"); TextIO.flushOut TextIO.stdOut; "printed"))
    val () = drain ()
    val a = a ()
    val got = take (infd, size big + 7, [])
    val b = b ()
    val () = print "after\n"
    val () = TextIO.flushOut TextIO.stdOut
    val rest = read (infd, 100)
    val () = IO.dup2 {old = itself, new = FS.stdout}
  in
    IO.close infd;
    say ("a write: " ^ a ^ ", " ^ b ^ ", " ^ Bool.toString (got = big ^ "behind\n") ^ " " ^ String.toString rest)
  end

(* a read, alone: none is left behind that would take what comes later; and
   beside another, whose the line is then *)
val () =
  let
    val input = IO.dup FS.stdin
    val p = IO.pipe ()
    val () = IO.dup2 {old = #infd p, new = FS.stdin}
    val () = IO.close (#infd p)
    fun line () = case TextIO.inputLine TextIO.stdIn of SOME l => String.toString l | NONE => "the end"
    val a = apart (fn () => soon line)
    val a = a ()
    val waits = stat outside
    val _ = write (#outfd p, "for the next\n")
    val direct = read (FS.stdin, 4)
    val rest = line ()
  in
    say ("a read: " ^ a ^ ", " ^ Int.toString waits ^ " waits, " ^ direct ^ rest);
    IO.close (#outfd p);
    IO.dup2 {old = input, new = FS.stdin};
    IO.close input
  end
val () =
  let
    val p = IO.pipe ()
    val h = valOf ((_prim "file_open" : string * int -> int option) ("/dev/fd/" ^ SysWord.fmt StringCvt.DEC (FS.fdToWord (#infd p)), 0))
    val () = IO.close (#infd p)
    fun line () = case (_prim "file_read_line" : int -> string option) h of SOME l => String.toString l | NONE => "the end"
    val a = apart (fn () => soon line) and b = apart line
    val () = drain ()
    val a = a ()
    val _ = write (#outfd p, "for the other\n")
    val b = b ()
  in
    IO.close (#outfd p);
    ignore ((_prim "file_close" : int -> bool) h);
    say ("beside another: " ^ a ^ ", " ^ b)
  end

val () = drain ()   (* (one that has given its value may not have ended yet) *)
val () = List.app (fn s => print (s ^ "\n")) (List.rev (!said))
val () = print (Int.toString (stat live) ^ " fiber is left, " ^ Int.toString (stat outside) ^ " waits\n")
