# signature BIDI

[Unicode](../README.md) &rsaquo; Text and terminals &rsaquo; **BIDI**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 13 of 13 entries documented |
| Tests | not listed |
| Source | [lib/unicode/bidi\_sig.sml](../../../../lib/unicode/bidi_sig.sml) |

## Synopsis

```sml
signature BIDI
structure Bidi :> BIDI
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bidi`](../str/Bidi.md) |  | [lib/unicode/bidi.sml](../../../../lib/unicode/bidi.sml) |

Unicode Bidirectional Algorithm (UAX \#9) properties and text
reordering: Bidi\_Class, Bidi\_Paired\_Bracket, Bidi\_Mirroring\_Glyph,
paragraph level resolution (P2-P3, X1-X10, W1-W7, N0-N2, I1-I2, L1),
and line visual reordering (L2).

## Interface

<pre>
signature BIDI =
sig
  val <a href="#val-version">version</a> : string
  datatype <a href="#type-bidi_class">bidi_class</a> =
      <a href="#con-l">L</a> | <a href="#con-r">R</a> | <a href="#con-al">AL</a> | <a href="#con-en">EN</a> | <a href="#con-es">ES</a> | <a href="#con-et">ET</a> | <a href="#con-an">AN</a> | <a href="#con-cs">CS</a> | <a href="#con-nsm">NSM</a> | <a href="#con-bn">BN</a>
    | <a href="#con-b">B</a> | <a href="#con-s">S</a> | <a href="#con-ws">WS</a> | <a href="#con-on">ON</a> | <a href="#con-lre">LRE</a> | <a href="#con-lro">LRO</a> | <a href="#con-rle">RLE</a> | <a href="#con-rlo">RLO</a> | <a href="#con-pdf">PDF</a>
    | <a href="#con-lri">LRI</a> | <a href="#con-rli">RLI</a> | <a href="#con-fsi">FSI</a> | <a href="#con-pdi">PDI</a>
  datatype <a href="#type-bracket_type">bracket_type</a> = <a href="#con-bracketopen">BracketOpen</a> | <a href="#con-bracketclose">BracketClose</a>
  datatype <a href="#type-base_dir">base_dir</a> =
      <a href="#con-dirauto">DirAuto</a>
    | <a href="#con-dirltr">DirLtr</a>
    | <a href="#con-dirrtl">DirRtl</a>
  datatype <a href="#type-dir">dir</a> =
      <a href="#con-ltr">Ltr</a>
    | <a href="#con-rtl">Rtl</a>
  type <a href="#type-run">run</a> = {
    <a href="#fld-run.startbyte">startByte</a> : int,
    <a href="#fld-run.endbyte">endByte</a> : int,
    <a href="#fld-run.level">level</a> : int,
    <a href="#fld-run.dir">dir</a> : dir
  }
  val <a href="#val-bidiclass">bidiClass</a> : int -&gt; bidi_class
  val <a href="#val-pairedbracket">pairedBracket</a> : int -&gt; (int * bracket_type) option
  val <a href="#val-mirrorcodepoint">mirrorCodepoint</a> : int -&gt; int option
  val <a href="#val-resolvelevels">resolveLevels</a> : base_dir -&gt; int vector -&gt; {<a href="#fld-resolvelevels.baselevel">baseLevel</a> : int, <a href="#fld-resolvelevels.levels">levels</a> : int vector}
  val <a href="#val-itemize">itemize</a> : base_dir -&gt; string -&gt; {<a href="#fld-itemize.baselevel">baseLevel</a> : int, <a href="#fld-itemize.runs">runs</a> : run list}
  val <a href="#val-reorderbylevel">reorderByLevel</a> : ('a -&gt; int) -&gt; 'a list -&gt; 'a list
  val <a href="#val-reordervisual">reorderVisual</a> : run list -&gt; run list
end
</pre>

### <a name="val-version"></a>`version`

```sml
val version : string
```

The version of Unicode whose BiDi tables are embedded.

**Example** `Bidi.version = "18.0.0"`

### <a name="type-bidi_class"></a>`bidi_class`

```sml
datatype bidi_class =
    L | R | AL | EN | ES | ET | AN | CS | NSM | BN
  | B | S | WS | ON | LRE | LRO | RLE | RLO | PDF
  | LRI | RLI | FSI | PDI
```

Unicode `Bidi_Class` property values (UAX \#44).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-l"></a>`L` |  |  |
| <a name="con-r"></a>`R` |  |  |
| <a name="con-al"></a>`AL` |  |  |
| <a name="con-en"></a>`EN` |  |  |
| <a name="con-es"></a>`ES` |  |  |
| <a name="con-et"></a>`ET` |  |  |
| <a name="con-an"></a>`AN` |  |  |
| <a name="con-cs"></a>`CS` |  |  |
| <a name="con-nsm"></a>`NSM` |  |  |
| <a name="con-bn"></a>`BN` |  |  |
| <a name="con-b"></a>`B` |  |  |
| <a name="con-s"></a>`S` |  |  |
| <a name="con-ws"></a>`WS` |  |  |
| <a name="con-on"></a>`ON` |  |  |
| <a name="con-lre"></a>`LRE` |  |  |
| <a name="con-lro"></a>`LRO` |  |  |
| <a name="con-rle"></a>`RLE` |  |  |
| <a name="con-rlo"></a>`RLO` |  |  |
| <a name="con-pdf"></a>`PDF` |  |  |
| <a name="con-lri"></a>`LRI` |  |  |
| <a name="con-rli"></a>`RLI` |  |  |
| <a name="con-fsi"></a>`FSI` |  |  |
| <a name="con-pdi"></a>`PDI` |  |  |

### <a name="type-bracket_type"></a>`bracket_type`

```sml
datatype bracket_type = BracketOpen | BracketClose
```

Kind of a paired bracket (`Bidi_Paired_Bracket_Type`, BD16).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bracketopen"></a>`BracketOpen` |  |  |
| <a name="con-bracketclose"></a>`BracketClose` |  |  |

### <a name="type-base_dir"></a>`base_dir`

```sml
datatype base_dir =
    DirAuto
  | DirLtr
  | DirRtl
```

Requested paragraph base direction for UAX \#9 resolution.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dirauto"></a>`DirAuto` |  | Infer base direction from the first strong character (P2/P3). |
| <a name="con-dirltr"></a>`DirLtr` |  | Force left-to-right base level 0. |
| <a name="con-dirrtl"></a>`DirRtl` |  | Force right-to-left base level 1. |

### <a name="type-dir"></a>`dir`

```sml
datatype dir =
    Ltr
  | Rtl
```

Resolved directional sense of a run.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ltr"></a>`Ltr` |  | Even embedding level. |
| <a name="con-rtl"></a>`Rtl` |  | Odd embedding level. |

### <a name="type-run"></a>`run`

```sml
type run = {
  startByte : int,
  endByte : int,
  level : int,
  dir : dir
}
```

Contiguous UTF-8 byte slice sharing a resolved embedding level.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-run.startbyte"></a>`startByte` | `int` |  |
| <a name="fld-run.endbyte"></a>`endByte` | `int` |  |
| <a name="fld-run.level"></a>`level` | `int` |  |
| <a name="fld-run.dir"></a>`dir` | `dir` |  |

### <a name="val-bidiclass"></a>`bidiClass`

```sml
val bidiClass : int -> bidi_class
```

`bidiClass cp` returns the Unicode `Bidi_Class` of `cp` ([`L`](#con-l) outside `0..0x10FFFF`).

**Example** `Bidi.bidiClass 0x05D0 = Bidi.R andalso Bidi.bidiClass 0x0628 = Bidi.AL`

### <a name="val-pairedbracket"></a>`pairedBracket`

```sml
val pairedBracket : int -> (int * bracket_type) option
```

`pairedBracket cp` returns `SOME (pairCp, kind)` when `cp` is an opening or
closing bracket in BidiBrackets.txt, or `NONE` otherwise.

**Example** `Bidi.pairedBracket 0x28 = SOME (0x29, Bidi.BracketOpen)`

### <a name="val-mirrorcodepoint"></a>`mirrorCodepoint`

```sml
val mirrorCodepoint : int -> int option
```

`mirrorCodepoint cp` returns `SOME mirror` from BidiMirroring.txt when
`cp` has a distinct Unicode mirroring glyph, or `NONE` otherwise.

**Example** `Bidi.mirrorCodepoint 0x28 = SOME 0x29 andalso Bidi.mirrorCodepoint 0x41 = NONE`

### <a name="val-resolvelevels"></a>`resolveLevels`

```sml
val resolveLevels : base_dir -> int vector -> {baseLevel : int, levels : int vector}
```

`resolveLevels baseDir cps` resolves UAX \#9 paragraph base level and
per-code-point embedding levels across `cps`.

**Example** `#baseLevel (Bidi.resolveLevels Bidi.DirAuto (Vector.fromList [0x05D0, 0x20, 0x41])) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolvelevels.baselevel"></a>`baseLevel` | `int` |  |
| <a name="fld-resolvelevels.levels"></a>`levels` | `int vector` |  |

### <a name="val-itemize"></a>`itemize`

```sml
val itemize : base_dir -> string -> {baseLevel : int, runs : run list}
```

`itemize baseDir s` runs UAX \#9 on UTF-8 string `s` and merges contiguous
characters sharing a resolved embedding level into directional runs.

**Example** `length (#runs (Bidi.itemize Bidi.DirLtr "abc \215\144")) = 2`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-itemize.baselevel"></a>`baseLevel` | `int` |  |
| <a name="fld-itemize.runs"></a>`runs` | `run list` |  |

### <a name="val-reorderbylevel"></a>`reorderByLevel`

```sml
val reorderByLevel : ('a -> int) -> 'a list -> 'a list
```

`reorderByLevel getLevel runs` reorders a line of runs from logical order
to visual left-to-right order according to UAX \#9 rule L2.

**Example** `Bidi.reorderByLevel (fn x => x) [0, 1, 2] = [0, 2, 1]`

### <a name="val-reordervisual"></a>`reorderVisual`

```sml
val reorderVisual : run list -> run list
```

`reorderVisual runs` reorders a line of [`run`](#type-run) records according to UAX \#9
rule L2.

**Example** `List.map #startByte (Bidi.reorderVisual [{startByte = 0, endByte = 1, level = 1, dir = Bidi.Rtl}, {startByte = 1, endByte = 2, level = 2, dir = Bidi.Ltr}]) = [1, 0]`

---

<sub>Generated by runedoc from lib/unicode/bidi\_sig.sml; do not edit.</sub>
