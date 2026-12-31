(* Immutable exact arbitrary-precision (`IntInf.int`) piecewise-linear functions.

   Represents disjoint closed affine integer segments with point/range
   evaluation, affine shifts/scaling, pointwise addition/subtraction, convexity
   checks, and automatic collinear segment merging.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools v10.0 `ortools/util/piecewise_linear_function.h`
   (`PiecewiseLinearFunction`, `PiecewiseSegment`).

   See also: `OPT_ERROR`, `OPT_MODEL`, `FD_DOMAIN` *)
signature PIECEWISE_LINEAR =
sig
  (* Single closed affine segment on `[startX, endX]` with value `startY + slope * (x - startX)`. *)
  type segment = {
    startX : IntInf.int, (* Inclusive left x-endpoint (`startX <= endX`). *)
    endX : IntInf.int,   (* Inclusive right x-endpoint. *)
    startY : IntInf.int, (* Exact function value at `startX`. *)
    slope : IntInf.int   (* Exact integer slope over `[startX, endX]`. *)
  }

  (* Immutable canonical piecewise-linear function with sorted merged segments. *)
  type t

  (* Empty piecewise-linear function defined nowhere. *)
  val empty : t

  (* `fromSegments segs` validates, sorts, and merges contiguous collinear segments into `t`.

     Raises: `OptError.Error` (`InvalidModel`) if any segment has `startX > endX` or overlapping segments disagree. *)
  val fromSegments : segment list -> t

  (* `fromPoints pts` builds a continuous piecewise-linear function from sorted `(x, y)` knots.

     Raises: `OptError.Error` (`InvalidModel`) if `x` values are not strictly increasing or any slope is non-integral. *)
  val fromPoints : (IntInf.int * IntInf.int) list -> t

  (* `segments f` returns the canonical sorted merged list of segments of `f`. *)
  val segments : t -> segment list

  (* `inDomain (f, x)` returns `true` iff `x` belongs to the domain of `f`. *)
  val inDomain : t * IntInf.int -> bool

  (* `eval (f, x)` evaluates `f(x)`, returning `SOME y` if `x` is in domain and `NONE` otherwise. *)
  val eval : t * IntInf.int -> IntInf.int option

  (* `rangeBounds (f, lo, hi)` returns `SOME {minY, maxY}` over `dom(f) intersect [lo, hi]`. *)
  val rangeBounds : t * IntInf.int * IntInf.int -> {minY : IntInf.int, maxY : IntInf.int} option

  (* `isConvex f` returns `true` iff `f` is contiguous with non-decreasing slopes. *)
  val isConvex : t -> bool

  (* `isNonDecreasing f` returns `true` iff `f(x1) <= f(x2)` for all `x1 <= x2` in domain. *)
  val isNonDecreasing : t -> bool

  (* `addConstantX (dx, f)` shifts the domain horizontally: `g(x) = f(x - dx)`. *)
  val addConstantX : IntInf.int * t -> t

  (* `addConstantY (dy, f)` shifts the range vertically: `g(x) = f(x) + dy`. *)
  val addConstantY : IntInf.int * t -> t

  (* `scaleY (c, f)` scales all segment values and slopes by exact integer `c`. *)
  val scaleY : IntInf.int * t -> t

  (* `add (f, g)` returns the pointwise sum `f + g` over the intersection of their domains. *)
  val add : t * t -> t

  (* `sub (f, g)` returns the pointwise difference `f - g` over the intersection of their domains. *)
  val sub : t * t -> t
end
