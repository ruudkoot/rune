(* a fiber ends the program (OS.Process.exit) while a write to a pipe of the program's own is under way, and
   another interrupts it as it waits for that; a third reads the pipe a little later *)
structure IO = Posix.IO
val stat = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (Fiber.yield (); drain ()) else ()
val {infd, outfd} = IO.pipe ()
val out = TextIO.openOut ("/dev/fd/" ^ SysWord.fmt StringCvt.DEC (Posix.FileSys.fdToWord outfd))
val big = CharVector.tabulate (300000, fn _ => #"x")
val _ = Fiber.spawn (fn () => TextIO.output (out, big))
val () = drain ()
val said = TextIO.stdErr
fun tell s = (TextIO.output (said, s ^ "\n"); TextIO.flushOut said)
val a = Fiber.spawn (fn () => (OS.Process.exit OS.Process.success : unit) handle e => tell ("exit raised " ^ exnName e))
val () = drain ()
val () = Fiber.interrupt a
val () = drain ()
fun reads n = let val got = Word8Vector.length (IO.readVec (infd, 60000)) in if n + got >= 300000 then tell "all read" else reads (n + got) end
val _ = Fiber.spawn (fn () => reads 0)
val () = drain ()
val () = tell "the first is at its end"
