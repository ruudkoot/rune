(* The deterministic schedule (runevm --slice=N; docs/runtime.md, Turns) does
   not hang on what the page cache has: a file is read in place there, and
   waited for in place until it is on the disk. The files are on the disk alone
   as the fibers begin, where the system lets go of them (dd's nocache). *)
structure FS = Posix.FileSys
structure IO = Posix.IO
val names = ["fixedreads.a", "fixedreads.b"]
val dots = CharVector.tabulate (990, fn _ => #".")
val text = String.concat (List.concat (List.tabulate (60, fn i => [StringCvt.padLeft #"0" 9 (Int.toString i), dots, "\n"])))
val () = List.app (fn p => let val f = TextIO.openOut p in TextIO.output (f, text); TextIO.closeOut f end) names
val _ = OS.Process.system ("for f in " ^ String.concatWith " " names ^ "; do dd of=$f oflag=nocache conv=notrunc,fdatasync count=0 2>/dev/null; done")
val left = ref 2
val said = ref ([] : string list)
fun reader (name, f) = ignore (Fiber.spawn (fn () => let val n = f () in said := (name ^ " " ^ Int.toString n) :: !said; left := !left - 1 end))
val () = reader ("by a descriptor", fn () =>
  let
    val fd = FS.openf (hd names, FS.O_RDWR, FS.O.flags [])
    fun go n = case Word8Vector.length (IO.readVec (fd, 7000)) of 0 => n | k => (Fiber.yield (); go (n + k))
    val n = go 0
  in ignore (IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes "more\n"))); IO.fsync fd; IO.close fd; n end)
val () = reader ("by a stream", fn () =>
  let
    val f = TextIO.openIn (List.last names)
    fun go n = case TextIO.inputLine f of NONE => n | SOME s => (Fiber.yield (); go (n + size s))
  in go 0 before TextIO.closeIn f end)
fun turns n = if !left = 0 then n else (Fiber.yield (); turns (n + 1))
val n = turns 0
val () = print (String.concatWith ", " (List.rev (!said)) ^ "; turns " ^ Int.toString n ^ "\n")
val () = List.app OS.FileSys.remove names
