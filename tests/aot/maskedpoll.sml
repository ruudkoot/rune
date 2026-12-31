(* The poll of a jump back that goes on (D30 A): an interrupt waits while the
   mask holds it, so every poll of these loops calls C and comes back, and
   what the jump moves or tests is in registers that the call may change.
   What the loop goes on with is what it had: a pointer, numbers, reals and
   64-bit numbers of its next pass, those that a switch or a comparison that
   ends a pass reads, and as many at once as there are registers. *)
datatype pairs = None | Pair of int * int * pairs
fun same None = false
  | same (Pair (a, b, rest)) = if a = b then true else same rest
fun made 0 = Pair (7, 7, None)
  | made n = Pair (n, n + 1, made (n - 1))
fun wave (n : int, x : real, y : real, z : real) : real =
  if n = 0 then x + z else wave (n - 1, x * 0.5 + y, y, z - x)
fun mix (n : int, a : Word64.word, b : Word64.word) : Word64.word =
  if n = 0 then Word64.xorb (a, b)
  else mix (n - 1, Word64.+ (b, 0wx9E3779B97F4A7C15), Word64.xorb (Word64.* (a, 0w3), b))
fun many (n : int, a : int, b : int, c : int, d : int, e : int, f : int, g : int, h : int, i : int, j : int, k : int, l : int, m : int) : int =
  if n = 0 then a + 2 * b + 3 * c + 4 * d + 5 * e + 6 * f + 7 * g + 8 * h + 9 * i + 10 * j + 11 * k + 12 * l + 13 * m
  else many (n - 1, b + 1, c, d - 1, e, f + 2, g, h, i - 2, j, k + 3, l, m, a)
fun digits (n : int, l : int list, acc : int) : int =
  case l of
    [] => if n = 0 then acc else digits (n - 1, [3, 1, 4, 1, 5], acc)
  | d :: rest =>
      (case d of
         0 => digits (n, rest, acc)
       | 1 => digits (n, rest, acc + 10)
       | 2 => digits (n, rest, acc - 1)
       | 3 => digits (n, rest, acc * 2 mod 1000003)
       | 4 => digits (n, rest, acc + n)
       | 5 => digits (n, rest, acc + 1)
       | _ => acc)
fun find (v : int vector, x : int, i : int) : int = if Vector.sub (v, i) = x then i else find (v, x, i + 1)

val l = made 20
val v = Vector.tabulate (50, fn i => i * i)
fun all () =
  print (String.concatWith " "
           [Bool.toString (same l), Real.toString (wave (30, 1.5, 0.25, 100.0)), Word64.toString (mix (30, 0w1, 0w2)),
            Int.toString (many (40, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13)), Int.toString (digits (12, [], 1)),
            Int.toString (find (v, 1764, 0))]
         ^ "\n")
val () = all ()
val _ = Runtime.catchInterrupt ()
val _ = Runtime.maskInterrupt true
val () = Posix.Process.kill (Posix.Process.K_PROC (Posix.ProcEnv.getpid ()), Posix.Signal.int)
val () = all ()
val () = (ignore (Runtime.maskInterrupt false); print "missed\n") handle SML90.Interrupt => print "raised as the mask went\n"
