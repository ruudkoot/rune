(* Loops that read the fields of a value they never change, each time round:
   what the optional pass hoist reads once before the loop (docs/ir.md,
   Passes that no level runs), and what it must leave. *)
datatype tree = Leaf | One of int | Node of int * int
exception Stop of int

(* a tuple in a tuple, read each time round *)
fun sum (m as ((a, b), k), i, s) = if i = 0 then s else sum (m, i - 1, s + a + b * k)

(* read after the loop's test alone, and whole after its end *)
fun total (m : int * int, i, s) = if i = 0 then (m, s) else total (m, i - 1, s + #1 m - #2 m)

(* a constructor's fields, which a value of another constructor has not: the
   loop tests the tag, which never changes, each time round *)
fun weight (t, i, s) =
  if i = 0 then s
  else case t of
         Leaf => weight (t, i - 1, s)
       | One a => weight (t, i - 1, s + a)
       | Node (a, b) => weight (t, i - 1, s + a * b)

(* a loop in a loop: the outer's field read before the inner, in it, and
   after it *)
fun outer (m : int * int * real, i, s, r) =
  if i = 0 then (s, r)
  else
    let
      val a = #1 m
      fun inner (j, t) = if j = 0 then t else inner (j - 1, t + a * #2 m)
      val t = inner (i, 0)
    in outer (m, i - 1, s + t + a, r + #3 m * Real.fromInt t) end

(* one that changes, by turns *)
fun swap (m as (a, b), i, s) = if i = 0 then s else swap (if i mod 3 = 0 then (b, a) else m, i - 1, 2 * s + a)

(* a loop that ends by a raise, and one that goes on after a handler *)
fun search (m : int array * int, i) =
  if i >= #2 m then raise Stop ~1 else if Array.sub (#1 m, i) = 7 then raise Stop i else search (m, i + 1)
fun retry (m : int array * int, i, s) =
  if i > #2 m then s
  else
    case (SOME (Array.sub (#1 m, i)) handle Subscript => NONE) of
      SOME x => retry (m, i + 1, s + x)
    | NONE => retry (m, i + 1, s * 10)

val say = print o (fn s => s ^ "\n")
val ints = say o String.concatWith " " o List.map Int.toString
val () = ints [sum (((1, 2), 3), 10, 0), sum (((1, 2), 3), 0, 5)]
val () = let val ((a, b), s) = total ((9, 4), 6, 0) in ints [a, b, s] end
val () = ints [weight (Leaf, 5, 1), weight (One 3, 5, 1), weight (Node (3, 4), 5, 1)]
val () = let val (s, r) = outer ((2, 3, 0.5), 4, 0, 0.0) in ints [s]; say (Real.toString r) end
val () = ints [swap ((1, 5), 7, 0)]
val a = Array.fromList [3, 1, 7, 2]
val () = ints [search ((a, 4), 0) handle Stop i => i, search ((a, 2), 0) handle Stop i => i]
val () = ints [retry ((a, 4), 0, 0)]
