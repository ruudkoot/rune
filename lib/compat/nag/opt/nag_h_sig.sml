(* NAG Mark 31.1 Chapter `H` Operations Research compatibility facade covering
   sparse branch-and-cut MILP (`h02bk`), outer-approximation and B&B MINLP
   (`h02da`), Transportation (`h03ab`), Traveling Salesman (`h03bb`), exact
   best-k-subset branch-and-bound (`h05aa`, `h05ab`), linear assignment, and
   0-1 / bounded knapsack over `OptMilp`, `OptMinlp`, and `OptOr`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `H` (`h02bk`, `h02da`, `h03ab`, `h03bb`,
   `h05aa`, `h05ab`); `OptMilp`, `OptMinlp`, `OptOr`. *)
signature NAG_H =
sig
  (* `h02bk opts prob` solves a sparse Mixed-Integer Linear Program via branch-and-cut (`OptMilp`).

     Equivalents: NAG `h02bk` (`nag_mip_ilp_sparse`). *)
  val h02bk : OptMilp.options -> OptMilp.problem -> OptMilp.solution

  (* `nag_mip_ilp_sparse opts prob` solves a sparse MILP (`h02bk`). *)
  val nag_mip_ilp_sparse : OptMilp.options -> OptMilp.problem -> OptMilp.solution

  (* `h02da opts prob` solves a Mixed-Integer Nonlinear Program via Outer Approximation or B&B (`OptMinlp`).

     Equivalents: NAG `h02da` (`nag_mip_minlp`). *)
  val h02da : OptMinlp.options -> OptMinlp.problem -> OptMinlp.solution

  (* `nag_mip_minlp opts prob` solves a MINLP (`h02da`). *)
  val nag_mip_minlp : OptMinlp.options -> OptMinlp.problem -> OptMinlp.solution

  (* `h03ab spec` solves a transportation problem via Network Simplex (`OptOr`).

     Equivalents: NAG `h03ab` (`nag_mip_transportation`). *)
  val h03ab : {
    supply : RealVector.vector,
    demand : RealVector.vector,
    cost : Tensor.f64,
    limits : OptLimits.t option
  } -> OptOr.transport_result

  (* `nag_mip_transportation spec` solves a transportation problem (`h03ab`). *)
  val nag_mip_transportation : {
    supply : RealVector.vector,
    demand : RealVector.vector,
    cost : Tensor.f64,
    limits : OptLimits.t option
  } -> OptOr.transport_result

  (* `h03bb spec` solves a symmetric or asymmetric Traveling Salesman Problem (`OptOr`).

     Equivalents: NAG `h03bb` (`nag_mip_tsp`). *)
  val h03bb : {
    dist : Tensor.f64,
    method : OptOr.tsp_method option,
    limits : OptLimits.t option
  } -> OptOr.tsp_result

  (* `nag_mip_tsp spec` solves a Traveling Salesman Problem (`h03bb`). *)
  val nag_mip_tsp : {
    dist : Tensor.f64,
    method : OptOr.tsp_method option,
    limits : OptLimits.t option
  } -> OptOr.tsp_result

  (* `h05aa spec` finds the best `numBest` subsets of cardinality `k` via exact branch-and-bound (`OptOr`).

     Equivalents: NAG `h05aa` (`nag_mip_best_subset_given_size`). *)
  val h05aa : {
    n : int,
    k : int,
    numBest : int,
    sense : OptLp.sense,
    monotonicity : OptOr.monotonicity,
    eval : int list -> real,
    limits : OptLimits.t option
  } -> OptOr.subset_result

  (* `h05ab spec` finds the best `numBest` subsets of cardinality `k` (`h05aa`).

     Equivalents: NAG `h05ab` (`nag_mip_best_subset_given_size_monotone`). *)
  val h05ab : {
    n : int,
    k : int,
    numBest : int,
    sense : OptLp.sense,
    monotonicity : OptOr.monotonicity,
    eval : int list -> real,
    limits : OptLimits.t option
  } -> OptOr.subset_result

  (* `nag_mip_best_subset_given_size spec` finds optimal k-subsets (`h05aa`). *)
  val nag_mip_best_subset_given_size : {
    n : int,
    k : int,
    numBest : int,
    sense : OptLp.sense,
    monotonicity : OptOr.monotonicity,
    eval : int list -> real,
    limits : OptLimits.t option
  } -> OptOr.subset_result

  (* `nag_mip_assignment spec` solves rectangular linear sum assignment (`OptOr`). *)
  val nag_mip_assignment : {
    sense : OptLp.sense,
    cost : Tensor.f64,
    method : OptOr.assign_method option,
    limits : OptLimits.t option
  } -> OptOr.assignment_result

  (* `nag_mip_knapsack01 spec` solves exact 0-1 knapsack (`OptOr`). *)
  val nag_mip_knapsack01 : {
    values : RealVector.vector,
    weights : RealVector.vector,
    capacity : real,
    limits : OptLimits.t option
  } -> OptOr.knapsack_result

  (* `nag_mip_knapsack_bounded spec` solves exact bounded integer knapsack (`OptOr`). *)
  val nag_mip_knapsack_bounded : {
    values : RealVector.vector,
    weights : RealVector.vector,
    upper : int vector,
    capacity : real,
    limits : OptLimits.t option
  } -> OptOr.knapsack_result
end
