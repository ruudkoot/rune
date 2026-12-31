# signature COMBOPT_IO

[Combinatorial OR File and Protobuf I/O](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **COMBOPT_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 32 of 32 entries documented |
| Tests | not listed |
| Source | [lib/math/combopt/io/combopt\_io\_sig.sml](../../../../../lib/math/combopt/io/combopt_io_sig.sml) |

## Synopsis

```sml
signature COMBOPT_IO
structure CombOptIo :> COMBOPT_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CombOptIo`](../str/CombOptIo.md) | Bounded plain and Gzip file readers and atomic writers for combinatorial OR. | [lib/math/combopt/io/combopt\_io.sml](../../../../../lib/math/combopt/io/combopt_io.sml) |

Bounded plain and Gzip file readers and atomic writers for combinatorial OR.

Delegates text parsing to [`CombOptCodec`](../../combopt/str/CombOptCodec.md) and binary wire serialization to
[`CombOptProto`](../str/CombOptProto.md), strictly enforcing `#maxBytes` on both compressed and
decompressed streams.

**Equivalents** `RoutingIo`; `OptIo`; Google OR-Tools file loaders for
Set Cover, Packing, Scheduling, and QAPLIB.

## Contents

[Set Cover](#set-cover) &middot;
[Bin Packing](#bin-packing) &middot;
[Scheduling](#scheduling) &middot;
[Quadratic Assignment (QAPLIB)](#quadratic-assignment-qaplib)

## Interface

<pre>
signature COMBOPT_IO =
sig
  val <a href="#val-readsetcoverorlib">readSetCoverOrlib</a> : CombOptLimits.t -&gt; string -&gt; SetCover.model
  val <a href="#val-writesetcoverorlib">writeSetCoverOrlib</a> : {<a href="#fld-writesetcoverorlib.compress">compress</a> : bool} -&gt; string * SetCover.model -&gt; unit
  val <a href="#val-readsetcoverrail">readSetCoverRail</a> : CombOptLimits.t -&gt; string -&gt; SetCover.model
  val <a href="#val-writesetcoverrail">writeSetCoverRail</a> : {<a href="#fld-writesetcoverrail.compress">compress</a> : bool} -&gt; string * SetCover.model -&gt; unit
  val <a href="#val-readsetcoverproto">readSetCoverProto</a> : CombOptLimits.t -&gt; string -&gt; SetCover.model
  val <a href="#val-writesetcoverproto">writeSetCoverProto</a> : {<a href="#fld-writesetcoverproto.compress">compress</a> : bool} -&gt; string * SetCover.model -&gt; unit
  val <a href="#val-readsetcoversolutionproto">readSetCoverSolutionProto</a> : CombOptLimits.t -&gt; string -&gt; SetCover.solution
  val <a href="#val-writesetcoversolutionproto">writeSetCoverSolutionProto</a> : {<a href="#fld-writesetcoversolutionproto.compress">compress</a> : bool} -&gt; string * string * SetCover.solution -&gt; unit
  val <a href="#val-readvbp">readVbp</a> : CombOptLimits.t -&gt; string -&gt; BinPack.vbp_problem
  val <a href="#val-writevbp">writeVbp</a> : {<a href="#fld-writevbp.compress">compress</a> : bool} -&gt; string * BinPack.vbp_problem -&gt; unit
  val <a href="#val-readvbpproto">readVbpProto</a> : CombOptLimits.t -&gt; string -&gt; BinPack.vbp_problem
  val <a href="#val-writevbpproto">writeVbpProto</a> : {<a href="#fld-writevbpproto.compress">compress</a> : bool} -&gt; string * BinPack.vbp_problem -&gt; unit
  val <a href="#val-readpack2d">readPack2d</a> : CombOptLimits.t -&gt; int -&gt; string -&gt; BinPack.pack2d_problem
  val <a href="#val-writepack2d">writePack2d</a> : {<a href="#fld-writepack2d.compress">compress</a> : bool} -&gt; string * BinPack.pack2d_problem -&gt; unit
  val <a href="#val-readpack2dproto">readPack2dProto</a> : CombOptLimits.t -&gt; string -&gt; BinPack.pack2d_problem
  val <a href="#val-writepack2dproto">writePack2dProto</a> : {<a href="#fld-writepack2dproto.compress">compress</a> : bool} -&gt; string * BinPack.pack2d_problem -&gt; unit
  val <a href="#val-readjssp">readJssp</a> : CombOptLimits.t -&gt; string -&gt; Schedule.jssp_problem
  val <a href="#val-writejssp">writeJssp</a> : {<a href="#fld-writejssp.compress">compress</a> : bool} -&gt; string * Schedule.jssp_problem -&gt; unit
  val <a href="#val-readfjssp">readFjssp</a> : CombOptLimits.t -&gt; string -&gt; Schedule.jssp_problem
  val <a href="#val-writefjssp">writeFjssp</a> : {<a href="#fld-writefjssp.compress">compress</a> : bool} -&gt; string * Schedule.jssp_problem -&gt; unit
  val <a href="#val-readjsspproto">readJsspProto</a> : CombOptLimits.t -&gt; string -&gt; Schedule.jssp_problem
  val <a href="#val-writejsspproto">writeJsspProto</a> : {<a href="#fld-writejsspproto.compress">compress</a> : bool} -&gt; string * Schedule.jssp_problem -&gt; unit
  val <a href="#val-readrcpsppsplib">readRcpspPsplib</a> : CombOptLimits.t -&gt; string -&gt; Schedule.rcpsp_problem
  val <a href="#val-readrcpsppatterson">readRcpspPatterson</a> : CombOptLimits.t -&gt; string -&gt; Schedule.rcpsp_problem
  val <a href="#val-readrcpspprogenmax">readRcpspProgenMax</a> : CombOptLimits.t -&gt; string -&gt; Schedule.rcpsp_problem
  val <a href="#val-writercpsppatterson">writeRcpspPatterson</a> : {<a href="#fld-writercpsppatterson.compress">compress</a> : bool} -&gt; string * Schedule.rcpsp_problem -&gt; unit
  val <a href="#val-readrcpspproto">readRcpspProto</a> : CombOptLimits.t -&gt; string -&gt; Schedule.rcpsp_problem
  val <a href="#val-writercpspproto">writeRcpspProto</a> : {<a href="#fld-writercpspproto.compress">compress</a> : bool} -&gt; string * Schedule.rcpsp_problem -&gt; unit
  val <a href="#val-readcourseproto">readCourseProto</a> : CombOptLimits.t -&gt; string -&gt; Schedule.course_problem
  val <a href="#val-writecourseproto">writeCourseProto</a> : {<a href="#fld-writecourseproto.compress">compress</a> : bool} -&gt; string * Schedule.course_problem -&gt; unit
  val <a href="#val-readqap">readQap</a> : CombOptLimits.t -&gt; string -&gt; Qap.problem
  val <a href="#val-writeqap">writeQap</a> : {<a href="#fld-writeqap.compress">compress</a> : bool} -&gt; string * Qap.problem -&gt; unit
end
</pre>

## Set Cover

### <a name="val-readsetcoverorlib"></a>`readSetCoverOrlib`

```sml
val readSetCoverOrlib : CombOptLimits.t -> string -> SetCover.model
```

`readSetCoverOrlib lim path` reads a plain or `.gz` Beasley OR-Library set cover file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit, codec, or model validation failures.

### <a name="val-writesetcoverorlib"></a>`writeSetCoverOrlib`

```sml
val writeSetCoverOrlib : {compress : bool} -> string * SetCover.model -> unit
```

`writeSetCoverOrlib {compress} (path, m)` atomically writes `m` in Beasley OR-Library format.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesetcoverorlib.compress"></a>`compress` | `bool` |  |

### <a name="val-readsetcoverrail"></a>`readSetCoverRail`

```sml
val readSetCoverRail : CombOptLimits.t -> string -> SetCover.model
```

`readSetCoverRail lim path` reads a plain or `.gz` Italian Railway set cover file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit, codec, or model validation failures.

### <a name="val-writesetcoverrail"></a>`writeSetCoverRail`

```sml
val writeSetCoverRail : {compress : bool} -> string * SetCover.model -> unit
```

`writeSetCoverRail {compress} (path, m)` atomically writes `m` in Rail format.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesetcoverrail.compress"></a>`compress` | `bool` |  |

### <a name="val-readsetcoverproto"></a>`readSetCoverProto`

```sml
val readSetCoverProto : CombOptLimits.t -> string -> SetCover.model
```

`readSetCoverProto lim path` reads a plain or `.gz` SetCoverProto binary file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or protobuf decode failures.

### <a name="val-writesetcoverproto"></a>`writeSetCoverProto`

```sml
val writeSetCoverProto : {compress : bool} -> string * SetCover.model -> unit
```

`writeSetCoverProto {compress} (path, m)` atomically writes `m` as SetCoverProto binary bytes.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on protobuf encode failures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesetcoverproto.compress"></a>`compress` | `bool` |  |

### <a name="val-readsetcoversolutionproto"></a>`readSetCoverSolutionProto`

```sml
val readSetCoverSolutionProto : CombOptLimits.t -> string -> SetCover.solution
```

`readSetCoverSolutionProto lim path` reads a plain or `.gz` SetCoverSolutionResponse binary file.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or protobuf decode failures.

### <a name="val-writesetcoversolutionproto"></a>`writeSetCoverSolutionProto`

```sml
val writeSetCoverSolutionProto : {compress : bool} -> string * string * SetCover.solution -> unit
```

`writeSetCoverSolutionProto {compress} (path, name, sol)` atomically writes a SetCoverSolutionResponse file.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on protobuf encode failures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesetcoversolutionproto.compress"></a>`compress` | `bool` |  |

## Bin Packing

### <a name="val-readvbp"></a>`readVbp`

```sml
val readVbp : CombOptLimits.t -> string -> BinPack.vbp_problem
```

`readVbp lim path` reads a plain or `.gz` VBP benchmark file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or codec failures.

### <a name="val-writevbp"></a>`writeVbp`

```sml
val writeVbp : {compress : bool} -> string * BinPack.vbp_problem -> unit
```

`writeVbp {compress} (path, prob)` atomically writes `prob` in canonical VBP text format.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writevbp.compress"></a>`compress` | `bool` |  |

### <a name="val-readvbpproto"></a>`readVbpProto`

```sml
val readVbpProto : CombOptLimits.t -> string -> BinPack.vbp_problem
```

`readVbpProto lim path` reads a plain or `.gz` VectorBinPackingProblem binary file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or protobuf decode failures.

### <a name="val-writevbpproto"></a>`writeVbpProto`

```sml
val writeVbpProto : {compress : bool} -> string * BinPack.vbp_problem -> unit
```

`writeVbpProto {compress} (path, prob)` atomically writes `prob` as VectorBinPackingProblem binary bytes.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on protobuf encode failures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writevbpproto.compress"></a>`compress` | `bool` |  |

### <a name="val-readpack2d"></a>`readPack2d`

```sml
val readPack2d : CombOptLimits.t -> int -> string -> BinPack.pack2d_problem
```

`readPack2d lim instance path` reads 1-based `instance` from a plain or `.gz` UNIBO 2D-BP file.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or codec failures.

### <a name="val-writepack2d"></a>`writePack2d`

```sml
val writePack2d : {compress : bool} -> string * BinPack.pack2d_problem -> unit
```

`writePack2d {compress} (path, prob)` atomically writes `prob` in UNIBO 2D-BP text format.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writepack2d.compress"></a>`compress` | `bool` |  |

### <a name="val-readpack2dproto"></a>`readPack2dProto`

```sml
val readPack2dProto : CombOptLimits.t -> string -> BinPack.pack2d_problem
```

`readPack2dProto lim path` reads a plain or `.gz` MultipleDimensionsBinPackingProblem binary file.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or protobuf decode failures.

### <a name="val-writepack2dproto"></a>`writePack2dProto`

```sml
val writePack2dProto : {compress : bool} -> string * BinPack.pack2d_problem -> unit
```

`writePack2dProto {compress} (path, prob)` atomically writes `prob` as binary Protobuf bytes.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on protobuf encode failures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writepack2dproto.compress"></a>`compress` | `bool` |  |

## Scheduling

### <a name="val-readjssp"></a>`readJssp`

```sml
val readJssp : CombOptLimits.t -> string -> Schedule.jssp_problem
```

`readJssp lim path` reads a plain or `.gz` OR-Library, Taillard, SDST, or JET JSSP file.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or codec failures.

### <a name="val-writejssp"></a>`writeJssp`

```sml
val writeJssp : {compress : bool} -> string * Schedule.jssp_problem -> unit
```

`writeJssp {compress} (path, prob)` atomically writes `prob` in OR-Library JSSP text format.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writejssp.compress"></a>`compress` | `bool` |  |

### <a name="val-readfjssp"></a>`readFjssp`

```sml
val readFjssp : CombOptLimits.t -> string -> Schedule.jssp_problem
```

`readFjssp lim path` reads a plain or `.gz` Brandimarte FJSSP file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or codec failures.

### <a name="val-writefjssp"></a>`writeFjssp`

```sml
val writeFjssp : {compress : bool} -> string * Schedule.jssp_problem -> unit
```

`writeFjssp {compress} (path, prob)` atomically writes `prob` in Brandimarte FJSSP text format.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writefjssp.compress"></a>`compress` | `bool` |  |

### <a name="val-readjsspproto"></a>`readJsspProto`

```sml
val readJsspProto : CombOptLimits.t -> string -> Schedule.jssp_problem
```

`readJsspProto lim path` reads a plain or `.gz` JsspInputProblem binary file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or protobuf decode failures.

### <a name="val-writejsspproto"></a>`writeJsspProto`

```sml
val writeJsspProto : {compress : bool} -> string * Schedule.jssp_problem -> unit
```

`writeJsspProto {compress} (path, prob)` atomically writes `prob` as JsspInputProblem binary bytes.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on protobuf encode failures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writejsspproto.compress"></a>`compress` | `bool` |  |

### <a name="val-readrcpsppsplib"></a>`readRcpspPsplib`

```sml
val readRcpspPsplib : CombOptLimits.t -> string -> Schedule.rcpsp_problem
```

`readRcpspPsplib lim path` reads a plain or `.gz` PSPLIB RCPSP file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit, cycle, or codec failures.

### <a name="val-readrcpsppatterson"></a>`readRcpspPatterson`

```sml
val readRcpspPatterson : CombOptLimits.t -> string -> Schedule.rcpsp_problem
```

`readRcpspPatterson lim path` reads a plain or `.gz` Patterson RCPSP file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit, cycle, or codec failures.

### <a name="val-readrcpspprogenmax"></a>`readRcpspProgenMax`

```sml
val readRcpspProgenMax : CombOptLimits.t -> string -> Schedule.rcpsp_problem
```

`readRcpspProgenMax lim path` reads a plain or `.gz` ProGen/max RCPSP file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit, cycle, or codec failures.

### <a name="val-writercpsppatterson"></a>`writeRcpspPatterson`

```sml
val writeRcpspPatterson : {compress : bool} -> string * Schedule.rcpsp_problem -> unit
```

`writeRcpspPatterson {compress} (path, prob)` atomically writes `prob` in Patterson text format.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writercpsppatterson.compress"></a>`compress` | `bool` |  |

### <a name="val-readrcpspproto"></a>`readRcpspProto`

```sml
val readRcpspProto : CombOptLimits.t -> string -> Schedule.rcpsp_problem
```

`readRcpspProto lim path` reads a plain or `.gz` RcpspProblem binary file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or protobuf decode failures.

### <a name="val-writercpspproto"></a>`writeRcpspProto`

```sml
val writeRcpspProto : {compress : bool} -> string * Schedule.rcpsp_problem -> unit
```

`writeRcpspProto {compress} (path, prob)` atomically writes `prob` as RcpspProblem binary bytes.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on protobuf encode failures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writercpspproto.compress"></a>`compress` | `bool` |  |

### <a name="val-readcourseproto"></a>`readCourseProto`

```sml
val readCourseProto : CombOptLimits.t -> string -> Schedule.course_problem
```

`readCourseProto lim path` reads a plain or `.gz` CourseSchedulingModel binary file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or protobuf decode failures.

### <a name="val-writecourseproto"></a>`writeCourseProto`

```sml
val writeCourseProto : {compress : bool} -> string * Schedule.course_problem -> unit
```

`writeCourseProto {compress} (path, prob)` atomically writes `prob` as CourseSchedulingModel binary bytes.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on protobuf encode failures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writecourseproto.compress"></a>`compress` | `bool` |  |

## Quadratic Assignment (QAPLIB)

### <a name="val-readqap"></a>`readQap`

```sml
val readQap : CombOptLimits.t -> string -> Qap.problem
```

`readQap lim path` reads a plain or `.gz` QAPLIB file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) on limit or codec failures.

### <a name="val-writeqap"></a>`writeQap`

```sml
val writeQap : {compress : bool} -> string * Qap.problem -> unit
```

`writeQap {compress} (path, prob)` atomically writes `prob` in QAPLIB text format.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writeqap.compress"></a>`compress` | `bool` |  |

## See also

`COMBOPT_CODEC`, [`COMBOPT_PROTO`](../sig/COMBOPT_PROTO.md), `COMBOPT_LIMITS`, `COMBOPT_ERROR`

---

<sub>Generated by runedoc from lib/math/combopt/io/combopt\_io\_sig.sml; do not edit.</sub>
