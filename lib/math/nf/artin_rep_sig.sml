(* Tim Dokchitser's Artin representations (`H48`) over `Q` with exact
   Dixon-Schneider character tables, `GaloisFk` Galois groups, `LocalField`
   higher ramification filtrations, exact Artin and Swan conductors (satisfying
   the Conductor-Discriminant formula), Dokchitser Frobenius identification,
   local Euler factors at all unramified and ramified primes, complex
   conjugation eigenvalues, global Artin root numbers, and `LSeries` bridges.

   Zero mutable `ref` caches: all character tables, ramification filtrations,
   and Frobenius identification polynomials live inside immutable `field_ctx`
   handles.

   Area: Mathematics

   Equivalents: Magma V2.30 H48 `ArtinRepresentations`, `ArtinRepresentation`,
   `Degree`, `Character`, `Conductor`, `EulerFactor`, `FrobeniusElement`,
   `DirectSum`, `TensorProduct`, `Determinant`, `Induction`, `Restriction`,
   `Decompose`, `RootNumber`, `Indicator`, `LSeries`; PARI/GP `lfunartin`. *)
signature ARTIN_REP =
sig
  (* ---- Types ---- *)

  (* Explicit resource budget matching `GroupBudget.t` and `GaloisFk.budget`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Immutable Galois field context carrying `Gal(f / Q)`, character table, and local ramification data. *)
  type field_ctx

  (* Immutable Artin representation (genuine or virtual) attached to a `field_ctx`. *)
  type t

  (* Local ramification filtration and Frobenius lift at a prime `p` embedded in `Gal(f / Q)`. *)
  type ram_data = {
    prime : IntInf.int,                     (* Rational prime `p`. *)
    decompOrder : int,                      (* Decomposition group order `|D_p| = e * f`. *)
    inertiaOrder : int,                     (* Inertia subgroup order `|G_0| = e`. *)
    wildInertiaOrder : int,                 (* Wild inertia subgroup order `|G_1|`. *)
    ramSteps : (int * Perm.t list) list,    (* Lower ramification chain `[(i, G_i)]` for `i >= 0` down to trivial group. *)
    frobLift : Perm.t                       (* Frobenius lift `phi_p in D_p` inducing `x |-> x^p` on residue field. *)
  }

  (* Bridge record exporting all analytic `L`-series invariants directly to `LSeries` and `LFun`. *)
  type lseries_data = {
    conductor : IntInf.int,                                          (* Exact Artin conductor `N(rho)`. *)
    gammaShifts : int list,                                          (* Gamma shifts `[0, ..., 0, 1, ..., 1]` (`dimPlus` zeros, `dimMinus` ones). *)
    eulerFactorAtPrime : int -> IntInf.int -> ComplexBall.t PolyCtx.poly, (* `eulerFactorAtPrime prec p` returns `P_p(T)`. *)
    degree : int,                                                    (* Representation dimension `dim(rho)`. *)
    isSelfDual : bool                                                (* `true` iff character values are real (`rho = rho^*`). *)
  }

  (* ---- Field context initialization and character table inspection ---- *)

  (* `initField bdg prec poly` initializes an Artin representation context for irreducible `poly in Z[x]` at `prec` bits.

     Computes `Gal(poly / Q)` via `GaloisFk`, exact Dixon-Schneider irreducible characters,
     complex conjugation class, Dokchitser Frobenius identification polynomials, and
     local ramification filtrations at every prime dividing `disc(poly)`.

     Raises: `MathError.Error` with `Domain`, `NotIrreducible`, `Precision`, or `Budget`.

     Equivalents: Magma V2.30 H48 `ArtinRepresentations`. *)
  val initField : budget -> int -> IntPoly.t -> field_ctx

  (* `fieldPoly ctx` returns the monic defining polynomial of `ctx`. *)
  val fieldPoly : field_ctx -> IntPoly.t

  (* `galoisFk ctx` returns the underlying `GaloisFk.t` handle of `ctx`. *)
  val galoisFk : field_ctx -> GaloisFk.t

  (* `galoisGroup ctx` returns the exact Galois permutation group `Gal(f / Q)`. *)
  val galoisGroup : field_ctx -> PermGroup.t

  (* `conjClasses ctx` returns the conjugacy classes `[C_0, ..., C_{r-1}]` of `galoisGroup ctx` (`C_0 = {id}`). *)
  val conjClasses : field_ctx -> PermSubgroups.conj_class list

  (* `classIndex (ctx, g)` maps permutation `g in galoisGroup ctx` to its 0-based conjugacy class index. *)
  val classIndex : field_ctx * Perm.t -> int

  (* `irredReps ctx` returns all irreducible Artin representations of `ctx` in character-table order.

     Equivalents: Magma V2.30 H48 `ArtinRepresentations`. *)
  val irredReps : field_ctx -> t list

  (* `ramifiedPrimes ctx` returns all primes `p` dividing `disc(fieldPoly ctx)` in ascending order. *)
  val ramifiedPrimes : field_ctx -> IntInf.int list

  (* `ramificationData (ctx, p)` returns the exact local ramification filtration and Frobenius lift at prime `p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime. *)
  val ramificationData : field_ctx * IntInf.int -> ram_data

  (* `frobeniusClass (ctx, p)` returns the 0-based conjugacy class index of `Frob_p` for unramified prime `p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `p` is ramified.

     Equivalents: Magma V2.30 H48 `FrobeniusElement`. *)
  val frobeniusClass : field_ctx * IntInf.int -> int

  (* ---- Representation constructors ---- *)

  (* `fromGaloisChar (ctx, charVals)` builds an Artin representation from class-function values aligned with `conjClasses ctx`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length charVals <> List.length (conjClasses ctx)`.

     Equivalents: Magma V2.30 H48 `ArtinRepresentation`. *)
  val fromGaloisChar : field_ctx * ComplexBall.t vector -> t

  (* `trivial ctx` returns the 1-dimensional trivial Artin representation on `ctx`. *)
  val trivial : field_ctx -> t

  (* `fromQuadraticField bdg prec disc` constructs the 1-dimensional quadratic Artin representation for fundamental discriminant `disc`.

     Raises: `MathError.Error` with `Domain` if `disc` is not a non-trivial fundamental quadratic discriminant. *)
  val fromQuadraticField : budget -> int -> IntInf.int -> t

  (* `fromDirichletChar bdg prec (znGroup, chi)` constructs the 1-dimensional Artin representation corresponding to Dirichlet character `chi`. *)
  val fromDirichletChar : budget -> int -> ZnStar.group * ZnStar.dchar -> t

  (* `regularRep ctx` returns the regular Artin representation `C[G]` of dimension `|G|`. *)
  val regularRep : field_ctx -> t

  (* `permRep ctx` returns the degree-`n` permutation representation `Ind_{Stab(1)}^G(1)` of `fieldPoly ctx`. *)
  val permRep : field_ctx -> t

  (* `cosetPermRep (ctx, sub)` returns the permutation representation `Ind_sub^G(1)` on right cosets `sub \ G`.

     Raises: `MathError.Error` with `Domain` if `sub` is not a subgroup of `galoisGroup ctx`. *)
  val cosetPermRep : field_ctx * PermGroup.t -> t

  (* ---- Representation algebra ---- *)

  (* `directSum (r1, r2)` returns the direct sum `r1 (+) r2`.

     Raises: `MathError.Error` with `RingMismatch` if `r1` and `r2` belong to incompatible fields.

     Equivalents: Magma V2.30 H48 `DirectSum`. *)
  val directSum : t * t -> t

  (* `tensorProduct (r1, r2)` returns the tensor product `r1 (x) r2`.

     Raises: `MathError.Error` with `RingMismatch` if `r1` and `r2` belong to incompatible fields.

     Equivalents: Magma V2.30 H48 `TensorProduct`. *)
  val tensorProduct : t * t -> t

  (* `dual r` returns the contragredient (complex-conjugate) representation `r^*`.

     Equivalents: Magma V2.30 H48 `Dual`. *)
  val dual : t -> t

  (* `twist (r, chi1d)` returns the twist `r (x) chi1d` by 1-dimensional representation `chi1d`.

     Raises: `MathError.Error` with `RingMismatch` or `Domain` if fields differ or `degree chi1d <> 1`. *)
  val twist : t * t -> t

  (* `determinant prec r` computes the 1-dimensional determinant representation `det(r)` at `prec` bits.

     Equivalents: Magma V2.30 H48 `Determinant`. *)
  val determinant : int -> t -> t

  (* `restriction bdg (r, sub)` restricts representation `r` to subgroup `sub <= G`, returning class values on `sub`.

     Raises: `MathError.Error` with `Domain` if `sub` is not a subgroup of `galoisGroup (context r)`.

     Equivalents: Magma V2.30 H48 `Restriction`. *)
  val restriction : budget -> t * PermGroup.t -> {subgroup : PermGroup.t, classes : PermSubgroups.conj_class list, values : ComplexBall.t vector}

  (* `induction bdg (ctx, sub, subChar)` induces a class function `subChar : Perm.t -> ComplexBall.t` on `sub <= G` up to `G`.

     Raises: `MathError.Error` with `Domain` if `sub` is not a subgroup of `galoisGroup ctx`.

     Equivalents: Magma V2.30 H48 `Induction`. *)
  val induction : budget -> field_ctx * PermGroup.t * (Perm.t -> ComplexBall.t) -> t

  (* `decompose r` decomposes `r` into irreducible constituents `[(irredRep, multiplicity)]` with nonzero multiplicities.

     Equivalents: Magma V2.30 H48 `Decompose`. *)
  val decompose : t -> (t * int) list

  (* ---- Inspection, conductors, Euler factors, Gamma factors, root numbers, and L-series ---- *)

  (* `context r` returns the underlying `field_ctx` of `r`. *)
  val context : t -> field_ctx

  (* `degree r` returns the dimension `dim(r) = chi(1)`.

     Equivalents: Magma V2.30 H48 `Degree`. *)
  val degree : t -> int

  (* `character r` returns the character values of `r` aligned with `conjClasses (context r)`.

     Equivalents: Magma V2.30 H48 `Character`. *)
  val character : t -> ComplexBall.t vector

  (* `evalAt (r, g)` evaluates the character of `r` at permutation `g in galoisGroup (context r)`. *)
  val evalAt : t * Perm.t -> ComplexBall.t

  (* `innerProduct prec (r1, r2)` computes the character inner product `<chi_1, chi_2>_G` at `prec` bits. *)
  val innerProduct : int -> t * t -> ComplexBall.t

  (* `isIrreducible r` returns `true` iff `r` is a genuine irreducible Artin representation (`<r, r> = 1`). *)
  val isIrreducible : t -> bool

  (* `isSelfDual r` returns `true` iff all character values of `r` are real (`chi = chi^*`). *)
  val isSelfDual : t -> bool

  (* `frobeniusSchurIndicator r` returns the Frobenius-Schur indicator `nu_2(r)` in `{~1, 0, 1}` for irreducible `r` (or sum over constituents).

     Equivalents: Magma V2.30 H48 `Indicator`. *)
  val frobeniusSchurIndicator : t -> int

  (* `conductorExponent (r, p)` returns the exact local Artin conductor exponent `f_p(r)` at prime `p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 H48 `Conductor`. *)
  val conductorExponent : t * IntInf.int -> int

  (* `swanConductor (r, p)` returns the exact local Swan (wild) conductor exponent `sw_p(r)` at prime `p`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime. *)
  val swanConductor : t * IntInf.int -> int

  (* `conductor r` returns the exact global Artin conductor `N(r) = prod_p p^{f_p(r)}`.

     Equivalents: Magma V2.30 H48 `Conductor`; PARI/GP `lfunconductor`. *)
  val conductor : t -> IntInf.int

  (* `complexConjEigenvalues r` returns `(dimPlus, dimMinus)` counting `+1` and `-1` eigenvalues of complex conjugation.

     Equivalents: Magma V2.30 H48 `GammaFactors`. *)
  val complexConjEigenvalues : t -> {dimPlus : int, dimMinus : int}

  (* `eulerFactor prec (r, p)` computes the exact local Euler polynomial `P_p(T) = det(1 - T * rho(Frob_p) | V^{I_p})` at any prime `p` (unramified or ramified).

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Precision` if `prec < 1`.

     Equivalents: Magma V2.30 H48 `EulerFactor`; PARI/GP `lfunartin`. *)
  val eulerFactor : int -> t * IntInf.int -> ComplexBall.t PolyCtx.poly

  (* `eulerFactorRatOpt (r, p)` returns `SOME P_p(T)` as an exact `RatPoly.t` when all coefficients of `P_p(T)` are rational, else `NONE`.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime. *)
  val eulerFactorRatOpt : t * IntInf.int -> RatPoly.t option

  (* `dirichletCoeffs prec (r, maxN)` computes the first `maxN` Dirichlet series coefficients `[a_1, ..., a_maxN]` of `L(r, s)`.

     Raises: `MathError.Error` with `Domain` if `maxN < 0` or `Precision` if `prec < 1`. *)
  val dirichletCoeffs : int -> t * int -> ComplexBall.t vector

  (* `rootNumber prec r` computes the global Artin root number `W(r)` (`|W(r)| = 1`) at `prec` bits.

     Uses exact Frohlich-Queyrut sign `+1` for orthogonal representations, exact Dirichlet Gauss sums
     for 1-dimensional characters, and Dokchitser functional-equation recovery (`LSeries.rootRes`)
     for symplectic and general non-real higher-dimensional representations.

     Raises: `MathError.Error` with `Precision` if `prec < 1`.

     Equivalents: Magma V2.30 H48 `RootNumber`; PARI/GP `lfunrootres`. *)
  val rootNumber : int -> t -> ComplexBall.t

  (* `lSeriesData r` exports `{conductor, gammaShifts, eulerFactorAtPrime, degree, isSelfDual}` for direct `LFun` / `LSeries` bridging.

     Equivalents: Magma V2.30 H48 `LSeries`. *)
  val lSeriesData : t -> lseries_data

  (* `toLSeriesSpec prec r` constructs a ready-to-evaluate `LSeries.spec` for `L(r, s)`.

     Equivalents: Magma V2.30 H48 `LSeries`; PARI/GP `lfunartin`. *)
  val toLSeriesSpec : int -> t -> LSeries.spec
end
