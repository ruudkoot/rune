# signature SCM_DIALECT

[Scheme front end, core IR, hygienic expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **SCM_DIALECT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/language/scheme/syntax/scm\_dialect\_sig.sml](../../../../../lib/language/scheme/syntax/scm_dialect_sig.sml) |

## Synopsis

```sml
signature SCM_DIALECT
structure ScmDialect :> SCM_DIALECT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ScmDialect`](../str/ScmDialect.md) |  | [lib/language/scheme/syntax/scm\_dialect.sml](../../../../../lib/language/scheme/syntax/scm_dialect.sml) |

Scheme language standard, phasing mode, and opt-in extension flags
(docs/plans/language/scheme.md, D2, D6, D10, D12, M4).

Controls lexical rules, identifier case folding, comment forms, bytevector
syntax, square brackets, and datum label availability across IEEE 1178-1990,
R4RS, R5RS, R6RS, and R7RS-small.

## Contents

[Standards and configurations](#standards-and-configurations) &middot;
[Helpers](#helpers)

## Interface

<pre>
signature SCM_DIALECT =
sig
  datatype <a href="#type-std">std</a> =
      <a href="#con-ieee1178">Ieee1178</a>
    | <a href="#con-r4rs">R4rs</a>
    | <a href="#con-r5rs">R5rs</a>
    | <a href="#con-r6rs">R6rs</a>
    | <a href="#con-r7rssmall">R7rsSmall</a>
  datatype <a href="#type-phasing">phasing</a> =
      <a href="#con-explicit">Explicit</a>
    | <a href="#con-implicit">Implicit</a>
  type <a href="#type-ext_flags">ext_flags</a> = {<a href="#fld-ext_flags.srfi">srfi</a> : int list, <a href="#fld-ext_flags.r4rsmacros">r4rsMacros</a> : bool}
  type <a href="#type-config">config</a> = {<a href="#fld-config.std">std</a> : std, <a href="#fld-config.phasing">phasing</a> : phasing, <a href="#fld-config.exts">exts</a> : ext_flags}
  val <a href="#val-stdname">stdName</a> : std -&gt; string
  val <a href="#val-parsestd">parseStd</a> : string -&gt; std option
  val <a href="#val-emptyexts">emptyExts</a> : ext_flags
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-configfor">configFor</a> : std -&gt; config
  val <a href="#val-hassrfi">hasSrfi</a> : config * int -&gt; bool
  val <a href="#val-iscasefolddefault">isCaseFoldDefault</a> : std -&gt; bool
  val <a href="#val-supportsblockcomments">supportsBlockComments</a> : std -&gt; bool
  val <a href="#val-supportsdatumcomments">supportsDatumComments</a> : std -&gt; bool
  val <a href="#val-supportsbrackets">supportsBrackets</a> : std -&gt; bool
  val <a href="#val-supportspipesymbol">supportsPipeSymbol</a> : std -&gt; bool
  val <a href="#val-supportsdatumlabels">supportsDatumLabels</a> : std -&gt; bool
  val <a href="#val-supportslongbool">supportsLongBool</a> : std -&gt; bool
  val <a href="#val-supportsinfnan">supportsInfnan</a> : std -&gt; bool
end
</pre>

## Standards and configurations

### <a name="type-std"></a>`std`

```sml
datatype std =
    Ieee1178
  | R4rs
  | R5rs
  | R6rs
  | R7rsSmall
```

Supported Scheme standards selectable via `--language`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ieee1178"></a>`Ieee1178` |  | IEEE Std 1178-1990 |
| <a name="con-r4rs"></a>`R4rs` |  | Revised^4 Report on the Algorithmic Language Scheme |
| <a name="con-r5rs"></a>`R5rs` |  | Revised^5 Report on the Algorithmic Language Scheme |
| <a name="con-r6rs"></a>`R6rs` |  | Revised^6 Report on the Algorithmic Language Scheme |
| <a name="con-r7rssmall"></a>`R7rsSmall` |  | Revised^7 Report (small language) |

### <a name="type-phasing"></a>`phasing`

```sml
datatype phasing =
    Explicit
  | Implicit
```

Library/macro phasing discipline in R6RS mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-explicit"></a>`Explicit` |  | strict R6RS explicit `(for ... (meta N))` phasing |
| <a name="con-implicit"></a>`Implicit` |  | Chez/Guile-compatible implicit phasing |

### <a name="type-ext_flags"></a>`ext_flags`

```sml
type ext_flags = {srfi : int list, r4rsMacros : bool}
```

Opt-in extension flags, strictly disabled by default.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ext_flags.srfi"></a>`srfi` | `int list` |  |
| <a name="fld-ext_flags.r4rsmacros"></a>`r4rsMacros` | `bool` |  |

### <a name="type-config"></a>`config`

```sml
type config = {std : std, phasing : phasing, exts : ext_flags}
```

Full dialect configuration for lexing, reading, expanding, and compiling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.std"></a>`std` | `std` |  |
| <a name="fld-config.phasing"></a>`phasing` | `phasing` |  |
| <a name="fld-config.exts"></a>`exts` | `ext_flags` |  |

## Helpers

### <a name="val-stdname"></a>`stdName`

```sml
val stdName : std -> string
```

`stdName s` returns the canonical CLI name of standard `s`.

### <a name="val-parsestd"></a>`parseStd`

```sml
val parseStd : string -> std option
```

`parseStd s` parses a standard name (`"ieee"`, `"r4rs"`, `"r5rs"`,
`"r6rs"`, `"r7rs-small"`), returning `NONE` if unknown.

### <a name="val-emptyexts"></a>`emptyExts`

```sml
val emptyExts : ext_flags
```

Empty extension flags.

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default configuration: strict [`R7rsSmall`](#con-r7rssmall) with [`Explicit`](#con-explicit) phasing and
no extensions.

### <a name="val-configfor"></a>`configFor`

```sml
val configFor : std -> config
```

`configFor s` returns the default configuration for standard `s`.

### <a name="val-hassrfi"></a>`hasSrfi`

```sml
val hasSrfi : config * int -> bool
```

`hasSrfi (cfg, n)` is `true` iff SRFI `n` is enabled in `cfg`.

### <a name="val-iscasefolddefault"></a>`isCaseFoldDefault`

```sml
val isCaseFoldDefault : std -> bool
```

`isCaseFoldDefault s` is `true` iff identifiers are case-folded by
default in standard `s` ([`Ieee1178`](#con-ieee1178), [`R4rs`](#con-r4rs), [`R5rs`](#con-r5rs)).

### <a name="val-supportsblockcomments"></a>`supportsBlockComments`

```sml
val supportsBlockComments : std -> bool
```

`supportsBlockComments s` is `true` iff `#|...|#` is accepted in `s`.

### <a name="val-supportsdatumcomments"></a>`supportsDatumComments`

```sml
val supportsDatumComments : std -> bool
```

`supportsDatumComments s` is `true` iff `#;` is accepted in `s`.

### <a name="val-supportsbrackets"></a>`supportsBrackets`

```sml
val supportsBrackets : std -> bool
```

`supportsBrackets s` is `true` iff `[...]` list delimiters are accepted in `s`.

### <a name="val-supportspipesymbol"></a>`supportsPipeSymbol`

```sml
val supportsPipeSymbol : std -> bool
```

`supportsPipeSymbol s` is `true` iff `|...|` escaped symbols are accepted in `s`.

### <a name="val-supportsdatumlabels"></a>`supportsDatumLabels`

```sml
val supportsDatumLabels : std -> bool
```

`supportsDatumLabels s` is `true` iff `#n=`/`#n#` datum labels are accepted in `s`.

### <a name="val-supportslongbool"></a>`supportsLongBool`

```sml
val supportsLongBool : std -> bool
```

`supportsLongBool s` is `true` iff `#true`/`#false` are accepted in `s`.

### <a name="val-supportsinfnan"></a>`supportsInfnan`

```sml
val supportsInfnan : std -> bool
```

`supportsInfnan s` is `true` iff `+inf.0`/`-inf.0`/`+nan.0`/`-nan.0` are accepted in `s`.

---

<sub>Generated by runedoc from lib/language/scheme/syntax/scm\_dialect\_sig.sml; do not edit.</sub>
