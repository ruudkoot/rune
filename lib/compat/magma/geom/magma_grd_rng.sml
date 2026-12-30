(* Typed Magma V2.30 polarised varieties and graded rings facade (`H128`:
   `GRDB`), dispatching directly to `PolarisedVar`.

   Implements: MAGMA_GRD_RNG where type grd_rng = PolarisedVar.polarised_var *)
structure MagmaGrdRng :>
  MAGMA_GRD_RNG
    where type grd_rng = PolarisedVar.polarised_var =
struct
  type budget = SchemeBudget.t
  type point_sing = PolarisedVar.quotient_sing
  type curve_sing = PolarisedVar.curve_sing
  type basket = PolarisedVar.basket
  type hilbert_series = PolarisedVar.hilbert_series
  type grd_rng = PolarisedVar.polarised_var

  type family_entry = {
    name : string,
    codimension : int,
    weights : int list,
    equationDegrees : int list,
    basket : basket,
    hilbert : hilbert_series
  }

  fun toFamilyEntry (e : PolarisedVar.graded_ring_family) : family_entry = {
    name = #name e,
    codimension = #codimension e,
    weights = #weights e,
    equationDegrees = #equationDegrees e,
    basket = #basket e,
    hilbert = #hilbert e
  }

  val Point = PolarisedVar.pointSingularity
  val Basket = PolarisedVar.basketFromPoints
  val IsTerminal = PolarisedVar.isTerminalPoint
  val IsCanonical = PolarisedVar.isCanonicalPoint
  val IsGorensteinBasket = PolarisedVar.isGorensteinBasket

  fun HilbertSeries (bdg : budget,
                     args : {dim : int, canonicalWeight : int,
                             initialGenera : IntInf.int list, basket : basket}) =
    PolarisedVar.hilbertSeriesFromData bdg args

  val HilbertNumerator = PolarisedVar.hilbertNumerator

  fun HilbertCoefficients (bdg : budget, hs : hilbert_series, maxDeg : int) =
    PolarisedVar.hilbertCoeffs bdg (hs, maxDeg)

  fun FindFirstGenerators (bdg : budget, hs : hilbert_series, maxWeight : int) =
    PolarisedVar.findFirstGenerators bdg (hs, maxWeight)

  fun K3HilbertSeries (bdg : budget, genus : int, b : basket) =
    PolarisedVar.k3HilbertSeries bdg {genus = genus, basket = b}

  fun FanoHilbertSeries (bdg : budget, fanoIndex : int, initialGenera : IntInf.int list,
                         b : basket) =
    PolarisedVar.fanoThreefoldHilbertSeries bdg
      {fanoIndex = fanoIndex, initialGenera = initialGenera, basket = b}

  fun CalabiYauHilbertSeries (bdg : budget,
                              args : {h0 : int, degree : Rational.t,
                                      c2DotD : Rational.t, basket : basket}) =
    PolarisedVar.calabiYauThreefoldHilbertSeries bdg args

  val Dimension = PolarisedVar.dimension
  val Codimension = PolarisedVar.codimension
  val Weights = PolarisedVar.weights
  val Degree = PolarisedVar.degree

  fun K3Database (bdg : budget, maxCodim : int, maxGenus : int) =
    List.map toFamilyEntry
      (PolarisedVar.k3Families bdg {maxCodimension = maxCodim, maxGenus = maxGenus})

  fun FanoDatabase (bdg : budget, fanoIndex : int, maxCodim : int) =
    List.map toFamilyEntry
      (PolarisedVar.fanoThreefoldFamilies bdg {fanoIndex = fanoIndex, maxCodimension = maxCodim})

  fun CalabiYauDatabase (bdg : budget, maxCodim : int) =
    List.map toFamilyEntry
      (PolarisedVar.calabiYauFamilies bdg {maxCodimension = maxCodim})
end
