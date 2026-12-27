(* Pre-allocation and solver resource bounds shared across `lib/tensor` and
   `lib/tensor/io` to guard against shape-overflow and header bombs.

   Area: Numerical computing and statistics

   Equivalents: NumPy array size guards; PyTorch / `safetensors` allocation
   bounds; `SparseLimits` and `FftLimits`.

   See also: `TENSOR_ERROR` *)
signature TENSOR_LIMITS =
sig
  (* Pre-allocation resource bounds for untrusted `.npy`/`.npz`/`.safetensors`
     and `asStrided` / `einsum` / LAPACK operations. *)
  type t = {
    maxRank : int,            (* Maximum allowed tensor rank (number of dimensions). *)
    maxElements : IntInf.int, (* Maximum allowed total element count in one tensor. *)
    maxBytes : IntInf.int,    (* Maximum allowed raw tensor buffer byte size. *)
    maxHeaderBytes : int,     (* Maximum allowed `.npy` or `.safetensors` header byte size. *)
    maxEntries : int,         (* Maximum allowed array/tensor entries in `.npz` or `.safetensors`. *)
    maxEinsumOperands : int,  (* Maximum allowed operand count in a single `einsum` contraction. *)
    maxLapackIter : int       (* Maximum allowed iterative solver or QR/QZ sweep multiplier. *)
  }

  (* Default resource bounds rejecting shape-overflow bombs while allowing large arrays. *)
  val default : t

  (* Conservative resource bounds suitable for untrusted file ingestion under tight 16 MiB heaps. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale problems within 31-bit integer range. *)
  val unlimited : t

  (* `validate lim` checks that every resource bound in `lim` is strictly positive (`> 0`).

     Raises: `TensorError.Error` (`LimitExceeded`) if any bound in `lim` is `<= 0`. *)
  val validate : t -> unit
end
