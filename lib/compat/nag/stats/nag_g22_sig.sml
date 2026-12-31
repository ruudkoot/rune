(* NAG Mark 31.1 Chapter `G22` compatibility facade: pure immutable handle-based
   linear-model formula specification, incremental term editing, contrast
   configuration, and design-matrix builder feeding `Regression`, `Glm`, and
   `MixedEffects`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G22` (`g22ya`, `g22yb`, `g22yc`, `g22yd`,
   `g22ye`, `g22za`); `StatsFormula`. *)
signature NAG_G22 =
sig
  (* Immutable `G22` formula and submodel specification handle (`StatsFormula.handle_t`). *)
  type formula_handle = StatsFormula.handle_t

  (* `g22ya spec` creates an immutable `G22` formula handle (`StatsFormula.createHandle`).

     Equivalents: NAG `g22ya` (`nag_lm_formula_init`). *)
  val g22ya : {
    limits : StatsLimits.t,
    vars : StatsFormula.var_spec vector,
    formula : string
  } -> formula_handle

  (* `nag_lm_formula_init spec` creates an immutable `G22` formula handle (`g22ya`). *)
  val nag_lm_formula_init : {
    limits : StatsLimits.t,
    vars : StatsFormula.var_spec vector,
    formula : string
  } -> formula_handle

  (* `g22yb (h, formula)` updates the formula string on an immutable handle (`StatsFormula.withFormula`).

     Equivalents: NAG `g22ya` (`nag_lm_formula_update`). *)
  val g22yb : formula_handle * string -> formula_handle

  (* `nag_lm_formula_update (h, formula)` updates the formula string (`g22yb`). *)
  val nag_lm_formula_update : formula_handle * string -> formula_handle

  (* `g22yc (h, term)` returns a handle with Wilkinson term `term` added (`StatsFormula.addTerm`).

     Equivalents: NAG `g22ya` (`nag_lm_formula_add_term`). *)
  val g22yc : formula_handle * string -> formula_handle

  (* `nag_lm_formula_add_term (h, term)` adds a term to a formula handle (`g22yc`). *)
  val nag_lm_formula_add_term : formula_handle * string -> formula_handle

  (* `g22yd (h, term)` returns a handle with Wilkinson term `term` dropped (`StatsFormula.dropTerm`).

     Equivalents: NAG `g22ya` (`nag_lm_formula_drop_term`). *)
  val g22yd : formula_handle * string -> formula_handle

  (* `nag_lm_formula_drop_term (h, term)` drops a term from a formula handle (`g22yd`). *)
  val nag_lm_formula_drop_term : formula_handle * string -> formula_handle

  (* `g22ye (h, varName, kind)` returns a handle overriding categorical contrasts (`StatsFormula.withContrast`).

     Equivalents: NAG `g22ya` (`nag_lm_formula_set_contrast`). *)
  val g22ye : formula_handle * string * StatsFormula.contrast_kind -> formula_handle

  (* `nag_lm_formula_set_contrast (h, varName, kind)` overrides factor contrasts (`g22ye`). *)
  val nag_lm_formula_set_contrast : formula_handle * string * StatsFormula.contrast_kind -> formula_handle

  (* `g22yf h` returns the expanded fixed-effect term names held by `h` (`StatsFormula.handleTermNames`). *)
  val g22yf : formula_handle -> string vector

  (* `nag_lm_formula_terms h` returns the expanded fixed-effect term names (`g22yf`). *)
  val nag_lm_formula_terms : formula_handle -> string vector

  (* `g22za h data` constructs the design matrix, optional response, optional offset, and column names (`StatsFormula.buildDesignMatrix`).

     Equivalents: NAG `g22za` (`nag_lm_design_matrix`). *)
  val g22za : formula_handle -> {
    numeric : (string * Tensor.f64) list,
    categorical : (string * int vector) list
  } -> {
    x : Tensor.f64,
    y : Tensor.f64 option,
    offset : Tensor.f64 option,
    columnNames : string vector,
    termIndices : int vector
  }

  (* `nag_lm_design_matrix h data` constructs the linear-model design matrix (`g22za`). *)
  val nag_lm_design_matrix : formula_handle -> {
    numeric : (string * Tensor.f64) list,
    categorical : (string * int vector) list
  } -> {
    x : Tensor.f64,
    y : Tensor.f64 option,
    offset : Tensor.f64 option,
    columnNames : string vector,
    termIndices : int vector
  }
end
