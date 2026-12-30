(* NAG Mark 31.1 Chapter `E05` Global Optimization compatibility facade
   covering deterministic Multi-Level Coordinate Search (`e05jb`), Particle
   Swarm Optimization (`e05sa`, `e05sb`), Multi-Start Constrained Local
   Optimization (`e05uc`), Differential Evolution, Dual Annealing, and
   Gaussian Process Bayesian Optimization over `OptGlobal`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `E05` (`e05jb`, `e05sa`, `e05sb`, `e05uc`);
   `OptGlobal`. *)
signature NAG_E05 =
sig
  (* `e05jb opts prob` performs deterministic Huyer-Neumaier Multi-Level Coordinate Search (`OptGlobal`).

     Equivalents: NAG `e05jb` (`nag_glopt_bnd_mcs_solve`). *)
  val e05jb : OptGlobal.mcs_options -> OptGlobal.box_problem -> OptGlobal.solution

  (* `nag_glopt_bnd_mcs_solve opts prob` runs deterministic MCS (`e05jb`). *)
  val nag_glopt_bnd_mcs_solve : OptGlobal.mcs_options -> OptGlobal.box_problem -> OptGlobal.solution

  (* `e05sa opts prob` performs bound-constrained Particle Swarm Optimization (`OptGlobal`).

     Equivalents: NAG `e05sa` (`nag_glopt_bnd_pso`). *)
  val e05sa : OptGlobal.pso_options -> OptGlobal.box_problem -> OptGlobal.solution

  (* `nag_glopt_bnd_pso opts prob` runs bound-constrained PSO (`e05sa`). *)
  val nag_glopt_bnd_pso : OptGlobal.pso_options -> OptGlobal.box_problem -> OptGlobal.solution

  (* `e05sb opts prob` performs nonlinearly constrained Particle Swarm Optimization (`OptGlobal`).

     Equivalents: NAG `e05sb` (`nag_glopt_nlp_pso`). *)
  val e05sb : OptGlobal.pso_options -> OptGlobal.box_problem -> OptGlobal.solution

  (* `nag_glopt_nlp_pso opts prob` runs constrained PSO (`e05sb`). *)
  val nag_glopt_nlp_pso : OptGlobal.pso_options -> OptGlobal.box_problem -> OptGlobal.solution

  (* `e05uc opts prob` performs QMC multi-start clustered constrained SQP/IPM (`OptGlobal`).

     Equivalents: NAG `e05uc` (`nag_glopt_nlp_multistart_sqp`). *)
  val e05uc : OptGlobal.multistart_options -> OptNlp.problem -> OptGlobal.multistart_solution

  (* `nag_glopt_nlp_multistart_sqp opts prob` runs multi-start constrained NLP (`e05uc`). *)
  val nag_glopt_nlp_multistart_sqp : OptGlobal.multistart_options -> OptNlp.problem -> OptGlobal.multistart_solution

  (* `nag_glopt_de opts prob` performs Differential Evolution (`OptGlobal`). *)
  val nag_glopt_de : OptGlobal.de_options -> OptGlobal.box_problem -> OptGlobal.solution

  (* `nag_glopt_dual_annealing opts prob` performs Dual Annealing (`OptGlobal`). *)
  val nag_glopt_dual_annealing : OptGlobal.da_options -> OptGlobal.box_problem -> OptGlobal.solution

  (* `nag_glopt_bayes_opt opts prob` performs standalone GP Bayesian Optimization (`OptGlobal`). *)
  val nag_glopt_bayes_opt : OptGlobal.bo_options -> OptGlobal.box_problem -> OptGlobal.solution
end
