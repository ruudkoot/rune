# Structures and what they implement

[Magma V2.30 Fields, Local Rings, and Function Fields Compatibility Facade](README.md)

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
| [`MagmaAlgEtQ`](str/MagmaAlgEtQ.md) | :> | [`MAGMA_ALG_ET_Q`](sig/MAGMA_ALG_ET_Q.md) | `where type alg = EtaleAlg.t and type elt = EtaleAlg.elt and type ord = EtaleAlg.order and type idl = EtaleAlg.ideal` |  | [lib/compat/magma/fields/magma\_fld\_ab.sml](../../../../lib/compat/magma/fields/magma_fld_ab.sml) |
| [`MagmaArtRep`](str/MagmaArtRep.md) | :> | [`MAGMA_ART_REP`](sig/MAGMA_ART_REP.md) | `where type field_ctx = ArtinRep.field_ctx and type rep = ArtinRep.t` |  | [lib/compat/magma/fields/magma\_art\_rep.sml](../../../../lib/compat/magma/fields/magma_art_rep.sml) |
| [`MagmaFldAC`](str/MagmaFldAC.md) | :> | [`MAGMA_FLD_AC`](sig/MAGMA_FLD_AC.md) | `where type 'k closure = 'k AlgClosure.closure and type 'k elt = 'k AlgClosure.elt` |  | [lib/compat/magma/fields/magma\_alg\_ext.sml](../../../../lib/compat/magma/fields/magma_alg_ext.sml) |
| [`MagmaFldAb`](str/MagmaFldAb.md) | :> | [`MAGMA_FLD_AB`](sig/MAGMA_FLD_AB.md) | `where type rcg = Bnr.t` |  | [lib/compat/magma/fields/magma\_fld\_ab.sml](../../../../lib/compat/magma/fields/magma_fld_ab.sml) |
| [`MagmaFldCyc`](str/MagmaFldCyc.md) | :> | [`MAGMA_FLD_CYC`](sig/MAGMA_FLD_CYC.md) | `where type fld = CycField.field and type elt = CycField.elt` |  | [lib/compat/magma/fields/magma\_fld\_num.sml](../../../../lib/compat/magma/fields/magma_fld_num.sml) |
| [`MagmaFldFunAb`](str/MagmaFldFunAb.md) | :> | [`MAGMA_FLD_FUN_AB`](sig/MAGMA_FLD_FUN_AB.md) | `where type 'a witt_ring = 'a WittRing.ring and type 'a witt_vec = 'a WittRing.vec and type 'a ore_ring = 'a DrinfeldMod.ore_ring and type 'a ore_poly = 'a DrinfeldMod.ore_poly and type ('k, 'a) drinfeld_mod = ('k, 'a) DrinfeldMod.module` |  | [lib/compat/magma/fields/magma\_fld\_fun.sml](../../../../lib/compat/magma/fields/magma_fld_fun.sml) |
| [`MagmaFldFunG`](str/MagmaFldFunG.md) | :> | [`MAGMA_FLD_FUN_G`](sig/MAGMA_FLD_FUN_G.md) | `where type 'a fld = 'a AlgFunField.field and type 'a elt = 'a AlgFunField.elt and type 'a ord = 'a FunOrder.order and type 'a idl = 'a FunOrder.ideal and type 'a place = 'a Places.place and type 'a res_elt = 'a Places.res_elt and type 'a div_elt = 'a Divisor.divisor and type 'a diff_elt = 'a Divisor.differential` |  | [lib/compat/magma/fields/magma\_fld\_fun.sml](../../../../lib/compat/magma/fields/magma_fld_fun.sml) |
| [`MagmaFldFunRat`](str/MagmaFldFunRat.md) | :> | [`MAGMA_FLD_FUN_RAT`](sig/MAGMA_FLD_FUN_RAT.md) | `where type 'a uni_field = 'a RatFunField.uni_field and type 'a uni_elt = 'a RatFunField.uni_elt and type 'a pgl2_auto = 'a RatFunField.pgl2_auto and type 'a multi_field = 'a RatFunField.multi_field and type 'a multi_elt = 'a RatFunField.multi_elt` |  | [lib/compat/magma/fields/magma\_fld\_fun.sml](../../../../lib/compat/magma/fields/magma_fld_fun.sml) |
| [`MagmaFldNum`](str/MagmaFldNum.md) | :> | [`MAGMA_FLD_NUM`](sig/MAGMA_FLD_NUM.md) | `where type fld = Nf.t and type elt = Nf.elt` |  | [lib/compat/magma/fields/magma\_fld\_num.sml](../../../../lib/compat/magma/fields/magma_fld_num.sml) |
| [`MagmaFldQuad`](str/MagmaFldQuad.md) | :> | [`MAGMA_FLD_QUAD`](sig/MAGMA_FLD_QUAD.md) | `where type quad_elt = QuadField.quad_elt` |  | [lib/compat/magma/fields/magma\_fld\_num.sml](../../../../lib/compat/magma/fields/magma_fld_num.sml) |
| [`MagmaGalRep`](str/MagmaGalRep.md) | :> | [`MAGMA_GAL_REP`](sig/MAGMA_GAL_REP.md) | `where type rep = LocalGalRep.rep` |  | [lib/compat/magma/fields/magma\_rng\_loc.sml](../../../../lib/compat/magma/fields/magma_rng_loc.sml) |
| [`MagmaGrpDrch`](str/MagmaGrpDrch.md) | :> | [`MAGMA_GRP_DRCH`](sig/MAGMA_GRP_DRCH.md) | `where type drch_grp = ZnStar.group and type drch_elt = ZnStar.dchar and type gchar_grp = GChar.t and type gchar_elt = GChar.chi` |  | [lib/compat/magma/fields/magma\_fld\_ab.sml](../../../../lib/compat/magma/fields/magma_fld_ab.sml) |
| [`MagmaModDed`](str/MagmaModDed.md) | :> | [`MAGMA_MOD_DED`](sig/MAGMA_MOD_DED.md) | `where type ('a, 'i) module = ('a, 'i) ModDed.t and type ('a, 'i) mod_hom = ('a, 'i) ModDed.mod_hom` |  | [lib/compat/magma/fields/magma\_art\_rep.sml](../../../../lib/compat/magma/fields/magma_art_rep.sml) |
| [`MagmaRngGal`](str/MagmaRngGal.md) | :> | [`MAGMA_RNG_GAL`](sig/MAGMA_RNG_GAL.md) | `where type ring = GaloisRing.ring and type elt = GaloisRing.elt` |  | [lib/compat/magma/fields/magma\_alg\_ext.sml](../../../../lib/compat/magma/fields/magma_alg_ext.sml) |
| [`MagmaRngLoc`](str/MagmaRngLoc.md) | :> | [`MAGMA_RNG_LOC`](sig/MAGMA_RNG_LOC.md) | `where type ext = PadicExt.ext and type elt = PadicExt.elt` |  | [lib/compat/magma/fields/magma\_rng\_loc.sml](../../../../lib/compat/magma/fields/magma_rng_loc.sml) |
| [`MagmaRngLocA`](str/MagmaRngLocA.md) | :> | [`MAGMA_RNG_LOC_A`](sig/MAGMA_RNG_LOC_A.md) | `where type fld = LocalField.field and type elt = LocalField.elt` |  | [lib/compat/magma/fields/magma\_rng\_loc.sml](../../../../lib/compat/magma/fields/magma_rng_loc.sml) |
| [`MagmaRngOrd`](str/MagmaRngOrd.md) | :> | [`MAGMA_RNG_ORD`](sig/MAGMA_RNG_ORD.md) | `where type ord = Montes.order and type ord_ideal = Montes.ord_ideal and type max_ideal = Ideal.t and type bnf = Bnf.t and type thue = Thue.t` |  | [lib/compat/magma/fields/magma\_rng\_ord.sml](../../../../lib/compat/magma/fields/magma_rng_ord.sml) |
| [`MagmaRngOrdGal`](str/MagmaRngOrdGal.md) | :> | [`MAGMA_RNG_ORD_GAL`](sig/MAGMA_RNG_ORD_GAL.md) | `where type gal_data = GaloisFk.t` |  | [lib/compat/magma/fields/magma\_rng\_ord.sml](../../../../lib/compat/magma/fields/magma_rng_ord.sml) |
| [`MagmaRngSlope`](str/MagmaRngSlope.md) | :> | [`MAGMA_RNG_SLOPE`](sig/MAGMA_RNG_SLOPE.md) | `where type ring = SlopeRing.ring and type elt = SlopeRing.elt` |  | [lib/compat/magma/fields/magma\_rng\_loc.sml](../../../../lib/compat/magma/fields/magma_rng_loc.sml) |
| [`MagmaRngVal`](str/MagmaRngVal.md) | :> | [`MAGMA_RNG_VAL`](sig/MAGMA_RNG_VAL.md) | `where type rat_vr = ValRing.rat_vr and type rat_elt = ValRing.rat_elt and type 'k fun_vr = 'k ValRing.fun_vr` |  | [lib/compat/magma/fields/magma\_alg\_ext.sml](../../../../lib/compat/magma/fields/magma_alg_ext.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
