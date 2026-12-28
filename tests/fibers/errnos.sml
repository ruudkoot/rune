(* C's errno belongs to the fiber whose call failed (Fiber.kept_errno): what a
   primitive reads of it after a turn that a poll ended is what was there
   before, whatever failed in the fibers that ran meanwhile. Two primitives
   fail, each for another reason, between them and the question why there are
   polls, and every order says the same. *)
exception Blocked
fun spawn (f : unit -> unit) = ignore ((_prim "fiber_spawn" : (unit -> unit) * exn -> unit ref) (f, Blocked))
fun yield () = (_prim "fiber_yield" : exn -> unit) Blocked
val errno = _prim "sys_errno" : unit -> int
val close = _prim "posix_close" : int -> int
val rmdir = _prim "os_rmdir" : string -> int
val ebadf = 9 and enoent = 2
fun later k = if k = 0 then errno () else later (k - 1)
fun wrong (call, e, rounds) =
  let
    fun go (0, bad) = bad
      | go (n, bad) = (ignore (call ()); go (n - 1, if later (n mod 5) = e then bad else bad + 1))
  in go (rounds, 0) end
val found = Atomic.new 0 and over = Atomic.new 0
fun one (call, e) () = let val n = wrong (call, e, 300) in ignore (Atomic.fetchAdd (found, n)); ignore (Atomic.fetchAdd (over, 1)) end
val () = spawn (one (fn () => close 1000000, ebadf))
val () = spawn (one (fn () => rmdir "no such directory", enoent))
val () = spawn (one (fn () => close ~1, ebadf))
fun until () = if Atomic.get over < 3 then (yield (); until ()) else ()
val () = until ()
val () = print ("errno after a turn: " ^ Int.toString (Atomic.get found) ^ " wrong of 900\n")
