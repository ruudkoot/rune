(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff
   editing of Graphviz DOT documents.

   Implements: DOT_DOC *)
structure DotDoc :> DOT_DOC =
struct
  structure L = DotLex
  structure A = DotAst

  type raw_slice = {startOff : int, endOff : int}

  datatype raw_text =
      Clean of raw_slice
    | Dirty of string

  type cst_id = {
    value : A.id,
    raw : raw_text
  }

  type cst_node_id = {
    node : A.node_id,
    idRaw : raw_text,
    portRaw : raw_text option
  }

  type cst_attr = {
    leadTrivia : raw_text,
    name : cst_id,
    afterNameTrivia : raw_text,
    eqTok : raw_text,
    beforeValTrivia : raw_text,
    value : cst_id,
    sep : raw_text option,
    inlineTrivia : raw_text
  }

  type cst_attr_block = {
    leadTrivia : raw_text,
    openTok : raw_text,
    items : cst_attr list,
    trailingTrivia : raw_text,
    closeTok : raw_text
  }

  datatype cst_stmt_body =
      CNodeStmt of {node : cst_node_id, attrs : cst_attr_block list}
    | CEdgeStmt of {
        head : cst_endpoint,
        rest : (raw_text * A.edge_op * raw_text * cst_endpoint) list,
        attrs : cst_attr_block list
      }
    | CAttrStmt of {target : A.attr_target, kwTok : raw_text, attrs : cst_attr_block list}
    | CGraphAttr of {
        name : cst_id,
        afterNameTrivia : raw_text,
        eqTok : raw_text,
        beforeValTrivia : raw_text,
        value : cst_id
      }
    | CSubgraphStmt of cst_subgraph

  and cst_endpoint =
      CNodeEp of cst_node_id
    | CSubgraphEp of cst_subgraph

  and cst_stmt = CStmt of {
    leadTrivia : raw_text,
    body : cst_stmt_body,
    semi : raw_text option,
    inlineTrivia : raw_text
  }

  and cst_subgraph = CSubgraph of {
    header : raw_text,
    idOpt : (raw_text * cst_id) option,
    beforeBrace : raw_text,
    openTok : raw_text,
    stmts : cst_stmt list,
    trailingTrivia : raw_text,
    closeTok : raw_text
  }

  datatype doc = Doc of {
    source : string,
    eol : string,
    leadTrivia : raw_text,
    header : raw_text,
    strict : bool,
    kind : A.graph_kind,
    idOpt : (raw_text * cst_id) option,
    beforeBrace : raw_text,
    openTok : raw_text,
    stmts : cst_stmt list,
    trailingTrivia : raw_text,
    closeTok : raw_text,
    trailTrivia : raw_text,
    rewritten : int,
    inserted : int,
    deleted : int
  }

  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* ---- Raw slice helpers ---- *)

  fun clean (a, b) = Clean {startOff = a, endOff = b}
  val emptyRaw = Dirty ""

  fun rawLen (Clean {startOff, endOff}) = if endOff > startOff then endOff - startOff else 0
    | rawLen (Dirty s) = String.size s

  fun emitRaw (src : string, buf : CharBuf.t, r : raw_text) : unit =
    case r of
      Clean {startOff, endOff} =>
        if endOff > startOff then CharBuf.pushSubstring (buf, Substring.substring (src, startOff, endOff - startOff))
        else ()
    | Dirty s => CharBuf.pushString (buf, s)

  fun statsRaw (r : raw_text, total : int ref, preserved : int ref) : unit =
    case r of
      Clean {startOff, endOff} =>
        let val len = if endOff > startOff then endOff - startOff else 0
        in total := !total + len; preserved := !preserved + len end
    | Dirty s =>
        total := !total + String.size s

  fun detectEol (s : string) : string =
    let
      val n = String.size s
      fun go i =
        if i >= n then "\n"
        else if String.sub (s, i) = #"\r" andalso i + 1 < n andalso String.sub (s, i + 1) = #"\n" then "\r\n"
        else if String.sub (s, i) = #"\n" then "\n"
        else go (i + 1)
    in
      go 0
    end

  (* ---- CST parser (iterative explicit stack) ---- *)

  datatype frame =
      FRoot of {
        leadTrivia : raw_text,
        header : raw_text,
        strict : bool,
        kind : A.graph_kind,
        idOpt : (raw_text * cst_id) option,
        beforeBrace : raw_text,
        openTok : raw_text,
        revStmts : cst_stmt list
      }
    | FSubgraphStmt of {
        leadTrivia : raw_text,
        header : raw_text,
        idOpt : (raw_text * cst_id) option,
        beforeBrace : raw_text,
        openTok : raw_text,
        revStmts : cst_stmt list
      }
    | FEdgeHeadSubgraph of {
        leadTrivia : raw_text,
        header : raw_text,
        idOpt : (raw_text * cst_id) option,
        beforeBrace : raw_text,
        openTok : raw_text,
        revStmts : cst_stmt list
      }
    | FEdgeRhsSubgraph of {
        stmtLead : raw_text,
        head : cst_endpoint,
        revRest : (raw_text * A.edge_op * raw_text * cst_endpoint) list,
        chainLen : int,
        preOpTrivia : raw_text,
        pendingOp : A.edge_op,
        opTok : raw_text,
        postOpTrivia : raw_text,
        header : raw_text,
        idOpt : (raw_text * cst_id) option,
        beforeBrace : raw_text,
        openTok : raw_text,
        revStmts : cst_stmt list
      }

  fun parseWithLimits (lim : DotLimits.limits) (src : string) : doc =
    let
      val () = DotLimits.validate lim
      val toks0 = L.lexWithLimits lim src
      val eol = detectEol src
      val nSrc = String.size src
      val nodeCount = ref 0
      val edgeCount = ref 0
      val seenNodes : unit StringTable.table = StringTable.new 32

      fun trackNode (nid : A.node_id) =
        let val nm = A.idValue (#id nid)
        in
          case StringTable.find (seenNodes, nm) of
            SOME () => ()
          | NONE =>
              (nodeCount := !nodeCount + 1;
               DotLimits.checkNodes (lim, !nodeCount);
               StringTable.insert (seenNodes, nm, ()))
        end

      fun trackEdge () =
        (edgeCount := !edgeCount + 1;
         DotLimits.checkEdges (lim, !edgeCount))

      fun peekKind [] = L.Eof
        | peekKind (t :: _) = #kind t

      fun peekSpan [] = SourcePos.emptySpan
        | peekSpan (t :: _) = #span t

      fun errTok (toks, msg) =
        DotError.failAt (DotError.ParseError, msg, peekSpan toks)

      fun tokRaw (t : L.token) = clean (#startByte t, #endByte t)

      fun isIdStart (L.IdentTok _) = true
        | isIdStart (L.NumeralTok _) = true
        | isIdStart (L.QuotedTok _) = true
        | isIdStart (L.HtmlTok _) = true
        | isIdStart _ = false

      fun parseId (toks : L.token list) : cst_id * int * L.token list =
        case toks of
          (t as {kind = L.IdentTok s, endByte, ...}) :: rest =>
            ({value = A.Ident s, raw = tokRaw t}, endByte, rest)
        | (t as {kind = L.NumeralTok s, endByte, ...}) :: rest =>
            ({value = A.Numeral s, raw = tokRaw t}, endByte, rest)
        | (t as {kind = L.HtmlTok s, endByte, ...}) :: rest =>
            ({value = A.Html s, raw = tokRaw t}, endByte, rest)
        | {kind = L.QuotedTok s, startByte, endByte, ...} :: rest =>
            let
              fun concatLoop (acc : string, lastEnd : int, ts : L.token list) =
                case ts of
                  {kind = L.Plus, ...} :: {kind = L.QuotedTok s2, endByte = e2, span = sp2, ...} :: rest2 =>
                    let
                      val joined = acc ^ s2
                      val () =
                        if String.size joined > #maxAttrBytes lim then
                          DotError.failAt (DotError.LimitExceeded, "concatenated string exceeds maxAttrBytes", sp2)
                        else ()
                    in
                      concatLoop (joined, e2, rest2)
                    end
                | {kind = L.Plus, span = spP, ...} :: _ =>
                    DotError.failAt (DotError.ParseError, "expected quoted string after '+'", spP)
                | _ => ({value = A.Quoted acc, raw = clean (startByte, lastEnd)}, lastEnd, ts)
            in
              concatLoop (s, endByte, rest)
            end
        | _ => errTok (toks, "expected DOT identifier")

      fun parseNodeId (toks : L.token list) : cst_node_id * int * L.token list =
        let
          val (idCst, cur, rest1) = parseId toks
        in
          case rest1 of
            (c1 as {kind = L.Colon, ...}) :: rest1' =>
              let
                val (p1, cur1, rest2) = parseId rest1'
              in
                case rest2 of
                  {kind = L.Colon, ...} :: rest2' =>
                    let
                      val (cId, cur2, rest3) = parseId rest2'
                      val comp =
                        case A.compassFromString (A.idValue (#value cId)) of
                          SOME cp => cp
                        | NONE => errTok (rest2', "invalid compass point")
                      val nid = {id = #value idCst, port = SOME {id = SOME (#value p1), compass = SOME comp}}
                    in
                      ({node = nid, idRaw = #raw idCst, portRaw = SOME (clean (#startByte c1, cur2))},
                       cur2, rest3)
                    end
                | _ =>
                    let
                      val port =
                        case #value p1 of
                          A.Ident s =>
                            (case A.compassFromString s of
                               SOME cp => {id = NONE, compass = SOME cp}
                             | NONE => {id = SOME (#value p1), compass = NONE})
                        | v => {id = SOME v, compass = NONE}
                      val nid = {id = #value idCst, port = SOME port}
                    in
                      ({node = nid, idRaw = #raw idCst, portRaw = SOME (clean (#startByte c1, cur1))},
                       cur1, rest2)
                    end
              end
          | _ =>
              ({node = {id = #value idCst, port = NONE}, idRaw = #raw idCst, portRaw = NONE},
               cur, rest1)
        end

      fun parseAttrList (cur0 : int, toks : L.token list) : cst_attr_block list * int * L.token list =
        let
          fun parseItems (cur, ts, acc) =
            if not (isIdStart (peekKind ts)) then
              (List.rev acc, cur, ts)
            else
              let
                val nextTok = List.hd ts
                val lead = clean (cur, #startByte nextTok)
                val (kCst, cur1, ts1) = parseId ts
                val (afterK, eqTok, cur2, ts2) =
                  case ts1 of
                    (et as {kind = L.Equal, startByte, endByte, ...}) :: r =>
                      (clean (cur1, startByte), tokRaw et, endByte, r)
                  | _ => errTok (ts1, "expected '=' in attribute")
                val vTok = case ts2 of t :: _ => t | [] => errTok (ts2, "expected attribute value")
                val beforeV = clean (cur2, #startByte vTok)
                val (vCst, cur3, ts3) = parseId ts2
                val (sepOpt, cur4, ts4) =
                  case ts3 of
                    (st as {kind = L.Semi, startByte, endByte, ...}) :: r =>
                      if startByte = cur3 then (SOME (tokRaw st), endByte, r)
                      else (SOME (clean (cur3, endByte)), endByte, r)
                  | (st as {kind = L.Comma, startByte, endByte, ...}) :: r =>
                      if startByte = cur3 then (SOME (tokRaw st), endByte, r)
                      else (SOME (clean (cur3, endByte)), endByte, r)
                  | _ => (NONE, cur3, ts3)
                val item = {
                  leadTrivia = lead,
                  name = kCst,
                  afterNameTrivia = afterK,
                  eqTok = eqTok,
                  beforeValTrivia = beforeV,
                  value = vCst,
                  sep = sepOpt,
                  inlineTrivia = emptyRaw
                }
              in
                parseItems (cur4, ts4, item :: acc)
              end

          fun parseBlocks (cur, ts, acc) =
            case ts of
              (ob as {kind = L.LBracket, startByte, endByte, ...}) :: r =>
                let
                  val lead = clean (cur, startByte)
                  val (items, cur1, r1) = parseItems (endByte, r, [])
                  val (trail, closeT, cur2, r2) =
                    case r1 of
                      (cb as {kind = L.RBracket, startByte = cs, endByte = ce, ...}) :: rRest =>
                        (clean (cur1, cs), tokRaw cb, ce, rRest)
                    | _ => errTok (r1, "expected ']'")
                  val blk = {
                    leadTrivia = lead,
                    openTok = tokRaw ob,
                    items = items,
                    trailingTrivia = trail,
                    closeTok = closeT
                  }
                in
                  parseBlocks (cur2, r2, blk :: acc)
                end
            | _ => (List.rev acc, cur, ts)
        in
          parseBlocks (cur0, toks, [])
        end

      fun checkEdgeOp (gKind, ts) =
        case ts of
          (t as {kind = L.DirectedOp, span, ...}) :: r =>
            (case gKind of
               A.DigraphKind => SOME (A.DirectedOp, t, r)
             | A.GraphKind =>
                 DotError.failAt (DotError.ParseError, "'->' not allowed in 'graph'", span))
        | (t as {kind = L.UndirectedOp, span, ...}) :: r =>
            (case gKind of
               A.GraphKind => SOME (A.UndirectedOp, t, r)
             | A.DigraphKind =>
                 DotError.failAt (DotError.ParseError, "'--' not allowed in 'digraph'", span))
        | _ => NONE

      fun pushStmt (st : cst_stmt, stack : frame list) : frame list =
        case stack of
          FRoot r :: up =>
            FRoot {
              leadTrivia = #leadTrivia r, header = #header r, strict = #strict r, kind = #kind r,
              idOpt = #idOpt r, beforeBrace = #beforeBrace r, openTok = #openTok r,
              revStmts = st :: #revStmts r
            } :: up
        | FSubgraphStmt r :: up =>
            FSubgraphStmt {
              leadTrivia = #leadTrivia r, header = #header r, idOpt = #idOpt r,
              beforeBrace = #beforeBrace r, openTok = #openTok r,
              revStmts = st :: #revStmts r
            } :: up
        | FEdgeHeadSubgraph r :: up =>
            FEdgeHeadSubgraph {
              leadTrivia = #leadTrivia r, header = #header r, idOpt = #idOpt r,
              beforeBrace = #beforeBrace r, openTok = #openTok r,
              revStmts = st :: #revStmts r
            } :: up
        | FEdgeRhsSubgraph r :: up =>
            FEdgeRhsSubgraph {
              stmtLead = #stmtLead r, head = #head r, revRest = #revRest r,
              chainLen = #chainLen r, preOpTrivia = #preOpTrivia r,
              pendingOp = #pendingOp r, opTok = #opTok r, postOpTrivia = #postOpTrivia r,
              header = #header r, idOpt = #idOpt r,
              beforeBrace = #beforeBrace r, openTok = #openTok r,
              revStmts = st :: #revStmts r
            } :: up
        | [] => DotError.fail (DotError.ParseError, "internal CST parser stack underflow")

      fun subgraphDepth stack =
        List.foldl (fn (f, d) => case f of FRoot _ => d | _ => d + 1) 0 stack

      (* Parse root header *)
      val firstTok = case toks0 of t :: _ => t | [] => errTok (toks0, "empty token stream")
      val rootLead = clean (0, #startByte firstTok)
      val (strict, headerStart, hdrTok, toks1) =
        case toks0 of
          (ts0 as {kind = L.KwStrict, startByte, ...}) :: r =>
            (case r of
               (tk as {kind = L.KwGraph, ...}) :: _ => (true, startByte, tk, r)
             | (tk as {kind = L.KwDigraph, ...}) :: _ => (true, startByte, tk, r)
             | _ => errTok (r, "expected 'graph' or 'digraph'"))
        | (tk as {kind = L.KwGraph, startByte, ...}) :: _ => (false, startByte, tk, toks0)
        | (tk as {kind = L.KwDigraph, startByte, ...}) :: _ => (false, startByte, tk, toks0)
        | _ => errTok (toks0, "expected 'graph' or 'digraph'")
      val kind = case #kind hdrTok of L.KwGraph => A.GraphKind | _ => A.DigraphKind
      val headerRaw = clean (headerStart, #endByte hdrTok)
      val curAfterKind = #endByte hdrTok
      val toks2 = List.tl toks1
      val (idOpt, curAfterId, toks3) =
        if isIdStart (peekKind toks2) then
          let
            val tNext = List.hd toks2
            val spBefore = clean (curAfterKind, #startByte tNext)
            val (gid, e1, r1) = parseId toks2
          in
            (SOME (spBefore, gid), e1, r1)
          end
        else (NONE, curAfterKind, toks2)
      val (beforeBrace, openTok, curAfterOpen, toks4) =
        case toks3 of
          (ob as {kind = L.LBrace, startByte, endByte, ...}) :: r =>
            (clean (curAfterId, startByte), tokRaw ob, endByte, r)
        | _ => errTok (toks3, "expected '{'")

      val initStack = [FRoot {
        leadTrivia = rootLead, header = headerRaw, strict = strict, kind = kind,
        idOpt = idOpt, beforeBrace = beforeBrace, openTok = openTok, revStmts = []
      }]

      fun finishEdge (stmtLead, head, revRest, cur, ts, stack) =
        let
          val (attrs, cur1, ts1) = parseAttrList (cur, ts)
          val (semiOpt, cur2, ts2) =
            case ts1 of
              (st as {kind = L.Semi, startByte, endByte, ...}) :: r =>
                (SOME (clean (cur1, endByte)), endByte, r)
            | _ => (NONE, cur1, ts1)
          val body = CEdgeStmt {head = head, rest = List.rev revRest, attrs = attrs}
          val cstSt = CStmt {leadTrivia = stmtLead, body = body, semi = semiOpt, inlineTrivia = emptyRaw}
        in
          stmtLoop (cur2, ts2, pushStmt (cstSt, stack))
        end

      and parseEdgeRhs (stmtLead, head, revRest, chainLen, cur, ts, stack) =
        case checkEdgeOp (kind, ts) of
          NONE => finishEdge (stmtLead, head, revRest, cur, ts, stack)
        | SOME (opKind, opT, ts1) =>
            let
              val nextLen = chainLen + 1
              val () = DotLimits.checkChainLen (lim, nextLen)
              val () = trackEdge ()
              val preOp = clean (cur, #startByte opT)
              val opRaw = tokRaw opT
              val curOp = #endByte opT
            in
              case ts1 of
                (sgT as {kind = L.KwSubgraph, startByte = sgS, endByte = sgE, ...}) :: r =>
                  let
                    val postOp = clean (curOp, sgS)
                    val (sgIdOpt, curId, r1) =
                      if isIdStart (peekKind r) then
                        let
                          val tN = List.hd r
                          val sp = clean (sgE, #startByte tN)
                          val (gid, e1, r') = parseId r
                        in (SOME (sp, gid), e1, r') end
                      else (NONE, sgE, r)
                    val (befB, openT, curO, r2) =
                      case r1 of
                        (ob as {kind = L.LBrace, startByte, endByte, ...}) :: rRest =>
                          (clean (curId, startByte), tokRaw ob, endByte, rRest)
                      | _ => errTok (r1, "expected '{' for subgraph")
                    val stack' = FEdgeRhsSubgraph {
                      stmtLead = stmtLead, head = head, revRest = revRest, chainLen = nextLen,
                      preOpTrivia = preOp, pendingOp = opKind, opTok = opRaw,
                      postOpTrivia = postOp, header = tokRaw sgT, idOpt = sgIdOpt,
                      beforeBrace = befB, openTok = openT, revStmts = []
                    } :: stack
                    val () = DotLimits.checkSubgraphDepth (lim, subgraphDepth stack')
                  in
                    stmtLoop (curO, r2, stack')
                  end
              | (ob as {kind = L.LBrace, startByte, endByte, ...}) :: r =>
                  let
                    val stack' = FEdgeRhsSubgraph {
                      stmtLead = stmtLead, head = head, revRest = revRest, chainLen = nextLen,
                      preOpTrivia = preOp, pendingOp = opKind, opTok = opRaw,
                      postOpTrivia = clean (curOp, startByte), header = emptyRaw, idOpt = NONE,
                      beforeBrace = emptyRaw, openTok = tokRaw ob, revStmts = []
                    } :: stack
                    val () = DotLimits.checkSubgraphDepth (lim, subgraphDepth stack')
                  in
                    stmtLoop (endByte, r, stack')
                  end
              | _ =>
                  let
                    val tNext = case ts1 of t :: _ => t | [] => errTok (ts1, "expected edge endpoint")
                    val postOp = clean (curOp, #startByte tNext)
                    val (nid, cur2, ts2) = parseNodeId ts1
                    val () = trackNode (#node nid)
                    val opWithLead =
                      (clean (#startByte opT - rawLen preOp, #endByte opT), opKind, postOp, CNodeEp nid)
                    val _ = opWithLead
                  in
                    parseEdgeRhs (stmtLead, head,
                      (clean (#startByte opT - rawLen preOp, #endByte opT), opKind, postOp, CNodeEp nid) :: revRest,
                      nextLen, cur2, ts2, stack)
                  end
            end

      and stmtLoop (cur, ts, stack) =
        case ts of
          [] => errTok (ts, "unexpected end of tokens")
        | (semiT as {kind = L.Semi, startByte, endByte, ...}) :: r =>
            (* Attach stray leading semicolons onto a synthetic empty? No, preserve bytes on next stmt or trailing! *)
            (case r of
               {kind = L.RBrace, ...} :: _ =>
                 (* Keep cur unchanged so trailingTrivia absorbs the stray semicolon verbatim! *)
                 stmtLoop (cur, r, stack)
             | _ =>
                 (* Let next statement's leadTrivia absorb it, or wait: if next token is RBrace, trailingTrivia absorbs it! *)
                 stmtLoop (cur, r, stack))
        | (cb as {kind = L.RBrace, startByte, endByte, ...}) :: r =>
            let
              val trail = clean (cur, startByte)
              val closeT = tokRaw cb
            in
              case stack of
                [FRoot rt] =>
                  (case r of
                     [{kind = L.Eof, ...}] =>
                       Doc {
                         source = src, eol = eol, leadTrivia = #leadTrivia rt,
                         header = #header rt, strict = #strict rt, kind = #kind rt,
                         idOpt = #idOpt rt, beforeBrace = #beforeBrace rt, openTok = #openTok rt,
                         stmts = List.rev (#revStmts rt), trailingTrivia = trail, closeTok = closeT,
                         trailTrivia = clean (endByte, nSrc),
                         rewritten = 0, inserted = 0, deleted = 0
                       }
                   | _ => errTok (r, "unexpected trailing tokens"))
              | FRoot _ :: _ => errTok (ts, "internal CST parser error: nested root")
              | FSubgraphStmt sg :: up =>
                  let
                    val cstSg = CSubgraph {
                      header = #header sg, idOpt = #idOpt sg,
                      beforeBrace = #beforeBrace sg, openTok = #openTok sg,
                      stmts = List.rev (#revStmts sg), trailingTrivia = trail, closeTok = closeT
                    }
                  in
                    case checkEdgeOp (kind, r) of
                      SOME _ =>
                        parseEdgeRhs (#leadTrivia sg, CSubgraphEp cstSg, [], 0, endByte, r, up)
                    | NONE =>
                        let
                          val (semiOpt, cur1, r1) =
                            case r of
                              {kind = L.Semi, endByte = se, ...} :: rRest => (SOME (clean (endByte, se)), se, rRest)
                            | _ => (NONE, endByte, r)
                          val st = CStmt {leadTrivia = #leadTrivia sg, body = CSubgraphStmt cstSg, semi = semiOpt, inlineTrivia = emptyRaw}
                        in
                          stmtLoop (cur1, r1, pushStmt (st, up))
                        end
                  end
              | FEdgeHeadSubgraph sg :: up =>
                  let
                    val cstSg = CSubgraph {
                      header = #header sg, idOpt = #idOpt sg,
                      beforeBrace = #beforeBrace sg, openTok = #openTok sg,
                      stmts = List.rev (#revStmts sg), trailingTrivia = trail, closeTok = closeT
                    }
                  in
                    case checkEdgeOp (kind, r) of
                      SOME _ =>
                        parseEdgeRhs (#leadTrivia sg, CSubgraphEp cstSg, [], 0, endByte, r, up)
                    | NONE =>
                        let
                          val (semiOpt, cur1, r1) =
                            case r of
                              {kind = L.Semi, endByte = se, ...} :: rRest => (SOME (clean (endByte, se)), se, rRest)
                            | _ => (NONE, endByte, r)
                          val st = CStmt {leadTrivia = #leadTrivia sg, body = CSubgraphStmt cstSg, semi = semiOpt, inlineTrivia = emptyRaw}
                        in
                          stmtLoop (cur1, r1, pushStmt (st, up))
                        end
                  end
              | FEdgeRhsSubgraph fg :: up =>
                  let
                    val cstSg = CSubgraph {
                      header = #header fg, idOpt = #idOpt fg,
                      beforeBrace = #beforeBrace fg, openTok = #openTok fg,
                      stmts = List.rev (#revStmts fg), trailingTrivia = trail, closeTok = closeT
                    }
                    val opWithLead =
                      (if rawLen (#preOpTrivia fg) = 0 then #opTok fg
                       else Dirty "" (* placeholder replaced below *))
                    val _ = opWithLead
                    val fullPreOp =
                      case (#preOpTrivia fg, #opTok fg) of
                        (Clean {startOff, ...}, Clean {endOff, ...}) => clean (startOff, endOff)
                      | _ => #opTok fg
                  in
                    parseEdgeRhs (#stmtLead fg, #head fg,
                      (fullPreOp, #pendingOp fg, #postOpTrivia fg, CSubgraphEp cstSg) :: #revRest fg,
                      #chainLen fg, endByte, r, up)
                  end
              | [] => errTok (ts, "unexpected '}'")
            end
        | {kind = L.Eof, ...} :: _ => errTok (ts, "unexpected end of file")
        | (kwT as {kind = L.KwGraph, startByte, endByte, ...}) :: r =>
            let
              val lead = clean (cur, startByte)
              val (attrs, cur1, r1) =
                case r of
                  {kind = L.LBracket, ...} :: _ => parseAttrList (endByte, r)
                | _ => errTok (r, "expected '[' after 'graph'")
              val (semiOpt, cur2, r2) =
                case r1 of
                  {kind = L.Semi, endByte = se, ...} :: rRest => (SOME (clean (cur1, se)), se, rRest)
                | _ => (NONE, cur1, r1)
              val st = CStmt {leadTrivia = lead, body = CAttrStmt {target = A.GraphTarget, kwTok = tokRaw kwT, attrs = attrs}, semi = semiOpt, inlineTrivia = emptyRaw}
            in
              stmtLoop (cur2, r2, pushStmt (st, stack))
            end
        | (kwT as {kind = L.KwNode, startByte, endByte, ...}) :: r =>
            let
              val lead = clean (cur, startByte)
              val (attrs, cur1, r1) =
                case r of
                  {kind = L.LBracket, ...} :: _ => parseAttrList (endByte, r)
                | _ => errTok (r, "expected '[' after 'node'")
              val (semiOpt, cur2, r2) =
                case r1 of
                  {kind = L.Semi, endByte = se, ...} :: rRest => (SOME (clean (cur1, se)), se, rRest)
                | _ => (NONE, cur1, r1)
              val st = CStmt {leadTrivia = lead, body = CAttrStmt {target = A.NodeTarget, kwTok = tokRaw kwT, attrs = attrs}, semi = semiOpt, inlineTrivia = emptyRaw}
            in
              stmtLoop (cur2, r2, pushStmt (st, stack))
            end
        | (kwT as {kind = L.KwEdge, startByte, endByte, ...}) :: r =>
            let
              val lead = clean (cur, startByte)
              val (attrs, cur1, r1) =
                case r of
                  {kind = L.LBracket, ...} :: _ => parseAttrList (endByte, r)
                | _ => errTok (r, "expected '[' after 'edge'")
              val (semiOpt, cur2, r2) =
                case r1 of
                  {kind = L.Semi, endByte = se, ...} :: rRest => (SOME (clean (cur1, se)), se, rRest)
                | _ => (NONE, cur1, r1)
              val st = CStmt {leadTrivia = lead, body = CAttrStmt {target = A.EdgeTarget, kwTok = tokRaw kwT, attrs = attrs}, semi = semiOpt, inlineTrivia = emptyRaw}
            in
              stmtLoop (cur2, r2, pushStmt (st, stack))
            end
        | (sgT as {kind = L.KwSubgraph, startByte, endByte, ...}) :: r =>
            let
              val lead = clean (cur, startByte)
              val (sgIdOpt, curId, r1) =
                if isIdStart (peekKind r) then
                  let
                    val tN = List.hd r
                    val sp = clean (endByte, #startByte tN)
                    val (gid, e1, r') = parseId r
                  in (SOME (sp, gid), e1, r') end
                else (NONE, endByte, r)
              val (befB, openT, curO, r2) =
                case r1 of
                  (ob as {kind = L.LBrace, startByte = os, endByte = oe, ...}) :: rRest =>
                    (clean (curId, os), tokRaw ob, oe, rRest)
                | _ => errTok (r1, "expected '{' after subgraph")
              val stack' = FSubgraphStmt {
                leadTrivia = lead, header = tokRaw sgT, idOpt = sgIdOpt,
                beforeBrace = befB, openTok = openT, revStmts = []
              } :: stack
              val () = DotLimits.checkSubgraphDepth (lim, subgraphDepth stack')
            in
              stmtLoop (curO, r2, stack')
            end
        | (ob as {kind = L.LBrace, startByte, endByte, ...}) :: r =>
            let
              val lead = clean (cur, startByte)
              val stack' = FEdgeHeadSubgraph {
                leadTrivia = lead, header = emptyRaw, idOpt = NONE,
                beforeBrace = emptyRaw, openTok = tokRaw ob, revStmts = []
              } :: stack
              val () = DotLimits.checkSubgraphDepth (lim, subgraphDepth stack')
            in
              stmtLoop (endByte, r, stack')
            end
        | t0 :: _ =>
            if isIdStart (#kind t0) then
              let
                val lead = clean (cur, #startByte t0)
                val (id1, cur1, ts1) = parseId ts
              in
                case ts1 of
                  (eqT as {kind = L.Equal, startByte = eqS, endByte = eqE, ...}) :: rEq =>
                    let
                      val afterN = clean (cur1, eqS)
                      val vT = case rEq of t :: _ => t | [] => errTok (rEq, "expected value after '='")
                      val beforeV = clean (eqE, #startByte vT)
                      val (vCst, cur2, ts2) = parseId rEq
                      val (semiOpt, cur3, ts3) =
                        case ts2 of
                          {kind = L.Semi, endByte = se, ...} :: rRest => (SOME (clean (cur2, se)), se, rRest)
                        | _ => (NONE, cur2, ts2)
                      val body = CGraphAttr {
                        name = id1, afterNameTrivia = afterN, eqTok = tokRaw eqT,
                        beforeValTrivia = beforeV, value = vCst
                      }
                      val st = CStmt {leadTrivia = lead, body = body, semi = semiOpt, inlineTrivia = emptyRaw}
                    in
                      stmtLoop (cur3, ts3, pushStmt (st, stack))
                    end
                | _ =>
                    let
                      val (nidCst, cur2, ts2) = parseNodeId ts
                      val () = trackNode (#node nidCst)
                    in
                      case checkEdgeOp (kind, ts2) of
                        SOME _ =>
                          parseEdgeRhs (lead, CNodeEp nidCst, [], 0, cur2, ts2, stack)
                      | NONE =>
                          let
                            val (attrs, cur3, ts3) = parseAttrList (cur2, ts2)
                            val (semiOpt, cur4, ts4) =
                              case ts3 of
                                {kind = L.Semi, endByte = se, ...} :: rRest => (SOME (clean (cur3, se)), se, rRest)
                              | _ => (NONE, cur3, ts3)
                            val st = CStmt {leadTrivia = lead, body = CNodeStmt {node = nidCst, attrs = attrs}, semi = semiOpt, inlineTrivia = emptyRaw}
                          in
                            stmtLoop (cur4, ts4, pushStmt (st, stack))
                          end
                    end
              end
            else errTok (ts, "unexpected token in statement")
      val _ = peekKind
    in
      stmtLoop (curAfterOpen, toks4, initStack)
    end

  fun parse s = parseWithLimits DotLimits.defaultLimits s

  fun fromAst (g : A.graph) : doc =
    parse (DotPrint.toString g)

  (* ---- Projection to DotAst.graph ---- *)

  fun attrToAst (a : cst_attr) : A.attr =
    {name = #value (#name a), value = #value (#value a)}

  fun attrBlocksToAst (blks : cst_attr_block list) : A.attr_list =
    List.map (fn b => List.map attrToAst (#items b)) blks

  fun stmtToAst (CStmt {body, ...}) : A.stmt =
    case body of
      CNodeStmt {node, attrs} =>
        A.NodeStmt {node = #node node, attrs = attrBlocksToAst attrs}
    | CEdgeStmt {head, rest, attrs} =>
        A.EdgeStmt {
          head = epToAst head,
          rest = List.map (fn (_, opk, _, ep) => (opk, epToAst ep)) rest,
          attrs = attrBlocksToAst attrs
        }
    | CAttrStmt {target, attrs, ...} =>
        A.AttrStmt {target = target, attrs = attrBlocksToAst attrs}
    | CGraphAttr {name, value, ...} =>
        A.GraphAttr {name = #value name, value = #value value}
    | CSubgraphStmt sg => A.SubgraphStmt (sgToAst sg)

  and epToAst (CNodeEp nid) = A.NodeEndpoint (#node nid)
    | epToAst (CSubgraphEp sg) = A.SubgraphEndpoint (sgToAst sg)

  and sgToAst (CSubgraph {idOpt, stmts, ...}) : A.subgraph =
    A.Subgraph {
      id = Option.map (fn (_, cid) => #value cid) idOpt,
      stmts = List.map stmtToAst stmts
    }

  fun toAst (Doc d) : A.graph =
    {
      strict = #strict d,
      kind = #kind d,
      id = Option.map (fn (_, cid) => #value cid) (#idOpt d),
      stmts = List.map stmtToAst (#stmts d)
    }

  (* ---- Rendering & diffStats ---- *)

  fun toString (Doc d) : string =
    let
      val src = #source d
      val buf = CharBuf.new (String.size src + 64)
      fun out r = emitRaw (src, buf, r)

      fun emitId (cid : cst_id) = out (#raw cid)
      fun emitNodeId (nid : cst_node_id) =
        (out (#idRaw nid);
         case #portRaw nid of SOME p => out p | NONE => ())
      fun emitAttr (a : cst_attr) =
        (out (#leadTrivia a); emitId (#name a); out (#afterNameTrivia a);
         out (#eqTok a); out (#beforeValTrivia a); emitId (#value a);
         (case #sep a of SOME s => out s | NONE => ());
         out (#inlineTrivia a))
      fun emitAttrBlock (b : cst_attr_block) =
        (out (#leadTrivia b); out (#openTok b);
         List.app emitAttr (#items b);
         out (#trailingTrivia b); out (#closeTok b))
      fun emitStmt (CStmt {leadTrivia, body, semi, inlineTrivia}) =
        (out leadTrivia;
         (case body of
            CNodeStmt {node, attrs} => (emitNodeId node; List.app emitAttrBlock attrs)
          | CEdgeStmt {head, rest, attrs} =>
              (emitEp head;
               List.app (fn (opR, _, postR, ep) => (out opR; out postR; emitEp ep)) rest;
               List.app emitAttrBlock attrs)
          | CAttrStmt {kwTok, attrs, ...} => (out kwTok; List.app emitAttrBlock attrs)
          | CGraphAttr {name, afterNameTrivia, eqTok, beforeValTrivia, value} =>
              (emitId name; out afterNameTrivia; out eqTok; out beforeValTrivia; emitId value)
          | CSubgraphStmt sg => emitSubgraph sg);
         (case semi of SOME s => out s | NONE => ());
         out inlineTrivia)
      and emitEp (CNodeEp nid) = emitNodeId nid
        | emitEp (CSubgraphEp sg) = emitSubgraph sg
      and emitSubgraph (CSubgraph sg) =
        (out (#header sg);
         (case #idOpt sg of SOME (sp, cid) => (out sp; emitId cid) | NONE => ());
         out (#beforeBrace sg); out (#openTok sg);
         List.app emitStmt (#stmts sg);
         out (#trailingTrivia sg); out (#closeTok sg))

      val () = out (#leadTrivia d)
      val () = out (#header d)
      val () = case #idOpt d of SOME (sp, cid) => (out sp; emitId cid) | NONE => ()
      val () = out (#beforeBrace d)
      val () = out (#openTok d)
      val () = List.app emitStmt (#stmts d)
      val () = out (#trailingTrivia d)
      val () = out (#closeTok d)
      val () = out (#trailTrivia d)
    in
      CharBuf.toString buf
    end

  fun diffStats (Doc d) : diff_stats =
    let
      val total = ref 0
      val preserved = ref 0
      fun sr r = statsRaw (r, total, preserved)
      fun sId (cid : cst_id) = sr (#raw cid)
      fun sNodeId (nid : cst_node_id) =
        (sr (#idRaw nid); case #portRaw nid of SOME p => sr p | NONE => ())
      fun sAttr (a : cst_attr) =
        (sr (#leadTrivia a); sId (#name a); sr (#afterNameTrivia a);
         sr (#eqTok a); sr (#beforeValTrivia a); sId (#value a);
         (case #sep a of SOME s => sr s | NONE => ());
         sr (#inlineTrivia a))
      fun sAttrBlock (b : cst_attr_block) =
        (sr (#leadTrivia b); sr (#openTok b);
         List.app sAttr (#items b);
         sr (#trailingTrivia b); sr (#closeTok b))
      fun sStmt (CStmt {leadTrivia, body, semi, inlineTrivia}) =
        (sr leadTrivia;
         (case body of
            CNodeStmt {node, attrs} => (sNodeId node; List.app sAttrBlock attrs)
          | CEdgeStmt {head, rest, attrs} =>
              (sEp head;
               List.app (fn (opR, _, postR, ep) => (sr opR; sr postR; sEp ep)) rest;
               List.app sAttrBlock attrs)
          | CAttrStmt {kwTok, attrs, ...} => (sr kwTok; List.app sAttrBlock attrs)
          | CGraphAttr {name, afterNameTrivia, eqTok, beforeValTrivia, value} =>
              (sId name; sr afterNameTrivia; sr eqTok; sr beforeValTrivia; sId value)
          | CSubgraphStmt sg => sSubgraph sg);
         (case semi of SOME s => sr s | NONE => ());
         sr inlineTrivia)
      and sEp (CNodeEp nid) = sNodeId nid
        | sEp (CSubgraphEp sg) = sSubgraph sg
      and sSubgraph (CSubgraph sg) =
        (sr (#header sg);
         (case #idOpt sg of SOME (sp, cid) => (sr sp; sId cid) | NONE => ());
         sr (#beforeBrace sg); sr (#openTok sg);
         List.app sStmt (#stmts sg);
         sr (#trailingTrivia sg); sr (#closeTok sg))

      val () = sr (#leadTrivia d)
      val () = sr (#header d)
      val () = case #idOpt d of SOME (sp, cid) => (sr sp; sId cid) | NONE => ()
      val () = sr (#beforeBrace d)
      val () = sr (#openTok d)
      val () = List.app sStmt (#stmts d)
      val () = sr (#trailingTrivia d)
      val () = sr (#closeTok d)
      val () = sr (#trailTrivia d)
    in
      {
        totalBytes = !total,
        preservedBytes = !preserved,
        rewrittenNodes = #rewritten d,
        insertedNodes = #inserted d,
        deletedNodes = #deleted d
      }
    end

  (* ---- Edit helpers ---- *)

  fun makeDirtyId (id : A.id) : cst_id =
    {value = id, raw = Dirty (DotPrint.formatId id)}

  fun makeDirtyAttr (lead : string, k : A.id, v : A.id) : cst_attr =
    {
      leadTrivia = Dirty lead,
      name = makeDirtyId k,
      afterNameTrivia = emptyRaw,
      eqTok = Dirty "=",
      beforeValTrivia = emptyRaw,
      value = makeDirtyId v,
      sep = NONE,
      inlineTrivia = emptyRaw
    }

  fun makeAttrBlock (attrs : A.attr list) : cst_attr_block =
    let
      fun mkItems ([], _) = []
        | mkItems ({name, value} :: rest, isFirst) =
            makeDirtyAttr (if isFirst then "" else ", ", name, value) :: mkItems (rest, false)
    in
      {
        leadTrivia = Dirty " ",
        openTok = Dirty "[",
        items = mkItems (attrs, true),
        trailingTrivia = emptyRaw,
        closeTok = Dirty "]"
      }
    end

  fun rawToString (src : string, r : raw_text) : string =
    case r of
      Clean {startOff, endOff} =>
        if endOff > startOff then String.substring (src, startOff, endOff - startOff) else ""
    | Dirty s => s

  fun detectIndent (src : string, stmts : cst_stmt list) : string =
    case stmts of
      CStmt {leadTrivia, ...} :: _ =>
        let
          val s = rawToString (src, leadTrivia)
          val n = String.size s
          fun findNl i =
            if i < 0 then 0
            else if String.sub (s, i) = #"\n" then i + 1
            else findNl (i - 1)
          val start = findNl (n - 1)
          fun onlySpaces i =
            if i >= n then true
            else let val c = String.sub (s, i) in (c = #" " orelse c = #"\t") andalso onlySpaces (i + 1) end
          val tail = String.extract (s, start, NONE)
        in
          if tail <> "" andalso onlySpaces start then tail else "  "
        end
    | [] => "  "

  fun ensureTrailingNewline (src : string, eol : string, trailing : raw_text) : raw_text * bool =
    let
      val s = rawToString (src, trailing)
      val n = String.size s
    in
      if n > 0 andalso String.sub (s, n - 1) = #"\n" then (trailing, true)
      else if s = "" then (Dirty eol, false)
      else (trailing, false)
    end

  fun appendStmtWithTrivia (src : string, eol : string, stmts : cst_stmt list, trailing : raw_text, newBody : cst_stmt_body)
        : cst_stmt list * raw_text =
    let
      val ind = detectIndent (src, stmts)
      val (trail', hadNl) = ensureTrailingNewline (src, eol, trailing)
      val lead = if List.null stmts andalso not hadNl then Dirty (eol ^ ind) else Dirty ind
      val (newLead, finalTrail) =
        if List.null stmts then
          (Dirty (eol ^ ind), Dirty eol)
        else if hadNl then
          let
            val trStr = rawToString (src, trail')
          in
            (Dirty ind, if trStr = "" then Dirty eol else trail')
          end
        else (Dirty (eol ^ ind), trail')
      val _ = lead
      val st = CStmt {leadTrivia = newLead, body = newBody, semi = SOME (Dirty (";" ^ eol)), inlineTrivia = emptyRaw}
      (* Avoid double newline if trail' already ends in eol: strip trailing eol from semi if trail' starts with eol or if last stmt ended with eol *)
      val st' =
        if List.null stmts then
          CStmt {leadTrivia = Dirty (eol ^ ind), body = newBody, semi = SOME (Dirty ";"), inlineTrivia = emptyRaw}
        else
          CStmt {leadTrivia = Dirty (eol ^ ind), body = newBody, semi = SOME (Dirty ";"), inlineTrivia = emptyRaw}
      val _ = st
    in
      if List.null stmts then
        ([st'], Dirty eol)
      else
        (* Preserve existing trailingTrivia before closing '}' (it usually begins with '\n') *)
        (stmts @ [st'], trailing)
    end

  fun updateAttrBlocks (blocks : cst_attr_block list, k : A.id, v : A.id) : cst_attr_block list * bool * bool =
    (* Returns (updatedBlocks, replacedExisting, insertedNew) *)
    let
      val kStr = Ascii.toLower (A.idValue k)
      fun updItems ([], revAcc) = (List.rev revAcc, false)
        | updItems (a :: rest, revAcc) =
            if Ascii.toLower (A.idValue (#value (#name a))) = kStr then
              let
                val a' = {
                  leadTrivia = #leadTrivia a, name = #name a,
                  afterNameTrivia = #afterNameTrivia a, eqTok = #eqTok a,
                  beforeValTrivia = #beforeValTrivia a, value = makeDirtyId v,
                  sep = #sep a, inlineTrivia = #inlineTrivia a
                }
              in
                (List.revAppend (revAcc, a' :: rest), true)
              end
            else updItems (rest, a :: revAcc)
      fun tryReplace ([], revB) = (List.rev revB, false)
        | tryReplace (b :: bs, revB) =
            let val (items', hit) = updItems (#items b, [])
            in
              if hit then
                let
                  val b' = {
                    leadTrivia = #leadTrivia b, openTok = #openTok b,
                    items = items', trailingTrivia = #trailingTrivia b, closeTok = #closeTok b
                  }
                in
                  (List.revAppend (revB, b' :: bs), true)
                end
              else tryReplace (bs, b :: revB)
            end
      val (afterRep, replaced) = tryReplace (blocks, [])
    in
      if replaced then (afterRep, true, false)
      else
        case List.rev afterRep of
          [] => ([makeAttrBlock [{name = k, value = v}]], false, true)
        | lastB :: revInit =>
            let
              val items = #items lastB
              val newItem = makeDirtyAttr (if List.null items then "" else ", ", k, v)
              val lastB' = {
                leadTrivia = #leadTrivia lastB, openTok = #openTok lastB,
                items = items @ [newItem],
                trailingTrivia = #trailingTrivia lastB, closeTok = #closeTok lastB
              }
            in
              (List.rev (lastB' :: revInit), false, true)
            end
    end

  fun removeFromAttrBlocks (blocks : cst_attr_block list, k : A.id) : cst_attr_block list * int =
    let
      val kStr = Ascii.toLower (A.idValue k)
      val delCnt = ref 0
      fun cleanSepOnFirst [] = []
        | cleanSepOnFirst (a :: rest) =
            {leadTrivia = emptyRaw, name = #name a, afterNameTrivia = #afterNameTrivia a,
             eqTok = #eqTok a, beforeValTrivia = #beforeValTrivia a, value = #value a,
             sep = #sep a, inlineTrivia = #inlineTrivia a} :: rest
      fun filterItems ([], revAcc) = List.rev revAcc
        | filterItems (a :: rest, revAcc) =
            if Ascii.toLower (A.idValue (#value (#name a))) = kStr then
              (delCnt := !delCnt + 1; filterItems (rest, revAcc))
            else filterItems (rest, a :: revAcc)
      fun stripTrailingSep [] = []
        | stripTrailingSep xs =
            case List.rev xs of
              last :: initRev =>
                List.rev ({
                  leadTrivia = #leadTrivia last, name = #name last,
                  afterNameTrivia = #afterNameTrivia last, eqTok = #eqTok last,
                  beforeValTrivia = #beforeValTrivia last, value = #value last,
                  sep = NONE, inlineTrivia = #inlineTrivia last
                } :: initRev)
            | [] => []
      fun filterBlocks ([], revB) = List.rev revB
        | filterBlocks (b :: bs, revB) =
            let
              val items' = stripTrailingSep (cleanSepOnFirst (filterItems (#items b, [])))
            in
              if List.null items' then filterBlocks (bs, revB)
              else
                filterBlocks (bs,
                  {leadTrivia = #leadTrivia b, openTok = #openTok b, items = items',
                   trailingTrivia = #trailingTrivia b, closeTok = #closeTok b} :: revB)
            end
      val res = filterBlocks (blocks, [])
    in
      (res, !delCnt)
    end

  fun setGraphAttr (Doc d, k : A.id, v : A.id) : doc =
    let
      val kStr = Ascii.toLower (A.idValue k)
      fun findAndReplace ([], revAcc) = (List.rev revAcc, false)
        | findAndReplace ((st as CStmt s) :: rest, revAcc) =
            case #body s of
              CGraphAttr ga =>
                if Ascii.toLower (A.idValue (#value (#name ga))) = kStr then
                  let
                    val body' = CGraphAttr {
                      name = #name ga, afterNameTrivia = #afterNameTrivia ga,
                      eqTok = #eqTok ga, beforeValTrivia = #beforeValTrivia ga,
                      value = makeDirtyId v
                    }
                    val st' = CStmt {
                      leadTrivia = #leadTrivia s, body = body',
                      semi = #semi s, inlineTrivia = #inlineTrivia s
                    }
                  in
                    (List.revAppend (revAcc, st' :: rest), true)
                  end
                else findAndReplace (rest, st :: revAcc)
            | _ => findAndReplace (rest, st :: revAcc)
      val (stmts1, hit) = findAndReplace (#stmts d, [])
      val (stmts2, trail2, rew, ins) =
        if hit then (stmts1, #trailingTrivia d, #rewritten d + 1, #inserted d)
        else
          let
            val body = CGraphAttr {
              name = makeDirtyId k, afterNameTrivia = emptyRaw,
              eqTok = Dirty "=", beforeValTrivia = emptyRaw, value = makeDirtyId v
            }
            val (ss, tr) = appendStmtWithTrivia (#source d, #eol d, stmts1, #trailingTrivia d, body)
          in
            (ss, tr, #rewritten d, #inserted d + 1)
          end
    in
      Doc {
        source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
        header = #header d, strict = #strict d, kind = #kind d,
        idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
        stmts = stmts2, trailingTrivia = trail2, closeTok = #closeTok d,
        trailTrivia = #trailTrivia d,
        rewritten = rew, inserted = ins, deleted = #deleted d
      }
    end

  fun removeGraphAttr (Doc d, k : A.id) : doc =
    let
      val kStr = Ascii.toLower (A.idValue k)
      val del = ref 0
      fun loop ([], revAcc) = List.rev revAcc
        | loop ((st as CStmt s) :: rest, revAcc) =
            case #body s of
              CGraphAttr ga =>
                if Ascii.toLower (A.idValue (#value (#name ga))) = kStr then
                  (del := !del + 1; loop (rest, revAcc))
                else loop (rest, st :: revAcc)
            | CAttrStmt {target = A.GraphTarget, kwTok, attrs} =>
                let val (attrs', dc) = removeFromAttrBlocks (attrs, k)
                in
                  del := !del + dc;
                  if List.null attrs' then loop (rest, revAcc)
                  else loop (rest, CStmt {
                    leadTrivia = #leadTrivia s,
                    body = CAttrStmt {target = A.GraphTarget, kwTok = kwTok, attrs = attrs'},
                    semi = #semi s, inlineTrivia = #inlineTrivia s
                  } :: revAcc)
                end
            | _ => loop (rest, st :: revAcc)
      val stmts' = loop (#stmts d, [])
    in
      Doc {
        source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
        header = #header d, strict = #strict d, kind = #kind d,
        idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
        stmts = stmts', trailingTrivia = #trailingTrivia d, closeTok = #closeTok d,
        trailTrivia = #trailTrivia d,
        rewritten = #rewritten d, inserted = #inserted d, deleted = #deleted d + !del
      }
    end

  fun setNodeAttr (Doc d, nodeName : string, k : A.id, v : A.id) : doc =
    let
      fun updStmts ([], revAcc) = (List.rev revAcc, false, false, false)
        | updStmts ((st as CStmt s) :: rest, revAcc) =
            case #body s of
              CNodeStmt {node, attrs} =>
                if A.idValue (#id (#node node)) = nodeName then
                  let
                    val (attrs', rep, ins) = updateAttrBlocks (attrs, k, v)
                    val st' = CStmt {
                      leadTrivia = #leadTrivia s,
                      body = CNodeStmt {node = node, attrs = attrs'},
                      semi = #semi s, inlineTrivia = #inlineTrivia s
                    }
                  in
                    (List.revAppend (revAcc, st' :: rest), true, rep, ins)
                  end
                else updStmts (rest, st :: revAcc)
            | _ => updStmts (rest, st :: revAcc)
      val (stmts1, found, rep, ins) = updStmts (#stmts d, [])
      val (stmts2, trail2, rewDelta, insDelta) =
        if found then
          (stmts1, #trailingTrivia d, if rep then 1 else 0, if ins then 1 else 0)
        else
          let
            val nid : cst_node_id = {
              node = A.simpleNode nodeName,
              idRaw = Dirty (DotPrint.formatId (A.Ident nodeName)),
              portRaw = NONE
            }
            val body = CNodeStmt {node = nid, attrs = [makeAttrBlock [{name = k, value = v}]]}
            val (ss, tr) = appendStmtWithTrivia (#source d, #eol d, stmts1, #trailingTrivia d, body)
          in
            (ss, tr, 0, 1)
          end
    in
      Doc {
        source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
        header = #header d, strict = #strict d, kind = #kind d,
        idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
        stmts = stmts2, trailingTrivia = trail2, closeTok = #closeTok d,
        trailTrivia = #trailTrivia d,
        rewritten = #rewritten d + rewDelta, inserted = #inserted d + insDelta, deleted = #deleted d
      }
    end

  fun removeNodeAttr (Doc d, nodeName : string, k : A.id) : doc =
    let
      val del = ref 0
      fun loop ([], revAcc) = List.rev revAcc
        | loop ((st as CStmt s) :: rest, revAcc) =
            case #body s of
              CNodeStmt {node, attrs} =>
                if A.idValue (#id (#node node)) = nodeName then
                  let
                    val (attrs', dc) = removeFromAttrBlocks (attrs, k)
                    val () = del := !del + dc
                    val st' = CStmt {
                      leadTrivia = #leadTrivia s,
                      body = CNodeStmt {node = node, attrs = attrs'},
                      semi = #semi s, inlineTrivia = #inlineTrivia s
                    }
                  in
                    loop (rest, st' :: revAcc)
                  end
                else loop (rest, st :: revAcc)
            | _ => loop (rest, st :: revAcc)
      val stmts' = loop (#stmts d, [])
    in
      Doc {
        source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
        header = #header d, strict = #strict d, kind = #kind d,
        idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
        stmts = stmts', trailingTrivia = #trailingTrivia d, closeTok = #closeTok d,
        trailTrivia = #trailTrivia d,
        rewritten = #rewritten d, inserted = #inserted d, deleted = #deleted d + !del
      }
    end

  fun epMatchesName (CNodeEp nid, nm) = A.idValue (#id (#node nid)) = nm
    | epMatchesName (CSubgraphEp _, _) = false

  fun edgeMatches (head, rest, srcName, dstName) =
    let
      fun check (prev, []) = false
        | check (prev, (_, _, _, nxt) :: tl) =
            (epMatchesName (prev, srcName) andalso epMatchesName (nxt, dstName))
            orelse check (nxt, tl)
    in
      check (head, rest)
    end

  fun setEdgeAttr (Doc d, srcName, dstName, k, v) : doc =
    let
      fun upd ([], revAcc) = (List.rev revAcc, false, false, false)
        | upd ((st as CStmt s) :: restSt, revAcc) =
            case #body s of
              CEdgeStmt {head, rest, attrs} =>
                if edgeMatches (head, rest, srcName, dstName) then
                  let
                    val (attrs', rep, ins) = updateAttrBlocks (attrs, k, v)
                    val st' = CStmt {
                      leadTrivia = #leadTrivia s,
                      body = CEdgeStmt {head = head, rest = rest, attrs = attrs'},
                      semi = #semi s, inlineTrivia = #inlineTrivia s
                    }
                  in
                    (List.revAppend (revAcc, st' :: restSt), true, rep, ins)
                  end
                else upd (restSt, st :: revAcc)
            | _ => upd (restSt, st :: revAcc)
      val (stmts1, found, rep, ins) = upd (#stmts d, [])
    in
      if not found then
        DotError.fail (DotError.DocError, "edge '" ^ srcName ^ "' -> '" ^ dstName ^ "' not found")
      else
        Doc {
          source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
          header = #header d, strict = #strict d, kind = #kind d,
          idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
          stmts = stmts1, trailingTrivia = #trailingTrivia d, closeTok = #closeTok d,
          trailTrivia = #trailTrivia d,
          rewritten = #rewritten d + (if rep then 1 else 0),
          inserted = #inserted d + (if ins then 1 else 0),
          deleted = #deleted d
        }
    end

  fun addNode (Doc d, nodeName : string, attrs : A.attr list) : doc =
    let
      val nid : cst_node_id = {
        node = A.simpleNode nodeName,
        idRaw = Dirty (DotPrint.formatId (A.Ident nodeName)),
        portRaw = NONE
      }
      val blocks = if List.null attrs then [] else [makeAttrBlock attrs]
      val (stmts', trail') =
        appendStmtWithTrivia (#source d, #eol d, #stmts d, #trailingTrivia d,
          CNodeStmt {node = nid, attrs = blocks})
    in
      Doc {
        source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
        header = #header d, strict = #strict d, kind = #kind d,
        idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
        stmts = stmts', trailingTrivia = trail', closeTok = #closeTok d,
        trailTrivia = #trailTrivia d,
        rewritten = #rewritten d, inserted = #inserted d + 1, deleted = #deleted d
      }
    end

  fun addEdge (Doc d, srcName : string, dstName : string, attrs : A.attr list) : doc =
    let
      val opKind = case #kind d of A.GraphKind => A.UndirectedOp | A.DigraphKind => A.DirectedOp
      val opStr = case opKind of A.UndirectedOp => " -- " | A.DirectedOp => " -> "
      val ep1 = CNodeEp {node = A.simpleNode srcName, idRaw = Dirty (DotPrint.formatId (A.Ident srcName)), portRaw = NONE}
      val ep2 = CNodeEp {node = A.simpleNode dstName, idRaw = Dirty (DotPrint.formatId (A.Ident dstName)), portRaw = NONE}
      val blocks = if List.null attrs then [] else [makeAttrBlock attrs]
      val body = CEdgeStmt {head = ep1, rest = [(Dirty opStr, opKind, emptyRaw, ep2)], attrs = blocks}
      val (stmts', trail') = appendStmtWithTrivia (#source d, #eol d, #stmts d, #trailingTrivia d, body)
    in
      Doc {
        source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
        header = #header d, strict = #strict d, kind = #kind d,
        idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
        stmts = stmts', trailingTrivia = trail', closeTok = #closeTok d,
        trailTrivia = #trailTrivia d,
        rewritten = #rewritten d, inserted = #inserted d + 1, deleted = #deleted d
      }
    end

  fun removeNode (Doc d, nodeName : string) : doc =
    let
      val del = ref 0
      fun edgeMentions (head, rest) =
        epMatchesName (head, nodeName)
        orelse List.exists (fn (_, _, _, ep) => epMatchesName (ep, nodeName)) rest
      fun filterStmts ([], revAcc) = List.rev revAcc
        | filterStmts ((st as CStmt s) :: restSt, revAcc) =
            case #body s of
              CNodeStmt {node, ...} =>
                if A.idValue (#id (#node node)) = nodeName then
                  (del := !del + 1; filterStmts (restSt, revAcc))
                else filterStmts (restSt, st :: revAcc)
            | CEdgeStmt {head, rest, ...} =>
                if edgeMentions (head, rest) then
                  (del := !del + 1; filterStmts (restSt, revAcc))
                else filterStmts (restSt, st :: revAcc)
            | _ => filterStmts (restSt, st :: revAcc)
      val stmts' = filterStmts (#stmts d, [])
    in
      Doc {
        source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
        header = #header d, strict = #strict d, kind = #kind d,
        idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
        stmts = stmts', trailingTrivia = #trailingTrivia d, closeTok = #closeTok d,
        trailTrivia = #trailTrivia d,
        rewritten = #rewritten d, inserted = #inserted d, deleted = #deleted d + !del
      }
    end

  fun removeEdge (Doc d, srcName : string, dstName : string) : doc =
    let
      val del = ref 0
      fun filterStmts ([], revAcc) = List.rev revAcc
        | filterStmts ((st as CStmt s) :: restSt, revAcc) =
            case #body s of
              CEdgeStmt {head, rest, ...} =>
                if edgeMatches (head, rest, srcName, dstName) then
                  (del := !del + 1; filterStmts (restSt, revAcc))
                else filterStmts (restSt, st :: revAcc)
            | _ => filterStmts (restSt, st :: revAcc)
      val stmts' = filterStmts (#stmts d, [])
    in
      Doc {
        source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
        header = #header d, strict = #strict d, kind = #kind d,
        idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
        stmts = stmts', trailingTrivia = #trailingTrivia d, closeTok = #closeTok d,
        trailTrivia = #trailTrivia d,
        rewritten = #rewritten d, inserted = #inserted d, deleted = #deleted d + !del
      }
    end

  fun renameNode (Doc d, oldName : string, newName : string) : doc =
    let
      val rew = ref 0
      val newId = A.Ident newName
      val newRaw = Dirty (DotPrint.formatId newId)
      fun renNodeId (nid : cst_node_id) : cst_node_id =
        if A.idValue (#id (#node nid)) = oldName then
          (rew := !rew + 1;
           {node = {id = newId, port = #port (#node nid)}, idRaw = newRaw, portRaw = #portRaw nid})
        else nid
      fun renStmt (CStmt s) =
        let
          val body' =
            case #body s of
              CNodeStmt {node, attrs} => CNodeStmt {node = renNodeId node, attrs = attrs}
            | CEdgeStmt {head, rest, attrs} =>
                CEdgeStmt {
                  head = renEp head,
                  rest = List.map (fn (a, b, c, ep) => (a, b, c, renEp ep)) rest,
                  attrs = attrs
                }
            | CSubgraphStmt sg => CSubgraphStmt (renSg sg)
            | other => other
        in
          CStmt {leadTrivia = #leadTrivia s, body = body', semi = #semi s, inlineTrivia = #inlineTrivia s}
        end
      and renEp (CNodeEp nid) = CNodeEp (renNodeId nid)
        | renEp (CSubgraphEp sg) = CSubgraphEp (renSg sg)
      and renSg (CSubgraph sg) =
        CSubgraph {
          header = #header sg, idOpt = #idOpt sg, beforeBrace = #beforeBrace sg,
          openTok = #openTok sg, stmts = List.map renStmt (#stmts sg),
          trailingTrivia = #trailingTrivia sg, closeTok = #closeTok sg
        }
      val stmts' = List.map renStmt (#stmts d)
    in
      Doc {
        source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
        header = #header d, strict = #strict d, kind = #kind d,
        idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
        stmts = stmts', trailingTrivia = #trailingTrivia d, closeTok = #closeTok d,
        trailTrivia = #trailTrivia d,
        rewritten = #rewritten d + !rew, inserted = #inserted d, deleted = #deleted d
      }
    end

  fun setSubgraphAttr (Doc d, sgName : string, k : A.id, v : A.id) : doc =
    let
      val kStr = Ascii.toLower (A.idValue k)
      val found = ref false
      val rew = ref 0
      val ins = ref 0
      fun editSg (CSubgraph sg) =
        let
          val match =
            case #idOpt sg of
              SOME (_, cid) => A.idValue (#value cid) = sgName
            | NONE => false
        in
          if not match then
            CSubgraph {
              header = #header sg, idOpt = #idOpt sg, beforeBrace = #beforeBrace sg,
              openTok = #openTok sg, stmts = List.map editStmt (#stmts sg),
              trailingTrivia = #trailingTrivia sg, closeTok = #closeTok sg
            }
          else
            let
              val () = found := true
              fun rep ([], revAcc) = (List.rev revAcc, false)
                | rep ((st as CStmt s) :: rest, revAcc) =
                    case #body s of
                      CGraphAttr ga =>
                        if Ascii.toLower (A.idValue (#value (#name ga))) = kStr then
                          (rew := !rew + 1;
                           let
                             val st' = CStmt {
                               leadTrivia = #leadTrivia s,
                               body = CGraphAttr {
                                 name = #name ga, afterNameTrivia = #afterNameTrivia ga,
                                 eqTok = #eqTok ga, beforeValTrivia = #beforeValTrivia ga,
                                 value = makeDirtyId v
                               },
                               semi = #semi s, inlineTrivia = #inlineTrivia s
                             }
                           in
                             (List.revAppend (revAcc, st' :: rest), true)
                           end)
                        else rep (rest, st :: revAcc)
                    | _ => rep (rest, st :: revAcc)
              val (ss1, hit) = rep (#stmts sg, [])
              val (ss2, tr2) =
                if hit then (ss1, #trailingTrivia sg)
                else
                  (ins := !ins + 1;
                   appendStmtWithTrivia (#source d, #eol d, ss1, #trailingTrivia sg,
                     CGraphAttr {
                       name = makeDirtyId k, afterNameTrivia = emptyRaw,
                       eqTok = Dirty "=", beforeValTrivia = emptyRaw, value = makeDirtyId v
                     }))
            in
              CSubgraph {
                header = #header sg, idOpt = #idOpt sg, beforeBrace = #beforeBrace sg,
                openTok = #openTok sg, stmts = ss2,
                trailingTrivia = tr2, closeTok = #closeTok sg
              }
            end
        end
      and editStmt (CStmt s) =
        case #body s of
          CSubgraphStmt sg =>
            CStmt {leadTrivia = #leadTrivia s, body = CSubgraphStmt (editSg sg), semi = #semi s, inlineTrivia = #inlineTrivia s}
        | _ => CStmt s
      val stmts' = List.map editStmt (#stmts d)
    in
      if not (!found) then
        DotError.fail (DotError.DocError, "subgraph '" ^ sgName ^ "' not found")
      else
        Doc {
          source = #source d, eol = #eol d, leadTrivia = #leadTrivia d,
          header = #header d, strict = #strict d, kind = #kind d,
          idOpt = #idOpt d, beforeBrace = #beforeBrace d, openTok = #openTok d,
          stmts = stmts', trailingTrivia = #trailingTrivia d, closeTok = #closeTok d,
          trailTrivia = #trailTrivia d,
          rewritten = #rewritten d + !rew, inserted = #inserted d + !ins, deleted = #deleted d
        }
    end
end
