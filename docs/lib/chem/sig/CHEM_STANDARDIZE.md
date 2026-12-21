# signature CHEM_STANDARDIZE

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_STANDARDIZE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_standardize\_sig.sml](../../../../lib/chem/chem_standardize_sig.sml) |

## Synopsis

```sml
signature CHEM_STANDARDIZE
structure ChemStandardize :> CHEM_STANDARDIZE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemStandardize`](../str/ChemStandardize.md) | Molecular standardization, salt stripping, uncharging, functional-group normalization, metal disconnection, tautomer enumeration and canonicalization, Bemis-Murcko scaffolds, and BRICS/RECAP fragmentation. | [lib/chem/chem\_standardize.sml](../../../../lib/chem/chem_standardize.sml) |

Molecular standardization, salt stripping, uncharging, functional-group
normalization, metal disconnection, tautomer enumeration and canonicalization,
Bemis-Murcko scaffolds, and BRICS/RECAP fragmentation.

## Interface

<pre>
signature CHEM_STANDARDIZE =
sig
  val <a href="#val-largestfragment">largestFragment</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-stripsalts">stripSalts</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-uncharge">uncharge</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-normalize">normalize</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-reionize">reionize</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-disconnectmetals">disconnectMetals</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-standardize">standardize</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-enumeratetautomers">enumerateTautomers</a> : {<a href="#fld-enumeratetautomers.maxtautomers">maxTautomers</a> : int} -&gt; ChemMol.t -&gt; ChemMol.t list
  val <a href="#val-canonicaltautomer">canonicalTautomer</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-murckoscaffold">murckoScaffold</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-murckogeneric">murckoGeneric</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-bricsdecompose">bricsDecompose</a> : ChemMol.t -&gt; string list
  val <a href="#val-recapdecompose">recapDecompose</a> : ChemMol.t -&gt; string list
end
</pre>

### <a name="val-largestfragment"></a>`largestFragment`

```sml
val largestFragment : ChemMol.t -> ChemMol.t
```

`largestFragment mol` returns the connected component of `mol` with the most heavy atoms.

Ties are broken by total atom count, bond count, and canonical SMILES order. Returns [`ChemMol.empty`](../sig/CHEM_MOL.md#val-empty) when `mol` is empty.

**Example** `ChemSmiles.toCanonicalSmiles (largestFragment (ChemSmiles.parse "CCO.O")) = "CCO"`

### <a name="val-stripsalts"></a>`stripSalts`

```sml
val stripSalts : ChemMol.t -> ChemMol.t
```

`stripSalts mol` removes common inorganic counterions, salts, and solvent fragments from `mol`.

Falls back to the largest organic fragment (or largest fragment overall) if all fragments match the built-in salt/solvent filter.

**Example** `ChemSmiles.toCanonicalSmiles (stripSalts (ChemSmiles.parse "c1ccccc1.[Na+].[Cl-]")) = "c1ccccc1"`

### <a name="val-uncharge"></a>`uncharge`

```sml
val uncharge : ChemMol.t -> ChemMol.t
```

`uncharge mol` neutralizes protonatable or deprotonatable formal charges on `mol`.

Preserves quaternary ammonium ions, zwitterionic nitro/sulfoxide/N-oxide/azide groups, and overall-neutral betaine counter-charges.

**Example** `ChemSmiles.toCanonicalSmiles (uncharge (ChemSmiles.parse "CC(=O)[O-]")) = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "CC(=O)O")`

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : ChemMol.t -> ChemMol.t
```

`normalize mol` converts non-standard functional-group representations to canonical valence/charge forms.

Normalizes pentavalent nitro (`N(=O)=O` \-\> `[N+](=O)[O-]`), N-oxides, azides, diazo groups, sulfoxides, sulfones, phosphates, and hypervalent halogen oxyacids.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if post-normalization sanitization fails.

**Example** `ChemSmiles.toCanonicalSmiles (normalize (ChemSmiles.parseUnsanitized ChemLimits.defaults "CN(=O)=O")) = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "C[N+](=O)[O-]")`

### <a name="val-reionize"></a>`reionize`

```sml
val reionize : ChemMol.t -> ChemMol.t
```

`reionize mol` transfers protons so negative charges reside on the strongest acidic sites.

Ranks acid families (sulfonic \> phosphoric \> sulfinic \> carboxylic \> tetrazole \> sulfonamide \> thiol \> phenol \> alcohol \> amine) while conserving net formal charge.

**Example** `ChemSmiles.toCanonicalSmiles (reionize (ChemSmiles.parse "O=C(O)c1ccc([O-])cc1")) = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=C([O-])c1ccc(O)cc1")`

### <a name="val-disconnectmetals"></a>`disconnectMetals`

```sml
val disconnectMetals : ChemMol.t -> ChemMol.t
```

`disconnectMetals mol` breaks covalent metal-ligand bonds with formal-charge adjustment.

