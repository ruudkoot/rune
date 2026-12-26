(* The declarations of Lean, as a file gives them.

   They hold what the file says and no more. Much of it follows from the rest
   and is there for the convenience of others: the recursors of an inductive
   type, its flags, its counts. A kernel derives those and compares.

   Terms are those of the store that the file was read into, names and levels
   those of its tables.

   Area: Compiler and languages *)
signature LEAN_DECL =
sig
  (* What every constant has: its name, the names of its universe parameters
     and its type. *)
  type constant = {name : Names.name, params : Names.name list, ty : TermStore.term}

  (* When conversion unfolds a definition: only when it must, always first, or
     by its height, a 32-bit number, the higher one first. *)
  datatype hint =
      Irreducible
    | Abbreviation
    | Height of Word32.word

  (* Whether a definition is one that proofs may use. *)
  datatype safety =
      Safe
    | Unsafe
    | Partial

  (* Which of the four constants of quotients. *)
  datatype quotient =
      QuotType
    | QuotMk
    | QuotLift
    | QuotInd

  (* What a file says of an inductive type that follows from its constructors:
     in format 3.1.0 whether it occurs under a function's type in one of them,
     from 3.2.0 on the five questions that the kernel of Lean 4.38 asks. *)
  datatype flags =
      Reflexive of bool
    | Features of {impredicative : bool, k : bool, projections : bool, eta : bool, largeElim : bool}

  (* A type of an inductive block. `all` is the types of the block, `nested` how
     many types were made for its nested occurrences. *)
  type inductive =
    {constant : constant, parameters : int, indices : int, all : Names.name list,
     constructors : Names.name list, nested : int, recursive : bool, unsafe : bool, flags : flags}

  (* A constructor of the type `induct`, the `index`-th of it from 0. *)
  type constructor =
    {constant : constant, induct : Names.name, index : int, parameters : int, fields : int,
     unsafe : bool}

  (* What a recursor gives for a constructor. *)
  type rule = {constructor : Names.name, fields : int, value : TermStore.term}

  (* A recursor. `k` is whether it reduces on a proof that is no constructor. *)
  type recursor =
    {constant : constant, all : Names.name list, parameters : int, indices : int, motives : int,
     minors : int, rules : rule list, k : bool, unsafe : bool}

  (* A declaration. `all` is the names that were declared together with it. A
     block has one type at least. *)
  datatype decl =
      Axiom of {constant : constant, unsafe : bool}
    | Definition of
        {constant : constant, value : TermStore.term, hint : hint, safety : safety,
         all : Names.name list}
    | Theorem of {constant : constant, value : TermStore.term, all : Names.name list}
    | Opaque of
        {constant : constant, value : TermStore.term, unsafe : bool, all : Names.name list}
    | Quotient of {constant : constant, quotient : quotient}
    | Inductive of
        {types : inductive list, constructors : constructor list, recursors : recursor list}

  (* `constant d` is the constant that `d` declares, of a block its first type. *)
  val constant : decl -> constant
end
