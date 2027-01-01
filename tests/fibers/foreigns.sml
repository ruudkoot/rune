(* Foreign code among several workers (docs/runtime.md, What the workers
   share): one calls it at a time, for as long as the call takes, with what C
   calls back; and holds up nobody but who wants to call it too. A build
   without the foreign functions, or without a libc.so.6, has nothing to show. *)
structure R = RuneForeign
val there = R.available () andalso ((ignore (R.openLibrary "libc.so.6"); true) handle R.Error _ => false)
fun libc () = R.openLibrary "libc.so.6"
fun upto n = List.tabulate (n, fn i => i)
(* C's qsort of two, which calls f once *)
fun calling library f =
  let
    val sort = R.prepare {symbol = R.symbol (library, "qsort"), abi = 0, result = R.Void, arguments = [R.Pointer, R.UInt64, R.UInt64, R.Pointer]}
    val space = R.allocate 0w8
    val () = R.write (space, 0w0, "bbbbaaaa")
    val back = R.callback {abi = 0, result = R.SInt32, arguments = [R.Pointer, R.Pointer], failure = R.Default (R.Signed 0),
                           function = fn _ => (f (); R.Signed 0)}
  in fn () => ignore (R.invoke (sort, [R.Address (SOME space), R.Unsigned 0w2, R.Unsigned 0w4, R.Address (SOME back)])) end

(* While C's function has called back, the others spawn, wait, sleep and
   write: what runs there goes on once they have done so twenty times. *)
val rounds = Atomic.new 0 and over = Atomic.new false
val until = Time.+ (Runtime.clock (), Time.fromSeconds 60)
fun rest n = if Atomic.get rounds >= n orelse Fiber.workers () = 1 orelse Time.> (Runtime.clock (), until) then () else rest n
val ended : unit Fiber.wait = Fiber.wait ()
fun others () =
  if Atomic.get over then ignore (Fiber.unpark (ended, ()))
  else
    let
      val w : int Fiber.wait = Fiber.wait ()
      val _ = Fiber.spawn (fn () => ignore (Fiber.unpark (w, 1)))
      val n = Fiber.park w
      val () = OS.Process.sleep (Time.fromMicroseconds 100)
      val () = print ""
      val _ = OS.FileSys.fileSize "/dev/null"
    in ignore (Atomic.fetchAdd (rounds, n)); others () end
val () =
  if there then
    let val library = libc ()
    in
      ignore (Fiber.spawn others);
      calling library (fn () => rest (Atomic.get rounds + 20)) ();
      Atomic.set (over, true);
      Fiber.park ended
    end
  else ()
val () = print (if Time.> (Runtime.clock (), until) then "WRONG: nobody went on\n" else "the others go on while C has called back\n")

(* Calls of every kind at once: in place, with a callback that wants what the
   whole program has one of, and by a helper's thread, which end while another
   is calling. *)
val fibers = 12 and times = 40
val left = Atomic.new fibers and all : unit Fiber.wait = Fiber.wait ()
val right = Atomic.new 0
fun ends () = if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ()
fun count true = ignore (Atomic.fetchAdd (right, 1)) | count false = ()
val () =
  if there then
    let
      val library = libc ()
      val abs = R.prepare {symbol = R.symbol (library, "abs"), abi = 0, result = R.SInt32, arguments = [R.SInt32]}
      val wait = R.blocking (R.prepare {symbol = R.symbol (library, "usleep"), abi = 0, result = R.SInt32, arguments = [R.UInt32]})
      fun byte s = Word8.toInt (Byte.charToByte (String.sub (s, 0)))
      fun one i =
        case i mod 3 of
          0 => (fn k => count (byte (#bytes (R.invoke (abs, [R.Signed (Int64.fromInt (~k))]))) = k))
        | 1 => (fn _ => count (byte (#bytes (R.invoke (wait, [R.Unsigned 0w200]))) = 0))
        | _ =>
          let
            val called = ref 0
            val call = calling library (fn () => (OS.Process.sleep (Time.fromMicroseconds 50); print ""; called := !called + 1))
          in fn k => (call (); count (!called = k + 1)) end
      fun run i = let val call = one i in List.app call (upto times); ends () end
    in List.app (fn i => ignore (Fiber.spawn (fn () => run i))) (upto fibers); Fiber.park all end
  else Atomic.set (right, fibers * times)
val () = print (Int.toString (Atomic.get right) ^ " calls right of " ^ Int.toString (fibers * times) ^ "\n")
