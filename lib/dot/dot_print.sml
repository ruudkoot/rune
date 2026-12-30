(* Pretty-printer and compact formatter for Graphviz `DotAst.graph` values.

   Implements: DOT_PRINT *)
structure DotPrint :> DOT_PRINT =
struct
  structure A = DotAst
  structure P = Pretty

  type options = {
    indent : int,
    width : int,
    compact : bool
  }

  val defaultOptions : options = {indent = 2, width = 100, compact = false}
  val compactOptions : options = {indent = 0, width = 1000000, compact = true}

  fun isDotKeyword (s : string) : bool =
    case Ascii.toLower s of
      "strict" => true
    | "graph" => true
    | "digraph" => true
    | "node" => true
    | "edge" => true
    | "subgraph" => true
    | _ => false

  fun isBareIdent (s : string) : bool =
    let
      val n = String.size s
      fun okStart c = Ascii.isAlpha c orelse c = #"_" orelse Char.ord c >= 128
      fun okCont c = Ascii.isAlphaNum c orelse c = #"_" orelse Char.ord c >= 128
      fun loop i = i >= n orelse (okCont (String.sub (s, i)) andalso loop (i + 1))
    in
      n > 0 andalso not (isDotKeyword s) andalso okStart (String.sub (s, 0)) andalso loop 1
    end

  fun isBareNumeral (s : string) : bool =
    let
      val n = String.size s
      fun allDigits i = i < n andalso Ascii.isDigit (String.sub (s, i)) andalso restDigits (i + 1)
      and restDigits i =
        if i >= n then true
        else if Ascii.isDigit (String.sub (s, i)) then restDigits (i + 1)
        else false
      fun scanUnsigned i =
        if i >= n then false
        else if String.sub (s, i) = #"." then allDigits (i + 1)
        else if Ascii.isDigit (String.sub (s, i)) then
          let
            fun digits j =
              if j >= n then true
              else if Ascii.isDigit (String.sub (s, j)) then digits (j + 1)
              else if String.sub (s, j) = #"." then restDigits (j + 1)
              else false
          in digits (i + 1) end
        else false
    in
      n > 0 andalso (if String.sub (s, 0) = #"-" then scanUnsigned 1 else scanUnsigned 0)
    end

  fun escapeText (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun go i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            case c of
              #"\\" => CharBuf.pushString (buf, "\\\\")
            | #"\"" => CharBuf.pushString (buf, "\\\"")
            | #"\n" => CharBuf.pushString (buf, "\\n")
            | #"\r" => CharBuf.pushString (buf, "\\r")
            | #"\t" => CharBuf.pushString (buf, "\\t")
            | _ => CharBuf.pushChar (buf, c);
            go (i + 1)
          end
    in
      go 0
    end

  fun quotedText s = A.Quoted (escapeText s)

  fun formatQuotedBody (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun go i =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            case c of
              #"\"" => (CharBuf.pushString (buf, "\\\""); go (i + 1))
            | #"\n" => (CharBuf.pushString (buf, "\\n"); go (i + 1))
            | #"\r" => (CharBuf.pushString (buf, "\\r"); go (i + 1))
            | #"\t" => (CharBuf.pushString (buf, "\\t"); go (i + 1))
            | #"\\" =>
                if i + 1 >= n then
                  (CharBuf.pushString (buf, "\\\\"); go (i + 1))
                else
                  let val nextC = String.sub (s, i + 1)
                  in
                    if nextC = #"\\" then
                      (CharBuf.pushString (buf, "\\\\"); go (i + 2))
                    else if nextC = #"\"" orelse nextC = #"\n" orelse nextC = #"\r" orelse nextC = #"\t" then
                      (CharBuf.pushString (buf, "\\\\"); go (i + 1))
                    else
                      (CharBuf.pushChar (buf, #"\\");
                       CharBuf.pushChar (buf, nextC);
                       go (i + 2))
                  end
            | _ => (CharBuf.pushChar (buf, c); go (i + 1))
          end
    in
      go 0
    end

  fun formatId (id : A.id) : string =
    case id of
      A.Ident s =>
        if isBareIdent s then s else "\"" ^ escapeText s ^ "\""
    | A.Numeral s =>
        if isBareNumeral s then s else "\"" ^ escapeText s ^ "\""
    | A.Quoted s => "\"" ^ formatQuotedBody s ^ "\""
    | A.Html s => "<" ^ s ^ ">"

  fun formatNodeId ({id, port} : A.node_id) : string =
    let
      val base = formatId id
    in
      case port of
        NONE => base
      | SOME {id = pid, compass} =>
          let
            val pPart =
              case (pid, compass) of
                (SOME (A.Ident s), NONE) =>
                  if Option.isSome (A.compassFromString s) then ":\"" ^ escapeText s ^ "\""
                  else ":" ^ formatId (A.Ident s)
              | (SOME p, _) => ":" ^ formatId p
              | (NONE, _) => ""
            val cPart = case compass of SOME c => ":" ^ A.compassToString c | NONE => ""
          in
            base ^ pPart ^ cPart
          end
    end

  fun docAttr ({name, value} : A.attr) : unit P.doc =
    P.concat [P.text (formatId name), P.text "=", P.text (formatId value)]

  fun docAttrBlock (compact : bool) (attrs : A.attr list) : unit P.doc =
    let
      val sep = if compact then P.text "," else P.concat [P.text ",", P.line]
      fun join [] = []
        | join [x] = [docAttr x]
        | join (x :: xs) = docAttr x :: sep :: join xs
    in
      if compact then
        P.concat (P.text "[" :: join attrs @ [P.text "]"])
      else
        P.group (P.concat [P.text "[", P.align (P.concat (join attrs)), P.text "]"])
    end

  fun docAttrList (compact : bool) (al : A.attr_list) : unit P.doc =
    case al of
      [] => P.empty
    | _ =>
        let
          val lead = if compact then P.empty else P.text " "
          val blocks = List.map (docAttrBlock compact) al
        in
          P.concat (lead :: blocks)
        end

  fun docEdgeOp A.DirectedOp = P.text " -> "
    | docEdgeOp A.UndirectedOp = P.text " -- "

  fun docEdgeOpCompact A.DirectedOp = P.text "->"
    | docEdgeOpCompact A.UndirectedOp = P.text "--"

  datatype pframe =
      PSubgraph of {id : A.id option, doneRev : unit P.doc list, pending : A.stmt list}
    | PEdgeHead of {rest : (A.edge_op * A.edge_endpoint) list, attrs : A.attr_list}
    | PEdgeRest of {doneRev : unit P.doc list, pending : (A.edge_op * A.edge_endpoint) list, attrs : A.attr_list}
    | PRoot of {strict : bool, kind : A.graph_kind, id : A.id option, doneRev : unit P.doc list, pending : A.stmt list}

  fun toPretty (opts : options) (g : A.graph) : unit P.doc =
    let
      val compact = #compact opts
      val ind = Int.max (0, #indent opts)
      val opDoc = if compact then docEdgeOpCompact else docEdgeOp

      fun mkBodyDoc (stmtDocs : unit P.doc list) : unit P.doc =
        case stmtDocs of
          [] => P.empty
        | _ =>
            if compact then P.concat stmtDocs
            else P.nest ind (P.concat (List.map (fn d => P.concat [P.hardline, d]) stmtDocs))

      fun mkSubgraphDoc (id : A.id option, stmtDocs : unit P.doc list) : unit P.doc =
        let
          val hdr =
            case id of
              NONE => P.text "{"
            | SOME gid => P.concat [P.text "subgraph ", P.text (formatId gid), P.text " {"]
          val close =
            if compact orelse List.null stmtDocs then P.text "}"
            else P.concat [P.hardline, P.text "}"]
        in
          P.concat [hdr, mkBodyDoc stmtDocs, close]
        end

      fun mkRootDoc (strict : bool, kind : A.graph_kind, id : A.id option, stmtDocs : unit P.doc list) : unit P.doc =
        let
          val strictDoc = if strict then P.text "strict " else P.empty
          val kindDoc = P.text (case kind of A.GraphKind => "graph" | A.DigraphKind => "digraph")
          val idDoc =
            case id of
              NONE => P.empty
            | SOME gid => P.concat [P.text " ", P.text (formatId gid)]
          val closeDoc =
            if compact orelse List.null stmtDocs then P.text "}"
            else P.concat [P.hardline, P.text "}"]
          val trail = if compact then P.empty else P.hardline
        in
          P.concat [strictDoc, kindDoc, idDoc, P.text " {", mkBodyDoc stmtDocs, closeDoc, trail]
        end

      fun enterSubgraph (id, stmts, frames) =
        case stmts of
          [] => apply (mkSubgraphDoc (id, []), frames)
        | s :: more => evalStmt (s, PSubgraph {id = id, doneRev = [], pending = more} :: frames)

      and evalStmt (st : A.stmt, frames : pframe list) : unit P.doc =
        case st of
          A.NodeStmt {node, attrs} =>
            apply (P.concat [P.text (formatNodeId node), docAttrList compact attrs, P.text ";"], frames)
        | A.EdgeStmt {head, rest, attrs} =>
            (case head of
               A.NodeEndpoint nid =>
                 stepEdgeRest ([P.text (formatNodeId nid)], rest, attrs, frames)
             | A.SubgraphEndpoint (A.Subgraph {id, stmts}) =>
                 enterSubgraph (id, stmts, PEdgeHead {rest = rest, attrs = attrs} :: frames))
        | A.AttrStmt {target, attrs} =>
            let
              val kw =
                case target of
                  A.GraphTarget => "graph"
                | A.NodeTarget => "node"
                | A.EdgeTarget => "edge"
            in
              apply (P.concat [P.text kw, docAttrList compact attrs, P.text ";"], frames)
            end
        | A.GraphAttr a =>
            apply (P.concat [docAttr a, P.text ";"], frames)
        | A.SubgraphStmt (A.Subgraph {id, stmts}) =>
            enterSubgraph (id, stmts, frames)

      and stepEdgeRest (doneRev, pending, attrs, frames) =
        case pending of
          [] =>
            apply (P.concat (List.rev doneRev @ [docAttrList compact attrs, P.text ";"]), frames)
        | (opk, A.NodeEndpoint nid) :: more =>
            stepEdgeRest (P.text (formatNodeId nid) :: opDoc opk :: doneRev, more, attrs, frames)
        | (opk, A.SubgraphEndpoint (A.Subgraph {id, stmts})) :: more =>
            enterSubgraph (id, stmts, PEdgeRest {doneRev = opDoc opk :: doneRev, pending = more, attrs = attrs} :: frames)

      and apply (doc : unit P.doc, frames : pframe list) : unit P.doc =
        case frames of
          [] => doc
        | PSubgraph {id, doneRev, pending = []} :: up =>
            apply (mkSubgraphDoc (id, List.rev (doc :: doneRev)), up)
        | PSubgraph {id, doneRev, pending = s :: more} :: up =>
            evalStmt (s, PSubgraph {id = id, doneRev = doc :: doneRev, pending = more} :: up)
        | PEdgeHead {rest, attrs} :: up =>
            stepEdgeRest ([doc], rest, attrs, up)
        | PEdgeRest {doneRev, pending, attrs} :: up =>
            stepEdgeRest (doc :: doneRev, pending, attrs, up)
        | PRoot {strict, kind, id, doneRev, pending = []} :: up =>
            apply (mkRootDoc (strict, kind, id, List.rev (doc :: doneRev)), up)
        | PRoot {strict, kind, id, doneRev, pending = s :: more} :: up =>
            evalStmt (s, PRoot {strict = strict, kind = kind, id = id, doneRev = doc :: doneRev, pending = more} :: up)
    in
      case #stmts g of
        [] => mkRootDoc (#strict g, #kind g, #id g, [])
      | s :: more =>
          evalStmt (s, [PRoot {strict = #strict g, kind = #kind g, id = #id g, doneRev = [], pending = more}])
    end

  fun toStringWith opts g = P.render (Int.max (0, #width opts)) (toPretty opts g)
  fun toString g = toStringWith defaultOptions g
  fun toCompactString g = toStringWith compactOptions g
end
