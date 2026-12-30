(* Non-associative algebras (`H98`): Cayley-Dickson composition and octonion
   algebras, triality triples, special and spin-factor Jordan algebras, and
   27-dimensional exceptional Albert algebras `H_3(O)`.

   Provides exact norm forms, conjugation, Moufang and Jordan identity checks,
   generic minimal polynomials with trace/quadratic/cubic norm invariants,
   Freudenthal adjoints, Peirce decompositions, and derivation algebras.

   Area: Mathematics

   Equivalents: Magma V2.30 `H98` (`Non-Associative Algebras`),
   `CompositionAlgebra`, `OctonionAlgebra`, `SplitOctonionAlgebra`,
   `JordanAlgebra`, `SpinFactor`, `AlbertAlgebra`, `GenericMinimalPolynomial`,
   `GenericNorm`, `GenericTrace`, `PeirceDecomposition`, `Triality`. *)
signature NON_ASSOC_ALG =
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

  (* Classification of structured non-associative algebras. *)
  datatype non_assoc_kind =
      CayleyDicksonAlg   (* Iterated Cayley-Dickson doubling algebra of dimension `2^k`. *)
    | OctonionAlg        (* 8-dimensional alternative composition (octonion) algebra. *)
    | SpecialJordanAlg   (* Special Jordan algebra `A^+` with product `(x * y + y * x) / 2`. *)
    | SpinFactorAlg      (* Quadratic spin-factor Jordan algebra `K (+) V`. *)
    | AlbertAlg          (* 27-dimensional exceptional cubic Jordan algebra `H_3(O, Gamma)`. *)
    | GenericNonAssoc    (* Arbitrary structure-constant non-associative algebra. *)

  (* Element represented as a coordinate row vector in the canonical basis. *)
  type 'k elt = 'k vector

  (* Composition algebra (dimension `1, 2, 4, 8`) with multiplicative quadratic norm form and conjugation. *)
  type 'k composition_alg

  (* Jordan algebra (special `A^+`, spin factor, or 27-dimensional exceptional Albert algebra `H_3(O)`). *)
  type 'k jordan_alg

  (* General non-associative algebra handle wrapping any structured or custom non-associative algebra. *)
  type 'k t

  (* Generic minimal polynomial of an element in a Jordan or composition algebra with degree invariants. *)
  type 'k generic_min_poly = {
    degree : int,
    poly : 'k PolyCtx.poly,
    trace : 'k,
    quadTraceOpt : 'k option,
    cubicNormOpt : 'k option
  }

  (* Jordan Peirce decomposition `J = J_0(e) (+) J_{1/2}(e) (+) J_1(e)` for idempotent `e`. *)
  type 'k jordan_peirce = {
    idempotent : 'k elt,
    j0 : 'k VecSpace.t,
    jHalf : 'k VecSpace.t,
    j1 : 'k VecSpace.t
  }

  (* Triality triple `(g_1, g_2, g_3)` of 8-by-8 orthogonal matrices satisfying `(x * g_1) * (y * g_2) = (x * y) * g_3`. *)
  type 'k triality_triple = {
    g1 : 'k MatCtx.mat,
    g2 : 'k MatCtx.mat,
    g3 : 'k MatCtx.mat
  }

  (* ---- Cayley-Dickson composition algebras and octonions ---- *)

  (* `cayleyDickson (ctx, params)` builds the `2^(length params)`-dim Cayley-Dickson algebra over `ctx` (`length params <= 3`).

     Raises: `MathError.Error` with `Domain` if `length params > 3` or any doubling parameter is zero.

     Equivalents: Magma V2.30 `CompositionAlgebra`. *)
  val cayleyDickson : 'k RingCtx.field_ctx * 'k list -> 'k composition_alg

  (* `octonionAlgebra (ctx, (a, b, c))` builds the 8-dimensional Cayley-Dickson octonion algebra `O(a, b, c)` over `ctx`.

     Raises: `MathError.Error` with `Domain` if any of `a, b, c` is zero.

     Equivalents: Magma V2.30 `OctonionAlgebra`. *)
  val octonionAlgebra : 'k RingCtx.field_ctx * ('k * 'k * 'k) -> 'k composition_alg

  (* `splitOctonionAlgebra ctx` constructs the 8-dimensional split Zorn vector-matrix octonion algebra over `ctx` (valid in all characteristics).

     Equivalents: Magma V2.30 `SplitOctonionAlgebra`. *)
  val splitOctonionAlgebra : 'k RingCtx.field_ctx -> 'k composition_alg

  (* `compField alg` returns the base `RingCtx.field_ctx` of composition algebra `alg`. *)
  val compField : 'k composition_alg -> 'k RingCtx.field_ctx

  (* `compDim alg` returns the dimension (`1, 2, 4`, or `8`) of `alg`. *)
  val compDim : 'k composition_alg -> int

  (* `compOne alg` returns the multiplicative identity `1` of `alg`. *)
  val compOne : 'k composition_alg -> 'k elt

  (* `compMul (alg, x, y)` computes the composition-algebra product `x * y`. *)
  val compMul : 'k composition_alg * 'k elt * 'k elt -> 'k elt

  (* `compConj (alg, x)` computes the canonical involution `bar(x)` satisfying `x + bar(x) = T(x)*1` and `x * bar(x) = N(x)*1`. *)
  val compConj : 'k composition_alg * 'k elt -> 'k elt

  (* `compNorm (alg, x)` evaluates the multiplicative quadratic norm form `N(x)`. *)
  val compNorm : 'k composition_alg * 'k elt -> 'k

  (* `compBilinearNorm (alg, x, y)` evaluates the polarized bilinear norm `N(x + y) - N(x) - N(y)`. *)
  val compBilinearNorm : 'k composition_alg * 'k elt * 'k elt -> 'k

  (* `compTrace (alg, x)` evaluates the linear trace `T(x) = N(x, 1)`. *)
  val compTrace : 'k composition_alg * 'k elt -> 'k

  (* `compInvOpt (alg, x)` returns `SOME (bar(x) / N(x))` if `N(x) <> 0`, else `NONE`. *)
  val compInvOpt : 'k composition_alg * 'k elt -> 'k elt option

  (* `compIsSplit alg` returns `true` iff `alg` is constructed as split or contains a nonzero zero-norm element. *)
  val compIsSplit : 'k composition_alg -> bool

  (* `compNormMatrix alg` returns the upper-triangular quadratic form matrix `A` with `N(x) = x * A * x^T`. *)
  val compNormMatrix : 'k composition_alg -> 'k MatCtx.mat

  (* `compToMulTables alg` returns the `dim` right-multiplication matrices of `alg`. *)
  val compToMulTables : 'k composition_alg -> 'k MatCtx.mat vector

  (* `verifyCompositionIdentity (alg, x, y)` checks `N(x * y) = N(x) * N(y)`. *)
  val verifyCompositionIdentity : 'k composition_alg * 'k elt * 'k elt -> bool

  (* `verifyMoufangIdentities (alg, x, y, z)` checks all three Moufang identities on `(x, y, z)`. *)
  val verifyMoufangIdentities : 'k composition_alg * 'k elt * 'k elt * 'k elt -> bool

  (* `trialityCheck (oct, triple)` verifies that `triple = {g1, g2, g3}` is a valid octonion triality triple.

     Raises: `MathError.Error` with `Domain` if `compDim oct <> 8`.

     Equivalents: Magma V2.30 `Triality`. *)
  val trialityCheck : 'k composition_alg * 'k triality_triple -> bool

  (* `trialityFromUnit (oct, u)` builds the canonical Moufang triality triple associated to norm-1 octonion `u`.

     Raises: `MathError.Error` with `Domain` if `compDim oct <> 8` or `N(u) <> 1`. *)
  val trialityFromUnit : 'k composition_alg * 'k elt -> 'k triality_triple

  (* ---- Jordan algebras and 27-dimensional exceptional Albert algebras ---- *)

  (* `specialJordan (ctx, assocMulTables)` builds the special Jordan algebra `A^+` with `x o y = (x*y + y*x) / 2` (requires `char(K) <> 2`).

     Raises: `MathError.Error` with `Domain` if `char(K) = 2` or tables are malformed.

     Equivalents: Magma V2.30 `JordanAlgebra`. *)
  val specialJordan : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k jordan_alg

  (* `spinFactor (ctx, gramMat)` builds the Jordan spin factor `K (+) V` for symmetric bilinear form `gramMat`.

     Raises: `MathError.Error` with `Domain` if `gramMat` is not symmetric.

     Equivalents: Magma V2.30 `SpinFactor`. *)
  val spinFactor : 'k RingCtx.field_ctx * 'k MatCtx.mat -> 'k jordan_alg

  (* `albertAlgebra (oct, (g1, g2, g3))` constructs the 27-dim exceptional Albert algebra `H_3(oct, diag(g1, g2, g3))`.

     Elements are triples `((a1, a2, a3), (x1, x2, x3))` encoding `gamma`-Hermitian 3-by-3 octonion matrices
     (requires `compDim oct = 8`, `char(K) <> 2`, and `g1 * g2 * g3 <> 0`).

     Raises: `MathError.Error` with `Domain` on invalid octonion algebra, characteristic `2`, or zero weight.

     Equivalents: Magma V2.30 `AlbertAlgebra`. *)
  val albertAlgebra : 'k composition_alg * ('k * 'k * 'k) -> 'k jordan_alg

  (* `splitAlbertAlgebra ctx` constructs the 27-dimensional split Albert algebra `H_3(O_split)` over `ctx` (`char(K) <> 2`).

     Raises: `MathError.Error` with `Domain` if `char(K) = 2`.

     Equivalents: Magma V2.30 `AlbertAlgebra`. *)
  val splitAlbertAlgebra : 'k RingCtx.field_ctx -> 'k jordan_alg

  (* `jordanField j` returns the base `RingCtx.field_ctx` of Jordan algebra `j`. *)
  val jordanField : 'k jordan_alg -> 'k RingCtx.field_ctx

  (* `jordanDim j` returns the dimension of `j` (`27` for an Albert algebra). *)
  val jordanDim : 'k jordan_alg -> int

  (* `jordanKind j` returns the `non_assoc_kind` of `j`. *)
  val jordanKind : 'k jordan_alg -> non_assoc_kind

  (* `jordanOne j` returns the multiplicative identity `1` of unital `j`. *)
  val jordanOne : 'k jordan_alg -> 'k elt

  (* `jordanMul (j, x, y)` computes the commutative Jordan product `x o y`. *)
  val jordanMul : 'k jordan_alg * 'k elt * 'k elt -> 'k elt

  (* `jordanUOp (j, x, y)` evaluates the quadratic Jordan operator `U_x(y) = 2 * x o (x o y) - x^2 o y`. *)
  val jordanUOp : 'k jordan_alg * 'k elt * 'k elt -> 'k elt

  (* `jordanSharp (j, x)` computes the Freudenthal quadratic adjoint `x#` on degree-3 Albert algebras.

     Raises: `MathError.Error` with `Domain` if `j` is not a degree-3 Albert algebra. *)
  val jordanSharp : 'k jordan_alg * 'k elt -> 'k elt

  (* `jordanTrace (j, x)` computes the generic linear trace `T(x)`.

     Equivalents: Magma V2.30 `GenericTrace`. *)
  val jordanTrace : 'k jordan_alg * 'k elt -> 'k

  (* `jordanQuadTrace (j, x)` computes the generic quadratic trace `S(x)` (second coefficient of generic minimal polynomial). *)
  val jordanQuadTrace : 'k jordan_alg * 'k elt -> 'k

  (* `jordanCubicNorm (j, x)` computes the generic cubic norm `N(x)` of an Albert algebra element.

     Raises: `MathError.Error` with `Domain` if `j` is not a degree-3 Albert algebra.

     Equivalents: Magma V2.30 `GenericNorm`. *)
  val jordanCubicNorm : 'k jordan_alg * 'k elt -> 'k

  (* `jordanGenericMinPoly (j, x)` computes the generic minimal polynomial and invariants of `x` in `j`.

     Equivalents: Magma V2.30 `GenericMinimalPolynomial`. *)
  val jordanGenericMinPoly : 'k jordan_alg * 'k elt -> 'k generic_min_poly

  (* `jordanInvOpt (j, x)` returns the Jordan inverse `x^-1` when `U_x` is invertible, else `NONE`. *)
  val jordanInvOpt : 'k jordan_alg * 'k elt -> 'k elt option

  (* `verifyJordanIdentity (j, x, y)` checks `(x^2 o y) o x = x^2 o (y o x)`. *)
  val verifyJordanIdentity : 'k jordan_alg * 'k elt * 'k elt -> bool

  (* `jordanPeirceDecomposition (j, e)` computes `J = J_0(e) (+) J_{1/2}(e) (+) J_1(e)` for Jordan idempotent `e`.

     Raises: `MathError.Error` with `Domain` if `e o e <> e` or `char(K) = 2`.

     Equivalents: Magma V2.30 `PeirceDecomposition`. *)
  val jordanPeirceDecomposition : 'k jordan_alg * 'k elt -> 'k jordan_peirce

  (* `jordanDerivations bdg j` computes a basis of derivations `Der(j)` (52-dim exceptional `F_4` for Albert algebras).

     Equivalents: Magma V2.30 `DerivationAlgebra`. *)
  val jordanDerivations : budget -> 'k jordan_alg -> 'k MatCtx.mat list

  (* `jordanToMulTables j` exports the multiplication matrices of `j`. *)
  val jordanToMulTables : 'k jordan_alg -> 'k MatCtx.mat vector

  (* ---- Unified non-associative wrapper ---- *)

  (* `fromComposition alg` wraps a composition algebra as a unified `NON_ASSOC_ALG.t`. *)
  val fromComposition : 'k composition_alg -> 'k t

  (* `fromJordan alg` wraps a Jordan algebra as a unified `NON_ASSOC_ALG.t`. *)
  val fromJordan : 'k jordan_alg -> 'k t

  (* `fromMulTables (ctx, mulTables)` wraps arbitrary multiplication tables as a `NON_ASSOC_ALG.t`. *)
  val fromMulTables : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k t

  (* `kind alg` returns the `non_assoc_kind` of `alg`. *)
  val kind : 'k t -> non_assoc_kind

  (* `dim alg` returns the dimension of `alg`. *)
  val dim : 'k t -> int

  (* `mul (alg, x, y)` computes `x * y` in `alg`. *)
  val mul : 'k t * 'k elt * 'k elt -> 'k elt

  (* `algebraCtx alg` exposes `alg` as a first-class `RingCtx.algebra_ctx`. *)
  val algebraCtx : 'k t -> ('k, 'k elt) RingCtx.algebra_ctx
end
