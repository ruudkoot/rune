(* The `.ast` files of Peregrine, a compiler for the erased programs of Rocq,
   Lean and Agda (https://peregrine-project.github.io): a program of the untyped
   or of the typed erased language as an S-expression.

   A file is read as what it says, with the names, the numbers and the order that
   it has, and is written back to the byte. What such a program is in Box, and
   what it means, is `PeregrineBox`'s. The constructors here are those of the
   format without their `t`, and the format is that of Peregrine at 2aff8695b9
   (`doc/format.md` there).

   Area: Compiler and languages *)
signature PEREGRINE_AST =
sig
  (* ---- Names ---- *)

  (* A module: that of a file, with its directories, the innermost first; a
     parameter of a functor; or one inside another. *)
  datatype modpath =
      File of string list
    | Bound of string list * string * int
    | Dot of modpath * string

  (* The name of a constant, or of a block of inductive types. *)
  type kername = modpath * string

  (* A type of a block of inductive types, the first being 0. *)
  type inductive = {block : kername, index : int}

  (* The name of a variable, for people. *)
  type name = string option

  (* ---- Terms ---- *)

  (* A function of a fixpoint: its name, its body, and the number of the argument
     that it recurs on. *)
  type 'term function = {name : name, body : 'term, principal : int}

  (* A term. A variable is a de Bruijn index. A branch of a match binds the
     fields of its constructor, the last of them first and without the type's
     parameters, of which `params` is the number. *)
  datatype term =
      Box
    | Rel of int
    | Named of string
    | Evar of int * term list
    | Lambda of name * term
    | LetIn of name * term * term
    | App of term * term
    | Const of kername
    | Construct of inductive * int * term list
    | Case of {inductive : inductive, params : int, subject : term, branches : (name list * term) list}
    | Proj of {inductive : inductive, params : int, field : int, subject : term}
    | Fix of term function list * int
    | CoFix of term function list * int
      (* an integer of 63 bits, by its value as a signed one *)
    | Int of IntInf.int
      (* a floating-point number, by its 64 bits *)
    | Float of Word64.word
    | String of string
    | Array of {default : term, elements : term list}
    | Lazy of term
    | Force of term

  (* A type of the typed kind. A variable is the number of a type parameter of the
     declaration, the first being 0. *)
  datatype box_type =
      TBox
    | TAny
    | TArr of box_type * box_type
    | TApp of box_type * box_type
    | TVar of int
    | TInd of inductive
    | TConst of kername

  (* ---- Declarations ---- *)

  (* Whether a block is inductive, coinductive or neither. *)
  datatype recursivity = Finite | CoFinite | BiFinite

  (* What a type may be eliminated into. *)
  datatype elimination = IntoSProp | IntoPropSProp | IntoSetPropSProp | IntoAny

  (* A block of inductive types with their number of parameters. *)
  type 'body block = {finite : recursivity, params : int, bodies : 'body list}

  (* An inductive type of an untyped file: its constructors with the number of
     their fields, and the names of its projections. *)
  type body =
    {name : string, propositional : bool, elimination : elimination,
     constructors : (string * int) list, projections : string list}

  (* A type parameter: whether it is of a proposition, whether it is a type or
     gives one, and whether it is a type. *)
  type type_var = {name : name, logical : bool, arity : bool, sort : bool}

  (* An inductive type of a typed file: its constructors have the types of their
     fields and the number of the arguments they had. *)
  type typed_body =
    {name : string, propositional : bool, elimination : elimination, params : type_var list,
     constructors : {name : string, fields : (name * box_type) list, arity : int} list,
     projections : (string * box_type) list}

  (* A declaration of an untyped file. A constant without a body is an axiom. *)
  datatype decl = Constant of term option | Inductive of body block

  (* A declaration of a typed file. *)
  datatype typed_decl =
      TypedConstant of {params : name list, ty : box_type, body : term option}
    | TypedInductive of typed_body block
      (* the name of a type, with what it stands for where that has a type here *)
    | Alias of (type_var list * box_type) option

  (* A program: its declarations, each before those that it names, and the term that
     it runs. `deps` is whether what the declaration names was erased with it. *)
  datatype program =
      Untyped of (kername * decl) list * term option
    | Typed of {name : kername, deps : bool, decl : typed_decl} list * term option

  (* ---- The text ---- *)

  (* A text that is not such a file: the line and the column, and what was
     expected there. *)
  exception Error of string

  (* `recognise start` is whether a file that starts so is an `.ast`: its first
     word, after a bracket, is `Untyped` or `Typed`.

     Example: `recognise "(Untyped () None)" andalso not (recognise "(Other)")` *)
  val recognise : string -> bool

  (* `parse s` is the program that `s` holds. In a string, `\ddd` is the byte of that
     decimal number, as Peregrine writes those that are not printable.

     Raises: `Error` where `s` is not such a file.

     Example: `parse "(Untyped () (Some tBox))" = Untyped ([], SOME Box)` *)
  val parse : string -> program

  (* `print p` is `p` as Peregrine writes it, on one line without a newline at its
     end.

     Example: `print (Untyped ([], SOME (Lambda (NONE, Rel 0)))) = "(Untyped () (Some (tLambda nAnon (tRel 0))))"` *)
  val print : program -> string
end
