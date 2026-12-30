(* Typed Magma V2.30 structure-constant algebra facade (`H89`: `AlgCon`),
   wrapping `STRUCT_CONST_ALG` over arbitrary runtime `'k RingCtx.field_ctx`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H89` (`Structure Constant Algebras`), `Algebra`,
   `IsAssociative`, `IsCommutative`, `IsLie`, `IsJordan`, `IsNilpotent`,
   `IsSolvable`, `ChangeBasis`, `PeirceDecomposition`,
   `DirectSumDecomposition`, `MinimalPolynomial`, `CharacteristicPolynomial`,
   `hom`. *)
signature MAGMA_ALG_CON =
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

  (* Structure-constant algebra handle (`STRUCT_CONST_ALG.t`, refined via `where type`). *)
  type 'k alg

  (* Peirce decomposition record matching `STRUCT_CONST_ALG.peirce_decomp`. *)
  type 'k peirce = {
    idempotent : 'k vector,
    a00 : 'k VecSpace.t,
    a01 : 'k VecSpace.t,
    a10 : 'k VecSpace.t,
    a11 : 'k VecSpace.t,
    isComplete : bool
  }

  (* ---- Construction and predicates ---- *)

  (* `AlgebraDense bdg (ctx, table)` constructs a dense structure-constant algebra.

     Equivalents: Magma V2.30 `Algebra<K, n | Q>`. *)
  val AlgebraDense : budget -> 'k RingCtx.field_ctx * 'k vector vector vector -> 'k alg

  (* `AlgebraSparse bdg (ctx, dim, entries)` constructs a sparse structure-constant algebra from `(i, j, k, c)` entries.

     Equivalents: Magma V2.30 `Algebra<K, n | Q>` (sparse). *)
  val AlgebraSparse : budget -> 'k RingCtx.field_ctx * int * (int * int * int * 'k) list -> 'k alg

  (* `Dimension a` returns the dimension of `a`. *)
  val Dimension : 'k alg -> int

  (* `IsAssociative a` tests associativity of `a`. *)
  val IsAssociative : 'k alg -> bool

  (* `IsCommutative a` tests commutativity of `a`. *)
  val IsCommutative : 'k alg -> bool

  (* `IsLie a` tests Lie algebra axioms on `a`. *)
  val IsLie : 'k alg -> bool

  (* `IsJordan a` tests Jordan algebra axioms on `a`. *)
  val IsJordan : 'k alg -> bool

  (* `IsAlternative a` tests alternative identities on `a`. *)
  val IsAlternative : 'k alg -> bool

  (* `IsNilpotent a` tests nilpotency of `a`. *)
  val IsNilpotent : 'k alg -> bool

  (* `IsSolvable a` tests solvability of `a`. *)
  val IsSolvable : 'k alg -> bool

  (* ---- Arithmetic, basis change, Peirce, and homomorphisms ---- *)

  (* `Mul (a, x, y)` multiplies coordinate vectors `x` and `y` in `a`. *)
  val Mul : 'k alg * 'k vector * 'k vector -> 'k vector

  (* `MinimalPolynomial (a, x)` computes the minimal polynomial of `x` in `a`. *)
  val MinimalPolynomial : 'k alg * 'k vector -> 'k PolyCtx.poly

  (* `CharacteristicPolynomial (a, x)` computes the regular characteristic polynomial of `x` in `a`. *)
  val CharacteristicPolynomial : 'k alg * 'k vector -> 'k PolyCtx.poly

  (* `ChangeBasis (a, basisMat)` rewrites `a` in the new basis given by rows of `basisMat`. *)
  val ChangeBasis : 'k alg * 'k MatCtx.mat -> 'k alg

  (* `PeirceDecomposition (a, e)` computes the Peirce subspaces of `a` relative to idempotent `e`. *)
  val PeirceDecomposition : 'k alg * 'k vector -> 'k peirce

  (* `DirectSumDecomposition factorPoly a` returns `(summands, basisMatrices)` decomposing `a`. *)
  val DirectSumDecomposition :
      ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list) -> 'k alg -> 'k alg list * 'k MatCtx.mat list

  (* `Hom (src, dst, images)` validates and builds an algebra homomorphism `src -> dst`. *)
  val Hom : 'k alg * 'k alg * 'k vector list -> ('k vector, 'k vector) MathMap.hom
end
