(* Signature of a freshly minted opaque static affine point/delta pair created
   by `StaticAffineFn` (preventing point+point addition at compile time).

   Area: Science and engineering *)
signature STATIC_AFFINE_QTY =
sig
  (* Fresh opaque phantom tag minted by functor application. *)
  type dim

  (* Absolute affine coordinate point. *)
  type point

  (* Relative linear displacement / delta. *)
  type delta

  (* Runtime canonical affine unit for `point`. *)
  val pointUnit : Unit.t

  (* Runtime canonical linear delta unit for `delta`. *)
  val deltaUnit : Unit.t

  (* `pointFromCanonical x` wraps canonical coordinate `x` as a `point`. *)
  val pointFromCanonical : real -> point

  (* `pointToCanonical p` unwraps `p` to its canonical `real` coordinate. *)
  val pointToCanonical : point -> real

  (* `deltaFromCanonical x` wraps canonical displacement `x` as a `delta`. *)
  val deltaFromCanonical : real -> delta

  (* `deltaToCanonical d` unwraps `d` to its canonical `real` displacement. *)
  val deltaToCanonical : delta -> real

  (* `pointAdd (p, d)` shifts `p` by relative `d`. *)
  val pointAdd : point * delta -> point

  (* `pointSub (p1, p2)` computes relative displacement `p1 - p2`. *)
  val pointSub : point * point -> delta

  (* `deltaAdd (a, b)` sums two relative displacements. *)
  val deltaAdd : delta * delta -> delta

  (* `deltaSub (a, b)` subtracts two relative displacements. *)
  val deltaSub : delta * delta -> delta

  (* `deltaScale (k, d)` scales relative displacement `d` by `k`. *)
  val deltaScale : real * delta -> delta

  (* `comparePoint (a, b)` orders two absolute points. *)
  val comparePoint : point * point -> order

  (* `pointToDyn p` converts `p` to a dynamic `Quantity.point`. *)
  val pointToDyn : point -> Quantity.point

  (* `pointFromDyn p` checks and converts dynamic `Quantity.point` to `point`. *)
  val pointFromDyn : Quantity.point -> point

  (* `deltaToDyn d` converts `d` to a dynamic `Quantity.t`. *)
  val deltaToDyn : delta -> Quantity.t

  (* `deltaFromDyn q` checks and converts dynamic `Quantity.t` to `delta`. *)
  val deltaFromDyn : Quantity.t -> delta
end
