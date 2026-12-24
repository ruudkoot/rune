(* Pluggable FFT and trigonometric transform accelerator hook registry.

   Implements: FFT_BACKEND *)
structure FftBackend :> FFT_BACKEND =
struct
  datatype direction = Forward | Inverse

  type c128_1d_args = {
    n : int, dir : direction,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  type r2c_f64_args = {
    n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  type c2r_f64_args = {
    n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  type c64_1d_args = {
    n : int, dir : direction,
    src : Word8Vector.vector, srcOff : int,
    dst : Word8Array.array, dstOff : int
  }

  type r2c_f32_args = {
    n : int,
    src : Word8Vector.vector, srcOff : int,
    dst : Word8Array.array, dstOff : int
  }

  type c2r_f32_args = {
    n : int,
    src : Word8Vector.vector, srcOff : int,
    dst : Word8Array.array, dstOff : int
  }

  type dct_f64_args = {
    dctType : int, n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

  type dst_f64_args = {
    dstType : int, n : int,
    src : RealVector.vector, srcOff : int,
    dst : RealArray.array, dstOff : int
  }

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

  val pureBackend : backend = {
    name = "pure-sml",
    minSize = 0,
    fftC128 = NONE,
    rfftF64 = NONE,
    irfftF64 = NONE,
    fftC64 = NONE,
    rfftF32 = NONE,
    irfftF32 = NONE,
    dctF64 = NONE,
    dstF64 = NONE
  }

  val activeBackend : backend ref = ref pureBackend

  fun currentBackend () : backend = !activeBackend

  fun registerBackend (b : backend) : unit =
    activeBackend := b

  fun withBackend (b : backend) (f : unit -> 'a) : 'a =
    let
      val prev = !activeBackend
      val () = activeBackend := b
      val res = f () handle ex => (activeBackend := prev; raise ex)
    in
      activeBackend := prev;
      res
    end
end
