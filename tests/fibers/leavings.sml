(* What a file has under way when the program leaves it (runtime/files.c): at
   every end of a run, before a fork and before another program takes the
   process, what fibers gave a file and it has not written is written first,
   once and in order, however slowly it is read. But of a file that is not
   the standard output or error, an end that is not in order writes what goes
   without a wait, where other fibers are left. The program has no fibers
   itself: each case is a child of its own, whose output it reads slowly, or
   not before the child is over. *)
structure IO = Posix.IO
structure FS = Posix.FileSys
structure P = Posix.Process
val stat = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (Fiber.yield (); drain ()) else ()
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val big = again ("0123456789abcdef", 300000)
val nap = Time.fromMilliseconds 200

(* two fibers that write, and are left as they do *)
val twos = big
fun two out =
  let
    val _ = Fiber.spawn (fn () => TextIO.output (out, big))
    val () = drain ()   (* (it comes first, on any number of workers) *)
    val _ = Fiber.spawn (fn () => (TextIO.output (out, "behind\n"); TextIO.flushOut out))
    val () = drain ()
    (* one is under way, or the case shows nothing *)
  in if stat 10 = 1 then () else P.exit 0w9 end
(* one that has written as much as a pipe holds and ended, and what the stream
   keeps behind that *)
fun nones n = again ("0123456789abcdef", n)
fun none n out =
  let
    val over : unit Fiber.wait = Fiber.wait ()
    val _ = Fiber.spawn (fn () => (TextIO.output (out, nones n); ignore (Fiber.unpark (over, ()))))
    val () = Fiber.park over
    val () = drain ()
  in TextIO.output (out, "behind\n") end

(* how much a pipe holds, which is found empty again: less than others where
   the user has many (pipe-user-pages-soft), and nobody reads before the one
   that fills it is over *)
val page = Word8VectorSlice.full (Byte.stringToBytes (again (".", 4096)))
fun holds {infd, outfd} =
  let
    fun fill n = case SOME (IO.writeVec (outfd, page)) handle OS.SysErr _ => NONE of SOME k => fill (n + k) | NONE => n
    fun take 0 = () | take n = take (n - Word8Vector.length (IO.readVec (infd, Int.min (n, 60000))))
    val () = IO.setfl (outfd, IO.O.nonblock)
    val n = fill 0
  in IO.setfl (outfd, IO.O.flags []); take n; n end

(* who reads it slowly; one to whom any of these may come behind the first
   fiber's bytes, since once those have gone both the second fiber and what
   waited to leave go on, and on several workers either may be first: on one
   worker the first of them alone; and one who reads when the child is over *)
datatype reader = Slow | Any of string list | AfterTheEnd
fun may (Any (first :: more)) = first :: (if Fiber.workers () = 1 then [] else more)
  | may _ = []
(* a child that writes to what f gives, by w, `sent` first, both as `gives` has
   them for what the pipe holds, and then leaves by g; and what is read of it *)
fun child (name, reader, f, gives, g) =
  let
    val pipe as {infd, outfd} = IO.pipe ()
    val (w, sent) = gives (holds pipe)
    (* the child closes `ready` once its fibers are where it leaves them,
       however long that took; nobody reads before *)
    val {infd = asks, outfd = ready} = IO.pipe ()
  in
    case P.fork () of
      NONE =>
        let
          val () = (IO.close infd; IO.close asks)
          val null = FS.openf ("/dev/null", FS.O_WRONLY, FS.O.flags [])
          val () = IO.dup2 {old = null, new = FS.stderr}
          val () = IO.dup2 {old = outfd, new = FS.stdout}
          val () = IO.close outfd
          val () = w (f ())
          val () = IO.close ready
        in g (); OS.Process.exit OS.Process.success end
    | SOME pid =>
        let
          val () = (IO.close outfd; IO.close ready)
          val () = (ignore (IO.readVec (asks, 1)); IO.close asks)
          fun ended () = case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITED => "0" | P.W_EXITSTATUS w => Word8.toString w | _ => "WRONG"
          val status = if reader = AfterTheEnd then ended () else (OS.Process.sleep nap; "")
          fun all got = case Byte.bytesToString (IO.readVec (infd, 60000)) of "" => String.concat (List.rev got) | s => all (s :: got)
          val got = all []
          val () = IO.close infd
          val status = if status = "" then ended () else status
          (* what comes after the first fiber's *)
          val rest = if List.exists (fn s => got = sent ^ s) (may reader) then "what was given by then"
                     else if String.isPrefix sent got then "\"" ^ String.toString (String.extract (got, size sent, NONE)) ^ "\""
                     else if reader = AfterTheEnd andalso size got > 1000 andalso String.isPrefix got sent then "what there was room for"
                     else "WRONG: " ^ Int.toString (size got)
        in print (name ^ ": " ^ status ^ " " ^ rest ^ "\n") end
  end

fun filled _ = (two, twos)
fun over n = (none n, nones n)
fun standard () = TextIO.stdOut
(* a stream on a file of its own, which has a buffer in the heap, and a lock:
   the second fiber waits for the first, and has written nothing yet where the
   program does not go on *)
fun own () = TextIO.openOut "/dev/fd/1"
fun fails () = raise Fail "nobody handles this"
(* what is no wait, given a value *)
fun fatal () = ignore ((_prim "fiber_wait_unpark" : unit ref * unit -> bool) (ref (), ()))
val ways : (string * (unit -> unit)) list =
  [("a deadlock", fn () => Fiber.park (Fiber.wait () : unit Fiber.wait)),
   ("fork", fn () =>
      case P.fork () of
        NONE => OS.Process.exit OS.Process.success
      (* (a child that is over already is not waited for) *)
      | SOME pid => (ignore (P.waitpid (P.W_CHILD pid, [])); drain ())),
   ("exec", fn () => P.exec ("/bin/echo", ["echo", "after"])),
   ("an image", fn () => ignore (Runtime.save "/dev/null") handle _ => ())]
val () = List.app (fn (name, leave) => child (name, Slow, standard, filled, leave)) (ways @ [("exit", fn () => ()), ("an exception", fails), ("a fatal error", fatal)])
(* Behind an image the program goes on, and the second may have its turn before
   the exit. A fork may come when the second has written to the stream and not
   sent it yet: then the child has it in its stream too, as in any process *)
fun reads "fork" = Any ["behind\n", "behind\nbehind\n"]
  | reads "exec" = Any ["after\n", "behind\nafter\n"]
  | reads "an image" = Any ["", "behind\n"]
  | reads _ = Slow
val () = List.app (fn (name, leave) => child (name ^ ", of its own", reads name, own, filled, leave)) ways
val () = child ("exit, of its own", reads "an image", own, filled, fn () => ())
val () = child ("an exception, of its own", AfterTheEnd, own, filled, fails)
val () = child ("a fatal error, of its own", AfterTheEnd, own, filled, fatal)
val () = child ("an exception, of its own, no other fiber left", Slow, own, over, fails)
