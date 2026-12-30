(* NAG Mark 31.1 Chapter E05 Global Optimization compatibility facade
   delegating directly to `OptGlobal`.

   Implements: NAG_E05 *)
structure NagE05 :> NAG_E05 =
struct
  fun e05jb opts prob = OptGlobal.mcs opts prob
  val nag_glopt_bnd_mcs_solve = e05jb

  fun e05sa opts prob = OptGlobal.pso opts prob
  val nag_glopt_bnd_pso = e05sa

  fun e05sb opts prob = OptGlobal.pso opts prob
  val nag_glopt_nlp_pso = e05sb

  fun e05uc opts prob = OptGlobal.multiStart opts prob
  val nag_glopt_nlp_multistart_sqp = e05uc

  fun nag_glopt_de opts prob = OptGlobal.diffEvol opts prob
  fun nag_glopt_dual_annealing opts prob = OptGlobal.dualAnnealing opts prob
  fun nag_glopt_bayes_opt opts prob = OptGlobal.bayesOpt opts prob
end
