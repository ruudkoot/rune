# signature COMBOPT_PROTO

[Combinatorial OR File and Protobuf I/O](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **COMBOPT_PROTO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/math/combopt/io/combopt\_proto\_sig.sml](../../../../../lib/math/combopt/io/combopt_proto_sig.sml) |

## Synopsis

```sml
signature COMBOPT_PROTO
structure CombOptProto :> COMBOPT_PROTO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CombOptProto`](../str/CombOptProto.md) | Bounded Protobuf v3 wire encoders and decoders for combinatorial OR schemas. | [lib/math/combopt/io/combopt\_proto.sml](../../../../../lib/math/combopt/io/combopt_proto.sml) |

Bounded Protobuf v3 wire encoders and decoders for combinatorial OR schemas.

Matches Google OR-Tools v10.0 field numbers for SetCoverProto,
CapacityConstraintProto, SetCoverSolutionResponse, VectorBinPackingProblem,
VectorBinPackingSolution, MultipleDimensionsBinPackingProblem,
JsspInputProblem, RcpspProblem, and CourseSchedulingModel over [`ProtoWire`](../../../protobuf/str/ProtoWire.md).

**Equivalents** Google OR-Tools v10.0 `SetCoverProto`, `CapacityConstraintProto`,
`VectorBinPackingProblem`, `MultipleDimensionsBinPackingProblem`,
`JsspInputProblem`, `RcpspProblem`, and `CourseSchedulingModel`.

## Contents

