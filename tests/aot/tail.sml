(* A million tail calls through the general path of a call, from native
   code: a partial application given the rest of its arguments, which
   nat_h_apply (runtime/register/jit/aot.c) folds in before the callee's
   frame is moved down onto the caller's. They run in constant stack: the
   run's .vmargs gives the stack a megabyte, where a frame kept per call
   would want some eighty. *)
val many = List.length (CommandLine.arguments ()) > 7
val r : (int -> int -> int) ref = ref (fn _ => fn _ => 0)
fun loop3 (z : int) (n : int) (acc : int) : int = if n = 0 then acc + z else (!r) (n - 1) (acc + 2)
val () = r := loop3 (if many then 1 else 7)
val () = print (Int.toString ((!r) 1000000 0) ^ "\n")
