# signature NAG_F03

[NAG Compatibility: Dense Linear Algebra &amp; Randomized NLA](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_F03**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/linalg/nag\_f03\_sig.sml](../../../../../lib/compat/nag/linalg/nag_f03_sig.sml) |

## Synopsis

```sml
signature NAG_F03
structure NagF03 :> NAG_F03
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagF03`](../str/NagF03.md) | NAG Mark 31.1 Chapter F03 compatibility facade. | [lib/compat/nag/linalg/nag\_f03.sml](../../../../../lib/compat/nag/linalg/nag_f03.sml) |

NAG Mark 31.1 Chapter `F03` determinants of general, SPD, and banded
matrices compatibility facade.

**Equivalents** NAG Mark 31.1 `F03` ([`f03af`](#val-f03af), [`f03ba`](#val-f03ba), [`f03ae`](#val-f03ae), [`f03ag`](#val-f03ag),
[`f03ah`](#val-f03ah)); [`Lapack`](../../../tensor/str/Lapack.md).

## Interface

<pre>
signature NAG_F03 =
sig
  type 'a <a href="#type-banded">banded</a> = 'a Blas.banded
  type 'a <a href="#type-sym_banded">sym_banded</a> = 'a Blas.sym_banded
  val <a href="#val-f03af">f03af</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-nag_real_gen_det">nag_real_gen_det</a> : 'a Tensor.t -&gt; 'a Tensor.t
  val <a href="#val-f03ba">f03ba</a> : 'a Tensor.t -&gt; {<a href="#fld-f03ba.sign">sign</a> : 'a Tensor.t, <a href="#fld-f03ba.logabsdet">logabsdet</a> : Tensor.f64}
  val <a href="#val-nag_real_gen_slogdet">nag_real_gen_slogdet</a> : 'a Tensor.t -&gt; {<a href="#fld-nag_real_gen_slogdet.sign">sign</a> : 'a Tensor.t, <a href="#fld-nag_real_gen_slogdet.logabsdet">logabsdet</a> : Tensor.f64}
  val <a href="#val-f03ae">f03ae</a> : Tensor.f64 -&gt; real
  val <a href="#val-nag_real_posdef_logdet">nag_real_posdef_logdet</a> : Tensor.f64 -&gt; real
  val <a href="#val-f03ag">f03ag</a> : 'a banded -&gt; {<a href="#fld-f03ag.sign">sign</a> : 'a, <a href="#fld-f03ag.logabsdet">logabsdet</a> : real}
  val <a href="#val-nag_real_banded_slogdet">nag_real_banded_slogdet</a> : 'a banded -&gt; {<a href="#fld-nag_real_banded_slogdet.sign">sign</a> : 'a, <a href="#fld-nag_real_banded_slogdet.logabsdet">logabsdet</a> : real}
  val <a href="#val-f03ah">f03ah</a> : 'a sym_banded -&gt; real
  val <a href="#val-nag_real_banded_posdef_logdet">nag_real_banded_posdef_logdet</a> : 'a sym_banded -&gt; real
end
</pre>

### <a name="type-banded"></a>`banded`

```sml
type 'a banded = 'a Blas.banded
```

