# signature CHEM_SMARTS

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_SMARTS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_smarts\_sig.sml](../../../../lib/chem/chem_smarts_sig.sml) |

## Synopsis

```sml
signature CHEM_SMARTS
structure ChemSmarts :> CHEM_SMARTS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemSmarts`](../str/ChemSmarts.md) | Daylight SMARTS parser, VF2 stereo-aware substructure matcher, molecular graph isomorphism, and state-bounded Maximum Common Substructure. | [lib/chem/chem\_smarts.sml](../../../../lib/chem/chem_smarts.sml) |

Daylight SMARTS substructure patterns, VF2 stereo-aware substructure matching,
molecular graph isomorphism, and state-bounded Maximum Common Substructure.

## Interface

<pre>
signature CHEM_SMARTS =
sig
  type <a href="#type-pattern">pattern</a>
  datatype <a href="#type-mcs_atom_compare">mcs_atom_compare</a> =
      <a href="#con-mcsatomexact">McsAtomExact</a>
    | <a href="#con-mcsatomany">McsAtomAny</a>
    | <a href="#con-mcsatomelements">McsAtomElements</a>
  datatype <a href="#type-mcs_bond_compare">mcs_bond_compare</a> =
      <a href="#con-mcsbondorderexact">McsBondOrderExact</a>
    | <a href="#con-mcsbondany">McsBondAny</a>
    | <a href="#con-mcsbondorderrelaxed">McsBondOrderRelaxed</a>
  type <a href="#type-mcs_options">mcs_options</a> = {
    <a href="#fld-mcs_options.atomcompare">atomCompare</a> : mcs_atom_compare,
    <a href="#fld-mcs_options.bondcompare">bondCompare</a> : mcs_bond_compare,
    <a href="#fld-mcs_options.ringmatchesringonly">ringMatchesRingOnly</a> : bool,
    <a href="#fld-mcs_options.completeringsonly">completeRingsOnly</a> : bool,
    <a href="#fld-mcs_options.limits">limits</a> : ChemLimits.limits
  }
  val <a href="#val-compile">compile</a> : string -&gt; pattern
  val <a href="#val-compilewith">compileWith</a> : ChemLimits.limits -&gt; string -&gt; pattern
  val <a href="#val-tostring">toString</a> : pattern -&gt; string
  val <a href="#val-matches">matches</a> : pattern * ChemMol.t -&gt; ChemMol.atom_id list list
  val <a href="#val-hasmatch">hasMatch</a> : pattern * ChemMol.t -&gt; bool
  val <a href="#val-isisomorphic">isIsomorphic</a> : {<a href="#fld-isisomorphic.includestereo">includeStereo</a> : bool} -&gt; ChemMol.t * ChemMol.t -&gt; bool
  val <a href="#val-findmcs">findMcs</a> : mcs_options -&gt; ChemMol.t list -&gt; {
    <a href="#fld-findmcs.numatoms">numAtoms</a> : int,
    <a href="#fld-findmcs.numbonds">numBonds</a> : int,
    <a href="#fld-findmcs.smarts">smarts</a> : string,
    <a href="#fld-findmcs.canceled">canceled</a> : bool
  }
end
</pre>

### <a name="type-pattern"></a>`pattern`

```sml
type pattern
```

Compiled SMARTS substructure pattern with prebuilt query graph.

### <a name="type-mcs_atom_compare"></a>`mcs_atom_compare`

```sml
datatype mcs_atom_compare =
    McsAtomExact
  | McsAtomAny
  | McsAtomElements
```

