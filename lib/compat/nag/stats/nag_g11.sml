(* NAG Mark 31.1 Chapter G11 compatibility facade.

   Implements: NAG_G11 *)
structure NagG11 :> NAG_G11 =
struct
  val g11aa = HypothesisTest.chiSqCont
  val nag_contab_chi_sq = g11aa

  val g11ab = Contingency.fitProbit
  val nag_contab_probit = g11ab

  val g11ac = Contingency.fitOrderedProbit
  val nag_contab_ordered_probit = g11ac

  val g11ba = Contingency.crosstab
  val nag_contab_crosstab = g11ba

  val g11bb = Contingency.marginal
  val nag_contab_marginal = g11bb

  val g11ca = Contingency.loglin
  val nag_contab_loglin_ipf = g11ca
end
