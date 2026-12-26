(* Box, the typed erased language: what is left of a definition of Lean or of
   Rocq when its proofs and its types are gone, with the types of what computes
   kept. An eraser makes it, passes rewrite it, and it becomes Mid
   (`docs/plans/language/rtt.md`, D15 to D17).

   Its terms are those of MetaRocq's erased language, lambda-box, and mean what
   they mean there. Its types are Mid's: rank n, higher kinds, abstract
   constants, and `any` for what System F has no word for. Every binder, every
   `let` and every result has its type, and types are applied explicitly.

   **Evaluation** is by value and from left to right. A type changes nothing of
   it: a function of types alone computes its body at once. A constant computes
   its value when it is first used, and keeps it. `Box`, what is left of a proof
   or of a type, gives `Box` again when it is applied. What `Cofix` defines is
   computed when a match or a field asks for it, and what `Delay` holds when
   `Force` does.

   **Variables** are numbers from 0, and no two binders of one declaration have the same
   one; so a term moves without a renaming, and a copy that is put beside its
   original takes new numbers (`BoxTypes.refresh`). The name in a binder is for
   people. In the type of a declaration a variable is a de Bruijn index
   (`TBound`), so that equal types are equal values.

   **Casts** are the only place where the eraser is believed rather than
   checked. One from or to `any` is a plain cast. One between two types that
   agree but for an `any` inside, as `List any` and `List Nat`, is a cast at
   depth, and is marked. There is no other: two types that differ in more are
   crossed through `any`, by two casts.

   Area: Compiler and languages *)
