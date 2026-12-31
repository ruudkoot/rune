(* The end of a run in order where the standard output is a pipe of the
   program's own, which another fiber reads: the first fiber comes to the end
   of the program while a write to it is under way, and the others go on until
   that has gone (runtime/files.c, files_last). The one that reads says so on
   what the standard output was. *)
structure IO = Posix.IO
structure FS = Posix.FileSys
val stat = _prim "fiber_stat" : int -> int
fun drain () = if stat 1 > 0 then (Fiber.yield (); drain ()) else ()
fun again (s, n) = if size s >= n then String.substring (s, 0, n) else again (s ^ s, n)
val outside = IO.dup FS.stdout
fun say s = ignore (IO.writeVec (outside, Word8VectorSlice.full (Byte.stringToBytes (s ^ "\n"))))
val {infd, outfd} = IO.pipe ()
val () = IO.dup2 {old = outfd, new = FS.stdout}
val () = IO.close outfd
val go : unit Fiber.wait ref = ref (Fiber.wait ())
(* it says so once it has read more than the pipe leaves room for, and while
   the write has more to give than that: the read that leaves no more ends the
   write too, and then the end of the program and `say` would race *)
fun reads n =
  let val got = Word8Vector.length (IO.readVec (infd, 60000))
  in if n < 150000 andalso n + got >= 150000 then say "read" else (); if got = 0 then () else reads (n + got) end
val _ = Fiber.spawn (fn () => TextIO.output (TextIO.stdOut, again ("0123456789abcdef", 300000)))
val _ = Fiber.spawn (fn () => (go := Fiber.wait (); Fiber.park (!go); reads 0))
val () = drain ()
val () = say (Int.toString (stat 10) ^ " is under way")
val () = ignore (Fiber.unpark (!go, ()))