General banded matrix descriptor ([`Blas.banded`](../../../tensor/sig/BLAS.md#type-banded)).

### <a name="type-sym_banded"></a>`sym_banded`

```sml
type 'a sym_banded = 'a Blas.sym_banded
```

Symmetric/Hermitian banded matrix descriptor ([`Blas.sym_banded`](../../../tensor/sig/BLAS.md#type-sym_banded)).

### <a name="val-f03af"></a>`f03af`

```sml
val f03af : 'a Tensor.t -> 'a Tensor.t
```

`f03af a` computes the determinant of square matrix `a`.

**Equivalents** NAG [`f03af`](#val-f03af) ([`nag_real_gen_det`](#val-nag_real_gen_det)); [`Lapack.det`](../../../tensor/sig/LAPACK.md#val-det).

### <a name="val-nag_real_gen_det"></a>`nag_real_gen_det`

```sml
val nag_real_gen_det : 'a Tensor.t -> 'a Tensor.t
```

`nag_real_gen_det a` computes the determinant of `a` ([`f03af`](#val-f03af)).

### <a name="val-f03ba"></a>`f03ba`

```sml
val f03ba : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}
```

`f03ba a` computes overflow-safe `{sign, logabsdet}` of `a`.

**Equivalents** NAG [`f03ba`](#val-f03ba) ([`nag_real_gen_slogdet`](#val-nag_real_gen_slogdet)); [`Lapack.slogdet`](../../../tensor/sig/LAPACK.md#val-slogdet).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f03ba.sign"></a>`sign` | `'a Tensor.t` |  |
| <a name="fld-f03ba.logabsdet"></a>`logabsdet` | `Tensor.f64` |  |

### <a name="val-nag_real_gen_slogdet"></a>`nag_real_gen_slogdet`

```sml
val nag_real_gen_slogdet : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}
```

`nag_real_gen_slogdet a` computes `{sign, logabsdet}` of `a` ([`f03ba`](#val-f03ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_gen_slogdet.sign"></a>`sign` | `'a Tensor.t` |  |
| <a name="fld-nag_real_gen_slogdet.logabsdet"></a>`logabsdet` | `Tensor.f64` |  |

### <a name="val-f03ae"></a>`f03ae`

```sml
val f03ae : Tensor.f64 -> real
```

`f03ae a` computes `ln(det(A))` of real SPD matrix `a` via Cholesky.

**Equivalents** NAG [`f03ae`](#val-f03ae) ([`nag_real_posdef_logdet`](#val-nag_real_posdef_logdet)); [`Lapack.cholesky`](../../../tensor/sig/LAPACK.md#val-cholesky).

### <a name="val-nag_real_posdef_logdet"></a>`nag_real_posdef_logdet`

```sml
val nag_real_posdef_logdet : Tensor.f64 -> real
```

`nag_real_posdef_logdet a` computes `ln(det(A))` of real SPD `a` ([`f03ae`](#val-f03ae)).

### <a name="val-f03ag"></a>`f03ag`

```sml
val f03ag : 'a banded -> {sign : 'a, logabsdet : real}
```

`f03ag ab` computes `{sign, logabsdet}` of square general banded matrix `ab`.

**Equivalents** NAG [`f03ag`](#val-f03ag) ([`nag_real_banded_slogdet`](#val-nag_real_banded_slogdet)); [`Lapack.bandedSlogdet`](../../../tensor/sig/LAPACK.md#val-bandedslogdet).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-f03ag.sign"></a>`sign` | `'a` |  |
| <a name="fld-f03ag.logabsdet"></a>`logabsdet` | `real` |  |

### <a name="val-nag_real_banded_slogdet"></a>`nag_real_banded_slogdet`

```sml
val nag_real_banded_slogdet : 'a banded -> {sign : 'a, logabsdet : real}
```

`nag_real_banded_slogdet ab` computes `{sign, logabsdet}` of banded `ab` ([`f03ag`](#val-f03ag)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_real_banded_slogdet.sign"></a>`sign` | `'a` |  |
| <a name="fld-nag_real_banded_slogdet.logabsdet"></a>`logabsdet` | `real` |  |

### <a name="val-f03ah"></a>`f03ah`

```sml
val f03ah : 'a sym_banded -> real
```

`f03ah ab` computes `ln(det(A))` of SPD/HPD banded matrix `ab`.

**Equivalents** NAG [`f03ah`](#val-f03ah) ([`nag_real_banded_posdef_logdet`](#val-nag_real_banded_posdef_logdet)); [`Lapack.bandedSpdSlogdet`](../../../tensor/sig/LAPACK.md#val-bandedspdslogdet).

### <a name="val-nag_real_banded_posdef_logdet"></a>`nag_real_banded_posdef_logdet`

```sml
val nag_real_banded_posdef_logdet : 'a sym_banded -> real
```

`nag_real_banded_posdef_logdet ab` computes `ln(det(A))` of SPD banded `ab` ([`f03ah`](#val-f03ah)).

---

<sub>Generated by runedoc from lib/compat/nag/linalg/nag\_f03\_sig.sml; do not edit.</sub>
