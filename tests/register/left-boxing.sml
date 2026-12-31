(* Compiled code left after an instruction that made a tuple, while a real
   beside it is in its home alone (--deopt-stress; masm.c, ms_emit_box): the
   real is boxed for the interpreter, and a collection there (--gc-stress 1)
   finds the tuple, which is live after the instruction and not before it. *)
val sink : (int * int) ref = ref (0, 0)
val out = ref 0.0
fun loop (n : int, r : real, acc : int) : int =
  if n = 0 then (out := r; acc)
  else
    let
      val r' = r * 1.0001
      val p = (n, acc)
    in
      sink := p;
      loop (n - 1, r', #1 (!sink) + #2 (!sink))
    end
(* 200 + 199 + ... + 1, and 1e300 times 1.0001^200 *)
val sum = loop (200, 1e300, 0)
val () = print (Int.toString sum ^ " " ^ Bool.toString (!out > 1.02E300 andalso !out < 1.0203E300) ^ "\n")
