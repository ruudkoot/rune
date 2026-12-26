(* The types of declarations.

   Implements: LEAN_DECL *)
structure LeanDecl : LEAN_DECL =
struct
  type constant = {name : Names.name, params : Names.name list, ty : TermStore.term}

  datatype hint = Irreducible | Abbreviation | Height of Word32.word

  datatype safety = Safe | Unsafe | Partial

  datatype quotient = QuotType | QuotMk | QuotLift | QuotInd

  datatype flags =
      Reflexive of bool
    | Features of {impredicative : bool, k : bool, projections : bool, eta : bool, largeElim : bool}

  type inductive =
    {constant : constant, parameters : int, indices : int, all : Names.name list,
     constructors : Names.name list, nested : int, recursive : bool, unsafe : bool, flags : flags}

  type constructor =
    {constant : constant, induct : Names.name, index : int, parameters : int, fields : int,
     unsafe : bool}

  type rule = {constructor : Names.name, fields : int, value : TermStore.term}

  type recursor =
    {constant : constant, all : Names.name list, parameters : int, indices : int, motives : int,
     minors : int, rules : rule list, k : bool, unsafe : bool}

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

  fun constant d =
    case d of
      Axiom {constant, ...} => constant
    | Definition {constant, ...} => constant
    | Theorem {constant, ...} => constant
    | Opaque {constant, ...} => constant
    | Quotient {constant, ...} => constant
    | Inductive {types = {constant, ...} :: _, ...} => constant
    | Inductive {types = [], ...} => raise Empty
end
