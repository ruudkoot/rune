# signature BIO_COORD

[Bioinformatics](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_COORD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 31 of 31 entries documented |
| Tests | not listed |
| Source | [lib/bio/bio\_coord\_sig.sml](../../../../lib/bio/bio_coord_sig.sml) |

## Synopsis

```sml
signature BIO_COORD
structure BioCoord :> BIO_COORD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioCoord`](../str/BioCoord.md) |  | [lib/bio/bio\_coord.sml](../../../../lib/bio/bio_coord.sml) |

Type-safe 64-bit genomic positions, spans, strands, and regions.

Internally every coordinate is validated [`Int64.int`](../../basis/sig/INTEGER.md#type-int) 0-based half-open
`[start, stop)` (supporting chromosomes larger than 2^30 bp even on 31-bit
`int` hosts and zero-length insertion points `[p, p)`). Construction and
extraction always require explicit naming of the coordinate convention
(`ZeroHalfOpen` vs `OneClosed`) to prevent off-by-one format mismatches.

## Contents

[Types](#types) &middot;
[Position Conversions](#position-conversions) &middot;
[Span Constructors &amp; Accessors](#span-constructors--accessors) &middot;
[Regions &amp; Text Formatting](#regions--text-formatting)

## Interface

<pre>
signature BIO_COORD =
sig
  datatype <a href="#type-strand">strand</a> =
      <a href="#con-plus">Plus</a>
    | <a href="#con-minus">Minus</a>
    | <a href="#con-unstranded">Unstranded</a>
  eqtype <a href="#type-pos">pos</a>
  eqtype <a href="#type-span">span</a>
  eqtype <a href="#type-region">region</a>
  val <a href="#val-posfromzero">posFromZero</a> : Int64.int -&gt; pos
  val <a href="#val-posfromone">posFromOne</a> : Int64.int -&gt; pos
  val <a href="#val-postozero">posToZero</a> : pos -&gt; Int64.int
  val <a href="#val-postoone">posToOne</a> : pos -&gt; Int64.int
  val <a href="#val-fromzerohalfopen">fromZeroHalfOpen</a> : {<a href="#fld-fromzerohalfopen.start">start</a> : Int64.int, <a href="#fld-fromzerohalfopen.stop">stop</a> : Int64.int} -&gt; span
  val <a href="#val-fromoneclosed">fromOneClosed</a> : {<a href="#fld-fromoneclosed.start">start</a> : Int64.int, <a href="#fld-fromoneclosed.stop">stop</a> : Int64.int} -&gt; span
  val <a href="#val-pointzero">pointZero</a> : Int64.int -&gt; span
  val <a href="#val-tozerohalfopen">toZeroHalfOpen</a> : span -&gt; {<a href="#fld-tozerohalfopen.start">start</a> : Int64.int, <a href="#fld-tozerohalfopen.stop">stop</a> : Int64.int}
  val <a href="#val-tooneclosed">toOneClosed</a> : span -&gt; {<a href="#fld-tooneclosed.start">start</a> : Int64.int, <a href="#fld-tooneclosed.stop">stop</a> : Int64.int} option
  val <a href="#val-spanlength">spanLength</a> : span -&gt; Int64.int
  val <a href="#val-isemptyspan">isEmptySpan</a> : span -&gt; bool
  val <a href="#val-spanoverlaps">spanOverlaps</a> : span * span -&gt; bool
  val <a href="#val-spancontains">spanContains</a> : span * span -&gt; bool
  val <a href="#val-spandistance">spanDistance</a> : span * span -&gt; Int64.int
  val <a href="#val-spanintersect">spanIntersect</a> : span * span -&gt; span option
  val <a href="#val-comparespan">compareSpan</a> : span * span -&gt; order
  val <a href="#val-makeregion">makeRegion</a> : {<a href="#fld-makeregion.chrom">chrom</a> : string, <a href="#fld-makeregion.span">span</a> : span, <a href="#fld-makeregion.strand">strand</a> : strand} -&gt; region
  val <a href="#val-regionchrom">regionChrom</a> : region -&gt; string
  val <a href="#val-regionspan">regionSpan</a> : region -&gt; span
  val <a href="#val-regionstrand">regionStrand</a> : region -&gt; strand
  val <a href="#val-regionlength">regionLength</a> : region -&gt; Int64.int
  val <a href="#val-regionoverlaps">regionOverlaps</a> : {<a href="#fld-regionoverlaps.strandaware">strandAware</a> : bool} -&gt; region * region -&gt; bool
  val <a href="#val-compareregion">compareRegion</a> : region * region -&gt; order
  val <a href="#val-parseregion">parseRegion</a> : string -&gt; {<a href="#fld-parseregion.chrom">chrom</a> : string, <a href="#fld-parseregion.span">span</a> : span option, <a href="#fld-parseregion.strand">strand</a> : strand}
  val <a href="#val-formatregion">formatRegion</a> : region -&gt; string
  val <a href="#val-strandtochar">strandToChar</a> : strand -&gt; char
  val <a href="#val-strandfromchar">strandFromChar</a> : char -&gt; strand
end
</pre>

## Types

### <a name="type-strand"></a>`strand`

```sml
datatype strand =
    Plus
  | Minus
  | Unstranded
```

Genomic strand orientation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-plus"></a>`Plus` |  | Forward / Watson `+` strand. |
| <a name="con-minus"></a>`Minus` |  | Reverse / Crick `-` strand. |
| <a name="con-unstranded"></a>`Unstranded` |  | Strand unknown or inapplicable (`.`). |

### <a name="type-pos"></a>`pos`

```sml
eqtype pos
```

Validated non-negative 0-based [`Int64.int`](../../basis/sig/INTEGER.md#type-int) coordinate.

### <a name="type-span"></a>`span`

```sml
eqtype span
```

Validated 0-based half-open interval `[start, stop)` with `0 <= start <= stop`.

### <a name="type-region"></a>`region`

```sml
eqtype region
```

Named genomic region pairing contig/chromosome `chrom`, [`span`](#type-span), and [`strand`](#type-strand).

## Position Conversions

### <a name="val-posfromzero"></a>`posFromZero`

```sml
val posFromZero : Int64.int -> pos
```

`posFromZero p` wraps 0-based coordinate `p >= 0`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` if `p < 0`.

### <a name="val-posfromone"></a>`posFromOne`

```sml
val posFromOne : Int64.int -> pos
```

`posFromOne p` converts 1-based coordinate `p >= 1` to internal 0-based `p - 1`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` if `p < 1`.

### <a name="val-postozero"></a>`posToZero`

```sml
val posToZero : pos -> Int64.int
```

`posToZero p` returns the 0-based [`Int64.int`](../../basis/sig/INTEGER.md#type-int) value of `p`.

### <a name="val-postoone"></a>`posToOne`

```sml
val posToOne : pos -> Int64.int
```

`posToOne p` returns the 1-based [`Int64.int`](../../basis/sig/INTEGER.md#type-int) value `posToZero p + 1`.

## Span Constructors &amp; Accessors

### <a name="val-fromzerohalfopen"></a>`fromZeroHalfOpen`

```sml
val fromZeroHalfOpen : {start : Int64.int, stop : Int64.int} -> span
```

`fromZeroHalfOpen {start, stop}` builds a validated `[start, stop)` span.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` if `start < 0` or `stop < start`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromzerohalfopen.start"></a>`start` | `Int64.int` |  |
| <a name="fld-fromzerohalfopen.stop"></a>`stop` | `Int64.int` |  |

### <a name="val-fromoneclosed"></a>`fromOneClosed`

```sml
val fromOneClosed : {start : Int64.int, stop : Int64.int} -> span
```

`fromOneClosed {start, stop}` converts 1-based closed `[start, stop]` into `[start - 1, stop)`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` if `start < 1` or `stop < start`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromoneclosed.start"></a>`start` | `Int64.int` |  |
| <a name="fld-fromoneclosed.stop"></a>`stop` | `Int64.int` |  |

### <a name="val-pointzero"></a>`pointZero`

```sml
val pointZero : Int64.int -> span
```

`pointZero p` creates a zero-length insertion span `[p, p)` at 0-based offset `p`.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` if `p < 0`.

### <a name="val-tozerohalfopen"></a>`toZeroHalfOpen`

```sml
val toZeroHalfOpen : span -> {start : Int64.int, stop : Int64.int}
```

`toZeroHalfOpen s` returns `{start, stop}` in 0-based half-open coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tozerohalfopen.start"></a>`start` | `Int64.int` |  |
| <a name="fld-tozerohalfopen.stop"></a>`stop` | `Int64.int` |  |

### <a name="val-tooneclosed"></a>`toOneClosed`

```sml
val toOneClosed : span -> {start : Int64.int, stop : Int64.int} option
```

`toOneClosed s` returns `SOME {start, stop}` in 1-based closed coordinates, or `NONE` if `s` has zero length.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tooneclosed.start"></a>`start` | `Int64.int` |  |
| <a name="fld-tooneclosed.stop"></a>`stop` | `Int64.int` |  |

### <a name="val-spanlength"></a>`spanLength`

```sml
val spanLength : span -> Int64.int
```

`spanLength s` returns `stop - start >= 0`.

### <a name="val-isemptyspan"></a>`isEmptySpan`

```sml
val isEmptySpan : span -> bool
```

`isEmptySpan s` is `true` iff `spanLength s = 0`.

### <a name="val-spanoverlaps"></a>`spanOverlaps`

```sml
val spanOverlaps : span * span -> bool
```

`spanOverlaps (a, b)` is `true` iff `a` and `b` share at least one base (or coincide for zero-length points).

### <a name="val-spancontains"></a>`spanContains`

```sml
val spanContains : span * span -> bool
```

`spanContains (outer, inner)` is `true` iff `outer` encloses `inner`.

### <a name="val-spandistance"></a>`spanDistance`

```sml
val spanDistance : span * span -> Int64.int
```

`spanDistance (a, b)` returns `0` when overlapping/adjacent or the positive gap bases between `a` and `b`.

### <a name="val-spanintersect"></a>`spanIntersect`

```sml
val spanIntersect : span * span -> span option
```

`spanIntersect (a, b)` returns the intersection span when `a` and `b` overlap, or `NONE`.

### <a name="val-comparespan"></a>`compareSpan`

```sml
val compareSpan : span * span -> order
```

`compareSpan (a, b)` compares `a` and `b` lexicographically by `(start, stop)`.

## Regions &amp; Text Formatting

### <a name="val-makeregion"></a>`makeRegion`

```sml
val makeRegion : {chrom : string, span : span, strand : strand} -> region
```

`makeRegion {chrom, span, strand}` constructs a validated genomic region.

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` if `chrom` is empty.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeregion.chrom"></a>`chrom` | `string` |  |
| <a name="fld-makeregion.span"></a>`span` | `span` |  |
| <a name="fld-makeregion.strand"></a>`strand` | `strand` |  |

### <a name="val-regionchrom"></a>`regionChrom`

```sml
val regionChrom : region -> string
```

`regionChrom r` returns the chromosome or contig name of `r`.

### <a name="val-regionspan"></a>`regionSpan`

```sml
val regionSpan : region -> span
```

`regionSpan r` returns the [`span`](#type-span) of `r`.

### <a name="val-regionstrand"></a>`regionStrand`

```sml
val regionStrand : region -> strand
```

`regionStrand r` returns the [`strand`](#type-strand) of `r`.

### <a name="val-regionlength"></a>`regionLength`

```sml
val regionLength : region -> Int64.int
```

`regionLength r` returns `spanLength (regionSpan r)`.

### <a name="val-regionoverlaps"></a>`regionOverlaps`

```sml
val regionOverlaps : {strandAware : bool} -> region * region -> bool
```

`regionOverlaps {strandAware} (a, b)` checks whether `a` and `b` overlap on the same contig (and strand if `strandAware`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-regionoverlaps.strandaware"></a>`strandAware` | `bool` |  |

### <a name="val-compareregion"></a>`compareRegion`

```sml
val compareRegion : region * region -> order
```

`compareRegion (a, b)` orders regions by `(chrom, span, strand)`.

### <a name="val-parseregion"></a>`parseRegion`

```sml
val parseRegion : string -> {chrom : string, span : span option, strand : strand}
```

`parseRegion s` parses HTSlib 1-based closed region strings (`"chr1"`, `"chr1:100-200"`, `"chr1:100"`, `"chr1:100-200:+"`).

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` on malformed region syntax.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parseregion.chrom"></a>`chrom` | `string` |  |
| <a name="fld-parseregion.span"></a>`span` | `span option` |  |
| <a name="fld-parseregion.strand"></a>`strand` | `strand` |  |

### <a name="val-formatregion"></a>`formatRegion`

```sml
val formatRegion : region -> string
```

`formatRegion r` formats `r` as a 1-based closed HTSlib region string (`"chr1:100-200"`).

### <a name="val-strandtochar"></a>`strandToChar`

```sml
val strandToChar : strand -> char
```

`strandToChar s` maps [`Plus`](#con-plus) to \#"+" , [`Minus`](#con-minus) to \#"-", and [`Unstranded`](#con-unstranded) to \#".".

### <a name="val-strandfromchar"></a>`strandFromChar`

```sml
val strandFromChar : char -> strand
```

`strandFromChar c` parses \#"+", \#"-", or \#"." into a [`strand`](#type-strand).

**Raises** [`BioError.BioError`](../sig/BIO_ERROR.md#exn-bioerror) with `Coordinate` on any other character.

---

<sub>Generated by runedoc from lib/bio/bio\_coord\_sig.sml; do not edit.</sub>
