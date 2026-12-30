(* Kac-Moody Lie algebras (`H111`) over generalized Cartan matrices: finite,
   affine, and indefinite types, real vs imaginary roots, Peterson and
   Berman-Moody root multiplicities, affine loop-central-derivation algebras,
   and Weyl-Kac character truncation.

   All root enumerations, Peterson recursions, and Weyl-Kac character expansions
   enforce `#maxKmHeight` and `#maxRoots` from `LIE_BUDGET.t`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H111` (`Kac-Moody Lie Algebras`),
   `KacMoodyLieAlgebra`, `AffineLieAlgebra`, `CartanMatrix`, `IsRealRoot`,
   `IsImaginaryRoot`, `RootMultiplicity`, `NullRoot`, `WeylKacCharacter`. *)
signature KAC_MOODY =
sig
  (* ---- Types ---- *)

  (* Explicit Lie-theory resource budget matching `LIE_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  (* Coxeter/Cartan system handle (`CARTAN.t`, refined via `where type`). *)
  type cartan_t

  (* Lie algebra handle (`LIE_ALG.t`, refined via `where type`). *)
  type 'k lie_alg

  (* Kac classification of an indecomposable generalized Cartan matrix. *)
  datatype km_kind =
      FiniteType      (* Positive-definite finite Cartan matrix (`det > 0`). *)
    | AffineType      (* Positive-semidefinite corank-1 affine Cartan matrix. *)
    | IndefiniteType  (* Hyperbolic or general indefinite generalized Cartan matrix. *)

  (* Single positive Kac-Moody root with height, real/imaginary classification, norm, and exact multiplicity. *)
  type km_root = {
    coords : IntInf.int vector,  (* Simple-root coordinate vector `[c_1, ..., c_r]` (`c_i >= 0`). *)
    height : IntInf.int,         (* Root height `sum c_i > 0`. *)
    isReal : bool,               (* `true` iff root lies in the Weyl orbit of a simple root (`(alpha|alpha) > 0`). *)
    normSquared : Rational.t,    (* Invariant bilinear norm `(alpha | alpha)` (for symmetrizable GCMs). *)
    multiplicity : IntInf.int    (* Exact dimension `dim g_alpha` (`1` for real roots; Peterson/Berman-Moody for imaginary). *)
  }

  (* Weight paired with its exact multiplicity in a truncated integrable highest-weight representation. *)
  type weight_mult = {
    weight : IntInf.int vector,
    mult : IntInf.int
  }

  (* Element of untwisted affine Kac-Moody algebra `g_hat = (g (x) Q[t, t^-1]) (+) Q*c (+) Q*d`. *)
  type affine_elt = {
    finitePart : (int * Rational.t vector) list,  (* Sorted `(loopDeg, gVec)` pairs for `sum x_n t^n`. *)
    centralCoeff : Rational.t,                    (* Coefficient of canonical central element `c`. *)
    derivationCoeff : Rational.t                  (* Coefficient of degree derivation `d = t * d/dt`. *)
  }

  (* Immutable Kac-Moody Lie algebra descriptor determined by a generalized Cartan matrix `A`. *)
  type t

  (* ---- Construction and classification ---- *)

  (* `fromGCM bdg mat` validates generalized Cartan matrix `mat` and builds its Kac-Moody Lie algebra.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` if `mat` is not a valid GCM.

     Equivalents: Magma V2.30 `KacMoodyLieAlgebra`. *)
  val fromGCM : budget -> IntMat.t -> t

  (* `fromCartan bdg c` constructs the Kac-Moody Lie algebra for crystallographic `CARTAN.t` system `c`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `c` is non-crystallographic. *)
  val fromCartan : budget -> cartan_t -> t

  (* `affineFromFiniteName bdg name` constructs the untwisted affine Kac-Moody algebra `g~` for irreducible finite `name`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `name` is not irreducible finite crystallographic.

     Equivalents: Magma V2.30 `AffineLieAlgebra`. *)
  val affineFromFiniteName : budget -> string -> t

  (* `twistedAffine bdg (name, order)` builds twisted affine algebra `X_n^(order)` (`order in {2, 3}`, e.g. `("A2", 2)`, `("D4", 3)`).

     Raises: `MathError.Error` with `Domain` or `Budget` on unsupported twist parameters. *)
  val twistedAffine : budget -> string * int -> t

  (* `rank km` returns the number of simple roots (rows/columns of the GCM). *)
  val rank : t -> int

  (* `gcm km` returns the generalized Cartan matrix `A` of `km`.

     Equivalents: Magma V2.30 `CartanMatrix`. *)
  val gcm : t -> IntMat.t

  (* `kind km` classifies `km` as `FiniteType`, `AffineType`, or `IndefiniteType`. *)
  val kind : t -> km_kind

  (* `isSymmetrizable km` returns `true` iff there exists a positive diagonal matrix `D` making `D * A` symmetric. *)
  val isSymmetrizable : t -> bool

  (* `symmetrizerOpt km` returns minimal positive integer diagonal entries `D` with `D * A` symmetric, else `NONE`. *)
  val symmetrizerOpt : t -> IntInf.int vector option

  (* `kacLabelsOpt km` returns the minimal positive integer marks `[a_0, ..., a_l]` with `A * a = 0` for affine `km`, else `NONE`. *)
  val kacLabelsOpt : t -> IntInf.int vector option

  (* `dualKacLabelsOpt km` returns the dual Kac marks `[a_0^v, ..., a_l^v]` with `a^v * A = 0` for affine `km`, else `NONE`. *)
  val dualKacLabelsOpt : t -> IntInf.int vector option

  (* `nullRootOpt km` returns the primitive positive imaginary null root `delta = sum a_i alpha_i` for affine `km`.

     Equivalents: Magma V2.30 `NullRoot`. *)
  val nullRootOpt : t -> IntInf.int vector option

  (* `canonicalCentralOpt km` returns the coroot coordinates of canonical central element `c = sum a_i^v alpha_i^v` for affine `km`. *)
  val canonicalCentralOpt : t -> IntInf.int vector option

  (* ---- Roots, Peterson / Berman-Moody multiplicities, affine bracket, and Weyl-Kac ---- *)

  (* `innerProduct (km, u, v)` evaluates the symmetric invariant form `(u | v)` on simple-root vectors for symmetrizable `km`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `km` is non-symmetrizable or lengths mismatch. *)
  val innerProduct : t * IntInf.int vector * IntInf.int vector -> Rational.t

  (* `simpleReflection (km, i, alpha)` applies Weyl reflection `s_i` (`1 <= i <= rank km`) to simple-root vector `alpha`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch`. *)
  val simpleReflection : t * int * IntInf.int vector -> IntInf.int vector

  (* `isRealRoot bdg (km, alpha)` tests whether `alpha` is a real root (Weyl-conjugate to a simple root).

     Equivalents: Magma V2.30 `IsRealRoot`. *)
  val isRealRoot : budget -> t * IntInf.int vector -> bool

  (* `isImaginaryRoot bdg (km, alpha)` tests whether `alpha` is an imaginary root (in the Weyl orbit of the Tits cone interior `K`).

     Equivalents: Magma V2.30 `IsImaginaryRoot`. *)
  val isImaginaryRoot : budget -> t * IntInf.int vector -> bool

  (* `rootMultiplicity bdg (km, alpha)` computes exact `dim g_alpha` via Peterson's (or Berman-Moody's) recursive formula.

     Returns `MathError.Undetermined` with height reached if `height alpha` exceeds `#maxKmHeight bdg`.

     Equivalents: Magma V2.30 `RootMultiplicity`. *)
  val rootMultiplicity : budget -> t * IntInf.int vector -> (IntInf.int, int) MathError.decision

  (* `positiveRootsUpToHeight bdg (km, maxHeight)` enumerates all positive real and imaginary roots of height `<= maxHeight`. *)
  val positiveRootsUpToHeight : budget -> t * int -> (km_root list, km_root list) MathError.decision

  (* `realRootsUpToHeight bdg (km, maxHeight)` enumerates all positive real roots of height `<= maxHeight`. *)
  val realRootsUpToHeight :
      budget -> t * int -> (IntInf.int vector list, IntInf.int vector list) MathError.decision

  (* `imaginaryRootsUpToHeight bdg (km, maxHeight)` enumerates all positive imaginary roots of height `<= maxHeight` with multiplicities. *)
  val imaginaryRootsUpToHeight : budget -> t * int -> (km_root list, km_root list) MathError.decision

  (* `finiteSubalgebraOpt bdg km` returns `SOME g` for untwisted affine `km = g_hat`, or `NONE` otherwise. *)
  val finiteSubalgebraOpt : budget -> t -> Rational.t lie_alg option

  (* `affineZero km` returns the zero element of untwisted affine `km`. *)
  val affineZero : t -> affine_elt

  (* `affineCentral km` returns the canonical central element `c` of untwisted affine `km`. *)
  val affineCentral : t -> affine_elt

  (* `affineDerivation km` returns the scaling derivation `d` of untwisted affine `km`. *)
  val affineDerivation : t -> affine_elt

  (* `affineBracket bdg (km, x, y)` evaluates the affine Lie bracket `[x, y]` in `g_hat = (g (x) Q[t, t^-1]) (+) Q*c (+) Q*d`.

     Raises: `MathError.Error` with `Domain` if `km` is not an untwisted affine Lie algebra. *)
  val affineBracket : budget -> t * affine_elt * affine_elt -> affine_elt

  (* `weylKacCharacter bdg (km, highestWeight, maxDepth)` computes truncated weight multiplicities of `L(highestWeight)` to depth `maxDepth`.

     Raises: `MathError.Error` with `Domain` if `highestWeight` is not dominant integral.

     Equivalents: Magma V2.30 `WeylKacCharacter`. *)
  val weylKacCharacter :
      budget -> t * IntInf.int vector * int -> (weight_mult list, weight_mult list) MathError.decision
end
