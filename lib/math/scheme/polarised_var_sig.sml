(* Brown-Kasprzyk polarised varieties, orbifold Riemann-Roch, baskets of
   cyclic quotient singularities, and K3, Fano, and Calabi-Yau Hilbert series.

   Implements Reid's orbifold Riemann-Roch basket corrections `(1/r)(a_1, ...,
   a_d)`, Hilbert series and numerator extraction for candidate generator
   weights, Gorenstein symmetry verification, and canonical graded ring families.

   Area: Mathematics

   Equivalents: Magma V2.30 H128 `Point`, `Curve`, `Basket`, `HilbertSeries`,
   `HilbertNumerator`, `K3Surface`, `Fano`, `CalabiYau`, `FindFirstGenerators`,
   `GRDB`. *)
signature POLARISED_VAR =
sig
  (* ---- Types ---- *)

  (* Algebraic geometry resource budget matching `SCHEME_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  (* Cyclic quotient point singularity `(1/index)(weights)` occurring with `multiplicity >= 1`. *)
  type quotient_sing = {
    index : int,         (* Cyclic group order `r >= 2`. *)
    weights : int list,  (* Positive integer weights `[a_1, ..., a_d]` modulo `r`. *)
    multiplicity : int   (* Number of points of this singularity type in the basket (`>= 1`). *)
  }

  (* One-dimensional curve of transverse cyclic quotient singularities (for 3-folds). *)
  type curve_sing = {
    index : int,         (* Transverse cyclic index `r >= 2`. *)
    weights : int list,  (* Transverse weights `[a_1, a_2]` modulo `r`. *)
    degree : Rational.t, (* Orbifold degree `deg(C)` of the singular curve. *)
    normalNum : int      (* Normal-bundle integer parameter `N` in Reid's orbifold formula. *)
  }

  (* Basket of cyclic quotient point and curve singularities on a polarised orbifold. *)
  type basket = {
    points : quotient_sing list,  (* Point quotient singularities in canonical order. *)
    curves : curve_sing list      (* Curve quotient singularities (empty for surfaces). *)
  }

  (* Rational Hilbert series `numerator(t) / prod_{w in weights} (1 - t^w)`. *)
  type hilbert_series = {
    numerator : IntPoly.t,  (* Numerator polynomial `P(t)` in `Z[t]`. *)
    weights : int list      (* Positive generator weights `[w_0, ..., w_n]`. *)
  }

  (* Classification of canonical polarised variety families. *)
  datatype variety_family =
      K3Surface           (* Polarised K3 surface (`dim = 2, k = 0`). *)
    | FanoThreefold       (* Polarised Q-Fano 3-fold (`dim = 3, k < 0`). *)
    | CalabiYauThreefold  (* Polarised Calabi-Yau 3-fold (`dim = 3, k = 0`). *)
    | CanonicalCurve      (* Polarised canonical curve (`dim = 1, k = 1`). *)
    | GeneralPolarised    (* General polarised graded ring `Proj R(X, D)`. *)

  (* Immutable polarised variety handle carrying invariants, basket, weights, and Hilbert series. *)
  type polarised_var

  (* Built-in canonical graded ring family entry (K3, Fano 3-fold, or Calabi-Yau 3-fold). *)
  type graded_ring_family = {
    family : variety_family,   (* Variety family classification. *)
    name : string,             (* Human-readable identifier (e.g. `"K3(1,1,1,1)_4"`). *)
    codimension : int,         (* Embedding codimension in weighted projective space. *)
    weights : int list,        (* Ambient weighted projective space weights. *)
    equationDegrees : int list, (* Degrees of minimal defining equations (or syzygies in codim `>= 3`). *)
    basket : basket,           (* Basket of cyclic quotient singularities. *)
    hilbert : hilbert_series   (* Exact rational Hilbert series of the graded ring. *)
  }

  (* ---- Baskets of cyclic quotient singularities ---- *)

  (* Empty singularity basket representing a smooth polarised variety. *)
  val emptyBasket : basket

  (* `pointSingularity (r, weights)` constructs a validated cyclic quotient point singularity `(1/r)(weights)`.

     Raises: `MathError.Error` with `Domain` if `r < 2` or `weights` is empty or non-positive.

     Equivalents: Magma V2.30 H128 `Point(r, weights)`. *)
  val pointSingularity : int * int list -> quotient_sing

  (* `basketFromPoints pts` constructs a canonical basket from `(r, weights)` pairs, merging duplicates.

     Raises: `MathError.Error` with `Domain` on any invalid point singularity.

     Equivalents: Magma V2.30 H128 `Basket`. *)
  val basketFromPoints : (int * int list) list -> basket

  (* `basketAddPoint (b, pt)` inserts point singularity `pt` into basket `b`. *)
  val basketAddPoint : basket * quotient_sing -> basket

  (* `basketAddCurve (b, crv)` inserts curve singularity `crv` into basket `b`.

     Raises: `MathError.Error` with `Domain` if `#index crv < 2` or `#weights crv` is empty. *)
  val basketAddCurve : basket * curve_sing -> basket

  (* `isTerminalPoint pt` tests Reid-Tai / Mori terminality of cyclic quotient singularity `pt`.

     Equivalents: Magma V2.30 H128 `IsTerminal`. *)
  val isTerminalPoint : quotient_sing -> bool

  (* `isCanonicalPoint pt` tests Reid-Tai canonicity (`age >= 1`) of cyclic quotient singularity `pt`.

     Equivalents: Magma V2.30 H128 `IsCanonical`. *)
  val isCanonicalPoint : quotient_sing -> bool

  (* `isGorensteinBasket b` tests whether every singularity in `b` is Gorenstein (`sum weights = 0 mod r`).

     Equivalents: Magma V2.30 H128 `IsGorenstein`. *)
  val isGorensteinBasket : basket -> bool

  (* `basketIndex b` returns the LCM of all singularity indices in `b` (`1` for `emptyBasket`). *)
  val basketIndex : basket -> int

  (* ---- Orbifold Riemann-Roch and Hilbert series ---- *)

  (* `orbifoldCorrection (pt, canonicalWeight, n)` computes Reid's rational orbifold Riemann-Roch contribution of `pt` at twist `n`.

     Raises: `MathError.Error` with `Domain` if `pt` is invalid. *)
  val orbifoldCorrection : quotient_sing * int * int -> Rational.t

  (* `hilbertSeriesFromData bdg args` computes the rational Hilbert series from dimension, canonical weight, initial genera, and basket.

     Raises: `MathError.Error` with `Domain` or `Budget` on invalid dimension or inconsistent orbifold data.

     Equivalents: Magma V2.30 H128 `HilbertSeries`. *)
  val hilbertSeriesFromData :
      budget -> {dim : int, canonicalWeight : int, initialGenera : IntInf.int list, basket : basket}
      -> hilbert_series

  (* `k3HilbertSeries bdg {genus, basket}` computes the orbifold Hilbert series of a polarised K3 surface of genus `genus`.

     Raises: `MathError.Error` with `Domain` if `genus < ~1` or `basket` fails K3 local Gorenstein conditions.

     Equivalents: Magma V2.30 H128 `K3Surface`, `HilbertSeries`. *)
  val k3HilbertSeries : budget -> {genus : int, basket : basket} -> hilbert_series

  (* `fanoThreefoldHilbertSeries bdg {fanoIndex, initialGenera, basket}` computes the Hilbert series of a Q-Fano 3-fold.

     Raises: `MathError.Error` with `Domain` if `fanoIndex < 1` or `basket` is non-terminal.

     Equivalents: Magma V2.30 H128 `Fano`, `HilbertSeries`. *)
  val fanoThreefoldHilbertSeries :
      budget -> {fanoIndex : int, initialGenera : IntInf.int list, basket : basket} -> hilbert_series

  (* `calabiYauThreefoldHilbertSeries bdg args` computes the orbifold Hilbert series of a Calabi-Yau 3-fold.

     Raises: `MathError.Error` with `Domain` on invalid invariants.

     Equivalents: Magma V2.30 H128 `CalabiYau`, `HilbertSeries`. *)
  val calabiYauThreefoldHilbertSeries :
      budget -> {h0 : int, degree : Rational.t, c2DotD : Rational.t, basket : basket} -> hilbert_series

  (* `hilbertNumerator (hs, candWeights)` computes `hs(t) * prod_{w in candWeights} (1 - t^w)` when polynomial.

     Raises: `MathError.Error` with `Domain` if `candWeights` does not clear the denominator of `hs`.

     Equivalents: Magma V2.30 H128 `HilbertNumerator`. *)
  val hilbertNumerator : hilbert_series * int list -> IntPoly.t

  (* `hilbertCoeffs bdg (hs, maxDeg)` expands rational Hilbert series `hs` into `[P_0, ..., P_maxDeg]`.

     Raises: `MathError.Error` with `Domain` if `maxDeg < 0` or `Budget` if `maxDeg > #maxDegree bdg`. *)
  val hilbertCoeffs : budget -> hilbert_series * int -> IntInf.int vector

  (* `isGorensteinSeries hs` tests palindromic Gorenstein symmetry of `#numerator hs`.

     Equivalents: Magma V2.30 H128 `IsGorenstein`. *)
  val isGorensteinSeries : hilbert_series -> bool

  (* `findFirstGenerators bdg (hs, maxWeight)` greedily extracts minimal graded ring generator weights up to `maxWeight`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 H128 `FindFirstGenerators`. *)
  val findFirstGenerators : budget -> hilbert_series * int -> int list

  (* ---- Polarised variety handles and canonical graded ring families ---- *)

  (* `create bdg args` validates and builds a `polarised_var` handle.

     Raises: `MathError.Error` with `Domain` or `Budget` on inconsistent dimension, weights, or Hilbert series. *)
  val create :
      budget
      -> {family : variety_family, dim : int, canonicalWeight : int,
          weights : int list, hilbert : hilbert_series, basket : basket}
      -> polarised_var

  (* `familyOf v` returns the `variety_family` classification of `v`. *)
  val familyOf : polarised_var -> variety_family

  (* `dimension v` returns the geometric dimension `d` of `v`. *)
  val dimension : polarised_var -> int

  (* `codimension v` returns the embedding codimension `length (weights v) - 1 - dimension v`. *)
  val codimension : polarised_var -> int

  (* `canonicalWeight v` returns the canonical weight `k` with `K_X = O_X(k)`. *)
  val canonicalWeight : polarised_var -> int

  (* `weights v` returns the ambient weighted projective generator weights of `v`.

     Equivalents: Magma V2.30 H128 `Weights`. *)
  val weights : polarised_var -> int list

  (* `basketOf v` returns the orbifold singularity basket of `v`.

     Equivalents: Magma V2.30 H128 `Basket`. *)
  val basketOf : polarised_var -> basket

  (* `hilbertOf v` returns the rational Hilbert series of `v`.

     Equivalents: Magma V2.30 H128 `HilbertSeries`. *)
  val hilbertOf : polarised_var -> hilbert_series

  (* `degree v` returns the polarised orbifold degree `D^d` extracted from the leading term of `hilbertOf v`.

     Equivalents: Magma V2.30 H128 `Degree`. *)
  val degree : polarised_var -> Rational.t

  (* `expectedEquationDegrees v` returns the predicted defining equation degrees read from `hilbertNumerator`. *)
  val expectedEquationDegrees : polarised_var -> int list

  (* `checkHilbertConsistency bdg (v, maxDeg)` independently verifies orbifold Riemann-Roch counts against `hilbertCoeffs`. *)
  val checkHilbertConsistency : budget -> polarised_var * int -> bool

  (* `k3Families bdg {maxCodimension, maxGenus}` returns built-in canonical polarised K3 graded ring families.

     Equivalents: Magma V2.30 H128 `K3Database`, `K3Surface`. *)
  val k3Families : budget -> {maxCodimension : int, maxGenus : int} -> graded_ring_family list

  (* `fanoThreefoldFamilies bdg {fanoIndex, maxCodimension}` returns built-in canonical Q-Fano 3-fold graded ring families.

     Equivalents: Magma V2.30 H128 `FanoDatabase`, `Fano`. *)
  val fanoThreefoldFamilies :
      budget -> {fanoIndex : int, maxCodimension : int} -> graded_ring_family list

  (* `calabiYauFamilies bdg {maxCodimension}` returns built-in canonical Calabi-Yau 3-fold graded ring families.

     Equivalents: Magma V2.30 H128 `CalabiYau`. *)
  val calabiYauFamilies : budget -> {maxCodimension : int} -> graded_ring_family list
end
