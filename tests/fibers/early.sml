(* The user's interrupt that comes between a program's last poll and the call
   by which its fiber waits (runtime/fiber.c, idle): no poll takes it, and the
   worker, which would sleep, has to ask for it first. A signal to the program
   itself comes as the call that sends it returns, and between that and the
   next primitive there is no poll. *)
val stat = _prim "fiber_stat" : int -> int
val outside = 10
val kill = _prim "posix_kill" : int * int -> int
val sleep = _prim "time_sleep" : int -> unit
val wait = _prim "fiber_wait" : unit -> int ref
val park = _prim "fiber_wait_park" : int ref * (exn * exn) -> int
fun say s = print (s ^ "\n")
fun caught f = f () handle SML90.Interrupt => "interrupted"
val me = (_prim "posix_getpid" : unit -> int) ()
val int = 2 and long = 5000000
val refused = (Fail "refused", Fail "refused")
val _ = Runtime.catchInterrupt ()
val _ = Fiber.spawn (fn () => ())
val () = Fiber.yield ()

(* a park that nothing ends: raised, not told of as a deadlock *)
val w = wait ()
val () = say ("a park: " ^ caught (fn () => (kill (me, int); Int.toString (park (w, refused)))))
(* the first operation of the program that waits, which makes the context
   that an interrupt would wake it by *)
val () = say ("the first to wait: " ^ caught (fn () => (kill (me, int); sleep long; "slept")))
(* and where the turn is the one in which the world is looked at (FIBER_LOOK),
   which hears that it was woken and is not what sleeps: one of so many *)
val () = ignore (Fiber.spawn (fn () => sleep 1000000000))
(* (that one asleep: another worker may be slow to begin it) *)
fun asleep () = if stat outside > 0 then () else (Fiber.yield (); asleep ())
val () = asleep ()
fun rounds (0, n) = n
  | rounds (k, n) = (Fiber.yield (); if caught (fn () => (kill (me, int); sleep long; "slept")) = "interrupted" then rounds (k - 1, n + 1) else n)
val () = say ("in any turn: " ^ Int.toString (rounds (200, 0)) ^ " of 200")
val () = say (Int.toString (stat outside) ^ " waits")
