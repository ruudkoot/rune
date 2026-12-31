(* A type that names the one before it twice, forty times over, each made
   abstract by an opaque signature: as a tree 2^40 nodes, which the
   compiler walks as the forty it is, for a type name, for one with a
   parameter, and for what a functor's body makes a datatype of *)
signature S = sig type t type 'a p val v : t val p : 'a -> 'a p end
functor Two (X : S) :> S =
struct
  type t = X.t * X.t
  type 'a p = 'a X.p * 'a X.p
  val v = (X.v, X.v)
  fun p x = (X.p x, X.p x)
end
functor Four (X : S) :> S = Two (Two (X))
functor Sixteen (X : S) :> S = Four (Four (X))
functor Keep (X : S) =
struct
  datatype 'a d = D of X.t | P of 'a X.p | L of 'a d list
  fun count (D _) = 1 | count (P _) = 10 | count (L ds) = foldl (fn (d, n) => count d + n) 0 ds
end
structure One = struct type t = int type 'a p = 'a val v = 1 fun p x = x end
structure Forty = Sixteen (Sixteen (Four (Four (One))))
structure Kept = Keep (Forty)
val () = print (Int.toString (Kept.count (Kept.L [Kept.D Forty.v, Kept.P (Forty.p "a"), Kept.D Forty.v])) ^ "\n")