Atom compatibility mode for Maximum Common Substructure ([`findMcs`](#val-findmcs)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mcsatomexact"></a>`McsAtomExact` |  | Require matching atomic number, formal charge, isotope, and aromaticity. |
| <a name="con-mcsatomany"></a>`McsAtomAny` |  | Match any pair of atoms regardless of element. |
| <a name="con-mcsatomelements"></a>`McsAtomElements` |  | Require matching atomic number while ignoring aromaticity and charge. |

### <a name="type-mcs_bond_compare"></a>`mcs_bond_compare`

```sml
datatype mcs_bond_compare =
    McsBondOrderExact
  | McsBondAny
  | McsBondOrderRelaxed
```

Bond compatibility mode for Maximum Common Substructure ([`findMcs`](#val-findmcs)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mcsbondorderexact"></a>`McsBondOrderExact` |  | Require exact bond order and aromaticity match. |
| <a name="con-mcsbondany"></a>`McsBondAny` |  | Match any bond pair regardless of order. |
| <a name="con-mcsbondorderrelaxed"></a>`McsBondOrderRelaxed` |  | Allow `Aromatic` bonds to match `Single` or `Double` bonds. |

### <a name="type-mcs_options"></a>`mcs_options`

```sml
type mcs_options = {
  atomCompare : mcs_atom_compare,
  bondCompare : mcs_bond_compare,
  ringMatchesRingOnly : bool,
  completeRingsOnly : bool,
  limits : ChemLimits.limits
}
```

Configuration record controlling [`findMcs`](#val-findmcs) atom/bond matching, ring rules, and state caps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mcs_options.atomcompare"></a>`atomCompare` | `mcs_atom_compare` | Atom equivalence rule. |
| <a name="fld-mcs_options.bondcompare"></a>`bondCompare` | `mcs_bond_compare` | Bond equivalence rule. |
| <a name="fld-mcs_options.ringmatchesringonly"></a>`ringMatchesRingOnly` | `bool` | Restrict ring atoms/bonds to match ring atoms/bonds only. |
| <a name="fld-mcs_options.completeringsonly"></a>`completeRingsOnly` | `bool` | Require matched ring bonds to lie inside closed matched rings. |
| <a name="fld-mcs_options.limits"></a>`limits` | `ChemLimits.limits` | Resource and search-state caps enforcing `maxMcsStates`. |

### <a name="val-compile"></a>`compile`

```sml
val compile : string -> pattern
```

`compile s` compiles a Daylight SMARTS pattern string `s` using [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on syntax errors, invalid elements, or exceeded limits.

**Example** `toString (compile "[#6]~[#8]") = "[#6]~[#8]"`

### <a name="val-compilewith"></a>`compileWith`

```sml
val compileWith : ChemLimits.limits -> string -> pattern
```

`compileWith lim s` compiles a Daylight SMARTS pattern string `s` enforcing limits `lim`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on syntax errors or exceeded `lim` (including `maxRecursiveSmartsDepth`).

**Example** `toString (compileWith ChemLimits.strict "c1ccccc1") = "c1ccccc1"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : pattern -> string
```

`toString pat` returns the SMARTS string representation of `pat`.

**Example** `toString (compile "C=O") = "C=O"`

### <a name="val-matches"></a>`matches`

```sml
val matches : pattern * ChemMol.t -> ChemMol.atom_id list list
```

`matches (pat, mol)` returns all unique-embedding target atom index lists matching `pat` in `mol`.

Auto-sanitizes `Unsanitized` targets and enforces `maxMatchStates`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on limit errors or invalid sanitization of `mol`.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) in length (matches (compile "C-C", ChemMol.Builder.freeze b)) = 1 end`

### <a name="val-hasmatch"></a>`hasMatch`

```sml
val hasMatch : pattern * ChemMol.t -> bool
```

`hasMatch (pat, mol)` is `true` iff `pat` matches at least once in `mol`.

Auto-sanitizes `Unsanitized` targets and enforces `maxMatchStates`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on limit errors or invalid sanitization of `mol`.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) val m = ChemMol.Builder.freeze b in hasMatch (compile "[CX4;H3]", m) andalso not (hasMatch (compile "c1ccccc1", m)) end`

### <a name="val-isisomorphic"></a>`isIsomorphic`

```sml
val isIsomorphic : {includeStereo : bool} -> ChemMol.t * ChemMol.t -> bool
```

`isIsomorphic {includeStereo} (m1, m2)` tests whether `m1` and `m2` are isomorphic molecular graphs.

Auto-sanitizes `Unsanitized` inputs and checks tetrahedral and double-bond stereochemistry when `includeStereo` is `true`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on limit errors or invalid sanitization.

**Example** `isIsomorphic {includeStereo = true} (ChemMol.empty, ChemMol.empty)`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isisomorphic.includestereo"></a>`includeStereo` | `bool` |  |

### <a name="val-findmcs"></a>`findMcs`

```sml
val findMcs : mcs_options -> ChemMol.t list -> {
  numAtoms : int,
  numBonds : int,
  smarts : string,
  canceled : bool
}
```

`findMcs opts mols` finds a maximum common connected subgraph across `mols`.

Uses state-bounded branch-and-bound respecting `maxMcsStates`, setting `canceled` if truncated.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on limit errors or invalid sanitization of any molecule in `mols`.

**Example** `let val b = ChemMol.Builder.new () val c6 = {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []} val _ = (ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addAtom (b, c6); ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Single, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE})) val m = ChemMol.Builder.freeze b in #numAtoms (findMcs {atomCompare = McsAtomElements, bondCompare = McsBondOrderExact, ringMatchesRingOnly = false, completeRingsOnly = false, limits = ChemLimits.defaults} [m, m]) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-findmcs.numatoms"></a>`numAtoms` | `int` |  |
| <a name="fld-findmcs.numbonds"></a>`numBonds` | `int` |  |
| <a name="fld-findmcs.smarts"></a>`smarts` | `string` |  |
| <a name="fld-findmcs.canceled"></a>`canceled` | `bool` |  |

## See also

[`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_PERCEIVE`](../sig/CHEM_PERCEIVE.md), [`CHEM_LIMITS`](../sig/CHEM_LIMITS.md), `GraphIso`, `GraphStruct`

---

<sub>Generated by runedoc from lib/chem/chem\_smarts\_sig.sml; do not edit.</sub>
