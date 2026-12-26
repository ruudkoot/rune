(* The check of a Box program: every node has a type, worked out from its parts,
   and stands where that type is wanted. Nothing is guessed and nothing is let
   through that is not marked, so the only things a program is believed about are
   its casts, its externs and its axioms.

   A breach names its rule, the declaration, and in it the variable whose value
   was being checked:
   `[app] in List.map, at f.3: a function of Nat is given a value of the type Bool`.

   Area: Compiler and languages *)
signature BOX_LINT =
sig
  (* What is wrong with a declaration, which is `main` for the program's own
     term. *)
  type breach = {decl : string, rule : string, message : string}

  (* A program that is wrong, with the text of its first breach. *)
  exception Error of string

  (* `rules` is the name of each rule and what it holds:

     - `decl`, a name declared once among the types, once among the constants and
       once among the constructors;
     - `alias`, no alias that stands for itself;
     - `view`, a view of a type that has the shape it is for;
     - `mask`, a mask that has a slot for each type and each value of what it is
       of;
     - `unique`, a variable with a number from 0, bound once in its declaration;
     - `scope`, a variable used where it is bound;
     - `tyscope`, a type variable used where it is bound;
     - `tycon`, a type that is declared;
     - `kind`, a type of the kind that its place wants;
     - `const`, a constant that is declared;
     - `define`, a constant of the type that it is declared with;
     - `fn`, a function that takes something and gives its result's type;
     - `app`, a function given what its type takes;
     - `let`, a value of its binder's type;
     - `con`, a constructor with the parameters and the fields that it takes;
     - `match`, a branch for each constructor, in order, of the match's type, with
       binders of the fields' types;
     - `field`, a field of a type of one constructor;
     - `fix`, functions that each take a value;
     - `cofix`, functions or values of coinductive types;
     - `literal`, a literal of a type with a view that holds it, in its range;
     - `array`, elements of an array type's parameter;
     - `force`, a force of a lazy value;
     - `cast`, a cast from or to `any`, of a term of the type it says;
     - `depth`, a cast that is marked so between types that agree but for `any`. *)
  val rules : (string * string) list

  (* `breaches p` is the first breach of each declaration of `p` that has one, in
     order. Where a type is wrong, the terms are not looked at. *)
  val breaches : Box.program -> breach list
  (* `check p` is `()` where `p` has no breach.

     Raises: `Error` where it has one. *)
  val check : Box.program -> unit
  (* `describe b` is the text of `b`. *)
  val describe : breach -> string
end
