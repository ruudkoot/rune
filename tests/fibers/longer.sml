(* A datagram of a Unix socket that is longer than any of IP comes while
   recvVecFrom waits for it, which did not know how long it would be: it is
   there up to the count that was asked for, in place, where the program has one
   fiber and its child sends, and in a fiber (net_recvfrom_vec, recv_room;
   runtime/prims.c). *)
structure S = Socket
structure P = Posix.Process
val name = OS.FileSys.tmpName ()
val () = OS.FileSys.remove name
val a : UnixSock.dgram_sock = UnixSock.DGrm.socket ()
val () = S.bind (a, UnixSock.toAddr name)
val long = Word8Vector.tabulate (100000, fn i => Word8.fromInt (i div 256 + i))
fun send () =
  let val b : UnixSock.dgram_sock = UnixSock.DGrm.socket ()
  in OS.Process.sleep (Time.fromMilliseconds 20); S.sendVecTo (b, UnixSock.toAddr name, Word8VectorSlice.full long); S.close b end
fun got n =
  let val (v, _) = S.recvVecFrom (a, n)
  in Int.toString (Word8Vector.length v) ^ (if v = Word8VectorSlice.vector (Word8VectorSlice.slice (long, 0, SOME (Int.min (n, 100000)))) then "" else " WRONG") end
fun byChild n =
  case P.fork () of
    NONE => (send (); P.exit 0w0)
  | SOME pid => let val s = got n in ignore (P.waitpid (P.W_CHILD pid, [])); s end
val () = print ("in place: " ^ byChild 200000 ^ ", " ^ byChild 70000 ^ ", " ^ byChild 50000 ^ "\n")
fun byFiber n = (ignore (Fiber.spawn send); got n)
val () = print ("in a fiber: " ^ byFiber 200000 ^ ", " ^ byFiber 70000 ^ ", " ^ byFiber 50000 ^ "\n")
val () = OS.FileSys.remove name
