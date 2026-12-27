# signature UNIT_REGISTRY

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **UNIT_REGISTRY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 33 of 33 entries documented |
| Tests | not listed |
| Source | [lib/units/unit\_registry\_sig.sml](../../../../lib/units/unit_registry_sig.sml) |

## Synopsis

```sml
signature UNIT_REGISTRY
structure UnitRegistry :> UNIT_REGISTRY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`UnitRegistry`](../str/UnitRegistry.md) | Immutable persistent unit registries, unit systems, Pint/Astropy-style equivalency contexts, and declarative Pint-style definition DSL. | [lib/units/unit\_registry.sml](../../../../lib/units/unit_registry.sml) |

Immutable persistent unit registries, unit systems, and equivalency contexts.

Covers 13 built-in unit systems (SI, CGS/Gaussian/ESU/EMU, Imperial,
US Customary, Nautical, Astronomical, Atomic, Planck, Typography, IEC),
Pint/Astropy-style domain equivalency contexts, and a declarative DSL.

## Contents

[Built-In Registries](#built-in-registries) &middot;
[Limits &amp; Configuration](#limits--configuration) &middot;
[Programmatic Registration (Pure / Persistent)](#programmatic-registration-pure--persistent) &middot;
[Lookup &amp; Introspection](#lookup--introspection) &middot;
[Built-In &amp; Custom Equivalency Contexts](#built-in--custom-equivalency-contexts)

## Interface

<pre>
signature UNIT_REGISTRY =
sig
  datatype <a href="#type-system">system</a> =
      <a href="#con-si">Si</a>
    | <a href="#con-cgs">Cgs</a>
    | <a href="#con-cgsesu">CgsEsu</a>
    | <a href="#con-cgsemu">CgsEmu</a>
    | <a href="#con-cgsgaussian">CgsGaussian</a>
    | <a href="#con-imperial">Imperial</a>
    | <a href="#con-uscustomary">UsCustomary</a>
    | <a href="#con-nautical">Nautical</a>
    | <a href="#con-astronomical">Astronomical</a>
    | <a href="#con-atomic">Atomic</a>
    | <a href="#con-planck">Planck</a>
    | <a href="#con-typography">Typography</a>
    | <a href="#con-iecbinary">IecBinary</a>
    | <a href="#con-customsystem">CustomSystem</a> of string
  type <a href="#type-equivalency_rule">equivalency_rule</a> = {
    <a href="#fld-equivalency_rule.name">name</a> : string,
    <a href="#fld-equivalency_rule.srcdim">srcDim</a> : Dimension.t,
    <a href="#fld-equivalency_rule.dstdim">dstDim</a> : Dimension.t,
    <a href="#fld-equivalency_rule.forward">forward</a> : real -&gt; real,
    <a href="#fld-equivalency_rule.backward">backward</a> : real -&gt; real
  }
  type <a href="#type-context">context</a>
  type <a href="#type-t">t</a>
  val <a href="#val-default">default</a> : t
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-minimalsi">minimalSi</a> : t
  val <a href="#val-limits">limits</a> : t -&gt; UnitLimits.t
  val <a href="#val-withlimits">withLimits</a> : UnitLimits.t -&gt; t -&gt; t
  val <a href="#val-registerbasedim">registerBaseDim</a> : string * Unit.t * t -&gt; t
  val <a href="#val-registerunit">registerUnit</a> : {
    <a href="#fld-registerunit.unit">unit</a> : Unit.t,
    <a href="#fld-registerunit.aliases">aliases</a> : string list,
    <a href="#fld-registerunit.prefixable">prefixable</a> : bool
  } -&gt; t -&gt; t
  val <a href="#val-registeralias">registerAlias</a> : string * string * t -&gt; t
  val <a href="#val-registerprefix">registerPrefix</a> : Unit.prefix * t -&gt; t
  val <a href="#val-registerpreferred">registerPreferred</a> : Unit.t * t -&gt; t
  val <a href="#val-registersystem">registerSystem</a> : system * Unit.t list * t -&gt; t
  val <a href="#val-loaddefinitions">loadDefinitions</a> : {<a href="#fld-loaddefinitions.sourcename">sourceName</a> : string option, <a href="#fld-loaddefinitions.text">text</a> : string} -&gt; t -&gt; t
  val <a href="#val-lookup">lookup</a> : t * string -&gt; Unit.t option
  val <a href="#val-lookupwithprefix">lookupWithPrefix</a> : t * string -&gt; Unit.t option
  val <a href="#val-preferredfor">preferredFor</a> : t * Dimension.t -&gt; Unit.t option
  val <a href="#val-systembaseunits">systemBaseUnits</a> : t * system -&gt; Unit.t list
  val <a href="#val-allunits">allUnits</a> : t -&gt; Unit.t list
  val <a href="#val-allaliases">allAliases</a> : t -&gt; (string * string) list
  val <a href="#val-unitcount">unitCount</a> : t -&gt; int
  val <a href="#val-systemtostring">systemToString</a> : system -&gt; string
  val <a href="#val-spectroscopy">spectroscopy</a> : unit -&gt; context
  val <a href="#val-boltzmann">boltzmann</a> : unit -&gt; context
  val <a href="#val-massenergy">massEnergy</a> : unit -&gt; context
  val <a href="#val-chemistry">chemistry</a> : {<a href="#fld-chemistry.molarmasskgpermol">molarMassKgPerMol</a> : real} -&gt; context
  val <a href="#val-gaussianem">gaussianEm</a> : unit -&gt; context
  val <a href="#val-customcontext">customContext</a> : {<a href="#fld-customcontext.name">name</a> : string, <a href="#fld-customcontext.rules">rules</a> : equivalency_rule list} -&gt; context
  val <a href="#val-composecontexts">composeContexts</a> : string * context list -&gt; context
  val <a href="#val-contextname">contextName</a> : context -&gt; string
  val <a href="#val-contextrules">contextRules</a> : context -&gt; equivalency_rule list
end
</pre>

### <a name="type-system"></a>`system`

```sml
datatype system =
    Si
  | Cgs
  | CgsEsu
  | CgsEmu
  | CgsGaussian
  | Imperial
  | UsCustomary
  | Nautical
  | Astronomical
  | Atomic
  | Planck
  | Typography
  | IecBinary
  | CustomSystem of string
