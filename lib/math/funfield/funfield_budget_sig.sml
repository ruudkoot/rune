(* Explicit resource budgets for rational and algebraic function fields,
   maximal orders, place enumeration, local expansions, Riemann-Roch spaces,
   class groups, class field theory, Witt vectors, and Drinfeld modules.

   Area: Mathematics

   Equivalents: Magma V2.30 H45/H46/H47 `SetVerbose`, `SetMemoryLimit`. *)
signature FUNFIELD_BUDGET =
sig
  (* ---- Budget record ---- *)

  (* Explicit ceilings enforced across all `lib/math/funfield` engines. *)
  type t = {
    math : MathBudget.t,       (* Underlying generic mathematical budget. *)
    maxExtensionDegree : int,  (* Maximum algebraic extension degree `[F : K(x)]`. *)
    maxPolyDegree : int,       (* Maximum univariate or total polynomial degree. *)
    maxOrderIters : int,       (* Maximum Round-2 / Montes enlargement iterations. *)
    maxPlaces : int,           (* Maximum places or base polynomials enumerated. *)
    maxSeriesPrec : int,       (* Maximum local power/Puiseux expansion precision. *)
    maxRiemannRochDim : int,   (* Maximum Riemann-Roch or lattice dimension. *)
    maxClassGroupIters : int,  (* Maximum class-group relation search iterations. *)
    maxWittLength : int        (* Maximum finite Witt vector length `n`. *)
  }

  (* Default workstation budget for function field computations. *)
  val default : t

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`). *)
  val strict16MiB : t

  (* ---- Conversions and guards ---- *)

  (* `fromMathBudget mb` derives a function-field budget bounded by `mb`. *)
  val fromMathBudget : MathBudget.t -> t

  (* `checkExtensionDegree (b, oper, deg)` raises `MathError.Error` with `Budget` if `deg < 1` or `deg > #maxExtensionDegree b`.

     Raises: `MathError.Error` on non-positive or oversized extension degree. *)
  val checkExtensionDegree : t * string * int -> unit

  (* `checkPolyDegree (b, oper, deg)` raises `MathError.Error` with `Budget` if `deg < 0` or `deg > #maxPolyDegree b`.

     Raises: `MathError.Error` on negative or oversized polynomial degree. *)
  val checkPolyDegree : t * string * int -> unit

  (* `checkOrderIters (b, oper, iters)` raises `MathError.Error` with `Budget` if `iters < 0` or `iters > #maxOrderIters b`.

     Raises: `MathError.Error` on negative or oversized iteration count. *)
  val checkOrderIters : t * string * int -> unit

  (* `checkPlaces (b, oper, count)` raises `MathError.Error` with `Budget` if `count < 0` or `count > #maxPlaces b`.

     Raises: `MathError.Error` on negative or oversized place count. *)
  val checkPlaces : t * string * int -> unit

  (* `checkSeriesPrec (b, oper, prec)` raises `MathError.Error` with `Budget` if `prec < 0` or `prec > #maxSeriesPrec b`.

     Raises: `MathError.Error` on negative or oversized expansion precision. *)
  val checkSeriesPrec : t * string * int -> unit

  (* `checkWittLength (b, oper, len)` raises `MathError.Error` with `Budget` if `len < 1` or `len > #maxWittLength b`.

     Raises: `MathError.Error` on non-positive or oversized Witt length. *)
  val checkWittLength : t * string * int -> unit
end
