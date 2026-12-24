(* dump: --rounds=3 --dump-after=simplify *)
(* Known exceptions at a handler (ir-and-optimization M7, D6 A). A raise
   in a handler's region, in the region's own code, is a jump to the
   handler; where the exception is made in the function, its constructor
   decides the handler's tests, and the jump goes to the arm they reach,
   with the payload: the exception is not made, nor its constructor
   tested. In guard, E's arm, which takes the payload, is a join point the
   handler jumps to too; F's, a return of a constant, is put at the jump;
   Overflow, a builtin, is told from E and F and reaches the default. In
   nested, the inner handler's arm for what is not E is a jump to the
   outer handler with the exception, put at the jump, where the outer
   handler decides it in turn. In declared, the exception is declared in
   the function. Each handler is left as it was for what its region's
   calls and primitives raise. *)
exception E of int
exception F
val r = ref 0
fun g (n : int) = n * 7 + !r
fun guard (k : int) =
  (if k = !r then raise E (k + 1) else if k = 1 then raise F else if k = 2 then raise Overflow else k * 3)
  handle E n => g n + g (n + 1) | F => 4 | _ => 5
fun nested (k : int) =
  ((if k = !r then raise F else k + 1) handle E n => n) handle F => 77
fun declared (k : int) =
  let exception L of int
  in (if k = !r then raise L (k * 2) else k + 2) handle L m => m + 1 end
val v = (guard 0 + guard 1 + guard 2 + guard 3, nested 0 + nested 1, declared 0 + declared 5)
