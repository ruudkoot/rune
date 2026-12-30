(* Finite crystallographic and non-crystallographic root systems (`H106`) over
   `Q`, real cyclotomic subfields, and `AlgClosure`.

   Generates exact roots and coroots (including non-crystallographic `H_3`,
   `H_4`, `I_2(m)` over exact cyclotomic numbers with zero `lib/math/nf`
   dependency), positive/negative/simple roots, heights, extraspecial signs,
   simple reflections, root/weight/coroot/coweight lattices, Weyl orbits, and
   dominance reduction.

   Area: Mathematics

   Equivalents: Magma V2.30 `H106` (`Root Systems`), `RootSystem`,
   `SimpleRoots`, `SimpleCoroots`, `PositiveRoots`, `NegativeRoots`, `Roots`,
   `Coroots`, `RootHeight`, `RootPosition`, `HighestRoot`, `ExtraspecialPairs`,
   `LieConstant_N`, `SimpleReflectionMatrices`, `SimpleReflectionPermutations`,
   `CoxeterForm`, `DominantWeight`, `WeightOrbit`, `Dual`; GAP 4.12.1
   `RootSystem`. *)
signature ROOT_SYS =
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

  (* Exact cyclotomic number in `Q(zeta_conductor)` reduced modulo `Phi_conductor(x)`, matching `CHAR_TABLE.cyc_val`. *)
  type cyc_val = {
    conductor : int,
    coeffs : Rational.t vector
  }

  (* Coxeter/Cartan system handle (`CARTAN.t`, refined via `where type`). *)
  type cartan_t

  (* Canonical Cartan name handle (`CARTAN.cartan_name`, refined via `where type`). *)
  type cartan_name

  (* Scalar field domain used for root/coroot coordinates. *)
  datatype scalar_domain =
      RationalDomain     (* Exact `Q` coordinates (all crystallographic root systems). *)
    | CyclotomicDomain   (* Real cyclotomic subfield `Q(zeta_m)` (`H_3`, `H_4`, `I_2(m)`). *)
    | AlgClosureDomain   (* Constructive `AlgClosure` representation. *)

  (* Metadata for a single root indexed in `0 .. 2*numPosRoots - 1`. *)
  type root_info = {
    index : int,                    (* 0-based root index (`0..rank-1` simple, `0..N-1` positive, `N..2N-1` negative). *)
    rootCoords : Rational.t vector, (* Ambient root coordinates (empty if non-crystallographic). *)
    corootCoords : Rational.t vector, (* Ambient coroot coordinates (empty if non-crystallographic). *)
    simpleCoords : Rational.t vector, (* Coordinates in the simple-root basis. *)
    height : IntInf.int,            (* Sum of simple-root coordinates (`> 0` for positive roots). *)
    isPositive : bool,              (* `true` iff `index < numPosRoots`. *)
    isSimple : bool,                (* `true` iff `0 <= index < rank`. *)
    isShort : bool,                 (* `true` iff root has minimal squared length in its component. *)
    isLong : bool                   (* `true` iff root has maximal squared length in its component. *)
  }

  (* Root string `beta - p*alpha, ..., beta + q*alpha` through `beta` in direction `alpha`. *)
  type root_string = {
    p : int,           (* Maximal non-negative integer `p` with `beta - p*alpha` a root. *)
    q : int,           (* Maximal non-negative integer `q` with `beta + q*alpha` a root. *)
    indices : int list (* Ordered root indices from `beta - p*alpha` to `beta + q*alpha`. *)
  }

  (* Immutable finite root system `(V, Phi, V^*, Phi^v)`. *)
  type t

  (* ---- Construction and structural transforms ---- *)

  (* `fromCartan bdg c` constructs the canonical root system for finite Coxeter/Cartan system `c`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `c` is infinite or exceeds `#maxRoots bdg`.

     Equivalents: Magma V2.30 `RootSystem`. *)
  val fromCartan : budget -> cartan_t -> t

  (* `fromName bdg text` parses finite Cartan name `text` and builds its root system.

     Raises: `MathError.Error` with `Domain` or `Budget` on invalid, infinite, or oversized types.

     Equivalents: Magma V2.30 `RootSystem`. *)
  val fromName : budget -> string -> t

  (* `fromCartanMatrix bdg mat` constructs the crystallographic root system with Cartan matrix `mat`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `mat` is not a finite Cartan matrix. *)
  val fromCartanMatrix : budget -> IntMat.t -> t

  (* `fromRootsAndCoroots bdg {simpleRoots, simpleCoroots}` builds a rational root system from simple root/coroot row matrices.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` if pairing is not a finite Cartan matrix. *)
  val fromRootsAndCoroots : budget -> {simpleRoots : RatMat.t, simpleCoroots : RatMat.t} -> t

  (* `fromCyclotomicRoots bdg {simpleRoots, simpleCoroots}` builds a root system over exact cyclotomic scalars (for `H_3`, `H_4`, `I_2(m)`).

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget` if the generated system is not finite. *)
  val fromCyclotomicRoots :
      budget -> {simpleRoots : cyc_val MatCtx.mat, simpleCoroots : cyc_val MatCtx.mat} -> t

  (* `directSum (r1, r2)` builds the orthogonal direct sum root system `r1 (+) r2`. *)
  val directSum : t * t -> t

  (* `dual r` returns the dual root system swapping roots and coroots.

     Equivalents: Magma V2.30 `Dual`. *)
  val dual : t -> t

  (* `subSystem bdg (r, rootIndices)` constructs the closed root subsystem generated by `rootIndices`.

     Raises: `MathError.Error` with `Domain` or `Budget` on out-of-range indices or oversized closure. *)
  val subSystem : budget -> t * int list -> t

  (* ---- Basic invariants and root/coroot access ---- *)

  (* `rank r` returns the semisimple rank (number of simple roots).

     Equivalents: Magma V2.30 `Rank`. *)
  val rank : t -> int

  (* `dimension r` returns the ambient space dimension (`>= rank r`).

     Equivalents: Magma V2.30 `Dimension`. *)
  val dimension : t -> int

  (* `cartan r` returns the underlying `CARTAN.t` descriptor of `r`. *)
  val cartan : t -> cartan_t

  (* `cartanName r` returns the canonical `CARTAN.cartan_name` of `r`. *)
  val cartanName : t -> cartan_name

  (* `cartanMatrix r` returns the integral Cartan matrix of crystallographic `r`.

     Raises: `MathError.Error` with `Domain` if `r` is non-crystallographic. *)
  val cartanMatrix : t -> IntMat.t

  (* `coxeterMatrix r` returns the Coxeter matrix of `r`. *)
  val coxeterMatrix : t -> IntMat.t

  (* `scalarDomain r` returns whether `r` lives over `Q`, real cyclotomics, or `AlgClosure`. *)
  val scalarDomain : t -> scalar_domain

  (* `isCrystallographic r` returns `true` iff all root-coroot pairings are integers. *)
  val isCrystallographic : t -> bool

  (* `isIrreducible r` returns `true` iff `r` is connected and has positive rank. *)
  val isIrreducible : t -> bool

  (* `isReduced r` returns `true` iff `2 * alpha` is never a root for any root `alpha`. *)
  val isReduced : t -> bool

  (* `numPosRoots r` returns the count `N` of positive roots of `r`.

     Equivalents: Magma V2.30 `NumPosRoots`. *)
  val numPosRoots : t -> int

  (* `numRoots r` returns the total root count `2 * numPosRoots r`. *)
  val numRoots : t -> int

  (* `simpleRoots r` returns the `rank x dimension` rational matrix of simple roots.

     Raises: `MathError.Error` with `Domain` if `r` is non-crystallographic; use `simpleRootsCyc` instead.

     Equivalents: Magma V2.30 `SimpleRoots`. *)
  val simpleRoots : t -> RatMat.t

  (* `simpleCoroots r` returns the `rank x dimension` rational matrix of simple coroots.

     Raises: `MathError.Error` with `Domain` if `r` is non-crystallographic; use `simpleCorootsCyc` instead.

     Equivalents: Magma V2.30 `SimpleCoroots`. *)
  val simpleCoroots : t -> RatMat.t

  (* `simpleRootsCyc r` returns the `rank x dimension` cyclotomic matrix of simple roots (supports `H_3`, `H_4`, `I_2(m)`). *)
  val simpleRootsCyc : t -> cyc_val MatCtx.mat

  (* `simpleCorootsCyc r` returns the `rank x dimension` cyclotomic matrix of simple coroots. *)
  val simpleCorootsCyc : t -> cyc_val MatCtx.mat

  (* `simpleRootsAlgClosure r` embeds the simple roots into an exact `Rational.t AlgClosure.closure`. *)
  val simpleRootsAlgClosure : t -> Rational.t AlgClosure.closure * Rational.t AlgClosure.elt MatCtx.mat

  (* `roots r` returns all `2 * N` rational roots (`0..rank-1` simple, `0..N-1` positive, `N..2N-1` negatives).

     Raises: `MathError.Error` with `Domain` if `r` is non-crystallographic.

     Equivalents: Magma V2.30 `Roots`. *)
  val roots : t -> Rational.t vector vector

  (* `rootsCyc r` returns all `2 * N` roots as exact cyclotomic vectors. *)
  val rootsCyc : t -> cyc_val vector vector

  (* `coroots r` returns all `2 * N` rational coroots aligned with `roots r`.

     Raises: `MathError.Error` with `Domain` if `r` is non-crystallographic.

     Equivalents: Magma V2.30 `Coroots`. *)
  val coroots : t -> Rational.t vector vector

  (* `corootsCyc r` returns all `2 * N` coroots as exact cyclotomic vectors. *)
  val corootsCyc : t -> cyc_val vector vector

  (* `positiveRoots r` returns the `N` positive rational roots.

     Raises: `MathError.Error` with `Domain` if `r` is non-crystallographic.

     Equivalents: Magma V2.30 `PositiveRoots`. *)
  val positiveRoots : t -> Rational.t vector vector

  (* `negativeRoots r` returns the `N` negative rational roots.

     Raises: `MathError.Error` with `Domain` if `r` is non-crystallographic.

     Equivalents: Magma V2.30 `NegativeRoots`. *)
  val negativeRoots : t -> Rational.t vector vector

  (* ---- Heights, root strings, extraspecial signs, and Coxeter form ---- *)

  (* `rootInfo (r, idx)` returns full metadata for 0-based root index `idx`.

     Raises: `MathError.Error` with `Domain` if `idx < 0` or `idx >= numRoots r`. *)
  val rootInfo : t * int -> root_info

  (* `rootPosition (r, v)` returns `SOME idx` if rational vector `v` is a root of `r`, else `NONE`.

     Equivalents: Magma V2.30 `RootPosition`. *)
  val rootPosition : t * Rational.t vector -> int option

  (* `rootPositionCyc (r, v)` returns `SOME idx` if cyclotomic vector `v` is a root of `r`, else `NONE`. *)
  val rootPositionCyc : t * cyc_val vector -> int option

  (* `rootHeight (r, idx)` returns the integer height of root `idx` (valid for crystallographic `r`).

     Raises: `MathError.Error` with `Domain` if `idx` is out of range or `r` is non-crystallographic.

     Equivalents: Magma V2.30 `RootHeight`. *)
  val rootHeight : t * int -> IntInf.int

  (* `highestRootIndex r` returns `SOME idx` of the highest root for irreducible crystallographic `r`, else `NONE`. *)
  val highestRootIndex : t -> int option

  (* `highestShortRootIndex r` returns `SOME idx` of the highest short root for irreducible crystallographic `r`, else `NONE`. *)
  val highestShortRootIndex : t -> int option

  (* `isPositiveRoot (r, idx)` returns `true` iff `0 <= idx < numPosRoots r`. *)
  val isPositiveRoot : t * int -> bool

  (* `negateRootIndex (r, idx)` returns the index of `-alpha_idx`.

     Raises: `MathError.Error` with `Domain` if `idx` is out of range. *)
  val negateRootIndex : t * int -> int

  (* `sumRootIndex (r, i, j)` returns `SOME k` iff `alpha_i + alpha_j = alpha_k` is a root.

     Raises: `MathError.Error` with `Domain` if `i` or `j` is out of range. *)
  val sumRootIndex : t * int * int -> int option

  (* `rootString (r, alphaIdx, betaIdx)` computes the `alpha`-root string through `beta`.

     Raises: `MathError.Error` with `Domain` if either index is out of range or `r` is non-crystallographic. *)
  val rootString : t * int * int -> root_string

  (* `extraspecialPairs r` returns minimal-index extraspecial pairs `(i, j)` for every non-simple positive root.

     Equivalents: Magma V2.30 `ExtraspecialPairs`. *)
  val extraspecialPairs : t -> (int * int) vector

  (* `extraspecialSign (r, i, j)` returns canonical Chevalley extraspecial sign in `{~1, 0, 1}` for `(alpha_i, alpha_j)`. *)
  val extraspecialSign : t * int * int -> int

  (* `lieConstantN (r, i, j)` returns the Chevalley structure constant `N_{alpha_i, alpha_j}` (`0` if sum not a root).

     Equivalents: Magma V2.30 `LieConstant_N`. *)
  val lieConstantN : t * int * int -> IntInf.int

  (* `coxeterForm r` returns a Weyl-invariant positive-definite symmetric Gram matrix on root space.

     Raises: `MathError.Error` with `Domain` if `r` is non-crystallographic.

     Equivalents: Magma V2.30 `CoxeterForm`. *)
  val coxeterForm : t -> RatMat.t

  (* `rootNorm (r, idx)` returns the squared length of root `idx` under `coxeterForm r`.

     Raises: `MathError.Error` with `Domain` if `idx` is out of range or `r` is non-crystallographic. *)
  val rootNorm : t * int -> Rational.t

  (* `isShortRoot (r, idx)` returns `true` iff root `idx` has minimal squared length in its irreducible component. *)
  val isShortRoot : t * int -> bool

  (* `isLongRoot (r, idx)` returns `true` iff root `idx` has maximal squared length in its irreducible component. *)
  val isLongRoot : t * int -> bool

  (* ---- Reflections, lattices, Weyl orbits, and dominance reduction ---- *)

  (* `simpleReflectionMatrix (r, i)` returns the rational reflection matrix `s_i` (`1 <= i <= rank r`).

     Raises: `MathError.Error` with `Domain` if `i` is out of range or `r` is non-crystallographic.

     Equivalents: Magma V2.30 `SimpleReflectionMatrices`. *)
  val simpleReflectionMatrix : t * int -> RatMat.t

  (* `simpleReflectionMatrixCyc (r, i)` returns the cyclotomic reflection matrix `s_i` (`1 <= i <= rank r`).

     Raises: `MathError.Error` with `Domain` if `i` is out of range. *)
  val simpleReflectionMatrixCyc : t * int -> cyc_val MatCtx.mat

  (* `reflectionMatrix (r, idx)` returns the rational reflection matrix `s_{alpha_idx}`.

     Raises: `MathError.Error` with `Domain` if `idx` is out of range or `r` is non-crystallographic. *)
  val reflectionMatrix : t * int -> RatMat.t

  (* `reflectionPerm (r, idx)` returns the right-action permutation of `s_{alpha_idx}` on `{1, ..., numRoots r}`.

     Raises: `MathError.Error` with `Domain` if `idx` is out of range. *)
  val reflectionPerm : t * int -> Perm.t

  (* `simpleReflectionPerms r` returns the `rank r` simple reflection permutations on `{1, ..., numRoots r}`.

     Equivalents: Magma V2.30 `SimpleReflectionPermutations`. *)
  val simpleReflectionPerms : t -> Perm.t vector

  (* `reflectRoot (r, i, v)` applies simple reflection `s_i` (`1 <= i <= rank r`) to root-space vector `v`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch`. *)
  val reflectRoot : t * int * Rational.t vector -> Rational.t vector

  (* `reflectWeight (r, i, w)` applies simple reflection `s_i` (`1 <= i <= rank r`) to fundamental-weight vector `w`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch`. *)
  val reflectWeight : t * int * Rational.t vector -> Rational.t vector

  (* `rootLatticeBasis r` returns the basis matrix of the root lattice `Q(Phi)` in ambient coordinates. *)
  val rootLatticeBasis : t -> RatMat.t

  (* `corootLatticeBasis r` returns the basis matrix of the coroot lattice `Q(Phi^v)`. *)
  val corootLatticeBasis : t -> RatMat.t

  (* `weightLatticeBasis r` returns the basis matrix of the fundamental weight lattice `P(Phi)`. *)
  val weightLatticeBasis : t -> RatMat.t

  (* `coweightLatticeBasis r` returns the basis matrix of the fundamental coweight lattice `P(Phi^v)`. *)
  val coweightLatticeBasis : t -> RatMat.t

  (* `rootToWeightCoords (r, v)` converts simple-root coordinates `v` into fundamental-weight coordinates. *)
  val rootToWeightCoords : t * Rational.t vector -> Rational.t vector

  (* `weightToRootCoords (r, w)` converts fundamental-weight coordinates `w` into simple-root coordinates. *)
  val weightToRootCoords : t * Rational.t vector -> Rational.t vector

  (* `isDominantWeight (r, w)` returns `true` iff every coordinate of fundamental-weight vector `w` is non-negative. *)
  val isDominantWeight : t * Rational.t vector -> bool

  (* `dominantWeight (r, w)` reduces fundamental-weight vector `w` to its unique dominant Weyl-orbit representative with reduced 1-based word.

     Equivalents: Magma V2.30 `DominantWeight`. *)
  val dominantWeight : t * Rational.t vector -> {dominant : Rational.t vector, word : int vector}

  (* `weylOrbit bdg (r, w)` enumerates the Weyl-group orbit of fundamental-weight vector `w` within `#maxWeylOrder bdg`.

     Equivalents: Magma V2.30 `WeightOrbit`. *)
  val weylOrbit : budget -> t * Rational.t vector -> (Rational.t vector list, Rational.t vector list) MathError.decision

  (* `weylOrbitSize (r, w)` computes the exact cardinality `|W . w|` via stabilizer subgroup index. *)
  val weylOrbitSize : t * Rational.t vector -> IntInf.int

  (* `halfSumPosRoots r` returns the Weyl vector `rho` in fundamental-weight coordinates (`[1, ..., 1]`). *)
  val halfSumPosRoots : t -> Rational.t vector
end
