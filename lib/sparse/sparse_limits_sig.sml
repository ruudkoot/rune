(* Pre-allocation and factorization resource limits shared across
   `lib/sparse`, `lib/sparse/io`, and `lib/sparse/plot`.

   Area: Numerical computing and statistics

   Equivalents: SuiteSparse memory/fill caps; `TensorLimits`, `FftLimits`, and
   `StatsLimits`. *)
signature SPARSE_LIMITS =
sig
  (* Pre-allocation and factorization resource bounds guarding against adversarial inputs and runaway fill. *)
  type t = {
    maxDim : int,                (* Maximum allowed matrix or tensor dimension extent. *)
    maxNnz : int,                (* Maximum allowed stored non-zeros in a sparse matrix or tensor. *)
    maxFactorNnz : int,          (* Maximum allowed non-zeros in a direct factorization. *)
    maxDenseBytes : IntInf.int,  (* Maximum dense materialization byte count. *)
    maxFormatBytes : IntInf.int, (* Maximum decompressed or parsed file payload byte count. *)
    maxTensorRank : int,         (* Maximum allowed sparse tensor rank. *)
    maxBlockSize : int           (* Maximum allowed BSR/BSC block dimension. *)
  }

  (* Default resource bounds allowing large scientific problems while rejecting shape/fill bombs. *)
  val default : t

  (* Conservative resource bounds suitable for untrusted file ingestion under tight memory limits. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale problems within 31-bit integer range. *)
  val unlimited : t

  (* `validate lim` checks that every resource bound in `lim` is strictly positive.

     Raises: `SparseError.Error` (`InvalidOption`) if any bound in `lim` is `<= 0`. *)
  val validate : t -> unit
end
