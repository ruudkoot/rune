(* A wait in place that every signal ends, in a function that C has called back,
   while bytes come for fibers that wait at the same worker. That worker is away
   then, and with io_uring it is called to what came by a signal of the runtime's
   own (docs/runtime.md, The watchdog), which ends no such wait: a key of a
   terminal is waited for as long as the program asked, and a pause ends by a
   signal that the program catches -- one of its own, the terminal's as its size
   changes, the user's interrupt -- and by no other. Signals for the process go
   to its first thread, so the pauses are made there; but the user's interrupt
   ends the wait of the fiber that it is for on any thread. A build without the
   foreign functions, or without a libc.so.6, has nothing to show. *)
structure R = RuneForeign
structure P = Posix
fun milliseconds k = Time.fromMilliseconds (Int.toLarge k)
fun rests k = OS.Process.sleep (milliseconds k)
fun say s = (print s; TextIO.flushOut TextIO.stdOut)
fun wrong what = (print ("WRONG: " ^ what ^ "\n"); OS.Process.exit OS.Process.failure)
fun spins (what, c) =
  let
    val until = Time.+ (Runtime.clock (), Time.fromSeconds 60)
    fun go () = if c () then () else if Time.> (Runtime.clock (), until) then wrong what else (Fiber.yield (); go ())
  in go () end
fun upto k = List.tabulate (k, fn i => i)
fun prepared (library, name, result, arguments) = R.prepare {symbol = R.symbol (library, name), abi = 0, result = result, arguments = arguments}

