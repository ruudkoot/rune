(* NAG Mark 31.1 Chapter H Operations Research compatibility facade delegating
   directly to `OptMilp`, `OptMinlp`, and `OptOr`.

   Implements: NAG_H *)
structure NagH :> NAG_H =
struct
  fun h02bk opts prob = OptMilp.solve opts prob
  val nag_mip_ilp_sparse = h02bk

  fun h02da opts prob = OptMinlp.solve opts prob
  val nag_mip_minlp = h02da

  fun h03ab spec = OptOr.transportation spec
  val nag_mip_transportation = h03ab

  fun h03bb spec = OptOr.tsp spec
  val nag_mip_tsp = h03bb

  fun h05aa spec = OptOr.bestSubset spec
  val h05ab = h05aa
  val nag_mip_best_subset_given_size = h05aa

  fun nag_mip_assignment spec = OptOr.assignment spec
  fun nag_mip_knapsack01 spec = OptOr.knapsack01 spec
  fun nag_mip_knapsack_bounded spec = OptOr.knapsackBounded spec
end