Transfers bonding electrons to non-metal ligands (`M` gains `+order`, ligand gains `-order`), leaving dative and metal-metal bonds intact without raising valence errors.

**Example** `ChemSmiles.toCanonicalSmiles (disconnectMetals (ChemSmiles.parseUnsanitized ChemLimits.defaults "[Na]OC(=O)C")) = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "CC(=O)[O-].[Na+]")`

### <a name="val-standardize"></a>`standardize`

```sml
val standardize : ChemMol.t -> ChemMol.t
```

`standardize mol` runs [`disconnectMetals`](#val-disconnectmetals), [`normalize`](#val-normalize), [`reionize`](#val-reionize), [`stripSalts`](#val-stripsalts), [`uncharge`](#val-uncharge), and [`ChemPerceive.sanitize`](../sig/CHEM_PERCEIVE.md#val-sanitize).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if final sanitization fails.

**Example** `ChemSmiles.toCanonicalSmiles (standardize (ChemSmiles.parseUnsanitized ChemLimits.defaults "[Na]OC(=O)c1ccc(N(=O)=O)cc1.O")) = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=C(O)c1ccc([N+](=O)[O-])cc1")`

### <a name="val-enumeratetautomers"></a>`enumerateTautomers`

```sml
val enumerateTautomers : {maxTautomers : int} -> ChemMol.t -> ChemMol.t list
```

`enumerateTautomers {maxTautomers} mol` enumerates prototropic tautomers of `mol` up to `maxTautomers`.

Covers 1,3/1,5/1,7/1,9 keto-enol, imine-enamine, lactam-lactim, and pyrazole/imidazole/triazole/purine annular shifts, deduplicated by canonical SMILES.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `maxTautomers < 1`, or on invalid sanitization.

**Example** `length (enumerateTautomers {maxTautomers = 16} (ChemSmiles.parse "CC(=O)C")) >= 2`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-enumeratetautomers.maxtautomers"></a>`maxTautomers` | `int` |  |

### <a name="val-canonicaltautomer"></a>`canonicalTautomer`

```sml
val canonicalTautomer : ChemMol.t -> ChemMol.t
```

`canonicalTautomer mol` returns the highest-scoring canonical tautomer of `mol`.

Scores enumerated tautomers by aromatic ring count, carbonyl/thiocarbonyl/oxime/amide preferences, and canonical SMILES tie-breaking.

**Example** `ChemSmiles.toCanonicalSmiles (canonicalTautomer (ChemSmiles.parse "Oc1ccccn1")) = ChemSmiles.toCanonicalSmiles (ChemSmiles.parse "O=c1cccc[nH]1")`

### <a name="val-murckoscaffold"></a>`murckoScaffold`

```sml
val murckoScaffold : ChemMol.t -> ChemMol.t
```

`murckoScaffold mol` extracts the Bemis-Murcko ring-linker scaffold of `mol`.

Iteratively prunes terminal degree-1 acyclic side chains while preserving exocyclic `=O`, `=S`, and `=N` groups attached directly to rings or linkers.

**Example** `ChemSmiles.toCanonicalSmiles (murckoScaffold (ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O")) = "c1ccccc1"`

### <a name="val-murckogeneric"></a>`murckoGeneric`

```sml
val murckoGeneric : ChemMol.t -> ChemMol.t
```

`murckoGeneric mol` converts all atoms of `murckoScaffold mol` to `C` and all bonds to `Single`.

**Example** `ChemSmiles.toCanonicalSmiles (murckoGeneric (ChemSmiles.parse "Cc1cccnc1")) = "C1CCCCC1"`

### <a name="val-bricsdecompose"></a>`bricsDecompose`

```sml
val bricsDecompose : ChemMol.t -> string list
```

`bricsDecompose mol` fragments `mol` using Degen et al. (2008) 16 BRICS bond-cleavage rules.

Returns sorted unique canonical SMILES fragments with `[n*]` attachment dummy atoms.

**Example** `bricsDecompose (ChemSmiles.parse "CC(=O)OCC") = ["[1*]C(C)=O", "[3*]O[3*]", "[4*]CC"]`

### <a name="val-recapdecompose"></a>`recapDecompose`

```sml
val recapDecompose : ChemMol.t -> string list
```

`recapDecompose mol` fragments `mol` using Lewell et al. (1998) 11 RECAP bond-cleavage rules.

Returns sorted unique canonical SMILES fragments with `*` attachment dummy atoms.

**Example** `recapDecompose (ChemSmiles.parse "CC(=O)OCC") = ["*C(C)=O", "*CC", "*O*"]`

## See also

[`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_PERCEIVE`](../sig/CHEM_PERCEIVE.md), [`CHEM_SMILES`](../sig/CHEM_SMILES.md), [`CHEM_SMARTS`](../sig/CHEM_SMARTS.md)

---

<sub>Generated by runedoc from lib/chem/chem\_standardize\_sig.sml; do not edit.</sub>
