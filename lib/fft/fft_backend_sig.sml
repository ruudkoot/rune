(* Pluggable FFT and trigonometric transform accelerator hook registry.

   Provides a pure-SML default backend and scoped registration hooks for
   external native FFT libraries (`libfftw3`, `vDSP`, `PocketFFT`, `cuFFT`)
   without introducing FFI dependencies into `lib/fft`.

   The transforms of `Fft` and `Dct` ask for the active backend each time they
   are called, and those of `Stft` for each frame; a plan of `FftPlan` is the
   pure-SML kernels' own.

   Equivalents: `scipy.fft.set_backend`, FFTW planner backends, and
   `Blas.backend` / `Lapack.backend`.

   Area: Numerical computing and statistics *)
signature FFT_BACKEND =
sig
  (* Transform direction selector passed to complex 1-D backend callbacks. *)
  datatype direction =
      Forward (* Forward DFT with negative exponent `exp(-2*pi*i*j*k/n)`. *)
    | Inverse (* Unnormalized inverse DFT with positive exponent `exp(+2*pi*i*j*k/n)`. *)

  (* Interleaved double-precision complex 1-D FFT descriptor (`2 * n` reals). *)
  type c128_1d_args = {
    n : int, dir : direction,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  (* Double-precision real-to-complex 1-D FFT descriptor (`n` reals -> `2 * (n div 2 + 1)` reals). *)
  type r2c_f64_args = {
    n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  (* Double-precision complex-to-real 1-D FFT descriptor (`2 * (n div 2 + 1)` reals -> `n` reals). *)
  type c2r_f64_args = {
    n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  (* Packed single-precision complex 1-D FFT descriptor (`8 * n` little-endian bytes). *)
  type c64_1d_args = {
    n : int, dir : direction,
    src : Word8Vector.vector, srcOff : int,
    dst : Word8Array.array, dstOff : int
  }

  (* Packed single-precision real-to-complex 1-D FFT descriptor (little-endian bytes). *)
  type r2c_f32_args = {
    n : int,
    src : Word8Vector.vector, srcOff : int,
    dst : Word8Array.array, dstOff : int
  }

  (* Packed single-precision complex-to-real 1-D FFT descriptor (little-endian bytes). *)
  type c2r_f32_args = {
    n : int,
    src : Word8Vector.vector, srcOff : int,
    dst : Word8Array.array, dstOff : int
  }

  (* Double-precision 1-D DCT Type `dctType` (1..4) descriptor. *)
  type dct_f64_args = {
    dctType : int, n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  (* Double-precision 1-D DST Type `dstType` (1..4) descriptor. *)
  type dst_f64_args = {
    dstType : int, n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  (* Pluggable accelerator interface; `NONE` fields fall back to pure-SML kernels. *)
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

  (* Built-in pure-SML FFT backend with all callbacks set to `NONE`. *)
  val pureBackend : backend

  (* `currentBackend ()` returns the currently active FFT backend.

     Example: `#name (currentBackend ()) = "pure-sml"` *)
  val currentBackend : unit -> backend

  (* `registerBackend b` sets the global active FFT backend to `b`. *)
  val registerBackend : backend -> unit

  (* `withBackend b f` runs `f ()` with backend `b` and restores the previous backend on return or raise. *)
  val withBackend : backend -> (unit -> 'a) -> 'a
end
