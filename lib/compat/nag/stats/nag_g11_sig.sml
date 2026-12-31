(* NAG Mark 31.1 Chapter `G11` compatibility facade: multi-way contingency
   tables, cross-tabulation, marginalization, Deming-Stephan IPF log-linear
   models, chi-square tests, and binary/ordered probit.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G11` (`g11aa`, `g11ab`, `g11ac`, `g11ba`,
   `g11bb`, `g11ca`); `Contingency`, `HypothesisTest`. *)
signature NAG_G11 =
sig
  (* `g11aa opts table` performs a 2-way Pearson chi-square independence test (`HypothesisTest.chiSqCont`).

     Equivalents: NAG `g11aa` (`nag_contab_chi_sq`). *)
  val g11aa : {correct : bool, simulatePValue : bool, nSim : int, seed : Word64.word} -> int vector vector -> HypothesisTest.test_result

  (* `nag_contab_chi_sq opts table` performs a Pearson chi-square test (`g11aa`). *)
  val nag_contab_chi_sq : {correct : bool, simulatePValue : bool, nSim : int, seed : Word64.word} -> int vector vector -> HypothesisTest.test_result

  (* `g11ab args` fits a binary latent-variable probit model (`Contingency.fitProbit`). *)
  val g11ab : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64, maxIter : int, tol : real} -> Contingency.probit_fit

  (* `nag_contab_probit args` fits a binary probit model (`g11ab`). *)
  val nag_contab_probit : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64, maxIter : int, tol : real} -> Contingency.probit_fit

  (* `g11ac args` fits a McKelvey-Zavoina ordered probit model (`Contingency.fitOrderedProbit`). *)
  val g11ac : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64, maxIter : int, tol : real} -> Contingency.ordered_probit_fit

  (* `nag_contab_ordered_probit args` fits an ordered probit model (`g11ac`). *)
  val nag_contab_ordered_probit : {limits : StatsLimits.t, x : Tensor.f64, y : Tensor.i64, maxIter : int, tol : real} -> Contingency.ordered_probit_fit

  (* `g11ba args` cross-tabulates integer observations into a multi-way table (`Contingency.crosstab`).

     Equivalents: NAG `g11ba` (`nag_contab_crosstab`). *)
  val g11ba : {dims : int vector, observations : Tensor.i64} -> Contingency.table

  (* `nag_contab_crosstab args` constructs a multi-way cross-tabulation (`g11ba`). *)
  val nag_contab_crosstab : {dims : int vector, observations : Tensor.i64} -> Contingency.table

  (* `g11bb tbl axes` computes a marginal sub-table over `axes` (`Contingency.marginal`). *)
  val g11bb : Contingency.table -> int list -> Contingency.table

  (* `nag_contab_marginal tbl axes` computes a marginal contingency table (`g11bb`). *)
  val nag_contab_marginal : Contingency.table -> int list -> Contingency.table

  (* `g11ca args` fits a hierarchical log-linear model by Deming-Stephan IPF (`Contingency.loglin`).

     Equivalents: NAG `g11ca` (`nag_contab_loglin_ipf`). *)
  val g11ca : {
    limits : StatsLimits.t, table : Contingency.table, margins : int list list, maxIter : int, tol : real
  } -> Contingency.loglin_result

  (* `nag_contab_loglin_ipf args` fits a log-linear model via IPF (`g11ca`). *)
  val nag_contab_loglin_ipf : {
    limits : StatsLimits.t, table : Contingency.table, margins : int list list, maxIter : int, tol : real
  } -> Contingency.loglin_result
end
