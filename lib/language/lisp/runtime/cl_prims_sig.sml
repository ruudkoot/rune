(* Shared Common Lisp primitive table and direct-style execution for `ClSupport`
   and `ClEvalBridge` (docs/plans/language/lisp.md, M7, M10).

   Area: Languages *)
signature CL_PRIMS =
sig
  (* `hasPrim name` returns `true` iff `name` is registered in the shared primitive table. *)
  val hasPrim : string -> bool

  (* `primNames ()` returns all registered primitive names in sorted order. *)
  val primNames : unit -> string list

  (* `callPrim (name, args)` executes primitive `name` on `args` in direct style,
     updating `ClControl.mvCount` / `ClControl.mvBuf` for multi-value primitives
     and signaling Common Lisp conditions via `ClControl.error` on errors. *)
  val callPrim : string * ClVal.cl_val list -> ClVal.cl_val

  (* `numErrToCondition (opName, err, msg)` signals the ANSI condition matching `err`. *)
  val numErrToCondition : string * ClNum.num_err * string -> 'a
end
