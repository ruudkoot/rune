# signature FFT_BACKEND

[Fast Fourier Transforms, Harmonic Analysis, NUFFT, and Wavelets](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **FFT_BACKEND**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/fft/fft\_backend\_sig.sml](../../../../lib/fft/fft_backend_sig.sml) |

## Synopsis

```sml
signature FFT_BACKEND
structure FftBackend :> FFT_BACKEND
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FftBackend`](../str/FftBackend.md) | Pluggable FFT and trigonometric transform accelerator hook registry. | [lib/fft/fft\_backend.sml](../../../../lib/fft/fft_backend.sml) |

Pluggable FFT and trigonometric transform accelerator hook registry.

Provides a pure-SML default backend and scoped registration hooks for
external native FFT libraries (`libfftw3`, `vDSP`, `PocketFFT`, `cuFFT`)
without introducing FFI dependencies into `lib/fft`.

The transforms of [`Fft`](../str/Fft.md) and [`Dct`](../str/Dct.md) ask for the active backend each time they
are called, and those of [`Stft`](../str/Stft.md) for each frame; a plan of [`FftPlan`](../str/FftPlan.md) is the
pure-SML kernels' own.

**Equivalents** `scipy.fft.set_backend`, FFTW planner backends, and
[`Blas.backend`](../../tensor/sig/BLAS.md#type-backend) / [`Lapack.backend`](../../tensor/sig/LAPACK.md#type-backend).

## Interface

<pre>
signature FFT_BACKEND =
sig
  datatype <a href="#type-direction">direction</a> =
      <a href="#con-forward">Forward</a>
    | <a href="#con-inverse">Inverse</a>
  type <a href="#type-c128_1d_args">c128_1d_args</a> = {
    <a href="#fld-c128_1d_args.n">n</a> : int, <a href="#fld-c128_1d_args.dir">dir</a> : direction,
    <a href="#fld-c128_1d_args.src">src</a> : RealVector.vector, <a href="#fld-c128_1d_args.srcoff">srcOff</a> : int,
    <a href="#fld-c128_1d_args.dst">dst</a> : RealArray.array, <a href="#fld-c128_1d_args.dstoff">dstOff</a> : int
  }
  type <a href="#type-r2c_f64_args">r2c_f64_args</a> = {
    <a href="#fld-r2c_f64_args.n">n</a> : int,
    <a href="#fld-r2c_f64_args.src">src</a> : RealVector.vector, <a href="#fld-r2c_f64_args.srcoff">srcOff</a> : int,
    <a href="#fld-r2c_f64_args.dst">dst</a> : RealArray.array, <a href="#fld-r2c_f64_args.dstoff">dstOff</a> : int
  }
  type <a href="#type-c2r_f64_args">c2r_f64_args</a> = {
    <a href="#fld-c2r_f64_args.n">n</a> : int,
    <a href="#fld-c2r_f64_args.src">src</a> : RealVector.vector, <a href="#fld-c2r_f64_args.srcoff">srcOff</a> : int,
    <a href="#fld-c2r_f64_args.dst">dst</a> : RealArray.array, <a href="#fld-c2r_f64_args.dstoff">dstOff</a> : int
  }
  type <a href="#type-c64_1d_args">c64_1d_args</a> = {
    <a href="#fld-c64_1d_args.n">n</a> : int, <a href="#fld-c64_1d_args.dir">dir</a> : direction,
    <a href="#fld-c64_1d_args.src">src</a> : Word8Vector.vector, <a href="#fld-c64_1d_args.srcoff">srcOff</a> : int,
    <a href="#fld-c64_1d_args.dst">dst</a> : Word8Array.array, <a href="#fld-c64_1d_args.dstoff">dstOff</a> : int
  }
  type <a href="#type-r2c_f32_args">r2c_f32_args</a> = {
    <a href="#fld-r2c_f32_args.n">n</a> : int,
    <a href="#fld-r2c_f32_args.src">src</a> : Word8Vector.vector, <a href="#fld-r2c_f32_args.srcoff">srcOff</a> : int,
    <a href="#fld-r2c_f32_args.dst">dst</a> : Word8Array.array, <a href="#fld-r2c_f32_args.dstoff">dstOff</a> : int
  }
  type <a href="#type-c2r_f32_args">c2r_f32_args</a> = {
    <a href="#fld-c2r_f32_args.n">n</a> : int,
    <a href="#fld-c2r_f32_args.src">src</a> : Word8Vector.vector, <a href="#fld-c2r_f32_args.srcoff">srcOff</a> : int,
    <a href="#fld-c2r_f32_args.dst">dst</a> : Word8Array.array, <a href="#fld-c2r_f32_args.dstoff">dstOff</a> : int
  }
  type <a href="#type-dct_f64_args">dct_f64_args</a> = {
    <a href="#fld-dct_f64_args.dcttype">dctType</a> : int, <a href="#fld-dct_f64_args.n">n</a> : int,
    <a href="#fld-dct_f64_args.src">src</a> : RealVector.vector, <a href="#fld-dct_f64_args.srcoff">srcOff</a> : int,
    <a href="#fld-dct_f64_args.dst">dst</a> : RealArray.array, <a href="#fld-dct_f64_args.dstoff">dstOff</a> : int
  }
  type <a href="#type-dst_f64_args">dst_f64_args</a> = {
    <a href="#fld-dst_f64_args.dsttype">dstType</a> : int, <a href="#fld-dst_f64_args.n">n</a> : int,
    <a href="#fld-dst_f64_args.src">src</a> : RealVector.vector, <a href="#fld-dst_f64_args.srcoff">srcOff</a> : int,
    <a href="#fld-dst_f64_args.dst">dst</a> : RealArray.array, <a href="#fld-dst_f64_args.dstoff">dstOff</a> : int
  }
  type <a href="#type-backend">backend</a> = {
    <a href="#fld-backend.name">name</a> : string,
    <a href="#fld-backend.minsize">minSize</a> : int,
    <a href="#fld-backend.fftc128">fftC128</a> : (c128_1d_args -&gt; unit) option,
    <a href="#fld-backend.rfftf64">rfftF64</a> : (r2c_f64_args -&gt; unit) option,
    <a href="#fld-backend.irfftf64">irfftF64</a> : (c2r_f64_args -&gt; unit) option,
    <a href="#fld-backend.fftc64">fftC64</a> : (c64_1d_args -&gt; unit) option,
    <a href="#fld-backend.rfftf32">rfftF32</a> : (r2c_f32_args -&gt; unit) option,
    <a href="#fld-backend.irfftf32">irfftF32</a> : (c2r_f32_args -&gt; unit) option,
    <a href="#fld-backend.dctf64">dctF64</a> : (dct_f64_args -&gt; unit) option,
    <a href="#fld-backend.dstf64">dstF64</a> : (dst_f64_args -&gt; unit) option
  }
  val <a href="#val-purebackend">pureBackend</a> : backend
  val <a href="#val-currentbackend">currentBackend</a> : unit -&gt; backend
  val <a href="#val-registerbackend">registerBackend</a> : backend -&gt; unit
  val <a href="#val-withbackend">withBackend</a> : backend -&gt; (unit -&gt; 'a) -&gt; 'a
end
</pre>

### <a name="type-direction"></a>`direction`

```sml
datatype direction =
    Forward
  | Inverse
```

Transform direction selector passed to complex 1-D backend callbacks.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-forward"></a>`Forward` |  | Forward DFT with negative exponent `exp(-2*pi*i*j*k/n)`. |
| <a name="con-inverse"></a>`Inverse` |  | Unnormalized inverse DFT with positive exponent `exp(+2*pi*i*j*k/n)`. |

### <a name="type-c128_1d_args"></a>`c128_1d_args`

```sml
type c128_1d_args = {
  n : int, dir : direction,
  src : RealVector.vector, srcOff : int,
  dst : RealArray.array, dstOff : int
}
```

Interleaved double-precision complex 1-D FFT descriptor (`2 * n` reals).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c128_1d_args.n"></a>`n` | `int` |  |
| <a name="fld-c128_1d_args.dir"></a>`dir` | `direction` |  |
| <a name="fld-c128_1d_args.src"></a>`src` | `RealVector.vector` |  |
| <a name="fld-c128_1d_args.srcoff"></a>`srcOff` | `int` |  |
| <a name="fld-c128_1d_args.dst"></a>`dst` | `RealArray.array` |  |
| <a name="fld-c128_1d_args.dstoff"></a>`dstOff` | `int` |  |

### <a name="type-r2c_f64_args"></a>`r2c_f64_args`

```sml
type r2c_f64_args = {
  n : int,
  src : RealVector.vector, srcOff : int,
  dst : RealArray.array, dstOff : int
}
```

Double-precision real-to-complex 1-D FFT descriptor (`n` reals -\> `2 * (n div 2 + 1)` reals).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-r2c_f64_args.n"></a>`n` | `int` |  |
| <a name="fld-r2c_f64_args.src"></a>`src` | `RealVector.vector` |  |
| <a name="fld-r2c_f64_args.srcoff"></a>`srcOff` | `int` |  |
| <a name="fld-r2c_f64_args.dst"></a>`dst` | `RealArray.array` |  |
| <a name="fld-r2c_f64_args.dstoff"></a>`dstOff` | `int` |  |

### <a name="type-c2r_f64_args"></a>`c2r_f64_args`

```sml
type c2r_f64_args = {
  n : int,
  src : RealVector.vector, srcOff : int,
  dst : RealArray.array, dstOff : int
}
```

Double-precision complex-to-real 1-D FFT descriptor (`2 * (n div 2 + 1)` reals -\> `n` reals).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c2r_f64_args.n"></a>`n` | `int` |  |
| <a name="fld-c2r_f64_args.src"></a>`src` | `RealVector.vector` |  |
| <a name="fld-c2r_f64_args.srcoff"></a>`srcOff` | `int` |  |
| <a name="fld-c2r_f64_args.dst"></a>`dst` | `RealArray.array` |  |
| <a name="fld-c2r_f64_args.dstoff"></a>`dstOff` | `int` |  |

### <a name="type-c64_1d_args"></a>`c64_1d_args`

```sml
type c64_1d_args = {
  n : int, dir : direction,
  src : Word8Vector.vector, srcOff : int,
  dst : Word8Array.array, dstOff : int
}
```

Packed single-precision complex 1-D FFT descriptor (`8 * n` little-endian bytes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c64_1d_args.n"></a>`n` | `int` |  |
| <a name="fld-c64_1d_args.dir"></a>`dir` | `direction` |  |
| <a name="fld-c64_1d_args.src"></a>`src` | `Word8Vector.vector` |  |
| <a name="fld-c64_1d_args.srcoff"></a>`srcOff` | `int` |  |
| <a name="fld-c64_1d_args.dst"></a>`dst` | `Word8Array.array` |  |
| <a name="fld-c64_1d_args.dstoff"></a>`dstOff` | `int` |  |

### <a name="type-r2c_f32_args"></a>`r2c_f32_args`

```sml
type r2c_f32_args = {
  n : int,
  src : Word8Vector.vector, srcOff : int,
  dst : Word8Array.array, dstOff : int
}
```

Packed single-precision real-to-complex 1-D FFT descriptor (little-endian bytes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-r2c_f32_args.n"></a>`n` | `int` |  |
| <a name="fld-r2c_f32_args.src"></a>`src` | `Word8Vector.vector` |  |
| <a name="fld-r2c_f32_args.srcoff"></a>`srcOff` | `int` |  |
| <a name="fld-r2c_f32_args.dst"></a>`dst` | `Word8Array.array` |  |
| <a name="fld-r2c_f32_args.dstoff"></a>`dstOff` | `int` |  |

### <a name="type-c2r_f32_args"></a>`c2r_f32_args`

```sml
type c2r_f32_args = {
  n : int,
  src : Word8Vector.vector, srcOff : int,
  dst : Word8Array.array, dstOff : int
}
```

Packed single-precision complex-to-real 1-D FFT descriptor (little-endian bytes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-c2r_f32_args.n"></a>`n` | `int` |  |
| <a name="fld-c2r_f32_args.src"></a>`src` | `Word8Vector.vector` |  |
| <a name="fld-c2r_f32_args.srcoff"></a>`srcOff` | `int` |  |
| <a name="fld-c2r_f32_args.dst"></a>`dst` | `Word8Array.array` |  |
| <a name="fld-c2r_f32_args.dstoff"></a>`dstOff` | `int` |  |

### <a name="type-dct_f64_args"></a>`dct_f64_args`

```sml
type dct_f64_args = {
  dctType : int, n : int,
  src : RealVector.vector, srcOff : int,
  dst : RealArray.array, dstOff : int
}
```

Double-precision 1-D DCT Type `dctType` (1..4) descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dct_f64_args.dcttype"></a>`dctType` | `int` |  |
| <a name="fld-dct_f64_args.n"></a>`n` | `int` |  |
| <a name="fld-dct_f64_args.src"></a>`src` | `RealVector.vector` |  |
| <a name="fld-dct_f64_args.srcoff"></a>`srcOff` | `int` |  |
| <a name="fld-dct_f64_args.dst"></a>`dst` | `RealArray.array` |  |
| <a name="fld-dct_f64_args.dstoff"></a>`dstOff` | `int` |  |

### <a name="type-dst_f64_args"></a>`dst_f64_args`

```sml
type dst_f64_args = {
  dstType : int, n : int,
  src : RealVector.vector, srcOff : int,
  dst : RealArray.array, dstOff : int
}
```

Double-precision 1-D DST Type `dstType` (1..4) descriptor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dst_f64_args.dsttype"></a>`dstType` | `int` |  |
| <a name="fld-dst_f64_args.n"></a>`n` | `int` |  |
| <a name="fld-dst_f64_args.src"></a>`src` | `RealVector.vector` |  |
| <a name="fld-dst_f64_args.srcoff"></a>`srcOff` | `int` |  |
| <a name="fld-dst_f64_args.dst"></a>`dst` | `RealArray.array` |  |
| <a name="fld-dst_f64_args.dstoff"></a>`dstOff` | `int` |  |

### <a name="type-backend"></a>`backend`

```sml
type backend = {
  name : string,
  minSize : int,
  fftC128 : (c128_1d_args -> unit) option,
  rfftF64 : (r2c_f64_args -> unit) option,
  irfftF64 : (c2r_f64_args -> unit) option,
  fftC64 : (c64_1d_args -> unit) option,
  rfftF32 : (r2c_f32_args -> unit) option,
  irfftF32 : (c2r_f32_args -> unit) option,
  dctF64 : (dct_f64_args -> unit) option,
  dstF64 : (dst_f64_args -> unit) option
}
```

Pluggable accelerator interface; `NONE` fields fall back to pure-SML kernels.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-backend.name"></a>`name` | `string` |  |
| <a name="fld-backend.minsize"></a>`minSize` | `int` |  |
| <a name="fld-backend.fftc128"></a>`fftC128` | `(c128_1d_args -> unit) option` |  |
| <a name="fld-backend.rfftf64"></a>`rfftF64` | `(r2c_f64_args -> unit) option` |  |
| <a name="fld-backend.irfftf64"></a>`irfftF64` | `(c2r_f64_args -> unit) option` |  |
| <a name="fld-backend.fftc64"></a>`fftC64` | `(c64_1d_args -> unit) option` |  |
| <a name="fld-backend.rfftf32"></a>`rfftF32` | `(r2c_f32_args -> unit) option` |  |
| <a name="fld-backend.irfftf32"></a>`irfftF32` | `(c2r_f32_args -> unit) option` |  |
| <a name="fld-backend.dctf64"></a>`dctF64` | `(dct_f64_args -> unit) option` |  |
| <a name="fld-backend.dstf64"></a>`dstF64` | `(dst_f64_args -> unit) option` |  |

### <a name="val-purebackend"></a>`pureBackend`

```sml
val pureBackend : backend
```

Built-in pure-SML FFT backend with all callbacks set to `NONE`.

### <a name="val-currentbackend"></a>`currentBackend`

```sml
val currentBackend : unit -> backend
```

`currentBackend ()` returns the currently active FFT backend.

**Example** `#name (currentBackend ()) = "pure-sml"`

### <a name="val-registerbackend"></a>`registerBackend`

```sml
val registerBackend : backend -> unit
```

`registerBackend b` sets the global active FFT backend to `b`.

### <a name="val-withbackend"></a>`withBackend`

```sml
val withBackend : backend -> (unit -> 'a) -> 'a
```

`withBackend b f` runs `f ()` with backend `b` and restores the previous backend on return or raise.

---

<sub>Generated by runedoc from lib/fft/fft\_backend\_sig.sml; do not edit.</sub>
