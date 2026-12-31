(* A fiber's read of a file gives all the bytes there are, up to as many as it
   asks for, as the read of a program without fibers does (docs/runtime.md,
   What fibers wait for outside). The system, asked not to wait, gives those
   alone that it has cached: here the first few, once it has been told to
   forget the file (dd's nocache) and a little of it was read. Where it does
   not forget, there is nothing to see. *)
structure FS = Posix.FileSys
structure IO = Posix.IO
fun say (what, b) = print (what ^ ": " ^ (if b then "right" else "WRONG") ^ "\n")
val path = "wholereads.file"
fun write s = let val f = TextIO.openOut path in TextIO.output (f, s); TextIO.closeOut f end
fun forget () = ignore (OS.Process.system ("dd of=" ^ path ^ " oflag=nocache conv=notrunc,fdatasync count=0 2>/dev/null"))
fun part (fd, n) = Byte.bytesToString (IO.readVec (fd, n))
val dots = CharVector.tabulate (990, fn _ => #".")
val text = String.concat (List.concat (List.tabulate (2500, fn i => [StringCvt.padLeft #"0" 9 (Int.toString i), dots, "\n"])))

(* n bytes from `from` on, of which the first are cached
(more than one fetch brings, in the last case) *)
fun behind (from, n) =
  let
    val () = forget ()
    val fd = FS.openf (path, FS.O_RDONLY, FS.O.flags [])
    val _ = IO.lseek (fd, Position.fromInt from, IO.SEEK_SET)
    val _ = part (fd, 1)
    val _ = IO.lseek (fd, Position.fromInt from, IO.SEEK_SET)
    val s = part (fd, n)
    val at = Position.toInt (IO.lseek (fd, 0, IO.SEEK_CUR))
    val there = Int.min (n, size text - from)
  in IO.close fd; s = String.substring (text, from, there) andalso at = from + there end
val ended : unit Fiber.wait = Fiber.wait ()
val () = write text
val _ = Fiber.spawn (fn () =>
  (say ("from the start", behind (0, 900000));
   say ("from the middle, to the end", behind (500000, 900000));
   say ("from within a page", behind (123456, 300000));
   ignore (Fiber.unpark (ended, ()))))
val () = Fiber.park ended
val () = say ("by the program's first fiber", behind (0, size text))
(* the end is where a page ends: there is no more to wait for *)
val () = write (String.substring (text, 0, 8192))
val () =
  let val fd = FS.openf (path, FS.O_RDONLY, FS.O.flags [])
      val a = part (fd, 10000) val b = part (fd, 10000)
  in IO.close fd; say ("the end of a page and of the file", size a = 8192 andalso b = "") end
val () = OS.FileSys.remove path
