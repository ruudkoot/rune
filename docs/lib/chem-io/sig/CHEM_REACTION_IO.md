# signature CHEM_REACTION_IO

[Chemistry File I/O, Line Notations, and REPL Printers](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_REACTION_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/chem/io/chem\_reaction\_io\_sig.sml](../../../../lib/chem/io/chem_reaction_io_sig.sml) |

## Synopsis

```sml
signature CHEM_REACTION_IO
structure ChemReactionIo :> CHEM_REACTION_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemReactionIo`](../str/ChemReactionIo.md) | Chemical reaction I/O codecs: Reaction SMILES/SMIRKS and MDL RXN V2000/V3000 and RDfile parsers and writers. | [lib/chem/io/chem\_reaction\_io.sml](../../../../lib/chem/io/chem_reaction_io.sml) |

Chemical reaction I/O codecs: Reaction SMILES/SMIRKS and MDL RXN V2000/V3000
and RDfile parsers and writers.

## Contents

[Reaction SMILES and SMIRKS](#reaction-smiles-and-smirks) &middot;
[MDL RXN V2000, RXN V3000, and RDfile](#mdl-rxn-v2000-rxn-v3000-and-rdfile)

## Interface

<pre>
signature CHEM_REACTION_IO =
sig
  val <a href="#val-parsesmirks">parseSmirks</a> : string -&gt; ChemReaction.reaction
  val <a href="#val-parsesmirkswith">parseSmirksWith</a> : ChemLimits.limits -&gt; string -&gt; ChemReaction.reaction
  val <a href="#val-tosmirks">toSmirks</a> : ChemReaction.reaction -&gt; string
  val <a href="#val-parserxn">parseRxn</a> : string -&gt; ChemReaction.reaction
  val <a href="#val-parserxnwith">parseRxnWith</a> : ChemLimits.limits -&gt; string -&gt; ChemReaction.reaction
  val <a href="#val-torxnv2000">toRxnV2000</a> : ChemReaction.reaction -&gt; string
  val <a href="#val-torxnv3000">toRxnV3000</a> : ChemReaction.reaction -&gt; string
  val <a href="#val-parserdfile">parseRdfile</a> : string -&gt; ChemReaction.reaction list
  val <a href="#val-parserdfilewith">parseRdfileWith</a> : ChemLimits.limits -&gt; string -&gt; ChemReaction.reaction list
  val <a href="#val-tordfile">toRdfile</a> : ChemReaction.reaction list -&gt; string
end
</pre>

## Reaction SMILES and SMIRKS

### <a name="val-parsesmirks"></a>`parseSmirks`

```sml
val parseSmirks : string -> ChemReaction.reaction
```

`parseSmirks s` parses a Reaction SMILES or SMIRKS string `reactants > agents > products` using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

Supports `.`\-separated components, atom maps `[:n]`, SMARTS primitives, and optional `|...|` CXSMILES suffixes.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, reaction-arrow, or limit errors.

**Example** `List.length (ChemReaction.reactants (parseSmirks "[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]")) = 2`

### <a name="val-parsesmirkswith"></a>`parseSmirksWith`

```sml
val parseSmirksWith : ChemLimits.limits -> string -> ChemReaction.reaction
```

`parseSmirksWith lim s` parses a Reaction SMILES or SMIRKS string enforcing resource limits `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on syntax, reaction-arrow, or exceeded `lim`.

**Example** `List.length (ChemReaction.products (parseSmirksWith ChemLimits.strict "C.O>>CO")) = 1`

### <a name="val-tosmirks"></a>`toSmirks`

```sml
val toSmirks : ChemReaction.reaction -> string
```

`toSmirks rxn` formats `rxn` as a Reaction SMILES/SMIRKS string `reactants>agents>products`.

**Example** `String.isSubstring ">>" (toSmirks (parseSmirks "C.O>>CO"))`

## MDL RXN V2000, RXN V3000, and RDfile

### <a name="val-parserxn"></a>`parseRxn`

```sml
val parseRxn : string -> ChemReaction.reaction
```

`parseRxn s` parses an MDL RXN V2000 or V3000 reaction block using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed headers, counts, CTAB blocks, or exceeded limits.

**Example** `List.length (ChemReaction.reactants (parseRxn (toRxnV2000 (parseSmirks "CC.O>>CCO")))) = 2`

### <a name="val-parserxnwith"></a>`parseRxnWith`

```sml
val parseRxnWith : ChemLimits.limits -> string -> ChemReaction.reaction
```

`parseRxnWith lim s` parses an MDL RXN V2000 or V3000 reaction block enforcing limits `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed records or exceeded `lim`.

**Example** `List.length (ChemReaction.products (parseRxnWith ChemLimits.strict (toRxnV3000 (parseSmirks "C>O>CO")))) = 1`

### <a name="val-torxnv2000"></a>`toRxnV2000`

```sml
val toRxnV2000 : ChemReaction.reaction -> string
```

`toRxnV2000 rxn` formats `rxn` as an MDL RXN V2000 string delegating molecules to [`ChemMolFile.toMolV2000`](../sig/CHEM_MOLFILE.md#val-tomolv2000).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) with `Format` if any molecule exceeds 999 atoms or 999 bonds.

**Example** `String.isPrefix "$RXN\n" (toRxnV2000 (parseSmirks "C>>C"))`

### <a name="val-torxnv3000"></a>`toRxnV3000`

```sml
val toRxnV3000 : ChemReaction.reaction -> string
```

`toRxnV3000 rxn` formats `rxn` as an MDL RXN V3000 string delegating CTABs to [`ChemMolFile.toMolV3000`](../sig/CHEM_MOLFILE.md#val-tomolv3000).

**Example** `String.isPrefix "$RXN V3000\n" (toRxnV3000 (parseSmirks "C>>C"))`

### <a name="val-parserdfile"></a>`parseRdfile`

```sml
val parseRdfile : string -> ChemReaction.reaction list
```

`parseRdfile s` parses all reactions and `$DTYPE`/`$DATUM` properties from an MDL RDfile using [`ChemLimits.defaults`](../../chem/sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed RDfile headers, reaction blocks, or exceeded limits.

**Example** `List.length (parseRdfile (toRdfile [parseSmirks "C.O>>CO"])) = 1`

### <a name="val-parserdfilewith"></a>`parseRdfileWith`

```sml
val parseRdfileWith : ChemLimits.limits -> string -> ChemReaction.reaction list
```

`parseRdfileWith lim s` parses all reactions from an MDL RDfile enforcing limits `lim`.

**Raises** [`ChemError.Error`](../../chem/sig/CHEM_ERROR.md#exn-error) on malformed RDfile records or exceeded `lim`.

**Example** `List.null (parseRdfileWith ChemLimits.strict "$RDFILE 1\n$DATM 2026-12-21\n")`

### <a name="val-tordfile"></a>`toRdfile`

```sml
val toRdfile : ChemReaction.reaction list -> string
```

`toRdfile rxns` formats a list of reactions and their `props` as an MDL RDfile string.

**Example** `String.isPrefix "$RDFILE 1\n" (toRdfile [])`

## See also

`CHEM_REACTION`, [`CHEM_SMILES`](../sig/CHEM_SMILES.md), [`CHEM_MOLFILE`](../sig/CHEM_MOLFILE.md), `CHEM_SMARTS`, `CHEM_LIMITS`

---

<sub>Generated by runedoc from lib/chem/io/chem\_reaction\_io\_sig.sml; do not edit.</sub>
