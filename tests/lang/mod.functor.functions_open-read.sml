(* A constructor of a parameter's datatype that the specification reads flat,
   its argument a tuple, where the argument's datatype boxes it: the datatype
   is one that another functor declared with a type of its own parameter's in
   that place. Made, taken apart, compared and passed on in the body, by the
   argument's descriptor, beside a datatype that lies as the specification
   reads it; and no application is expanded (docs/ir.md, Open constructors) *)
functor Make (eqtype u) =
struct
  datatype d = C of u | N | P of u * int
  fun mk x = C x
  fun un (C x) = SOME x | un _ = NONE
end

signature D = sig datatype d = C of int * string | N | P of (int * string) * int end
functor Use (X : D) =
struct
  fun get (X.C (a, b)) = Int.toString a ^ b
    | get X.N = "none"
    | get (X.P ((a, b), n)) = Int.toString (a + n) ^ b
  fun put (a, b) = X.C (a, b)
  fun next (X.C (a, b)) = X.C (a + 1, b ^ "'") | next v = v
  fun same (v : X.d, w) = v = w
  val made = List.map X.C [(5, "e"), (6, "f")]
end
functor Through (X : D) =
struct
  structure U = Use (X)
  fun twice v = U.get (U.next (U.next v))
end
(* the other way: read boxed, by a descriptor of a constructor read flat *)
functor Read (X : sig type t datatype d = C of t | N | P of t * int val show : t -> string end) =
struct
  fun see (X.C x) = X.show x | see X.N = "-" | see (X.P (x, n)) = X.show x ^ Int.toString n
  fun again (X.C x) = X.C x | again v = v
end
functor Both (X : D) =
struct
  structure R = Read (struct open X type t = int * string fun show (n, s) = s ^ Int.toString n end)
  fun see v = R.see (R.again v)
end

structure M = Make (type u = int * string)
structure Plain = struct datatype d = C of int * string | N | P of (int * string) * int end
structure Sealed :> sig include D val mk : int * string -> d end = M

fun line ss = print (String.concatWith " " ss ^ "\n")

structure A = Through (M)
structure B = Through (Plain)
structure C = Through (Sealed)
val () = line [A.U.get (M.mk (1, "a")), A.U.get M.N, A.U.get (M.P ((7, "g"), 3)), A.twice (M.mk (1, "a"))]
val () = line (List.map A.U.get A.U.made @ [case M.un (A.U.put (3, "c")) of SOME (n, s) => s ^ Int.toString n | NONE => "?"])
val () = line (List.map (fn (v, w) => Bool.toString (A.U.same (v, w)))
                        [(M.mk (4, "d"), A.U.put (4, "d")), (M.mk (4, "d"), A.U.put (4, "e")), (M.N, M.N)])
val () = line [B.U.get (Plain.C (1, "a")), B.U.get Plain.N, B.U.get (Plain.P ((7, "g"), 3)), B.twice (Plain.C (1, "a"))]
val () = line (List.map B.U.get B.U.made @ [case B.U.put (3, "c") of Plain.C (n, s) => s ^ Int.toString n | _ => "?"])
val () = line [C.twice (Sealed.mk (2, "s")), case C.U.put (9, "t") of Sealed.C (n, s) => s ^ Int.toString n | _ => "?"]

structure BM = Both (M)
structure BP = Both (Plain)
val () = line [BM.see (M.mk (8, "h")), BM.see (M.P ((9, "i"), 1)), BM.see M.N]
val () = line [BP.see (Plain.C (8, "h")), BP.see (Plain.P ((9, "i"), 1)), BP.see Plain.N]
