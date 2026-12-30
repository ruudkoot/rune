# Structures and what they implement

[Magma V2.30 Group Theory Compatibility Facade](README.md)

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
| [`MagmaGrp`](str/MagmaGrp.md) | :> | [`MAGMA_GRP`](sig/MAGMA_GRP.md) |  |  | [lib/compat/magma/group/magma\_grp.sml](../../../../lib/compat/magma/group/magma_grp.sml) |
| [`MagmaGrpASim`](str/MagmaGrpASim.md) | :> | [`MAGMA_GRP_ASIM`](sig/MAGMA_GRP_ASIM.md) | `where type perm_grp = PermGroup.t and type simple_name = AlmostSimple.simple_name` |  | [lib/compat/magma/group/magma\_grp\_struct.sml](../../../../lib/compat/magma/group/magma_grp_struct.sml) |
| [`MagmaGrpAb`](str/MagmaGrpAb.md) | :> | [`MAGMA_GRP_AB`](sig/MAGMA_GRP_AB.md) |  |  | [lib/compat/magma/group/magma\_grp.sml](../../../../lib/compat/magma/group/magma_grp.sml) |
| [`MagmaGrpAtc`](str/MagmaGrpAtc.md) | :> | [`MAGMA_GRP_ATC`](sig/MAGMA_GRP_ATC.md) | `where type fp_grp = FpGroup.t and type grp = AutoHypGroup.t and type dfa = AutoHypGroup.dfa` |  | [lib/compat/magma/group/magma\_grp\_rws.sml](../../../../lib/compat/magma/group/magma_grp_rws.sml) |
| [`MagmaGrpAuto`](str/MagmaGrpAuto.md) | :> | [`MAGMA_GRP_AUTO`](sig/MAGMA_GRP_AUTO.md) | `where type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type pc_elt = PcGroup.elt and type 'g aut_grp = 'g AutoGroup.t and type 'g aut_elt = 'g AutoGroup.auto` |  | [lib/compat/magma/group/magma\_grp\_struct.sml](../../../../lib/compat/magma/group/magma_grp_struct.sml) |
| [`MagmaGrpBB`](str/MagmaGrpBB.md) | :> | [`MAGMA_GRP_BB`](sig/MAGMA_GRP_BB.md) | `where type 'g grp = 'g BlackBoxGroup.t and type 'g proc = 'g BlackBoxGroup.random_process and type slp = SlpGroup.slp` |  | [lib/compat/magma/group/magma\_grp.sml](../../../../lib/compat/magma/group/magma_grp.sml) |
| [`MagmaGrpBrd`](str/MagmaGrpBrd.md) | :> | [`MAGMA_GRP_BRD`](sig/MAGMA_GRP_BRD.md) | `where type grp = BraidGroup.t and type elt = BraidGroup.braid` |  | [lib/compat/magma/group/magma\_grp\_brd.sml](../../../../lib/compat/magma/group/magma_grp_brd.sml) |
| [`MagmaGrpCoh`](str/MagmaGrpCoh.md) | :> | [`MAGMA_GRP_COH`](sig/MAGMA_GRP_COH.md) | `where type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type fp_grp = FpGroup.t and type 'r cohom_mod = 'r GroupCohom.cohom_mod` |  | [lib/compat/magma/group/magma\_grp\_struct.sml](../../../../lib/compat/magma/group/magma_grp_struct.sml) |
| [`MagmaGrpData`](str/MagmaGrpData.md) | :> | [`MAGMA_GRP_DATA`](sig/MAGMA_GRP_DATA.md) | `where type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type db_group = GroupDb.db_group` |  | [lib/compat/magma/group/magma\_grp\_data.sml](../../../../lib/compat/magma/group/magma_grp_data.sml) |
| [`MagmaGrpFP`](str/MagmaGrpFP.md) | :> | [`MAGMA_GRP_FP`](sig/MAGMA_GRP_FP.md) | `where type free_grp = FreeGroup.t and type word = FreeGroup.word and type grp = FpGroup.t and type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type pc_elt = PcGroup.elt and type gpc_grp = GpcGroup.t and type gpc_elt = GpcGroup.elt and type tc_strategy = ToddCoxeter.strategy` |  | [lib/compat/magma/group/magma\_grp\_fp.sml](../../../../lib/compat/magma/group/magma_grp_fp.sml) |
| [`MagmaGrpFree`](str/MagmaGrpFree.md) | :> | [`MAGMA_GRP_FREE`](sig/MAGMA_GRP_FREE.md) | `where type grp = FreeGroup.t and type word = FreeGroup.word and type subgrp = FreeGroup.subgroup` |  | [lib/compat/magma/group/magma\_grp\_fp.sml](../../../../lib/compat/magma/group/magma_grp_fp.sml) |
| [`MagmaGrpGPC`](str/MagmaGrpGPC.md) | :> | [`MAGMA_GRP_GPC`](sig/MAGMA_GRP_GPC.md) | `where type grp = GpcGroup.t and type elt = GpcGroup.elt` |  | [lib/compat/magma/group/magma\_grp\_pc.sml](../../../../lib/compat/magma/group/magma_grp_pc.sml) |
| [`MagmaGrpMat`](str/MagmaGrpMat.md) | :> | [`MAGMA_GRP_MAT`](sig/MAGMA_GRP_MAT.md) | `where type 'a grp = 'a MatGroup.t and type perm_grp = PermGroup.t` |  | [lib/compat/magma/group/magma\_grp\_mat.sml](../../../../lib/compat/magma/group/magma_grp_mat.sml) |
| [`MagmaGrpMatFF`](str/MagmaGrpMatFF.md) | :> | [`MAGMA_GRP_MAT_FF`](sig/MAGMA_GRP_MAT_FF.md) | `where type 'a grp = 'a MatGroupFF.t and type 'a tree = 'a CompTree.node and type slp = SlpGroup.slp and type perm_grp = PermGroup.t` |  | [lib/compat/magma/group/magma\_grp\_mat.sml](../../../../lib/compat/magma/group/magma_grp_mat.sml) |
| [`MagmaGrpMatInf`](str/MagmaGrpMatInf.md) | :> | [`MAGMA_GRP_MAT_INF`](sig/MAGMA_GRP_MAT_INF.md) | `where type 'a grp = 'a MatGroupInf.t and type gpc_grp = GpcGroup.t` |  | [lib/compat/magma/group/magma\_grp\_mat.sml](../../../../lib/compat/magma/group/magma_grp_mat.sml) |
| [`MagmaGrpMatQZ`](str/MagmaGrpMatQZ.md) | :> | [`MAGMA_GRP_MAT_QZ`](sig/MAGMA_GRP_MAT_QZ.md) | `where type int_grp = MatGroupQZ.int_mat_group and type rat_grp = MatGroupQZ.rat_mat_group` |  | [lib/compat/magma/group/magma\_grp\_mat.sml](../../../../lib/compat/magma/group/magma_grp_mat.sml) |
| [`MagmaGrpPC`](str/MagmaGrpPC.md) | :> | [`MAGMA_GRP_PC`](sig/MAGMA_GRP_PC.md) | `where type grp = PcGroup.t and type elt = PcGroup.elt and type perm_grp = PermGroup.t` |  | [lib/compat/magma/group/magma\_grp\_pc.sml](../../../../lib/compat/magma/group/magma_grp_pc.sml) |
| [`MagmaGrpPerm`](str/MagmaGrpPerm.md) | :> | [`MAGMA_GRP_PERM`](sig/MAGMA_GRP_PERM.md) | `where type grp = PermGroup.t and type bsgs = Bsgs.t` |  | [lib/compat/magma/group/magma\_grp\_perm.sml](../../../../lib/compat/magma/group/magma_grp_perm.sml) |
| [`MagmaGrpRWS`](str/MagmaGrpRWS.md) | :> | [`MAGMA_GRP_RWS`](sig/MAGMA_GRP_RWS.md) | `where type fp_grp = FpGroup.t and type grp = RwsGroup.t and type ordering = RwsGroup.ordering` |  | [lib/compat/magma/group/magma\_grp\_rws.sml](../../../../lib/compat/magma/group/magma_grp_rws.sml) |
| [`MagmaGrpSLP`](str/MagmaGrpSLP.md) | :> | [`MAGMA_GRP_SLP`](sig/MAGMA_GRP_SLP.md) | `where type grp = SlpGroup.group and type elt = SlpGroup.slp` |  | [lib/compat/magma/group/magma\_grp.sml](../../../../lib/compat/magma/group/magma_grp.sml) |
| [`MagmaMonRWS`](str/MagmaMonRWS.md) | :> | [`MAGMA_MON_RWS`](sig/MAGMA_MON_RWS.md) | `where type mon = RwsMonoid.t and type ordering = RwsMonoid.ordering` |  | [lib/compat/magma/group/magma\_sgp.sml](../../../../lib/compat/magma/group/magma_sgp.sml) |
| [`MagmaSgpFP`](str/MagmaSgpFP.md) | :> | [`MAGMA_SGP_FP`](sig/MAGMA_SGP_FP.md) | `where type perm_grp = PermGroup.t and type sgp = FpSemigroup.t and type trans_sgp = FpSemigroup.trans_semigroup` |  | [lib/compat/magma/group/magma\_sgp.sml](../../../../lib/compat/magma/group/magma_sgp.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
