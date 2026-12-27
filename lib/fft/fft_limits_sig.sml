(* Pre-allocation resource bounds shared across `lib/fft`, `lib/fft/autograd`,
   and `lib/fft/plot` to guard against oversized plans, NUFFT grids, and
   wavelet/STFT segment bombs.

   Area: Numerical computing and statistics

   Equivalents: `FFTW` planner memory policies; `scipy.fft` size guards;
   `TensorLimits` and `SparseLimits`.

   See also: `FFT_ERROR` *)
signature FFT_LIMITS =
sig
  (* Pre-allocation resource bounds enforced before allocating large plans or grids. *)
  type t = {
    maxElements : IntInf.int,  (* Maximum total elements in an output transform tensor. *)
    maxPlanBytes : IntInf.int, (* Maximum workspace/twiddle byte size for a reusable FFT plan. *)
    maxRank : int,             (* Maximum supported tensor rank for N-D transforms. *)
    maxNufftGrid : IntInf.int, (* Maximum oversampled NUFFT spreading grid cell count. *)
    maxSegments : int,         (* Maximum STFT / Welch / spectrogram time segments. *)
    maxWaveletLevel : int      (* Maximum discrete wavelet decomposition depth. *)
  }

  (* Production resource bounds permitting large transforms while blocking overflow bombs. *)
  val default : t

  (* Tight resource bounds suitable for untrusted inputs and bounded 16 MiB heap tests. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale scientific workloads. *)
  val unlimited : t

  (* `validate lim` checks that every resource bound in `lim` is strictly positive (`> 0`).

     Raises: `FftError.Error` (`InvalidArgument`) if any bound in `lim` is `<= 0`. *)
  val validate : t -> unit
end
