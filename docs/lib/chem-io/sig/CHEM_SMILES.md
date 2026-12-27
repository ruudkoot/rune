# signature CHEM_SMILES

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_SMILES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/chem/io/chem\_smiles\_sig.sml](../../../../lib/chem/io/chem_smiles_sig.sml) |

## Synopsis

```sml
signature CHEM_SMILES
structure ChemSmiles :> CHEM_SMILES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemSmiles`](../str/ChemSmiles.md) | OpenSMILES, CXSMILES, canonical isomeric SMILES, and SELFIES parsers and writers. | [lib/chem/io/chem\_smiles.sml](../../../../lib/chem/io/chem_smiles.sml) |

OpenSMILES, CXSMILES, canonical isomeric SMILES, and SELFIES line-notation
parsers and writers with pre-allocation resource limits.

## Interface

<pre>
signature CHEM_SMILES =
sig
  val <a href="#val-parse">parse</a> : string -&gt; ChemMol.t
  val <a href="#val-parsewith">parseWith</a> : ChemLimits.limits -&gt; string -&gt; ChemMol.t
  val <a href="#val-parseunsanitized">parseUnsanitized</a> : ChemLimits.limits -&gt; string -&gt; ChemMol.t
  val <a href="#val-parsecxsmiles">parseCxSmiles</a> : string -&gt; ChemMol.t
  val <a href="#val-tosmiles">toSmiles</a> : {<a href="#fld-tosmiles.isomeric">isomeric</a> : bool, <a href="#fld-tosmiles.canonical">canonical</a> : bool, <a href="#fld-tosmiles.kekule">kekule</a> : bool} -&gt; ChemMol.t -&gt; string
  val <a href="#val-tocanonicalsmiles">toCanonicalSmiles</a> : ChemMol.t -&gt; string
  val <a href="#val-tocxsmiles">toCxSmiles</a> : ChemMol.t -&gt; string
  val <a href="#val-toselfies">toSelfies</a> : ChemMol.t -&gt; string
  val <a href="#val-fromselfies">fromSelfies</a> : string -&gt; ChemMol.t
end
</pre>

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> ChemMol.t
```

`parse s` parses an OpenSMILES string `s` using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults) and sanitizes it.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, valence, aromaticity, stereo, or limit errors.

**Example** `ChemMol.atomCount (parse "c1ccccc1") = 6`

### <a name="val-parsewith"></a>`parseWith`

```sml
val parseWith : ChemLimits.limits -> string -> ChemMol.t
```

`parseWith lim s` parses an OpenSMILES string `s` under limits `lim` and sanitizes it.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, valence, aromaticity, stereo, or exceeded `lim`.

**Example** `ChemMol.bondCount (parseWith ChemLimits.strict "CCO") = 2`

### <a name="val-parseunsanitized"></a>`parseUnsanitized`

```sml
val parseUnsanitized : ChemLimits.limits -> string -> ChemMol.t
```

`parseUnsanitized lim s` parses an OpenSMILES string `s` under `lim` without running sanitization.

Useful for SMARTS compilation, chemical standardization, and raw input inspection.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax errors or exceeded `lim`.

**Example** `ChemMol.sanitizeState (parseUnsanitized ChemLimits.defaults "CCO") = ChemMol.Unsanitized`

### <a name="val-parsecxsmiles"></a>`parseCxSmiles`

```sml
val parseCxSmiles : string -> ChemMol.t
```

`parseCxSmiles s` parses an OpenSMILES string with optional `|...|` CXSMILES extensions and sanitizes it.

Supports enhanced stereo groups (`a:`, `o1:`, `&1:`), coordinates `(...)`, radicals `^n`, and atom labels.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, valence, stereo, or limit errors.

**Example** `List.length (ChemMol.stereoGroups (parseCxSmiles "C[C@H](N)O |a:1|")) = 1`

### <a name="val-tosmiles"></a>`toSmiles`

```sml
val toSmiles : {isomeric : bool, canonical : bool, kekule : bool} -> ChemMol.t -> string
```

`toSmiles {isomeric, canonical, kekule} mol` formats `mol` as a SMILES string.

Emits stereo annotations when `isomeric` is `true`, canonical atom order when `canonical` is `true`, and localized double bonds when `kekule` is `true`.

**Example** `toSmiles {isomeric = false, canonical = true, kekule = false} (parse "OCC") = "CCO"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tosmiles.isomeric"></a>`isomeric` | `bool` |  |
| <a name="fld-tosmiles.canonical"></a>`canonical` | `bool` |  |
| <a name="fld-tosmiles.kekule"></a>`kekule` | `bool` |  |

### <a name="val-tocanonicalsmiles"></a>`toCanonicalSmiles`

```sml
val toCanonicalSmiles : ChemMol.t -> string
```

`toCanonicalSmiles mol` emits the canonical isomeric SMILES string of `mol`.

**Example** `toCanonicalSmiles (parse "C(O)C") = toCanonicalSmiles (parse "CCO")`

### <a name="val-tocxsmiles"></a>`toCxSmiles`

```sml
val toCxSmiles : ChemMol.t -> string
```

`toCxSmiles mol` emits canonical isomeric SMILES followed by `|...|` CXSMILES stereo groups when non-empty.

**Example** `toCxSmiles (parse "CCO") = "CCO"`

### <a name="val-toselfies"></a>`toSelfies`

```sml
val toSelfies : ChemMol.t -> string
```

`toSelfies mol` encodes `mol` as a SELFIES string.

**Example** `String.size (toSelfies (parse "CCO")) > 0`

### <a name="val-fromselfies"></a>`fromSelfies`

```sml
val fromSelfies : string -> ChemMol.t
```

`fromSelfies s` decodes a SELFIES string `s` into a sanitized [`ChemMol.t`](../../chem/sig/CHEM_MOL.md#type-t) enforcing valence rules.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed SELFIES tokens or exceeded limits.

**Example** `ChemMol.atomCount (fromSelfies "[C][C][O]") = 3`

## See also

`CHEM_MOL`, `CHEM_PERCEIVE`, `CHEM_LIMITS`, [`CHEM_INCHI`](../sig/CHEM_INCHI.md)

---

<sub>Generated by runedoc from lib/chem/io/chem\_smiles\_sig.sml; do not edit.</sub>
