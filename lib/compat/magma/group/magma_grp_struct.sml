(* Magma V2.30 typed compatibility facades for almost simple groups (`H72`),
   automorphism groups (`H74`), and group cohomology and extensions (`H75`),
   dispatching directly to `AlmostSimple`, `AutoGroup`, and `GroupCohom`. *)

(* Magma V2.30 almost simple group compatibility facade (`H72`).

   Implements: MAGMA_GRP_ASIM where type perm_grp = PermGroup.t and type simple_name = AlmostSimple.simple_name *)
structure MagmaGrpASim :>
  MAGMA_GRP_ASIM
    where type perm_grp = PermGroup.t
    and type simple_name = AlmostSimple.simple_name =
struct
  type budget = GroupBudget.t
  type perm_grp = PermGroup.t
  type simple_name = AlmostSimple.simple_name

  fun SimpleGroupName (bdg : budget) (g : perm_grp) : simple_name * string =
    let
      val s = AlmostSimple.identifySimplePerm bdg g
    in
      (s, AlmostSimple.formatName s)
    end

  val SimpleGroupsOfOrder = AlmostSimple.identifySimpleByOrder
  val IsAlmostSimple = AlmostSimple.isAlmostSimple

  fun StandardGenerators (bdg : budget) (s : simple_name) : (perm_grp * Perm.t list) option =
    Option.map (fn {permGroup, stdGens} => (permGroup, stdGens)) (AlmostSimple.standardGenerators bdg s)

  fun ClassicalMaximals (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx) (family : string, deg : int)
      : 'a MatCtx.mat list list =
    AlmostSimple.classicalMaximals bdg ctx {family = family, degree = deg}
end

(* Magma V2.30 automorphism group compatibility facade (`H74`).

   Implements: MAGMA_GRP_AUTO where type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type pc_elt = PcGroup.elt and type 'g aut_grp = 'g AutoGroup.t and type 'g aut_elt = 'g AutoGroup.auto *)
structure MagmaGrpAuto :>
  MAGMA_GRP_AUTO
    where type perm_grp = PermGroup.t
    and type pc_grp = PcGroup.t
    and type pc_elt = PcGroup.elt
    and type 'g aut_grp = 'g AutoGroup.t
    and type 'g aut_elt = 'g AutoGroup.auto =
struct
  type budget = GroupBudget.t
  type perm_grp = PermGroup.t
  type pc_grp = PcGroup.t
  type pc_elt = PcGroup.elt
  type 'g aut_grp = 'g AutoGroup.t
  type 'g aut_elt = 'g AutoGroup.auto

  val AutomorphismGroupPerm = AutoGroup.autPermGroup
  val AutomorphismGroupPC = AutoGroup.autPcGroup
  val AutomorphismGroupAb = AutoGroup.autAbelianGroup
  val Order = AutoGroup.order
  val OuterOrder = AutoGroup.outerOrder
  val Generators = AutoGroup.generators
  val InnerGenerators = AutoGroup.innerGenerators

  fun IsInner (aut : 'g aut_grp, f : 'g aut_elt) : bool * 'g option =
    case AutoGroup.isInner (aut, f) of
      SOME g => (true, SOME g)
    | NONE => (false, NONE)

  fun PermutationRepresentation (bdg : budget) (aut : 'g aut_grp)
      : ('g aut_elt, Perm.t) MathMap.iso * perm_grp =
    let
      val {permGroup, iso} = AutoGroup.permRep bdg aut
    in
      (iso, permGroup)
    end

  fun Holomorph (bdg : budget) (g : perm_grp) : perm_grp * (Perm.t, Perm.t) MathMap.hom =
    let
      val {holomorph, embedding} = AutoGroup.holomorphPerm bdg g
    in
      (holomorph, embedding)
    end
end

(* Magma V2.30 group cohomology and extension compatibility facade (`H75`).

   Implements: MAGMA_GRP_COH where type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type fp_grp = FpGroup.t and type 'r cohom_mod = 'r GroupCohom.cohom_mod *)
structure MagmaGrpCoh :>
  MAGMA_GRP_COH
    where type perm_grp = PermGroup.t
    and type pc_grp = PcGroup.t
    and type fp_grp = FpGroup.t
    and type 'r cohom_mod = 'r GroupCohom.cohom_mod =
struct
  type budget = GroupBudget.t
  type perm_grp = PermGroup.t
  type pc_grp = PcGroup.t
  type fp_grp = FpGroup.t
  type 'r cohom_mod = 'r GroupCohom.cohom_mod

  val CohomologyModulePermFF = GroupCohom.fromPermFF
  val CohomologyModulePermInt = GroupCohom.fromPermInt
  val CohomologyModulePermMod = GroupCohom.fromPermMod
  val CohomologyModulePcFF = GroupCohom.fromPcFF

  fun CohomologyGroupFF (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod, deg : int)
      : {dim : int, basis : 'a vector list} =
    case deg of
      0 => GroupCohom.h0FF bdg ctx cm
    | 1 => GroupCohom.h1FF bdg ctx cm
    | 2 => GroupCohom.h2FF bdg ctx cm
    | _ => MathError.raiseError (MathError.Domain, "MagmaGrpCoh.CohomologyGroupFF",
             "cohomology degree must be 0, 1, or 2")

  fun CohomologyDimension (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod, deg : int) : int =
    #dim (CohomologyGroupFF bdg ctx (cm, deg))

  fun CohomologyGroupInt (bdg : budget) (cm : IntInf.int cohom_mod, deg : int)
      : AbelianGroup.t * IntInf.int vector list =
    let
      val {group, basis} =
        case deg of
          0 => GroupCohom.h0Int bdg cm
        | 1 => GroupCohom.h1Int bdg cm
        | 2 => GroupCohom.h2Int bdg cm
        | _ => MathError.raiseError (MathError.Domain, "MagmaGrpCoh.CohomologyGroupInt",
                 "cohomology degree must be 0, 1, or 2")
    in
      (group, basis)
    end

  val SplitExtension = GroupCohom.splitExtension
  val Extension = GroupCohom.extension
  val Extensions = GroupCohom.extensions
  val DistinctExtensions = GroupCohom.distinctExtensions

  fun Inflation (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (quotMod : 'a cohom_mod, fullMod : 'a cohom_mod, deg : int) : 'a MatCtx.mat =
    GroupCohom.inflation bdg ctx {quotMod = quotMod, fullMod = fullMod, degree = deg}

  fun Restriction (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (fullMod : 'a cohom_mod, subMod : 'a cohom_mod, deg : int) : 'a MatCtx.mat =
    GroupCohom.restriction bdg ctx {fullMod = fullMod, subMod = subMod, degree = deg}

  fun Corestriction (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (subMod : 'a cohom_mod, fullMod : 'a cohom_mod, deg : int) : 'a MatCtx.mat =
    GroupCohom.corestriction bdg ctx {subMod = subMod, fullMod = fullMod, degree = deg}
end
