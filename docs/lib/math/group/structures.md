# Structures and what they implement

[Group Theory](README.md)

Every public structure of the library, with the signature it says it implements. Each has a page of
its own, which shows its members with the types it gives them; the signature's page says what they
mean. A signature of *none* means that no signature of the library names the structure: its own page
is then the only place it is described. *in* before a signature means that the signature of the
structure around it specifies this one.

`:>` before a signature means that the source seals the structure with it, so that its types are its
own; `:` that it matches it, which the test suite checks. Either way a program sees the members that
the signature names and no others.

| Structure |  | Signature | Realisations |  | Source |
| --- | --- | --- | --- | --- | --- |
| [`AlmostSimple`](str/AlmostSimple.md) | :> | [`ALMOST_SIMPLE`](sig/ALMOST_SIMPLE.md) | `where type perm_group = PermGroup.t` |  | [lib/math/group/almost\_simple.sml](../../../../lib/math/group/almost_simple.sml) |
| [`AutoGroup`](str/AutoGroup.md) | :> | [`AUTO_GROUP`](sig/AUTO_GROUP.md) | `where type perm_group = PermGroup.t and type pc_group = PcGroup.t and type pc_elt = PcGroup.elt` |  | [lib/math/group/auto\_group.sml](../../../../lib/math/group/auto_group.sml) |
| [`AutoHypGroup`](str/AutoHypGroup.md) | :> | [`AUTO_HYP_GROUP`](sig/AUTO_HYP_GROUP.md) | `where type fp_group = FpGroup.t and type rws_group = RwsGroup.t` |  | [lib/math/group/auto\_hyp\_group.sml](../../../../lib/math/group/auto_hyp_group.sml) |
| [`BlackBoxGroup`](str/BlackBoxGroup.md) | :> | [`BLACK_BOX_GROUP`](sig/BLACK_BOX_GROUP.md) | `where type slp = SlpGroup.slp` |  | [lib/math/group/black\_box\_group.sml](../../../../lib/math/group/black_box_group.sml) |
| [`BraidGroup`](str/BraidGroup.md) | :> | [`BRAID_GROUP`](sig/BRAID_GROUP.md) |  |  | [lib/math/group/braid\_group.sml](../../../../lib/math/group/braid_group.sml) |
| [`Bsgs`](str/Bsgs.md) | :> | [`BSGS`](sig/BSGS.md) |  |  | [lib/math/group/bsgs.sml](../../../../lib/math/group/bsgs.sml) |
| [`CompTree`](str/CompTree.md) | :> | [`COMP_TREE`](sig/COMP_TREE.md) | `where type slp = SlpGroup.slp and type perm_group = PermGroup.t` |  | [lib/math/group/comp\_tree.sml](../../../../lib/math/group/comp_tree.sml) |
| [`FpGroup`](str/FpGroup.md) | :> | [`FP_GROUP`](sig/FP_GROUP.md) | `where type free_group = FreeGroup.t and type word = FreeGroup.word and type perm_group = PermGroup.t` |  | [lib/math/group/fp\_group.sml](../../../../lib/math/group/fp_group.sml) |
| [`FpQuotients`](str/FpQuotients.md) | :> | [`FP_QUOTIENTS`](sig/FP_QUOTIENTS.md) | `where type fp_group = FpGroup.t and type word = FreeGroup.word and type pc_group = PcGroup.t and type pc_elt = PcGroup.elt and type gpc_group = GpcGroup.t and type gpc_elt = GpcGroup.elt and type perm_group = PermGroup.t` |  | [lib/math/group/fp\_quotients.sml](../../../../lib/math/group/fp_quotients.sml) |
| [`FpSemigroup`](str/FpSemigroup.md) | :> | [`FP_SEMIGROUP`](sig/FP_SEMIGROUP.md) | `where type perm_group = PermGroup.t` |  | [lib/math/group/fp\_semigroup.sml](../../../../lib/math/group/fp_semigroup.sml) |
| [`FreeGroup`](str/FreeGroup.md) | :> | [`FREE_GROUP`](sig/FREE_GROUP.md) |  |  | [lib/math/group/free\_group.sml](../../../../lib/math/group/free_group.sml) |
| [`GpcGroup`](str/GpcGroup.md) | :> | [`GPC_GROUP`](sig/GPC_GROUP.md) | `where type pc_group = PcGroup.t` |  | [lib/math/group/gpc\_group.sml](../../../../lib/math/group/gpc_group.sml) |
| [`GroupBudget`](str/GroupBudget.md) | :> | [`GROUP_BUDGET`](sig/GROUP_BUDGET.md) |  |  | [lib/math/group/group\_budget.sml](../../../../lib/math/group/group_budget.sml) |
| [`GroupCohom`](str/GroupCohom.md) | :> | [`GROUP_COHOM`](sig/GROUP_COHOM.md) | `where type perm_group = PermGroup.t and type pc_group = PcGroup.t and type fp_group = FpGroup.t` |  | [lib/math/group/group\_cohom.sml](../../../../lib/math/group/group_cohom.sml) |
| [`GroupDb`](str/GroupDb.md) | :> | [`GROUP_DB`](sig/GROUP_DB.md) | `where type perm_group = PermGroup.t and type pc_group = PcGroup.t` |  | [lib/math/group/group\_db.sml](../../../../lib/math/group/group_db.sml) |
| [`GroupOps`](str/GroupOps.md) | :> | [`GROUP_OPS`](sig/GROUP_OPS.md) |  |  | [lib/math/group/group\_ops.sml](../../../../lib/math/group/group_ops.sml) |
| [`MatGroup`](str/MatGroup.md) | :> | [`MAT_GROUP`](sig/MAT_GROUP.md) | `where type perm_group = PermGroup.t` |  | [lib/math/group/mat\_group.sml](../../../../lib/math/group/mat_group.sml) |
| [`MatGroupFF`](str/MatGroupFF.md) | :> | [`MAT_GROUP_FF`](sig/MAT_GROUP_FF.md) | `where type 'a comp_tree = 'a CompTree.node and type slp = SlpGroup.slp and type perm_group = PermGroup.t and type pc_group = PcGroup.t` |  | [lib/math/group/mat\_group\_ff.sml](../../../../lib/math/group/mat_group_ff.sml) |
| [`MatGroupInf`](str/MatGroupInf.md) | :> | [`MAT_GROUP_INF`](sig/MAT_GROUP_INF.md) | `where type gpc_group = GpcGroup.t and type perm_group = PermGroup.t` |  | [lib/math/group/mat\_group\_inf.sml](../../../../lib/math/group/mat_group_inf.sml) |
| [`MatGroupQZ`](str/MatGroupQZ.md) | :> | [`MAT_GROUP_QZ`](sig/MAT_GROUP_QZ.md) | `where type perm_group = PermGroup.t` |  | [lib/math/group/mat\_group\_qz.sml](../../../../lib/math/group/mat_group_qz.sml) |
| [`PcCollector`](str/PcCollector.md) | :> | [`PC_COLLECTOR`](sig/PC_COLLECTOR.md) |  |  | [lib/math/group/pc\_collector.sml](../../../../lib/math/group/pc_collector.sml) |
| [`PcGroup`](str/PcGroup.md) | :> | [`PC_GROUP`](sig/PC_GROUP.md) | `where type collector = PcCollector.t and type perm_group = PermGroup.t` |  | [lib/math/group/pc\_group.sml](../../../../lib/math/group/pc_group.sml) |
| [`PermBacktrack`](str/PermBacktrack.md) | :> | [`PERM_BACKTRACK`](sig/PERM_BACKTRACK.md) | `where type perm_group = PermGroup.t` |  | [lib/math/group/perm\_backtrack.sml](../../../../lib/math/group/perm_backtrack.sml) |
| [`PermGroup`](str/PermGroup.md) | :> | [`PERM_GROUP`](sig/PERM_GROUP.md) | `where type bsgs = Bsgs.t` |  | [lib/math/group/perm\_group.sml](../../../../lib/math/group/perm_group.sml) |
| [`PermSubgroups`](str/PermSubgroups.md) | :> | [`PERM_SUBGROUPS`](sig/PERM_SUBGROUPS.md) | `where type perm_group = PermGroup.t` |  | [lib/math/group/perm\_subgroups.sml](../../../../lib/math/group/perm_subgroups.sml) |
| [`RwsGroup`](str/RwsGroup.md) | :> | [`RWS_GROUP`](sig/RWS_GROUP.md) | `where type fp_group = FpGroup.t` |  | [lib/math/group/rws\_group.sml](../../../../lib/math/group/rws_group.sml) |
| [`RwsMonoid`](str/RwsMonoid.md) | :> | [`RWS_MONOID`](sig/RWS_MONOID.md) |  |  | [lib/math/group/rws\_monoid.sml](../../../../lib/math/group/rws_monoid.sml) |
| [`SlpGroup`](str/SlpGroup.md) | :> | [`SLP_GROUP`](sig/SLP_GROUP.md) |  |  | [lib/math/group/slp\_group.sml](../../../../lib/math/group/slp_group.sml) |
| [`SpinBasis`](str/SpinBasis.md) | :> | [`SPIN_BASIS`](sig/SPIN_BASIS.md) |  |  | [lib/math/group/spin\_basis.sml](../../../../lib/math/group/spin_basis.sml) |
| [`ToddCoxeter`](str/ToddCoxeter.md) | :> | [`TODD_COXETER`](sig/TODD_COXETER.md) | `where type fp_group = FpGroup.t and type word = FreeGroup.word and type perm_group = PermGroup.t` |  | [lib/math/group/todd\_coxeter.sml](../../../../lib/math/group/todd_coxeter.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
