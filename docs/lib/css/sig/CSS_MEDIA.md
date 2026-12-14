# signature CSS_MEDIA

[CSS](../README.md) &rsaquo; Text and terminals &rsaquo; **CSS_MEDIA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_media\_sig.sml](../../../../lib/css/css_media_sig.sml) |

## Synopsis

```sml
signature CSS_MEDIA
structure CssMedia :> CSS_MEDIA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssMedia`](../str/CssMedia.md) |  | [lib/css/css\_media.sml](../../../../lib/css/css_media.sml) |

Media Queries Level 4 parser, boolean evaluator, and canonical formatter.

Evaluates media types (`all`, `screen`, `print`), boolean combinators
([`not`](../../basis/sig/BOOL.md#val-not), `and`, `or`, and comma-separated lists) with Kleene three-valued
unknown handling, discrete features (`prefers-color-scheme`,
`prefers-reduced-motion`, `orientation`), and both legacy `min-`/`max-` and
Level 4 range feature queries (`width`, `height`, `aspect-ratio`,
`resolution`).

## Contents

[Types and default environment](#types-and-default-environment) &middot;
[Parsing, evaluation, and formatting](#parsing-evaluation-and-formatting)

## Interface

<pre>
signature CSS_MEDIA =
sig
  datatype <a href="#type-color_scheme">color_scheme</a> = <a href="#con-light">Light</a> | <a href="#con-dark">Dark</a>
  datatype <a href="#type-media_type">media_type</a> = <a href="#con-mediaall">MediaAll</a> | <a href="#con-mediascreen">MediaScreen</a> | <a href="#con-mediaprint">MediaPrint</a> | <a href="#con-mediaother">MediaOther</a> of string
  type <a href="#type-env">env</a> = {
    <a href="#fld-env.mediatype">mediaType</a> : media_type,
    <a href="#fld-env.widthpx">widthPx</a> : real,
    <a href="#fld-env.heightpx">heightPx</a> : real,
    <a href="#fld-env.resolutiondpi">resolutionDpi</a> : real,
    <a href="#fld-env.colorscheme">colorScheme</a> : color_scheme,
    <a href="#fld-env.reducedmotion">reducedMotion</a> : bool
  }
  val <a href="#val-defaultenv">defaultEnv</a> : env
  type <a href="#type-query_list">query_list</a>
  val <a href="#val-parse">parse</a> : CssSyntax.component_value list -&gt; query_list
  val <a href="#val-parsestring">parseString</a> : string -&gt; query_list
  val <a href="#val-eval">eval</a> : env -&gt; query_list -&gt; bool
  val <a href="#val-tostring">toString</a> : query_list -&gt; string
end
</pre>

## Types and default environment

### <a name="type-color_scheme"></a>`color_scheme`

```sml
datatype color_scheme = Light | Dark
```

User color-scheme preference for `(prefers-color-scheme: ...)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-light"></a>`Light` |  |  |
| <a name="con-dark"></a>`Dark` |  |  |

### <a name="type-media_type"></a>`media_type`

```sml
datatype media_type = MediaAll | MediaScreen | MediaPrint | MediaOther of string
```

Target CSS media type (`all`, `screen`, `print`, or another lowercase
media type).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mediaall"></a>`MediaAll` |  |  |
| <a name="con-mediascreen"></a>`MediaScreen` |  |  |
| <a name="con-mediaprint"></a>`MediaPrint` |  |  |
| <a name="con-mediaother"></a>`MediaOther` | `string` |  |

### <a name="type-env"></a>`env`

```sml
type env = {
  mediaType : media_type,
  widthPx : real,
  heightPx : real,
  resolutionDpi : real,
  colorScheme : color_scheme,
  reducedMotion : bool
}
```

Evaluation environment describing the target rendering medium.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-env.mediatype"></a>`mediaType` | `media_type` |  |
| <a name="fld-env.widthpx"></a>`widthPx` | `real` |  |
| <a name="fld-env.heightpx"></a>`heightPx` | `real` |  |
| <a name="fld-env.resolutiondpi"></a>`resolutionDpi` | `real` |  |
| <a name="fld-env.colorscheme"></a>`colorScheme` | `color_scheme` |  |
| <a name="fld-env.reducedmotion"></a>`reducedMotion` | `bool` |  |

### <a name="val-defaultenv"></a>`defaultEnv`

```sml
val defaultEnv : env
```

Default evaluation environment: [`MediaScreen`](#con-mediascreen), 800x600px, 96 dpi,
[`Light`](#con-light) color scheme, and `reducedMotion = false`.

**Example** `#colorScheme defaultEnv = Light`

### <a name="type-query_list"></a>`query_list`

```sml
type query_list
```

An opaque parsed Media Queries Level 4 query list.

## Parsing, evaluation, and formatting

### <a name="val-parse"></a>`parse`

```sml
val parse : CssSyntax.component_value list -> query_list
```

`parse vals` parses a comma-separated media query list from component
values, turning individual malformed queries into `not all`.

**Example** `eval defaultEnv (parse (CssSyntax.parseComponentValues "screen and (min-width: 600px)"))`

### <a name="val-parsestring"></a>`parseString`

```sml
val parseString : string -> query_list
```

`parseString s` parses media query list text `s`.

**Example** `not (eval defaultEnv (parseString "(prefers-color-scheme: dark)"))`

### <a name="val-eval"></a>`eval`

```sml
val eval : env -> query_list -> bool
```

`eval env q` evaluates media query list `q` against `env`.

An empty query list evaluates to `true`; a non-empty list evaluates to
`true` when at least one comma-separated query matches.

**Example** `eval defaultEnv (parseString "(width >= 800px)")`

### <a name="val-tostring"></a>`toString`

```sml
val toString : query_list -> string
```

`toString q` formats `q` back to canonical Media Queries Level 4 text.

**Example** `toString (parseString "screen and (min-width: 600px)") = "screen and (min-width: 600px)"`

---

<sub>Generated by runedoc from lib/css/css\_media\_sig.sml; do not edit.</sub>
