(* The types of Haskell 98's checker (the haskell98 roadmap's M13, D31):
   kinds, types with unification variables, predicates and schemes, and
   first-order unification with levels.

   A type constructor is named by the key of its entity (`HsModules.key`),
   or is one of the built-in ones, named as the renamer leaves them: `()`,
   `[]`, `->`, and the tuples' `(,)`, `(,,)` and on. A unification
   variable is a cell, linked once it is solved; its level is the depth of
   the binding group that made it, so that generalisation takes the
   variables deeper than the group's level, and its home is the module
   whose code made it, which Rule 2 in a cycle reads (D30). A variable of a
   signature or of an instance head, fixed while it is checked, is rigid.

   Area: Compiler and languages *)
signature HS_TYPES =
sig
  (* A kind, with variables that kind inference solves. *)
  datatype kind = KStar | KFun of kind * kind | KVar of kvar ref
  (* A kind variable: unsolved, by its number, or linked to a kind. *)
  and kvar = KFree of int | KLink of kind

  (* `newKind ()` is a fresh kind variable. *)
  val newKind : unit -> kind

  (* `kindRepr k` follows the links of `k`'s variable, if it has one. *)
  val kindRepr : kind -> kind

  (* `defaultKind k` is `k` with every unsolved variable made `*`. *)
  val defaultKind : kind -> kind

  (* `showKind k` is `k` as the Report writes one. *)
  val showKind : kind -> string

  (* Two kinds that cannot be one. *)
  exception KindMismatch of kind * kind

  (* `unifyKind (a, b)` makes `a` and `b` one kind.

     Raises: `KindMismatch` where they cannot be. *)
  val unifyKind : kind * kind -> unit

  (* A rigid variable: a number for itself and its name as written. *)
  type rigid = {id : int, name : string}

  (* A type. `TGen i` is the `i`th variable a scheme binds.

     `TForall (vs, ps, t)` is a polytype under RankNTypes (the haskell2010
     roadmap's M26), `forall vs. ps => t`: its variables, each with its
     kind, are rigid variables of its own (`newBound`), which its context
     and type name; it stands where a type of higher rank has one, never
     for a unification variable (no impredicative type). *)
  datatype ty =
      TCon of string
    | TAp of ty * ty
    | TMeta of meta ref
    | TGen of int
    | TRigid of rigid
    | TForall of (rigid * kind) list * {cls : string, tys : ty list} list * ty
  (* A unification variable: unsolved, with its number, its level and its
     home module, or linked to the type it was solved as. *)
  and meta =
      Free of {id : int, level : int, home : string}
    | Link of ty

  (* A predicate, `C t1 ... tn`: a class, by the key of its entity, and its
     arguments, one for each of the class's parameters (one in Haskell 98). *)
  type pred = {cls : string, tys : ty list}

  (* A scheme: the number of variables it binds, its context and its type,
     over `TGen 0` to `TGen (vars - 1)`. *)
  type scheme = {vars : int, ctx : pred list, ty : ty}

  (* The unit's type constructor, `()`. *)
  val unitCon : string
  (* The list's type constructor, `[]`. *)
  val listCon : string
  (* The function's type constructor, `->`. *)
  val arrowCon : string
  (* `tupleCon n` is the type constructor of the tuples of `n` components. *)
  val tupleCon : int -> string

  (* `builtinKind name` is the kind of a built-in type constructor. *)
  val builtinKind : string -> kind option

  (* `fn_ (a, b)` is the type `a -> b`. *)
  val fn_ : ty * ty -> ty
  (* `list t` is the type `[t]`. *)
  val list : ty -> ty
  (* `tuple ts` is the tuple of the types `ts`. *)
  val tuple : ty list -> ty
  (* The unit's type, `()`. *)
  val unit : ty

  (* `apply (t, args)` is `t` applied to `args`, left to right. *)
  val apply : ty * ty list -> ty
  (* `spine t` is the head of `t` and its arguments. *)
  val spine : ty -> ty * ty list

  (* `newMeta (level, home)` is a fresh unification variable. *)
  val newMeta : int * string -> ty

  (* `renumber n` makes the next fresh unification and kind variables
     number from `n`, where they have not passed it.

     What follows is then numbered alike however much came before it below
     `n` (rhc's saved world, a program checked by interfaces). *)
  val renumber : int -> unit

  (* `numberFrom n` makes the next fresh unification and kind variables
     number from `n`, whatever came before.

     The caller sees that no variable it numbered at or past `n` stands. *)
  val numberFrom : int -> unit

  (* `newBound name` is a fresh variable for a polytype to bind: its number
     below zero, apart from every rigid variable the checker makes. *)
  val newBound : string -> rigid

  (* `substRigid (s, t)` replaces each rigid variable of `t` that `s`
     numbers by its type there. *)
  val substRigid : (int * ty) list * ty -> ty

  (* `freshen t` is `t` with each `forall`'s variables made afresh (M26). *)
  val freshen : ty -> ty

  (* `impredicativeAt t` is where `t` gives a polytype as a type's
     argument (M26).

     It is the key of the type constructor other than the arrow that `t`
     gives a type with `forall` in it as an argument, which
     ImpredicativeTypes would allow, if there is one, "" for a type
     variable applied to it. *)
  val impredicativeAt : ty -> string option

  (* `isForall t` holds where `t` is a polytype at its head. *)
  val isForall : ty -> bool

  (* `hasForall t` holds where `t` has a polytype anywhere. *)
  val hasForall : ty -> bool

  (* `rigidIn (ids, t)` holds where `t` names a rigid variable numbered in
     `ids`. *)
  val rigidIn : int list * ty -> bool

  (* `repr t` follows `t`'s links to its head. *)
  val repr : ty -> ty

  (* `zonk t` is `t` with every solved variable replaced, through. *)
  val zonk : ty -> ty

  (* `metas t` is the unsolved variables of `t`, each once, in order. *)
  val metas : ty -> meta ref list

  (* `predMetas p` is the unsolved variables of the predicate `p`'s
     arguments, each once, in order. *)
  val predMetas : pred -> meta ref list

  (* `metaId m` is the number of an unsolved variable. *)
  val metaId : meta ref -> int
  (* `metaLevel m` is the level of an unsolved variable. *)
  val metaLevel : meta ref -> int
  (* `metaHome m` is the module whose code made an unsolved variable. *)
  val metaHome : meta ref -> string
  (* `setLevel (m, l)` moves an unsolved variable to the level `l`. *)
  val setLevel : meta ref * int -> unit

  (* Two types that differ, which unification cannot make one. *)
  exception Mismatch of ty * ty
  (* A variable that occurs in the type unification would make it. *)
  exception Occurs of ty * ty

  (* `unify watch (a, b)` makes `a` and `b` one type, solving variables.

     Two polytypes are one where, their variables renamed alike, their
     kinds, contexts and types are; a variable outside them is never
     solved to a type that names their variables.

     On each variable it solves, `watch` is told it and the type.

     Raises: `Mismatch` where the types differ, and `Occurs` where a
     variable would contain itself. *)
  val unify : (meta ref * ty -> unit) -> ty * ty -> unit

  (* `instantiate (s, level, home)` is `s`'s type and context with fresh
     variables for its own, and those variables. *)
  val instantiate : scheme * int * string -> ty list * pred list * ty

  (* `substGen (ts, t)` replaces `TGen i` by the `i`th of `ts`. *)
  val substGen : ty list * ty -> ty

  (* `mapPred f p` is the predicate `p` with `f` applied to each of its
     arguments. *)
  val mapPred : (ty -> ty) -> pred -> pred

  (* `nameOfKey k` is the name of the entity of key `k`, as a message shows
     it; a built-in name is itself. *)
  val nameOfKey : string -> string

  (* `show t` is `t` as Haskell writes it.

     Its unsolved variables are named `t1`, `t2` and on by their numbers,
     a rigid variable by its name as written. *)
  val show : ty -> string

  (* `showArg t` is `t` as an argument of a predicate writes it: in
     parentheses where it is an application. *)
  val showArg : ty -> string

  (* `showPred p` is the predicate `p` as a context writes it: an argument
     that is an application in parentheses. *)
  val showPred : pred -> string

  (* `showScheme s` is the scheme `s` as a signature writes it, its
     variables `a`, `b` and on. *)
  val showScheme : scheme -> string
end