```

Built-in or user-named coherent unit system.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-si"></a>`Si` |  | 2019 SI (m, kg, s, A, K, mol, cd). |
| <a name="con-cgs"></a>`Cgs` |  | Mechanical CGS (cm, g, s). |
| <a name="con-cgsesu"></a>`CgsEsu` |  | Electrostatic CGS (statC, statV, statA). |
| <a name="con-cgsemu"></a>`CgsEmu` |  | Electromagnetic CGS (abC, abV, abA, G, Oe). |
| <a name="con-cgsgaussian"></a>`CgsGaussian` |  | Symmetric Gaussian CGS electromagnetic system. |
| <a name="con-imperial"></a>`Imperial` |  | British Imperial system (ft, lb, UK gal). |
| <a name="con-uscustomary"></a>`UsCustomary` |  | US Customary system (ft, lb, US gal, degF). |
| <a name="con-nautical"></a>`Nautical` |  | Nautical navigation system (nmi, kt, fathom). |
| <a name="con-astronomical"></a>`Astronomical` |  | Astronomical units (AU, pc, M\_sun, L\_sun, Jy). |
| <a name="con-atomic"></a>`Atomic` |  | Hartree atomic units (a\_0, m\_e, hbar, e, E\_h). |
| <a name="con-planck"></a>`Planck` |  | Planck natural units (l\_P, m\_P, t\_P, T\_P). |
| <a name="con-typography"></a>`Typography` |  | Print and CSS typography units (pt, pc, px, in, mm). |
| <a name="con-iecbinary"></a>`IecBinary` |  | IEC 80000-13 binary information units (bit, B, KiB..QiB). |
| <a name="con-customsystem"></a>`CustomSystem` | `string` | User-registered unit system. |

### <a name="type-equivalency_rule"></a>`equivalency_rule`

```sml
type equivalency_rule = {
  name : string,
  srcDim : Dimension.t,
  dstDim : Dimension.t,
  forward : real -> real,
  backward : real -> real
}
```

Single bidirectional cross-dimension equivalency transformation inside a [`context`](#type-context).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-equivalency_rule.name"></a>`name` | `string` |  |
| <a name="fld-equivalency_rule.srcdim"></a>`srcDim` | `Dimension.t` |  |
| <a name="fld-equivalency_rule.dstdim"></a>`dstDim` | `Dimension.t` |  |
| <a name="fld-equivalency_rule.forward"></a>`forward` | `real -> real` |  |
| <a name="fld-equivalency_rule.backward"></a>`backward` | `real -> real` |  |

### <a name="type-context"></a>`context`

```sml
type context
```

Named collection of explicit domain-specific dimension equivalencies (never applied implicitly).

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable persistent unit, alias, prefix, preferred-unit, and system registry.

## Built-In Registries

### <a name="val-default"></a>`default`

```sml
val default : t
```

Complete default registry preloaded with SI, CGS, Imperial, US Customary, Astro, Atomic, Planck, Typography, and IEC units.

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

Empty registry containing only dimensionless unity and no prefixes or aliases.

### <a name="val-minimalsi"></a>`minimalSi`

```sml
val minimalSi : t
```

Minimal coherent SI 2019 registry (7 base units, 22 coherent derived units, 24 SI prefixes).

## Limits &amp; Configuration

### <a name="val-limits"></a>`limits`

```sml
val limits : t -> UnitLimits.t
```

`limits reg` returns the [`UnitLimits.t`](../sig/UNIT_LIMITS.md#type-t) enforced by `reg`.

### <a name="val-withlimits"></a>`withLimits`

```sml
val withLimits : UnitLimits.t -> t -> t
```

`withLimits lim reg` returns a copy of `reg` enforcing `lim`.

## Programmatic Registration (Pure / Persistent)

### <a name="val-registerbasedim"></a>`registerBaseDim`

```sml
val registerBaseDim : string * Unit.t * t -> t
```

`registerBaseDim (name, baseUnit, reg)` adds a custom orthogonal base dimension and its coherent unit to `reg`.

### <a name="val-registerunit"></a>`registerUnit`

```sml
val registerUnit : {
  unit : Unit.t,
  aliases : string list,
  prefixable : bool
} -> t -> t
```

`registerUnit {unit, aliases, prefixable} reg` registers `unit` with optional alias spellings and SI/IEC prefix eligibility.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-registerunit.unit"></a>`unit` | `Unit.t` |  |
| <a name="fld-registerunit.aliases"></a>`aliases` | `string list` |  |
| <a name="fld-registerunit.prefixable"></a>`prefixable` | `bool` |  |

### <a name="val-registeralias"></a>`registerAlias`

```sml
val registerAlias : string * string * t -> t
```

`registerAlias (alias, targetSymbol, reg)` binds `alias` to the unit currently named `targetSymbol`.

### <a name="val-registerprefix"></a>`registerPrefix`

```sml
val registerPrefix : Unit.prefix * t -> t
```

`registerPrefix (p, reg)` adds custom scaling prefix `p` to `reg`.

### <a name="val-registerpreferred"></a>`registerPreferred`

```sml
val registerPreferred : Unit.t * t -> t
```

`registerPreferred (u, reg)` designates `u` as the preferred display unit for `Unit.dimension u` in `reg`.

### <a name="val-registersystem"></a>`registerSystem`

```sml
val registerSystem : system * Unit.t list * t -> t
```

`registerSystem (sys, baseUnits, reg)` associates coherent base units with `sys` in `reg`.

### <a name="val-loaddefinitions"></a>`loadDefinitions`

```sml
val loadDefinitions : {sourceName : string option, text : string} -> t -> t
```

`loadDefinitions {sourceName, text} reg` parses declarative Pint-style unit/prefix/alias/dimension lines into `reg`.

**Raises** [`UnitError.Error`](../sig/UNIT_ERROR.md#exn-error) with `ParseError`, `CyclicDefinition`, or `LimitExceeded` carrying [`SourcePos.span`](../../source/sig/SOURCE_POS.md#type-span).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-loaddefinitions.sourcename"></a>`sourceName` | `string option` |  |
| <a name="fld-loaddefinitions.text"></a>`text` | `string` |  |

## Lookup &amp; Introspection

### <a name="val-lookup"></a>`lookup`

```sml
val lookup : t * string -> Unit.t option
```

`lookup (reg, nameOrSymbol)` finds an exact unit or alias match in `reg` without prefix decomposition.

### <a name="val-lookupwithprefix"></a>`lookupWithPrefix`

```sml
val lookupWithPrefix : t * string -> Unit.t option
```

`lookupWithPrefix (reg, nameOrSymbol)` resolves `nameOrSymbol` as an exact unit or as `prefix + prefixable unit`.

### <a name="val-preferredfor"></a>`preferredFor`

```sml
val preferredFor : t * Dimension.t -> Unit.t option
```

`preferredFor (reg, dim)` returns the preferred display unit registered for `dim`, if any.

### <a name="val-systembaseunits"></a>`systemBaseUnits`

```sml
val systemBaseUnits : t * system -> Unit.t list
```

`systemBaseUnits (reg, sys)` returns the ordered coherent base units registered for `sys`.

### <a name="val-allunits"></a>`allUnits`

```sml
val allUnits : t -> Unit.t list
```

`allUnits reg` returns all registered canonical units in deterministic sorted order.

### <a name="val-allaliases"></a>`allAliases`

```sml
val allAliases : t -> (string * string) list
```

`allAliases reg` returns all `(alias, canonicalSymbol)` bindings in deterministic sorted order.

### <a name="val-unitcount"></a>`unitCount`

```sml
val unitCount : t -> int
```

`unitCount reg` returns the number of registered canonical units in `reg`.

### <a name="val-systemtostring"></a>`systemToString`

```sml
val systemToString : system -> string
```

`systemToString sys` formats `sys` as a human-readable ASCII identifier.

## Built-In &amp; Custom Equivalency Contexts

### <a name="val-spectroscopy"></a>`spectroscopy`

```sml
val spectroscopy : unit -> context
```

`spectroscopy ()` creates the wavelength \<-\> frequency \<-\> wavenumber \<-\> photon-energy equivalency context (`c`, `h`).

### <a name="val-boltzmann"></a>`boltzmann`

```sml
val boltzmann : unit -> context
```

`boltzmann ()` creates the thermodynamic temperature \<-\> thermal energy (`E = k_B * T`) context.

### <a name="val-massenergy"></a>`massEnergy`

```sml
val massEnergy : unit -> context
```

`massEnergy ()` creates the relativistic mass \<-\> energy (`E = m * c^2`) context.

### <a name="val-chemistry"></a>`chemistry`

```sml
val chemistry : {molarMassKgPerMol : real} -> context
```

`chemistry {molarMassKgPerMol}` creates the amount (`mol`) \<-\> mass (`kg`) equivalency context for a substance of given molar mass.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-chemistry.molarmasskgpermol"></a>`molarMassKgPerMol` | `real` |  |

### <a name="val-gaussianem"></a>`gaussianEm`

```sml
val gaussianEm : unit -> context
```

`gaussianEm ()` creates the SI \<-\> CGS-Gaussian/ESU/EMU electromagnetic quantity equivalency context.

### <a name="val-customcontext"></a>`customContext`

```sml
val customContext : {name : string, rules : equivalency_rule list} -> context
```

`customContext {name, rules}` builds a custom equivalency context from explicit bidirectional rules.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customcontext.name"></a>`name` | `string` |  |
| <a name="fld-customcontext.rules"></a>`rules` | `equivalency_rule list` |  |

### <a name="val-composecontexts"></a>`composeContexts`

```sml
val composeContexts : string * context list -> context
```

`composeContexts (name, ctxs)` merges multiple equivalency contexts in priority order.

### <a name="val-contextname"></a>`contextName`

```sml
val contextName : context -> string
```

`contextName ctx` returns the descriptive name of `ctx`.

### <a name="val-contextrules"></a>`contextRules`

```sml
val contextRules : context -> equivalency_rule list
```

`contextRules ctx` returns the equivalency rules contained in `ctx`.

---

<sub>Generated by runedoc from lib/units/unit\_registry\_sig.sml; do not edit.</sub>
