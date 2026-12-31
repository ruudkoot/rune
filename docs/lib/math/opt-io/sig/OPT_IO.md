# signature OPT_IO

[Optimization Problem File I/O and Protobuf Codecs](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/io/opt\_io\_sig.sml](../../../../../lib/math/opt/io/opt_io_sig.sml) |

## Synopsis

```sml
signature OPT_IO
structure OptIo :> OPT_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptIo`](../str/OptIo.md) | Bounded plain and Gzip-compressed file readers and atomic writers for MPS, QPS, CPLEX `.lp`/`.sol`, SDPA, compact binary snapshots, and OR-Tools `MPModelProto` files. | [lib/math/opt/io/opt\_io.sml](../../../../../lib/math/opt/io/opt_io.sml) |

Bounded plain and Gzip-compressed file readers and atomic writers for MPS,
QPS, CPLEX `.lp`/`.sol`, SDPA, binary snapshots, `MPModelProto`, and MathOpt.

Enforces `#maxBytes` limits on both compressed and decompressed payloads,
delegating all parsing and serialization strictly to [`OptCodec`](../../opt/str/OptCodec.md) and
[`OptProto`](../str/OptProto.md).

**Equivalents** Google OR-Tools `lp_parser`/`sol_reader`/`MPModelProto`/MathOpt
`ModelProto`/`SolveResultProto` file I/O; NAG Mark 31.1 `E04`
(`e04sa`/`e04sb`); Netlib `.mps.gz`, Maros-Meszaros `.qps.gz`, CPLEX
`.lp.gz`, SDPA `.dat-s.gz` loaders.

## Interface

<pre>
signature OPT_IO =
sig
  val <a href="#val-readmps">readMps</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-writemps">writeMps</a> : {<a href="#fld-writemps.compress">compress</a> : bool} -&gt; string * OptModel.t -&gt; unit
  val <a href="#val-readqps">readQps</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-writeqps">writeQps</a> : {<a href="#fld-writeqps.compress">compress</a> : bool} -&gt; string * OptModel.t -&gt; unit
  val <a href="#val-readlp">readLp</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-writelp">writeLp</a> : {<a href="#fld-writelp.compress">compress</a> : bool} -&gt; string * OptModel.t -&gt; unit
  val <a href="#val-readsol">readSol</a> : OptLimits.t -&gt; string -&gt; {<a href="#fld-readsol.objval">objVal</a> : real option, <a href="#fld-readsol.values">values</a> : (string * real) list}
  val <a href="#val-writesol">writeSol</a> : {<a href="#fld-writesol.compress">compress</a> : bool} -&gt; string * {objVal : real option, values : (string * real) list} -&gt; unit
  val <a href="#val-readmpmodelproto">readMpModelProto</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-writempmodelproto">writeMpModelProto</a> : {<a href="#fld-writempmodelproto.compress">compress</a> : bool} -&gt; string * OptModel.t -&gt; unit
  val <a href="#val-readmathoptmodelproto">readMathOptModelProto</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-writemathoptmodelproto">writeMathOptModelProto</a> : {<a href="#fld-writemathoptmodelproto.compress">compress</a> : bool} -&gt; string * OptModel.t -&gt; unit
  val <a href="#val-readmathoptresultproto">readMathOptResultProto</a> : OptLimits.t -&gt; string -&gt; OptProto.mathopt_result
  val <a href="#val-writemathoptresultproto">writeMathOptResultProto</a> : {<a href="#fld-writemathoptresultproto.compress">compress</a> : bool} -&gt; string * OptProto.mathopt_result -&gt; unit
  val <a href="#val-readsdpa">readSdpa</a> : OptLimits.t -&gt; string -&gt; OptSdp.problem
  val <a href="#val-writesdpa">writeSdpa</a> : {<a href="#fld-writesdpa.compress">compress</a> : bool} -&gt; string * OptSdp.problem -&gt; unit
  val <a href="#val-readbinary">readBinary</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-writebinary">writeBinary</a> : {<a href="#fld-writebinary.compress">compress</a> : bool} -&gt; string * OptModel.t -&gt; unit
  val <a href="#val-readauto">readAuto</a> : OptLimits.t -&gt; string -&gt; OptModel.t
end
</pre>

### <a name="val-readmps"></a>`readMps`

```sml
val readMps : OptLimits.t -> string -> OptModel.t
```

