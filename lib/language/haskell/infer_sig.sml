(* Haskell 98's type checker (the haskell98 roadmap's M13, D30, D31, D32,
   D33): one inference over the renamed, fixity-resolved trees of a unit,
   the modules of one strongly connected group, joined, so that a binding
   group or a type group may cross its modules, with what it chose
   recorded by node in HsEvidence's table.

   Types by first-order unification with levels; kinds by HsKinds;
   classes, instances and the derived instances' contexts, by the fixpoint
   10.1 allows, in HsClasses; each overloaded use leaves a placeholder,
   resolved at generalisation as a dictionary parameter, an instance's
   dictionary, a superclass's, deferred outward, or defaulted. Declaration
   groups by dependency of bindings alone, a signature cutting none, each
   group's explicitly typed bindings apart and its implicitly typed ones
   typed as one (Typing Haskell in Haskell's split in its conformant form,
   R21(c)), one context for each implicit group (R21(a)),
   the contexts of a group's signatures identical up to renaming (R21(b)),
   a signature on a pattern binding that is not simple refused (R19), and
   the monomorphism restriction by 4.5.5's simple pattern binding (R18).
   A restricted group's constrained variables stay open, and at the top
   level are defaulted at the end of the module (R20), by the `default` of
   the module their constraints arose in, refused where two modules'
   differ, and refused where another module of the cycle fixes one (D30);
   under `--cycle-default=scc`, by the group's one `default`, and closed at
   the end of the group (an extension). Defaulting by 4.3.4's conditions
   (R22).

   Area: Compiler and languages *)
signature HS_INFER =
sig
  (* What the checker knows of the program before a unit: the types of
     its values, its type constructors, classes and instances. *)
  type env

  (* `initial {primitives}` is the environment with the built-in types and
     constructors alone, and the values `primitives`.

     Each primitive has the type `forall a. a`, until the overlay types
     them (M17). *)
  val initial : {primitives : string list} -> env

  (* Where Rule 2 closes and which `default` holds in a cycle (D30). *)
  datatype cycleDefault = PerModule | PerGroup

  (* A module of a unit: its identity, its renamed and resolved tree,
     whether it is the library's, and its language.

     Each of its bindings is checked under its language (HsLanguage; the
     haskell2010 roadmap's D10). *)
  type module_ = {id : string, ast : HsAst.module, library : bool, language : HsLanguage.t}

  (* `check {env, unit, cycleDefault, prelude, fixity, evidence,
     standard}` checks the modules of `unit`, recording into `evidence`.

     Each binding is checked under its module's language: under
     RelaxedPolyRec (2010's 4.5.1) a use of a variable with a signature
     makes no dependency of the binding that uses it. `cycleDefault` is the
     unit's, on which a cycle's modules agree.

     It gives the environment with the unit's types, constructors,
     classes, instances and values, the errors, and the derived
     instances' methods, made by HsDerive (M14), each with its module and
     its instance's identity. `fixity key` is the fixity of the operator
     of `key`, for a derived `Show` and `Read`. `prelude (space, name)` is
     the key of the entity the Prelude exports under `name`, `"t"` for a
     type or class and `"v"` for a value, for what the Report's
     translations name: `Bool`, `Char`, `Integer`, `Double`, `Num`,
     `Fractional`, `Eq`, `Ord`, `Enum`, `Integral`, `Monad`. `standard key`
     is whether the class of `key` is a standard class, one the Prelude
     or a standard library defines (4.3.4): the program's library's
     (the haskell2010 roadmap's D20). *)
  val check : {env : env, unit : module_ list, cycleDefault : cycleDefault,
               prelude : string * string -> string option, fixity : string -> (HsAst.fixity * int) option,
               evidence : HsEvidence.table, standard : string -> bool}
              -> {env : env, errors : (HsSource.span * string) list, derived : (string * string * HsAst.decl list) list}

  (* `warnings` is the warnings of the checks made, in order, each where
     it arose, until the client takes them.

     They are C6's: a newtype's class derived by DeriveAnyClass where
     GeneralizedNewtypeDeriving is on too, as GHC warns. *)
  val warnings : (HsSource.span * string) list ref

  (* `renumber n` makes the checker's next fresh variables, and HsTypes',
     number from `n`, where they have not passed it.

     A program's are then numbered alike however much of the library was
     checked before them (rhc's saved world, a program checked by
     interfaces), and stay apart from each other and from the library's,
     since a dictionary's name is one of them. *)
  val renumber : int -> unit

  (* `numberFrom n` makes the checker's next fresh variables, and HsTypes',
     number from `n`, whatever came before.

     A unit given a range of its own is then numbered alike whatever was
     checked before it: the library's units, which the saved world and a
     whole program check in different numbers. *)
  val numberFrom : int -> unit

  (* What the environment holds of one module's entities, by key.

     That is its values' types (its constructors', fields' and methods'
     among them), its type constructors and synonyms, its classes, the
     instances it declares or derives, and what the checker keeps of its
     constructors, fields and methods. A unit's interface holds its
     modules' parts (HsModIface, the haskell98 roadmap's M21). `specified`
     are the keys of its values whose variables a type argument names, in
     their scheme's order (the haskell2010 roadmap's M24). *)
  type part = {values : (string * HsTypes.scheme) list, tycons : HsKinds.tycon list, classes : HsClasses.class list,
               instances : HsClasses.instance list,
               cons : (string * {tycon : string, arity : int, fields : string list, strict : bool list}) list,
               fields : (string * {tycon : string, ty : HsTypes.ty, cons : (string * int) list}) list,
               methods : (string * {cls : string, scheme : HsTypes.scheme}) list, specified : string list}

  (* `part (env, id)` is what `env` holds of the entities of the module
     `id`, and of the instances it declares.

     It costs as those, not as every module's (build-cache-issues.md,
     issue 39). *)
  val part : env * string -> part

  (* `extend (env, p)` is `env` with the part `p`, as a client checks
     against a module it has only the interface of. *)
  val extend : env * part -> env

  (* `setReaches f` makes `f (m, n)` the checker's answer to 5.4's scope.

     `f (m, n)` is whether a chain of imports leads from the module `m` to
     `n`, `m` among those it reaches: an instance is in scope in a module
     only where it reaches the instance's (R26). The driver sets it from
     the program's graph; until it does, every instance is in scope
     everywhere. *)
  val setReaches : (string * string -> bool) -> unit

  (* `setInScope f` makes `f (m, k)` the checker's answer to whether the
     entity of the key `k` is in scope in the module `m`, by any name.

     A newtype is a marshallable foreign type only where its constructor
     is (8.4.2; the haskell2010 roadmap's D32). The driver sets it from
     the renamer's scopes; until it does, every entity is in scope
     everywhere. *)
  val setInScope : (string * string -> bool) -> unit

  (* `valueScheme (env, key)` is the type of the value of `key`. *)
  val valueScheme : env * string -> HsTypes.scheme option

  (* `tyconKind (env, key)` is the kind the checker gave the type
     constructor `key`.

     4.6 gives it by dependency group, from every declaration of the group
     and from contexts, and `*` where nothing fixes it. *)
  val tyconKind : env * string -> HsTypes.kind option

  (* `classes env` is the classes and instances of `env`. *)
  val classes : env -> HsClasses.env
end
