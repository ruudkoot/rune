(* Magma V2.30 typed compatibility facades for finitely presented semigroups
   (`H86`) and monoids given by rewrite systems (`H87`), dispatching directly
   to `FpSemigroup` and `RwsMonoid`. *)

(* Magma V2.30 finitely presented semigroup and Green's relations facade (`H86`).

   Implements: MAGMA_SGP_FP where type perm_grp = PermGroup.t and type sgp = FpSemigroup.t and type trans_sgp = FpSemigroup.trans_semigroup *)
structure MagmaSgpFP :>
  MAGMA_SGP_FP
    where type perm_grp = PermGroup.t
    and type sgp = FpSemigroup.t
    and type trans_sgp = FpSemigroup.trans_semigroup =
struct
  type budget = GroupBudget.t
  type perm_grp = PermGroup.t
  type sgp = FpSemigroup.t
  type trans_sgp = FpSemigroup.trans_semigroup
  type word = FpSemigroup.word
  type trans_elt = FpSemigroup.trans_elt
  type green_class = FpSemigroup.green_class
  type green_d_class = FpSemigroup.green_d_class

  val FPSemigroup = FpSemigroup.makeSemigroup
  val FPMonoid = FpSemigroup.makeMonoid
  val ToddCoxeter = FpSemigroup.toTransformationSemigroup
  val TransformationSemigroup = FpSemigroup.fromTransformations
  val Order = FpSemigroup.transOrder
  val Idempotents = FpSemigroup.idempotents
  val IsRegular = FpSemigroup.isRegular
  val IsInverse = FpSemigroup.isInverse

  fun LClasses (bdg : budget) (s : trans_sgp) : green_class list =
    #lClasses (FpSemigroup.greenRelations bdg s)

  fun RClasses (bdg : budget) (s : trans_sgp) : green_class list =
    #rClasses (FpSemigroup.greenRelations bdg s)

  fun HClasses (bdg : budget) (s : trans_sgp) : green_class list =
    #hClasses (FpSemigroup.greenRelations bdg s)

  fun DClasses (bdg : budget) (s : trans_sgp) : green_d_class list =
    #dClasses (FpSemigroup.greenRelations bdg s)

  fun JClasses (bdg : budget) (s : trans_sgp) : green_class list =
    #jClasses (FpSemigroup.greenRelations bdg s)

  val SchutzenbergerGroup = FpSemigroup.schutzenbergerGroup
end

(* Magma V2.30 monoid rewrite-system compatibility facade (`H87`).

   Implements: MAGMA_MON_RWS where type mon = RwsMonoid.t and type ordering = RwsMonoid.ordering *)
structure MagmaMonRWS :>
  MAGMA_MON_RWS
    where type mon = RwsMonoid.t
    and type ordering = RwsMonoid.ordering =
struct
  type budget = GroupBudget.t
  type mon = RwsMonoid.t
  type ordering = RwsMonoid.ordering
  type word = RwsMonoid.word
  type rule = RwsMonoid.rule

  fun RWSMonoid (bdg : budget) (n : int, ord : ordering, rels : (word * word) list)
      : (mon, {system : mon, processedPairs : int}) MathError.decision =
    RwsMonoid.knuthBendix bdg (RwsMonoid.fromRelations (n, ord, rels))

  val IsConfluent = RwsMonoid.isConfluent
  val Rules = RwsMonoid.rules
  val Reduce = RwsMonoid.reduce
  val EqualWord = RwsMonoid.equalWord
  val OrderOpt = RwsMonoid.orderOpt
end
