(* Reusable immutable 1-D FFT plans, prime/smooth length helpers, and
   zero-allocation in-place / out-of-place execution over unboxed arrays and
   mutable tensors.

   Equivalents: FFTW `fftw_plan_dft_1d` / `fftw_plan_dft_r2c_1d`,
   Rust `rustfft::FftPlanner`, and `scipy.fft.next_fast_len`.

   Area: Numerical computing and statistics *)
signature FFT_PLAN =
sig
  (* Normalization convention shared by complex and real transforms. *)
  datatype norm =
      Backward     (* Forward unscaled; inverse scaled by `1 / n` (NumPy/SciPy default). *)
    | Ortho        (* Both forward and inverse scaled by `1 / sqrt(n)` (unitary Parseval). *)
    | Forward      (* Forward scaled by `1 / n`; inverse unscaled. *)
    | Unnormalized (* Both forward and inverse unscaled (FFTW raw DFT; round-trip scales by `n`). *)

  (* Primary algorithmic strategy selected for a planned transform length. *)
  datatype algorithm =
      SplitRadix (* Recursive decimation-in-frequency split-radix for powers of two `>= 64`. *)
    | MixedRadix (* Auto-sorting Stockham mixed-radix with unrolled `{2, 3, 4, 5, 7, 8}` codelets. *)
    | Rader      (* Rader cyclic convolution for medium prime factors (`11 <= p <= 2048` or smooth `p - 1`). *)
    | Bluestein  (* Bluestein chirp-z transform via smooth convolution for large prime lengths. *)

  (* Diagnostic summary describing a compiled `c128_plan` or `rfft_plan`. *)
  type plan_info = {
    length : int,
    factors : int list,
    algorithm : algorithm,
    estimatedBytes : int
  }

  (* Opaque immutable plan for arbitrary-length 1-D `C128` transforms. *)
  type c128_plan

  (* Opaque immutable plan for arbitrary-length 1-D `F64 <-> C128` real-to-complex transforms. *)
  type rfft_plan

  (* Opaque reusable scratch workspace allocated once per plan for zero-allocation execution. *)
  type c128_scratch

  (* `factorize n` decomposes positive integer `n` into execution radices prioritizing `{8, 4, 2, 5, 3, 7}`.

     Raises: `FftError.FftError` (`FftError.InvalidLength`) if `n <= 0`.

     Example: `factorize 12 = [4, 3]` *)
  val factorize : int -> int list

  (* `nextFastLen n` returns the smallest 5-smooth integer `>= n` (for `n >= 1`).

     Equivalents: `scipy.fft.next_fast_len`

     Raises: `FftError.FftError` (`FftError.InvalidLength`) if `n < 0`.

     Example: `nextFastLen 7 = 8` *)
  val nextFastLen : int -> int

  (* `nextFastLen7 n` returns the smallest 7-smooth integer `>= n`.

     Raises: `FftError.FftError` (`FftError.InvalidLength`) if `n < 0`.

     Example: `nextFastLen7 7 = 7` *)
  val nextFastLen7 : int -> int

  (* `prevFastLen n` returns the largest 5-smooth integer `<= n`.

     Raises: `FftError.FftError` (`FftError.InvalidLength`) if `n <= 0`.

     Example: `prevFastLen 7 = 6` *)
  val prevFastLen : int -> int

  (* `planC128 n` builds a reusable 1-D complex FFT plan of length `n` under `FftError.defaultLimits`.

     Raises: `FftError.FftError` (`FftError.InvalidLength` or `FftError.LimitExceeded`). *)
  val planC128 : int -> c128_plan

  (* `planC128WithLimits limits n` builds a 1-D complex FFT plan of length `n` enforcing `limits` pre-allocation.

     Raises: `FftError.FftError` (`FftError.InvalidLength` or `FftError.LimitExceeded`). *)
  val planC128WithLimits : FftError.limits -> int -> c128_plan

  (* `planRfft n` builds a reusable 1-D real-to-complex FFT plan of length `n` under `FftError.defaultLimits`.

     Raises: `FftError.FftError` (`FftError.InvalidLength` or `FftError.LimitExceeded`). *)
  val planRfft : int -> rfft_plan

  (* `planRfftWithLimits limits n` builds a 1-D real-to-complex FFT plan of length `n` enforcing `limits` pre-allocation.

     Raises: `FftError.FftError` (`FftError.InvalidLength` or `FftError.LimitExceeded`). *)
  val planRfftWithLimits : FftError.limits -> int -> rfft_plan

  (* `c128Info plan` returns the diagnostic length, factors, algorithm, and memory footprint of `plan`. *)
  val c128Info : c128_plan -> plan_info

  (* `rfftInfo plan` returns the diagnostic length, factors, algorithm, and memory footprint of `plan`. *)
  val rfftInfo : rfft_plan -> plan_info

  (* `allocScratch plan` allocates a reusable scratch workspace compatible with `plan`. *)
  val allocScratch : c128_plan -> c128_scratch

  (* `allocRfftScratch plan` allocates a reusable scratch workspace compatible with `plan`. *)
  val allocRfftScratch : rfft_plan -> c128_scratch

  (* `execC128InPlace (plan, scratch) {forward, norm} arr` transforms interleaved `arr[0 .. 2*n-1]` in place without heap allocation.

     Raises: `FftError.FftError` (`FftError.ShapeMismatch`) if `arr` or `scratch` is smaller than required. *)
  val execC128InPlace : c128_plan * c128_scratch -> {forward : bool, norm : norm} -> RealArray.array -> unit

  (* `execC128SplitInPlace (plan, scratch) {forward, norm} (re, im)` transforms `re[0 .. n-1]` and `im[0 .. n-1]` in place, leaving indices `>= n` untouched.

     Raises: `FftError.FftError` (`FftError.ShapeMismatch`) if either array has length `< n` or `scratch` is undersized. *)
  val execC128SplitInPlace : c128_plan * c128_scratch -> {forward : bool, norm : norm} -> RealArray.array * RealArray.array -> unit

  (* `execRfftInto (plan, scratch) {norm} {src, dst}` computes the real-to-complex FFT of `src[0 .. n-1]` into interleaved `dst[0 .. 2*(n div 2 + 1)-1]`.

     Raises: `FftError.FftError` (`FftError.ShapeMismatch`) on mismatched vector/array or scratch lengths. *)
  val execRfftInto : rfft_plan * c128_scratch -> {norm : norm} -> {src : RealVector.vector, dst : RealArray.array} -> unit

  (* `execIrfftInto (plan, scratch) {norm} {src, dst}` computes the complex-to-real inverse FFT of `src` into `dst[0 .. n-1]`, ignoring imaginary DC/Nyquist parts.

     Raises: `FftError.FftError` (`FftError.ShapeMismatch`) on mismatched vector/array or scratch lengths. *)
  val execIrfftInto : rfft_plan * c128_scratch -> {norm : norm} -> {src : RealVector.vector, dst : RealArray.array} -> unit

  (* `execMutC128 plan {forward, norm} m` executes the 1-D C128 transform in place along the last axis of mutable tensor `m`.

     Raises: `FftError.FftError` (`FftError.InvalidShape` or `FftError.ShapeMismatch`) if `m` is 0-D or its last axis differs from `plan` length. *)
  val execMutC128 : c128_plan -> {forward : bool, norm : norm} -> TensorDtype.complex128 Tensor.Mut.t -> unit
end
