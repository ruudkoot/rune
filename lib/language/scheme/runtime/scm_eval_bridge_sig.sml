(* On-demand runtime eval/load/environment bridge connecting `ScmSupport`
   dispatch hooks, `ScmControl` dynamic extent (`winders`, `handlers`,
   `params`, `ScmVal.Cont`), `ScmExpand` hygienic macro expansion, and
   CPS `ScmInterp` execution (docs/plans/language/scheme.md, D7 and M10).

   Area: Compiler and languages *)
signature SCM_EVAL_BRIDGE =
sig
  (* `install ()` binds `ScmSupport.evalCpsHook`, `ScmSupport.loadCpsHook`,
     `ScmSupport.envHook`, and `ScmSupport.interactionEnvHook` to the live
     expander + `ScmInterp` bridge wired to `ScmControl`. *)
  val install : unit -> unit

  (* `bridge_eval_proc ()` returns the Scheme `eval` procedure value. *)
  val bridge_eval_proc : unit -> ScmVal.scm_val

  (* `bridge_load_proc ()` returns the Scheme `load` procedure value. *)
  val bridge_load_proc : unit -> ScmVal.scm_val

  (* `bridge_environment_proc ()` returns the Scheme `environment` procedure value. *)
  val bridge_environment_proc : unit -> ScmVal.scm_val

  (* `bridge_interaction_environment_proc ()` returns the Scheme
     `interaction-environment` procedure value. *)
  val bridge_interaction_environment_proc : unit -> ScmVal.scm_val

  (* `bridge_scheme_report_environment_proc ()` returns the Scheme
     `scheme-report-environment` procedure value. *)
  val bridge_scheme_report_environment_proc : unit -> ScmVal.scm_val

  (* `bridge_null_environment_proc ()` returns the Scheme `null-environment`
     procedure value. *)
  val bridge_null_environment_proc : unit -> ScmVal.scm_val
end
