(* Shallow vendor-isolated Google OR-Tools v10.0 utility compatibility facade.

   Wraps `Domain`, `PiecewiseLinearFunction`, and `AffineRelation` as pure
   immutable adapters delegating strictly to `lib/fd`, `lib/math/opt`, and
   `lib/collections`.

   Area: Mathematics

   Equivalents: Google OR-Tools v10.0 `ortools/util/sorted_interval_list.h`,
   `ortools/util/piecewise_linear_function.h`, `ortools/util/affine_relation.h`,
   `ortools/util/range_minimum_query.h`.

   See also: `FD_DOMAIN`, `AFFINE_RELATION`, `PIECEWISE_LINEAR`, `SPARSE_TABLE` *)
signature ORTOOLS_UTIL =
sig
  (* Alias for `FdDomain.t` matching OR-Tools `Domain`. *)
  type domain = FdDomain.t

  (* Alias for `PiecewiseLinear.t` matching OR-Tools `PiecewiseLinearFunction`. *)
  type pwl = PiecewiseLinear.t

  (* Alias for `AffineRelation.t` matching OR-Tools `AffineRelation`. *)
  type affine_relation = AffineRelation.t

  (* `domainFromValues xs` builds a `domain` from an arbitrary list of integer values. *)
  val domainFromValues : IntInf.int list -> domain

  (* `domainFromFlatIntervals xs` builds a `domain` from flattened `[lo0, hi0, ...]` pairs.

     Raises: `Domain` if `length xs` is odd. *)
  val domainFromFlatIntervals : IntInf.int list -> domain

  (* `domainFlattenedIntervals d` returns flattened `[lo0, hi0, ...]` pairs for bounded `d`. *)
  val domainFlattenedIntervals : domain -> IntInf.int list option

  (* `domainUnion (a, b)` computes `FdDomain.union (a, b)`. *)
  val domainUnion : domain * domain -> domain

  (* `domainIntersection (a, b)` computes `FdDomain.inter (a, b)`. *)
  val domainIntersection : domain * domain -> domain

  (* `domainComplement d` computes `FdDomain.complement d`. *)
  val domainComplement : domain -> domain

  (* `domainInverseMul (d, c)` computes `FdDomain.inverseMul (d, c)`.

     Raises: `Domain` if `c = 0`. *)
  val domainInverseMul : domain * IntInf.int -> domain

  (* `pwlFromPoints pts` constructs a `PiecewiseLinearFunction` from `(x, y)` knots.

     Raises: `OptError.Error` if `x` values are not strictly increasing or any slope is non-integral. *)
  val pwlFromPoints : (IntInf.int * IntInf.int) list -> pwl

  (* `pwlValue (f, x)` evaluates `PiecewiseLinear.eval (f, x)`. *)
  val pwlValue : pwl * IntInf.int -> IntInf.int option

  (* `pwlAdd (f, g)` sums two piecewise-linear functions over their shared domain. *)
  val pwlAdd : pwl * pwl -> pwl

  (* `affineEmpty` is `AffineRelation.empty`. *)
  val affineEmpty : affine_relation

  (* `affineTryAdd (x, y, coeff, offset) r` delegates to `AffineRelation.tryAdd`.

     Raises: `Domain` if `x < 0`, `y < 0`, or `coeff = 0`. *)
  val affineTryAdd : int * int * IntInf.int * IntInf.int -> affine_relation -> AffineRelation.try_result

  (* `affineGet (x, r)` delegates to `AffineRelation.get`.

     Raises: `Domain` if `x < 0`. *)
  val affineGet : int * affine_relation -> AffineRelation.relation
end
