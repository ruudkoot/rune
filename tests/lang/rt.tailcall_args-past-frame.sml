(* A known tail call that gives its callee more arguments than the caller
   has registers, in an order that has the JIT copy them above the frame
   first and move them down into the callee's registers: it wrote those
   through the caller's own registers, and stopped at the first past its
   frame ("a register the frame does not have"; the haskell2010 roadmap's
   M32, whose rhc made such calls). The ref keeps small a function of its
   own, called out of line. *)
fun big (0, acc, a : int, b : int, c : int, d : int, e : int, f : int) =
      acc + a + 2 * b + 3 * c + 4 * d + 5 * e + 6 * f
  | big (n, acc, a, b, c, d, e, f) = big (n - 1, acc + a - f, b, c, d, e, f, a)
fun small (x, y) = big (y, x, y, x, y, x, y, x)
val r = ref small
val () = print (Int.toString (!r (3, 4)) ^ " " ^ Int.toString (!r (10, 2)) ^ "\n")
