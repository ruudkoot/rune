(* Traverso's Hilbert-driven Groebner basis algorithm using Bayer-Stillman
   monomial-ideal Hilbert series computation to prune redundant critical pairs
   whenever the target Hilbert series is known in advance.

   Area: Mathematics

   Equivalents: Magma `GroebnerBasis` (Hilbert-driven); Singular `stdhilb`,
   `hilb`. *)
signature HILBERT_GB =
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

  (* Rational Hilbert series `numerator(t) / (1 - t)^denominatorExp` of a graded quotient. *)
  type hilbert_series = {
    numerator : IntPoly.t,
    denominatorExp : int
  }

  (* Completed Hilbert-driven Groebner basis and pruning statistics. *)
  type 'a hilbert_result = {
    basis : 'a GroebnerCtx.poly list,
    pairsSkippedByHilbert : int,
    rounds : int
  }

  (* `monomialHilbertSeries (numVars, leadMonos)` computes the Hilbert series of `K[x_1, ..., x_n] / <leadMonos>` via Bayer-Stillman divide-and-conquer.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` on invalid monomials.

     Equivalents: Magma `HilbertSeries`; Singular `hilb`. *)
  val monomialHilbertSeries : int * MPoly.mono list -> hilbert_series

  (* `groebnerDriven bdg fctx {ring, gens, knownHilbert}` computes the reduced Groebner basis of homogeneous `<gens>` pruned against `knownHilbert`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` on invalid or inhomogeneous inputs.

     Equivalents: Singular `stdhilb`. *)
  val groebnerDriven :
      budget -> 'a RingCtx.field_ctx
      -> {ring : GroebnerCtx.ring, gens : 'a GroebnerCtx.poly list, knownHilbert : hilbert_series}
      -> ('a hilbert_result, 'a GroebnerCtx.poly list) MathError.decision

  (* `changeOrderDriven bdg fctx {sourceGb, targetOrder}` computes the Hilbert series from `sourceGb` and runs Hilbert-driven conversion to `targetOrder`.

     Raises: `MathError.Error` with `Domain` if `targetOrder` is not global. *)
  val changeOrderDriven :
      budget -> 'a RingCtx.field_ctx
      -> {sourceGb : 'a GroebnerCtx.poly list, targetOrder : GroebnerCtx.mono_order}
      -> ('a hilbert_result, 'a GroebnerCtx.poly list) MathError.decision
end
