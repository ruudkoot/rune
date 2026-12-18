(* Many-sorted first-order signatures with algebraic theory properties and
   general mixfix operator syntax declarations.

   Area: Logic and solvers *)
signature SIGNATURE =
sig
  (* Unified domain, sort-check, parse, ambiguity, proof-check, and DoS-guard exception. *)
  exception LogicError of string

  (* Opaque sort identifier within a many-sorted first-order signature. *)
  eqtype sort_id

  (* Opaque function or predicate symbol identifier within a signature. *)
  eqtype symbol_id

  (* Algebraic equational properties attached to a binary symbol for E-unification and rewriting. *)
  datatype theory_prop =
      Commutative              (* Binary symbol satisfies `f(x, y) = f(y, x)`. *)
    | Associative              (* Binary symbol satisfies `f(f(x, y), z) = f(x, f(y, z))`. *)
    | Identity of symbol_id    (* Nullary constant `e` satisfying `f(e, x) = x` and `f(x, e) = x`. *)
    | Idempotent               (* Binary symbol satisfies `f(x, x) = x`. *)

  (* Associativity discipline for infix mixfix operators at equal precedence. *)
  datatype assoc =
      AssocLeft  (* Left-associative: `a + b + c` parses as `(a + b) + c`. *)
    | AssocRight (* Right-associative: `a -> b -> c` parses as `a -> (b -> c)`. *)
    | AssocNone  (* Non-associative: chained `a = b = c` requires explicit parentheses. *)

  (* One token or argument slot in a general mixfix pattern (e.g. `if _ then _ else _`). *)
  datatype mixfix_part =
      Hole                (* Argument position written `_` in the mixfix notation. *)
    | Token of string     (* Fixed operator keyword or punctuation token (primary ASCII). *)

  (* Concrete syntax specification for a symbol (mixfix pattern, precedence, associativity, aliases). *)
  type syntax_spec = {
    parts : mixfix_part list,
    precedence : int,
    assoc : assoc,
    unicodeTokens : string list option
  }

  (* Immutable declaration metadata for one first-order symbol. *)
  type symbol_info = {
    id : symbol_id,
    name : string,
    argSorts : sort_id list,
    resultSort : sort_id,
    props : theory_prop list,
    syntax : syntax_spec option
  }

  (* Immutable many-sorted first-order signature. *)
  type t

  (* Maximum distinct sorts allowed in one signature (`4096`). *)
  val maxSorts : int

  (* Maximum distinct symbols allowed in one signature (`16384`). *)
  val maxSymbols : int

  (* The empty many-sorted signature containing no sorts or symbols. *)
  val empty : t

  (* `addSort (s, name)` adds a new sort `name` to `s` and returns `(s', id)`.

     Raises: `LogicError` if `name` is empty, already declared, or exceeds `maxSorts`.

     Example: `let val (s, id) = addSort (empty, "i") in sortName (s, id) = "i" end` *)
  val addSort : t * string -> t * sort_id

  (* `findSort (s, name)` returns `SOME id` if sort `name` is declared in `s`. *)
  val findSort : t * string -> sort_id option

  (* `requireSort (s, name)` returns the `sort_id` for `name` or raises `LogicError`. *)
  val requireSort : t * string -> sort_id

  (* `sortName (s, id)` returns the declared name of `id`.

     Raises: `LogicError` if `id` does not belong to `s`. *)
  val sortName : t * sort_id -> string

  (* `sorts s` returns all declared sort identifiers in deterministic declaration order. *)
  val sorts : t -> sort_id list

  (* `compareSort (a, b)` defines a deterministic total order on `sort_id`. *)
  val compareSort : sort_id * sort_id -> order

  (* `addSymbol (s, spec)` declares a typed symbol with optional theory properties and mixfix syntax.

     Raises: `LogicError` on duplicate name, unknown sort, arity/property mismatch, or invalid mixfix. *)
  val addSymbol : t * {
    name : string,
    argSorts : sort_id list,
    resultSort : sort_id,
    props : theory_prop list,
    syntax : syntax_spec option
  } -> t * symbol_id

  (* `setSyntax (s, id, syn)` attaches or replaces the mixfix syntax specification of `id`.

     Raises: `LogicError` if the hole count of `syn` does not match the arity of `id`. *)
  val setSyntax : t * symbol_id * syntax_spec -> t

  (* `findSymbol (s, name)` returns `SOME id` if symbol `name` is declared in `s`. *)
  val findSymbol : t * string -> symbol_id option

  (* `requireSymbol (s, name)` returns the `symbol_id` for `name` or raises `LogicError`. *)
  val requireSymbol : t * string -> symbol_id

  (* `symbolInfo (s, id)` returns the full declaration record of `id`.

     Raises: `LogicError` if `id` does not belong to `s`. *)
  val symbolInfo : t * symbol_id -> symbol_info

  (* `symbols s` returns all declared symbol identifiers in deterministic declaration order. *)
  val symbols : t -> symbol_id list

  (* `arity (s, id)` returns the number of arguments of `id`. *)
  val arity : t * symbol_id -> int

  (* `isCommutative (s, id)` reports whether `id` carries `Commutative`. *)
  val isCommutative : t * symbol_id -> bool

  (* `isAssociative (s, id)` reports whether `id` carries `Associative`. *)
  val isAssociative : t * symbol_id -> bool

  (* `isAc (s, id)` reports whether `id` carries both `Associative` and `Commutative`. *)
  val isAc : t * symbol_id -> bool

  (* `identityOf (s, id)` returns `SOME e` if `id` carries `Identity e`. *)
  val identityOf : t * symbol_id -> symbol_id option

  (* `isIdempotent (s, id)` reports whether `id` carries `Idempotent`. *)
  val isIdempotent : t * symbol_id -> bool

  (* `compareSymbol (a, b)` defines a deterministic total order on `symbol_id`. *)
  val compareSymbol : symbol_id * symbol_id -> order

  (* `infixSpec (tok, prec, assoc)` builds a binary infix mixfix spec `_ tok _`.

     Example: `length (#parts (infixSpec ("+", 50, AssocLeft))) = 3` *)
  val infixSpec : string * int * assoc -> syntax_spec

  (* `prefixSpec (tok, prec)` builds a unary prefix mixfix spec `tok _`. *)
  val prefixSpec : string * int -> syntax_spec

  (* `postfixSpec (tok, prec)` builds a unary postfix mixfix spec `_ tok`. *)
  val postfixSpec : string * int -> syntax_spec

  (* `outfixSpec (openTok, closeTok)` builds a unary closed outfix spec `openTok _ closeTok`. *)
  val outfixSpec : string * string -> syntax_spec

  (* `withUnicode (spec, toks)` attaches Unicode token aliases matching each `Token` in `spec`.

     Raises: `LogicError` if `length toks` does not match the number of `Token` parts in `spec`. *)
  val withUnicode : syntax_spec * string list -> syntax_spec

  (* `fingerprint s` returns a deterministic SHA-256 hex digest of signature `s`. *)
  val fingerprint : t -> string
end
