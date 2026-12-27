(* Lightweight unboxed `RealVector`-backed bulk physical quantity arrays.

   Stores one shared `Unit.t` per vector for O(1) dimensional checks and zero
   `lib/tensor` dependency.

   Area: Science and engineering *)
signature QUANTITY_VEC =
sig
  (* Immutable 1D array of IEEE-754 binary64 values sharing a single `Unit.t`. *)
  type t

  (* ---- Construction & Extraction ---- *)

  (* `fromVector (v, u)` wraps `v` with linear unit `u`; enforces `UnitLimits.default`. *)
  val fromVector : RealVector.vector * Unit.t -> t

  (* `fromVectorWith lim (v, u)` wraps `v` with linear unit `u` enforcing `lim`. *)
  val fromVectorWith : UnitLimits.t -> RealVector.vector * Unit.t -> t

  (* `fromList (xs, u)` constructs a `QuantityVec.t` from `xs` in linear unit `u`. *)
  val fromList : real list * Unit.t -> t

  (* `fromQuantities qs` converts a non-empty list of compatible `Quantity.t` values into a `QuantityVec.t` in the unit of the first element. *)
  val fromQuantities : Quantity.t list -> t

  (* `tabulate (n, f, u)` builds a length-`n` vector in unit `u` with element `i` given by `f i`. *)
  val tabulate : int * (int -> real) * Unit.t -> t

  (* `fill (n, x, u)` builds a length-`n` constant vector of `x u`. *)
  val fill : int * real * Unit.t -> t

  (* `length v` returns the number of elements in `v`. *)
  val length : t -> int

  (* `unit v` returns the shared `Unit.t` of `v`. *)
  val unit : t -> Unit.t

  (* `dimension v` returns `Unit.dimension (unit v)`. *)
  val dimension : t -> Dimension.t

  (* `toVector v` returns the underlying unboxed `RealVector.vector` in `unit v`. *)
  val toVector : t -> RealVector.vector

  (* `toList v` returns the elements of `v` as a `real list` in `unit v`. *)
  val toList : t -> real list

  (* `toQuantities v` materializes each element of `v` as a `Quantity.t`. *)
  val toQuantities : t -> Quantity.t vector

  (* `sub (v, i)` returns the `i`-th element of `v` as a `Quantity.t`. *)
  val sub : t * int -> Quantity.t

  (* `slice (v, start, len)` extracts a contiguous sub-vector sharing `unit v`. *)
  val slice : t * int * int -> t

  (* ---- Conversions ---- *)

  (* `convert (v, dst)` converts every element of `v` into `dst` with one O(1) conversion plan. *)
  val convert : t * Unit.t -> t

  (* `convertWith policy (v, dst)` converts `v` into `dst` under `policy`. *)
  val convertWith : UnitConvert.policy -> t * Unit.t -> t

  (* `toBase (reg, v)` converts `v` into coherent base units of `reg`. *)
  val toBase : UnitRegistry.t * t -> t

  (* `toCompact {binary} v` picks a compact SI or IEC prefix based on the median/RMS magnitude of `v`. *)
  val toCompact : {binary : bool} -> t -> t

  (* ---- Elementwise Arithmetic & Reductions ---- *)

  (* `add (a, b)` converts `b` to `unit a` and performs elementwise addition. *)
  val add : t * t -> t

  (* `subVec (a, b)` converts `b` to `unit a` and performs elementwise subtraction. *)
  val subVec : t * t -> t

  (* `mulElem (a, b)` computes elementwise product `a_i * b_i` in `Unit.mul (unit a, unit b)`. *)
  val mulElem : t * t -> t

  (* `divElem (a, b)` computes elementwise quotient `a_i / b_i` in `Unit.divOp (unit a, unit b)`. *)
  val divElem : t * t -> t

  (* `scale (k, v)` scales every element of `v` by dimensionless `k`. *)
  val scale : real * t -> t

  (* `scaleQty (q, v)` multiplies every element of `v` by scalar quantity `q`. *)
  val scaleQty : Quantity.t * t -> t

  (* `neg v` negates every element of `v`. *)
  val neg : t -> t

  (* `abs v` takes the elementwise absolute value of `v`. *)
  val abs : t -> t

  (* `sqrt v` takes the elementwise square root of `v`, halving unit exponents. *)
  val sqrt : t -> t

  (* `dot (a, b)` computes the Euclidean inner product `sum(a_i * b_i)` in `Unit.mul (unit a, unit b)`. *)
  val dot : t * t -> Quantity.t

  (* `sum v` returns the compensated sum of `v` in `unit v`. *)
  val sum : t -> Quantity.t

  (* `mean v` returns the arithmetic mean of non-empty `v` in `unit v`. *)
  val mean : t -> Quantity.t

  (* `norm2 v` returns the overflow-safe Euclidean 2-norm `||v||_2` in `unit v`. *)
  val norm2 : t -> Quantity.t

  (* `min v` returns the minimum element of non-empty `v` in `unit v`. *)
  val min : t -> Quantity.t

  (* `max v` returns the maximum element of non-empty `v` in `unit v`. *)
  val max : t -> Quantity.t

  (* `mapValues f v` maps `f` over raw numeric values preserving `unit v`. *)
  val mapValues : (real -> real) -> t -> t
end
