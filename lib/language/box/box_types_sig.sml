(* The types of Box as a pass uses them: the declarations of a program by name,
   types compared and taken apart, the type of a term, and a cast put where it
   is needed. BoxLint says whether a program is right; what is here takes that
   for granted, and raises `Fail` where a program that the lint accepts would
   not have led.

   Area: Compiler and languages *)
signature BOX_TYPES =
sig
  (* ---- The declarations ---- *)

  (* The declarations of a program by their names. *)
  type env

  (* An inductive type, as `Box.Data` declares it. *)
  type data =
    {name : string, params : Box.kind list, mask : Box.slot list, coinductive : bool,
     view : Box.view option, constructors : Box.constructor list}

  (* `env p` is the declarations of `p`. Of two with one name the later one is
     kept. *)
  val env : Box.program -> env
  (* `typeDecl (env, name)` is the declaration of the type `name`: `Data`, `Alias`
     or `Abstract`. *)
  val typeDecl : env * string -> Box.decl option
  (* `constant (env, name)` is the declaration of the constant `name`: `Define`,
     `Extern` or `Axiom`. *)
  val constant : env * string -> Box.decl option
  (* `constantType d` is the type of the constant that `d` declares.

     Raises: `Fail` where `d` declares a type. *)
  val constantType : Box.decl -> Box.ty
  (* `constructor (env, name)` is the constructor `name`, its number among those of
     its type and the type. *)
  val constructor : env * string -> {data : data, index : int, constructor : Box.constructor} option

  (* ---- Variables in types ---- *)

  (* `instantiate (t, ts)` is `t` with its outermost `TBound`s replaced by `ts`: the
     last of `ts` for 0, as the parameters of a declaration are numbered. *)
  val instantiate : Box.ty * Box.ty list -> Box.ty
  (* `abstract (vs, t)` is `t` with the type variables `vs` turned into `TBound`s,
     the last of them into 0: what `instantiate` undoes. *)
  val abstract : int list * Box.ty -> Box.ty
  (* `substitute (s, t)` is `t` with each type variable of `s` replaced by its
     type. *)
  val substitute : Box.ty IntMap.map * Box.ty -> Box.ty
  (* `freeVars t` is the type variables of `t`. *)
  val freeVars : Box.ty -> IntSet.set

  (* ---- Types compared ---- *)

  (* `head env t` is `t` with no alias at its head: each that has all its arguments
     is replaced by what it stands for. *)
  val head : env -> Box.ty -> Box.ty
  (* `declared env t` is the name of the declared type that `t` is of once it is
     `head`, and what it is applied to; it has no name where a variable, a function
     or a type of the language itself is at its head. *)
  val declared : env -> Box.ty -> string option * Box.ty list
  (* `equal env (t, u)` is whether `t` and `u` are the same type once every alias is
     replaced. `any` is equal to itself alone. *)
  val equal : env -> Box.ty * Box.ty -> bool
  (* `agree env (t, u)` is whether `t` and `u` are equal but for places where one of
     them has `any`: the condition of a cast at depth. *)
  val agree : env -> Box.ty * Box.ty -> bool
  (* `view env t` is how the values of `t` are held, where the declaration of the
     type at its head says so. *)
  val view : env -> Box.ty -> Box.view option
  (* `fields env (con, types)` is the types of the fields of the constructor `con` of
     a type whose parameters are `types`.

     Raises: `Fail` where no such constructor is declared. *)
  val fields : env -> string * Box.ty list -> Box.ty list

  (* ---- Terms ---- *)

  (* `functionType (params, result)` is the type of a function that takes `params`
     and gives `result`. *)
  val functionType : Box.param list * Box.ty -> Box.ty
  (* `typeOf env vars e` is the type of `e`, whose variables have the types
     `vars`. *)
  val typeOf : env -> Box.ty IntMap.map -> Box.exp -> Box.ty
  (* `cast env (from, to, e)` is `e`, of the type `from`, as a term of the type `to`:
     `e` itself where the two are equal, one cast where one of them is `any`, one
     at depth where they agree, and two through `any` where they do not. *)
  val cast : env -> Box.ty * Box.ty * Box.exp -> Box.exp
  (* `mapTypes f e` is `e` with `f` applied to every type written in it. *)
  val mapTypes : (Box.ty -> Box.ty) -> Box.exp -> Box.exp
  (* `refresh next e` is `e` with new numbers for every variable that `e` binds, each
     from `next ()`: from 0, and none that the declaration has already. *)
  val refresh : (unit -> int) -> Box.exp -> Box.exp
end
