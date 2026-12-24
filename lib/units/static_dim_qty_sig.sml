(* Signature of a freshly minted opaque static linear dimension created by
   `StaticDimFn`.

   Area: Science and engineering *)
signature STATIC_DIM_QTY =
sig
  (* Fresh opaque phantom dimension tag minted by functor application. *)
  type dim

  (* Linear quantity in canonical base unit of `dim`. *)
  type t

  (* Runtime `Unit.t` corresponding to canonical unit `1.0` of `t`. *)
  val canonicalUnit : Unit.t

  (* Zero quantity (`0.0`). *)
  val zero : t

  (* `fromCanonical x` wraps canonical magnitude `x` in `t`. *)
  val fromCanonical : real -> t

  (* `toCanonical q` unwraps `q` to its canonical `real` magnitude. *)
  val toCanonical : t -> real

  (* `add (a, b)` returns `a + b`. *)
  val add : t * t -> t

  (* `sub (a, b)` returns `a - b`. *)
  val sub : t * t -> t

  (* `neg a` returns `-a`. *)
  val neg : t -> t

  (* `abs a` returns `|a|`. *)
  val abs : t -> t

  (* `scale (k, a)` returns `k * a`. *)
  val scale : real * t -> t

  (* `ratio (a, b)` returns the dimensionless ratio `a / b`. *)
  val ratio : t * t -> real

  (* `compare (a, b)` compares `a` and `b`. *)
  val compare : t * t -> order

  (* `toDyn q` converts `q` losslessly to a dynamic `Quantity.t`. *)
  val toDyn : t -> Quantity.t

  (* `fromDyn q` checks `q` against `canonicalUnit` and converts into `t`. *)
  val fromDyn : Quantity.t -> t
end
