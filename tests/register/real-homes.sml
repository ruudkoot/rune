(* Which reals tier 2 gives a register of the machine
   (runtime/register/jit/compile.c, choose_homes): tests/runner/jitdumpcheck.sml
   reads the homes that --jit-dump gives. The four reals pass takes from a
   tuple only to pass them on, and those it is given back only to store, have
   none: each would be decoded into its home and encoded again for the call.
   Every real that a loop computes with has one: sum's, and total's, whose
   acc is read once a turn and wanted as a word only by the return, which is
   in the loop's code and leaves it. Each function calls itself, and sum and
   total are called twice, so that the compiler keeps them. *)
fun sum (0, _, _, _, _, acc) = acc
  | sum (n, a, b, c, d, acc : real) = sum (n - 1, b, c, d, a, acc + a * b - c * d)
fun total (0, _, acc) = acc
  | total (n, x, acc : real) = total (n - 1, x * 0.5, acc + x)
fun pass ([], r) = !r
  | pass ((a, b, c, d) :: rest, r) =
      (r := sum (5, a, b, c, d, !r); r := sum (6, d, c, b, a, !r);
       r := total (3, a, !r); r := total (4, d, !r);
       pass (rest, r))
val () = print (Real.toString (pass ([(1.0, 2.0, 3.0, 4.0), (0.5, 0.25, 2.0, 8.0)], ref 0.0)) ^ "\n")
