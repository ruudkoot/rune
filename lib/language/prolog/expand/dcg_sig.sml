(* ISO/IEC TS 13211-3:2025 Definite Clause Grammar (DCG) expander.

   Expands grammar rules `Head --> Body` and semicontext rules
   `Head, Pushback --> Body` into ordinary Prolog clauses with tail-call-
   preserving difference-list threading and exact ISO cut semantics.

   Area: Compiler and languages *)
signature PL_DCG =
sig
  (* Raised when a DCG rule violates ISO/IEC TS 13211-3:2025 constraints. *)
  exception DcgError of {span : PlSource.span, kind : string, message : string}

  (* Expanded predicate indicator `(Name / (NonTermArity + 2))` of a DCG head. *)
  type head_indicator = {
    module : string option,
    name : string,
    arity : int
  }

  (* `isDcgRule term` is `true` when `term` is a `-->/2` grammar rule. *)
  val isDcgRule : PlAst.term -> bool

  (* `headIndicator term` extracts the expanded predicate indicator of `term`.

     Returns `NONE` when `term` is not a `-->/2` rule, or `SOME ind` with
     `arity` equal to the nonterminal arity plus `2`.

     Raises: `DcgError` if `term` is a `-->/2` rule with a malformed head or
     pushback list. *)
  val headIndicator : PlAst.term -> head_indicator option

  (* `expandRule term` expands a single DCG rule into an ordinary Prolog clause.

     Preserves tail calls when the final body goal is a nonterminal and threads
     difference lists cleanly across cuts, disjunctions, conditionals,
     negations, pushback lists, and module-qualified nonterminals.

     Raises: `DcgError` if `term` is not a well-formed DCG grammar rule. *)
  val expandRule : PlAst.term -> PlAst.term

  (* `expandBody (body, sIn, sOut)` expands DCG body `body` between `sIn` and
     `sOut` into an ordinary Prolog goal.

     Raises: `DcgError` if `body` contains a non-callable term or an improper
     terminal list. *)
  val expandBody : PlAst.term * PlAst.term * PlAst.term -> PlAst.term

  (* `expandItem item` expands `item` when it is a DCG rule clause.

     Leaves directives and ordinary clauses unchanged.

     Raises: `DcgError` if `item` is a malformed DCG rule. *)
  val expandItem : PlAst.program_item -> PlAst.program_item

  (* `expandItems items` expands every DCG rule in `items` in file order.

     Leaves directives and ordinary clauses unchanged.

     Raises: `DcgError` on the first malformed DCG rule encountered. *)
  val expandItems : PlAst.program_item list -> PlAst.program_item list

  (* `formatError {span, kind, message}` formats a DCG error diagnostic line. *)
  val formatError : {span : PlSource.span, kind : string, message : string} -> string
end