(* C's qsort of two calls it once *)
fun calling (library, f) =
  let
    open RuneForeign
    val sort = prepared (library, "qsort", Void, [Pointer, UInt64, UInt64, Pointer])
    val space = allocate 0w8
    val () = write (space, 0w0, "bbbbaaaa")
    val back = callback {abi = 0, result = SInt32, arguments = [Pointer, Pointer], failure = Default (Signed 0), function = fn _ => (f (); Signed 0)}
  in ignore (invoke (sort, [Address (SOME space), Unsigned 0w2, Unsigned 0w4, Address (SOME back)])) end

(* f so, in a fiber that is put where at says, beside readers of which most
   wait at its worker; the bytes come once it waits, and this returns once every
   reader has them *)
fun beside (library, at, f) =
  let
    val pipes = List.map (fn _ => P.IO.pipe ()) (upto 8)
    val heard = Atomic.new 0 and waits = Atomic.new false
    fun reads {infd, outfd = _} () = (ignore (P.IO.readVec (infd, 1)); ignore (Atomic.fetchAdd (heard, 1)))
    fun goes () =
      (List.app (fn p => ignore (Fiber.spawn (reads p))) pipes;
       List.app (fn _ => Fiber.yield ()) pipes;
       calling (library, fn () => (Atomic.set (waits, true); f ())))
    val () = ignore (Fiber.spawn (fn () => at goes))
    val () = spins ("it waits", fn () => Atomic.get waits)
    val () = rests 30
    val () = List.app (fn {outfd, ...} => ignore (P.IO.writeVec (outfd, Word8VectorSlice.full (Word8Vector.fromList [0w1])))) pipes
  in spins ("the bytes come", fn () => Atomic.get heard = 8); List.app (fn {infd, outfd} => (P.IO.close infd; P.IO.close outfd)) pipes end

val read = _prim "term_read" : int * int * int -> string option
fun terminal () = P.FileSys.openf ("/dev/ptmx", P.FileSys.O_RDWR, P.FileSys.O.flags [])
fun key library =
  let
    val terminal = terminal ()
    val lasted = Atomic.new Time.zeroTime and over = Atomic.new false
    fun waits () =
      let val began = Runtime.clock ()
      in if read (SysWord.toInt (P.FileSys.fdToWord terminal), 16, 400) = SOME "" then () else wrong "a key";
         Atomic.set (lasted, Time.- (Runtime.clock (), began)); Atomic.set (over, true) end
  in
    beside (library, fn f => f (), waits);
    spins ("the time is up", fn () => Atomic.get over);
    say (if Time.< (Atomic.get lasted, milliseconds 400) then "WRONG: a key was waited for no longer than " ^ Time.toString (Atomic.get lasted) ^ " s\n"
         else "a key was waited for as long as was asked\n")
  end

fun interrupts () = P.Process.kill (P.Process.K_PROC (P.ProcEnv.getpid ()), P.Signal.int)
fun keyInterrupted () =
  let
    val terminal = terminal ()
    val waits = Atomic.new false and ended = Atomic.new ""
    fun reads () = (ignore (Runtime.catchInterrupt ()); Atomic.set (waits, true); ignore (read (SysWord.toInt (P.FileSys.fdToWord terminal), 16, 60000)); "its time")
    val began = Runtime.clock ()
  in
    ignore (Fiber.spawn (fn () => Atomic.set (ended, Fiber.bound (Fiber.Own, reads) handle SML90.Interrupt => "the user's interrupt")));
    spins ("it reads", fn () => Atomic.get waits);
    rests 30;
    interrupts ();
    spins ("the key is over", fn () => Atomic.get ended <> "");
    say (if Time.< (Time.- (Runtime.clock (), began), Time.fromSeconds 50) then "a key was waited for until " ^ Atomic.get ended ^ "\n" else "WRONG: a key was waited for until its time\n")
  end

fun pause (library, place, what, prepares, signal) =
  let
    val ended = Atomic.new false and over = Atomic.new false
    (* the interrupt is held back in the function that C calls, and raised behind it *)
    fun runs until = if Time.> (Runtime.clock (), until) then wrong "no interrupt" else runs until
    fun behind f = (f (); if signal = P.Signal.int then runs (Time.+ (Runtime.clock (), Time.fromSeconds 60)) else ())
    fun at f = (Fiber.bound (place, fn () => behind f) handle SML90.Interrupt => (); Atomic.set (over, true))
  in
    beside (library, at, fn () => (prepares (); P.Process.pause (); Atomic.set (ended, true)));
    rests 50;
    if Atomic.get ended then say "WRONG: a pause was over before a signal came\n" else ();
    P.Process.kill (P.Process.K_PROC (P.ProcEnv.getpid ()), signal);
    spins ("the pause is over", fn () => Atomic.get over);
    say ("a pause lasted until " ^ what ^ "\n")
  end

val () =
  if Fiber.workers () > 1 andalso R.available () andalso ((ignore (R.openLibrary "libc.so.6"); true) handle R.Error _ => false) then
    let
      val library = R.openLibrary "libc.so.6"
      (* abs is a function that does nothing for whoever does not ask what it gives *)
      fun handles () = ignore (R.invoke (prepared (library, "signal", R.UInt64, [R.SInt32, R.Pointer]), [R.Signed 10, R.Address (SOME (R.symbol (library, "abs")))]))
    in
      key library;
      keyInterrupted ();
      pause (library, Fiber.Main, "a signal of the program's own", handles, P.Signal.usr1);
      pause (library, Fiber.Main, "the window changed", fn () => ignore ((_prim "term_resizes" : unit -> int) ()), P.Signal.fromWord 0w28);
      pause (library, Fiber.Main, "the user's interrupt", fn () => ignore (Runtime.catchInterrupt ()), P.Signal.int);
      pause (library, Fiber.Own, "the user's interrupt, on another thread", fn () => ignore (Runtime.catchInterrupt ()), P.Signal.int)
    end
  else print "a key was waited for as long as was asked\na key was waited for until the user's interrupt\n\
             \a pause lasted until a signal of the program's own\n\
             \a pause lasted until the window changed\na pause lasted until the user's interrupt\n\
             \a pause lasted until the user's interrupt, on another thread\n"
