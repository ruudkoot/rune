# signature OPT_CODEC

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_CODEC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_codec\_sig.sml](../../../../../lib/math/opt/opt_codec_sig.sml) |

## Synopsis

```sml
signature OPT_CODEC
structure OptCodec :> OPT_CODEC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptCodec`](../str/OptCodec.md) | Pure string and byte codecs (zero `lib/io` dependency) for MPS, QPS, SDPA, and compact binary [`OptModel.t`](../sig/OPT_MODEL.md#type-t) snapshots. | [lib/math/opt/opt\_codec.sml](../../../../../lib/math/opt/opt_codec.sml) |

Pure string and byte codecs (zero `lib/io` dependency) for mathematical
optimization standards: fixed and free-format MPS (LP/MILP), Maros-Meszaros
QPS (`QUADOBJ`), SDPA sparse SDP (`.dat-s`), and deterministic compact
binary [`OptModel.t`](../sig/OPT_MODEL.md#type-t) snapshots with resource-limit bomb guards.

**Equivalents** NAG Mark 31.1 `E04` (`e04sa` SDPA/MPS readers, `e04sb`
model snapshot serialization); Netlib MPS; Maros-Meszaros QPS; SDPA 7.3.

## Contents

[MPS &amp; QPS Codecs (LP / MILP / QP)](#mps--qps-codecs-lp--milp--qp) &middot;
[SDPA Sparse SDP Codec (\`e04sa\`)](#sdpa-sparse-sdp-codec-e04sa) &middot;
[Compact Binary \`OptModel.t\` Snapshots (\`e04sb\`)](#compact-binary-optmodelt-snapshots-e04sb)

## Interface

<pre>
signature OPT_CODEC =
sig
  val <a href="#val-parsemps">parseMps</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-formatmps">formatMps</a> : OptModel.t -&gt; string
  val <a href="#val-parseqps">parseQps</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-formatqps">formatQps</a> : OptModel.t -&gt; string
  val <a href="#val-parsesdpa">parseSdpa</a> : OptLimits.t -&gt; string -&gt; OptSdp.problem
  val <a href="#val-formatsdpa">formatSdpa</a> : OptSdp.problem -&gt; string
  val <a href="#val-parsesdpamodel">parseSdpaModel</a> : OptLimits.t -&gt; string -&gt; OptModel.t
  val <a href="#val-formatsdpamodel">formatSdpaModel</a> : OptModel.t -&gt; string
  val <a href="#val-encodebinary">encodeBinary</a> : OptModel.t -&gt; Word8Vector.vector
  val <a href="#val-decodebinary">decodeBinary</a> : OptLimits.t -&gt; Word8Vector.vector -&gt; OptModel.t
end
</pre>

## MPS &amp; QPS Codecs (LP / MILP / QP)

### <a name="val-parsemps"></a>`parseMps`

```sml
val parseMps : OptLimits.t -> string -> OptModel.t
```

`parseMps lim text` parses fixed or free-format MPS text into an immutable [`OptModel.t`](../sig/OPT_MODEL.md#type-t).

Supports `NAME`, `OBJSENSE`, `ROWS`, `COLUMNS` (including `INTORG`/`INTEND`
markers), `RHS`, `RANGES`, `BOUNDS` (`LO`/`UP`/`FX`/`FR`/`MI`/`PL`/`BV`/`LI`/`UI`),
and `ENDATA`, enforcing `#maxBytes`, `#maxVars`, `#maxCons`, and `#maxNnz` of `lim`.

**Equivalents** NAG `e04sa` / `h02bu`; Netlib MPS format.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, or `NonFiniteInput`).

### <a name="val-formatmps"></a>`formatMps`

```sml
val formatMps : OptModel.t -> string
```

`formatMps model` serializes an LP or MILP [`OptModel.t`](../sig/OPT_MODEL.md#type-t) into standard free-format MPS text.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`CodecError` or `UnsupportedProblemClass`) if `model` has quadratic, conic, or nonlinear terms.

### <a name="val-parseqps"></a>`parseQps`

```sml
val parseQps : OptLimits.t -> string -> OptModel.t
```

`parseQps lim text` parses fixed or free-format Maros-Meszaros QPS text (including `QUADOBJ`/`QMATRIX`).

Enforces all resource bounds in `lim` before allocating matrices.

**Equivalents** `Maros-Meszaros` QPS benchmark format.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, or `NonFiniteInput`).

### <a name="val-formatqps"></a>`formatQps`

```sml
val formatQps : OptModel.t -> string
```

`formatQps model` serializes an LP, MILP, QP, or MIQP [`OptModel.t`](../sig/OPT_MODEL.md#type-t) into QPS text with a `QUADOBJ` section.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`CodecError` or `UnsupportedProblemClass`) if `model` has conic or nonlinear terms.

## SDPA Sparse SDP Codec (\`e04sa\`)

### <a name="val-parsesdpa"></a>`parseSdpa`

```sml
val parseSdpa : OptLimits.t -> string -> OptSdp.problem
```

`parseSdpa lim text` parses SDPA sparse (`.dat-s`) text into an [`OptSdp.problem`](../sig/OPT_SDP.md#type-problem).

Supports comments (`"` or `*`), positive PSD blocks, negative diagonal blocks,
and 1-based upper-triangle matrix entries while enforcing `lim`.

**Equivalents** NAG `e04sa`; SDPA 7.3 sparse format.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, or `NonFiniteInput`).

### <a name="val-formatsdpa"></a>`formatSdpa`

```sml
val formatSdpa : OptSdp.problem -> string
```

`formatSdpa prob` serializes an [`OptSdp.problem`](../sig/OPT_SDP.md#type-problem) into canonical SDPA sparse (`.dat-s`) text.

### <a name="val-parsesdpamodel"></a>`parseSdpaModel`

```sml
val parseSdpaModel : OptLimits.t -> string -> OptModel.t
```

`parseSdpaModel lim text` parses SDPA sparse text into a dual-form LMI [`OptModel.t`](../sig/OPT_MODEL.md#type-t).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, or `NonFiniteInput`).

### <a name="val-formatsdpamodel"></a>`formatSdpaModel`

```sml
val formatSdpaModel : OptModel.t -> string
```

`formatSdpaModel model` serializes a dual-form LMI [`OptModel.t`](../sig/OPT_MODEL.md#type-t) into SDPA sparse text.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`CodecError` or `UnsupportedProblemClass`) if `model` contains BMI, nonlinear, or discrete terms.

## Compact Binary \`OptModel.t\` Snapshots (\`e04sb\`)

### <a name="val-encodebinary"></a>`encodeBinary`

```sml
val encodeBinary : OptModel.t -> Word8Vector.vector
```

`encodeBinary model` encodes all algebraic fields and options of `model` into a deterministic little-endian byte vector.

**Equivalents** NAG `e04sb` model handle snapshot serialization.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`CodecError`) if `model` contains unserializable nonlinear SML closures.

### <a name="val-decodebinary"></a>`decodeBinary`

```sml
val decodeBinary : OptLimits.t -> Word8Vector.vector -> OptModel.t
```

`decodeBinary lim bytes` validates magic, version, and `lim` bounds and decodes a binary snapshot into [`OptModel.t`](../sig/OPT_MODEL.md#type-t).

**Equivalents** NAG `e04sb` model handle deserialization.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`CodecError`, `LimitExceeded`, or `NonFiniteInput`).

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_MODEL`](../sig/OPT_MODEL.md), [`OPT_SDP`](../sig/OPT_SDP.md)

---

<sub>Generated by runedoc from lib/math/opt/opt\_codec\_sig.sml; do not edit.</sub>
