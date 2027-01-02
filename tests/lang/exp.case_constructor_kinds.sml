(* Matches on datatypes of each mix of constructors with and without an
   argument: native code is told which of a datatype's are constants
   (Low.constructors) and asks no more than that leaves open -- whether the
   value is an object where there are both, its tag where there are several
   of its kind -- by comparisons or by a table, one for each kind. Each line
   has what a function gives for each of its datatype's values, in the order
   they are declared in: where every constructor is a case, its place, from
   0, and 100 times what its argument says added. *)
fun show (name, f, values) = print (name ^ ":" ^ String.concat (List.map (fn v => " " ^ Int.toString (f v)) values) ^ "\n")

(* objects alone: one, two, and seven *)
datatype one = One of int * int
val () = show ("one", fn One (a, b) => a + b, [One (1, 2), One (3, 4)])

datatype two = Left of int | Right of int * int
val twos = [Left 1, Right (2, 3)]
val () = show ("two", fn Left a => 100 * a | Right (a, _) => 1 + 100 * a, twos)
val () = show ("two, the first", fn Left a => a | _ => ~1, twos)
val () = show ("two, the last", fn Right (_, b) => b | _ => ~1, twos)

datatype seven = S0 of int | S1 of int | S2 of int | S3 of int | S4 of int | S5 of int | S6 of int
val sevens = List.map (fn s => s 1) [S0, S1, S2, S3, S4, S5, S6]
val () =
  show ("seven", fn S0 a => 100 * a | S1 a => 1 + 100 * a | S2 a => 2 + 100 * a | S3 a => 3 + 100 * a | S4 a => 4 + 100 * a
                  | S5 a => 5 + 100 * a | S6 a => 6 + 100 * a, sevens)
val () = show ("seven, from the third on", fn S2 _ => 2 | S3 _ => 3 | S4 _ => 4 | S5 _ => 5 | S6 _ => 6 | _ => ~1, sevens)
val () = show ("seven, two of them", fn S1 _ => 1 | S2 _ => 2 | _ => ~1, sevens)

(* constants alone *)
datatype colour = Red | Green | Blue | Cyan | Magenta | Yellow
val colours = [Red, Green, Blue, Cyan, Magenta, Yellow]
val () = show ("colour", fn Red => 0 | Green => 1 | Blue => 2 | Cyan => 3 | Magenta => 4 | Yellow => 5, colours)
val () = show ("colour, two of them", fn Blue => 2 | Cyan => 3 | _ => ~1, colours)

(* one of each, in either order, and as lists and options are *)
datatype front = F0 | F1 of int
datatype back = K0 of int | K1
val () = show ("front", fn F0 => 0 | F1 a => 1 + 100 * a, [F0, F1 1])
val () = show ("front, the object", fn F1 a => a | _ => ~1, [F0, F1 1])
val () = show ("back", fn K1 => 1 | K0 a => 100 * a, [K0 1, K1])
val () = show ("back, the constant", fn K1 => 1 | _ => ~1, [K0 1, K1])
fun sum ([], s) = s | sum (x :: xs, s) = sum (xs, s + x)
val () = show ("lists", fn l => sum (l, 0), [[], [1], [1, 2, 3]])
fun last [] = ~1 | last [x] = x | last (_ :: xs) = last xs
val () = show ("their last", last, [[], [1], [1, 2, 3]])
val () = show ("options", fn SOME (SOME a) => a | SOME NONE => ~1 | NONE => ~2, [NONE, SOME NONE, SOME (SOME 1)])

(* one object among constants, and one constant among objects *)
datatype leaf = L0 | L1 | L2 | L3 of int | L4 | L5 | L6
val leaves = [L0, L1, L2, L3 1, L4, L5, L6]
val () = show ("leaf", fn L0 => 0 | L1 => 1 | L2 => 2 | L3 a => 3 + 100 * a | L4 => 4 | L5 => 5 | L6 => 6, leaves)
val () = show ("leaf, the object", fn L3 a => a | _ => ~1, leaves)
val () = show ("leaf, a constant", fn L4 => 4 | _ => ~1, leaves)
val () = show ("leaf, the object and two constants", fn L3 a => a | L1 => 1 | L5 => 5 | _ => ~1, leaves)
datatype node = N0 of int | N1 of int * int | N2 of int | N3 | N4 of int | N5 of int | N6 of int
val nodes = [N0 1, N1 (1, 2), N2 1, N3, N4 1, N5 1, N6 1]
val () =
  show ("node", fn N0 a => 100 * a | N1 (a, _) => 1 + 100 * a | N2 a => 2 + 100 * a | N3 => 3 | N4 a => 4 + 100 * a
                 | N5 a => 5 + 100 * a | N6 a => 6 + 100 * a, nodes)
val () = show ("node, the constant", fn N3 => 3 | _ => ~1, nodes)
val () = show ("node, an object", fn N1 (_, b) => b | _ => ~1, nodes)
val () = show ("node, all but the constant", fn N0 _ => 0 | N1 _ => 1 | N2 _ => 2 | N4 _ => 4 | N5 _ => 5 | N6 _ => 6 | _ => ~1, nodes)

