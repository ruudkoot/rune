(* Typed Magma V2.30 Clifford algebra facade (`H97`: `AlgClff`), wrapping
   `CLIFFORD_ALG` over arbitrary runtime `'k RingCtx.field_ctx` including
   characteristic `2`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H97` (`Clifford Algebras`), `CliffordAlgebra`,
   `EvenSubalgebra`, `MainInvolution`, `MainAntiautomorphism`, `Centre`,
   `SpinorNorm`, `HomogeneousComponent`, `RepresentationMatrix`. *)
signature MAGMA_ALG_CLFF =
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

  (* Clifford algebra handle (`CLIFFORD_ALG.t`, refined via `where type`). *)
  type 'k alg

  (* Clifford algebra element (`CLIFFORD_ALG.elt`, refined via `where type`). *)
  type 'k elt

  (* Faithful spinor or matrix representation (`CLIFFORD_ALG.spinor_rep`, refined via `where type`). *)
  type 'k spinor_rep

  (* ---- Construction, arithmetic, grading, conjugations, and spin reps ---- *)

  (* `CliffordAlgebra bdg (ctx, qMat)` builds `Cl(K^n, Q)` for quadratic form `Q(v) = v * qMat * v^T` (including char `2`). *)
  val CliffordAlgebra : budget -> 'k RingCtx.field_ctx * 'k MatCtx.mat -> 'k alg

  (* `CliffordAlgebraSpace bdg space` builds `Cl(V, Q)` from orthogonal `PolarSpace.t`. *)
  val CliffordAlgebraSpace : budget -> 'k PolarSpace.t -> 'k alg

  (* `Dimension cl` returns `2^n = dim(cl)`. *)
  val Dimension : 'k alg -> int

  (* `VectorDimension cl` returns `n = dim(V)`. *)
  val VectorDimension : 'k alg -> int

  (* `FromVector (cl, v)` embeds `v in V` as a degree-1 element of `cl`. *)
  val FromVector : 'k alg * 'k vector -> 'k elt

  (* `Mul (cl, x, y)` computes the Clifford product `x * y`. *)
  val Mul : 'k alg * 'k elt * 'k elt -> 'k elt

  (* `MainInvolution (cl, x)` applies the grade involution `alpha(v) = -v`. *)
  val MainInvolution : 'k alg * 'k elt -> 'k elt

  (* `MainAntiautomorphism (cl, x)` applies the reversion anti-involution `beta`. *)
  val MainAntiautomorphism : 'k alg * 'k elt -> 'k elt

  (* `CliffordConjugation (cl, x)` applies `alpha o beta`. *)
  val CliffordConjugation : 'k alg * 'k elt -> 'k elt

  (* `HomogeneousComponent (cl, x, k)` returns the degree-`k` blade projection of `x`. *)
  val HomogeneousComponent : 'k alg * 'k elt * int -> 'k elt

  (* `EvenSubalgebra cl` returns `(dim, basis, mulTables)` for `Cl_0(V, Q)`. *)
  val EvenSubalgebra : 'k alg -> int * 'k elt vector * 'k MatCtx.mat vector

  (* `Centre cl` returns a basis of `Z(Cl(V, Q))`. *)
  val Centre : 'k alg -> 'k elt vector

  (* `SpinorNorm (cl, x)` returns `SOME (N(x))` for Lipschitz-group element `x`, else `NONE`. *)
  val SpinorNorm : 'k alg * 'k elt -> 'k option

  (* `SpinorRepresentation bdg cl` builds a compact faithful spinor matrix representation of `cl`. *)
  val SpinorRepresentation : budget -> 'k alg -> 'k spinor_rep
end
