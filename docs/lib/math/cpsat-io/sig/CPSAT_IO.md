# signature CPSAT_IO

[CP-SAT, BOP, and FlatZinc File and Protobuf I/O](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **CPSAT_IO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/math/cpsat/io/cp\_sat\_io\_sig.sml](../../../../../lib/math/cpsat/io/cp_sat_io_sig.sml) |

## Synopsis

```sml
signature CPSAT_IO
structure CpSatIo :> CPSAT_IO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CpSatIo`](../str/CpSatIo.md) | Bounded plain and Gzip-compressed file I/O for CP-SAT Protobuf payloads. | [lib/math/cpsat/io/cp\_sat\_io.sml](../../../../../lib/math/cpsat/io/cp_sat_io.sml) |

Bounded plain and Gzip-compressed file I/O for CP-SAT, BOP, and FlatZinc.

Reads and atomically writes plain or `.gz`\-compressed CpModelProto,
CpSolverResponse, LinearBooleanProblem, and FlatZinc 2.0 files while
enforcing `maxBytes` caps on both compressed and decompressed byte lengths.

**Equivalents** `OptIo`; Google OR-Tools `ReadFileToProto` / `WriteProtoToFile`
and `ParseFlatzincFile`.

## Interface

<pre>
signature CPSAT_IO =
sig
  val <a href="#val-readmodelproto">readModelProto</a> : CpSatLimits.t -&gt; string -&gt; CpModel.t
  val <a href="#val-writemodelproto">writeModelProto</a> : {<a href="#fld-writemodelproto.compress">compress</a> : bool} -&gt; string * CpModel.t -&gt; unit
  val <a href="#val-readresponseproto">readResponseProto</a> : CpSatLimits.t -&gt; string -&gt; CpSolver.response
  val <a href="#val-writeresponseproto">writeResponseProto</a> : {<a href="#fld-writeresponseproto.compress">compress</a> : bool} -&gt; string * CpSolver.response -&gt; unit
  val <a href="#val-readflatzinc">readFlatZinc</a> : CpSatLimits.t -&gt; string -&gt; FlatZinc.model
  val <a href="#val-readbooleanproblem">readBooleanProblem</a> : CpSatLimits.t -&gt; string -&gt; Bop.problem
  val <a href="#val-writebooleanproblem">writeBooleanProblem</a> : {<a href="#fld-writebooleanproblem.compress">compress</a> : bool} -&gt; string * Bop.problem -&gt; unit
end
</pre>

### <a name="val-readmodelproto"></a>`readModelProto`

```sml
val readModelProto : CpSatLimits.t -> string -> CpModel.t
```

`readModelProto lim path` reads a plain or `.gz`\-compressed CpModelProto file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises CpSatError.Error on limit or codec failures).

### <a name="val-writemodelproto"></a>`writeModelProto`

```sml
val writeModelProto : {compress : bool} -> string * CpModel.t -> unit
```

`writeModelProto {compress} (path, model)` atomically writes `model` as plain or Gzip-compressed CpModelProto.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors (also raises CpSatError.Error on 64-bit wire overflow).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writemodelproto.compress"></a>`compress` | `bool` |  |

### <a name="val-readresponseproto"></a>`readResponseProto`

```sml
val readResponseProto : CpSatLimits.t -> string -> CpSolver.response
```

`readResponseProto lim path` reads a plain or `.gz`\-compressed CpSolverResponse file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors (also raises CpSatError.Error on limit or codec failures).

### <a name="val-writeresponseproto"></a>`writeResponseProto`

```sml
val writeResponseProto : {compress : bool} -> string * CpSolver.response -> unit
```

`writeResponseProto {compress} (path, resp)` atomically writes `resp` as plain or Gzip-compressed CpSolverResponse.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors (also raises CpSatError.Error on 64-bit wire overflow).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writeresponseproto.compress"></a>`compress` | `bool` |  |

### <a name="val-readflatzinc"></a>`readFlatZinc`

```sml
val readFlatZinc : CpSatLimits.t -> string -> FlatZinc.model
```

`readFlatZinc lim path` reads and parses a plain or `.gz`\-compressed FlatZinc 2.0 file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CpSatError.Error`](../../cpsat/sig/CPSAT_ERROR.md#exn-error) on syntax, gzip, or resource limit failures.

### <a name="val-readbooleanproblem"></a>`readBooleanProblem`

```sml
val readBooleanProblem : CpSatLimits.t -> string -> Bop.problem
```

`readBooleanProblem lim path` reads a plain or `.gz`\-compressed LinearBooleanProblem file capped by `lim`.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file read errors.

**Raises** [`CpSatError.Error`](../../cpsat/sig/CPSAT_ERROR.md#exn-error) on codec, gzip, or resource limit failures.

### <a name="val-writebooleanproblem"></a>`writeBooleanProblem`

```sml
val writeBooleanProblem : {compress : bool} -> string * Bop.problem -> unit
```

`writeBooleanProblem {compress} (path, prob)` atomically writes `prob` as plain or Gzip-compressed LinearBooleanProblem.

**Raises** [`IO.Io`](../../../basis/sig/IO.md#exn-io) on file write errors.

**Raises** [`CpSatError.Error`](../../cpsat/sig/CPSAT_ERROR.md#exn-error) on 64-bit or 32-bit wire overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writebooleanproblem.compress"></a>`compress` | `bool` |  |

## See also

[`CPSAT_PROTO`](../sig/CPSAT_PROTO.md), `BOP`, `FLATZINC`

---

<sub>Generated by runedoc from lib/math/cpsat/io/cp\_sat\_io\_sig.sml; do not edit.</sub>
