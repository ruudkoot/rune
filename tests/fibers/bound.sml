(* A fiber bound to a thread (Fiber.bound; docs/runtime.md, A fiber of one
   thread): it is on that one before and after whatever it waits for, while
   others that are bound to nothing go from worker to worker. The thread's
   number is what the system says it is, asked by a foreign call; a value that a
   library keeps for each thread is a key's of the threads' own library. With
   one worker there is one thread. A build without the foreign functions has
   nothing to show. Named libc.so.6, so for this system alone. *)
structure R = RuneForeign
structure P = Posix
val n = Fiber.workers ()
val there = R.available ()
fun upto k = List.tabulate (k, fn i => i)
fun milliseconds k = Time.fromMilliseconds (Int.toLarge k)
fun say (what, wrong) = print (Int.toString wrong ^ " wrong: " ^ what ^ "\n")

(* k fibers that do f i, and how many of them gave false *)
fun all (k, f) =
  let
    val left = Atomic.new k and wrong = Atomic.new 0 and w : unit Fiber.wait = Fiber.wait ()
    fun one i () =
      (if f i then () else ignore (Atomic.fetchAdd (wrong, 1)); if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (w, ())) else ())
  in List.app (fn i => ignore (Fiber.spawn (one i))) (upto k); Fiber.park w; Atomic.get wrong end

