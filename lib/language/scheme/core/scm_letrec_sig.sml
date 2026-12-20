(* Waddell-Sarkar-Dybvig (2005) `letrec*` / `letrec` fixer
   (docs/plans/language/scheme.md, M6).

   Partitions `LetrecStar` bindings into `Unreferenced`, `Simple`, `Lambda`,
   and `Complex`, dropping pure unreferenced bindings, converting non-recursive
   bindings to `Let`, grouping mutually recursive `Lam`s into pure `LetrecStar`
   SCCs, and guarding premature reads/writes of `Complex` bindings with
   `$uninit` and `$check-init`.

   Area: Compiler and languages *)
signature SCM_LETREC =
sig
  (* Binding classification produced by Waddell-Sarkar-Dybvig analysis. *)
  datatype binding_class =
      Unreferenced
    | Simple
    | Lambda
    | Complex

  (* `classify (bindings, body)` returns the classification of each binding in
     `LetrecStar (bindings, body)` in declaration order. *)
  val classify : (int * ScmCore.core_exp) list * ScmCore.core_exp -> (int * binding_class) list

  (* `fixLetrecStar (bindings, body)` lowers a single `letrec*` form after
     assuming subexpressions are already fixed. *)
  val fixLetrecStar : (int * ScmCore.core_exp) list * ScmCore.core_exp -> ScmCore.core_exp

  (* `fixLetrec (bindings, body)` lowers a `letrec` form using the same
     partitioning and `<uninitialized>` checks. *)
  val fixLetrec : (int * ScmCore.core_exp) list * ScmCore.core_exp -> ScmCore.core_exp

  (* `fixExp e` recursively fixes every `LetrecStar` in `e`. *)
  val fixExp : ScmCore.core_exp -> ScmCore.core_exp

  (* `fixProgram p` fixes every `LetrecStar` in `p`. *)
  val fixProgram : ScmCore.program -> ScmCore.program
end
