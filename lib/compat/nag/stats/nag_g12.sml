(* NAG Mark 31.1 Chapter G12 compatibility facade.

   Implements: NAG_G12 *)
structure NagG12 :> NAG_G12 =
struct
  val g12aa = Survival.lifeTable
  val nag_surviv_life_table = g12aa

  val g12ab = Survival.lifeTableFromCounts
  val nag_surviv_life_table_counts = g12ab

  val g12ac = Survival.kaplanMeier
  val nag_surviv_kaplan_meier = g12ac

  val g12ad = Survival.nelsonAalen
  val nag_surviv_nelson_aalen = g12ad

  val g12ae = Survival.survDiff
  val nag_surviv_logrank = g12ae

  val g12ba = Survival.fitCoxPh
  val nag_surviv_cox_model = g12ba

  val g12za = Survival.fitAft
  val nag_surviv_aft_model = g12za
end
