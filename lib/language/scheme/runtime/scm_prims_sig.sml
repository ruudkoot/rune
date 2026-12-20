(* Unified Scheme primitive dispatcher backing `ScmSupport` and standard
   Scheme libraries (`ScmVal`, `ScmNum`, `ScmEqual`, `ScmControl`,
   `ScmRecords`, `ScmPorts`, `ScmBytevec`, `ScmHashtab`, `ScmEnums`,
   Unicode `CodePoint`/`CaseFold`/`Normalize`, `Random`, and OS primitives)
   (docs/plans/language/scheme.md, D19, M7).

   Area: Compiler and languages *)
signature SCM_PRIMS =
sig
  (* `callPrimDirect (name, args)` evaluates primitive `name` directly.

     On runtime failure, sets `ScmControl.errFlag` / `ScmControl.errVal` with
     a structured R6RS/R7RS condition object and returns `ScmVal.Void`. *)
  val callPrimDirect : string * ScmVal.scm_val list -> ScmVal.scm_val

  (* `callPrimCps (name, args, k)` evaluates primitive `name` in CPS, invoking
     `ScmControl.raiseNonContinuable` on errors. *)
  val callPrimCps : string * ScmVal.scm_val list * (ScmVal.scm_val -> unit) -> unit
end
