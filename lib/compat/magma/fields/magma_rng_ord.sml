(* Magma V2.30 typed compatibility facades for Orders and Algebraic Fields
   (`H39`) and Galois Groups and Automorphisms (`H40`).

   Implements: MAGMA_RNG_ORD where type ord = Montes.order and type ord_ideal = Montes.ord_ideal and type max_ideal = Ideal.t and type bnf = Bnf.t and type thue = Thue.t *)
structure MagmaRngOrd :>
  MAGMA_RNG_ORD
    where type ord = Montes.order
    and type ord_ideal = Montes.ord_ideal
    and type max_ideal = Ideal.t
    and type bnf = Bnf.t
    and type thue = Thue.t =
struct
  type ord = Montes.order
  type ord_ideal = Montes.ord_ideal
  type max_ideal = Ideal.t
  type bnf = Bnf.t
  type thue = Thue.t
  type max_order_result = Montes.max_order_result
  type prime_dec_entry = Montes.prime_dec_entry
  type picard_data = Montes.picard_data
  type sunit_group = NfExt.sunit_group

  val MaximalOrder = Montes.maximalOrder
  val pMaximalOrder = Montes.pMaximalOrder
  val MaximalOrderOfField = Montes.maximalOrderOfNf
  val EquationOrder = Montes.equationOrder
  val Order = Montes.suborder
  val OrderFromConductor = Montes.orderFromConductor
  val Basis = Montes.orderBasis
  val Index = Montes.orderIndex
  val Discriminant = Montes.orderDisc
  val Conductor = Montes.conductor
  val IsMaximal = Montes.isMaximalOrder
  val Decomposition = Montes.primeDecomposition
  val PrimeDecomposition = Montes.primeDecompositionNf
  val Ideal = Ideal.hnf
  val OrderIdeal = Montes.ordIdealFromGens
  val ColonIdeal = Montes.colonIdeal
  val MultiplicatorRing = Montes.multiplicatorRing
  val IsInvertible = Montes.isInvertibleIdeal
  val Factorization = Ideal.factor
  val Valuation = Ideal.valAt
  val Norm = Ideal.norm

  fun ClassGroupInit (poly : IntPoly.t) : bnf =
    Bnf.certify (Bnf.init {poly = poly, prec = 128, tech = NONE})

  val ClassGroup = Bnf.classGroup

  fun ClassNumber (b : bnf) : IntInf.int =
    AbelianGroup.order (#group (Bnf.classGroup b))

  val FundamentalUnits = Bnf.fundUnits
  val Regulator = Bnf.regulator
  val SUnitGroup = NfExt.sUnitGroup

  fun IsPrincipal (b : bnf, idl : max_ideal) : bool * Nf.elt option =
    case #generator (Bnf.isPrincipal (b, idl)) of
      SOME a => (true, SOME a)
    | NONE => (false, NONE)

  val PicardGroup = Montes.picardGroup
  val NormEquation = Bnf.isIntNorm

  fun Thue (poly : IntPoly.t) : thue =
    Thue.init {poly = poly, unconditional = true}

  fun Solutions (th : thue, rhs : IntInf.int) : (IntInf.int * IntInf.int) list =
    Thue.solve (th, rhs, NONE)
end

(* Magma V2.30 typed Galois Groups and Automorphisms compatibility facade (`H40`).

   Implements: MAGMA_RNG_ORD_GAL where type gal_data = GaloisFk.t *)
structure MagmaRngOrdGal :>
  MAGMA_RNG_ORD_GAL
    where type gal_data = GaloisFk.t =
struct
  type budget = GaloisFk.budget
  type gal_data = GaloisFk.t
  type subfield_entry = GaloisFk.subfield_entry
  type nf_galois_result = GaloisFk.nf_galois_result
  type funfield_galois_result = GaloisFk.funfield_galois_result

  val DefaultBudget = GaloisFk.defaultBudget

  fun GaloisGroup (bdg : budget) (poly : IntPoly.t) : PermGroup.t * PadicExt.elt vector * gal_data =
    let val g = GaloisFk.galoisGroupQ bdg poly in
      (GaloisFk.group g, GaloisFk.roots g, g)
    end

  fun GaloisGroupRat (bdg : budget) (poly : RatPoly.t) : PermGroup.t * PadicExt.elt vector * gal_data =
    let val g = GaloisFk.galoisGroupRatPoly bdg poly in
      (GaloisFk.group g, GaloisFk.roots g, g)
    end

  val GaloisGroupNf = GaloisFk.galoisGroupNf
  val GaloisGroupFunField = GaloisFk.galoisGroupFunField
  val GaloisGroupFunFieldFF = GaloisFk.galoisGroupFunFieldFF
  val GaloisSubfields = GaloisFk.galoisSubfields
  val GaloisSubgroup = GaloisFk.fixedSubfield
  val TransitiveIdentification = GaloisFk.transitiveId
  val GaloisOrder = GaloisFk.order
  val GaloisName = GaloisFk.name
  val FrobeniusPermutation = GaloisFk.frobenius
  val IsAbelian = GaloisFk.isAbelian
  val IsSoluble = GaloisFk.isSolvable
  val IsPrimitive = GaloisFk.isPrimitive
  val Automorphisms = NfExt.automorphisms
  val Resolvent = Galois.nfResolvent
  val Subcyclo = Galois.subcyclo
end
