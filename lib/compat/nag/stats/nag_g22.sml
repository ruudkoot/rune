(* NAG Mark 31.1 Chapter G22 compatibility facade.

   Implements: NAG_G22 *)
structure NagG22 :> NAG_G22 =
struct
  type formula_handle = StatsFormula.handle_t

  val g22ya = StatsFormula.createHandle
  val nag_lm_formula_init = g22ya

  val g22yb = StatsFormula.withFormula
  val nag_lm_formula_update = g22yb

  val g22yc = StatsFormula.addTerm
  val nag_lm_formula_add_term = g22yc

  val g22yd = StatsFormula.dropTerm
  val nag_lm_formula_drop_term = g22yd

  val g22ye = StatsFormula.withContrast
  val nag_lm_formula_set_contrast = g22ye

  val g22yf = StatsFormula.handleTermNames
  val nag_lm_formula_terms = g22yf

  val g22za = StatsFormula.buildDesignMatrix
  val nag_lm_design_matrix = g22za
end
