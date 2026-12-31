(* Pre-allocation and search resource bounds for `lib/math/cpsat`.

   Guards against oversized models, codec bombs, and runaway search budgets
   across modeling, presolve, LCG solving, LP cuts, and protobuf decoding.

   Area: Numerical computing and statistics

   Equivalents: `OptLimits`; `SatCore.limits`.

   See also: `CPSAT_ERROR` *)
signature CPSAT_LIMITS =
sig
  (* Pre-allocation and solver budget ceilings for CP-SAT routines. *)
  type t = {
    maxVars : int,            (* Maximum allowed number of integer variables. *)
    maxConstraints : int,     (* Maximum allowed number of constraints. *)
    maxBoolLiterals : int,    (* Maximum allowed SAT literals created by LCG search. *)
    maxDomainIntervals : int, (* Maximum allowed intervals in a single variable domain. *)
    maxConflicts : int,       (* Maximum CDCL conflicts before returning `Unknown`. *)
    maxBranches : int,        (* Maximum search branching decisions before returning `Unknown`. *)
    maxLpSolves : int,        (* Maximum LP relaxation solves performed per search. *)
    maxPresolvePasses : int,  (* Maximum fixpoint presolve passes. *)
    maxBytes : IntInf.int     (* Maximum input or decompressed Protobuf byte length. *)
  }

  (* Default resource bounds suitable for general combinatorial optimization. *)
  val default : t

  (* Conservative resource bounds proven safe under a 16 MiB fixed-heap budget. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale CP-SAT models. *)
  val unlimited : t

  (* `validate lim` verifies that every cap in `lim` is strictly positive.

     Raises: `CpSatError.Error` with `CpSatError.LimitExceeded` if any cap is `<= 0`. *)
  val validate : t -> unit
end
