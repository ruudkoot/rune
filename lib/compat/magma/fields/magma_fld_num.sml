(* Magma V2.30 typed compatibility facades for Number Fields (`H36`),
   Quadratic Fields (`H37`), and Cyclotomic Fields (`H38`).

   Implements: MAGMA_FLD_NUM where type fld = Nf.t and type elt = Nf.elt *)
structure MagmaFldNum :>
  MAGMA_FLD_NUM
    where type fld = Nf.t
    and type elt = Nf.elt =
struct
  type fld = Nf.t
  type elt = Nf.elt
  type compositum_entry = NfExt.compositum_entry
  type relative_tower = NfExt.relative_tower

  fun NumberField (poly : IntPoly.t) : fld =
    Nf.init {poly = poly, prec = 128, partialMaxOrder = false}

  fun NumberFieldWithPrec (poly : IntPoly.t, prec : int) : fld =
    Nf.init {poly = poly, prec = prec, partialMaxOrder = false}

  val Degree = Nf.degree
  val Signature = Nf.sign
  val Discriminant = Nf.fieldDisc
  val DefiningPolynomial = Nf.pol
  val IntegralBasis = Nf.zk

  fun Generator (k : fld) : elt = Nf.algToBasis (k, RatPoly.x)

  val FromPoly = Nf.algToBasis
  val ToPoly = Nf.basisToAlg
  val Add = Nf.eltAdd
  val Sub = Nf.eltSub
  val Mul = Nf.eltMul
  val ExactQuotient = Nf.eltDiv
  val Pow = Nf.eltPow
  val Norm = Nf.eltNorm
  val Trace = Nf.eltTrace
  val Conjugates = Nf.eltEmbed
  val RootsOfUnity = Nf.rootsOf1
  val Roots = Nf.rootsPoly
  val Factorization = Nf.factorPoly
  val Embeddings = NfExt.embeddings
  val Automorphisms = NfExt.automorphisms

  fun IsSubfield (k1 : fld, k2 : fld) : bool * (elt, elt) MathMap.hom option =
    case NfExt.isSubfield (k1, k2) of
      SOME h => (true, SOME h)
    | NONE => (false, NONE)

  fun IsIsomorphic (k1 : fld, k2 : fld) : bool * (elt, elt) MathMap.iso option =
    case NfExt.isIsomorphic (k1, k2) of
      SOME iso => (true, SOME iso)
    | NONE => (false, NONE)

  fun Compositum (k1 : fld, k2 : fld) : compositum_entry list =
    NfExt.compositum (k1, k2, 128)

  fun SplittingField (poly : IntPoly.t) : IntPoly.t =
    Nf.splittingField (poly, NONE)

  fun Subfields (k : fld) : (IntPoly.t * RatPoly.t) list =
    Nf.subfields (k, NONE)

  val RelativeField = NfExt.relativeTower
  val OptimizedRepresentation = Nf.polRedBest
  val FieldContext = Nf.fieldCtx
end

(* Magma V2.30 typed Quadratic Fields compatibility facade (`H37`).

   Implements: MAGMA_FLD_QUAD where type quad_elt = QuadField.quad_elt *)
structure MagmaFldQuad :>
  MAGMA_FLD_QUAD
    where type quad_elt = QuadField.quad_elt =
struct
  type quad_elt = QuadField.quad_elt
  type quad_cf = NfExt.quad_cf
  type quad_fund_unit = NfExt.quad_fund_unit
  type class_unit = QuadField.class_unit

  fun QuadraticField (d : IntInf.int) : Nf.t =
    let
      val fd = QuadField.disc (Rational.fromIntInf d)
      val p = QuadField.poly fd
    in
      Nf.init {poly = p, prec = 128, partialMaxOrder = false}
    end

  val FundamentalDiscriminant = QuadField.disc
  val DefiningPolynomial = QuadField.poly
  val Generator = QuadField.gen

  fun FundamentalUnit (d : IntInf.int) : quad_fund_unit =
    NfExt.quadFundamentalUnit (d, 128)

  val UnitNorm = QuadField.unitNorm
  val Regulator = QuadField.regulator
  val ClassGroup = QuadField.classUnit

  fun ClassNumber (prec : int) (d : IntInf.int) : IntInf.int =
    AbelianGroup.order (#group (QuadField.classUnit prec d))

  val ContinuedFraction = NfExt.quadContinuedFraction

  fun NormEquation (d : IntInf.int, m : IntInf.int) : {field : Nf.t, solutions : Nf.elt list} =
    NfExt.quadNormEquation (d, m, 128)

  val HilbertClassField = QuadField.hilbert
  val RayClassField = QuadField.ray
end

(* Magma V2.30 typed Cyclotomic Fields compatibility facade (`H38`).

   Implements: MAGMA_FLD_CYC where type fld = CycField.field and type elt = CycField.elt *)
structure MagmaFldCyc :>
  MAGMA_FLD_CYC
    where type fld = CycField.field
    and type elt = CycField.elt =
struct
  type fld = CycField.field
  type elt = CycField.elt
  type real_subfield = CycField.real_subfield

  val CyclotomicField = CycField.init
  val CyclotomicOrder = CycField.order
  val Conductor = CycField.fieldConductor
  val Degree = CycField.degree
  val CyclotomicPolynomial = CycField.cycloPoly
  val RootOfUnity = CycField.zeta
  val RootOfUnityPower = CycField.zetaPow
  val FromRat = CycField.fromRat
  val FromPoly = CycField.fromPoly
  val FromSparse = CycField.fromSparse
  val Add = CycField.add
  val Sub = CycField.sub
  val Mul = CycField.mul
  val ExactQuotient = CycField.divF
  val Pow = CycField.pow
  val ComplexConjugate = CycField.complexConjugate
  val Automorphism = CycField.galoisAutHom

  fun Automorphisms (cf : fld) : (elt, elt) MathMap.hom list =
    List.map (fn k => CycField.galoisAutHom (cf, k)) (CycField.galoisGroupExps cf)

  val IsReal = CycField.isReal
  val IsRational = CycField.isRational
  val ElementConductor = CycField.conductor
  val MinimizeConductor = CycField.minimizeConductor
  val Norm = CycField.norm
  val Trace = CycField.trace
  val MinimalPolynomial = CycField.minPoly
  val CharacteristicPolynomial = CycField.charPoly

  fun RealSubfield (cf : fld) : real_subfield = CycField.realSubfield (cf, 128)

  val Embed = CycField.embedInHigher
  val Conjugates = CycField.allComplexEmbeddings

  fun NumberField (cf : fld) : {nf : Nf.t, iso : (elt, Nf.elt) MathMap.iso} =
    CycField.toNf (cf, 128)

  val FieldContext = CycField.fieldCtx
end
