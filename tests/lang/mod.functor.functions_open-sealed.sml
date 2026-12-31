(* A datatype behind an opaque ascription, given to a functor whose parameter
   leaves its constructor's layout open: laid out as the datatype it hides,
   flat here where the specification reads it boxed. Sealed again in a body
   it is the parameter's still *)
signature SIG =
sig
  type t
  datatype d = C of t | D of int
  val v : d
  val use : t -> int
end
structure Impl =
struct
  type t = int * int * int
  datatype d = C of t | D of int
  val v = C (10, 20, 30)
  fun use (a, b, c) = a + b * c
end
structure S :> SIG = Impl
structure Again :> SIG = S

signature PARAM = sig type t datatype d = C of t | D of int end
functor F (X : PARAM) =
struct
  fun get (X.C p) = SOME p | get (X.D _) = NONE
  fun put p = X.C p
end
functor G (X : SIG) =
struct
  structure Y :> SIG = X
  structure Z = F (Y)
  val n = Y.use (valOf (Z.get (Z.put (valOf (Z.get Y.v)))))
end

structure R = F (S)
structure Q = F (Again)
structure P = G (S)
val () = print (Int.toString (S.use (valOf (R.get S.v))) ^ "\n")
val () = print (Int.toString (Again.use (valOf (Q.get (Q.put (valOf (Q.get Again.v)))))) ^ "\n")
val () = print (Int.toString P.n ^ " " ^ Bool.toString (isSome (R.get (S.D 2))) ^ "\n")
