(* The watchdog (docs/runtime.md, The watchdog): a worker that is in a call of
   foreign code, or waits for one, does not hear of what the fibers that ran on
   it wait for, and another does so in its place. All workers but one call
   C's read of a pipe in which there is nothing, not declared `blocking`. Until
   they are done bytes come for the fibers that read, times for those that
   sleep, and an interrupt for some, and the descriptors are closed: all of it with
   the calls still under way. Once the last worker runs the while, and once it
   sleeps; and once more with nothing to come but times, to workers that were away
   before. A build without the foreign functions, or without a
   libc.so.6, has nothing to show. *)
structure R = RuneForeign
val n = Fiber.workers ()
fun upto k = List.tabulate (k, fn i => i)
val byte = Word8VectorSlice.full (Word8Vector.fromList [0w1])
fun ends () = let val {infd, outfd} = Posix.IO.pipe () in (infd, outfd) end
fun writes fd = ignore (Posix.IO.writeVec (fd, byte))
fun milliseconds k = Time.fromMilliseconds (Int.toLarge k)
fun wrong what = (print ("WRONG: " ^ what ^ "\n"); OS.Process.exit OS.Process.failure)
(* until it is so, on this worker, which runs meanwhile *)
fun spins (what, c) =
  let
    val until = Time.+ (Runtime.clock (), Time.fromSeconds 60)
    fun go () = if c () then () else if Time.> (Runtime.clock (), until) then wrong what else (Fiber.yield (); go ())
  in go () end
fun passes ms = let val at = Time.+ (Runtime.clock (), milliseconds ms) in spins ("time", fn () => Time.> (Runtime.clock (), at)) end

fun round (library, sleeps, reads') =
  let
    val read = R.prepare {symbol = R.symbol (library, "read"), abi = 0, result = R.SInt64, arguments = [R.SInt32, R.Pointer, R.UInt64]}
    val (readers, cut) = if reads' then (List.map (fn _ => ends ()) (upto (n + 2)), List.map (fn _ => ends ()) (upto n)) else ([], [])
    val (empty, full) = ends () and sleepers = if reads' then 2 * n else 16 * n
    val waiting = Atomic.new 0 and right = Atomic.new 0 and calls = Atomic.new 0 and returned = Atomic.new 0
    val all : unit Fiber.wait = Fiber.wait ()
    val fibers = length readers + length cut + sleepers
    val left = Atomic.new (fibers + 3 * (n - 1))
    fun over ok = (if ok then ignore (Atomic.fetchAdd (right, 1)) else ();
                   if Atomic.fetchAdd (left, ~1) = 1 then ignore (Fiber.unpark (all, ())) else ())
    fun waits f = Fiber.spawn (fn () => (List.app (fn _ => OS.Process.sleep (milliseconds 1)) (upto 3); ignore (Atomic.fetchAdd (waiting, 1)); over (f ())))
    fun reads fd = Word8Vector.length (Posix.IO.readVec (fd, 1)) = 1
    val _ = List.map (fn (i, _) => waits (fn () => reads i)) readers
    val _ = List.map (fn i => waits (fn () => (OS.Process.sleep (milliseconds (150 + 10 * (i mod 32))); true))) (upto sleepers)
    val stopped = List.map (fn (i, _) => waits (fn () => (ignore (reads i); false) handle SML90.Interrupt => true)) cut
    val () = spins ("the fibers wait", fn () => Atomic.get waiting = fibers)
    val () = passes 20
    (* each with fibers of its own that are ready as it goes *)
    fun calls' space () =
      let
        val () = List.app (fn _ => ignore (Fiber.spawn (fn () => over true))) (upto 3)
        val () = ignore (Atomic.fetchAdd (calls, 1))
        val _ = R.invoke (read, [R.Signed (Int64.fromLarge (SysWord.toLargeInt (Posix.FileSys.fdToWord empty))), R.Address (SOME space), R.Unsigned 0w1])
      in ignore (Atomic.fetchAdd (returned, 1)) end
    val () = List.app (fn space => ignore (Fiber.spawn (calls' space))) (List.map (fn _ => R.allocate 0w8) (upto (n - 1)))
    val () = spins ("all are in C", fn () => Atomic.get calls = n - 1)
    val () = passes 30
    val () = List.app (fn (_, out) => writes out) readers
    val () = List.app Fiber.interrupt stopped
    val () = if sleeps then () else spins ("what the others' fibers wait for is heard", fn () => Atomic.get left = 0)
    val () = Fiber.park all
    val () = List.app (fn (i, out) => (Posix.IO.close i; Posix.IO.close out)) (readers @ cut)
    val () = if Atomic.get returned = 0 then () else wrong "a call has come back"
    val () = print (Int.toString (fibers + 3 * (n - 1) - Atomic.get right) ^ " of all went wrong while the others were in C\n")
    val () = List.app (fn _ => writes full) (upto (n - 1))
  in spins ("the calls come back", fn () => Atomic.get returned = n - 1); Posix.IO.close empty; Posix.IO.close full end

(* The signal by which a worker is told is the program's own as before: it does
   nothing by itself, and once the program has said that it is to be ignored
   none comes, not even in a call that one would end. *)
fun signals library =
  let
    fun prepared (name, result, arguments) = R.prepare {symbol = R.symbol (library, name), abi = 0, result = result, arguments = arguments}
    fun none (r : R.result) = CharVector.all (fn c => c = #"\000") (String.substring (#bytes r, 0, 4))
    val raise' = prepared ("raise", R.SInt32, [R.SInt32]) and usleep = prepared ("usleep", R.SInt32, [R.UInt32])
    val signal = prepared ("signal", R.UInt64, [R.SInt32, R.UInt64])
    val one = none (R.invoke (raise', [R.Signed 23]))
    val _ = R.invoke (signal, [R.Signed 23, R.Unsigned 0w1])
    val _ = List.map (fn i => Fiber.spawn (fn () => OS.Process.sleep (milliseconds (20 + i)))) (upto (4 * n))
    val two = Atomic.new 0 and right = Atomic.new 0
    val () = List.app (fn _ => ignore (Fiber.spawn (fn () => (if none (R.invoke (usleep, [R.Unsigned 0w60000])) then ignore (Atomic.fetchAdd (right, 1)) else ();
                                                              ignore (Atomic.fetchAdd (two, 1)))))) (upto 2)
    val () = spins ("two sleep in C", fn () => Atomic.get two = 2)
  in print (if one andalso Atomic.get right = 2 then "the signal is the program's\n" else "WRONG: a signal\n") end

val () =
  if n > 1 andalso R.available () andalso ((ignore (R.openLibrary "libc.so.6"); true) handle R.Error _ => false) then
    let val library = R.openLibrary "libc.so.6" in round (library, false, true); round (library, true, true); round (library, true, false); signals library end
  else print "0 of all went wrong while the others were in C\n0 of all went wrong while the others were in C\n0 of all went wrong while the others were in C\nthe signal is the program's\n"
