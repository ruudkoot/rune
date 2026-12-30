(* Collart-Kalkbrener-Mall Groebner Walk for converting Groebner bases of
   arbitrary (including positive-dimensional) polynomial ideals between global
   monomial orders via straight-line, perturbed, or fractal walks across the
   Groebner fan.

   Area: Mathematics

   Equivalents: Magma `GroebnerBasis` (Walk); Singular `gwalk`, `pwalk`,
   `fwalk`. *)
signature GB_WALK =
sig
  (* Commutative algebra resource budget matching `COMM_ALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxSPolys : int,
    maxMatrixRows : int,
    maxMatrixCols : int,
    maxNnz : int,
    maxBasisSize : int,
    maxDegree : int,
    maxTerms : int
  }

  (* Groebner fan traversal strategy. *)
  datatype walk_mode =
      StandardWalk   (* Direct straight-line weight-vector walk (Collart-Kalkbrener-Mall). *)
    | PerturbedWalk  (* Generic perturbation avoiding high-codimension cones (Amrhein-Gloor-Kuchlin). *)
    | FractalWalk    (* Recursive symbolic perturbation walk (Tran / Fukuda-Jensen-Lauritzen-Thomas). *)

  (* Completed Groebner walk basis and cone-crossing statistics. *)
  type 'a walk_result = {
    basis : 'a GroebnerCtx.poly list,
    steps : int,
    facetsCrossed : int
  }

  (* `initialForm ctx (w, p)` extracts the `w`-weighted initial form `in_w(p)` of maximal `w`-degree.

     Raises: `MathError.Error` with `DimensionMismatch` if weight length mismatches `p`. *)
  val initialForm : 'a RingCtx.ring_ctx -> IntInf.int vector * 'a GroebnerCtx.poly -> 'a GroebnerCtx.poly

  (* `nextWeight (wCur, wTarget, gb)` computes the next facet crossing parameter `t in (0, 1]` and weight vector along `wCur -> wTarget`. *)
  val nextWeight :
      IntInf.int vector * IntInf.int vector * 'a GroebnerCtx.poly list
      -> (Rational.t * IntInf.int vector) option

  (* `walk bdg fctx {sourceGb, targetOrder, mode}` converts `sourceGb` to a reduced Groebner basis under `targetOrder`.

     Raises: `MathError.Error` with `Domain` if `targetOrder` is not global.

     Equivalents: Singular `gwalk`, `pwalk`, `fwalk`. *)
  val walk :
      budget -> 'a RingCtx.field_ctx
      -> {sourceGb : 'a GroebnerCtx.poly list, targetOrder : GroebnerCtx.mono_order, mode : walk_mode}
      -> ('a walk_result, 'a GroebnerCtx.poly list) MathError.decision
end