signature BOX =
sig
  (* ---- Types ---- *)

  (* The kind of a type. *)
  datatype kind =
      Star                     (* the types of values *)
    | Arrow of kind * kind     (* from types of one kind to types of another *)

  (* A type. *)
  datatype ty =
      TVar of int              (* a type variable that a function of the term binds *)
    | TBound of int            (* the variable of the nth `TForall` outwards, or parameter of the declaration *)
    | TCon of string           (* a type that the program declares *)
    | TApp of ty * ty          (* a type applied to a type *)
    | TArrow of ty * ty        (* a function *)
    | TForall of kind * ty     (* a value for every type of the kind, which is `TBound 0` inside *)
    | TLazy of ty              (* a value computed when it is asked for, once: Lean's `Thunk` *)
    | TBox                     (* what is left of a proof or of a type: `Box` alone *)
    | TAny                     (* a type that System F has no word for *)

  (* ---- Terms ---- *)

  (* The binder of a variable: its number, its name and its type. *)
  type binder = {var : int, name : string, ty : ty}

  (* The binder of a type variable. *)
  type ty_binder = {var : int, name : string, kind : kind}

  (* What a function takes. *)
  datatype param = TypeParam of ty_binder | ValueParam of binder

  (* A constant of the text, at the type it is used at, which the program declares
     with a view (`view`). *)
  datatype literal =
      Number of IntInf.int     (* a number, in the range of its type *)
    | Real of Word64.word      (* a floating-point number, by its 64 bits *)
    | Text of string           (* a string of bytes, which are UTF-8 where the type holds characters *)

  (* A branch of a match on terms of type `'exp`: a constructor, the binders of
     its fields and what is computed. A branch that cannot be taken is
     `Unreachable`. *)
  type 'exp branch = {con : string, binders : binder list, body : 'exp}

  (* A function of a `Fix` or a `Cofix`: the variable that it is, what it takes and
     what it gives. The type of the variable is that of the function
     (`BoxTypes.functionType`). *)
  type 'exp function = {var : int, name : string, params : param list, result : ty, body : 'exp}

  (* A term. *)
  datatype exp =
      Var of int
    | Const of string                  (* a constant that the program declares *)
    | Literal of literal * ty
    | Box                              (* what is left of a proof or of a type *)
    | Fn of {params : param list, result : ty, body : exp}
    | App of exp * arg list            (* a function given types and values, all it takes or not *)
    | Let of {binder : binder, value : exp, body : exp}
      (* a constructor with the parameters of its type and every field *)
    | Con of {con : string, types : ty list, fields : exp list}
      (* a branch for each constructor of the subject's type, in the order they are
         declared, or for some of them and `default` for the others *)
    | Match of {subject : exp, result : ty, branches : exp branch list, default : exp option}
      (* a field of a type of one constructor, the first being 0 *)
    | Field of {con : string, index : int, subject : exp}
      (* functions that name each other, for the body; each takes a value *)
    | Fix of {functions : exp function list, body : exp}
      (* the same, or values, of coinductive types, computed when they are asked for *)
    | Cofix of {functions : exp function list, body : exp}
      (* an array, and what it gives outside its bounds if it keeps that *)
    | Array of {ty : ty, elements : exp list, default : exp option}
    | Delay of exp                     (* a value of `TLazy`, not computed yet *)
    | Force of exp                     (* the value that a `TLazy` holds *)
      (* `deep` where the two types agree but for an `any` inside *)
    | Cast of {from : ty, to : ty, deep : bool, subject : exp}
    | Unreachable of ty                (* what no run comes to *)

  (* What an application gives. *)
  and arg = TypeArg of ty | ValueArg of exp

  (* ---- Declarations ---- *)

  (* What an argument of the original was. The mask of a constant or of a
     constructor says it of each argument in order, so that whoever calls the
     original knows what to leave out. *)
  datatype slot =
      Value                    (* it is still there *)
    | Type                     (* it is a type, and is still there as one *)
    | Erased                   (* a proof, a type that nothing says, or an index: it is gone *)

  (* How the values of a type are held, where not as cells of its constructors.
     The constructors stay, and a match on them means arithmetic. *)
  datatype view =
      Natural                  (* `zero` and `succ n`: a number from 0 *)
    | Integer                  (* `ofNat n` and `negSucc n`: n, and -(n + 1) *)
    | Positive                 (* `xI p`, `xO p` and `xH`: 2p + 1, 2p and 1 *)
    | BinaryNatural            (* `N0` and `Npos p` *)
    | BinaryInteger            (* `Z0`, `Zpos p` and `Zneg p` *)
    | Truth of int             (* two constructors without fields; the one of this number is true *)
    | Fixed of {bits : int, signed : bool}    (* an abstract type: a number of so many bits, which wraps *)
    | Float                    (* an abstract type: a floating-point number of 64 bits *)
    | String                   (* an abstract type: a string *)
    | Vector                   (* an abstract type of one parameter: an array of it *)

  (* A constructor: the types of its fields, in which the type's parameters are
     `TBound`, the last of them 0; the mask is of all its arguments, the
     parameters with them. *)
  type constructor = {name : string, mask : slot list, fields : ty list}

  (* A declaration. A name is declared once among the types, once among the
     constants and once among the constructors; every declaration is in the scope
     of all. *)
  datatype decl =
      (* an inductive type, or a coinductive one, whose values may be computed late;
         the mask is of the arguments that the type takes *)
      Data of
        {name : string, params : kind list, mask : slot list, coinductive : bool, view : view option,
         constructors : constructor list}
      (* another name of a type; the parameters are `TBound` in it *)
    | Alias of {name : string, params : kind list, body : ty}
      (* a type of which nothing is known here but how its values are held *)
    | Abstract of {name : string, params : kind list, mask : slot list, view : view option}
    | Define of {name : string, mask : slot list, ty : ty, body : exp}
      (* a constant that is made elsewhere, under the name `symbol` *)
    | Extern of {name : string, mask : slot list, ty : ty, symbol : string}
      (* a constant that nothing makes: a program that comes to it stops *)
    | Axiom of {name : string, mask : slot list, ty : ty}

  (* A program, and the term that it runs, if any. *)
  type program = {decls : decl list, main : exp option}

  (* ---- Making and taking apart ---- *)

  (* `arrows (ts, t)` is the type of a function of `ts` to `t`. *)
  val arrows : ty list * ty -> ty
  (* `apply (t, ts)` is `t` applied to `ts`, from left to right. *)
  val apply : ty * ty list -> ty
  (* `spine t` is the head of `t` and what it is applied to. *)
  val spine : ty -> ty * ty list
  (* `call (e, es)` is `e` applied to the values `es`, and `e` where there are none. *)
  val call : exp * exp list -> exp
  (* `instance (e, ts)` is `e` applied to the types `ts`, and `e` where there are
     none. *)
  val instance : exp * ty list -> exp
  (* `declName d` is the name that `d` declares. *)
  val declName : decl -> string
  (* `realOfBits w` is the floating-point number of a `Real w`. *)
  val realOfBits : Word64.word -> real
  (* `bitsOfReal r` is the 64 bits of `r`.

     Example: `bitsOfReal 1.0 = 0wx3FF0000000000000` *)
  val bitsOfReal : real -> Word64.word

  (* ---- Walking ---- *)

  (* `subterms e` is the terms directly in `e`, in the order they are computed or
     written. *)
  val subterms : exp -> exp list
  (* `mapSubterms f e` is `e` with `f` applied to each term directly in it. *)
  val mapSubterms : (exp -> exp) -> exp -> exp
  (* `fold f b e` folds `f` over `e` and every term inside it, a term before those
     in it. *)
  val fold : (exp * 'b -> 'b) -> 'b -> exp -> 'b
  (* `size e` is the number of terms in `e`, itself among them. *)
  val size : exp -> int
  (* `casts e` counts the casts in `e`, those that are not at depth and those that
     are.

     A chain of two casts through `any` counts as two. *)
  val casts : exp -> {plain : int, deep : int}
end
