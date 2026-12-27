# signature CHEM_STANDARDIZE

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_STANDARDIZE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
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
  val <a href="#val-bricsfragments">bricsFragments</a> : ChemMol.t -&gt; ChemMol.t list
  val <a href="#val-recapfragments">recapFragments</a> : ChemMol.t -&gt; ChemMol.t list
  val <a href="#val-bricsdecomposewith">bricsDecomposeWith</a> : (ChemMol.t -&gt; string) -&gt; ChemMol.t -&gt; string list
  val <a href="#val-recapdecomposewith">recapDecomposeWith</a> : (ChemMol.t -&gt; string) -&gt; ChemMol.t -&gt; string list
end
</pre>

### <a name="val-largestfragment"></a>`largestFragment`

```sml
val largestFragment : ChemMol.t -> ChemMol.t
```

`largestFragment mol` returns the connected component of `mol` with the most heavy atoms.

Ties are broken by total atom count, bond count, and canonical graph key order. Returns [`ChemMol.empty`](../sig/CHEM_MOL.md#val-empty) when `mol` is empty.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val o8 = {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) val _ = ChemMol.Builder.addAtom (b, o8) in ChemMol.atomCount (largestFragment (ChemMol.Builder.freeze b)) = 2 end`

### <a name="val-stripsalts"></a>`stripSalts`

```sml
val stripSalts : ChemMol.t -> ChemMol.t
```

`stripSalts mol` removes common inorganic counterions, salts, and solvent fragments from `mol`.

Falls back to the largest organic fragment (or largest fragment overall) if all fragments match the built-in salt/solvent filter.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val na = {atomicNum = 11, formalCharge = 1, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, c6) val i1 = ChemMol.Builder.addAtom (b, c6) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) val _ = ChemMol.Builder.addAtom (b, na) in ChemMol.atomCount (stripSalts (ChemMol.Builder.freeze b)) = 2 end`

### <a name="val-uncharge"></a>`uncharge`

```sml
val uncharge : ChemMol.t -> ChemMol.t
```

`uncharge mol` neutralizes protonatable or deprotonatable formal charges on `mol`.

Preserves quaternary ammonium ions, zwitterionic nitro/sulfoxide/N-oxide/azide groups, and overall-neutral betaine counter-charges.

**Example** `let val b = ChemMol.Builder.new () val oNeg = {atomicNum = 8, formalCharge = ~1, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = ChemMol.Builder.addAtom (b, oNeg) in #formalCharge (ChemMol.atom (uncharge (ChemMol.Builder.freeze b), 0)) = 0 end`

### <a name="val-normalize"></a>`normalize`

```sml
val normalize : ChemMol.t -> ChemMol.t
```

`normalize mol` converts non-standard functional-group representations to canonical valence/charge forms.

Normalizes pentavalent nitro (`N(=O)=O` \-\> `[N+](=O)[O-]`), N-oxides, azides, diazo groups, sulfoxides, sulfones, phosphates, and hypervalent halogen oxyacids.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if post-normalization sanitization fails.

**Example** `ChemMol.atomCount (normalize ChemMol.empty) = 0`

### <a name="val-reionize"></a>`reionize`

```sml
val reionize : ChemMol.t -> ChemMol.t
```

`reionize mol` transfers protons so negative charges reside on the strongest acidic sites.

Ranks acid families (sulfonic \> phosphoric \> sulfinic \> carboxylic \> tetrazole \> sulfonamide \> thiol \> phenol \> alcohol \> amine) while conserving net formal charge.

**Example** `ChemMol.atomCount (reionize ChemMol.empty) = 0`

### <a name="val-disconnectmetals"></a>`disconnectMetals`

```sml
val disconnectMetals : ChemMol.t -> ChemMol.t
```

`disconnectMetals mol` breaks covalent metal-ligand bonds with formal-charge adjustment.

Transfers bonding electrons to non-metal ligands (`M` gains `+order`, ligand gains `-order`), leaving dative and metal-metal bonds intact without raising valence errors.

**Example** `let val b = ChemMol.Builder.new () val na = {atomicNum = 11, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val cl = {atomicNum = 17, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val i0 = ChemMol.Builder.addAtom (b, na) val i1 = ChemMol.Builder.addAtom (b, cl) val _ = ChemMol.Builder.addBond (b, {src = i0, dst = i1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) in ChemMol.bondCount (disconnectMetals (ChemMol.Builder.freeze b)) = 0 end`

### <a name="val-standardize"></a>`standardize`

```sml
val standardize : ChemMol.t -> ChemMol.t
```

`standardize mol` runs [`disconnectMetals`](#val-disconnectmetals), [`normalize`](#val-normalize), [`reionize`](#val-reionize), [`stripSalts`](#val-stripsalts), [`uncharge`](#val-uncharge), and [`ChemPerceive.sanitize`](../sig/CHEM_PERCEIVE.md#val-sanitize).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) if final sanitization fails.

**Example** `ChemMol.atomCount (standardize ChemMol.empty) = 0`

### <a name="val-enumeratetautomers"></a>`enumerateTautomers`

```sml
val enumerateTautomers : {maxTautomers : int} -> ChemMol.t -> ChemMol.t list
```

`enumerateTautomers {maxTautomers} mol` enumerates prototropic tautomers of `mol` up to `maxTautomers`.

Covers 1,3/1,5/1,7/1,9 keto-enol, imine-enamine, lactam-lactim, and pyrazole/imidazole/triazole/purine annular shifts, deduplicated by canonical graph key.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if `maxTautomers < 1`, or on invalid sanitization.

**Example** `length (enumerateTautomers {maxTautomers = 16} ChemMol.empty) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-enumeratetautomers.maxtautomers"></a>`maxTautomers` | `int` |  |

### <a name="val-canonicaltautomer"></a>`canonicalTautomer`

```sml
val canonicalTautomer : ChemMol.t -> ChemMol.t
```

`canonicalTautomer mol` returns the highest-scoring canonical tautomer of `mol`.

Scores enumerated tautomers by aromatic ring count, carbonyl/thiocarbonyl/oxime/amide preferences, and canonical graph tie-breaking.

**Example** `ChemMol.atomCount (canonicalTautomer ChemMol.empty) = 0`

### <a name="val-murckoscaffold"></a>`murckoScaffold`

```sml
val murckoScaffold : ChemMol.t -> ChemMol.t
```

`murckoScaffold mol` extracts the Bemis-Murcko ring-linker scaffold of `mol`.

Iteratively prunes terminal degree-1 acyclic side chains while preserving exocyclic `=O`, `=S`, and `=N` groups attached directly to rings or linkers.

**Example** `ChemMol.atomCount (murckoScaffold ChemMol.empty) = 0`

### <a name="val-murckogeneric"></a>`murckoGeneric`

```sml
val murckoGeneric : ChemMol.t -> ChemMol.t
```

`murckoGeneric mol` converts all atoms of `murckoScaffold mol` to `C` and all bonds to `Single`.

**Example** `ChemMol.atomCount (murckoGeneric ChemMol.empty) = 0`

### <a name="val-bricsfragments"></a>`bricsFragments`

```sml
val bricsFragments : ChemMol.t -> ChemMol.t list
```

`bricsFragments mol` fragments `mol` using Degen et al. (2008) 16 BRICS bond-cleavage rules.

Returns sanitized fragment molecules containing `[n*]` attachment dummy atoms (encoded as dummy atom `atomicNum = 0` with `isotope = SOME n`).

**Example** `List.null (bricsFragments ChemMol.empty)`

### <a name="val-recapfragments"></a>`recapFragments`

```sml
val recapFragments : ChemMol.t -> ChemMol.t list
```

`recapFragments mol` fragments `mol` using Lewell et al. (1998) 11 RECAP bond-cleavage rules.

Returns sanitized fragment molecules containing `*` attachment dummy atoms (`atomicNum = 0`).

**Example** `List.null (recapFragments ChemMol.empty)`

### <a name="val-bricsdecomposewith"></a>`bricsDecomposeWith`

```sml
val bricsDecomposeWith : (ChemMol.t -> string) -> ChemMol.t -> string list
```

`bricsDecomposeWith fmt mol` fragments `mol` via BRICS rules and formats, deduplicates, and sorts fragments using `fmt`.

**Example** `List.null (bricsDecomposeWith (fn _ => "") ChemMol.empty)`

### <a name="val-recapdecomposewith"></a>`recapDecomposeWith`

```sml
val recapDecomposeWith : (ChemMol.t -> string) -> ChemMol.t -> string list
```

`recapDecomposeWith fmt mol` fragments `mol` via RECAP rules and formats, deduplicates, and sorts fragments using `fmt`.

**Example** `List.null (recapDecomposeWith (fn _ => "") ChemMol.empty)`

## See also

[`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_PERCEIVE`](../sig/CHEM_PERCEIVE.md), [`CHEM_SMARTS`](../sig/CHEM_SMARTS.md)

---

<sub>Generated by runedoc from lib/chem/chem\_standardize\_sig.sml; do not edit.</sub>
