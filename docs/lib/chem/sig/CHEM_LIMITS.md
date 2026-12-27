# signature CHEM_LIMITS

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_LIMITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_limits\_sig.sml](../../../../lib/chem/chem_limits_sig.sml) |

## Synopsis

```sml
signature CHEM_LIMITS
structure ChemLimits :> CHEM_LIMITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemLimits`](../str/ChemLimits.md) | Resource-safety bounds for `lib/chem` parsers and solvers. | [lib/chem/chem\_limits.sml](../../../../lib/chem/chem_limits.sml) |

Explicit pre-allocation, parser nesting, ring-perception, and search-state
bounds enforced across `lib/chem` to prevent denial-of-service bombs.

**Equivalents** RDKit `MolFromSmiles` / `SDMolSupplier` guardrails; OpenBabel
`OBConversion` bounded SDF/MOL readers.

## Interface

<pre>
signature CHEM_LIMITS =
sig
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxatoms">maxAtoms</a> : int,
    <a href="#fld-limits.maxbonds">maxBonds</a> : int,
    <a href="#fld-limits.maxrings">maxRings</a> : int,
    <a href="#fld-limits.maxringsize">maxRingSize</a> : int,
    <a href="#fld-limits.maxsmilesbranchdepth">maxSmilesBranchDepth</a> : int,
    <a href="#fld-limits.maxrecursivesmartsdepth">maxRecursiveSmartsDepth</a> : int,
    <a href="#fld-limits.maxmatchstates">maxMatchStates</a> : int,
    <a href="#fld-limits.maxmcsstates">maxMcsStates</a> : int,
    <a href="#fld-limits.maxinputbytes">maxInputBytes</a> : IntInf.int,
    <a href="#fld-limits.maxdecompressedbytes">maxDecompressedBytes</a> : IntInf.int,
    <a href="#fld-limits.maxcifcolumns">maxCifColumns</a> : int,
    <a href="#fld-limits.maxcifrows">maxCifRows</a> : int,
    <a href="#fld-limits.maxcubegridpoints">maxCubeGridPoints</a> : IntInf.int,
    <a href="#fld-limits.maxsymops">maxSymOps</a> : int,
    <a href="#fld-limits.maxconformers">maxConformers</a> : int
  }
  type <a href="#type-t">t</a> = limits
  val <a href="#val-defaults">defaults</a> : limits
  val <a href="#val-default">default</a> : t
  val <a href="#val-strict">strict</a> : limits
  val <a href="#val-unlimited">unlimited</a> : t
  val <a href="#val-validate">validate</a> : limits -&gt; unit
end
</pre>

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxAtoms : int,
  maxBonds : int,
  maxRings : int,
  maxRingSize : int,
  maxSmilesBranchDepth : int,
  maxRecursiveSmartsDepth : int,
  maxMatchStates : int,
  maxMcsStates : int,
  maxInputBytes : IntInf.int,
  maxDecompressedBytes : IntInf.int,
  maxCifColumns : int,
  maxCifRows : int,
  maxCubeGridPoints : IntInf.int,
  maxSymOps : int,
  maxConformers : int
}
```

Resource-safety limits checked before allocating tables or recursing in parsers and solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxatoms"></a>`maxAtoms` | `int` | Maximum atoms per molecule or crystal unit. |
| <a name="fld-limits.maxbonds"></a>`maxBonds` | `int` | Maximum bonds per molecule. |
| <a name="fld-limits.maxrings"></a>`maxRings` | `int` | Maximum rings reported by ring perception. |
| <a name="fld-limits.maxringsize"></a>`maxRingSize` | `int` | Maximum ring size considered for perception. |
| <a name="fld-limits.maxsmilesbranchdepth"></a>`maxSmilesBranchDepth` | `int` | Maximum parenthesis nesting in SMILES/SMARTS. |
| <a name="fld-limits.maxrecursivesmartsdepth"></a>`maxRecursiveSmartsDepth` | `int` | Maximum recursion depth for `$(...)` SMARTS. |
| <a name="fld-limits.maxmatchstates"></a>`maxMatchStates` | `int` | Maximum VF2 search states in substructure matching. |
| <a name="fld-limits.maxmcsstates"></a>`maxMcsStates` | `int` | Maximum search states in MCS discovery. |
| <a name="fld-limits.maxinputbytes"></a>`maxInputBytes` | `IntInf.int` | Maximum raw input byte length. |
| <a name="fld-limits.maxdecompressedbytes"></a>`maxDecompressedBytes` | `IntInf.int` | Maximum decompressed byte length for `.gz`/`.bz2`/`.xz`/`.zst`. |
| <a name="fld-limits.maxcifcolumns"></a>`maxCifColumns` | `int` | Maximum columns in a STAR/CIF `loop_`. |
| <a name="fld-limits.maxcifrows"></a>`maxCifRows` | `int` | Maximum rows in a STAR/CIF `loop_`. |
| <a name="fld-limits.maxcubegridpoints"></a>`maxCubeGridPoints` | `IntInf.int` | Maximum 3D volumetric grid points `nx * ny * nz`. |
| <a name="fld-limits.maxsymops"></a>`maxSymOps` | `int` | Maximum crystallographic space-group symmetry operations. |
| <a name="fld-limits.maxconformers"></a>`maxConformers` | `int` | Maximum conformers generated or stored per molecule. |

### <a name="type-t"></a>`t`

```sml
type t = limits
```

Canonical D12 alias for [`limits`](#type-limits).

### <a name="val-defaults"></a>`defaults`

```sml
val defaults : limits
```

Production defaults for normal small-molecule, macromolecular, and materials workloads.

**Example** `#maxAtoms defaults = 100000 andalso #maxRings defaults = 4096`

### <a name="val-default"></a>`default`

```sml
val default : t
```

Canonical D12 alias for [`defaults`](#val-defaults).

### <a name="val-strict"></a>`strict`

```sml
val strict : limits
```

Tight resource caps suitable for untrusted public inputs and 16 MiB fixed-heap environments.

**Example** `#maxAtoms strict <= #maxAtoms defaults andalso IntInf.<= (#maxInputBytes strict, #maxInputBytes defaults)`

### <a name="val-unlimited"></a>`unlimited`

```sml
val unlimited : t
```

Generous positive resource bounds for trusted large-scale chemistry workloads.

### <a name="val-validate"></a>`validate`

```sml
val validate : limits -> unit
```

`validate lim` checks that every resource cap in `lim` is strictly positive (`> 0`).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if any cap in `lim` is zero or negative.

**Example** `(validate defaults; validate strict; true)`

## See also

[`CHEM_ERROR`](../sig/CHEM_ERROR.md)

---

<sub>Generated by runedoc from lib/chem/chem\_limits\_sig.sml; do not edit.</sub>
