# Structures and what they implement

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](README.md)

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
| [`MagmaAlgSym`](str/MagmaAlgSym.md) | :> | [`MAGMA_ALG_SYM`](sig/MAGMA_ALG_SYM.md) | `where type 'a symfn = 'a SymFn.t` |  | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |
| [`MagmaCodeAdd`](str/MagmaCodeAdd.md) | :> | [`MAGMA_CODE_ADD`](sig/MAGMA_CODE_ADD.md) | `where type code = AddCode.t` |  | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../lib/compat/magma/discrete/magma_code_lp.sml) |
| [`MagmaCodeAlG`](str/MagmaCodeAlG.md) | :> | [`MAGMA_CODE_ALG`](sig/MAGMA_CODE_ALG.md) | `where type code = AgCode.t` |  | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../lib/compat/magma/discrete/magma_code_lp.sml) |
| [`MagmaCodeFld`](str/MagmaCodeFld.md) | :> | [`MAGMA_CODE_FLD`](sig/MAGMA_CODE_FLD.md) | `where type code = LinCode.t` |  | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../lib/compat/magma/discrete/magma_code_lp.sml) |
| [`MagmaCodeLDPC`](str/MagmaCodeLDPC.md) | :> | [`MAGMA_CODE_LDPC`](sig/MAGMA_CODE_LDPC.md) | `where type code = LdpcCode.t` |  | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../lib/compat/magma/discrete/magma_code_lp.sml) |
| [`MagmaCodeRng`](str/MagmaCodeRng.md) | :> | [`MAGMA_CODE_RNG`](sig/MAGMA_CODE_RNG.md) | `where type code = RingCode.t` |  | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../lib/compat/magma/discrete/magma_code_lp.sml) |
| [`MagmaCodeZ4`](str/MagmaCodeZ4.md) | :> | [`MAGMA_CODE_Z4`](sig/MAGMA_CODE_Z4.md) | `where type code = Z4Code.t` |  | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../lib/compat/magma/discrete/magma_code_lp.sml) |
| [`MagmaDesign`](str/MagmaDesign.md) | :> | [`MAGMA_DESIGN`](sig/MAGMA_DESIGN.md) | `where type design = Design.t` |  | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |
| [`MagmaEnumComb`](str/MagmaEnumComb.md) | :> | [`MAGMA_ENUM_COMB`](sig/MAGMA_ENUM_COMB.md) |  |  | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |
| [`MagmaFldForms`](str/MagmaFldForms.md) | :> | [`MAGMA_FLD_FORMS`](sig/MAGMA_FLD_FORMS.md) | `where type 'a space = 'a PolarSpace.t` |  | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../lib/compat/magma/discrete/magma_space_mod.sml) |
| [`MagmaGLat`](str/MagmaGLat.md) | :> | [`MAGMA_GLAT`](sig/MAGMA_GLAT.md) | `where type glat = GLattice.t` |  | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |
| [`MagmaGraph`](str/MagmaGraph.md) | :> | [`MAGMA_GRAPH`](sig/MAGMA_GRAPH.md) | `where type graph = AlgGraph.t` |  | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |
| [`MagmaHadamard`](str/MagmaHadamard.md) | :> | [`MAGMA_HADAMARD`](sig/MAGMA_HADAMARD.md) | `where type hadamard = Hadamard.t` |  | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |
| [`MagmaLP`](str/MagmaLP.md) | :> | [`MAGMA_LP`](sig/MAGMA_LP.md) | `where type lp = LpBridge.lp` |  | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../lib/compat/magma/discrete/magma_code_lp.sml) |
| [`MagmaLat`](str/MagmaLat.md) | :> | [`MAGMA_LAT`](sig/MAGMA_LAT.md) | `where type lat = LatticeExt.t and type isom_data = Lattice.isom_data` |  | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |
| [`MagmaLatNF`](str/MagmaLatNF.md) | :> | [`MAGMA_LAT_NF`](sig/MAGMA_LAT_NF.md) | `where type lat = NfLattice.t` |  | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |
| [`MagmaMat`](str/MagmaMat.md) | :> | [`MAGMA_MAT`](sig/MAGMA_MAT.md) | `where type int_mat = IntMat.t and type rat_mat = RatMat.t and type real_mat = BallLinAlg.real_mat and type complex_mat = BallLinAlg.complex_mat` |  | [lib/compat/magma/discrete/magma\_ring\_mat.sml](../../../../lib/compat/magma/discrete/magma_ring_mat.sml) |
| [`MagmaModCpx`](str/MagmaModCpx.md) | :> | [`MAGMA_MOD_CPX`](sig/MAGMA_MOD_CPX.md) | `where type z_complex = ChainComplex.z_complex and type 'a field_complex = 'a ChainComplex.field_complex and type z_chain_map = ChainComplex.z_chain_map and type 'a field_chain_map = 'a ChainComplex.field_chain_map` |  | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../lib/compat/magma/discrete/magma_space_mod.sml) |
| [`MagmaModRng`](str/MagmaModRng.md) | :> | [`MAGMA_MOD_RNG`](sig/MAGMA_MOD_RNG.md) | `where type 'a module = 'a ModRng.t and type 'a mod_hom = 'a ModRng.mod_hom and type 'a ring_mod = 'a ModRng.ring_mod` |  | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../lib/compat/magma/discrete/magma_space_mod.sml) |
| [`MagmaModTupFld`](str/MagmaModTupFld.md) | :> | [`MAGMA_MOD_TUP_FLD`](sig/MAGMA_MOD_TUP_FLD.md) | `where type 'a space = 'a VecSpace.t` |  | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../lib/compat/magma/discrete/magma_space_mod.sml) |
| [`MagmaMultiGraph`](str/MagmaMultiGraph.md) | :> | [`MAGMA_MULTI_GRAPH`](sig/MAGMA_MULTI_GRAPH.md) | `where type multi = AlgGraph.multi` |  | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |
| [`MagmaNetwork`](str/MagmaNetwork.md) | :> | [`MAGMA_NETWORK`](sig/MAGMA_NETWORK.md) | `where type network = AlgNetwork.t` |  | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |
| [`MagmaPseudoRandom`](str/MagmaPseudoRandom.md) | :> | [`MAGMA_PSEUDO_RANDOM`](sig/MAGMA_PSEUDO_RANDOM.md) | `where type lfsr = Lfsr.t` |  | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../lib/compat/magma/discrete/magma_code_lp.sml) |
| [`MagmaQECC`](str/MagmaQECC.md) | :> | [`MAGMA_QECC`](sig/MAGMA_QECC.md) | `where type code = QuantumCode.t` |  | [lib/compat/magma/discrete/magma\_code\_lp.sml](../../../../lib/compat/magma/discrete/magma_code_lp.sml) |
| [`MagmaQuadBin`](str/MagmaQuadBin.md) | :> | [`MAGMA_QUAD_BIN`](sig/MAGMA_QUAD_BIN.md) | `where type form = Qfb.t` |  | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |
| [`MagmaQuadForm`](str/MagmaQuadForm.md) | :> | [`MAGMA_QUAD_FORM`](sig/MAGMA_QUAD_FORM.md) |  |  | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |
| [`MagmaRing`](str/MagmaRing.md) | :> | [`MAGMA_RING`](sig/MAGMA_RING.md) | `where type ff = FiniteField.field and type ff_elt = FiniteField.elt and type ff_morphism = FiniteField.morphism and type zn_ring = Zn.ring and type zn_elt = Zn.elem` |  | [lib/compat/magma/discrete/magma\_ring\_mat.sml](../../../../lib/compat/magma/discrete/magma_ring_mat.sml) |
| [`MagmaSMat`](str/MagmaSMat.md) | :> | [`MAGMA_SMAT`](sig/MAGMA_SMAT.md) | `where type 'a smat = 'a SparseExactCore.csr` |  | [lib/compat/magma/discrete/magma\_ring\_mat.sml](../../../../lib/compat/magma/discrete/magma_ring_mat.sml) |
| [`MagmaTableau`](str/MagmaTableau.md) | :> | [`MAGMA_TABLEAU`](sig/MAGMA_TABLEAU.md) | `where type tableau = Tableau.t` |  | [lib/compat/magma/discrete/magma\_comb\_graph.sml](../../../../lib/compat/magma/discrete/magma_comb_graph.sml) |
| [`MagmaTenSpc`](str/MagmaTenSpc.md) | :> | [`MAGMA_TEN_SPC`](sig/MAGMA_TEN_SPC.md) | `where type 'a tensor = 'a Multilinear.tensor` |  | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

---

<sub>Generated by runedoc; do not edit.</sub>
