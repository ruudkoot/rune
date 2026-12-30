(* Typed Magma V2.30 polarised varieties and graded rings facade (`H128`:
   `GRDB`), wrapping `POLARISED_VAR` baskets and orbifold Hilbert series.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H128 (`Hilbert Series of Polarised
   Varieties`). *)
signature MAGMA_GRD_RNG =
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

  (* Cyclic quotient point singularity `(1/index)(weights)` matching `POLARISED_VAR.quotient_sing`. *)
  type point_sing = {
    index : int,
    weights : int list,
    multiplicity : int
  }

  (* Orbifold curve singularity matching `POLARISED_VAR.curve_sing`. *)
  type curve_sing = {
    index : int,
    weights : int list,
    degree : Rational.t,
    normalNum : int
  }

  (* Singularity basket matching `POLARISED_VAR.basket`. *)
  type basket = {
    points : point_sing list,
    curves : curve_sing list
  }

  (* Rational Hilbert series matching `POLARISED_VAR.hilbert_series`. *)
  type hilbert_series = {
    numerator : IntPoly.t,
    weights : int list
  }

  (* Polarised variety handle (`POLARISED_VAR.polarised_var`, refined via `where type`). *)
  type grd_rng

  (* Built-in graded ring family record. *)
  type family_entry = {
    name : string,
    codimension : int,
    weights : int list,
    equationDegrees : int list,
    basket : basket,
    hilbert : hilbert_series
  }

  (* ---- Baskets and orbifold Riemann-Roch ---- *)

  (* `Point (r, weights)` builds cyclic quotient singularity `(1/r)(weights)`.

     Equivalents: Magma V2.30 H128 `Point`. *)
  val Point : int * int list -> point_sing

  (* `Basket pts` builds a singularity basket from `(r, weights)` pairs.

     Equivalents: Magma V2.30 H128 `Basket`. *)
  val Basket : (int * int list) list -> basket

  (* `IsTerminal pt` tests Reid-Tai / Mori terminality of point singularity `pt`.

     Equivalents: Magma V2.30 H128 `IsTerminal`. *)
  val IsTerminal : point_sing -> bool

  (* `IsCanonical pt` tests Reid-Tai canonicity of point singularity `pt`.

     Equivalents: Magma V2.30 H128 `IsCanonical`. *)
  val IsCanonical : point_sing -> bool

  (* `IsGorensteinBasket b` tests whether every singularity in `b` is Gorenstein.

     Equivalents: Magma V2.30 H128 `IsGorenstein`. *)
  val IsGorensteinBasket : basket -> bool

  (* `HilbertSeries (bdg, args)` computes the orbifold Riemann-Roch rational Hilbert series.

     Equivalents: Magma V2.30 H128 `HilbertSeries`. *)
  val HilbertSeries :
      budget * {dim : int, canonicalWeight : int, initialGenera : IntInf.int list, basket : basket}
      -> hilbert_series

  (* `HilbertNumerator (hs, candWeights)` clears denominator factors for candidate weights `candWeights`.

     Equivalents: Magma V2.30 H128 `HilbertNumerator`. *)
  val HilbertNumerator : hilbert_series * int list -> IntPoly.t

  (* `HilbertCoefficients (bdg, hs, maxDeg)` expands Hilbert series `hs` up to degree `maxDeg`. *)
  val HilbertCoefficients : budget * hilbert_series * int -> IntInf.int vector

  (* `FindFirstGenerators (bdg, hs, maxWeight)` extracts minimal generator weights up to `maxWeight`.

     Equivalents: Magma V2.30 H128 `FindFirstGenerators`. *)
  val FindFirstGenerators : budget * hilbert_series * int -> int list

  (* `K3HilbertSeries (bdg, genus, b)` computes the Hilbert series of a polarised K3 surface.

     Equivalents: Magma V2.30 H128 `K3Surface`, `HilbertSeries`. *)
  val K3HilbertSeries : budget * int * basket -> hilbert_series

  (* `FanoHilbertSeries (bdg, fanoIndex, initialGenera, b)` computes the Hilbert series of a Q-Fano 3-fold.

     Equivalents: Magma V2.30 H128 `Fano`, `HilbertSeries`. *)
  val FanoHilbertSeries : budget * int * IntInf.int list * basket -> hilbert_series

  (* `CalabiYauHilbertSeries (bdg, args)` computes the Hilbert series of a Calabi-Yau 3-fold.

     Equivalents: Magma V2.30 H128 `CalabiYau`, `HilbertSeries`. *)
  val CalabiYauHilbertSeries :
      budget * {h0 : int, degree : Rational.t, c2DotD : Rational.t, basket : basket}
      -> hilbert_series

  (* ---- Polarised variety handles and canonical families ---- *)

  (* `Dimension v` returns the geometric dimension of polarised variety `v`. *)
  val Dimension : grd_rng -> int

  (* `Codimension v` returns the weighted-projective codimension of `v`. *)
  val Codimension : grd_rng -> int

  (* `Weights v` returns the ambient generator weights of `v`.

     Equivalents: Magma V2.30 H128 `Weights`. *)
  val Weights : grd_rng -> int list

  (* `Degree v` returns the polarised orbifold degree of `v`.

     Equivalents: Magma V2.30 H128 `Degree`. *)
  val Degree : grd_rng -> Rational.t

  (* `K3Database (bdg, maxCodim, maxGenus)` lists built-in canonical K3 graded ring families.

     Equivalents: Magma V2.30 H128 `K3Database`. *)
  val K3Database : budget * int * int -> family_entry list

  (* `FanoDatabase (bdg, fanoIndex, maxCodim)` lists built-in canonical Q-Fano 3-fold families.

     Equivalents: Magma V2.30 H128 `FanoDatabase`. *)
  val FanoDatabase : budget * int * int -> family_entry list

  (* `CalabiYauDatabase (bdg, maxCodim)` lists built-in canonical Calabi-Yau 3-fold families.

     Equivalents: Magma V2.30 H128 `CalabiYau`. *)
  val CalabiYauDatabase : budget * int -> family_entry list
end