fun number bytes = CharVector.foldr (fn (c, m) => 256 * m + Char.ord c) 0 (String.substring (bytes, 0, 4))
type calls = {thread : unit -> int, waiting : unit -> int, reads : P.IO.file_desc -> int, make : unit -> unit, set : int -> unit, get : unit -> int}
fun calls () : calls =
  let
    val library = R.openLibrary "libc.so.6"
    fun prepared (name, result, arguments) = R.prepare {symbol = R.symbol (library, name), abi = 0, result = result, arguments = arguments}
    val gettid = prepared ("gettid", R.SInt32, [])
    val waits = R.blocking gettid
    val create = prepared ("pthread_key_create", R.SInt32, [R.Pointer, R.Pointer])
    val set = prepared ("pthread_setspecific", R.SInt32, [R.UInt32, R.UInt64])
    val get = prepared ("pthread_getspecific", R.UInt64, [R.UInt32])
    val read = R.blocking (prepared ("read", R.SInt64, [R.SInt32, R.Pointer, R.UInt64]))
    val key = R.allocate 0w8 and byte = R.allocate 0w8
    fun it () = R.Unsigned (Word64.fromInt (number (R.read (key, 0w0, 4))))
  in
    {thread = fn () => number (#bytes (R.invoke (gettid, []))), waiting = fn () => number (#bytes (R.invoke (waits, []))),
     reads = fn d => number (#bytes (R.invoke (read, [R.Signed (Int64.fromLarge (SysWord.toLargeInt (P.FileSys.fdToWord d))), R.Address (SOME byte), R.Unsigned 0w1]))),
     make = fn () => ignore (R.invoke (create, [R.Address (SOME key), R.Address NONE])),
     set = fn v => ignore (R.invoke (set, [it (), R.Unsigned (Word64.fromInt v)])),
     get = fn () => number (#bytes (R.invoke (get, [it ()])))}
  end
fun process () = SysWord.toInt (P.Process.pidToWord (P.ProcEnv.getpid ()))

(* what a fiber may wait for, and what may wake it: another fiber, which is
   bound to nothing or to the first thread, a time, bytes of a pipe, a lock and
   its turn; and it computes past the end of a turn *)
fun waits i =
  let
    val {infd, outfd} = P.IO.pipe ()
    val byte = Word8VectorSlice.full (Word8Vector.fromList [0w7])
    fun woken by = let val w = Fiber.wait () in ignore (Fiber.spawn (fn () => by (fn () => ignore (Fiber.unpark (w, ()))))); Fiber.park w end
    fun fib k = if k < 2 then k else fib (k - 1) + fib (k - 2)
  in
    [fn () => woken (fn wake => wake ()),
     fn () => woken (fn wake => Fiber.bound (Fiber.Main, wake)),
     fn () => woken (fn wake => (OS.Process.sleep (milliseconds 1); wake ())),
     fn () => OS.Process.sleep (Time.fromMicroseconds 300),
     fn () => (ignore (Fiber.spawn (fn () => ignore (P.IO.writeVec (outfd, byte)))); ignore (P.IO.readVec (infd, 1))),
     Fiber.yield,
     fn () => print "",
     fn () => ignore (OS.FileSys.fileSize "/dev/null"),
     fn () => if i = 0 then ignore (fib 27) else (),
     fn () => (P.IO.close infd; P.IO.close outfd)]
  end

(* of two that are bound to threads of their own, and are there both before
   either does it and until both have *)
fun together f =
  let
    fun meeting () =
      let val here = Atomic.new 0
          val {infd, outfd} = P.IO.pipe ()
      in
        fn () =>
          if Atomic.fetchAdd (here, 1) = 1 then (ignore (P.IO.writeVec (outfd, Word8VectorSlice.full (Word8Vector.fromList [0w7]))); P.IO.close outfd)
          else (ignore (P.IO.readVec (infd, 1)); P.IO.close infd)
      end
    val begins = meeting () and ends = meeting ()
  in all (2, fn i => Fiber.bound (Fiber.Own, fn () => (begins (); f i before ends ()))) end

(* the status of a child that does f, which exits as it says *)
fun child f =
  case P.Process.fork () of
    NONE => (ignore (OS.Process.exit (if f () then OS.Process.success else OS.Process.failure) : unit) handle _ => P.Process.exit 0w9)
  | SOME pid => (case P.Process.waitpid (P.Process.W_CHILD pid, []) of
                   (_, P.Process.W_EXITED) => ()
                 | _ => print "WRONG: a child\n")

(* A child has one thread, whichever of the parent's made it, and goes on with
   it. First, since a process that has foreign code's resources makes none; the child
   may have its own. *)
fun forks () =
  let
    fun goes_on () = (OS.Process.sleep (milliseconds 1); Fiber.yield (); all (3, fn _ => (Fiber.yield (); true)) = 0)
    fun first () = not there orelse #thread (calls ()) () = process ()
  in
    List.app (fn p => Fiber.bound (p, fn () => child (fn () => goes_on () andalso first () andalso goes_on ()))) [Fiber.Own, Fiber.Main];
    child (fn () => goes_on () andalso Fiber.bound (Fiber.Own, goes_on) andalso Fiber.bound (Fiber.Main, fn () => goes_on () andalso first ()));
    (* one that is bound again in it, and one from which the child ends *)
    Fiber.bound (Fiber.Own, fn () => child (fn () => Fiber.bound (Fiber.Own, goes_on)));
    child (fn () => Fiber.bound (Fiber.Own, fn () => (ignore (goes_on ()); OS.Process.exit OS.Process.success)));
    print "the children end\n"
  end
val () = forks ()

fun shows ({thread, waiting, reads, make, set, get} : calls) =
  let
    val () = say ("the first thread, by whom it is bound to", all (4 * n, fn i =>
               Fiber.bound (Fiber.Main, fn () => List.all (fn f => (f (); thread () = process ())) (waits i))))
    val () = say ("a thread of its own", all (2 * n + 2, fn i =>
               Fiber.bound (Fiber.Own, fn () =>
                 let val mine = thread () in (n = 1 orelse mine <> process ()) andalso List.all (fn f => (f (); thread () = mine)) (waits i) end)))
    val threads = Array.array (2, 0)
    val () = say ("two at once have two", together (fn i => (Array.update (threads, i, thread ()); true))
                                          + (if n = 1 orelse Array.sub (threads, 0) <> Array.sub (threads, 1) then 0 else 1))
    val () = make ()
    val () = say ("each its thread's value", together (fn i =>
               List.all (fn k => (set (10 * i + k + 1); n = 1 orelse (List.app (fn f => f ()) (waits 1); get () = 10 * i + k + 1))) (upto 5)))
    val () = say ("a call that is declared to wait is on the thread too", all (2 * n, fn i =>
               Fiber.bound (if i mod 2 = 0 then Fiber.Own else Fiber.Main, fn () => List.all (fn _ => waiting () = thread ()) (upto 10))))
    (* a byte that another writes once it has made a call of its own, which the one that waits in C for it is not to hold up *)
    val () = say ("such a call holds up no other fiber's", all (2, fn i =>
               n = 1 orelse List.all (fn _ =>
                 let
                   val {infd, outfd} = P.IO.pipe ()
                   val _ = Fiber.spawn (fn () =>
                             (OS.Process.sleep (milliseconds 1); ignore (thread ());
                              ignore (P.IO.writeVec (outfd, Word8VectorSlice.full (Word8Vector.fromList [0w7])))))
                 in
                   Fiber.bound (if i = 0 then Fiber.Own else Fiber.Main, fn () => reads infd = 1) before (P.IO.close infd; P.IO.close outfd)
                 end) (upto 10)))
    (* one after another, more than there may be at once; what ends one *)
    val () = say ("they come and go", all (2, fn _ =>
               List.all (fn k => (Fiber.bound (Fiber.Own, fn () => (Fiber.yield (); if k mod 3 = 0 then raise Fail "" else k)) handle Fail _ => k) = k) (upto 200)))
    val () = say ("one that no one wakes any more goes with its thread", all (4, fn _ =>
               (List.app (fn _ => ignore (Fiber.spawn (fn () => Fiber.bound (Fiber.Own, fn () => Fiber.park (Fiber.wait ()))))) (upto 5);
                OS.Process.sleep (milliseconds 5); Runtime.collect (); true)))
    val () = say ("an interrupt finds it there", all (4, fn i =>
               let
                 val w : int Fiber.wait = Fiber.wait () and it = Fiber.self ()
                 val _ = Fiber.spawn (fn () => (OS.Process.sleep (milliseconds i); Fiber.interrupt it))
               in Fiber.bound (if i mod 2 = 0 then Fiber.Own else Fiber.Main, fn () => (Fiber.park w; false)) handle SML90.Interrupt => true end))
  in
    List.app (fn p => ignore (Fiber.spawn (fn () => Fiber.bound (p, fn () => (OS.Process.sleep (Time.fromSeconds 100)))))) [Fiber.Own, Fiber.Main, Fiber.Own];
    OS.Process.sleep (milliseconds 2)
  end
val () =
  if there then shows (calls ())
  else List.app (fn s => say (s, 0))
    ["the first thread, by whom it is bound to",
     "a thread of its own",
     "two at once have two",
     "each its thread's value",
     "a call that is declared to wait is on the thread too",
     "such a call holds up no other fiber's",
     "they come and go",
     "one that no one wakes any more goes with its thread",
     "an interrupt finds it there"]
