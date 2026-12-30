(* Explicit resource ceilings for algebraic geometry engines across schemes,
   sheaves, curves, surfaces, Riemann surfaces, and toric varieties.

   Pairs `MathBudget.t` with bounds on ambient dimension, polynomial degree,
   Groebner basis size, blowup depth, sheaf twist range, point searches,
   certified ball precision, quadrature nodes, and toric fan cones so
   exponential workloads halt cleanly inside 16 MiB fixed-heap VMs.

   Area: Mathematics

   Equivalents: Magma V2.30 `SetVerbose`, `SetMemoryLimit`. *)
signature SCHEME_BUDGET =
sig
  (* ---- Types ---- *)

  (* Explicit resource ceilings enforced across all `lib/math/scheme` engines. *)
  type t = {
    math : MathBudget.t,       (* Underlying generic mathematical budget. *)
    maxAmbientDim : int,       (* Maximum ambient affine, projective, or lattice dimension. *)
    maxDegree : int,           (* Maximum total polynomial or linear-system degree. *)
    maxBasisSize : int,        (* Maximum Groebner basis or generating set size. *)
    maxBlowupSteps : int,      (* Maximum iterated point or center blowup steps. *)
    maxTwistRange : int,       (* Maximum Serre twist range span for sheaf cohomology tables. *)
    maxPoints : int,           (* Maximum rational or geometric points enumerated. *)
    maxPrecisionBits : int,    (* Maximum certified `ComplexBall` working precision in bits. *)
    maxQuadratureNodes : int,  (* Maximum numerical integration nodes per period path. *)
    maxFanCones : int          (* Maximum cones produced during toric fan subdivision. *)
  }

  (* Commutative-algebra budget record matching `COMM_ALG_BUDGET.t`. *)
  type comm_alg_budget = {
    math : MathBudget.t,       (* Underlying generic mathematical budget. *)
    maxSPolys : int,           (* Maximum S-polynomials reduced. *)
    maxMatrixRows : int,       (* Maximum Macaulay matrix rows. *)
    maxMatrixCols : int,       (* Maximum Macaulay matrix columns. *)
    maxNnz : int,              (* Maximum sparse nonzeros. *)
    maxBasisSize : int,        (* Maximum Groebner basis elements. *)
    maxDegree : int,           (* Maximum polynomial degree. *)
    maxTerms : int             (* Maximum polynomial term count. *)
  }

  (* ---- Standard presets ---- *)

  (* Default workstation budget for interactive algebraic geometry. *)
  val default : t

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM (`math/@bomb-bound`). *)
  val strict16MiB : t

  (* ---- Conversions and guards ---- *)

  (* `fromMathBudget mb` derives a scheme budget bounded by `mb`. *)
  val fromMathBudget : MathBudget.t -> t

  (* `toCommAlgBudget b` projects `b` to a `COMM_ALG_BUDGET.t` record. *)
  val toCommAlgBudget : t -> comm_alg_budget

  (* `toPolytopeBudget b` projects `b` to a `PolytopeBudget.t`. *)
  val toPolytopeBudget : t -> PolytopeBudget.t

  (* `toFunFieldBudget b` projects `b` to a `FunFieldBudget.t`. *)
  val toFunFieldBudget : t -> FunFieldBudget.t

  (* `toGroebnerBudget b` projects `b` to a `GroebnerCtx.budget`. *)
  val toGroebnerBudget : t -> GroebnerCtx.budget

  (* `validate (b, oper)` checks that every ceiling field of `b` is non-negative.

     Raises: `MathError.Error` with `Domain` if any field is negative. *)
  val validate : t * string -> unit

  (* `checkAmbientDim (b, oper, d)` checks that ambient dimension `d` lies in `0 .. #maxAmbientDim b`.

     Raises: `MathError.Error` with `Domain` if `d < 0` or `Budget` if `d > #maxAmbientDim b`. *)
  val checkAmbientDim : t * string * int -> unit

  (* `checkDegree (b, oper, deg)` checks that degree `deg` lies in `0 .. #maxDegree b`.

     Raises: `MathError.Error` with `Domain` if `deg < 0` or `Budget` if `deg > #maxDegree b`. *)
  val checkDegree : t * string * int -> unit

  (* `checkBlowupSteps (b, oper, steps)` checks that blowup step count `steps` is within `#maxBlowupSteps b`.

     Raises: `MathError.Error` with `Domain` if `steps < 0` or `Budget` if exceeded. *)
  val checkBlowupSteps : t * string * int -> unit

  (* `checkTwistRange (b, oper, span)` checks that cohomology twist span `span` is within `#maxTwistRange b`.

     Raises: `MathError.Error` with `Domain` if `span < 0` or `Budget` if exceeded. *)
  val checkTwistRange : t * string * int -> unit

  (* `checkPoints (b, oper, count)` checks that enumerated point count `count` is within `#maxPoints b`.

     Raises: `MathError.Error` with `Domain` if `count < 0` or `Budget` if exceeded. *)
  val checkPoints : t * string * int -> unit

  (* `checkPrecisionBits (b, oper, bits)` checks that working precision `bits` lies in `1 .. #maxPrecisionBits b`.

     Raises: `MathError.Error` with `Domain` if `bits < 1` or `Budget` if exceeded. *)
  val checkPrecisionBits : t * string * int -> unit

  (* `checkFanCones (b, oper, count)` checks that toric fan cone count `count` is within `#maxFanCones b`.

     Raises: `MathError.Error` with `Domain` if `count < 0` or `Budget` if exceeded. *)
  val checkFanCones : t * string * int -> unit
end
