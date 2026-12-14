# signature FONT_BIDI

[Font shaping, LaTeX math, and rasterization](../README.md) &rsaquo; Graphics &rsaquo; **FONT_BIDI**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/font/font\_bidi\_sig.sml](../../../../lib/font/font_bidi_sig.sml) |

## Synopsis

```sml
signature FONT_BIDI
structure FontBidi :> FONT_BIDI
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FontBidi`](../str/FontBidi.md) |  | [lib/font/font\_bidi.sml](../../../../lib/font/font_bidi.sml) |

Unicode UAX \#9 Bidirectional Algorithm, UAX \#24 Script Itemization, and
UAX \#14 Line Breaking Opportunities.

## Contents

[Types](#types) &middot;
[Bidirectional itemization, reordering, scripts, and line breaks](#bidirectional-itemization-reordering-scripts-and-line-breaks)

## Interface

<pre>
signature FONT_BIDI =
sig
  datatype <a href="#type-base_dir">base_dir</a> =
      <a href="#con-dirauto">DirAuto</a>
    | <a href="#con-dirltr">DirLtr</a>
    | <a href="#con-dirrtl">DirRtl</a>
  datatype <a href="#type-dir">dir</a> =
      <a href="#con-ltr">Ltr</a>
    | <a href="#con-rtl">Rtl</a>
  datatype <a href="#type-break_kind">break_kind</a> =
      <a href="#con-breakmandatory">BreakMandatory</a>
    | <a href="#con-breakallowed">BreakAllowed</a>
    | <a href="#con-breakprohibited">BreakProhibited</a>
  type <a href="#type-bidi_run">bidi_run</a> = {
    <a href="#fld-bidi_run.startbyte">startByte</a> : int,
    <a href="#fld-bidi_run.endbyte">endByte</a> : int,
    <a href="#fld-bidi_run.level">level</a> : int,
    <a href="#fld-bidi_run.dir">dir</a> : dir,
    <a href="#fld-bidi_run.script">script</a> : string
  }
  val <a href="#val-itemize">itemize</a> : base_dir -&gt; string -&gt; {<a href="#fld-itemize.baselevel">baseLevel</a> : int, <a href="#fld-itemize.runs">runs</a> : bidi_run list}
  val <a href="#val-reorderlinevisual">reorderLineVisual</a> : bidi_run list -&gt; bidi_run list
  val <a href="#val-mirrorcodepoint">mirrorCodepoint</a> : int -&gt; int option
  val <a href="#val-scriptof">scriptOf</a> : int -&gt; string
  val <a href="#val-linebreakopportunities">lineBreakOpportunities</a> : string -&gt; (int * break_kind) vector
end
</pre>

## Types

### <a name="type-base_dir"></a>`base_dir`

```sml
datatype base_dir =
    DirAuto
  | DirLtr
  | DirRtl
```

Requested paragraph base direction for UAX \#9 paragraph level detection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirauto"></a>`DirAuto` |  | Infer base direction from the first strong directional character (P2/P3). |
| <a name="con-dirltr"></a>`DirLtr` |  | Force left-to-right base embedding level 0. |
| <a name="con-dirrtl"></a>`DirRtl` |  | Force right-to-left base embedding level 1. |

### <a name="type-dir"></a>`dir`

```sml
datatype dir =
    Ltr
  | Rtl
```

Resolved directional sense of a single visual or logical run.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ltr"></a>`Ltr` |  | Left-to-right run (even embedding level). |
| <a name="con-rtl"></a>`Rtl` |  | Right-to-left run (odd embedding level). |

### <a name="type-break_kind"></a>`break_kind`

```sml
datatype break_kind =
    BreakMandatory
  | BreakAllowed
  | BreakProhibited
```

UAX \#14 line break opportunity classification at a byte boundary.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-breakmandatory"></a>`BreakMandatory` |  | Mandatory line break (BK, CR, LF, NL, or end of text). |
| <a name="con-breakallowed"></a>`BreakAllowed` |  | Permissible soft line-wrap opportunity. |
| <a name="con-breakprohibited"></a>`BreakProhibited` |  | Line break is prohibited at this boundary. |

### <a name="type-bidi_run"></a>`bidi_run`

```sml
type bidi_run = {
  startByte : int,
  endByte : int,
  level : int,
  dir : dir,
  script : string
}
```

A contiguous byte slice sharing a resolved BiDi embedding level and ISO 15924 script.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bidi_run.startbyte"></a>`startByte` | `int` |  |
| <a name="fld-bidi_run.endbyte"></a>`endByte` | `int` |  |
| <a name="fld-bidi_run.level"></a>`level` | `int` |  |
| <a name="fld-bidi_run.dir"></a>`dir` | `dir` |  |
| <a name="fld-bidi_run.script"></a>`script` | `string` |  |

## Bidirectional itemization, reordering, scripts, and line breaks

### <a name="val-itemize"></a>`itemize`

```sml
val itemize : base_dir -> string -> {baseLevel : int, runs : bidi_run list}
```

`itemize base s` runs UAX \#9 bidirectional resolution and UAX \#24 script itemization on UTF-8 string `s`.

Returns the paragraph `baseLevel` (`0` for LTR, `1` for RTL) and contiguous logical `runs` covering `s`.

**Example** `let val r = itemize DirAuto "Hello" in #baseLevel r = 0 andalso List.length (#runs r) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-itemize.baselevel"></a>`baseLevel` | `int` |  |
| <a name="fld-itemize.runs"></a>`runs` | `bidi_run list` |  |

### <a name="val-reorderlinevisual"></a>`reorderLineVisual`

```sml
val reorderLineVisual : bidi_run list -> bidi_run list
```

`reorderLineVisual runs` reorders a line's logical runs into visual left-to-right order per UAX \#9 rule L2.

**Example** `List.map #startByte (reorderLineVisual [{startByte = 0, endByte = 2, level = 1, dir = Rtl, script = "Arab"}, {startByte = 2, endByte = 4, level = 2, dir = Ltr, script = "Latn"}]) = [2, 0]`

### <a name="val-mirrorcodepoint"></a>`mirrorCodepoint`

```sml
val mirrorCodepoint : int -> int option
```

`mirrorCodepoint cp` returns the UAX \#9 Bidi\_Mirroring\_Glyph for `cp`, or `NONE` if `cp` does not mirror.

**Example** `mirrorCodepoint 0x28 = SOME 0x29 andalso mirrorCodepoint 0x41 = NONE`

### <a name="val-scriptof"></a>`scriptOf`

```sml
val scriptOf : int -> string
```

`scriptOf cp` returns the 4-character ISO 15924 script tag for Unicode code point `cp` per UAX \#24.

**Example** `scriptOf 0x41 = "Latn" andalso scriptOf 0x0627 = "Arab" andalso scriptOf 0x03B1 = "Grek"`

### <a name="val-linebreakopportunities"></a>`lineBreakOpportunities`

```sml
val lineBreakOpportunities : string -> (int * break_kind) vector
```

`lineBreakOpportunities s` returns UAX \#14 line break opportunities `(byteOffset, kind)` after each character of `s`.

**Example** `let val ops = lineBreakOpportunities "a b" in Vector.length ops = 3 andalso #2 (Vector.sub (ops, 1)) = BreakAllowed andalso #2 (Vector.sub (ops, 2)) = BreakMandatory end`

---

<sub>Generated by runedoc from lib/font/font\_bidi\_sig.sml; do not edit.</sub>
