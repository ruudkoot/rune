(* What is closed by two fibers at once is closed once: a directory's stream,
   a mapped region and the reader of a file, and a child that two fibers
   reap, whose pipes are closed then. The second close would be of what a
   third fiber opened meanwhile, which has the first's number: each fiber
   opens one of its own right after, and uses it. *)
structure FS = OS.FileSys
val file = FS.tmpName ()
val () = let val out = TextIO.openOut file in TextIO.output (out, "kept"); TextIO.closeOut out end
val dir = #dir (OS.Path.splitDirFile file)
(* what is wrong, each once *)
val said = Atomic.new ([] : string list)
fun say s = let fun go () = let val t = Atomic.ticket said val had = Atomic.value t in if List.exists (fn x => x = s) had orelse Atomic.compareAndSet (said, t, s :: had) then () else go () end in go () end
fun wrong (what, f) = if f () handle _ => false then () else say what

(* f by three fibers at once, as near as their workers can *)
fun three f =
  let
    val here = Atomic.new 0 and over = Atomic.new 0
    fun until (c, n) = if Atomic.get c < n then (Fiber.yield (); until (c, n)) else ()
    fun one k () = (ignore (Atomic.fetchAdd (here, 1)); until (here, 3); f k; ignore (Atomic.fetchAdd (over, 1)))
  in List.app (fn k => ignore (Fiber.spawn (one k))) [0, 1, 2]; until (over, 3) end
fun shared (what, opened, close, uses) =
  let val x = opened ()
  in
    three (fn k =>
      let
        val () = if k < 2 then close x handle _ => say (what ^ ": a close failed") else ()
        val mine = opened ()
      in wrong (what, fn () => uses mine); close mine handle _ => say (what ^ ": its own close failed") end)
  end
fun reader () = let val (TextPrimIO.RD r, _) = TextIO.StreamIO.getReader (TextIO.getInstream (TextIO.openIn file)) in r end
fun times 0 = ()
  | times n =
      (shared ("a directory", fn () => FS.openDir dir, FS.closeDir, fn d => isSome (FS.readDir d) orelse true);
       shared ("a reader", reader, fn r => #close r (), fn r => valOf (#readVec r) 4 = "kept");
       times (n - 1))
val () = times 40
(* two that reap one child, whose status both get *)
fun reaps 0 = ()
  | reaps n =
      let val p : (TextIO.instream, TextIO.outstream) Unix.proc = Unix.execute ("/bin/sh", ["-c", "exit 3"])
      in three (fn k => wrong ("a child", fn () => if k < 2 then Unix.fromStatus (Unix.reap p) = Unix.W_EXITSTATUS 0w3 else let val r = reader () in (valOf (#readVec r) 4 = "kept") before #close r () end)); reaps (n - 1) end
val () = reaps 5
val () = FS.remove file
val () = print (case Atomic.get said of [] => "each closed once\n" | ss => String.concat (List.map (fn s => s ^ "\n") ss))
