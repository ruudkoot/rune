(* Magma V2.30 compatibility facades for free and finitely presented groups
   (`H78`-`H80`), dispatching directly to `FreeGroup`, `FpGroup`,
   `ToddCoxeter`, and `FpQuotients`. *)

(* Magma V2.30 free group compatibility facade (`H78`).

   Implements: MAGMA_GRP_FREE where type grp = FreeGroup.t and type word = FreeGroup.word and type subgrp = FreeGroup.subgroup *)
structure MagmaGrpFree :>
  MAGMA_GRP_FREE
    where type grp = FreeGroup.t
    and type word = FreeGroup.word
    and type subgrp = FreeGroup.subgroup =
struct
  type budget = GroupBudget.t
  type grp = FreeGroup.t
  type word = FreeGroup.word
  type subgrp = FreeGroup.subgroup

  val FreeGroup = FreeGroup.make
  val Ngens = FreeGroup.rank
  val Generators = FreeGroup.generators
  val Word = FreeGroup.fromRaw
  val ElementToSequence = FreeGroup.toRaw
  val ExponentSum = FreeGroup.exponentSum

  fun IsConjugate (u : word, v : word) : bool * word option =
    case FreeGroup.isConjugate (u, v) of
      SOME c => (true, SOME c)
    | NONE => (false, NONE)

  val NielsenReduction = FreeGroup.nielsenBasis
  val Subgroup = FreeGroup.subgroupFromGens

  fun IsMember (w : word, h : subgrp) : bool =
    FreeGroup.subgroupMember (h, w)

  val IndexOpt = FreeGroup.subgroupIndex
  val Meet = FreeGroup.subgroupIntersect
end

(* Magma V2.30 finitely presented group compatibility facade (`H79`-`H80`).

   Implements: MAGMA_GRP_FP where type free_grp = FreeGroup.t and type word = FreeGroup.word and type grp = FpGroup.t and type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type pc_elt = PcGroup.elt and type gpc_grp = GpcGroup.t and type gpc_elt = GpcGroup.elt and type tc_strategy = ToddCoxeter.strategy *)
structure MagmaGrpFP :>
  MAGMA_GRP_FP
    where type free_grp = FreeGroup.t
    and type word = FreeGroup.word
    and type grp = FpGroup.t
    and type perm_grp = PermGroup.t
    and type pc_grp = PcGroup.t
    and type pc_elt = PcGroup.elt
    and type gpc_grp = GpcGroup.t
    and type gpc_elt = GpcGroup.elt
    and type tc_strategy = ToddCoxeter.strategy =
struct
  type budget = GroupBudget.t
  type free_grp = FreeGroup.t
  type word = FreeGroup.word
  type grp = FpGroup.t
  type perm_grp = PermGroup.t
  type pc_grp = PcGroup.t
  type pc_elt = PcGroup.elt
  type gpc_grp = GpcGroup.t
  type gpc_elt = GpcGroup.elt
  type tc_strategy = ToddCoxeter.strategy
  type coset_table = ToddCoxeter.coset_table
  type tc_partial = ToddCoxeter.partial_state

  val FPGroup = FpGroup.make
  val FromRelators = FpGroup.fromRelators
  val Ngens = FpGroup.numGenerators
  val Relations = FpGroup.relators
  val AbelianQuotientInvariants = FpGroup.abelianInvariants
  val Simplify = FpGroup.simplify
  val Rewrite = FpGroup.rewriteSubgroup

  fun ToddCoxeter (bdg : budget) {Strategy, Standardize} (g : grp, subGens : word list)
      : (coset_table, tc_partial) MathError.decision =
    ToddCoxeter.enumerate bdg {strategy = Strategy, standardize = Standardize} (g, subGens)

  val Index = ToddCoxeter.index
  val Order = FpGroup.order

  fun CosetAction (table : coset_table) : perm_grp * Perm.t vector =
    let
      val {permGroup, genImages} = ToddCoxeter.cosetAction table
    in
      (permGroup, genImages)
    end

  fun LowIndexSubgroups (bdg : budget) {MinIndex, MaxIndex, NormalOnly} (g : grp)
      : ({index : int, subgroupGens : word list, cosetTable : coset_table, isNormal : bool} list, int) MathError.decision =
    ToddCoxeter.lowIndexSubgroups bdg
      {minIndex = MinIndex, maxIndex = MaxIndex, normalOnly = NormalOnly}
      g

  fun AbelianQuotient (g : grp) : AbelianGroup.t * (word, AbelianGroup.elt) MathMap.hom =
    let
      val {quot, hom} = FpQuotients.abelianQuotient g
    in
      (quot, hom)
    end

  fun pQuotient (bdg : budget) {Prime, Class, Exponent} (g : grp)
      : pc_grp * (word, pc_elt) MathMap.hom =
    let
      val {quot, hom, ...} =
        FpQuotients.pQuotient bdg {prime = Prime, pClass = Class, exponentBound = Exponent} g
    in
      (quot, hom)
    end

  fun NilpotentQuotient (bdg : budget) (g : grp, c : int)
      : gpc_grp * (word, gpc_elt) MathMap.hom =
    let
      val {quot, hom, ...} = FpQuotients.nilpotentQuotient bdg {nilpClass = c} g
    in
      (quot, hom)
    end

  fun SolubleQuotient (bdg : budget) {OrderBound, Primes} (g : grp)
      : (pc_grp * (word, pc_elt) MathMap.hom, string) MathError.decision =
    case FpQuotients.solubleQuotient bdg {orderBound = OrderBound, primes = Primes} g of
      MathError.Decided {quot, hom} => MathError.Decided (quot, hom)
    | MathError.Undetermined u => MathError.Undetermined u

  fun SimpleQuotients (bdg : budget) (minOrd : IntInf.int, maxOrd : IntInf.int) (g : grp)
      : {name : string, quot : perm_grp, hom : (word, Perm.t) MathMap.hom} list =
    FpQuotients.simpleQuotients bdg {minOrder = minOrd, maxOrder = maxOrd} g

  fun GQuotients (bdg : budget) (g : grp, target : perm_grp) : (word, Perm.t) MathMap.hom list =
    List.map #hom (FpQuotients.gQuotients bdg (g, target))
end
