(* Before a fork the workers that sleep are had out of their contexts of the
   operations, which the child is given a copy of, and come back from C while
   the fork is made (docs/runtime.md, Workers). Each child here ends its
   program in order, for which it stops its world: nobody is in that but the
   one worker that it has, whatever the others said just then. (One that had
   said just then that it is inside is tests/runtime/stop_test.c's, forked.) *)
structure P = Posix.Process
val () = List.app (fn _ => ignore (Fiber.spawn (fn () => ()))) [1, 2, 3]
fun one _ =
  case P.fork () of
    NONE => OS.Process.exit OS.Process.success
  | SOME pid => (case #2 (P.waitpid (P.W_CHILD pid, [])) of P.W_EXITED => 1 | _ => 0)
fun sum (0, n) = n
  | sum (k, n) = sum (k - 1, n + one k)
val () = print (Int.toString (sum (300, 0)) ^ " children of 300 ended in order\n")
