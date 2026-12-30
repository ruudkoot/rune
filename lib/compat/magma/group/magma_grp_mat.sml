(* Magma V2.30 typed matrix group compatibility facades across general rings
   (`H66`), finite fields (`H67`), infinite fields (`H68`), and `Q`/`Z`
   (`H69`), dispatching directly to `MatGroup`, `MatGroupFF`, `MatGroupInf`,
   and `MatGroupQZ`. *)

(* Magma V2.30 matrix groups over general rings (`H66`).

   Implements: MAGMA_GRP_MAT where type 'a grp = 'a MatGroup.t and type perm_grp = PermGroup.t *)
structure MagmaGrpMat :>
  MAGMA_GRP_MAT
    where type 'a grp = 'a MatGroup.t
    and type perm_grp = PermGroup.t =
struct
  type budget = GroupBudget.t
  type 'a grp = 'a MatGroup.t
  type perm_grp = PermGroup.t

  val MatrixGroup = MatGroup.fromGens
  val GL = MatGroup.gl
  val SL = MatGroup.sl
  val Sp = MatGroup.sp
  val GO = MatGroup.go
  val SO = MatGroup.so
  val Omega = MatGroup.omega
  val GU = MatGroup.gu
  val SU = MatGroup.su
  val Degree = MatGroup.degree
  val Generators = MatGroup.generators
  val DirectProduct = MatGroup.directProduct
  val TensorProduct = MatGroup.tensorProduct

  fun PermutationGroup (bdg : budget) (g : 'a grp)
      : (perm_grp * ('a MatCtx.mat, Perm.t) MathMap.hom, int) MathError.decision =
    case MatGroup.permRep bdg g of
      MathError.Decided {permGroup, hom} => MathError.Decided (permGroup, hom)
    | MathError.Undetermined u => MathError.Undetermined u
end

(* Magma V2.30 matrix groups over finite fields and `LMG*` (`H67`).

   Implements: MAGMA_GRP_MAT_FF where type 'a grp = 'a MatGroupFF.t and type 'a tree = 'a CompTree.node and type slp = SlpGroup.slp and type perm_grp = PermGroup.t *)
structure MagmaGrpMatFF :>
  MAGMA_GRP_MAT_FF
    where type 'a grp = 'a MatGroupFF.t
    and type 'a tree = 'a CompTree.node
    and type slp = SlpGroup.slp
    and type perm_grp = PermGroup.t =
struct
  type budget = GroupBudget.t
  type 'a grp = 'a MatGroupFF.t
  type 'a tree = 'a CompTree.node
  type slp = SlpGroup.slp
  type perm_grp = PermGroup.t

  val MatrixGroupFF = MatGroupFF.fromGens
  val CompositionTree = MatGroupFF.compTree
  val LMGOrder = MatGroupFF.order
  val LMGMembership = MatGroupFF.member

  fun CompositionTreeElementToWord (g : 'a grp, m : 'a MatCtx.mat) : bool * slp option =
    case MatGroupFF.elementToSlp (g, m) of
      SOME s => (true, SOME s)
    | NONE => (false, NONE)

  val LMGSylow = MatGroupFF.sylowSubgroup
  val LMGRadical = MatGroupFF.solvableRadical
  val LMGCentre = MatGroupFF.center
  val LMGChiefFactors = MatGroupFF.chiefFactors
  val LMGCompositionFactors = MatGroupFF.compositionFactors

  fun LMGRadicalQuotient (bdg : budget) (g : 'a grp, rng : Random.gen)
      : perm_grp * ('a MatCtx.mat, Perm.t) MathMap.hom * Random.gen =
    let
      val ({permGroup, hom}, rng') = MatGroupFF.radicalQuotient bdg (g, rng)
    in
      (permGroup, hom, rng')
    end

  val IsIrreducible = MatGroupFF.isIrreducible
  val IsAbsolutelyIrreducible = MatGroupFF.isAbsolutelyIrreducible
end

(* Magma V2.30 matrix groups over infinite fields (`H68`).

   Implements: MAGMA_GRP_MAT_INF where type 'a grp = 'a MatGroupInf.t and type gpc_grp = GpcGroup.t *)
structure MagmaGrpMatInf :>
  MAGMA_GRP_MAT_INF
    where type 'a grp = 'a MatGroupInf.t
    and type gpc_grp = GpcGroup.t =
struct
  type budget = GroupBudget.t
  type 'a grp = 'a MatGroupInf.t
  type gpc_grp = GpcGroup.t

  val MatrixGroupRat = MatGroupInf.fromRatGens

  fun CongruenceImage (bdg : budget) (g : Rational.t grp)
      : {prime : IntInf.int, imageOrder : IntInf.int, isIsomorphism : bool} =
    #1 (MatGroupInf.congruenceHomRat bdg g)

  val IsFinite = MatGroupInf.isFiniteRat
  val IsSoluble = MatGroupInf.isSolubleRat
  val IsNilpotent = MatGroupInf.isNilpotentRat
  val IsCompletelyReducible = MatGroupInf.isCompletelyReducibleRat
  val PolycyclicGroup = MatGroupInf.toGpcGroupRat
end

(* Magma V2.30 matrix groups over `Q` and `Z` (`H69`).

   Implements: MAGMA_GRP_MAT_QZ where type int_grp = MatGroupQZ.int_mat_group and type rat_grp = MatGroupQZ.rat_mat_group *)
structure MagmaGrpMatQZ :>
  MAGMA_GRP_MAT_QZ
    where type int_grp = MatGroupQZ.int_mat_group
    and type rat_grp = MatGroupQZ.rat_mat_group =
struct
  type budget = GroupBudget.t
  type int_grp = MatGroupQZ.int_mat_group
  type rat_grp = MatGroupQZ.rat_mat_group

  val MatrixGroupZ = MatGroupQZ.fromIntGens
  val MatrixGroupQ = MatGroupQZ.fromRatGens
  val PositiveDefiniteForm = MatGroupQZ.invariantGramInt

  fun IntegralGroup (bdg : budget) (g : rat_grp) : (int_grp * RatMat.t) option =
    Option.map (fn {intGroup, conjMat} => (intGroup, conjMat)) (MatGroupQZ.integralConjugate bdg g)

  val OrderZ = MatGroupQZ.orderInt
  val BravaisGroup = MatGroupQZ.bravaisGroup

  fun IsGLZConjugate (bdg : budget) (g1 : int_grp, g2 : int_grp) : bool * IntMat.t option =
    case MatGroupQZ.isConjugateGLZ bdg (g1, g2) of
      SOME u => (true, SOME u)
    | NONE => (false, NONE)

  fun IsGLQConjugate (bdg : budget) (g1 : rat_grp, g2 : rat_grp) : bool * RatMat.t option =
    case MatGroupQZ.isConjugateGLQ bdg (g1, g2) of
      SOME p => (true, SOME p)
    | NONE => (false, NONE)

  val NormalizerGLZ = MatGroupQZ.normalizerGLZ
  val CentralizerGLZ = MatGroupQZ.centralizerGLZ
end
