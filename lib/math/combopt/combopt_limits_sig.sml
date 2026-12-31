(* Pre-allocation and solver resource bounds for combinatorial OR workloads.

   Guards knapsack DP tables, Arc-Flow state graphs, set-cover dimensions,
   scheduling horizons, QAP orders, search iterations, and codec inputs.

   Area: Numerical computing and statistics

   Equivalents: `OptLimits`; `RoutingLimits`; `CpSatLimits`.

   See also: `COMBOPT_ERROR` *)
signature COMBOPT_LIMITS =
sig
  (* Resource ceilings enforced across combinatorial OR models, solvers, and codecs. *)
  type t = {
    maxItems : int,          (* Maximum allowed items in knapsack or bin packing problems. *)
    maxCapacityDp : int,     (* Maximum 1D knapsack capacity permitted for DP table allocation. *)
    maxArcFlowStates : int,  (* Maximum DP states explored during Arc-Flow graph construction. *)
    maxSubsets : int,        (* Maximum allowed subsets (columns) in a set cover model. *)
    maxElements : int,       (* Maximum allowed elements (rows) in a set cover model. *)
    maxJobs : int,           (* Maximum allowed jobs or courses in a scheduling problem. *)
    maxTasks : int,          (* Maximum allowed tasks or operations in a scheduling problem. *)
    maxHorizon : int,        (* Maximum allowed scheduling horizon span. *)
    maxQapN : int,           (* Maximum allowed quadratic assignment problem order. *)
    maxIterations : int,     (* Maximum allowed search, subgradient, local search, or B&B steps. *)
    maxBytes : IntInf.int    (* Maximum allowed input text, Protobuf, or decompressed byte count. *)
  }

  (* Default workstation resource bounds for general combinatorial OR workloads. *)
  val default : t

  (* Conservative resource bounds proven safe inside a 16 MiB fixed-heap VM. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale combinatorial workloads. *)
  val unlimited : t

  (* `validate lim` verifies that every numeric cap in `lim` is strictly positive.

     Raises: `CombOptError.Error` with `CombOptError.LimitExceeded` if any cap is non-positive. *)
  val validate : t -> unit
end
