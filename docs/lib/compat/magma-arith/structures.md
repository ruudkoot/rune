# Structures and what they implement

[Magma V2.30 Arithmetic Geometry, Quaternion Orders, and Modular Forms Compatibility Facade](README.md)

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
| [`MagmaAlgQuat`](str/MagmaAlgQuat.md) | :> | [`MAGMA_ALG_QUAT`](sig/MAGMA_ALG_QUAT.md) | `where type quat_q = QuatAlg.quat_q and type elt_q = QuatAlg.elt_q and type order_q = QuatAlg.order_q and type ideal_q = QuatAlg.ideal_q and type quat_nf = QuatAlg.quat_nf and type elt_nf = QuatAlg.elt_nf and type order_nf = QuatAlg.order_nf and type ideal_nf = QuatAlg.ideal_nf and type 'a quat_fun = 'a QuatAlg.quat_fun and type 'a elt_fun = 'a QuatAlg.elt_fun and type 'a order_fun = 'a QuatAlg.order_fun and type 'a ideal_fun = 'a QuatAlg.ideal_fun and type csa = CsAlg.t and type csa_elt = CsAlg.elt and type csa_lat = CsAlg.lattice` |  | [lib/compat/magma/arith/magma\_quat\_conic.sml](../../../../lib/compat/magma/arith/magma_quat_conic.sml) |
| [`MagmaCrvCon`](str/MagmaCrvCon.md) | :> | [`MAGMA_CRV_CON`](sig/MAGMA_CRV_CON.md) |  |  | [lib/compat/magma/arith/magma\_quat\_conic.sml](../../../../lib/compat/magma/arith/magma_quat_conic.sml) |
| [`MagmaCrvEll`](str/MagmaCrvEll.md) | :> | [`MAGMA_CRV_ELL`](sig/MAGMA_CRV_ELL.md) | `where type curve_c = Ell.curve_c and type curve_padic = Ell.curve_padic` |  | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../lib/compat/magma/arith/magma_crv_ell.sml) |
| [`MagmaCrvEllFF`](str/MagmaCrvEllFF.md) | :> | [`MAGMA_CRV_ELL_FF`](sig/MAGMA_CRV_ELL_FF.md) | `where type curve = Ell.curve_ff` |  | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../lib/compat/magma/arith/magma_crv_ell.sml) |
| [`MagmaCrvEllFun`](str/MagmaCrvEllFun.md) | :> | [`MAGMA_CRV_ELL_FUN`](sig/MAGMA_CRV_ELL_FUN.md) | `where type 'a curve = 'a EllFun.curve and type 'a alg_curve = 'a EllFun.alg_curve` |  | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../lib/compat/magma/arith/magma_crv_ell.sml) |
| [`MagmaCrvEllQNF`](str/MagmaCrvEllQNF.md) | :> | [`MAGMA_CRV_ELL_QNF`](sig/MAGMA_CRV_ELL_QNF.md) | `where type curve_q = Ell.curve_q and type curve_nf = Ell.curve_nf and type rank_ctx = Ell.rank_ctx` |  | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../lib/compat/magma/arith/magma_crv_ell.sml) |
| [`MagmaCrvG1`](str/MagmaCrvG1.md) | :> | [`MAGMA_CRV_G1`](sig/MAGMA_CRV_G1.md) |  |  | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../lib/compat/magma/arith/magma_crv_ell.sml) |
| [`MagmaCrvG3`](str/MagmaCrvG3.md) | :> | [`MAGMA_CRV_G3`](sig/MAGMA_CRV_G3.md) |  |  | [lib/compat/magma/arith/magma\_crv\_ell.sml](../../../../lib/compat/magma/arith/magma_crv_ell.sml) |
| [`MagmaCrvHyp`](str/MagmaCrvHyp.md) | :> | [`MAGMA_CRV_HYP`](sig/MAGMA_CRV_HYP.md) | `where type 'a divisor = 'a JacHyp.divisor` |  | [lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml](../../../../lib/compat/magma/arith/magma_crv_hyp_mod.sml) |
| [`MagmaCrvMod`](str/MagmaCrvMod.md) | :> | [`MAGMA_CRV_MOD`](sig/MAGMA_CRV_MOD.md) |  |  | [lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml](../../../../lib/compat/magma/arith/magma_crv_hyp_mod.sml) |
| [`MagmaGrpPSL2`](str/MagmaGrpPSL2.md) | :> | [`MAGMA_GRP_PSL2`](sig/MAGMA_GRP_PSL2.md) | `where type grp = CongSubgrp.t` |  | [lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml](../../../../lib/compat/magma/arith/magma_crv_hyp_mod.sml) |
| [`MagmaGrpPSL2Shim`](str/MagmaGrpPSL2Shim.md) | :> | [`MAGMA_GRP_PSL2_SHIM`](sig/MAGMA_GRP_PSL2_SHIM.md) | `where type shimura = ShimuraCurve.t` |  | [lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml](../../../../lib/compat/magma/arith/magma_crv_hyp_mod.sml) |
| [`MagmaHgm`](str/MagmaHgm.md) | :> | [`MAGMA_HGM`](sig/MAGMA_HGM.md) | `where type hgm = Hgm.t` |  | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |
| [`MagmaLseries`](str/MagmaLseries.md) | :> | [`MAGMA_LSERIES`](sig/MAGMA_LSERIES.md) | `where type lfun = LFun.t` |  | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |
| [`MagmaModAbVar`](str/MagmaModAbVar.md) | :> | [`MAGMA_MOD_AB_VAR`](sig/MAGMA_MOD_AB_VAR.md) | `where type abvar = ModAbVar.t` |  | [lib/compat/magma/arith/magma\_modform.sml](../../../../lib/compat/magma/arith/magma_modform.sml) |
| [`MagmaModBrdt`](str/MagmaModBrdt.md) | :> | [`MAGMA_MOD_BRDT`](sig/MAGMA_MOD_BRDT.md) | `where type brandt = BrandtMod.t and type subspace = BrandtMod.subspace` |  | [lib/compat/magma/arith/magma\_modform.sml](../../../../lib/compat/magma/arith/magma_modform.sml) |
| [`MagmaModFrm`](str/MagmaModFrm.md) | :> | [`MAGMA_MOD_FRM`](sig/MAGMA_MOD_FRM.md) | `where type space = ModForm.space and type form = ModForm.form and type atkin_data = ModForm.atkin_data and type mf_symbol = ModForm.mf_symbol and type half_space = ModFormExt.half_space` |  | [lib/compat/magma/arith/magma\_modform.sml](../../../../lib/compat/magma/arith/magma_modform.sml) |
| [`MagmaModFrmAlg`](str/MagmaModFrmAlg.md) | :> | [`MAGMA_MOD_FRM_ALG`](sig/MAGMA_MOD_FRM_ALG.md) | `where type space = AlgMF.t` |  | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |
| [`MagmaModFrmBianchi`](str/MagmaModFrmBianchi.md) | :> | [`MAGMA_MOD_FRM_BIANCHI`](sig/MAGMA_MOD_FRM_BIANCHI.md) | `where type space = BianchiMF.t` |  | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |
| [`MagmaModFrmHil`](str/MagmaModFrmHil.md) | :> | [`MAGMA_MOD_FRM_HIL`](sig/MAGMA_MOD_FRM_HIL.md) | `where type space = HilbertMF.t` |  | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |
| [`MagmaModSS`](str/MagmaModSS.md) | :> | [`MAGMA_MOD_SS`](sig/MAGMA_MOD_SS.md) | `where type mod_ss = ModSS.t and type subspace = ModSS.subspace` |  | [lib/compat/magma/arith/magma\_modform.sml](../../../../lib/compat/magma/arith/magma_modform.sml) |
| [`MagmaModSym`](str/MagmaModSym.md) | :> | [`MAGMA_MOD_SYM`](sig/MAGMA_MOD_SYM.md) | `where type space = ModSym.space and type subspace = ModSym.subspace and type sym = ModSym.sym and type oms_classic = ModSym.oms and type padic_ctx = ModSym.padic_ctx and type padic_moments = ModSym.padic_moments and type dist = ModFormExt.dist and type oms_space = ModFormExt.oms_space and type oms = ModFormExt.oms` |  | [lib/compat/magma/arith/magma\_modform.sml](../../../../lib/compat/magma/arith/magma_modform.sml) |
| [`MagmaRepLoc`](str/MagmaRepLoc.md) | :> | [`MAGMA_REP_LOC`](sig/MAGMA_REP_LOC.md) | `where type rep = AdmissibleGL2.t` |  | [lib/compat/magma/arith/magma\_higher\_lfun.sml](../../../../lib/compat/magma/arith/magma_higher_lfun.sml) |
| [`MagmaSmallModCrv`](str/MagmaSmallModCrv.md) | :> | [`MAGMA_SMALL_MOD_CRV`](sig/MAGMA_SMALL_MOD_CRV.md) | `where type curve = SmallModCurve.curve and type lmfdb_hook = SmallModCurve.lmfdb_hook` |  | [lib/compat/magma/arith/magma\_crv\_hyp\_mod.sml](../../../../lib/compat/magma/arith/magma_crv_hyp_mod.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
