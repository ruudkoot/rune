# signature CL_PRINT

[Common Lisp front end, direct-style core IR, expander, and runtime support](../README.md) &rsaquo; Compiler and languages &rsaquo; **CL_PRINT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/language/lisp/syntax/cl\_print\_sig.sml](../../../../../lib/language/lisp/syntax/cl_print_sig.sml) |

## Synopsis

```sml
signature CL_PRINT
structure ClPrint :> CL_PRINT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ClPrint`](../str/ClPrint.md) | Cycle-aware ANSI Common Lisp base printer. | [lib/language/lisp/syntax/cl\_print.sml](../../../../../lib/language/lisp/syntax/cl_print.sml) |

Cycle-aware ANSI Common Lisp base printer supporting `*print-escape*`,
`*print-readably*`, `*print-case*`, `*print-base*`, `*print-radix*`,
`*print-circle*`, `*print-level*`, `*print-length*`, `*print-array*`, and
`*print-gensym*` (docs/plans/language/lisp.md, M4).

## Contents

[Types and exceptions](#types-and-exceptions) &middot;
[Configuration constructors](#configuration-constructors) &middot;
[Formatting functions](#formatting-functions)

## Interface

<pre>
signature CL_PRINT =
sig
  datatype <a href="#type-print_case">print_case</a> =
      <a href="#con-caseupcase">CaseUpcase</a>
    | <a href="#con-casedowncase">CaseDowncase</a>
    | <a href="#con-casecapitalize">CaseCapitalize</a>
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.escape">escape</a> : bool,
    <a href="#fld-config.readably">readably</a> : bool,
    <a href="#fld-config.printcase">printCase</a> : print_case,
    <a href="#fld-config.printbase">printBase</a> : int,
    <a href="#fld-config.radix">radix</a> : bool,
    <a href="#fld-config.circle">circle</a> : bool,
    <a href="#fld-config.level">level</a> : int option,
    <a href="#fld-config.length">length</a> : int option,
    <a href="#fld-config.array">array</a> : bool,
    <a href="#fld-config.gensym">gensym</a> : bool,
    <a href="#fld-config.pkgreg">pkgReg</a> : ClPackage.registry option,
    <a href="#fld-config.currentpkg">currentPkg</a> : ClPackage.package option,
    <a href="#fld-config.readtablecase">readtableCase</a> : ClReadtable.readtable_case,
    <a href="#fld-config.defaultfloatformat">defaultFloatFormat</a> : ClReader.float_format
  }
  exception <a href="#exn-printnotreadable">PrintNotReadable</a> of string
  val <a href="#val-defaultconfig">defaultConfig</a> : ClPackage.registry option * ClPackage.package option -&gt; config
  val <a href="#val-prin1config">prin1Config</a> : ClPackage.registry option * ClPackage.package option -&gt; config
  val <a href="#val-princconfig">princConfig</a> : ClPackage.registry option * ClPackage.package option -&gt; config
  val <a href="#val-writetostring">writeToString</a> : config -&gt; ClReader.datum -&gt; string
  val <a href="#val-writespannedtostring">writeSpannedToString</a> : config -&gt; ClReader.spanned -&gt; string
  val <a href="#val-prin1tostring">prin1ToString</a> : ClPackage.registry option * ClPackage.package option -&gt; ClReader.datum -&gt; string
  val <a href="#val-princtostring">princToString</a> : ClPackage.registry option * ClPackage.package option -&gt; ClReader.datum -&gt; string
  val <a href="#val-formatnum">formatNum</a> : config -&gt; ClReader.num_lit -&gt; string
  val <a href="#val-formatsym">formatSym</a> : config -&gt; ClSym.sym -&gt; string
end
</pre>

## Types and exceptions

### <a name="type-print_case"></a>`print_case`

```sml
datatype print_case =
    CaseUpcase
  | CaseDowncase
  | CaseCapitalize
```

ANSI CLHS section 22.1.3.3.2 `*print-case*` symbol case conversion mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-caseupcase"></a>`CaseUpcase` |  |  |
| <a name="con-casedowncase"></a>`CaseDowncase` |  |  |
| <a name="con-casecapitalize"></a>`CaseCapitalize` |  |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  escape : bool,
  readably : bool,
  printCase : print_case,
  printBase : int,
  radix : bool,
  circle : bool,
  level : int option,
  length : int option,
  array : bool,
  gensym : bool,
  pkgReg : ClPackage.registry option,
  currentPkg : ClPackage.package option,
  readtableCase : ClReadtable.readtable_case,
  defaultFloatFormat : ClReader.float_format
}
```

Printer configuration mirroring ANSI CLHS Chapter 22 printer variables.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.escape"></a>`escape` | `bool` |  |
| <a name="fld-config.readably"></a>`readably` | `bool` |  |
| <a name="fld-config.printcase"></a>`printCase` | `print_case` |  |
| <a name="fld-config.printbase"></a>`printBase` | `int` |  |
| <a name="fld-config.radix"></a>`radix` | `bool` |  |
| <a name="fld-config.circle"></a>`circle` | `bool` |  |
| <a name="fld-config.level"></a>`level` | `int option` |  |
| <a name="fld-config.length"></a>`length` | `int option` |  |
| <a name="fld-config.array"></a>`array` | `bool` |  |
| <a name="fld-config.gensym"></a>`gensym` | `bool` |  |
| <a name="fld-config.pkgreg"></a>`pkgReg` | `ClPackage.registry option` |  |
| <a name="fld-config.currentpkg"></a>`currentPkg` | `ClPackage.package option` |  |
| <a name="fld-config.readtablecase"></a>`readtableCase` | `ClReadtable.readtable_case` |  |
| <a name="fld-config.defaultfloatformat"></a>`defaultFloatFormat` | `ClReader.float_format` |  |

### <a name="exn-printnotreadable"></a>`PrintNotReadable`

```sml
exception PrintNotReadable of string
```

Raised when `*print-readably*` is `true` and a datum cannot be printed
readably (e.g. non-finite float).

## Configuration constructors

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : ClPackage.registry option * ClPackage.package option -> config
```

`defaultConfig (regOpt, pkgOpt)` builds the standard ANSI printer config
(`escape = true`, `printBase = 10`, `printCase = CaseUpcase`, `array = true`,
`gensym = true`).

### <a name="val-prin1config"></a>`prin1Config`

```sml
val prin1Config : ClPackage.registry option * ClPackage.package option -> config
```

`prin1Config (regOpt, pkgOpt)` builds a `PRIN1` config (`escape = true`).

### <a name="val-princconfig"></a>`princConfig`

```sml
val princConfig : ClPackage.registry option * ClPackage.package option -> config
```

`princConfig (regOpt, pkgOpt)` builds a `PRINC` config (`escape = false`,
`readably = false`).

## Formatting functions

### <a name="val-writetostring"></a>`writeToString`

```sml
val writeToString : config -> ClReader.datum -> string
```

`writeToString cfg d` prints datum `d` according to `cfg`.

**Raises** [`PrintNotReadable`](#exn-printnotreadable) when `readably` is `true` and `d` is unreadable.

### <a name="val-writespannedtostring"></a>`writeSpannedToString`

```sml
val writeSpannedToString : config -> ClReader.spanned -> string
```

`writeSpannedToString cfg sp` prints spanned datum `sp` according to `cfg`.

**Raises** [`PrintNotReadable`](#exn-printnotreadable) when `readably` is `true` and `sp` is unreadable.

### <a name="val-prin1tostring"></a>`prin1ToString`

```sml
val prin1ToString : ClPackage.registry option * ClPackage.package option -> ClReader.datum -> string
```

`prin1ToString (regOpt, pkgOpt) d` prints `d` with escaping enabled.

### <a name="val-princtostring"></a>`princToString`

```sml
val princToString : ClPackage.registry option * ClPackage.package option -> ClReader.datum -> string
```

`princToString (regOpt, pkgOpt) d` prints `d` in human-readable mode without
escapes or package prefixes.

### <a name="val-formatnum"></a>`formatNum`

```sml
val formatNum : config -> ClReader.num_lit -> string
```

`formatNum cfg n` formats numeric literal `n` respecting `*print-base*`,
`*print-radix*`, and `*read-default-float-format*`.

### <a name="val-formatsym"></a>`formatSym`

```sml
val formatSym : config -> ClSym.sym -> string
```

`formatSym cfg sym` formats symbol `sym` respecting `*print-escape*`,
`*print-case*`, `*print-gensym*`, package accessibility, and `readtable-case`.

---

<sub>Generated by runedoc from lib/language/lisp/syntax/cl\_print\_sig.sml; do not edit.</sub>
