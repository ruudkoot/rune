(* Resource budgets for non-commutative algebra and representation algorithms
   paired with `MathBudget.t`.

   Caps algebra dimensions, Bergman non-commutative Groebner basis degrees,
   basis sizes, and overlap counts, projective resolution depths, Clifford
   vector-space dimensions, and finite group orders to guarantee bounded memory
   inside a 16 MiB fixed-heap VM.

   Area: Mathematics

   Equivalents: Magma V2.30 `DegreeLimit`, `HomologicalDimension`,
   `CliffordAlgebra`. *)
signature NCALG_BUDGET =
sig
  (* ---- Budget record ---- *)

  (* Explicit resource ceilings enforced across algebra and representation algorithms. *)
  type t = {
    math : MathBudget.t,       (* Underlying arithmetic, polynomial, and dense matrix budget. *)
    maxAlgDim : int,           (* Maximum finite algebra dimension for structure-constant and enveloping algebras. *)
    maxGbDegree : int,         (* Maximum total word degree in Bergman non-commutative Groebner basis completion. *)
    maxGbPolys : int,          (* Maximum polynomials retained in a non-commutative Groebner basis. *)
    maxGbOverlaps : int,       (* Maximum overlap ambiguities processed during non-commutative Buchberger completion. *)
    maxResolutionDeg : int,    (* Maximum homological degree in projective resolutions, Ext, Tor, and A-infinity maps. *)
    maxCliffordDim : int,      (* Maximum quadratic-space dimension `n` for Clifford algebra `Cl(V, Q)` of dim `2^n`. *)
    maxGroupOrder : int        (* Maximum finite group order for dense group algebras, class sums, and character tables. *)
  }

  (* Default workstation budget balanced for interactive and library algebra computations. *)
  val default : t

  (* Tight budget proven safe inside a 16 MiB fixed-heap VM. *)
  val strict16MiB : t

  (* ---- Builders and guards ---- *)

  (* `withMath (b, m)` replaces the underlying `MathBudget.t` field of `b` with `m`. *)
  val withMath : t * MathBudget.t -> t

  (* `checkAlgDim (b, oper, d)` checks `0 <= d <= #maxAlgDim b`.

     Raises: `MathError.Error` with `Budget` if `d < 0` or `d > #maxAlgDim b`. *)
  val checkAlgDim : t * string * int -> unit

  (* `checkGbDegree (b, oper, deg)` checks `0 <= deg <= #maxGbDegree b`.

     Raises: `MathError.Error` with `Budget` if `deg < 0` or `deg > #maxGbDegree b`. *)
  val checkGbDegree : t * string * int -> unit

  (* `checkGbPolys (b, oper, n)` checks `0 <= n <= #maxGbPolys b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxGbPolys b`. *)
  val checkGbPolys : t * string * int -> unit

  (* `checkGbOverlaps (b, oper, n)` checks `0 <= n <= #maxGbOverlaps b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxGbOverlaps b`. *)
  val checkGbOverlaps : t * string * int -> unit

  (* `checkResolutionDeg (b, oper, deg)` checks `0 <= deg <= #maxResolutionDeg b`.

     Raises: `MathError.Error` with `Budget` if `deg < 0` or `deg > #maxResolutionDeg b`. *)
  val checkResolutionDeg : t * string * int -> unit

  (* `checkCliffordDim (b, oper, n)` checks `0 <= n <= #maxCliffordDim b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxCliffordDim b`. *)
  val checkCliffordDim : t * string * int -> unit

  (* `checkGroupOrder (b, oper, n)` checks `0 <= n <= #maxGroupOrder b`.

     Raises: `MathError.Error` with `Budget` if `n < 0` or `n > #maxGroupOrder b`. *)
  val checkGroupOrder : t * string * int -> unit
end
