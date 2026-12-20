(* Syntax objects with lazy scope propagation and source spans
   (docs/plans/language/scheme.md, D5 and M5).

   Wraps `ScmDatum` / `ScmDatum.spanned` nodes with `ScmScopes.t` scope sets
   and `ScmSource.span` locations, supporting `syntax->datum`, `datum->syntax`
   (including cyclic `#n=`/`#n#` datum graphs), `identifier?`,
   `bound-identifier=?`, `free-identifier=?`, `addScope`, `flipScope`, and
   `useSiteScope`.

   Area: Compiler and languages *)
signature SCM_SYNTAX_OBJ =
sig
  (* ---- Types and exceptions ---- *)

  (* Raised when an invalid syntax object operation (such as `datum->syntax`
     with a non-identifier template) is attempted. *)
  exception SyntaxError of ScmSource.span * string

  (* Hygiene-annotated Scheme syntax object preserving source spans and
     cyclic datum graph labels. *)
  type stx

  (* ---- Conversions and constructors ---- *)

  (* `fromDatum d` wraps an unspanned `ScmDatum.datum` with empty scopes and `ScmSource.noSpan`. *)
  val fromDatum : ScmDatum.datum -> stx

  (* `fromSpanned sp` wraps a spanned datum from `ScmReader` with empty scopes, preserving spans. *)
  val fromSpanned : ScmDatum.spanned -> stx

  (* `syntaxToDatum s` strips all scope sets and source spans from `s`. *)
  val syntaxToDatum : stx -> ScmDatum.datum

  (* `datumToSyntax (tmpl, d)` wraps datum `d` with the scopes and source span
     of identifier `tmpl`, preserving cyclic datum structure.

     Raises: `SyntaxError` if `tmpl` is not an identifier. *)
  val datumToSyntax : stx * ScmDatum.datum -> stx

  (* `datumToSyntaxWithSpan (tmpl, d, sp)` wraps `d` with `tmpl`'s scopes and span `sp`.

     Raises: `SyntaxError` if `tmpl` is not an identifier. *)
  val datumToSyntaxWithSpan : stx * ScmDatum.datum * ScmSource.span -> stx

  (* `makeIdent (name, scopes, sp)` creates an identifier syntax object directly. *)
  val makeIdent : string * ScmScopes.t * ScmSource.span -> stx

  (* `makePair (a, d, sp)` constructs a pair syntax object from `a` and `d`. *)
  val makePair : stx * stx * ScmSource.span -> stx

  (* `makeList (elems, sp)` constructs a proper list syntax object from `elems`. *)
  val makeList : stx list * ScmSource.span -> stx

  (* `makeImproperList (elems, tail, sp)` constructs a dotted list syntax object. *)
  val makeImproperList : stx list * stx * ScmSource.span -> stx

  (* `makeVector (elems, sp)` constructs a vector syntax object from `elems`. *)
  val makeVector : stx vector * ScmSource.span -> stx

  (* ---- Predicates and identifier operations ---- *)

  (* `isIdentifier s` returns `true` iff `s` represents a Scheme identifier. *)
  val isIdentifier : stx -> bool

  (* `identName s` returns `SOME sym` if `s` is an identifier, or `NONE` otherwise. *)
  val identName : stx -> string option

  (* `identScopes s` returns `SOME scopes` if `s` is an identifier, or `NONE` otherwise. *)
  val identScopes : stx -> ScmScopes.t option

  (* `boundIdentifierEq (a, b)` returns `true` iff `a` and `b` are identifiers
     with the same symbol name and identical scope sets (`bound-identifier=?`). *)
  val boundIdentifierEq : stx * stx -> bool

  (* `freeIdentifierEq resolve (a, b)` checks free-identifier equivalence.

     Returns `true` iff `a` and `b` are identifiers that `resolve` maps to the
     same binding key (or both are unbound with the same symbol name). *)
  val freeIdentifierEq : (stx -> int option) -> stx * stx -> bool

  (* ---- Scope operations and spans ---- *)

  (* `addScope (s, sc)` adds scope `sc` to syntax object `s`. *)
  val addScope : stx * ScmScopes.scope -> stx

  (* `addScopes (s, scs)` adds all scopes in `scs` to syntax object `s`. *)
  val addScopes : stx * ScmScopes.t -> stx

  (* `flipScope (s, sc)` flips scope `sc` (symmetric difference) on syntax object `s`. *)
  val flipScope : stx * ScmScopes.scope -> stx

  (* `removeScopes (s, scs)` removes all scopes in `scs` from syntax object `s`. *)
  val removeScopes : stx * ScmScopes.t -> stx

  (* `useSiteScope (s, sc)` attaches use-site scope `sc` to syntax object `s`. *)
  val useSiteScope : stx * ScmScopes.scope -> stx

  (* `syntaxSourceSpan s` returns the source span attached to `s`. *)
  val syntaxSourceSpan : stx -> ScmSource.span

  (* `withSpan (s, sp)` returns `s` with its top-level source span replaced by `sp`. *)
  val withSpan : stx * ScmSource.span -> stx

  (* ---- Destructuring and formatting ---- *)

  (* `isNull s` returns `true` iff `s` represents the empty list `()`. *)
  val isNull : stx -> bool

  (* `syntaxPair s` unpacks one pair layer (pushing any pending scopes), or returns `NONE`. *)
  val syntaxPair : stx -> (stx * stx) option

  (* `syntaxList s` unpacks a proper list of syntax objects, or returns `NONE`. *)
  val syntaxList : stx -> stx list option

  (* `syntaxImproperList s` unpacks `(prefix, tail)` where `tail` is not a pair. *)
  val syntaxImproperList : stx -> stx list * stx

  (* `syntaxVector s` unpacks a vector of syntax objects (pushing pending scopes), or returns `NONE`. *)
  val syntaxVector : stx -> stx vector option

  (* `formatStx s` formats `s` as a readable Scheme datum string. *)
  val formatStx : stx -> string
end
