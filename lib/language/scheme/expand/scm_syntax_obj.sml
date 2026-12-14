(* Syntax objects with lazy scope propagation and source spans
   (docs/plans/language/scheme.md, D5 and M5).

   Wraps `ScmDatum` / `ScmDatum.spanned` nodes with `ScmScopes.t` scope sets
   and `ScmSource.span` locations, supporting `syntax->datum`, `datum->syntax`
   (including cyclic `#n=`/`#n#` datum graphs), `identifier?`,
   `bound-identifier=?`, `free-identifier=?`, `addScope`, `flipScope`, and
   `useSiteScope`.

   Area: Languages *)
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

(* Implements: SCM_SYNTAX_OBJ *)
structure ScmSyntaxObj :> SCM_SYNTAX_OBJ =
struct
  structure S = ScmSource
  structure Da = ScmDatum
  structure Sc = ScmScopes

  exception SyntaxError of S.span * string

  datatype scope_op =
      OpAdd of Sc.scope
    | OpFlip of Sc.scope
    | OpRemove of Sc.scope

  (* `ops` is stored newest-first `[newest, ..., oldest]`, so pushing onto
     children folds from right to left (oldest first, newest last). *)
  datatype stx =
      StxId of string * Sc.t * S.span
    | StxAtom of Da.datum * S.span
    | StxPair of stx * stx * scope_op list * S.span
    | StxVec of stx vector * scope_op list * S.span
    | StxLabelDef of int * stx * scope_op list * S.span
    | StxLabelRef of int * S.span

  fun applyOpToSet (OpAdd sc, ss) = Sc.add (ss, sc)
    | applyOpToSet (OpFlip sc, ss) = Sc.flip (ss, sc)
    | applyOpToSet (OpRemove sc, ss) = Sc.remove (ss, sc)

  fun applySingleOp (op1 : scope_op, s : stx) : stx =
    case s of
      StxId (nm, ss, sp) => StxId (nm, applyOpToSet (op1, ss), sp)
    | StxAtom _ => s
    | StxPair (a, d, ops, sp) => StxPair (a, d, op1 :: ops, sp)
    | StxVec (v, ops, sp) => StxVec (v, op1 :: ops, sp)
    | StxLabelDef (id, body, ops, sp) => StxLabelDef (id, body, op1 :: ops, sp)
    | StxLabelRef _ => s

  fun pushOps ([] : scope_op list, s : stx) : stx = s
    | pushOps (ops, s) =
        case s of
          StxId (nm, ss, sp) =>
            StxId (nm, List.foldr applyOpToSet ss ops, sp)
        | StxAtom _ => s
        | StxPair (a, d, childOps, sp) =>
            StxPair (a, d, ops @ childOps, sp)
        | StxVec (v, childOps, sp) =>
            StxVec (v, ops @ childOps, sp)
        | StxLabelDef (id, body, childOps, sp) =>
            StxLabelDef (id, body, ops @ childOps, sp)
        | StxLabelRef _ => s

  fun addScope (s : stx, sc : Sc.scope) : stx =
    applySingleOp (OpAdd sc, s)

  fun flipScope (s : stx, sc : Sc.scope) : stx =
    applySingleOp (OpFlip sc, s)

  fun addScopes (s : stx, scs : Sc.t) : stx =
    List.foldl (fn (sc, acc) => addScope (acc, sc)) s (Sc.toList scs)

  fun removeScopes (s : stx, scs : Sc.t) : stx =
    List.foldl (fn (sc, acc) => applySingleOp (OpRemove sc, acc)) s (Sc.toList scs)

  fun useSiteScope (s : stx, sc : Sc.scope) : stx =
    addScope (s, sc)

  fun fromDatumWith (scs : Sc.t, sp : S.span, d : Da.datum) : stx =
    case d of
      Da.DSym nm => StxId (nm, scs, sp)
    | Da.DPair (a, b) => StxPair (fromDatumWith (scs, sp, a), fromDatumWith (scs, sp, b), [], sp)
    | Da.DVec v => StxVec (Vector.map (fn e => fromDatumWith (scs, sp, e)) v, [], sp)
    | Da.DLabelDef (id, body) => StxLabelDef (id, fromDatumWith (scs, sp, body), [], sp)
    | Da.DLabelRef id => StxLabelRef (id, sp)
    | _ => StxAtom (d, sp)

  fun fromDatum (d : Da.datum) : stx =
    fromDatumWith (Sc.empty, S.noSpan, d)

  fun fromSpanned (Da.Spanned (node, sp)) : stx =
    case node of
      Da.SNull => StxAtom (Da.DNull, sp)
    | Da.SBool b => StxAtom (Da.DBool b, sp)
    | Da.SChar c => StxAtom (Da.DChar c, sp)
    | Da.SStr s => StxAtom (Da.DStr s, sp)
    | Da.SSym nm => StxId (nm, Sc.empty, sp)
    | Da.SNum n => StxAtom (Da.DNum n, sp)
    | Da.SBytevec bv => StxAtom (Da.DBytevec bv, sp)
    | Da.SPair (a, b) => StxPair (fromSpanned a, fromSpanned b, [], sp)
    | Da.SVec v => StxVec (Vector.map fromSpanned v, [], sp)
    | Da.SLabelDef (id, body) => StxLabelDef (id, fromSpanned body, [], sp)
    | Da.SLabelRef id => StxLabelRef (id, sp)

  fun syntaxToDatum (s : stx) : Da.datum =
    case s of
      StxId (nm, _, _) => Da.DSym nm
    | StxAtom (d, _) => d
    | StxPair (a, d, _, _) => Da.DPair (syntaxToDatum a, syntaxToDatum d)
    | StxVec (v, _, _) => Da.DVec (Vector.map syntaxToDatum v)
    | StxLabelDef (id, body, _, _) => Da.DLabelDef (id, syntaxToDatum body)
    | StxLabelRef (id, _) => Da.DLabelRef id

  fun makeIdent (nm : string, scs : Sc.t, sp : S.span) : stx =
    StxId (nm, scs, sp)

  fun makePair (a : stx, d : stx, sp : S.span) : stx =
    StxPair (a, d, [], sp)

  fun makeImproperList ([], tail : stx, _ : S.span) : stx = tail
    | makeImproperList (x :: xs, tail, sp) =
        StxPair (x, makeImproperList (xs, tail, sp), [], sp)

  fun makeList (elems : stx list, sp : S.span) : stx =
    makeImproperList (elems, StxAtom (Da.DNull, sp), sp)

  fun makeVector (elems : stx vector, sp : S.span) : stx =
    StxVec (elems, [], sp)

  fun syntaxSourceSpan (s : stx) : S.span =
    case s of
      StxId (_, _, sp) => sp
    | StxAtom (_, sp) => sp
    | StxPair (_, _, _, sp) => sp
    | StxVec (_, _, sp) => sp
    | StxLabelDef (_, _, _, sp) => sp
    | StxLabelRef (_, sp) => sp

  fun withSpan (s : stx, sp : S.span) : stx =
    case s of
      StxId (nm, scs, _) => StxId (nm, scs, sp)
    | StxAtom (d, _) => StxAtom (d, sp)
    | StxPair (a, d, ops, _) => StxPair (a, d, ops, sp)
    | StxVec (v, ops, _) => StxVec (v, ops, sp)
    | StxLabelDef (id, body, ops, _) => StxLabelDef (id, body, ops, sp)
    | StxLabelRef (id, _) => StxLabelRef (id, sp)

  fun isIdentifier (StxId _) = true
    | isIdentifier _ = false

  fun identName (StxId (nm, _, _)) = SOME nm
    | identName _ = NONE

  fun identScopes (StxId (_, scs, _)) = SOME scs
    | identScopes _ = NONE

  fun datumToSyntaxWithSpan (tmpl : stx, d : Da.datum, sp : S.span) : stx =
    case tmpl of
      StxId (_, scs, _) => fromDatumWith (scs, sp, d)
    | _ => raise SyntaxError (syntaxSourceSpan tmpl, "datum->syntax: expected identifier as first argument")

  fun datumToSyntax (tmpl : stx, d : Da.datum) : stx =
    datumToSyntaxWithSpan (tmpl, d, syntaxSourceSpan tmpl)

  fun boundIdentifierEq (a : stx, b : stx) : bool =
    case (a, b) of
      (StxId (n1, s1, _), StxId (n2, s2, _)) => n1 = n2 andalso Sc.equal (s1, s2)
    | _ => false

  fun freeIdentifierEq (resolve : stx -> int option) (a : stx, b : stx) : bool =
    case (a, b) of
      (StxId (n1, _, _), StxId (n2, _, _)) =>
        (case (resolve a, resolve b) of
           (SOME id1, SOME id2) => id1 = id2
         | (NONE, NONE) => n1 = n2
         | _ => false)
    | _ => false

  fun isNull (StxAtom (Da.DNull, _)) = true
    | isNull _ = false

  fun syntaxPair (s : stx) : (stx * stx) option =
    case s of
      StxPair (a, d, ops, _) => SOME (pushOps (ops, a), pushOps (ops, d))
    | StxLabelDef (_, body, ops, _) => syntaxPair (pushOps (ops, body))
    | _ => NONE

  fun syntaxImproperList (s : stx) : stx list * stx =
    let
      fun loop (cur, acc) =
        case syntaxPair cur of
          SOME (a, d) => loop (d, a :: acc)
        | NONE => (List.rev acc, cur)
    in
      loop (s, [])
    end

  fun syntaxList (s : stx) : stx list option =
    let
      val (elems, tail) = syntaxImproperList s
    in
      if isNull tail then SOME elems else NONE
    end

  fun syntaxVector (s : stx) : stx vector option =
    case s of
      StxVec (v, ops, _) => SOME (Vector.map (fn e => pushOps (ops, e)) v)
    | StxLabelDef (_, body, ops, _) => syntaxVector (pushOps (ops, body))
    | _ => NONE

  fun formatStx (s : stx) : string =
    ScmPrint.formatDatum ScmPrint.Write (syntaxToDatum s)
end
