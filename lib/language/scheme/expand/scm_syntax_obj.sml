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
