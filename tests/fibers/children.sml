(* Children (posix_waitpid): a fiber waits for one while the others run --
   where the system tells of its end, and where nothing does, of any child
   and of one that stops -- and what it hears is what it hears in place. *)
val stat = _prim "fiber_stat" : int -> int
val live = 0 val ready = 1 val outside = 10
fun drain () = if stat ready > 0 then (Fiber.yield (); drain ()) else ()
fun say s = print (s ^ "\n")
structure P = Posix.Process
structure IO = Posix.IO
fun how P.W_EXITED = "exited" | how (P.W_EXITSTATUS w) = "exited " ^ Word8.toString w
  | how (P.W_SIGNALED s) = "by signal " ^ SysWord.toString (Posix.Signal.toWord s)
  | how (P.W_STOPPED s) = "stopped by " ^ SysWord.toString (Posix.Signal.toWord s)
(* two fibers that each write one thing and then read the other's: a call of
   the runtime between, so that of two workers' at least one sees both *)
fun met () = ignore ((_prim "fiber_stat" : int -> int) 0)
(* f in a fiber of its own, and what waits for what it gives *)
fun later f =
  let
    val got = ref NONE and who = ref NONE
    fun get () = case !got of SOME s => s | NONE => let val w = Fiber.wait () in who := SOME w; met (); case !got of SOME s => s | NONE => Fiber.park w end
  in
    ignore (Fiber.spawn (fn () => let val s = f () in got := SOME s; met (); case !who of SOME w => ignore (Fiber.unpark (w, s)) | NONE => () end));
    get
  end

(* a child of the shell, which reads a line of its standard input first *)
fun child script =
  let
    val {infd, outfd} = IO.pipe ()
    val spawn = _prim "posix_spawn" : string * string list * string list * int * int list -> int
    val fd = SysWord.toInt (Posix.FileSys.fdToWord infd)
    val () = IO.setfd (outfd, IO.FD.cloexec)
    val pid = spawn ("/bin/sh", ["sh", "-c", "read line; " ^ script], [], 0, [fd, ~1, ~1])
  in
    IO.close infd;
    (P.wordToPid (SysWord.fromInt pid),
     fn () => (ignore (IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes "go\n"))); IO.close outfd))
  end
fun waited pid = let val (p, s) = P.waitpid (P.W_CHILD pid, []) in (if p = pid then "" else "WRONG: another ") ^ how s end

(* one, and what the others do meanwhile *)
val (pid, go) = child "exit 3"
val get = later (fn () => waited pid)
val () = drain ()
val held = stat outside
val _ = Fiber.spawn (fn () => (say "another runs"; go ()))
val () = say (Int.toString held ^ " waits: " ^ get ())

(* ten at once, that end in the order of the last first *)
val () =
  let
    val all = List.tabulate (10, fn i => let val (pid, go) = child ("exit " ^ Int.toString i) in (later (fn () => waited pid), go) end)
    val () = drain ()
    val held = stat outside
    val got = List.foldr (fn ((get, go), l) => (go (); get () :: l)) [] all
  in say (Int.toString held ^ " wait: " ^ String.concatWith ", " got) end

(* one that has ended before it is asked after, one that a signal ends, and
   one that is asked after without waiting *)
val (pid, go) = child "exit 4"
val () = go ()
val () = OS.Process.sleep (Time.fromMilliseconds 50)
val () = say ("before: " ^ later (fn () => waited pid) ())
val (pid, _) = child "exit 5"
val get = later (fn () => waited pid)
val () = drain ()
val () = say ("not yet: " ^ Bool.toString (P.waitpid_nh (P.W_CHILD pid, []) = NONE))
val () = P.kill (P.K_PROC pid, Posix.Signal.term)
val () = say ("ended: " ^ get ())

(* any child, and one that stops: asked after now and then *)
val (pid, go) = child "exit 6"
val get = later (fn () => let val (p, s) = P.waitpid (P.W_ANY_CHILD, []) in (if p = pid then "" else "WRONG: another ") ^ how s end)
val () = drain ()
val () = go ()
val () = say ("any: " ^ get ())
val (pid, go) = child "kill -STOP $$; exit 7"
val get = later (fn () => let val (_, s) = P.waitpid (P.W_CHILD pid, [P.W.untraced]) in how s end)
val () = drain ()
val () = go ()
val () = say ("any news: " ^ get ())
val get = later (fn () => waited pid)
val () = drain ()
val () = P.kill (P.K_PROC pid, Posix.Signal.cont)
val () = say ("and its end: " ^ get ())

(* no child of the number *)
val () = say ("none: " ^ later (fn () => waited pid handle OS.SysErr (_, SOME e) => "error " ^ OS.errorName e) ())
(* OS.Process.system and Unix.reap wait as well *)
val a = later (fn () => Bool.toString (OS.Process.isSuccess (OS.Process.system "exit 0")))
val b = later (fn () => Bool.toString (OS.Process.isSuccess (Unix.reap (Unix.execute ("/bin/sh", ["-c", "exit 1"])) : OS.Process.status)))
val () = say ("by the shell: " ^ a () ^ " " ^ b ())
val () = drain ()

(* a copy of the process, whose operations are the first one's: the fiber that
   waits in one is not in the copy, nor its wait, and one that begins to wait
   there has a context of its own *)
val () =
  let
    val {infd, outfd} = IO.pipe ()
    val its : int Fiber.wait option ref = ref NONE
    val get = later (fn () => let val w = Fiber.wait () val () = its := SOME w val s = Byte.bytesToString (IO.readVec (infd, 10))
                              in s ^ " " ^ Int.toString (Fiber.park w) end)
    val () = drain ()
  in
    case P.fork () of
      NONE => (say ("in the copy: " ^ Bool.toString (Fiber.unpark (valOf (!its), 1)) ^ " " ^ Int.toString (stat outside) ^ " waits");
               OS.Process.sleep (Time.fromMilliseconds 10); drain (); say "it slept"; OS.Process.exit OS.Process.success)
    | SOME pid =>
        (say ("the copy " ^ waited pid);
         ignore (IO.writeVec (outfd, Word8VectorSlice.full (Byte.stringToBytes "some")));
         say ("in the first: " ^ Bool.toString (Fiber.unpark (valOf (!its), 2)) ^ " " ^ get ());
         IO.close infd; IO.close outfd)
  end
(* (one that has given its value may have had its turn end before its own end) *)
val () = drain ()
val () = say (Int.toString (stat live) ^ " fiber is left, " ^ Int.toString (stat outside) ^ " waits")
