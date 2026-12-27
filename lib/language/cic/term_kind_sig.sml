(* The kinds of node a term of Lean's or of Rocq's is made of.

   The kinds are what every store of terms (`TERM_STORE`) answers with, so
   that two stores can be compared. They are syntax and no more: a kind says
   which parts a node has, and nothing of what the theory makes of it.

   Lean's export has `Var`, `Sort`, `Const`, `App`, `Lam`, `Pi`, `Let`,
   `Proj`, `Nat`, `Str` and `Bytes`. A `.vo` of Rocq has the others too, but
   for `Nat` and `Bytes`.

   Area: Compiler and languages *)
signature TERM_KIND =
sig
  (* The kinds.

     * `Var`: a variable bound in the term, by its distance (de Bruijn). The
       innermost binder is 0, as in Lean; Rocq's files count from 1.
     * `Named`: a variable by its name, a section's in Rocq.
     * `Sort`: a universe.
     * `Const`, `Ind`, `Con`: a constant, an inductive type and a constructor,
       each at an instance of its universe parameters. In Lean all are `Const`.
     * `App`: a function and one argument.
     * `Apps`: a function and two arguments or more, as Rocq keeps them.
     * `Lam`, `Pi`: a function and a function's type.
     * `Let`: a definition inside a term.
     * `Proj`: a field of a structure.
     * `Cast`: a term with the type it was given and how that was checked.
     * `Case`: a match.
     * `Fix`, `CoFix`: one function of a block of recursive or corecursive ones.
     * `Array`: a primitive array.
     * `Nat`, `Int`, `Float`, `Str`, `Bytes`: a natural number, a 63-bit
       integer, a double, a string and a byte array, written out. *)
  datatype kind =
      Var | Named | Sort | Const | Ind | Con | App | Apps | Lam | Pi | Let | Proj
    | Cast | Case | Fix | CoFix | Array | Nat | Int | Float | Str | Bytes

  (* Every kind once, in the order of the declaration.

     Example: `List.length all = 22` *)
  val all : kind list

  (* `toString k` is the kind's name in lower case.

     Example: `toString CoFix = "cofix"` *)
  val toString : kind -> string
end
