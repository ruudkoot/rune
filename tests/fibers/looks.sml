(* A turn that a poll ends looks first at what comes from outside the
   program, and the calls of that look fail for reasons of their own: a
   fiber whose primitive failed before the poll is told why by C's errno all
   the same, whether another goes on in its place or, nobody being ready,
   itself (Fiber.kept_errno; errnos.sml has what other fibers do to it).
   With --io=epoll one that connects to a listener whose queue is full tries
   again every millisecond, and each time that fails: so in the four
   milliseconds that each round lets go by, some look has failed. *)
val errno = _prim "sys_errno" : unit -> int
val close = _prim "posix_close" : int -> int
val clock = _prim "rt_clock_ns" : unit -> int
val stat = _prim "fiber_stat" : int -> int
val ready = 1 and outside = 10 and ebadf = 9

val name = OS.FileSys.tmpName ()
val () = OS.FileSys.remove name
val address = UnixSock.toAddr name
val listener : Socket.passive UnixSock.stream_sock = UnixSock.Strm.socket ()
val () = Socket.bind (listener, address)
val () = Socket.listen (listener, 0)
(* (the name is gone before the last of them has done with it) *)
fun connects () = Socket.connect (UnixSock.Strm.socket () : Socket.active UnixSock.stream_sock, address) handle OS.SysErr _ => ()
(* those the queue takes, and one that waits for room in it *)
val () = List.app (fn _ => ignore (Fiber.spawn connects)) [1, 2, 3]
fun settled () = if stat ready > 0 then (Fiber.yield (); settled ()) else stat outside > 0
val waits = settled ()

fun until t = if clock () < t then until t else ()
fun wrong 0 = 0
  | wrong n =
      let
        val () = ignore (close 1000000)
        val () = until (clock () + 4000000)
        val e = errno ()
      in (if e = ebadf then 0 else 1) + wrong (n - 1) end
val alone = wrong 5
val stop = Atomic.new false
fun busy () = if Atomic.get stop then () else busy ()
val _ = Fiber.spawn busy
val beside = wrong 5
val () = Atomic.set (stop, true)
val () = OS.FileSys.remove name
val () = print ("one waits to connect: " ^ Bool.toString waits ^ "\nerrno after a look: " ^ Int.toString alone ^ " wrong of 5 alone, "
                ^ Int.toString beside ^ " of 5 beside another\n")
