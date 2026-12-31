(* The one fiber of a program that spawns none, parked for ever: the user's
   interrupt finds it there and is raised, in every engine, on the VM that runs
   no other fibers and in native code that is not made for them too
   (docs/native.md, Fibers). *)
exception Blocked and Refused
val wait = _prim "fiber_wait" : unit -> int ref
fun park w = (_prim "fiber_wait_park" : int ref * (exn * exn) -> int) (w, (Refused, Blocked))
val spawn = _prim "posix_spawn" : string * string list * string list * int * int list -> int
fun soon () = Posix.Process.wordToPid (SysWord.fromInt (spawn ("/bin/sh", ["sh", "-c", "sleep 0.1; kill -INT $PPID"], [], 0, [~1, ~1, ~1])))
val () = print ("catches: " ^ Bool.toString (Runtime.catchInterrupt ()) ^ "\n")
fun parked (k : int, x : real, l : int list) =
  let val child = soon ()
  in
    (Int.toString (park (wait ())) handle SML90.Interrupt => "interrupted, with " ^ Int.toString (k + length l) ^ " " ^ Real.toString x)
    before ignore (Posix.Process.waitpid (Posix.Process.W_CHILD child, []))
  end
val () = List.app (fn k => print (parked (k, real k + 0.5, List.tabulate (k, fn i => i)) ^ "\n")) [1, 2, 3]
