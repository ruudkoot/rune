(* dump: --dump-after=simplify *)
(* Known exceptions at a handler, refused (ir-and-optimization M7, D6 A).
   In given, the exception raised is one the function is given, not one
   it makes: the raise is a jump to the handler, which tests its
   constructor as before. In named, the arm the exception reaches names
   the exception (e as E n): it is made, and the jump goes to the handler
   with it. *)
exception E of int
fun given (e : exn, k : int) = (if k = 0 then raise e else k + 1) handle E n => n
fun named (k : int) = (if k = 0 then raise E 1 else (k, E 0)) handle e as E n => (n, e)
val v = (given (E 2, 0) + given (E 2, 1), named 0, named 1)