`readMps lim path` reads a plain or `.gz`\-compressed MPS file capped by `#maxBytes lim` into an [`OptModel.t`](../../opt/sig/OPT_MODEL.md#type-t).

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on limit, codec, or non-finite failures.

### <a name="val-writemps"></a>`writeMps`

```sml
val writeMps : {compress : bool} -> string * OptModel.t -> unit
```

`writeMps {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed MPS to `path`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on unsupported model classes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writemps.compress"></a>`compress` | `bool` |  |

### <a name="val-readqps"></a>`readQps`

```sml
val readQps : OptLimits.t -> string -> OptModel.t
```

`readQps lim path` reads a plain or `.gz`\-compressed QPS file capped by `#maxBytes lim` into an [`OptModel.t`](../../opt/sig/OPT_MODEL.md#type-t).

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on limit, codec, or non-finite failures.

### <a name="val-writeqps"></a>`writeQps`

```sml
val writeQps : {compress : bool} -> string * OptModel.t -> unit
```

`writeQps {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed QPS to `path`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on unsupported model classes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writeqps.compress"></a>`compress` | `bool` |  |

### <a name="val-readlp"></a>`readLp`

```sml
val readLp : OptLimits.t -> string -> OptModel.t
```

`readLp lim path` reads a plain or `.gz`\-compressed CPLEX `.lp` file capped by `#maxBytes lim` into [`OptModel.t`](../../opt/sig/OPT_MODEL.md#type-t).

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on limit, codec, or non-finite failures.

### <a name="val-writelp"></a>`writeLp`

```sml
val writeLp : {compress : bool} -> string * OptModel.t -> unit
```

`writeLp {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed CPLEX `.lp` text to `path`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on unsupported model classes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writelp.compress"></a>`compress` | `bool` |  |

### <a name="val-readsol"></a>`readSol`

```sml
val readSol : OptLimits.t -> string -> {objVal : real option, values : (string * real) list}
```

`readSol lim path` reads a plain or `.gz`\-compressed `.sol` primal assignment file capped by `#maxBytes lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on limit, codec, or non-finite failures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readsol.objval"></a>`objVal` | `real option` |  |
| <a name="fld-readsol.values"></a>`values` | `(string * real) list` |  |

### <a name="val-writesol"></a>`writeSol`

```sml
val writeSol : {compress : bool} -> string * {objVal : real option, values : (string * real) list} -> unit
```

`writeSol {compress} (path, sol)` atomically writes a `.sol` primal assignment as plain or Gzip text to `path`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) if `sol` contains non-finite values.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesol.compress"></a>`compress` | `bool` |  |

### <a name="val-readmpmodelproto"></a>`readMpModelProto`

```sml
val readMpModelProto : OptLimits.t -> string -> OptModel.t
```

`readMpModelProto lim path` reads a plain or `.gz`\-compressed binary `MPModelProto` file capped by `#maxBytes lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on limit, codec, invalid model, or non-finite failures.

### <a name="val-writempmodelproto"></a>`writeMpModelProto`

```sml
val writeMpModelProto : {compress : bool} -> string * OptModel.t -> unit
```

`writeMpModelProto {compress} (path, model)` atomically writes `model` as a plain or Gzip binary `MPModelProto`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on unsupported model classes or non-finite entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writempmodelproto.compress"></a>`compress` | `bool` |  |

### <a name="val-readmathoptmodelproto"></a>`readMathOptModelProto`

```sml
val readMathOptModelProto : OptLimits.t -> string -> OptModel.t
```

`readMathOptModelProto lim path` reads a plain or Gzip MathOpt `ModelProto` file capped by `#maxBytes lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on limit, codec, invalid model, unsupported class, or non-finite failures.

### <a name="val-writemathoptmodelproto"></a>`writeMathOptModelProto`

```sml
val writeMathOptModelProto : {compress : bool} -> string * OptModel.t -> unit
```

`writeMathOptModelProto {compress} (path, model)` atomically writes `model` as plain or Gzip MathOpt `ModelProto`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on unsupported model classes or non-finite entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writemathoptmodelproto.compress"></a>`compress` | `bool` |  |

### <a name="val-readmathoptresultproto"></a>`readMathOptResultProto`

```sml
val readMathOptResultProto : OptLimits.t -> string -> OptProto.mathopt_result
```

`readMathOptResultProto lim path` reads a plain or Gzip MathOpt `SolveResultProto` file capped by `#maxBytes lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on limit, codec, or non-finite failures.

### <a name="val-writemathoptresultproto"></a>`writeMathOptResultProto`

```sml
val writeMathOptResultProto : {compress : bool} -> string * OptProto.mathopt_result -> unit
```

`writeMathOptResultProto {compress} (path, res)` atomically writes `res` as plain or Gzip MathOpt `SolveResultProto`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on invalid or non-finite entries.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writemathoptresultproto.compress"></a>`compress` | `bool` |  |

### <a name="val-readsdpa"></a>`readSdpa`

```sml
val readSdpa : OptLimits.t -> string -> OptSdp.problem
```

`readSdpa lim path` reads a plain or `.gz`\-compressed SDPA sparse file capped by `#maxBytes lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on limit, codec, or non-finite failures.

### <a name="val-writesdpa"></a>`writeSdpa`

```sml
val writeSdpa : {compress : bool} -> string * OptSdp.problem -> unit
```

`writeSdpa {compress} (path, prob)` atomically writes `prob` as plain or Gzip-compressed SDPA text to `path`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writesdpa.compress"></a>`compress` | `bool` |  |

### <a name="val-readbinary"></a>`readBinary`

```sml
val readBinary : OptLimits.t -> string -> OptModel.t
```

`readBinary lim path` reads a plain or `.gz`\-compressed binary model snapshot capped by `#maxBytes lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on limit, codec, or non-finite failures.

### <a name="val-writebinary"></a>`writeBinary`

```sml
val writeBinary : {compress : bool} -> string * OptModel.t -> unit
```

`writeBinary {compress} (path, model)` atomically writes `model` as a plain or Gzip-compressed binary snapshot.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) if `model` contains nonlinear closures.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writebinary.compress"></a>`compress` | `bool` |  |

### <a name="val-readauto"></a>`readAuto`

```sml
val readAuto : OptLimits.t -> string -> OptModel.t
```

`readAuto lim path` dispatches by extension (`.mps`, `.qps`, `.lp`, `.pb`, `.dat-s`, `.sdpa`, `.ropt`, `.gz`).

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`OptError.Error`](../../opt/sig/OPT_ERROR.md#exn-error) on unknown extensions, limits, or codec failures.

## See also

`OPT_CODEC`, [`OPT_PROTO`](../sig/OPT_PROTO.md), `OPT_MODEL`, `OPT_LIMITS`, `OPT_ERROR`

---

<sub>Generated by runedoc from lib/math/opt/io/opt\_io\_sig.sml; do not edit.</sub>
