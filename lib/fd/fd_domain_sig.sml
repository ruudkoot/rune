(* Finite-domain integer sets represented as canonical sorted disjoint
   non-adjacent closed intervals over arbitrary-precision integers.

   A domain is a value representing a subset of the integers, possibly
   unbounded below (`NegInf`) or above (`PosInf`). Consecutive intervals
   always have a gap of at least one integer between them, so `empty` is
   represented by the empty list, `universal` by `[(NegInf, PosInf)]`, and
   two domains are equal if and only if their interval lists agree.

   Area: Logic and solvers

   Equivalents: Google OR-Tools v10.0 `ortools/util/sorted_interval_list.h`
   (`Domain`, `SortedDisjointIntervalList`); Gecode `IntSet`. *)
signature FD_DOMAIN =
sig
  (* ---- Types ---- *)

  (* An endpoint of a closed integer interval. *)
  datatype bound =
      NegInf                    (* negative infinity, below every integer *)
    | Finite of IntInf.int      (* a finite arbitrary-precision integer *)
    | PosInf                    (* positive infinity, above every integer *)

  (* A canonical set of arbitrary-precision integers. *)
  type t

  (* ---- Bounds ---- *)

  (* `compareBound (a, b)` compares `a` and `b` with `NegInf < Finite x < PosInf`.

     Example: `compareBound (NegInf, Finite 0) = LESS` *)
  val compareBound : bound * bound -> order

  (* `minBound (a, b)` is the smaller of `a` and `b` under `compareBound`.

     Example: `minBound (Finite 3, PosInf) = Finite 3` *)
  val minBound : bound * bound -> bound

  (* `maxBound (a, b)` is the larger of `a` and `b` under `compareBound`.

     Example: `maxBound (NegInf, Finite 3) = Finite 3` *)
  val maxBound : bound * bound -> bound

  (* ---- Constructors ---- *)

  (* The empty domain, containing no integers. *)
  val empty : t

  (* The universal domain, containing every integer from `NegInf` to `PosInf`. *)
  val universal : t

  (* `singleton x` is the domain containing only the integer `x`.

     Example: `isSingleton (singleton 42) = SOME 42` *)
  val singleton : IntInf.int -> t

  (* `interval (lo, hi)` is the closed interval of integers between `lo` and `hi`.

     Returns `empty` whenever `lo` exceeds `hi`, `lo` is `PosInf`, or `hi` is
     `NegInf`.

     Example: `size (interval (Finite 1, Finite 5)) = SOME 5` *)
  val interval : bound * bound -> t

  (* `fromList xs` is the domain containing exactly the integers in `xs`.

     Example: `intervals (fromList [3, 1, 2, 5]) = [(Finite 1, Finite 3), (Finite 5, Finite 5)]` *)
  val fromList : IntInf.int list -> t

  (* `fromIntervals is` is the union of all closed intervals in `is`, normalized.

     Example: `intervals (fromIntervals [(Finite 4, Finite 5), (Finite 1, Finite 3)]) = [(Finite 1, Finite 5)]` *)
  val fromIntervals : (bound * bound) list -> t

  (* `fromFlatIntervals xs` builds a finite domain from flattened `[lo0, hi0, ...]` pairs.

     Empty pairs with `lo > hi` are skipped, and overlapping or adjacent
     intervals are normalized.

     Equivalents: OR-Tools `Domain::FromFlatIntervals`.

     Example: `intervals (fromFlatIntervals [4, 5, 1, 3]) = [(Finite 1, Finite 5)]`

     Raises: `Domain` if `length xs` is odd. *)
  val fromFlatIntervals : IntInf.int list -> t

  (* ---- Queries ---- *)

  (* `isEmpty d` is `true` if `d` contains no integers.

     Example: `isEmpty empty = true` *)
  val isEmpty : t -> bool

  (* `isSingleton d` is `SOME x` if `d` contains only `x`, and `NONE` otherwise.

     Example: `isSingleton (interval (Finite 7, Finite 7)) = SOME 7` *)
  val isSingleton : t -> IntInf.int option

  (* `isBounded d` is `true` if `d` is finite (including `empty`).

     Example: `isBounded universal = false` *)
  val isBounded : t -> bool

  (* `size d` is `SOME n` when `d` contains `n` integers, or `NONE` if unbounded.

     Example: `size empty = SOME 0` *)
  val size : t -> IntInf.int option

  (* `min d` is the least lower bound (infimum) of `d`, or `PosInf` when empty.

     Example: `min (fromList [5, 2, 9]) = Finite 2` *)
  val min : t -> bound

  (* `max d` is the greatest upper bound (supremum) of `d`, or `NegInf` when empty.

     Example: `max (fromList [5, 2, 9]) = Finite 9` *)
  val max : t -> bound

  (* `member (d, x)` is `true` if the integer `x` belongs to `d`.

     Example: `member (interval (Finite 1, Finite 3), 2) = true` *)
  val member : t * IntInf.int -> bool

  (* `equal (a, b)` is `true` if `a` and `b` contain the exact same integers.

     Example: `equal (fromList [1, 2, 3], interval (Finite 1, Finite 3)) = true` *)
  val equal : t * t -> bool

  (* `subset (a, b)` is `true` if every integer in `a` also belongs to `b`.

     Example: `subset (singleton 2, interval (Finite 1, Finite 3)) = true` *)
  val subset : t * t -> bool

  (* `disjoint (a, b)` is `true` if `a` and `b` share no integers.

     Example: `disjoint (singleton 1, singleton 2) = true` *)
  val disjoint : t * t -> bool

  (* `intervals d` is the canonical sorted disjoint non-adjacent interval list of `d`.

     Example: `intervals empty = []` *)
  val intervals : t -> (bound * bound) list

  (* `toFlatIntervals d` returns `SOME [lo0, hi0, ...]` when `d` is bounded, else `NONE`.

     Equivalents: OR-Tools `Domain::FlattenedIntervals`.

     Example: `toFlatIntervals (fromList [1, 2, 5]) = SOME [1, 2, 5, 5]` *)
  val toFlatIntervals : t -> IntInf.int list option

  (* `toList d` is `SOME xs` with all integers of `d` in ascending order, or `NONE` if unbounded.

     Only call on domains with manageable finite size.

     Example: `toList (interval (Finite 1, Finite 3)) = SOME [1, 2, 3]` *)
  val toList : t -> IntInf.int list option

  (* `toString d` formats `d` in readable interval-union notation.

     Example: `toString empty = "{}"` *)
  val toString : t -> string

  (* ---- Set operations ---- *)

  (* `union (a, b)` is the set union of `a` and `b`.

     Example: `equal (union (interval (Finite 1, Finite 2), interval (Finite 3, Finite 4)), interval (Finite 1, Finite 4))` *)
  val union : t * t -> t

  (* `inter (a, b)` is the set intersection of `a` and `b`.

     Example: `equal (inter (interval (Finite 1, Finite 4), interval (Finite 3, Finite 6)), interval (Finite 3, Finite 4))` *)
  val inter : t * t -> t

  (* `diff (a, b)` is the set difference of integers in `a` and not in `b`.

     Example: `intervals (diff (interval (Finite 1, Finite 5), singleton 3)) = [(Finite 1, Finite 2), (Finite 4, Finite 5)]` *)
  val diff : t * t -> t

  (* `complement d` is the set of all integers not belonging to `d`.

     Example: `equal (complement universal, empty)` *)
  val complement : t -> t

  (* `addElement (d, x)` is `union (d, singleton x)`.

     Example: `equal (addElement (interval (Finite 1, Finite 2), 3), interval (Finite 1, Finite 3))` *)
  val addElement : t * IntInf.int -> t

  (* `delElement (d, x)` is `diff (d, singleton x)`.

     Example: `equal (delElement (interval (Finite 1, Finite 3), 2), fromList [1, 3])` *)
  val delElement : t * IntInf.int -> t

  (* `removeBelow (d, lo)` keeps only integers `x` in `d` with `x >= lo`.

     Example: `equal (removeBelow (interval (Finite 1, Finite 5), 3), interval (Finite 3, Finite 5))` *)
  val removeBelow : t * IntInf.int -> t

  (* `removeAbove (d, hi)` keeps only integers `x` in `d` with `x <= hi`.

     Example: `equal (removeAbove (interval (Finite 1, Finite 5), 3), interval (Finite 1, Finite 3))` *)
  val removeAbove : t * IntInf.int -> t

  (* `simplifyUsingDomain (d, refDom)` returns the simplest superset matching `d` on `refDom`.

     Merges consecutive intervals of `d` across gaps containing no elements of
     `refDom`, preserving `inter (result, refDom) = inter (d, refDom)`.

     Equivalents: OR-Tools `Domain::SimplifyUsingDomain`.

     Example: `equal (simplifyUsingDomain (fromList [1, 2, 4], fromList [1, 4]), interval (Finite 1, Finite 4))` *)
  val simplifyUsingDomain : t * t -> t

  (* `relaxMaxIntervals (maxK, d)` merges smallest gaps so `d` uses at most `maxK` intervals.

     Example: `equal (relaxMaxIntervals (1, fromList [1, 2, 5]), interval (Finite 1, Finite 5))`

     Raises: `Domain` if `maxK < 1`. *)
  val relaxMaxIntervals : int * t -> t

  (* ---- Interval arithmetic ---- *)

  (* `neg d` is the exact set of negated integers `~x` for `x` in `d`.

     Example: `intervals (neg (interval (Finite 1, Finite 3))) = [(Finite ~3, Finite ~1)]` *)
  val neg : t -> t

  (* `shift (d, k)` is the exact set of integers `x + k` for `x` in `d`.

     Example: `intervals (shift (interval (Finite 1, Finite 3), 10)) = [(Finite 11, Finite 13)]` *)
  val shift : t * IntInf.int -> t

  (* `scale (c, d)` is a sound enclosure of `{c * x | x in d}`.

     Exact when `c` is `0`, `1`, or `~1`, or when `d` is a singleton.

     Example: `equal (scale (0, universal), singleton 0)` *)
  val scale : IntInf.int * t -> t

  (* `inverseMul (d, c)` is the exact set `{x in Z | c * x in d}` (`c <> 0`).

     Equivalents: OR-Tools `Domain::InverseMultiplicationBy`.

     Example: `equal (inverseMul (interval (Finite 1, Finite 7), 2), interval (Finite 1, Finite 3))`

     Raises: `Domain` if `c = 0`. *)
  val inverseMul : t * IntInf.int -> t

  (* `continuousMul (d, c)` is the per-interval hull of `{c * x | x in d}`.

     Equivalents: OR-Tools `Domain::ContinuousMultiplicationBy`.

     Example: `equal (continuousMul (interval (Finite 1, Finite 3), 2), interval (Finite 2, Finite 6))` *)
  val continuousMul : t * IntInf.int -> t

  (* `add (a, b)` is a sound enclosure of `{x + y | x in a, y in b}`.

     Exact when `a` and `b` have few intervals, and falls back to the tightest
     enclosing interval otherwise.

     Example: `equal (add (interval (Finite 1, Finite 2), interval (Finite 10, Finite 20)), interval (Finite 11, Finite 22))` *)
  val add : t * t -> t

  (* `sub (a, b)` is a sound enclosure of `{x - y | x in a, y in b}`.

     Example: `equal (sub (interval (Finite 10, Finite 20), interval (Finite 1, Finite 2)), interval (Finite 8, Finite 19))` *)
  val sub : t * t -> t

  (* `mul (a, b)` is a sound enclosure of `{x * y | x in a, y in b}`.

     Splits operands around zero to handle infinite bounds cleanly without
     spurious `0 * infinity` widening.

     Example: `equal (mul (singleton 0, universal), singleton 0)` *)
  val mul : t * t -> t

  (* `divFloor (a, b)` is a sound enclosure of `{IntInf.div (x, y) | x in a, y in b, y <> 0}`.

     Uses floored division toward negative infinity.

     Example: `equal (divFloor (singleton ~7, singleton 2), singleton ~4)` *)
  val divFloor : t * t -> t

  (* `modFloor (a, b)` is a sound enclosure of `{IntInf.mod (x, y) | x in a, y in b, y <> 0}`.

     Remainder has the sign of the divisor `y`.

     Example: `equal (modFloor (singleton ~7, singleton 2), singleton 1)` *)
  val modFloor : t * t -> t

  (* `quotTrunc (a, b)` is a sound enclosure of `{IntInf.quot (x, y) | x in a, y in b, y <> 0}`.

     Uses truncated division toward zero.

     Example: `equal (quotTrunc (singleton ~7, singleton 2), singleton ~3)` *)
  val quotTrunc : t * t -> t

  (* `remTrunc (a, b)` is a sound enclosure of `{IntInf.rem (x, y) | x in a, y in b, y <> 0}`.

     Remainder has the sign of the dividend `x`.

     Example: `equal (remTrunc (singleton ~7, singleton 2), singleton ~1)` *)
  val remTrunc : t * t -> t

  (* `abs d` is the exact set of absolute values `IntInf.abs x` for `x` in `d`.

     Example: `equal (abs (interval (Finite ~3, Finite 2)), interval (Finite 0, Finite 3))` *)
  val abs : t -> t
end