(* six of each, by turns *)
datatype mixed = C0 | O1 of int | C2 | O3 of int | C4 | O5 of int * int | C6 | O7 of int | C8 | O9 of int | C10 | O11 of int
val mixeds = [C0, O1 1, C2, O3 1, C4, O5 (1, 2), C6, O7 1, C8, O9 1, C10, O11 1]
val () =
  show ("mixed", fn C0 => 0 | O1 a => 1 + 100 * a | C2 => 2 | O3 a => 3 + 100 * a | C4 => 4 | O5 (a, _) => 5 + 100 * a
                  | C6 => 6 | O7 a => 7 + 100 * a | C8 => 8 | O9 a => 9 + 100 * a | C10 => 10 | O11 a => 11 + 100 * a, mixeds)
val () = show ("mixed, the constants", fn C0 => 0 | C2 => 2 | C4 => 4 | C6 => 6 | C8 => 8 | C10 => 10 | _ => ~1, mixeds)
val () = show ("mixed, the objects", fn O1 _ => 1 | O3 _ => 3 | O5 _ => 5 | O7 _ => 7 | O9 _ => 9 | O11 _ => 11 | _ => ~1, mixeds)
val () = show ("mixed, all but a constant", fn C0 => 0 | O1 _ => 1 | C2 => 2 | O3 _ => 3 | O5 _ => 5 | C6 => 6 | O7 _ => 7 | C8 => 8
                                             | O9 _ => 9 | C10 => 10 | O11 _ => 11 | _ => ~1, mixeds)
val () = show ("mixed, all but an object", fn C0 => 0 | O1 _ => 1 | C2 => 2 | O3 _ => 3 | C4 => 4 | O5 _ => 5 | C6 => 6 | C8 => 8
                                            | O9 _ => 9 | C10 => 10 | O11 _ => 11 | _ => ~1, mixeds)
val () = show ("mixed, the middle", fn O3 _ => 3 | C4 => 4 | O5 _ => 5 | C6 => 6 | O7 _ => 7 | _ => ~1, mixeds)
val () = show ("mixed, one of each", fn O3 _ => 3 | C4 => 4 | _ => ~1, mixeds)

(* the value tested one that a function captured, one of the top level, a
   field, what a cell holds, what a call gives, and what a loop carries *)
fun captured v = fn n => case v of C4 => n | O5 (_, b) => n + b | _ => ~n
val () = show ("captured", fn v => captured v 10, mixeds)
val top = ref (O5 (1, 2))
val kept = List.nth (mixeds, 5)
val () = show ("of the top level", fn n => case kept of C4 => n | O5 (_, b) => n + b | _ => ~n, [1, 2])
val () = show ("a field", fn (_, v) => (case v of O5 (a, _) => a | C4 => 4 | _ => ~1), List.map (fn v => (0, v)) mixeds)
val () = show ("a cell", fn v => (top := v; case !top of O1 a => a | C0 => 0 | _ => ~1), mixeds)
fun next C0 = O1 7 | next (O1 a) = C2 | next C2 = O3 8 | next _ = C4
val () = show ("a call", fn v => (case next v of O1 a => a | C2 => 2 | O3 a => a | C4 => 4 | _ => ~1), mixeds)
fun steps (v, n) = case v of C4 => n | C0 => steps (O1 1, n + 1) | O1 _ => steps (C2, n + 1) | C2 => steps (O3 1, n + 1) | _ => steps (C4, n + 1)
val () = show ("a loop", fn v => steps (v, 0), mixeds)

(* a datatype of a functor's argument, whose constructor's argument is a
   pair in one structure and an int in another, and one that holds any *)
signature S = sig type u datatype t = X | Y of u | Z val values : t list val number : u -> int end
functor Count (A : S) = struct fun f v = case v of A.X => 0 | A.Y u => 1 + 100 * A.number u | A.Z => 2 val l = List.map f A.values end
structure P = struct type u = int * int datatype t = X | Y of u | Z val values = [X, Y (1, 2), Z] fun number (a, b) = a + b end
structure I = struct type u = int datatype t = X | Y of u | Z val values = [X, Y 4, Z] fun number a = a end
structure CountP = Count (P) structure CountI = Count (I)
val () = show ("a functor's, of a pair", fn n => n, CountP.l)
val () = show ("a functor's, of an int", fn n => n, CountI.l)
datatype 'a tree = Empty | Leaf of 'a | Node of 'a tree * 'a tree
fun size Empty = 0 | size (Leaf _) = 1 | size (Node (a, b)) = size a + size b
val () = show ("trees", size, [Empty, Leaf "a", Node (Leaf "a", Node (Empty, Leaf "b"))])
val () = show ("trees of reals", size, [Empty, Leaf 1.5, Node (Leaf 1.5, Node (Empty, Leaf 2.5))])
