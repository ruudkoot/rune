# signature CHEM_PERCEIVE

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_PERCEIVE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_perceive\_sig.sml](../../../../lib/chem/chem_perceive_sig.sml) |

## Synopsis

```sml
signature CHEM_PERCEIVE
structure ChemPerceive :> CHEM_PERCEIVE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemPerceive`](../str/ChemPerceive.md) | Chemical perception, aromaticity, Blossom Kekulization, IUPAC 2013 CIP stereochemistry, and canonical atom ranking. | [lib/chem/chem\_perceive.sml](../../../../lib/chem/chem_perceive.sml) |

Chemical perception, sanitization, ring detection (SSSR and Vismara relevant
cycles), pluggable aromaticity models, Edmonds' Blossom Kekulization, IUPAC
2013 CIP stereochemistry, and `nauty` canonical atom ranking.

## Interface

<pre>
signature CHEM_PERCEIVE =
sig
  type <a href="#type-sanitize_options">sanitize_options</a> = {
    <a href="#fld-sanitize_options.aromaticity">aromaticity</a> : ChemMol.aromaticity_model,
    <a href="#fld-sanitize_options.assigncip">assignCip</a> : bool,
    <a href="#fld-sanitize_options.kekulizecheck">kekulizeCheck</a> : bool,
    <a href="#fld-sanitize_options.limits">limits</a> : ChemLimits.limits
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : sanitize_options
  val <a href="#val-sanitize">sanitize</a> : sanitize_options -&gt; ChemMol.t -&gt; ChemMol.t
  val <a href="#val-perceiverings">perceiveRings</a> : ChemLimits.limits -&gt; ChemMol.t -&gt; ChemMol.ring_info
  val <a href="#val-setaromaticity">setAromaticity</a> : ChemMol.aromaticity_model -&gt; ChemMol.t -&gt; ChemMol.t
  val <a href="#val-kekulize">kekulize</a> : {<a href="#fld-kekulize.cleararomaticflags">clearAromaticFlags</a> : bool} -&gt; ChemMol.t -&gt; ChemMol.t
  val <a href="#val-assignstereochemistry">assignStereochemistry</a> : ChemMol.t -&gt; ChemMol.t
  val <a href="#val-canonicalranks">canonicalRanks</a> : {<a href="#fld-canonicalranks.breakties">breakTies</a> : bool, <a href="#fld-canonicalranks.includestereo">includeStereo</a> : bool} -&gt; ChemMol.t -&gt; int vector
end
</pre>

### <a name="type-sanitize_options"></a>`sanitize_options`

```sml
type sanitize_options = {
  aromaticity : ChemMol.aromaticity_model,
  assignCip : bool,
  kekulizeCheck : bool,
  limits : ChemLimits.limits
}
```

Configuration record controlling molecular sanitization and perception.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sanitize_options.aromaticity"></a>`aromaticity` | `ChemMol.aromaticity_model` | Aromaticity model applied to ring systems. |
| <a name="fld-sanitize_options.assigncip"></a>`assignCip` | `bool` | Whether to perceive and assign IUPAC 2013 CIP labels. |
| <a name="fld-sanitize_options.kekulizecheck"></a>`kekulizeCheck` | `bool` | Whether to verify Kekulizability of aromatic systems via Blossom matching. |
| <a name="fld-sanitize_options.limits"></a>`limits` | `ChemLimits.limits` | Resource caps enforced during ring and perception passes. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : sanitize_options
```

Default sanitization options (`AromaticityRdkit`, `assignCip = true`, `kekulizeCheck = true`, [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults)).

**Example** `#aromaticity defaultOptions = ChemMol.AromaticityRdkit andalso #assignCip defaultOptions`

### <a name="val-sanitize"></a>`sanitize`

```sml
val sanitize : sanitize_options -> ChemMol.t -> ChemMol.t
```

`sanitize opts mol` perceives rings, aromaticity, Kekulizability, valences, implicit hydrogens, hybridization, conjugation, and optional CIP stereochemistry.

Transitions `sanitizeState` from `Unsanitized` to `Sanitized (#aromaticity opts)`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on valence violations, unkekulizable aromatic systems, or exceeded limits.

**Example** `ChemMol.sanitizeState (sanitize defaultOptions ChemMol.empty) = ChemMol.Sanitized ChemMol.AromaticityRdkit`

### <a name="val-perceiverings"></a>`perceiveRings`

```sml
val perceiveRings : ChemLimits.limits -> ChemMol.t -> ChemMol.ring_info
```

`perceiveRings lim mol` computes SSSR ([`GraphStruct.minimumCycleBasis`](../../graph/sig/GRAPH_STRUCT.md#val-minimumcyclebasis)) and Vismara relevant cycles ([`GraphStruct.relevantCycles`](../../graph/sig/GRAPH_STRUCT.md#val-relevantcycles)).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `LimitExceeded` if atom, bond, or cycle counts exceed `lim`.

**Example** `List.null (#sssr (perceiveRings ChemLimits.defaults ChemMol.empty))`

### <a name="val-setaromaticity"></a>`setAromaticity`

```sml
val setAromaticity : ChemMol.aromaticity_model -> ChemMol.t -> ChemMol.t
```

`setAromaticity model mol` perceives aromatic rings and fused Hueckel systems under `model`.

Populates `ringInfo` if absent and sets `aromatic` flags and `Aromatic` bond orders on qualifying cycles.

### <a name="val-kekulize"></a>`kekulize`

```sml
val kekulize : {clearAromaticFlags : bool} -> ChemMol.t -> ChemMol.t
```

`kekulize {clearAromaticFlags} mol` converts `Aromatic` bonds into alternating `Double` and `Single` bonds via [`GraphMatch.blossomCardinality`](../../graph/sig/GRAPH_MATCH.md#val-blossomcardinality).

When `clearAromaticFlags` is `true`, clears `aromatic` flags on atoms and bonds while preserving `conjugated`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Aromaticity` if no valid Kekule matching exists.

**Example** `ChemMol.atomCount (kekulize {clearAromaticFlags = true} ChemMol.empty) = 0`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-kekulize.cleararomaticflags"></a>`clearAromaticFlags` | `bool` |  |

### <a name="val-assignstereochemistry"></a>`assignStereochemistry`

```sml
val assignStereochemistry : ChemMol.t -> ChemMol.t
```

`assignStereochemistry mol` perceives 2D/3D local parities and assigns full IUPAC 2013 CIP descriptors (`R`, `S`, `r`, `s`, `E`, `Z`).

Evaluates Sequence Rules 1a, 1b, 2, 3, 4a, 4b, 4c, and 5 over a rooted hierarchical digraph with phantom duplicate atoms.

**Example** `ChemMol.atomCount (assignStereochemistry ChemMol.empty) = 0`

### <a name="val-canonicalranks"></a>`canonicalRanks`

```sml
val canonicalRanks : {breakTies : bool, includeStereo : bool} -> ChemMol.t -> int vector
```

`canonicalRanks {breakTies, includeStereo} mol` computes permutation-invariant canonical atom ranks using [`GraphIso.canonicalNauty`](../../graph/sig/GRAPH_ISO.md#val-canonicalnauty).

When `breakTies` is `true`, returns a bijection `0 .. atomCount mol - 1`; when `false`, symmetry-equivalent atoms in the same automorphism orbit share identical ranks.

**Example** `Vector.length (canonicalRanks {breakTies = true, includeStereo = true} ChemMol.empty) = 0`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-canonicalranks.breakties"></a>`breakTies` | `bool` |  |
| <a name="fld-canonicalranks.includestereo"></a>`includeStereo` | `bool` |  |

## See also

[`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_LIMITS`](../sig/CHEM_LIMITS.md), `GraphStruct`, `GraphMatch`, `GraphIso`

---

<sub>Generated by runedoc from lib/chem/chem\_perceive\_sig.sml; do not edit.</sub>
