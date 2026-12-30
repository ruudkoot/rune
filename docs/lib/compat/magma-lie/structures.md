# Structures and what they implement

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](README.md)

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
| [`MagmaAlgLie`](str/MagmaAlgLie.md) | :> | [`MAGMA_ALG_LIE`](sig/MAGMA_ALG_LIE.md) | `where type root_dtm = RootDatum.t and type 'k alg = 'k LieAlg.t and type 'k ideal = 'k LieAlg.ideal and type cartan_type_kind = LieAlg.cartan_type_kind and type 'k fp_lie = 'k LieAlg.fp_lie and type 'k fp_truncation = 'k LieAlg.fp_truncation and type 'k chevalley_basis = 'k LieStruct.chevalley_basis and type 'k nilpotent_orbit = 'k LieStruct.nilpotent_orbit and type 'k uea = 'k Uea.t and type 'k uea_elt = 'k Uea.elt` |  | [lib/compat/magma/lie/magma\_alg\_lie.sml](../../../../lib/compat/magma/lie/magma_alg_lie.sml) |
| [`MagmaAlgLieKM`](str/MagmaAlgLieKM.md) | :> | [`MAGMA_ALG_LIE_KM`](sig/MAGMA_ALG_LIE_KM.md) | `where type km_alg = KacMoody.t` |  | [lib/compat/magma/lie/magma\_alg\_lie\_km.sml](../../../../lib/compat/magma/lie/magma_alg_lie_km.sml) |
| [`MagmaAlgQEA`](str/MagmaAlgQEA.md) | :> | [`MAGMA_ALG_QEA`](sig/MAGMA_ALG_QEA.md) | `where type root_dtm = RootDatum.t and type qea = QuantumGrp.t and type elt = QuantumGrp.elt and type canonical_elt = QuantumGrp.canonical_elt and type q_rep = QuantumGrp.q_rep and type crystal_graph = QuantumGrp.crystal_graph` |  | [lib/compat/magma/lie/magma\_alg\_qea.sml](../../../../lib/compat/magma/lie/magma_alg_qea.sml) |
| [`MagmaCartan`](str/MagmaCartan.md) | :> | [`MAGMA_CARTAN`](sig/MAGMA_CARTAN.md) | `where type cartan = Cartan.t and type cartan_name = Cartan.cartan_name` |  | [lib/compat/magma/lie/magma\_cartan.sml](../../../../lib/compat/magma/lie/magma_cartan.sml) |
| [`MagmaGrpCox`](str/MagmaGrpCox.md) | :> | [`MAGMA_GRP_COX`](sig/MAGMA_GRP_COX.md) | `where type grp = CoxeterGroup.t and type elt = CoxeterGroup.elt and type braid_grp = BraidGroup.t` |  | [lib/compat/magma/lie/magma\_grp\_cox.sml](../../../../lib/compat/magma/lie/magma_grp_cox.sml) |
| [`MagmaGrpLie`](str/MagmaGrpLie.md) | :> | [`MAGMA_GRP_LIE`](sig/MAGMA_GRP_LIE.md) | `where type root_dtm = RootDatum.t and type weyl_grp = CoxeterGroup.t and type 'k grp = 'k GroupOfLieType.t and type 'k elt = 'k GroupOfLieType.elt and type ('g, 'k) grp_rep = ('g, 'k) GrpRep.t` |  | [lib/compat/magma/lie/magma\_grp\_lie.sml](../../../../lib/compat/magma/lie/magma_grp_lie.sml) |
| [`MagmaGrpRed`](str/MagmaGrpRed.md) | :> | [`MAGMA_GRP_RED`](sig/MAGMA_GRP_RED.md) | `where type root_dtm = RootDatum.t and type 'k grp = 'k ReductiveGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k inner_form_class = 'k ReductiveGroup.inner_form_class` |  | [lib/compat/magma/lie/magma\_grp\_red.sml](../../../../lib/compat/magma/lie/magma_grp_red.sml) |
| [`MagmaGrpRfl`](str/MagmaGrpRfl.md) | :> | [`MAGMA_GRP_RFL`](sig/MAGMA_GRP_RFL.md) | `where type grp = ReflectionGroup.t` |  | [lib/compat/magma/lie/magma\_grp\_rfl.sml](../../../../lib/compat/magma/lie/magma_grp_rfl.sml) |
| [`MagmaLie`](str/MagmaLie.md) | :> | [`MAGMA_LIE`](sig/MAGMA_LIE.md) | `where type cartan = Cartan.t and type root_sys = RootSys.t and type root_dtm = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type coxeter_grp = CoxeterGroup.t and type reflection_grp = ReflectionGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k reductive_grp = 'k ReductiveGroup.t and type 'k lie_bundle = 'k Lie.lie_bundle` |  | [lib/compat/magma/lie/magma\_lie.sml](../../../../lib/compat/magma/lie/magma_lie.sml) |
| [`MagmaLieReps`](str/MagmaLieReps.md) | :> | [`MAGMA_LIE_REPS`](sig/MAGMA_LIE_REPS.md) | `where type root_dtm = RootDatum.t and type 'k lie_alg = 'k LieAlg.t and type rep_decomp = LieReps.rep_decomp and type 'k hw_module = 'k LieReps.hw_module and type subalgebra_embedding = LieReps.subalgebra_embedding and type crystal_graph = LieReps.crystal_graph` |  | [lib/compat/magma/lie/magma\_lie\_reps.sml](../../../../lib/compat/magma/lie/magma_lie_reps.sml) |
| [`MagmaRootDtm`](str/MagmaRootDtm.md) | :> | [`MAGMA_ROOT_DTM`](sig/MAGMA_ROOT_DTM.md) | `where type root_dtm = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type datum_hom = RootDatum.datum_hom` |  | [lib/compat/magma/lie/magma\_root\_dtm.sml](../../../../lib/compat/magma/lie/magma_root_dtm.sml) |
| [`MagmaRootSys`](str/MagmaRootSys.md) | :> | [`MAGMA_ROOT_SYS`](sig/MAGMA_ROOT_SYS.md) | `where type root_sys = RootSys.t` |  | [lib/compat/magma/lie/magma\_root\_sys.sml](../../../../lib/compat/magma/lie/magma_root_sys.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
