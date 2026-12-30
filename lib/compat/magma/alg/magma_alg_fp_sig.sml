(* Typed Magma V2.30 finitely presented algebra facade (`H91`: `AlgFP`),
   wrapping `FP_ALG` free algebras, Bergman non-commutative Groebner bases,
   Hilbert series, PBW/G-algebras, and exterior algebras.

   Area: Mathematics

   Equivalents: Magma V2.30 `H91` (`Finitely Presented Algebras`),
   `FreeAlgebra`, `QuotientAlgebra`, `GroebnerBasis`, `NormalForm`,
   `IsFiniteDimensional`, `HilbertSeries`, `PBWAlgebra`, `ExteriorAlgebra`. *)
signature MAGMA_ALG_FP =
sig
  (* ---- Types ---- *)

  (* Explicit algebra resource budget matching `NCALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  (* Free associative algebra (`FP_ALG.free_alg`, refined via `where type`). *)
  type 'k free_alg

  (* Non-commutative polynomial (`FP_ALG.nc_poly`, refined via `where type`). *)
  type 'k nc_poly

  (* Finitely presented quotient algebra (`FP_ALG.fp_alg`, refined via `where type`). *)
  type 'k fp_alg

  (* PBW / G-algebra (`FP_ALG.pbw_alg`, refined via `where type`). *)
  type 'k pbw_alg

  (* Exterior algebra (`FP_ALG.exterior_alg`, refined via `where type`). *)
  type 'k ext_alg

  (* Partial Groebner basis witness matching `FP_ALG.gb_partial`. *)
  type 'k gb_partial = {
    partialBasis : 'k nc_poly list,
    degreeReached : int,
    overlapsProcessed : int
  }

  (* Graded Hilbert series summary matching `FP_ALG.hilbert_series`. *)
  type hilbert_series = {
    dims : int vector,
    rationalOpt : (IntPoly.t * IntPoly.t) option,
    isFiniteDim : bool
  }

  (* ---- Free algebras and non-commutative Groebner bases ---- *)

  (* `FreeAlgebra (ctx, vars)` constructs `K<vars>` with default degree-lexicographic order.

     Equivalents: Magma V2.30 `FreeAlgebra`. *)
  val FreeAlgebra : 'k RingCtx.field_ctx * string vector -> 'k free_alg

  (* `Generator (fa, i)` returns the 0-based generator `x_i` of `fa`. *)
  val Generator : 'k free_alg * int -> 'k nc_poly

  (* `GroebnerBasis bdg (fa, gens)` runs Bergman degree-bounded non-commutative Groebner completion. *)
  val GroebnerBasis : budget -> 'k free_alg * 'k nc_poly list -> ('k nc_poly list, 'k gb_partial) MathError.decision

  (* `GroebnerBasisDegree bdg (fa, gens, deg)` computes a truncated Groebner basis up to total degree `deg`. *)
  val GroebnerBasisDegree : budget -> 'k free_alg * 'k nc_poly list * int -> 'k nc_poly list

  (* `NormalForm (fa, basis, p)` reduces `p` modulo `basis` in `fa`. *)
  val NormalForm : 'k free_alg * 'k nc_poly list * 'k nc_poly -> 'k nc_poly

  (* `QuotientAlgebra bdg (fa, rels)` builds `fa / <rels>` by completing its Groebner basis under `bdg`. *)
  val QuotientAlgebra : budget -> 'k free_alg * 'k nc_poly list -> ('k fp_alg, 'k gb_partial) MathError.decision

  (* `IsFiniteDimensional a` decides finite-dimensionality of `a` via its Ufnarovskii graph. *)
  val IsFiniteDimensional : 'k fp_alg -> bool

  (* `HilbertSeries bdg (a, maxDeg)` computes graded dimensions and rational Hilbert series of `a`. *)
  val HilbertSeries : budget -> 'k fp_alg * int -> hilbert_series

  (* `MonomialBasis bdg a` returns normal basis words of finite-dimensional `a`, or `NONE` if infinite. *)
  val MonomialBasis : budget -> 'k fp_alg -> int vector vector option

  (* `MultiplicationTables bdg a` extracts finite-dimensional quotient multiplication tables, or `NONE` if infinite. *)
  val MultiplicationTables : budget -> 'k fp_alg -> 'k MatCtx.mat vector option

  (* ---- PBW / Weyl and exterior algebras ---- *)

  (* `WeylAlgebra (ctx, n)` constructs the `n`-th Weyl PBW algebra `A_n(K)`. *)
  val WeylAlgebra : 'k RingCtx.field_ctx * int -> 'k pbw_alg

  (* `PBWNormalForm (a, p)` rewrites `p` into canonical PBW ordered form in `a`. *)
  val PBWNormalForm : 'k pbw_alg * 'k nc_poly -> 'k nc_poly

  (* `ExteriorAlgebra bdg (ctx, n)` constructs the exterior algebra `Lambda(K^n)` of dimension `2^n`. *)
  val ExteriorAlgebra : budget -> 'k RingCtx.field_ctx * int -> 'k ext_alg

  (* `ExteriorWedge (ea, x, y)` computes the wedge product `x /\ y` in `ea`. *)
  val ExteriorWedge : 'k ext_alg * 'k vector * 'k vector -> 'k vector
end
