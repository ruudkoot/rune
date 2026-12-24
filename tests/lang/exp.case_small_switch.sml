(* Matches of a datatype that Lower gives a table of two to four cases, by
   which the bytecode jumps and which compiled code tells apart by
   comparisons (runtime/register/jit/emit.c, switch_few; native code's
   switchCode): with and without holes, from the first constructor and from a
   later one, constructors that carry something and that do not, values past
   the last case and in the holes; and tables of five cases beside them. The
   loop has every one compiled, and the JIT's oracle holds what its code
   counts to what the interpreter counts, where a hole goes to the wildcard
   by the table and a value past it by the JUMP after it. *)
datatype t = A | B of int | C | D of int * int | E | F | G of int | H | I | J | K | L
val ts = [A, B 1, C, D (1, 2), E, F, G 3, H, I, J, K, L]
fun holes x = case x of A => 1 | B n => 2 | D (a, b) => a + b | _ => 0
fun later x = case x of B n => n | D (a, _) => a | F => 7 | H => 8 | _ => 0
fun three x = case x of A => 1 | B _ => 2 | C => 3 | _ => 0
fun apart x = case x of D (a, _) => a | H => 9 | K => 4 | _ => 0
fun four x = case x of A => 1 | B _ => 2 | C => 3 | D _ => 4 | _ => 0
fun even x = case x of A => 5 | C => 6 | E => 7 | G n => n | _ => ~1
fun five x = case x of A => 5 | B n => n | C => 6 | E => 7 | G n => n | _ => ~1
datatype few = P | Q | R
fun every x = case x of P => 1 | Q => 2 | R => 3
datatype mixed = V0 | V1 of int | V2 | V3 of int
fun each x = case x of V0 => 1 | V1 n => n | V2 => 3 | V3 n => n + 1
fun sum f l = List.foldl (fn (x, s) => s + f x) 0 l
fun loop (0, s) = s
  | loop (k, s) =
      loop (k - 1, List.foldl (fn (x, s) => (s * 7 + holes x + 2 * later x + 3 * three x + 5 * apart x + 7 * four x + 11 * even x + 13 * five x) mod 1000003) s ts
                   + sum every [P, Q, R] + sum each [V0, V1 4, V2, V3 9])
val () = List.app (fn f => print (String.concatWith " " (List.map (Int.toString o f) ts) ^ "\n")) [holes, later, three, apart, four, even, five]
val () = print (Int.toString (loop (3000, 1)) ^ "\n")
