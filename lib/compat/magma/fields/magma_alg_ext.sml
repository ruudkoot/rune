(* Magma V2.30 typed compatibility facades for Algebraically Closed Fields
   (`H44`), Valuation Rings (`H54`), and Galois Rings (`H55`).

   Implements: MAGMA_FLD_AC where type 'k closure = 'k AlgClosure.closure and type 'k elt = 'k AlgClosure.elt *)
structure MagmaFldAC :>
  MAGMA_FLD_AC
    where type 'k closure = 'k AlgClosure.closure
    and type 'k elt = 'k AlgClosure.elt =
struct
  type 'k closure = 'k AlgClosure.closure
  type 'k elt = 'k AlgClosure.elt
  type ('k, 'a) split_result = ('k, 'a) AlgClosure.split_result

  val AlgebraicClosure = AlgClosure.init
  val BaseField = AlgClosure.baseField
  val Zero = AlgClosure.zero
  val One = AlgClosure.one
  val FromBase = AlgClosure.fromBase
  val AdjoinRoot = AlgClosure.adjoinRoot
  val Roots = AlgClosure.roots
  val Factorization = PolyFactor.factorAlgClosure
  val Add = AlgClosure.add
  val Sub = AlgClosure.sub
  val Neg = AlgClosure.neg
  val Mul = AlgClosure.mul
  val Inv = AlgClosure.inv
  val IsZero = AlgClosure.isZero
  val Equal = AlgClosure.equal
  val Simplify = AlgClosure.simplify
  val Prune = AlgClosure.prune
  val MinimalPolynomial = AlgClosure.minPoly
  val AbsoluteDegree = AlgClosure.absDegree
  val Conjugates = AlgClosure.conjugates
  val ToString = AlgClosure.toString
end

(* Magma V2.30 typed Valuation Rings compatibility facade (`H54`).

   Implements: MAGMA_RNG_VAL where type rat_vr = ValRing.rat_vr and type rat_elt = ValRing.rat_elt and type 'k fun_vr = 'k ValRing.fun_vr *)
structure MagmaRngVal :>
  MAGMA_RNG_VAL
    where type rat_vr = ValRing.rat_vr
    and type rat_elt = ValRing.rat_elt
    and type 'k fun_vr = 'k ValRing.fun_vr =
struct
  type rat_vr = ValRing.rat_vr
  type rat_elt = ValRing.rat_elt
  type 'k fun_vr = 'k ValRing.fun_vr
  type 'k fun_elt = 'k ValRing.fun_elt

  val ValuationRingRat = ValRing.ratInit
  val RatPrime = ValRing.ratPrime
  val RatUniformizer = ValRing.ratUniformizer
  val RatEmbed = ValRing.ratEmbed
  val RatToRational = ValRing.ratToRational
  val RatValuation = ValRing.ratValuation
  val RatDivRem = ValRing.ratDivRem
  val RatEuclideanContext = ValRing.ratEuclideanCtx
  val ValuationRingFunAtPoly = ValRing.funInitAtPoly
  val ValuationRingFunAtInfinity = ValRing.funInitAtInf
  val FunUniformizer = ValRing.funUniformizer
  val FunValuation = ValRing.funValuation
  val FunEuclideanContext = ValRing.funEuclideanCtx
end

(* Magma V2.30 typed Galois Rings compatibility facade (`H55`).

   Implements: MAGMA_RNG_GAL where type ring = GaloisRing.ring and type elt = GaloisRing.elt *)
structure MagmaRngGal :>
  MAGMA_RNG_GAL
    where type ring = GaloisRing.ring
    and type elt = GaloisRing.elt =
struct
  type ring = GaloisRing.ring
  type elt = GaloisRing.elt

  val GaloisRing = GaloisRing.init
  val GaloisRingFromPoly = GaloisRing.fromPoly
  val Prime = GaloisRing.prime
  val Precision = GaloisRing.precision
  val Degree = GaloisRing.degree
  val Order = GaloisRing.order
  val DefiningPolynomial = GaloisRing.modulusPoly
  val ResidueField = GaloisRing.residueField
  val Zero = GaloisRing.zero
  val One = GaloisRing.one
  val Generator = GaloisRing.gen
  val FromInt = GaloisRing.ofInt
  val IsUnit = GaloisRing.isUnit
  val Valuation = GaloisRing.valuation
  val Add = GaloisRing.add
  val Sub = GaloisRing.sub
  val Neg = GaloisRing.neg
  val Mul = GaloisRing.mul
  val InvOpt = GaloisRing.invOpt
  val Pow = GaloisRing.pow
  val ReduceToResidue = GaloisRing.reduceToResidue
  val TeichmullerLift = GaloisRing.teichmullerLift
  val FrobeniusImage = GaloisRing.frobenius
  val Trace = GaloisRing.trace
  val Norm = GaloisRing.norm
  val ToString = GaloisRing.toString
  val RingContext = GaloisRing.ringCtx
end
