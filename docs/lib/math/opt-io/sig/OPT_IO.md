# signature OPT_IO

[Optimization Problem File I/O](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/io/opt\_io\_sig.sml](../../../../../lib/math/opt/io/opt_io_sig.sml) |

## Synopsis

```sml
signature OPT_IO
structure OptIo :> OPT_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptIo`](../str/OptIo.md) | Bounded plain and Gzip-compressed file readers and atomic writers for MPS, QPS, SDPA, and binary optimization model snapshots. | [lib/math/opt/io/opt\_io.sml](../../../../../lib/math/opt/io/opt_io.sml) |

Bounded plain and Gzip-compressed file readers and atomic writers for MPS,
QPS, SDPA, and compact binary optimization model snapshots, delegating all
parsing and serialization strictly to [`OptCodec`](../../opt/str/OptCodec.md).

**Equivalents** NAG Mark 31.1 `E04` (`e04sa`/`e04sb` file I/O);
Netlib `.mps.gz`, Maros-Meszaros `.qps.gz`, SDPA `.dat-s.gz` loaders.

## Interface

<pre>
signature OPT_IO =
sig
  val <a href="#val-readmps">readMps</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-writemps">writeMps</a> : {<a href="#fld-writemps.compress">compress</a> : bool} -&gt; string * OptModel.t -&gt; unit
  val <a href="#val-readqps">readQps</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-writeqps">writeQps</a> : {<a href="#fld-writeqps.compress">compress</a> : bool} -&gt; string * OptModel.t -&gt; unit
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

`readMps lim path` reads a plain or `.gz`\-compressed MPS file capped by `#maxBytes lim` into an [`OptModel`](../../opt/str/OptModel.md).

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises OptError.Error on limit, codec, or non-finite failures).

### <a name="val-writemps"></a>`writeMps`

```sml
val writeMps : {compress : bool} -> string * OptModel.t -> unit
```

`writeMps {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed MPS to `path`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors (also raises OptError.Error on unsupported model classes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writemps.compress"></a>`compress` | `bool` |  |

### <a name="val-readqps"></a>`readQps`

```sml
val readQps : OptLimits.t -> string -> OptModel.t
```

`readQps lim path` reads a plain or `.gz`\-compressed QPS file capped by `#maxBytes lim` into an [`OptModel`](../../opt/str/OptModel.md).

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises OptError.Error on limit, codec, or non-finite failures).

### <a name="val-writeqps"></a>`writeQps`

```sml
val writeQps : {compress : bool} -> string * OptModel.t -> unit
```

`writeQps {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed QPS to `path`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors (also raises OptError.Error on unsupported model classes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writeqps.compress"></a>`compress` | `bool` |  |

### <a name="val-readsdpa"></a>`readSdpa`

```sml
val readSdpa : OptLimits.t -> string -> OptSdp.problem
```

`readSdpa lim path` reads a plain or `.gz`\-compressed SDPA sparse file capped by `#maxBytes lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises OptError.Error on limit, codec, or non-finite failures).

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

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises OptError.Error on limit, codec, or non-finite failures).

### <a name="val-writebinary"></a>`writeBinary`

```sml
val writeBinary : {compress : bool} -> string * OptModel.t -> unit
```

`writeBinary {compress} (path, model)` atomically writes `model` as a plain or Gzip-compressed binary snapshot.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors (also raises OptError.Error if `model` contains nonlinear closures).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writebinary.compress"></a>`compress` | `bool` |  |

### <a name="val-readauto"></a>`readAuto`

```sml
val readAuto : OptLimits.t -> string -> OptModel.t
```

`readAuto lim path` dispatches by extension (`.mps`, `.qps`, `.dat-s`, `.sdpa`, `.ropt`, optional `.gz`) into an [`OptModel`](../../opt/str/OptModel.md).

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises OptError.Error on unknown extensions, limits, or codec failures).

## See also

`OPT_CODEC`, `OPT_MODEL`, `OPT_LIMITS`, `OPT_ERROR`

---

<sub>Generated by runedoc from lib/math/opt/io/opt\_io\_sig.sml; do not edit.</sub>
