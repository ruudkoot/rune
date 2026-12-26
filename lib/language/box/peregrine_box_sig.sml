(* Programs of Peregrine (`PeregrineAst`) as programs of Box, and back.

   **What is read.** Every declaration becomes one of Box, under its name with its
   module before it, as `Corelib.Init.Datatypes.nat`; a constructor has the
   module of its type, unless its name has it already, and the type's name as
   well where another one has the name. What a match on a proposition binds
   is `Box`, as in lambda-box. A constant without a body is an axiom.

   Peregrine has no types on its terms, so they are recovered, with a cast where
   that fails; the program that comes out is one that BoxLint accepts, whatever
   comes in. In a file of the typed kind the types of constants and of fields are
   those it says, with `any` for what is not a type of values applied to all it
   takes and for a type that the file does not declare, and only the variables of the terms get theirs from their use. In one of
   the untyped kind everything does: a place has a type where all that comes to it
   is of that type, and `any` where two things of different types do. So a list
   that holds numbers alone is one of numbers, and `any` is in every list of a
   program that has two sorts of them. The declarations of such a file have no
   type parameters.

   What a file says of types is believed. Where it is wrong, a cast stops when the
   program runs, or a match does.

   **What is written** has no types on its terms and no casts, and a number is made of
   its constructors. The rest is what can be said there: a type of rank n, a lazy
   type, and a type of another kind than that of values are `TAny`; an abstract type
   is an alias of nothing; constants that name each other are fixpoints, each with
   a copy of the others.

   Area: Compiler and languages *)
signature PEREGRINE_BOX =
sig
  (* A program that cannot be read or written, with the declaration and the reason. *)
  exception Error of string

  (* `read p` is `p` in Box. A constant comes after those it names, but for those that
     name each other; the types may have any order.

     Raises: `Error` where a name is not declared or is twice, a match or a
     constructor does not fit its type, a fixpoint has something else than functions,
     a term has a hole, or a type or a constructor has more than 10000 arguments. *)
  val read : PeregrineAst.program -> Box.program

  (* The two kinds of files. *)
  datatype kind = Untyped | Typed

  (* `write kind p` is `p`, a program that BoxLint accepts, as one of Peregrine.

     Raises: `Error` where it has something that Peregrine has not: a `Cofix`, a constant
     that is no function and needs itself, a number that is no integer of 63
     bits, or one of more than 10000 constructors. *)
  val write : kind -> Box.program -> PeregrineAst.program
end
