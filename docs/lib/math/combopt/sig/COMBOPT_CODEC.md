# signature COMBOPT_CODEC

[Combinatorial Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **COMBOPT_CODEC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/math/combopt/combopt\_codec\_sig.sml](../../../../../lib/math/combopt/combopt_codec_sig.sml) |

## Synopsis

```sml
signature COMBOPT_CODEC
structure CombOptCodec :> COMBOPT_CODEC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CombOptCodec`](../str/CombOptCodec.md) | Pure string benchmark parsers and formatters for combinatorial OR formats. | [lib/math/combopt/combopt\_codec.sml](../../../../../lib/math/combopt/combopt_codec.sml) |

Pure string benchmark parsers and formatters for combinatorial OR formats.

Zero file I/O: parses and formats Beasley OR-Library and Italian Railway
Set Cover, Vector Bin Packing (VBP), 2D Bin Packing (2D-BP), Taillard and
OR-Library JSSP, Brandimarte FJSSP, PSPLIB, Patterson, ProGenMax RCPSP,
and QAPLIB text directly from SML `string` values while enforcing
[`CombOptLimits.t`](../sig/COMBOPT_LIMITS.md#type-t) pre-allocation caps.

**Equivalents** Google OR-Tools v10.0 `ortools/set_cover/set_cover_reader`,
`ortools/packing/vector_bin_packing_parser`, `binpacking_2d_parser`,
`ortools/scheduling/jobshop_scheduling_parser`, `rcpsp_parser`, and
`ortools/util/qap_reader`.

## Contents

[Set Cover (Beasley OR-Library &amp; Rail)](#set-cover-beasley-or-library--rail) &middot;
[Bin Packing (VBP &amp; 2D-BP)](#bin-packing-vbp--2d-bp) &middot;
[Scheduling (JSSP, FJSSP, PSPLIB, Patterson, ProGenMax)](#scheduling-jssp-fjssp-psplib-patterson-progenmax) &middot;
[Quadratic Assignment (QAPLIB)](#quadratic-assignment-qaplib)

## Interface

<pre>
signature COMBOPT_CODEC =
sig
  val <a href="#val-parsesetcoverorlib">parseSetCoverOrlib</a> : CombOptLimits.t -&gt; string -&gt; SetCover.model
  val <a href="#val-formatsetcoverorlib">formatSetCoverOrlib</a> : SetCover.model -&gt; string
  val <a href="#val-parsesetcoverrail">parseSetCoverRail</a> : CombOptLimits.t -&gt; string -&gt; SetCover.model
  val <a href="#val-formatsetcoverrail">formatSetCoverRail</a> : SetCover.model -&gt; string
  val <a href="#val-parsevbp">parseVbp</a> : CombOptLimits.t -&gt; string -&gt; BinPack.vbp_problem
  val <a href="#val-formatvbp">formatVbp</a> : BinPack.vbp_problem -&gt; string
  val <a href="#val-parsepack2d">parsePack2d</a> : CombOptLimits.t -&gt; int -&gt; string -&gt; BinPack.pack2d_problem
  val <a href="#val-formatpack2d">formatPack2d</a> : BinPack.pack2d_problem -&gt; string
  val <a href="#val-parsejssp">parseJssp</a> : CombOptLimits.t -&gt; string -&gt; Schedule.jssp_problem
  val <a href="#val-formatjssp">formatJssp</a> : Schedule.jssp_problem -&gt; string
  val <a href="#val-parsefjssp">parseFjssp</a> : CombOptLimits.t -&gt; string -&gt; Schedule.jssp_problem
  val <a href="#val-formatfjssp">formatFjssp</a> : Schedule.jssp_problem -&gt; string
  val <a href="#val-parsercpsppsplib">parseRcpspPsplib</a> : CombOptLimits.t -&gt; string -&gt; Schedule.rcpsp_problem
  val <a href="#val-formatrcpsppsplib">formatRcpspPsplib</a> : Schedule.rcpsp_problem -&gt; string
  val <a href="#val-parsercpsppatterson">parseRcpspPatterson</a> : CombOptLimits.t -&gt; string -&gt; Schedule.rcpsp_problem
  val <a href="#val-formatrcpsppatterson">formatRcpspPatterson</a> : Schedule.rcpsp_problem -&gt; string
  val <a href="#val-parsercpspprogenmax">parseRcpspProgenMax</a> : CombOptLimits.t -&gt; string -&gt; Schedule.rcpsp_problem
  val <a href="#val-parseqap">parseQap</a> : CombOptLimits.t -&gt; string -&gt; Qap.problem
  val <a href="#val-formatqap">formatQap</a> : Qap.problem -&gt; string
end
</pre>

## Set Cover (Beasley OR-Library &amp; Rail)

### <a name="val-parsesetcoverorlib"></a>`parseSetCoverOrlib`

```sml
val parseSetCoverOrlib : CombOptLimits.t -> string -> SetCover.model
```

`parseSetCoverOrlib lim text` parses a Beasley OR-Library row-based set cover string bounded by `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`CodecError`, `InvalidModel`, or `LimitExceeded`).

### <a name="val-formatsetcoverorlib"></a>`formatSetCoverOrlib`

```sml
val formatSetCoverOrlib : SetCover.model -> string
```

`formatSetCoverOrlib m` formats set cover model `m` in Beasley OR-Library text format.

### <a name="val-parsesetcoverrail"></a>`parseSetCoverRail`

```sml
val parseSetCoverRail : CombOptLimits.t -> string -> SetCover.model
```

`parseSetCoverRail lim text` parses an Italian Railway column-based set cover string bounded by `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`CodecError`, `InvalidModel`, or `LimitExceeded`).

### <a name="val-formatsetcoverrail"></a>`formatSetCoverRail`

```sml
val formatSetCoverRail : SetCover.model -> string
```

`formatSetCoverRail m` formats set cover model `m` in Italian Railway (Rail) text format.

## Bin Packing (VBP &amp; 2D-BP)

### <a name="val-parsevbp"></a>`parseVbp`

```sml
val parseVbp : CombOptLimits.t -> string -> BinPack.vbp_problem
```

`parseVbp lim text` parses a Vector Bin Packing (VBP) benchmark string bounded by `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`CodecError`, `InvalidModel`, or `LimitExceeded`).

### <a name="val-formatvbp"></a>`formatVbp`

```sml
val formatVbp : BinPack.vbp_problem -> string
```

`formatVbp prob` formats vector bin packing problem `prob` in canonical VBP text format.

### <a name="val-parsepack2d"></a>`parsePack2d`

```sml
val parsePack2d : CombOptLimits.t -> int -> string -> BinPack.pack2d_problem
```

`parsePack2d lim instance text` parses 1-based instance `instance` from UNIBO 2D-BP text bounded by `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`CodecError`, `InvalidModel`, or `LimitExceeded`).

### <a name="val-formatpack2d"></a>`formatPack2d`

```sml
val formatPack2d : BinPack.pack2d_problem -> string
```

`formatPack2d prob` formats 2D bin packing problem `prob` as a single UNIBO 2D-BP instance.

## Scheduling (JSSP, FJSSP, PSPLIB, Patterson, ProGenMax)

### <a name="val-parsejssp"></a>`parseJssp`

```sml
val parseJssp : CombOptLimits.t -> string -> Schedule.jssp_problem
```

`parseJssp lim text` parses an OR-Library, Taillard, SDST, or JET JSSP string bounded by `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`CodecError`, `InvalidModel`, or `LimitExceeded`).

### <a name="val-formatjssp"></a>`formatJssp`

```sml
val formatJssp : Schedule.jssp_problem -> string
```

`formatJssp prob` formats standard single-mode JSSP `prob` in OR-Library text format.

### <a name="val-parsefjssp"></a>`parseFjssp`

```sml
val parseFjssp : CombOptLimits.t -> string -> Schedule.jssp_problem
```

`parseFjssp lim text` parses a Brandimarte Flexible Job-Shop (`.fjs`) string bounded by `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`CodecError`, `InvalidModel`, or `LimitExceeded`).

### <a name="val-formatfjssp"></a>`formatFjssp`

```sml
val formatFjssp : Schedule.jssp_problem -> string
```

`formatFjssp prob` formats flexible job-shop `prob` in Brandimarte `.fjs` text format.

### <a name="val-parsercpsppsplib"></a>`parseRcpspPsplib`

```sml
val parseRcpspPsplib : CombOptLimits.t -> string -> Schedule.rcpsp_problem
```

`parseRcpspPsplib lim text` parses a single- or multi-mode PSPLIB (`.sm`/`.mm`) string bounded by `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`CodecError`, `InvalidModel`, `CyclicGraph`, or `LimitExceeded`).

### <a name="val-formatrcpsppsplib"></a>`formatRcpspPsplib`

```sml
val formatRcpspPsplib : Schedule.rcpsp_problem -> string
```

`formatRcpspPsplib prob` formats RCPSP problem `prob` in PSPLIB text format.

### <a name="val-parsercpsppatterson"></a>`parseRcpspPatterson`

```sml
val parseRcpspPatterson : CombOptLimits.t -> string -> Schedule.rcpsp_problem
```

`parseRcpspPatterson lim text` parses a Patterson (`.rcp`) RCPSP string bounded by `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`CodecError`, `InvalidModel`, `CyclicGraph`, or `LimitExceeded`).

### <a name="val-formatrcpsppatterson"></a>`formatRcpspPatterson`

```sml
val formatRcpspPatterson : Schedule.rcpsp_problem -> string
```

`formatRcpspPatterson prob` formats single-mode renewable RCPSP `prob` in Patterson text format.

### <a name="val-parsercpspprogenmax"></a>`parseRcpspProgenMax`

```sml
val parseRcpspProgenMax : CombOptLimits.t -> string -> Schedule.rcpsp_problem
```

`parseRcpspProgenMax lim text` parses a ProGen/max (`.sch`) RCPSP/max, RIP/max, or CP string bounded by `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`CodecError`, `InvalidModel`, `CyclicGraph`, or `LimitExceeded`).

## Quadratic Assignment (QAPLIB)

### <a name="val-parseqap"></a>`parseQap`

```sml
val parseQap : CombOptLimits.t -> string -> Qap.problem
```

`parseQap lim text` parses a QAPLIB (`.dat`) instance string bounded by `lim`.

**Raises** [`CombOptError.Error`](../sig/COMBOPT_ERROR.md#exn-error) (`CodecError`, `InvalidModel`, or `LimitExceeded`).

### <a name="val-formatqap"></a>`formatQap`

```sml
val formatQap : Qap.problem -> string
```

`formatQap prob` formats QAP problem `prob` in canonical QAPLIB text format.

## See also

[`SET_COVER`](../sig/SET_COVER.md), [`BIN_PACK`](../sig/BIN_PACK.md), [`SCHEDULE`](../sig/SCHEDULE.md), [`QAP`](../sig/QAP.md), [`COMBOPT_LIMITS`](../sig/COMBOPT_LIMITS.md)

---

<sub>Generated by runedoc from lib/math/combopt/combopt\_codec\_sig.sml; do not edit.</sub>
