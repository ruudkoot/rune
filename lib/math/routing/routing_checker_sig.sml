(* Independent verifier for vehicle routing solutions against `RoutingModel.t`.

   Checks route structure, vehicle compatibility, disjunction cardinalities and
   penalties, pickup-and-delivery pairing and LIFO/FIFO ordering, cumulative
   dimension feasibility, driver breaks, and exact total objective cost.

   Area: Numerical computing and statistics

   Equivalents: Google OR-Tools `ortools/routing` solution feasibility verification.

   See also: `ROUTING_MODEL`, `ROUTING_SOLVER` *)
signature ROUTING_CHECKER =
sig
  (* Exact `IntInf.int` breakdown of all objective cost components. *)
  type cost_breakdown = {
    arcCost : IntInf.int,            (* Total arc traversal cost across all active vehicles. *)
    fixedCost : IntInf.int,          (* Total fixed activation cost of all non-empty vehicles. *)
    disjunctionPenalty : IntInf.int, (* Total penalty paid for unperformed disjunctions. *)
    spanCost : IntInf.int,           (* Total per-vehicle dimension span cost. *)
    globalSpanCost : IntInf.int,     (* Total fleet-wide dimension global-span cost. *)
    softBoundCost : IntInf.int,      (* Total linear soft lower/upper cumul penalty cost. *)
    piecewiseCost : IntInf.int,      (* Total piecewise-linear cumul cost. *)
    totalCost : IntInf.int           (* Exact sum of all cost components. *)
  }

  (* Per-vehicle cumulative arrival schedule and break start times for one dimension. *)
  type dim_schedule = {
    dimension : string,                  (* Dimension name matching `RoutingModel`. *)
    cumuls : IntInf.int vector vector,   (* Per vehicle: cumul values for `[start, v1, ..., vk, end]`, or empty if unused. *)
    breakStarts : IntInf.int list vector (* Per vehicle: scheduled start times of mandatory breaks in chronological order. *)
  }

  (* Structured verification outcome returned by `verify` and `verifyWithSchedules`. *)
  type report = {
    feasible : bool,               (* `true` iff zero constraint violations were found. *)
    violations : string list,      (* Human-readable list of detected constraint violations (empty when feasible). *)
    costs : cost_breakdown option, (* Exact recomputed cost breakdown when feasible, else `NONE`. *)
    schedules : dim_schedule list  (* Verified cumulative schedules per dimension when feasible. *)
  }

  (* `verify (model, routes)` independently verifies `routes` against `model` and computes exact costs. *)
  val verify : RoutingModel.t * int list vector -> report

  (* `verifyWithSchedules (model, routes, schedules)` independently verifies `routes` and explicit `schedules`. *)
  val verifyWithSchedules : RoutingModel.t * int list vector * dim_schedule list -> report
end
