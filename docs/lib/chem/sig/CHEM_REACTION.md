# signature CHEM_REACTION

[Chemistry and Molecular Modeling](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_REACTION**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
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

Core chemical reactions, SMIRKS-template reaction execution, and exact
[`Rational.t`](../../rational/sig/RATIONAL.md#type-t) stoichiometric equation balancing via [`RatMat`](../../math/linalg/str/RatMat.md).

## Contents

[Types](#types) &middot;
[Construction and accessors](#construction-and-accessors) &middot;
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
  val <a href="#val-fromtemplates">fromTemplates</a> : {
    <a href="#fld-fromtemplates.reactants">reactants</a> : ChemMol.t list,
    <a href="#fld-fromtemplates.agents">agents</a> : ChemMol.t list,
    <a href="#fld-fromtemplates.products">products</a> : ChemMol.t list,
    <a href="#fld-fromtemplates.reactantsmarts">reactantSmarts</a> : string list option,
    <a href="#fld-fromtemplates.agentsmarts">agentSmarts</a> : string list option,
    <a href="#fld-fromtemplates.productsmarts">productSmarts</a> : string list option,
    <a href="#fld-fromtemplates.props">props</a> : (string * string) list,
    <a href="#fld-fromtemplates.title">title</a> : string
  } -&gt; reaction
  val <a href="#val-templatesmarts">templateSmarts</a> : reaction -&gt; {
    <a href="#fld-templatesmarts.reactantsmarts">reactantSmarts</a> : string list option,
    <a href="#fld-templatesmarts.agentsmarts">agentSmarts</a> : string list option,
    <a href="#fld-templatesmarts.productsmarts">productSmarts</a> : string list option
  }
  val <a href="#val-templatemolfromsmarts">templateMolFromSmarts</a> : ChemLimits.limits -&gt; string -&gt; ChemMol.t
  val <a href="#val-reactants">reactants</a> : reaction -&gt; ChemMol.t list
  val <a href="#val-agents">agents</a> : reaction -&gt; ChemMol.t list
  val <a href="#val-products">products</a> : reaction -&gt; ChemMol.t list
  val <a href="#val-props">props</a> : reaction -&gt; (string * string) list
  val <a href="#val-title">title</a> : reaction -&gt; string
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

### <a name="val-fromtemplates"></a>`fromTemplates`

```sml
val fromTemplates : {
  reactants : ChemMol.t list,
  agents : ChemMol.t list,
  products : ChemMol.t list,
  reactantSmarts : string list option,
  agentSmarts : string list option,
  productSmarts : string list option,
  props : (string * string) list,
  title : string
} -> reaction
```

`fromTemplates cfg` constructs a [`reaction`](#type-reaction) carrying optional SMARTS template strings alongside component molecules.

**Example** `title (fromTemplates {reactants = [], agents = [], products = [], reactantSmarts = NONE, agentSmarts = NONE, productSmarts = NONE, props = [], title = "t1"}) = "t1"`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromtemplates.reactants"></a>`reactants` | `ChemMol.t list` |  |
| <a name="fld-fromtemplates.agents"></a>`agents` | `ChemMol.t list` |  |
| <a name="fld-fromtemplates.products"></a>`products` | `ChemMol.t list` |  |
| <a name="fld-fromtemplates.reactantsmarts"></a>`reactantSmarts` | `string list option` |  |
| <a name="fld-fromtemplates.agentsmarts"></a>`agentSmarts` | `string list option` |  |
| <a name="fld-fromtemplates.productsmarts"></a>`productSmarts` | `string list option` |  |
| <a name="fld-fromtemplates.props"></a>`props` | `(string * string) list` |  |
| <a name="fld-fromtemplates.title"></a>`title` | `string` |  |

### <a name="val-templatesmarts"></a>`templateSmarts`

```sml
val templateSmarts : reaction -> {
  reactantSmarts : string list option,
  agentSmarts : string list option,
  productSmarts : string list option
}
```

`templateSmarts rxn` returns the optional SMARTS template string lists stored on `rxn`.

**Example** `#reactantSmarts (templateSmarts (fromParts {reactants = [], agents = [], products = [], props = [], title = ""})) = NONE`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-templatesmarts.reactantsmarts"></a>`reactantSmarts` | `string list option` |  |
| <a name="fld-templatesmarts.agentsmarts"></a>`agentSmarts` | `string list option` |  |
| <a name="fld-templatesmarts.productsmarts"></a>`productSmarts` | `string list option` |  |

### <a name="val-templatemolfromsmarts"></a>`templateMolFromSmarts`

```sml
val templateMolFromSmarts : ChemLimits.limits -> string -> ChemMol.t
```

`templateMolFromSmarts lim s` parses a single reaction SMARTS component `s` into its skeleton [`ChemMol.t`](../sig/CHEM_MOL.md#type-t).

**Raises** [`ChemError.Error`](../sig/CHEM_ERROR.md#exn-error) on syntax errors or exceeded `lim`.

**Example** `ChemMol.atomCount (templateMolFromSmarts ChemLimits.defaults "[C:1](=[O:2])[OH]") = 3`

### <a name="val-reactants"></a>`reactants`

```sml
val reactants : reaction -> ChemMol.t list
```

`reactants rxn` returns the reactant molecules or template representations of `rxn`.

**Example** `List.length (reactants (fromParts {reactants = [ChemMol.empty], agents = [], products = [], props = [], title = ""})) = 1`

### <a name="val-agents"></a>`agents`

```sml
val agents : reaction -> ChemMol.t list
```

`agents rxn` returns the spectator/catalyst/solvent agent molecules of `rxn`.

**Example** `List.length (agents (fromParts {reactants = [], agents = [ChemMol.empty], products = [], props = [], title = ""})) = 1`

### <a name="val-products"></a>`products`

```sml
val products : reaction -> ChemMol.t list
```

`products rxn` returns the product molecules or template representations of `rxn`.

**Example** `List.length (products (fromParts {reactants = [], agents = [], products = [ChemMol.empty], props = [], title = ""})) = 1`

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

**Example** `title (fromParts {reactants = [], agents = [], products = [], props = [], title = "rxnA"}) = "rxnA"`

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

**Example** `let val rxn = fromTemplates {reactants = [templateMolFromSmarts ChemLimits.defaults "[C:1]=[O:2]"], agents = [], products = [templateMolFromSmarts ChemLimits.defaults "[C:1]-[O:2]"], reactantSmarts = SOME ["[C:1]=[O:2]"], agentSmarts = NONE, productSmarts = SOME ["[C:1]-[O:2]"], props = [], title = ""} val b = ChemMol.Builder.new () val _ = ChemMol.Builder.addAtom (b, {atomicNum = 6, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val _ = ChemMol.Builder.addAtom (b, {atomicNum = 8, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}) val _ = ChemMol.Builder.addBond (b, {src = 0, dst = 1, order = ChemMol.Double, aromatic = false, conjugated = false, stereo = ChemMol.BondStereoNone, cip = NONE, dir = ChemMol.DirNone, stereoAtoms = NONE}) in List.length (runReactants {limits = ChemLimits.defaults, maxProducts = 4} rxn [ChemMol.Builder.freeze b]) = 1 end`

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

`balanceEquation {reactants, products, reactantCharges, productCharges}` solves exact stoichiometric coefficients over [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) via [`RatMat.ker`](../../math/linalg/sig/RAT_MAT.md#val-ker).

Builds the `(E + 1) x (R + P)` element and charge conservation matrix, computes exact nullspace
basis via [`RatMat.ker`](../../math/linalg/sig/RAT_MAT.md#val-ker), and clears denominators via [`RatMat.clearDenom`](../../math/linalg/sig/RAT_MAT.md#val-cleardenom) and [`IntInf`](../../basis/str/IntInf.md) GCD to coprime positive integers.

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

**Example** `let val mk = fn fs => let val b = ChemMol.Builder.new () val _ = List.app (fn z => ignore (ChemMol.Builder.addAtom (b, {atomicNum = z, formalCharge = 0, isotope = NONE, explicitH = 0, implicitH = 0, radicals = 0, aromatic = false, hybridization = ChemMol.HybUnspecified, stereo = ChemMol.AtomStereoNone, cip = NONE, atomMap = NONE, props = []}))) fs in ChemMol.Builder.freeze b end val rxn = fromParts {reactants = [mk [6], mk [8]], agents = [], products = [mk [6, 8]], props = [], title = ""} in Real.abs (#atomEconomy (reactionMassSummary rxn) - 100.0) < 1.0e~6 end`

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

[`CHEM_MOL`](../sig/CHEM_MOL.md), [`CHEM_SMARTS`](../sig/CHEM_SMARTS.md), [`CHEM_LIMITS`](../sig/CHEM_LIMITS.md), `Rational`, `RatMat`

---

<sub>Generated by runedoc from lib/chem/chem\_reaction\_sig.sml; do not edit.</sub>
