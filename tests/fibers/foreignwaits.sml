(* A worker whose thread is in a call that waits keeps no other from
   collecting (docs/runtime.md, Workers). Foreign code that a bound fiber calls
   runs in the thread of its own, whatever it waits for: here C's open of a
   named pipe, which comes back once the other end is opened, when many
   collections are over. (The library's own opens are a helper's to wait for:
   fifo.sml.) With one worker there is nobody to open the other end, and a
   build without the foreign functions has nothing to show. Named libc.so.6,
   so for this system alone. *)
structure R = RuneForeign
structure FS = Posix.FileSys
val begins = Atomic.new false
val opened : string Fiber.wait = Fiber.wait ()
fun build (0, xs) = xs | build (n, xs) = build (n - 1, n :: xs)
fun sum xs = List.foldl op+ 0 xs
fun work 0 = true | work n = sum (build (1000, [])) = 500500 andalso work (n - 1)
fun until c = if Atomic.get c then () else (Fiber.yield (); until c)
val () =
  if Fiber.workers () = 1 orelse not (R.available ()) then print "after many collections: opened\n"
  else
    let
      val path = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove path
      val () = FS.mkfifo (path, FS.S.irwxu)
      val opens = R.blocking (R.prepare {symbol = R.symbol (R.openLibrary "libc.so.6", "open"), abi = 0,
                                         result = R.SInt32, arguments = [R.Pointer, R.SInt32]})
      val name = R.allocate (Word64.fromInt (size path + 1))
      val () = R.write (name, 0w0, path ^ "\000")
      fun reads () =
        (Atomic.set (begins, true);
         ignore (R.invoke (opens, [R.Address (SOME name), R.Signed 0]));
         ignore (Fiber.unpark (opened, "opened")))
      val _ = Fiber.spawn (fn () => Fiber.bound (Fiber.Own, reads))
      val () = until begins
      val () = OS.Process.sleep (Time.fromMilliseconds 20)   (* (by then it is in the call) *)
      (* 40 MB of lists *)
      val right = work 1000
      val fd = FS.openf (path, FS.O_WRONLY, FS.O.flags [])
      val how = Fiber.park opened
    in
      Posix.IO.close fd;
      OS.FileSys.remove path;
      print ("after many collections: " ^ (if right then how else "WRONG") ^ "\n")
    end
