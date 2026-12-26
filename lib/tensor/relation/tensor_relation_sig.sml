(* Zero-copy cross-library tensor bridge between `lib/tensor` and `lib/relation`
   (`RelCol.col_data`).

   Area: Numerical computing and statistics

   Equivalents: Pandas / Polars `to_numpy`; PyArrow NumPy zero-copy bridge. *)
signature TENSOR_RELATION =
sig
  (* `fromRelColF64 d` wraps a non-null `RelCol.KReal` column as 1-D `f64` in O(1) zero-copy.

     Raises: `TensorError` with `UnsupportedDtype` or `InvalidFormat` if non-real or nullable. *)
  val fromRelColF64 : RelCol.col_data -> Tensor.f64

  (* `toRelColF64 (col, t)` wraps 1-D `f64` tensor `t` as a `RelCol.col_data` in O(1) if contiguous.

     Raises: `TensorError` with `ShapeMismatch` if `t` is not 1-D. *)
  val toRelColF64 : real RelCol.col * Tensor.f64 -> RelCol.col_data
end
