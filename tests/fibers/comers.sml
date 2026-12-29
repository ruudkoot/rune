(* Before a fork the workers that sleep are had out of their contexts of the
   operations, which the child is given a copy of. Each comes back from C
   then: it says that it is inside, looks whether a stop stands, and says
   that it is outside again, while the fork is made; and the child has a copy
   of what it had said (docs/runtime.md, Workers). So each child here ends its
   program in order, for which it stops its world: nobody is in that but the
   one worker that it has, whatever the others said just then. *)
structure P = Posix.Process
val () = List.app (fn _ => ignore (Fiber.spawn (fn () => ()))) [1, 2, 3]
fun one _ =
  case P.fork () of
    NONE => OS.Process.exit OS.Process.success
  | SOME pid => (case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITED => 1 | _ => 0)
fun sum (0, n) = n
  | sum (k, n) = sum (k - 1, n + one k)
val () = print (Int.toString (sum (300, 0)) ^ " children of 300 ended in order\n")
