(* Iterative, depth-capped parser for the Graphviz DOT language.

   Implements: DOT_PARSE *)
structure DotParse :> DOT_PARSE =
struct
  structure L = DotLex
  structure A = DotAst

  (* Lookahead helpers over remaining token list *)
  fun peekKind [] = L.Eof
    | peekKind (t :: _) = #kind t

  fun peekSpan [] = SourcePos.emptySpan
    | peekSpan (t :: _) = #span t

  fun errTok (toks, msg) =
    DotError.failAt (DotError.ParseError, msg, peekSpan toks)

  (* Parse ID with optional `"a" + "b"` concatenation (O(n) via CharBuf) *)
  fun parseId (lim : DotLimits.limits, toks : L.token list) : A.id * L.token list =
    case toks of
      {kind = L.IdentTok s, ...} :: rest => (A.Ident s, rest)
    | {kind = L.NumeralTok s, ...} :: rest => (A.Numeral s, rest)
    | {kind = L.HtmlTok s, ...} :: rest => (A.Html s, rest)
    | {kind = L.QuotedTok s, ...} :: rest =>
        (case rest of
           {kind = L.Plus, ...} :: _ =>
             let
               val buf = CharBuf.new (String.size s + 32)
               val () = CharBuf.pushString (buf, s)
               fun concatLoop (ts : L.token list) =
                 case ts of
                   {kind = L.Plus, ...} :: {kind = L.QuotedTok s2, span = sp2, ...} :: rest2 =>
                     if String.size s2 > #maxAttrBytes lim - CharBuf.length buf then
                       DotError.failAt (DotError.LimitExceeded, "concatenated string exceeds maxAttrBytes", sp2)
                     else
                       (CharBuf.pushString (buf, s2); concatLoop rest2)
                 | {kind = L.Plus, span = spP, ...} :: _ =>
                     DotError.failAt (DotError.ParseError, "expected quoted string after '+'", spP)
                 | _ => (A.Quoted (CharBuf.toString buf), ts)
             in
               concatLoop rest
             end
         | _ => (A.Quoted s, rest))
    | _ => errTok (toks, "expected DOT identifier")

  fun isIdStart (L.IdentTok _) = true
    | isIdStart (L.NumeralTok _) = true
    | isIdStart (L.QuotedTok _) = true
    | isIdStart (L.HtmlTok _) = true
    | isIdStart _ = false

  fun parsePort (lim, toks) : A.port option * L.token list =
    case toks of
      {kind = L.Colon, ...} :: rest =>
        let
          val (firstId, rest1) = parseId (lim, rest)
        in
          case rest1 of
            {kind = L.Colon, ...} :: rest2 =>
              let
                val (cId, rest3) = parseId (lim, rest2)
                val compOpt =
                  case cId of
                    A.Ident s => A.compassFromString s
                  | A.Quoted s => A.compassFromString s
                  | _ => NONE
                val comp =
                  case compOpt of
                    SOME cp => cp
                  | NONE => errTok (rest2, "invalid compass point '" ^ A.idValue cId ^ "'")
              in
                (SOME {id = SOME firstId, compass = SOME comp}, rest3)
              end
          | _ =>
              (case firstId of
                 A.Ident s =>
                   (case A.compassFromString s of
                      SOME cp => (SOME {id = NONE, compass = SOME cp}, rest1)
                    | NONE => (SOME {id = SOME firstId, compass = NONE}, rest1))
               | _ => (SOME {id = SOME firstId, compass = NONE}, rest1))
        end
    | _ => (NONE, toks)

  fun parseNodeId (lim, toks) : A.node_id * L.token list =
    let
      val (id, rest1) = parseId (lim, toks)
      val (port, rest2) = parsePort (lim, rest1)
    in
      ({id = id, port = port}, rest2)
    end

  fun parseAttrList (lim, toks) : A.attr_list * L.token list =
    let
      fun parseAList (ts, acc) =
        if not (isIdStart (peekKind ts)) then (List.rev acc, ts)
        else
          let
            val (k, ts1) = parseId (lim, ts)
            val ts2 =
              case ts1 of
                {kind = L.Equal, ...} :: r => r
              | _ => errTok (ts1, "expected '=' in attribute")
            val (v, ts3) = parseId (lim, ts2)
            val ts4 =
              case ts3 of
                {kind = L.Semi, ...} :: r => r
              | {kind = L.Comma, ...} :: r => r
              | _ => ts3
          in
            parseAList (ts4, {name = k, value = v} :: acc)
          end

      fun parseBlocks (ts, acc) =
        case ts of
          {kind = L.LBracket, ...} :: r =>
            let
              val (items, r1) = parseAList (r, [])
              val r2 =
                case r1 of
                  {kind = L.RBracket, ...} :: rRest => rRest
                | _ => errTok (r1, "expected ']' closing attribute list")
            in
              parseBlocks (r2, items :: acc)
            end
        | _ => (List.rev acc, ts)
    in
      parseBlocks (toks, [])
    end

  (* Explicit-stack frames for iterative subgraph / edge parsing *)
  datatype frame =
      FRoot of {
        strict : bool,
        kind : A.graph_kind,
        id : A.id option,
        revStmts : A.stmt list
      }
    | FSubgraphStmt of {
        id : A.id option,
        revStmts : A.stmt list
      }
    | FEdgeHeadSubgraph of {
        id : A.id option,
        revStmts : A.stmt list
      }
    | FEdgeRhsSubgraph of {
        head : A.edge_endpoint,
        revRest : (A.edge_op * A.edge_endpoint) list,
        chainLen : int,
        pendingOp : A.edge_op,
        id : A.id option,
        revStmts : A.stmt list
      }

  fun parseWithLimits (lim : DotLimits.limits) (src : string) : A.graph =
    let
      val () = DotLimits.validate lim
      val toks0 = L.lexWithLimits lim src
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

      fun checkEdgeOp (gKind, ts) =
        case ts of
          {kind = L.DirectedOp, span, ...} :: r =>
            (case gKind of
               A.DigraphKind => SOME (A.DirectedOp, r)
             | A.GraphKind =>
                 DotError.failAt (DotError.ParseError, "'->' is not allowed in an undirected 'graph'", span))
        | {kind = L.UndirectedOp, span, ...} :: r =>
            (case gKind of
               A.GraphKind => SOME (A.UndirectedOp, r)
             | A.DigraphKind =>
                 DotError.failAt (DotError.ParseError, "'--' is not allowed in a 'digraph'", span))
        | _ => NONE

      fun pushStmt (st : A.stmt, stack : frame list) : frame list =
        case stack of
          FRoot {strict, kind, id, revStmts} :: up =>
            FRoot {strict = strict, kind = kind, id = id, revStmts = st :: revStmts} :: up
        | FSubgraphStmt {id, revStmts} :: up =>
            FSubgraphStmt {id = id, revStmts = st :: revStmts} :: up
        | FEdgeHeadSubgraph {id, revStmts} :: up =>
            FEdgeHeadSubgraph {id = id, revStmts = st :: revStmts} :: up
        | FEdgeRhsSubgraph {head, revRest, chainLen, pendingOp, id, revStmts} :: up =>
            FEdgeRhsSubgraph {
              head = head, revRest = revRest, chainLen = chainLen,
              pendingOp = pendingOp, id = id, revStmts = st :: revStmts
            } :: up
        | [] => DotError.fail (DotError.ParseError, "internal parser stack underflow")

      (* Header: [strict] (graph | digraph) [id] '{' *)
      val (strict, toks1) =
        case toks0 of
          {kind = L.KwStrict, ...} :: r => (true, r)
        | _ => (false, toks0)
      val (kind, toks2) =
        case toks1 of
          {kind = L.KwGraph, ...} :: r => (A.GraphKind, r)
        | {kind = L.KwDigraph, ...} :: r => (A.DigraphKind, r)
        | _ => errTok (toks1, "expected 'graph' or 'digraph'")
      val (graphId, toks3) =
        if isIdStart (peekKind toks2) then
          let val (gid, r) = parseId (lim, toks2)
          in (SOME gid, r) end
        else (NONE, toks2)
      val toks4 =
        case toks3 of
          {kind = L.LBrace, ...} :: r => r
        | _ => errTok (toks3, "expected '{' after graph header")

      val initStack = [FRoot {strict = strict, kind = kind, id = graphId, revStmts = []}]

      fun finishEdge (head, revRest, ts, stack, depth) =
        let
          val (attrs, ts1) = parseAttrList (lim, ts)
          val st = A.EdgeStmt {head = head, rest = List.rev revRest, attrs = attrs}
          val ts2 = case ts1 of {kind = L.Semi, ...} :: r => r | _ => ts1
        in
          stmtLoop (ts2, pushStmt (st, stack), depth)
        end

      and parseEdgeRhs (head, revRest, chainLen, ts, stack, depth) =
        case checkEdgeOp (kind, ts) of
          NONE =>
            finishEdge (head, revRest, ts, stack, depth)
        | SOME (opKind, ts1) =>
            let
              val nextLen = chainLen + 1
              val () = DotLimits.checkChainLen (lim, nextLen)
              val () = trackEdge ()
            in
              case ts1 of
                {kind = L.KwSubgraph, ...} :: r =>
                  let
                    val (sgId, r1) =
                      if isIdStart (peekKind r) then
                        let val (gid, r') = parseId (lim, r) in (SOME gid, r') end
                      else (NONE, r)
                    val r2 =
                      case r1 of
                        {kind = L.LBrace, ...} :: rRest => rRest
                      | _ => errTok (r1, "expected '{' for subgraph edge endpoint")
                    val stack' = FEdgeRhsSubgraph {
                      head = head, revRest = revRest, chainLen = nextLen,
                      pendingOp = opKind, id = sgId, revStmts = []
                    } :: stack
                    val depth' = depth + 1
                    val () = DotLimits.checkSubgraphDepth (lim, depth')
                  in
                    stmtLoop (r2, stack', depth')
                  end
              | {kind = L.LBrace, ...} :: r =>
                  let
                    val stack' = FEdgeRhsSubgraph {
                      head = head, revRest = revRest, chainLen = nextLen,
                      pendingOp = opKind, id = NONE, revStmts = []
                    } :: stack
                    val depth' = depth + 1
                    val () = DotLimits.checkSubgraphDepth (lim, depth')
                  in
                    stmtLoop (r, stack', depth')
                  end
              | _ =>
                  let
                    val (nid, ts2) = parseNodeId (lim, ts1)
                    val () = trackNode nid
                    val ep = A.NodeEndpoint nid
                  in
                    parseEdgeRhs (head, (opKind, ep) :: revRest, nextLen, ts2, stack, depth)
                  end
            end

      and stmtLoop (ts, stack, depth) =
        case ts of
          [] => errTok (ts, "unexpected end of token stream")
        | {kind = L.Semi, ...} :: r => stmtLoop (r, stack, depth)
        | {kind = L.RBrace, ...} :: r =>
            (case stack of
               [FRoot {strict, kind, id, revStmts}] =>
                 (case r of
                    [{kind = L.Eof, ...}] =>
                      {strict = strict, kind = kind, id = id, stmts = List.rev revStmts}
                  | _ => errTok (r, "unexpected trailing tokens after closing '}'"))
             | FRoot _ :: _ => errTok (ts, "internal parser error: nested root")
             | FSubgraphStmt {id, revStmts} :: up =>
                 let
                   val sg = A.Subgraph {id = id, stmts = List.rev revStmts}
                   val depth' = depth - 1
                 in
                   case checkEdgeOp (kind, r) of
                     SOME _ =>
                       parseEdgeRhs (A.SubgraphEndpoint sg, [], 0, r, up, depth')
                   | NONE =>
                       let
                         val r1 = case r of {kind = L.Semi, ...} :: rRest => rRest | _ => r
                       in
                         stmtLoop (r1, pushStmt (A.SubgraphStmt sg, up), depth')
                       end
                 end
             | FEdgeHeadSubgraph {id, revStmts} :: up =>
                 let
                   val sg = A.Subgraph {id = id, stmts = List.rev revStmts}
                   val depth' = depth - 1
                 in
                   case checkEdgeOp (kind, r) of
                     SOME _ =>
                       parseEdgeRhs (A.SubgraphEndpoint sg, [], 0, r, up, depth')
                   | NONE =>
                       let
                         val r1 = case r of {kind = L.Semi, ...} :: rRest => rRest | _ => r
                       in
                         stmtLoop (r1, pushStmt (A.SubgraphStmt sg, up), depth')
                       end
                 end
             | FEdgeRhsSubgraph {head, revRest, chainLen, pendingOp, id, revStmts} :: up =>
                 let
                   val sg = A.Subgraph {id = id, stmts = List.rev revStmts}
                   val ep = A.SubgraphEndpoint sg
                 in
                   parseEdgeRhs (head, (pendingOp, ep) :: revRest, chainLen, r, up, depth - 1)
                 end
             | [] => errTok (ts, "unexpected '}'"))
        | {kind = L.Eof, ...} :: _ =>
            errTok (ts, "unexpected end of file (missing '}')")
        | {kind = L.KwGraph, ...} :: r =>
            let
              val (attrs, r1) =
                case r of
                  {kind = L.LBracket, ...} :: _ => parseAttrList (lim, r)
                | _ => errTok (r, "expected '[' after 'graph' attribute statement")
              val r2 = case r1 of {kind = L.Semi, ...} :: rRest => rRest | _ => r1
            in
              stmtLoop (r2, pushStmt (A.AttrStmt {target = A.GraphTarget, attrs = attrs}, stack), depth)
            end
        | {kind = L.KwNode, ...} :: r =>
            let
              val (attrs, r1) =
                case r of
                  {kind = L.LBracket, ...} :: _ => parseAttrList (lim, r)
                | _ => errTok (r, "expected '[' after 'node' attribute statement")
              val r2 = case r1 of {kind = L.Semi, ...} :: rRest => rRest | _ => r1
            in
              stmtLoop (r2, pushStmt (A.AttrStmt {target = A.NodeTarget, attrs = attrs}, stack), depth)
            end
        | {kind = L.KwEdge, ...} :: r =>
            let
              val (attrs, r1) =
                case r of
                  {kind = L.LBracket, ...} :: _ => parseAttrList (lim, r)
                | _ => errTok (r, "expected '[' after 'edge' attribute statement")
              val r2 = case r1 of {kind = L.Semi, ...} :: rRest => rRest | _ => r1
            in
              stmtLoop (r2, pushStmt (A.AttrStmt {target = A.EdgeTarget, attrs = attrs}, stack), depth)
            end
        | {kind = L.KwSubgraph, ...} :: r =>
            let
              val (sgId, r1) =
                if isIdStart (peekKind r) then
                  let val (gid, r') = parseId (lim, r) in (SOME gid, r') end
                else (NONE, r)
              val r2 =
                case r1 of
                  {kind = L.LBrace, ...} :: rRest => rRest
                | _ => errTok (r1, "expected '{' after subgraph header")
              val stack' = FSubgraphStmt {id = sgId, revStmts = []} :: stack
              val depth' = depth + 1
              val () = DotLimits.checkSubgraphDepth (lim, depth')
            in
              stmtLoop (r2, stack', depth')
            end
        | {kind = L.LBrace, ...} :: r =>
            let
              val stack' = FEdgeHeadSubgraph {id = NONE, revStmts = []} :: stack
              val depth' = depth + 1
              val () = DotLimits.checkSubgraphDepth (lim, depth')
            in
              stmtLoop (r, stack', depth')
            end
        | _ =>
            if isIdStart (peekKind ts) then
              let
                val (id1, ts1) = parseId (lim, ts)
              in
                case ts1 of
                  {kind = L.Equal, ...} :: rEq =>
                    let
                      val (v, ts2) = parseId (lim, rEq)
                      val ts3 = case ts2 of {kind = L.Semi, ...} :: rRest => rRest | _ => ts2
                    in
                      stmtLoop (ts3, pushStmt (A.GraphAttr {name = id1, value = v}, stack), depth)
                    end
                | _ =>
                    let
                      val (port, ts2) = parsePort (lim, ts1)
                      val nid = {id = id1, port = port}
                      val () = trackNode nid
                    in
                      case checkEdgeOp (kind, ts2) of
                        SOME _ =>
                          parseEdgeRhs (A.NodeEndpoint nid, [], 0, ts2, stack, depth)
                      | NONE =>
                          let
                            val (attrs, ts3) = parseAttrList (lim, ts2)
                            val ts4 = case ts3 of {kind = L.Semi, ...} :: rRest => rRest | _ => ts3
                          in
                            stmtLoop (ts4, pushStmt (A.NodeStmt {node = nid, attrs = attrs}, stack), depth)
                          end
                    end
              end
            else
              errTok (ts, "unexpected token '" ^ L.tokenToString (peekKind ts) ^ "' in statement")
    in
      stmtLoop (toks4, initStack, 0)
    end

  fun parse src = parseWithLimits DotLimits.defaultLimits src
end
