# signature INI_BUILD

[INI](../README.md) &rsaquo; Data formats &rsaquo; **INI_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/ini/ini\_build\_sig.sml](../../../../lib/ini/ini_build_sig.sml) |

## Synopsis

```sml
signature INI_BUILD
structure IniBuild :> INI_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`IniBuild`](../str/IniBuild.md) |  | [lib/ini/ini\_build.sml](../../../../lib/ini/ini_build.sml) |

Validating SML '97 combinators for constructing INI documents guaranteed to
serialize cleanly under a chosen dialect.

Every combinator validates UTF-8 strings, dialect section/key naming rules,
and duplicate policies eagerly.

## Contents

[Entry combinators](#entry-combinators) &middot;
[Block &amp; document combinators](#block--document-combinators)

## Interface

<pre>
signature INI_BUILD =
sig
  type <a href="#type-item">item</a>
  type <a href="#type-block">block</a>
  val <a href="#val-entry">entry</a> : string * string -&gt; item
  val <a href="#val-optentry">optEntry</a> : string * string option -&gt; item list
  val <a href="#val-flag">flag</a> : string -&gt; item
  val <a href="#val-boolentry">boolEntry</a> : string * bool -&gt; item
  val <a href="#val-intentry">intEntry</a> : string * int -&gt; item
  val <a href="#val-intinfentry">intInfEntry</a> : string * IntInf.int -&gt; item
  val <a href="#val-realentry">realEntry</a> : string * real -&gt; item
  val <a href="#val-listentry">listEntry</a> : char -&gt; string * string list -&gt; item
  val <a href="#val-localizedentry">localizedEntry</a> : string * string * string -&gt; item
  val <a href="#val-arraypushentry">arrayPushEntry</a> : string * string -&gt; item
  val <a href="#val-arrayassocentry">arrayAssocEntry</a> : string * string * string -&gt; item
  val <a href="#val-comment">comment</a> : string -&gt; item
  val <a href="#val-blank">blank</a> : item
  val <a href="#val-root">root</a> : item list -&gt; block
  val <a href="#val-section">section</a> : string * item list -&gt; block
  val <a href="#val-subsection">subsection</a> : string * string * item list -&gt; block
  val <a href="#val-sectioncomment">sectionComment</a> : string -&gt; block
  val <a href="#val-build">build</a> : IniConfig.config -&gt; block list -&gt; Ini.document
  val <a href="#val-render">render</a> : IniConfig.emit_config -&gt; block list -&gt; string
end
</pre>

### <a name="type-item"></a>`item`

```sml
type item
```

An entry item fragment inside a section or root block.

### <a name="type-block"></a>`block`

```sml
type block
```

A top-level section or root block fragment.

## Entry combinators

### <a name="val-entry"></a>`entry`

```sml
val entry : string * string -> item
```

`entry (k, v)` creates a valued entry `k = v`.

### <a name="val-optentry"></a>`optEntry`

```sml
val optEntry : string * string option -> item list
```

`optEntry (k, vo)` creates `[entry (k, v)]` when `vo = SOME v`, or `[]` on `NONE`.

### <a name="val-flag"></a>`flag`

```sml
val flag : string -> item
```

`flag k` creates a valueless bare key `k` (or `k = true` in Git mode).

### <a name="val-boolentry"></a>`boolEntry`

```sml
val boolEntry : string * bool -> item
```

`boolEntry (k, b)` formats `b` as `"true"` / `"false"`.

### <a name="val-intentry"></a>`intEntry`

```sml
val intEntry : string * int -> item
```

`intEntry (k, n)` formats `n` in ASCII decimal (never SML `~`).

### <a name="val-intinfentry"></a>`intInfEntry`

```sml
val intInfEntry : string * IntInf.int -> item
```

`intInfEntry (k, n)` formats `n` in ASCII decimal.

### <a name="val-realentry"></a>`realEntry`

```sml
val realEntry : string * real -> item
```

`realEntry (k, x)` formats finite `x` in ASCII decimal (never SML `~`).

### <a name="val-listentry"></a>`listEntry`

```sml
val listEntry : char -> string * string list -> item
```

`listEntry sep (k, xs)` joins `xs` with separator `sep` (escaping `sep`
in Freedesktop mode).

### <a name="val-localizedentry"></a>`localizedEntry`

```sml
val localizedEntry : string * string * string -> item
```

`localizedEntry (k, locale, v)` builds a Freedesktop localized key `k[locale] = v`.

### <a name="val-arraypushentry"></a>`arrayPushEntry`

```sml
val arrayPushEntry : string * string -> item
```

`arrayPushEntry (k, v)` builds a PHP `k[] = v` entry.

### <a name="val-arrayassocentry"></a>`arrayAssocEntry`

```sml
val arrayAssocEntry : string * string * string -> item
```

`arrayAssocEntry (k, sub, v)` builds a PHP `k[sub] = v` entry.

### <a name="val-comment"></a>`comment`

```sml
val comment : string -> item
```

`comment text` attaches a standalone comment line (preserved by [`render`](#val-render)).

### <a name="val-blank"></a>`blank`

```sml
val blank : item
```

[`blank`](#val-blank) inserts a blank separator line (preserved by [`render`](#val-render)).

## Block &amp; document combinators

### <a name="val-root"></a>`root`

```sml
val root : item list -> block
```

`root items` constructs root-level entries appearing before any `[section]`.

### <a name="val-section"></a>`section`

```sml
val section : string * item list -> block
```

`section (name, items)` constructs a `[name]` section block.

### <a name="val-subsection"></a>`subsection`

```sml
val subsection : string * string * item list -> block
```

`subsection (name, sub, items)` constructs a Git `[name "sub"]` section block.

### <a name="val-sectioncomment"></a>`sectionComment`

```sml
val sectionComment : string -> block
```

`sectionComment text` inserts a standalone top-level comment block.

### <a name="val-build"></a>`build`

```sml
val build : IniConfig.config -> block list -> Ini.document
```

`build cfg blocks` validates and compiles `blocks` into an [`Ini.document`](../sig/INI.md#type-document)
under `cfg`.

**Raises** [`IniPos.IniError`](../sig/INI_POS.md#exn-inierror) on invalid section/key names, UTF-8 errors, or
policy violations under `cfg`.

**Example** `Ini.get (IniBuild.build IniConfig.default [IniBuild.section ("app", [IniBuild.entry ("name", "rune"), IniBuild.intEntry ("port", 8080)])], Ini.sec "app", "port") = SOME "8080"`

### <a name="val-render"></a>`render`

```sml
val render : IniConfig.emit_config -> block list -> string
```

`render opts blocks` validates and renders `blocks` directly as an INI
string preserving [`comment`](#val-comment) and [`blank`](#val-blank) items.

---

<sub>Generated by runedoc from lib/ini/ini\_build\_sig.sml; do not edit.</sub>
