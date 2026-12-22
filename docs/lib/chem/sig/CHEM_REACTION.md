# signature CHEM_REACTION

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_REACTION**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/chem/chem\_reaction\_sig.sml](../../../../lib/chem/chem_reaction_sig.sml) |

## Synopsis

```sml
signature CHEM_REACTION
structure ChemReaction :> CHEM_REACTION
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemReaction`](../str/ChemReaction.md) | Chemical reactions, Reaction SMILES/SMIRKS parsing and execution, MDL RXN V2000/V3000 and RDfile codecs, and exact `Rational.t` stoichiometric equation balancing. | [lib/chem/chem\_reaction.sml](../../../../lib/chem/chem_reaction.sml) |

Chemical reactions, Reaction SMILES/SMIRKS parsing and execution, MDL RXN
V2000/V3000 and RDfile codecs, and exact [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) stoichiometric
equation balancing.

## Contents

[Types](#types) &middot;
[Construction and accessors](#construction-and-accessors) &middot;
[Reaction SMILES and SMIRKS](#reaction-smiles-and-smirks) &middot;
[MDL RXN V2000, RXN V3000, and RDfile](#mdl-rxn-v2000-rxn-v3000-and-rdfile) &middot;
[SMIRKS reaction execution](#smirks-reaction-execution) &middot;
[Exact rational stoichiometry and reaction mass analysis](#exact-rational-stoichiometry-and-reaction-mass-analysis)

## Interface

<pre>
signature CHEM_REACTION =
sig
  type <a href="#type-reaction">reaction</a>
  val <a href="#val-fromparts">fromParts</a> : {
    <a href="#fld-fromparts.reactants">reactants</a> : ChemMol.t list,
    <a href="#fld-fromparts.agents">agents</a> : ChemMol.t list,
    <a href="#fld-fromparts.products">products</a> : ChemMol.t list,
    <a href="#fld-fromparts.props">props</a> : (string * string) list,
    <a href="#fld-fromparts.title">title</a> : string
  } -&gt; reaction
  val <a href="#val-reactants">reactants</a> : reaction -&gt; ChemMol.t list
  val <a href="#val-agents">agents</a> : reaction -&gt; ChemMol.t list
  val <a href="#val-products">products</a> : reaction -&gt; ChemMol.t list
  val <a href="#val-props">props</a> : reaction -&gt; (string * string) list
  val <a href="#val-title">title</a> : reaction -&gt; string
  val <a href="#val-parsesmirks">parseSmirks</a> : string -&gt; reaction
  val <a href="#val-parsesmirkswith">parseSmirksWith</a> : ChemLimits.limits -&gt; string -&gt; reaction
  val <a href="#val-tosmirks">toSmirks</a> : reaction -&gt; string
  val <a href="#val-parserxn">parseRxn</a> : string -&gt; reaction
  val <a href="#val-parserxnwith">parseRxnWith</a> : ChemLimits.limits -&gt; string -&gt; reaction
  val <a href="#val-torxnv2000">toRxnV2000</a> : reaction -&gt; string
  val <a href="#val-torxnv3000">toRxnV3000</a> : reaction -&gt; string
  val <a href="#val-parserdfile">parseRdfile</a> : string -&gt; reaction list
  val <a href="#val-parserdfilewith">parseRdfileWith</a> : ChemLimits.limits -&gt; string -&gt; reaction list
  val <a href="#val-tordfile">toRdfile</a> : reaction list -&gt; string
  val <a href="#val-runreactants">runReactants</a> : {<a href="#fld-runreactants.limits">limits</a> : ChemLimits.limits, <a href="#fld-runreactants.maxproducts">maxProducts</a> : int}
                     -&gt; reaction -&gt; ChemMol.t list -&gt; ChemMol.t list list
  val <a href="#val-balanceequation">balanceEquation</a> : {
    <a href="#fld-balanceequation.reactants">reactants</a> : ChemElement.formula_counts list,
    <a href="#fld-balanceequation.products">products</a> : ChemElement.formula_counts list,
    <a href="#fld-balanceequation.reactantcharges">reactantCharges</a> : int list,
    <a href="#fld-balanceequation.productcharges">productCharges</a> : int list
  } -&gt; {
    reactantCoeffs : IntInf.int list,
    productCoeffs : IntInf.int list
  }
  val <a href="#val-reactionmasssummary">reactionMassSummary</a> : reaction -&gt; {
    <a href="#fld-reactionmasssummary.reactantformula">reactantFormula</a> : ChemElement.formula_counts,
    <a href="#fld-reactionmasssummary.productformula">productFormula</a> : ChemElement.formula_counts,
    <a href="#fld-reactionmasssummary.reactantexactmass">reactantExactMass</a> : real,
    <a href="#fld-reactionmasssummary.productexactmass">productExactMass</a> : real,
    <a href="#fld-reactionmasssummary.atomeconomy">atomEconomy</a> : real
  }
  val <a href="#val-limitingreagent">limitingReagent</a> : {
    <a href="#fld-limitingreagent.stoichcoeffs">stoichCoeffs</a> : IntInf.int list,
    <a href="#fld-limitingreagent.molesavailable">molesAvailable</a> : Rational.t list
  } -&gt; {
    limitingIndex : int,
    reactionExtent : Rational.t
  }
end
</pre>

## Types

### <a name="type-reaction"></a>`reaction`

```sml
type reaction
```

Chemical reaction containing reactant, agent, and product templates/molecules, metadata properties, and title.

## Construction and accessors

### <a name="val-fromparts"></a>`fromParts`

```sml
val fromParts : {
  reactants : ChemMol.t list,
  agents : ChemMol.t list,
  products : ChemMol.t list,
  props : (string * string) list,
  title : string
} -> reaction
```

`fromParts {reactants, agents, products, props, title}` constructs a [`reaction`](#type-reaction) from component lists and metadata.

**Example** `title (fromParts {reactants = [], agents = [], products = [], props = [], title = "rxn1"}) = "rxn1"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromparts.reactants"></a>`reactants` | `ChemMol.t list` |  |
| <a name="fld-fromparts.agents"></a>`agents` | `ChemMol.t list` |  |
| <a name="fld-fromparts.products"></a>`products` | `ChemMol.t list` |  |
| <a name="fld-fromparts.props"></a>`props` | `(string * string) list` |  |
| <a name="fld-fromparts.title"></a>`title` | `string` |  |

### <a name="val-reactants"></a>`reactants`

```sml
val reactants : reaction -> ChemMol.t list
```

`reactants rxn` returns the reactant molecules or template representations of `rxn`.

**Example** `List.length (reactants (parseSmirks "CC.O>>CCO")) = 2`

### <a name="val-agents"></a>`agents`

```sml
val agents : reaction -> ChemMol.t list
```

`agents rxn` returns the spectator/catalyst/solvent agent molecules of `rxn`.

**Example** `List.length (agents (parseSmirks "CC=O>[NaBH4]>CCO")) = 1`

### <a name="val-products"></a>`products`

```sml
val products : reaction -> ChemMol.t list
```

`products rxn` returns the product molecules or template representations of `rxn`.

**Example** `List.length (products (parseSmirks "C.O>>CO")) = 1`

### <a name="val-props"></a>`props`

```sml
val props : reaction -> (string * string) list
```

`props rxn` returns reaction-level key-value metadata properties (such as RDfile `$DTYPE`/`$DATUM` entries).

### <a name="val-title"></a>`title`

```sml
val title : reaction -> string
```

`title rxn` returns the reaction title string (`""` if unset).

**Example** `title (parseSmirks "C>O>CO rxnA") = "rxnA"`

## Reaction SMILES and SMIRKS

### <a name="val-parsesmirks"></a>`parseSmirks`

```sml
val parseSmirks : string -> reaction
```

`parseSmirks s` parses a Reaction SMILES or SMIRKS string `reactants > agents > products` using [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

Supports `.`\-separated components, atom maps `[:n]`, SMARTS primitives, and optional `|...|` CXSMILES suffixes.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on syntax, reaction-arrow, or limit errors.

**Example** `List.length (reactants (parseSmirks "[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]")) = 2`

### <a name="val-parsesmirkswith"></a>`parseSmirksWith`

```sml
val parseSmirksWith : ChemLimits.limits -> string -> reaction
```

`parseSmirksWith lim s` parses a Reaction SMILES or SMIRKS string enforcing resource limits `lim`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on syntax, reaction-arrow, or exceeded `lim`.

**Example** `List.length (products (parseSmirksWith ChemLimits.strict "C.O>>CO")) = 1`

### <a name="val-tosmirks"></a>`toSmirks`

```sml
val toSmirks : reaction -> string
```

`toSmirks rxn` formats `rxn` as a Reaction SMILES/SMIRKS string `reactants>agents>products`.

**Example** `String.isSubstring ">>" (toSmirks (parseSmirks "C.O>>CO"))`

## MDL RXN V2000, RXN V3000, and RDfile

### <a name="val-parserxn"></a>`parseRxn`

```sml
val parseRxn : string -> reaction
```

`parseRxn s` parses an MDL RXN V2000 or V3000 reaction block using [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on malformed headers, counts, CTAB blocks, or exceeded limits.

**Example** `List.length (reactants (parseRxn (toRxnV2000 (parseSmirks "CC.O>>CCO")))) = 2`

### <a name="val-parserxnwith"></a>`parseRxnWith`

```sml
val parseRxnWith : ChemLimits.limits -> string -> reaction
```

`parseRxnWith lim s` parses an MDL RXN V2000 or V3000 reaction block enforcing limits `lim`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on malformed records or exceeded `lim`.

**Example** `List.length (products (parseRxnWith ChemLimits.strict (toRxnV3000 (parseSmirks "C>O>CO")))) = 1`

### <a name="val-torxnv2000"></a>`toRxnV2000`

```sml
val toRxnV2000 : reaction -> string
```

`toRxnV2000 rxn` formats `rxn` as an MDL RXN V2000 string delegating molecules to [`ChemMolFile.toMolV2000`](../sig/CHEM_MOLFILE.md#val-tomolv2000).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Format` if any molecule exceeds 999 atoms or 999 bonds.

**Example** `String.isPrefix "$RXN\n" (toRxnV2000 (parseSmirks "C>>C"))`

### <a name="val-torxnv3000"></a>`toRxnV3000`

```sml
val toRxnV3000 : reaction -> string
```

`toRxnV3000 rxn` formats `rxn` as an MDL RXN V3000 string delegating CTABs to [`ChemMolFile.toMolV3000`](../sig/CHEM_MOLFILE.md#val-tomolv3000).

**Example** `String.isPrefix "$RXN V3000\n" (toRxnV3000 (parseSmirks "C>>C"))`

### <a name="val-parserdfile"></a>`parseRdfile`

```sml
val parseRdfile : string -> reaction list
```

`parseRdfile s` parses all reactions and `$DTYPE`/`$DATUM` properties from an MDL RDfile using [`ChemLimits.defaults`](../sig/CHEM_LIMITS.md#val-defaults).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on malformed RDfile headers, reaction blocks, or exceeded limits.

**Example** `List.length (parseRdfile (toRdfile [parseSmirks "C.O>>CO"])) = 1`

### <a name="val-parserdfilewith"></a>`parseRdfileWith`

```sml
val parseRdfileWith : ChemLimits.limits -> string -> reaction list
```

`parseRdfileWith lim s` parses all reactions from an MDL RDfile enforcing limits `lim`.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on malformed RDfile records or exceeded `lim`.

**Example** `List.null (parseRdfileWith ChemLimits.strict "$RDFILE 1\n$DATM 2026-12-21\n")`

### <a name="val-tordfile"></a>`toRdfile`

```sml
val toRdfile : reaction list -> string
```

`toRdfile rxns` formats a list of reactions and their [`props`](#val-props) as an MDL RDfile string.

**Example** `String.isPrefix "$RDFILE 1\n" (toRdfile [])`

## SMIRKS reaction execution

### <a name="val-runreactants"></a>`runReactants`

```sml
val runReactants : {limits : ChemLimits.limits, maxProducts : int}
                   -> reaction -> ChemMol.t list -> ChemMol.t list list
```

`runReactants {limits, maxProducts} rxn mols` executes `rxn` against input reactant molecules `mols`.

Matches each reactant template via [`ChemSmarts.matches`](../sig/CHEM_SMARTS.md#val-matches), enumerates up to `maxProducts` Cartesian product
combinations, transfers atom-mapped atoms and substituents, updates bonds/charges/isotopes/stereo, and
sanitizes each product molecule.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Reaction` on empty templates, reactant count mismatches, or negative `maxProducts`,
or with `LimitExceeded` / `Valence` / `Aromaticity` if limits or sanitization fail.

**Example** `List.length (runReactants {limits = ChemLimits.defaults, maxProducts = 16} (parseSmirks "[C:1](=[O:2])[OH].[N:3]>>[C:1](=[O:2])[N:3]") [ChemSmiles.parse "CC(=O)O", ChemSmiles.parse "CN"]) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-runreactants.limits"></a>`limits` | `ChemLimits.limits` |  |
| <a name="fld-runreactants.maxproducts"></a>`maxProducts` | `int` |  |

## Exact rational stoichiometry and reaction mass analysis

### <a name="val-balanceequation"></a>`balanceEquation`

```sml
val balanceEquation : {
  reactants : ChemElement.formula_counts list,
  products : ChemElement.formula_counts list,
  reactantCharges : int list,
  productCharges : int list
} -> {
  reactantCoeffs : IntInf.int list,
  productCoeffs : IntInf.int list
}
```

`balanceEquation {reactants, products, reactantCharges, productCharges}` solves exact stoichiometric coefficients over [`Rational.t`](../../rational/sig/RATIONAL.md#type-t).

Builds the `(E + 1) x (R + P)` element and charge conservation matrix, computes exact RREF and nullspace
basis, and clears denominators via [`IntInf`](../../basis/str/IntInf.md) LCM/GCD to coprime positive integers.

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Reaction` on empty sides, length mismatches, impossible equations, or `nullity <> 1`.

**Example** `balanceEquation {reactants = [[(1, 2)], [(8, 2)]], products = [[(1, 2), (8, 1)]], reactantCharges = [0, 0], productCharges = [0]} = {reactantCoeffs = [IntInf.fromInt 2, IntInf.fromInt 1], productCoeffs = [IntInf.fromInt 2]}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-balanceequation.reactants"></a>`reactants` | `ChemElement.formula_counts list` |  |
| <a name="fld-balanceequation.products"></a>`products` | `ChemElement.formula_counts list` |  |
| <a name="fld-balanceequation.reactantcharges"></a>`reactantCharges` | `int list` |  |
| <a name="fld-balanceequation.productcharges"></a>`productCharges` | `int list` |  |

### <a name="val-reactionmasssummary"></a>`reactionMassSummary`

```sml
val reactionMassSummary : reaction -> {
  reactantFormula : ChemElement.formula_counts,
  productFormula : ChemElement.formula_counts,
  reactantExactMass : real,
  productExactMass : real,
  atomEconomy : real
}
```

`reactionMassSummary rxn` computes aggregate reactant and product formulas, monoisotopic exact masses (Da), and percentage atom economy.

**Example** `Real.abs (#atomEconomy (reactionMassSummary (parseSmirks "C=C.O>>CCO")) - 100.0) < 1.0e~6`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-reactionmasssummary.reactantformula"></a>`reactantFormula` | `ChemElement.formula_counts` |  |
| <a name="fld-reactionmasssummary.productformula"></a>`productFormula` | `ChemElement.formula_counts` |  |
| <a name="fld-reactionmasssummary.reactantexactmass"></a>`reactantExactMass` | `real` |  |
| <a name="fld-reactionmasssummary.productexactmass"></a>`productExactMass` | `real` |  |
| <a name="fld-reactionmasssummary.atomeconomy"></a>`atomEconomy` | `real` |  |

### <a name="val-limitingreagent"></a>`limitingReagent`

```sml
val limitingReagent : {
  stoichCoeffs : IntInf.int list,
  molesAvailable : Rational.t list
} -> {
  limitingIndex : int,
  reactionExtent : Rational.t
}
```

`limitingReagent {stoichCoeffs, molesAvailable}` determines the 0-based limiting reactant index and exact maximum reaction extent over [`Rational.t`](../../rational/sig/RATIONAL.md#type-t).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) with `Reaction` on empty lists, mismatched lengths, non-positive coefficients, or negative available moles.

**Example** `limitingReagent {stoichCoeffs = [IntInf.fromInt 2, IntInf.fromInt 1], molesAvailable = [Rational.fromInt 3, Rational.fromInt 2]} = {limitingIndex = 0, reactionExtent = Rational.make (IntInf.fromInt 3, IntInf.fromInt 2)}`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limitingreagent.stoichcoeffs"></a>`stoichCoeffs` | `IntInf.int list` |  |
| <a name="fld-limitingreagent.molesavailable"></a>`molesAvailable` | `Rational.t list` |  |

## See also

[`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_SMILES`](../sig/CHEM_SMILES.md), [`CHEM_SMARTS`](../sig/CHEM_SMARTS.md), [`CHEM_MOLFILE`](../sig/CHEM_MOLFILE.md), `Rational`

---

<sub>Generated by runedoc from lib/chem/chem\_reaction\_sig.sml; do not edit.</sub>
