(* Typed Magma V2.30 Coxeter group compatibility facade (`H108`: `MagmaGrpCox`),
   dispatching directly to `CoxeterGroup`.

   Implements: MAGMA_GRP_COX where type grp = CoxeterGroup.t and type elt = CoxeterGroup.elt and type braid_grp = BraidGroup.t *)
structure MagmaGrpCox :>
  MAGMA_GRP_COX
    where type grp = CoxeterGroup.t
    and type elt = CoxeterGroup.elt
    and type braid_grp = BraidGroup.t =
struct
  type budget = LieBudget.t
  type grp = CoxeterGroup.t
  type elt = CoxeterGroup.elt
  type braid_grp = BraidGroup.t
  type parabolic_sub = CoxeterGroup.parabolic_sub

  val DefaultBudget = LieBudget.default

  fun CoxeterGroup (bdg : budget) (name : string) : grp =
    let
      val c = Cartan.fromNameString name
      val mode =
        if Cartan.isFinite c then CoxeterGroup.PermCoxeter
        else CoxeterGroup.FpCoxeter
    in
      CoxeterGroup.fromCartan bdg (c, mode)
    end

  fun CoxeterGroupFp (bdg : budget) (name : string) : grp =
    CoxeterGroup.fromName bdg (name, CoxeterGroup.FpCoxeter)

  fun CoxeterGroupPerm (bdg : budget) (name : string) : grp =
    CoxeterGroup.fromName bdg (name, CoxeterGroup.PermCoxeter)

  fun CoxeterGroupMat (bdg : budget) (name : string) : grp =
    CoxeterGroup.fromName bdg (name, CoxeterGroup.MatCoxeter)

  fun CoxeterGroupFromMatrix (bdg : budget) (mat : IntMat.t) : grp =
    let
      val c = Cartan.fromCoxeterMatrix mat
      val mode =
        if Cartan.isFinite c then CoxeterGroup.PermCoxeter
        else CoxeterGroup.FpCoxeter
    in
      CoxeterGroup.fromCartan bdg (c, mode)
    end

  val Rank = CoxeterGroup.rank
  val IsFinite = CoxeterGroup.isFinite

  fun Order (w : grp) : IntInf.int =
    case CoxeterGroup.orderOpt w of
      SOME n => n
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaGrpCox.Order",
          "infinite Coxeter group has no finite order")

  val Identity = CoxeterGroup.identity
  val Generators = CoxeterGroup.generators
  val FromWord = CoxeterGroup.fromWord
  val ReducedWord = CoxeterGroup.reducedWord
  val Mul = CoxeterGroup.mul
  val Inv = CoxeterGroup.inv
  val Length = CoxeterGroup.length

  fun LongestElement (w : grp) : elt =
    case CoxeterGroup.longestElementOpt w of
      SOME w0 => w0
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaGrpCox.LongestElement",
          "infinite Coxeter group has no longest element")

  val LeftDescentSet = CoxeterGroup.leftDescents
  val RightDescentSet = CoxeterGroup.rightDescents

  val BruhatLessOrEqual = CoxeterGroup.bruhatLessOrEqual
  val BruhatDescendants = CoxeterGroup.bruhatDescendants
  val ReflectionSubgroup = CoxeterGroup.parabolicSubgroup
  val Transversal = CoxeterGroup.minimalCosetReps

  fun PoincarePolynomial (w : grp) : IntPoly.t =
    case CoxeterGroup.poincarePolynomial w of
      SOME p => p
    | NONE =>
        MathError.raiseError (MathError.Domain, "MagmaGrpCox.PoincarePolynomial",
          "Poincare polynomial requires a finite Coxeter group")

  val RPolynomial = CoxeterGroup.rPolynomial
  val KazhdanLusztigPolynomial = CoxeterGroup.kazhdanLusztigPolynomial
  val BraidGroup = CoxeterGroup.toBraidGroupOpt
end
