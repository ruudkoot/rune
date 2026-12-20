(* The type constructors of Haskell 98's checker and their kinds (the
   haskell98 roadmap's M13; the Report's 4.6): kind inference over a
   unit's `data`, `newtype`, `type` and `class` declarations by dependency
   group, a kind left open defaulting to `*`, so that a type group may
   cross the modules of a cycle (R28, D30); the kind checking of every
   other type a program writes; and the types of the tree made the
   checker's, synonyms expanded.

   Area: Compiler and languages *)
signature HS_KINDS =
sig
  (* A type constructor: its key, its kind and the number of its
     parameters.

     With them, its right-hand side over `TGen 0` and on, for a synonym,
     its constructors' keys, for `data` and `newtype`, and whether it is a
     newtype. *)
  type tycon = {key : string, kind : HsTypes.kind, params : int, synonym : HsTypes.ty option,
                cons : string list, newtype : bool}

  (* The type constructors of a program, by key. *)
  type env = tycon StringMap.map

  (* `find (env, key)` is the type constructor of `key`, the built-in
     ones among them. *)
  val find : env * string -> tycon option

  (* `keyOf n` is the key of the type constructor or class the name `n`
     of the renamed tree stands for. *)
  val keyOf : HsAst.name -> string

  (* `typeAsClass (n, tc, section)` is the message that refuses `n`, the
     type constructor `tc`'s name, where a class is wanted.

     It cites `section`, the section of the Report that wants a class. A
     class's name where a type is wanted, `checkType` and `checkContext`
     refuse. *)
  val typeAsClass : HsAst.name * tycon * string -> string

  (* `infer {env, classKind, decls}` infers the kinds of `decls`, the
     type-level declarations of a unit, each with its module's identity.

     A type's standalone kind signature (StandaloneKindSignatures) gives
     its parameters' kinds, and a synonym's the kind of its right-hand
     side; a class's is refused.

     It gives the environment with their type constructors, the kinds of
     the unit's classes' parameters, by the class's key, and the errors.
     `classKind` gives the kinds of a class of an earlier unit. *)
  val infer : {env : env, classKind : string -> HsTypes.kind list option, decls : (string * HsAst.decl) list}
              -> {env : env, classKinds : (string * HsTypes.kind list) list, errors : (HsSource.span * string) list}

  (* `setLanguages f` makes `f file` the language of the module of
     `file`, which the checker sets before `infer`.

     Under LiberalTypeSynonyms a synonym of such a module's types is
     checked to be applied to all its parameters after the synonyms are
     expanded, so a synonym given fewer may be the argument of another
     that applies it to all; without it, the refusal hints at it. Until it
     is set, no module has it. *)
  val setLanguages : (string -> HsLanguage.t option) -> unit

  (* `checkType {env, classKind, vars} (t, want)` checks that the type `t`
     is well kinded, of kind `want`.

     Its variables' kinds are in `vars`, which it extends.

     Raises: `HsSource.Error` for a type ill kinded. *)
  val checkType : {env : env, classKind : string -> HsTypes.kind list option, vars : HsTypes.kind StringMap.map ref}
                  -> HsAst.ty * HsTypes.kind -> unit

  (* `checkContext {env, classKind, vars} ctx` checks each class
     assertion of the context `ctx`. *)
  val checkContext : {env : env, classKind : string -> HsTypes.kind list option, vars : HsTypes.kind StringMap.map ref}
                     -> HsAst.ty option -> unit

  (* `convert (env, var) t` is the type `t` as the checker's, its
     variables by `var`.

     Its synonyms are expanded.

     Raises: `HsSource.Error` for a synonym not applied to all its
     parameters, under LiberalTypeSynonyms after the expansion. *)
  val convert : env * (string -> HsTypes.ty) -> HsAst.ty -> HsTypes.ty

  (* `contextPreds (env, var) ctx` is the predicates of a context. *)
  val contextPreds : env * (string -> HsTypes.ty) -> HsAst.ty option -> HsTypes.pred list

  (* `tyVars t` is the type variables of `t`, each once, in order. *)
  val tyVars : HsAst.ty -> string list
end