[Set Cover](#set-cover) &middot;
[Bin Packing](#bin-packing) &middot;
[Scheduling](#scheduling)

## Interface

<pre>
signature COMBOPT_PROTO =
sig
  val <a href="#val-encodesetcoverproto">encodeSetCoverProto</a> : SetCover.model -&gt; Word8Vector.vector
  val <a href="#val-decodesetcoverproto">decodeSetCoverProto</a> : CombOptLimits.t -&gt; Word8Vector.vector -&gt; SetCover.model
  val <a href="#val-encodecapacityconstraint">encodeCapacityConstraint</a> : SetCover.capacity_constraint -&gt; Word8Vector.vector
  val <a href="#val-decodecapacityconstraint">decodeCapacityConstraint</a> : CombOptLimits.t -&gt; Word8Vector.vector -&gt; SetCover.capacity_constraint
  val <a href="#val-encodesetcoversolution">encodeSetCoverSolution</a> : string * SetCover.solution -&gt; Word8Vector.vector
  val <a href="#val-decodesetcoversolution">decodeSetCoverSolution</a> : CombOptLimits.t -&gt; Word8Vector.vector -&gt; SetCover.solution
  val <a href="#val-encodevbpproblem">encodeVbpProblem</a> : BinPack.vbp_problem -&gt; Word8Vector.vector
  val <a href="#val-decodevbpproblem">decodeVbpProblem</a> : CombOptLimits.t -&gt; Word8Vector.vector -&gt; BinPack.vbp_problem
  val <a href="#val-encodevbpsolution">encodeVbpSolution</a> : BinPack.vbp_solution -&gt; Word8Vector.vector
  val <a href="#val-decodevbpsolution">decodeVbpSolution</a> : CombOptLimits.t -&gt; Word8Vector.vector -&gt; BinPack.vbp_solution
  val <a href="#val-encodepack2dproblem">encodePack2dProblem</a> : BinPack.pack2d_problem -&gt; Word8Vector.vector
  val <a href="#val-decodepack2dproblem">decodePack2dProblem</a> : CombOptLimits.t -&gt; Word8Vector.vector -&gt; BinPack.pack2d_problem
  val <a href="#val-encodejsspproblem">encodeJsspProblem</a> : Schedule.jssp_problem -&gt; Word8Vector.vector
  val <a href="#val-decodejsspproblem">decodeJsspProblem</a> : CombOptLimits.t -&gt; Word8Vector.vector -&gt; Schedule.jssp_problem
  val <a href="#val-encodercpspproblem">encodeRcpspProblem</a> : Schedule.rcpsp_problem -&gt; Word8Vector.vector
  val <a href="#val-decodercpspproblem">decodeRcpspProblem</a> : CombOptLimits.t -&gt; Word8Vector.vector -&gt; Schedule.rcpsp_problem
  val <a href="#val-encodecoursemodel">encodeCourseModel</a> : Schedule.course_problem -&gt; Word8Vector.vector
  val <a href="#val-decodecoursemodel">decodeCourseModel</a> : CombOptLimits.t -&gt; Word8Vector.vector -&gt; Schedule.course_problem
end
</pre>

## Set Cover

### <a name="val-encodesetcoverproto"></a>`encodeSetCoverProto`

```sml
val encodeSetCoverProto : SetCover.model -> Word8Vector.vector
```

`encodeSetCoverProto m` encodes [`SetCover.model`](../../combopt/sig/SET_COVER.md#type-model) `m` as OR-Tools SetCoverProto wire bytes.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-decodesetcoverproto"></a>`decodeSetCoverProto`

```sml
val decodeSetCoverProto : CombOptLimits.t -> Word8Vector.vector -> SetCover.model
```

`decodeSetCoverProto lim bytes` decodes OR-Tools SetCoverProto wire bytes bounded by `lim`.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError`, `InvalidModel`, or `LimitExceeded`.

### <a name="val-encodecapacityconstraint"></a>`encodeCapacityConstraint`

```sml
val encodeCapacityConstraint : SetCover.capacity_constraint -> Word8Vector.vector
```

`encodeCapacityConstraint cap` encodes `cap` as OR-Tools CapacityConstraintProto wire bytes.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-decodecapacityconstraint"></a>`decodeCapacityConstraint`

```sml
val decodeCapacityConstraint : CombOptLimits.t -> Word8Vector.vector -> SetCover.capacity_constraint
```

`decodeCapacityConstraint lim bytes` decodes OR-Tools CapacityConstraintProto wire bytes bounded by `lim`.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError`, `InvalidModel`, or `LimitExceeded`.

### <a name="val-encodesetcoversolution"></a>`encodeSetCoverSolution`

```sml
val encodeSetCoverSolution : string * SetCover.solution -> Word8Vector.vector
```

`encodeSetCoverSolution (problemName, sol)` encodes `sol` as SetCoverSolutionResponse wire bytes.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-decodesetcoversolution"></a>`decodeSetCoverSolution`

```sml
val decodeSetCoverSolution : CombOptLimits.t -> Word8Vector.vector -> SetCover.solution
```

`decodeSetCoverSolution lim bytes` decodes SetCoverSolutionResponse wire bytes bounded by `lim`.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

## Bin Packing

### <a name="val-encodevbpproblem"></a>`encodeVbpProblem`

```sml
val encodeVbpProblem : BinPack.vbp_problem -> Word8Vector.vector
```

`encodeVbpProblem prob` encodes `prob` as VectorBinPackingProblem wire bytes.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-decodevbpproblem"></a>`decodeVbpProblem`

```sml
val decodeVbpProblem : CombOptLimits.t -> Word8Vector.vector -> BinPack.vbp_problem
```

`decodeVbpProblem lim bytes` decodes VectorBinPackingProblem wire bytes bounded by `lim`.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError`, `InvalidModel`, or `LimitExceeded`.

### <a name="val-encodevbpsolution"></a>`encodeVbpSolution`

```sml
val encodeVbpSolution : BinPack.vbp_solution -> Word8Vector.vector
```

`encodeVbpSolution sol` encodes `sol` as VectorBinPackingSolution wire bytes.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-decodevbpsolution"></a>`decodeVbpSolution`

```sml
val decodeVbpSolution : CombOptLimits.t -> Word8Vector.vector -> BinPack.vbp_solution
```

`decodeVbpSolution lim bytes` decodes VectorBinPackingSolution wire bytes bounded by `lim`.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-encodepack2dproblem"></a>`encodePack2dProblem`

```sml
val encodePack2dProblem : BinPack.pack2d_problem -> Word8Vector.vector
```

`encodePack2dProblem prob` encodes `prob` as MultipleDimensionsBinPackingProblem wire bytes.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-decodepack2dproblem"></a>`decodePack2dProblem`

```sml
val decodePack2dProblem : CombOptLimits.t -> Word8Vector.vector -> BinPack.pack2d_problem
```

`decodePack2dProblem lim bytes` decodes MultipleDimensionsBinPackingProblem wire bytes bounded by `lim`.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError`, `InvalidModel`, or `LimitExceeded`.

## Scheduling

### <a name="val-encodejsspproblem"></a>`encodeJsspProblem`

```sml
val encodeJsspProblem : Schedule.jssp_problem -> Word8Vector.vector
```

`encodeJsspProblem prob` encodes `prob` as JsspInputProblem wire bytes.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-decodejsspproblem"></a>`decodeJsspProblem`

```sml
val decodeJsspProblem : CombOptLimits.t -> Word8Vector.vector -> Schedule.jssp_problem
```

`decodeJsspProblem lim bytes` decodes JsspInputProblem wire bytes bounded by `lim`.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError`, `InvalidModel`, `CyclicGraph`, or `LimitExceeded`.

### <a name="val-encodercpspproblem"></a>`encodeRcpspProblem`

```sml
val encodeRcpspProblem : Schedule.rcpsp_problem -> Word8Vector.vector
```

`encodeRcpspProblem prob` encodes `prob` as RcpspProblem wire bytes.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-decodercpspproblem"></a>`decodeRcpspProblem`

```sml
val decodeRcpspProblem : CombOptLimits.t -> Word8Vector.vector -> Schedule.rcpsp_problem
```

`decodeRcpspProblem lim bytes` decodes RcpspProblem wire bytes bounded by `lim`.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError`, `InvalidModel`, `CyclicGraph`, or `LimitExceeded`.

### <a name="val-encodecoursemodel"></a>`encodeCourseModel`

```sml
val encodeCourseModel : Schedule.course_problem -> Word8Vector.vector
```

`encodeCourseModel prob` encodes `prob` as CourseSchedulingModel wire bytes.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError` or `LimitExceeded`.

### <a name="val-decodecoursemodel"></a>`decodeCourseModel`

```sml
val decodeCourseModel : CombOptLimits.t -> Word8Vector.vector -> Schedule.course_problem
```

`decodeCourseModel lim bytes` decodes CourseSchedulingModel wire bytes bounded by `lim`.

**Raises** [`CombOptError.Error`](../../combopt/sig/COMBOPT_ERROR.md#exn-error) with `CodecError`, `InvalidModel`, or `LimitExceeded`.

## See also

`SET_COVER`, `BIN_PACK`, `SCHEDULE`, [`COMBOPT_IO`](../sig/COMBOPT_IO.md), `PROTO_WIRE`

---

<sub>Generated by runedoc from lib/math/combopt/io/combopt\_proto\_sig.sml; do not edit.</sub>
