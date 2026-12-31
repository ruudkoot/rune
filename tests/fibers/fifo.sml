(* Who waits for a call of the system's keeps no other from collecting
   (docs/runtime.md, Workers): the first end of a named pipe that is opened
   waits until the other is, and here that comes when many collections are
   over. The call is a helper's, and its worker sleeps or runs other fibers;
   foreignwaits.sml has one whose own thread waits. With one worker there is
   nobody to open the other. *)
structure FS = Posix.FileSys
val path = OS.FileSys.tmpName ()
val () = OS.FileSys.remove path
val () = FS.mkfifo (path, FS.S.irwxu)
val got = Atomic.new "nothing" and over = Atomic.new false
val opens = Atomic.new false
fun reads () =
  let
    val () = Atomic.set (opens, true)
    val fd = FS.openf (path, FS.O_RDONLY, FS.O.flags [])
    val s = Byte.bytesToString (Posix.IO.readVec (fd, 100))
  in Posix.IO.close fd; Atomic.set (got, s); Atomic.set (over, true) end
fun build (0, xs) = xs | build (n, xs) = build (n - 1, n :: xs)
fun sum xs = List.foldl op+ 0 xs
fun work 0 = true | work n = sum (build (1000, [])) = 500500 andalso work (n - 1)
fun until c = if Atomic.get c then () else (Fiber.yield (); until c)
val () =
  if Fiber.workers () = 1 then print "after many collections: written\n"
  else
    let
      val _ = Fiber.spawn reads
      val () = until opens
      (* 200 MB of lists *)
      val right = work 5000
      val fd = FS.openf (path, FS.O_WRONLY, FS.O.flags [])
    in
      ignore (Posix.IO.writeVec (fd, Word8VectorSlice.full (Byte.stringToBytes "written")));
      Posix.IO.close fd;
      until over;
      print ("after many collections: " ^ (if right then Atomic.get got else "WRONG") ^ "\n")
    end
val () = OS.FileSys.remove path
