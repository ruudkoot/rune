(* Magma V2.30 typed compatibility facades for groups defined by rewrite
   systems (`H83`) and automatic and hyperbolic groups (`H84`), dispatching
   directly to `RwsGroup` and `AutoHypGroup`. *)

(* Magma V2.30 rewrite-system group compatibility facade (`H83`).

   Implements: MAGMA_GRP_RWS where type fp_grp = FpGroup.t and type grp = RwsGroup.t and type ordering = RwsGroup.ordering *)
structure MagmaGrpRWS :>
  MAGMA_GRP_RWS
    where type fp_grp = FpGroup.t
    and type grp = RwsGroup.t
    and type ordering = RwsGroup.ordering =
struct
  type budget = GroupBudget.t
  type fp_grp = FpGroup.t
  type grp = RwsGroup.t
  type ordering = RwsGroup.ordering
  type word = RwsGroup.word
  type rule = RwsGroup.rule

  fun RWSGroup (bdg : budget) (g : fp_grp, ord : ordering)
      : (grp, {system : grp, processedPairs : int}) MathError.decision =
    RwsGroup.knuthBendix bdg (RwsGroup.fromFpGroup (g, ord))

  val IsConfluent = RwsGroup.isConfluent
  val Rules = RwsGroup.rules
  val Reduce = RwsGroup.reduce
  val EqualWord = RwsGroup.equalWord
  val OrderOpt = RwsGroup.orderOpt
end

(* Magma V2.30 automatic and hyperbolic group compatibility facade (`H84`).

   Implements: MAGMA_GRP_ATC where type fp_grp = FpGroup.t and type grp = AutoHypGroup.t and type dfa = AutoHypGroup.dfa *)
structure MagmaGrpAtc :>
  MAGMA_GRP_ATC
    where type fp_grp = FpGroup.t
    and type grp = AutoHypGroup.t
    and type dfa = AutoHypGroup.dfa =
struct
  type budget = GroupBudget.t
  type fp_grp = FpGroup.t
  type grp = AutoHypGroup.t
  type dfa = AutoHypGroup.dfa
  type word = AutoHypGroup.word
  type growth_series = AutoHypGroup.growth_series
  type small_cancel_cert = AutoHypGroup.small_cancel_cert

  val AutomaticGroup = AutoHypGroup.automaticStructure
  val WordAcceptor = AutoHypGroup.wordAcceptor
  val Reduce = AutoHypGroup.reduce
  val EqualWord = AutoHypGroup.equalWord
  val OrderOpt = AutoHypGroup.orderOpt
  val GrowthFunction = AutoHypGroup.growthSeries
  val GrowthCoeffs = AutoHypGroup.growthCoeffs
  val IsHyperbolic = AutoHypGroup.isHyperbolic
end
