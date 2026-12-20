(* Core as desugaring builds it (the haskell98 roadmap's M15): each
   expression with its type.

   An expression is made with its type, worked out from its parts as
   CoreLint works it out, so that an argument that is not an atom can be
   bound by a `let` of its type; and the declarations of the program being
   built are kept, by which a constructor's fields and a newtype's
   unfolding are known.

   A name made here starts with `%`, which no name of Haskell's holds,
   neither a top-level entity's nor a local's (`x#3`).

   Area: Compiler and languages *)
signature HS_DS_CORE =
sig
  (* An expression and its type. *)
  type texp = Core.exp * Core.ty

  (* What a type constructor of the program is. *)
  datatype shape =
      DataS of (string * Core.ty list) list    (* a data type: its constructors and their fields *)
    | NewS of string * Core.ty                 (* a newtype: its constructor and the type it wraps *)
    | PrimS                                    (* a type of Core's own: `Int`, `World`, ... *)

  (* `reset ()` forgets every declaration and starts the names again. *)
  val reset : unit -> unit

  (* `fresh base` is a new name, `%base` and a number. *)
  val fresh : string -> string

  (* What is known of the declarations, kept: so that a desugaring of the
     library's modules, made once, is where each program's starts. *)
  type saved

  (* `save ()` is what is known now. *)
  val save : unit -> saved

  (* `restore s` makes `s` what is known. *)
  val restore : saved -> unit

  (* `canonical e` is `e` with each name made here that it binds numbered
     again, from 1 in the order they are bound, its base kept.

     So a value's Core is the same whatever was made before it. *)
  val canonical : Core.exp -> Core.exp

  (* `canonicalTy t` is `t` with each type variable named again by the
     place it is first met, `tK`.

     The checker numbers a value's type variables by what its unit took
     before it, and names them as its source wrote them, text the value's
     type does not read: so named, a value's type is written alike in each
     unit that imports it, however that unit's compile went
     (build-cache-issues.md, issue 40). *)
  val canonicalTy : Core.ty -> Core.ty

  (* `canonicalDecl d` is `d` with its types' variables named again as
     `canonicalTy` names them, one naming for all of `d`.

     A data type's parameters are among them; a value's body is left as
     it is. *)
  val canonicalDecl : Core.decl -> Core.decl

  (* ---- The declarations ---- *)

  (* `declare d` adds the data type, newtype, value or import `d` to what is
     known.

     A value is known by its type. *)
  val declare : Core.decl -> unit

  (* `tupleArity c` is the number of components of the tuple whose type and
     constructor are named `c`, `(,...,)`.

     A tuple is of arbitrary length (3.8): one not declared is declared
     where it is first wanted, by `tycon`, `conInfo` and the other lookups,
     and `valueType` gives its constructor as a function its type. *)
  val tupleArity : string -> int option

  (* `tupleData n` is the declaration of the tuple of `n` components. *)
  val tupleData : int -> Core.decl

  (* `tycon c` is the parameters and the shape of the type constructor `c`,
     Core's built-in ones among them. *)
  val tycon : string -> ((string * Core.kind) list * shape) option

  (* `conInfo k` is the type constructor of the constructor `k`, its
     parameters and its fields' types over them. *)
  val conInfo : string -> {tycon : string, params : (string * Core.kind) list, fields : Core.ty list} option

  (* `fieldsAt (k, args)` is the types of the fields of the constructor `k`
     of a type applied to `args`.

     Raises: `Fail` where `k` is not declared. *)
  val fieldsAt : string * Core.ty list -> Core.ty list

  (* `existentialsOf k` is the types the constructor `k` hides (M25), none
     where `k` is not declared.

     They are its fields' free type variables beyond its type's
     parameters, in order (Core.existentials). *)
  val existentialsOf : string -> (string * Core.kind) list

  (* `valueType x` is the type of the value `x` of the top level, or of
     rhc's runtime. *)
  val valueType : string -> Core.ty option

  (* `unfold t` is `t` unfolded once, where a newtype is at its head. *)
  val unfold : Core.ty -> Core.ty option

  (* `dataArgs t` is the type constructor at the head of `t`, a data type's
     or a newtype's, and its arguments. *)
  val dataArgs : Core.ty -> (string * Core.ty list) option

  (* ---- Types ---- *)

  (* `kindOf (vars, t)` is the kind of the type `t`, whose variables have
     the kinds `vars` or are of `*`. *)
  val kindOf : (string * Core.kind) list * Core.ty -> Core.kind

  (* `inferKinds (vars, known, tys)` is the kind of each of `vars`, which
     the types `tys` of kind `*` hold.

     Each is worked out from where it stands, and is `*` where nothing
     says; `known` gives the kinds of the other variables. *)
  val inferKinds : string list * (string -> Core.kind option) * Core.ty list -> (string * Core.kind) list

  (* `inferKindsOf (vars, known, tys)` is `inferKinds`, with a kind given
     where a variable has one: a parameter's kind signature
     (KindSignatures). *)
  val inferKindsOf : (string * Core.kind option) list * (string -> Core.kind option) * Core.ty list
                     -> (string * Core.kind) list

  (* `instantiate (t, tys)` is `t` without its first foralls, their
     variables replaced by `tys`, in order. *)
  val instantiate : Core.ty * Core.ty list -> Core.ty

  (* `applyType (t, args)` is the type of a function of type `t` given
     `args`. *)
  val applyType : Core.ty * Core.arg list -> Core.ty

  (* `params (t, n)` is the types of the first `n` parameters of a
     function of type `t`, and the type of what it gives then.

     Raises: `Fail` where `t` takes fewer. *)
  val params : Core.ty * int -> Core.ty list * Core.ty

  (* `lazyTy t` is `t` as a lazy binding holds it: without `!`. *)
  val lazyTy : Core.ty -> Core.ty

  (* ---- Expressions ---- *)

  (* `atom (x, k)` gives `k` the atom of `x`: itself where it is one,
     otherwise a variable bound to it by a lazy `let`. *)
  val atom : texp * (Core.atom * Core.ty -> texp) -> texp

  (* `atoms (xs, k)` is `atom` over each of `xs`, left to right. *)
  val atoms : texp list * ((Core.atom * Core.ty) list -> texp) -> texp

  (* `var (x, t)` is the variable `x` of type `t`. *)
  val var : string * Core.ty -> texp

  (* `app (f, args)` is `f` applied to `args`; `f` itself where there are
     none. *)
  val app : texp * Core.arg list -> texp

  (* `appAtoms (f, xs)` is `f` applied to the atoms of `xs`, each bound by
     `atom`. *)
  val appAtoms : texp * texp list -> texp

  (* `lam (binders, body)` is a lambda of `binders`; `body` itself where
     there are none. *)
  val lam : Core.binder list * texp -> texp

  (* `let_ (x, t, rhs, body)` is `let x : t = rhs in body`, `t` lazy. *)
  val let_ : string * Core.ty * texp * texp -> texp

  (* `letrec (bs, body)` binds `bs`, each with its lazy type, in each
     other and in `body`; `body` itself where there are none. *)
  val letrec : (string * Core.ty * texp) list * texp -> texp

  (* `force (x, k)` evaluates `x` by a `case` and gives `k` the evaluated
     variable and its type. *)
  val force : texp * (string * Core.ty -> texp) -> texp

  (* `forceRep (x, k)` evaluates `x`'s representation, through every newtype
     at its head, by casts, before `k ()`: what a strict field of a newtype's
     type forces. *)
  val forceRep : texp * (unit -> texp) -> texp

  (* `forced k` is whether each field of the constructor `k` is forced where
     it is applied: its `!`, or a strict field of a newtype's type, lazy in
     Core (`setForced`). *)
  val forced : string -> bool list

  (* `setForced (k, flags)` gives the constructor `k` the fields it forces,
     where they are not its fields' `!`. *)
  val setForced : string * bool list -> unit

  (* `forcedOverrides ()` is each constructor `setForced` gave its flags. *)
  val forcedOverrides : unit -> (string * bool list) list

  (* `markForced ()` starts what `forcedSince` reads. *)
  val markForced : unit -> unit

  (* `forcedSince s` is each constructor given its flags since the last
     `markForced` that `s`, saved then, has none for, by key.

     It is `forcedOverrides ()` less those of `s`, at the cost of those
     given since (build-cache-issues.md, issue 39). *)
  val forcedSince : saved -> (string * bool list) list

  (* `caseCon (x, ty, alts, default)` is a `case` on the atom `x` of the
     data type `ty`.

     It has an alternative for each constructor of `alts`, made of its
     fields' names and types, and `default` for the others, left out where
     `alts` covers them all.

     Raises: `Fail` where `ty` is not a data type. *)
  val caseCon : Core.atom * Core.ty * (string * ((string * Core.ty) list -> texp)) list * texp option -> texp

  (* `caseConEx (x, ty, alts, default)` is caseCon's `case`, each
     alternative with the names of its constructor's hidden types (M25).

     An alternative whose constructor hides types is an AltConEx.

     Raises: `Fail` where `ty` is not a data type. *)
  val caseConEx : Core.atom * Core.ty * (string * string list * ((string * Core.ty) list -> texp)) list * texp option -> texp

  (* `ifBool (c, t, e)` is `case c of True -> t; False -> e`. *)
  val ifBool : texp * texp * texp -> texp

  (* `con (k, tys, xs)` is the constructor `k` at the types `tys` applied
     to the atoms of `xs`. *)
  val con : string * Core.ty list * texp list -> texp

  (* `cast (x, t)` is `x` cast to the type `t`, into or out of a newtype. *)
  val cast : texp * Core.ty -> texp

  (* `fail (kind, message, t)` is an expression of type `t` that raises
     the exception the primitive `kind` makes of `message`.

     `kind` is `exn_pattern` for a match that fails, `exn_error` for
     `error`'s. It calls one of `raisers`, at `t`. *)
  val fail : string * string * Core.ty -> texp

  (* `mentions (x, e)` is whether the variable `x` occurs in `e`, which
     binds no other `x`. *)
  val mentions : string * Core.exp -> bool

  (* `names e` is every variable `e` holds, bound in it or not, and every
     constructor, each once. *)
  val names : Core.exp -> string list

  (* `raisers` is the values `fail` calls, a declaration each, which a
     program that uses `fail` holds. *)
  val raisers : Core.decl list

  (* `unitTy` is the type of Haskell's `()`, rhc's runtime's. *)
  val unitTy : Core.ty

  (* `unitVal ()` is the value `()`. *)
  val unitVal : unit -> texp
end
