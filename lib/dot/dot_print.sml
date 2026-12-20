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
                  (CharBuf.pushChar (buf, #"\\");
                   CharBuf.pushChar (buf, String.sub (s, i + 1));
                   go (i + 2))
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
            val pPart = case pid of SOME p => ":" ^ formatId p | NONE => ""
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

  fun docStmt (opts : options) (st : A.stmt) : unit P.doc =
    let
      val compact = #compact opts
      val ind = #indent opts
    in
      case st of
        A.NodeStmt {node, attrs} =>
          P.concat [P.text (formatNodeId node), docAttrList compact attrs, P.text ";"]
      | A.EdgeStmt {head, rest, attrs} =>
          let
            val opDoc = if compact then docEdgeOpCompact else docEdgeOp
            val rhsDocs =
              List.concat
                (List.map (fn (opk, ep) => [opDoc opk, docEndpoint opts ep]) rest)
          in
            P.concat (docEndpoint opts head :: rhsDocs @ [docAttrList compact attrs, P.text ";"])
          end
      | A.AttrStmt {target, attrs} =>
          let
            val kw =
              case target of
                A.GraphTarget => "graph"
              | A.NodeTarget => "node"
              | A.EdgeTarget => "edge"
          in
            P.concat [P.text kw, docAttrList compact attrs, P.text ";"]
          end
      | A.GraphAttr a =>
          P.concat [docAttr a, P.text ";"]
      | A.SubgraphStmt sg => docSubgraph opts sg
    end

  and docEndpoint opts (A.NodeEndpoint nid) = P.text (formatNodeId nid)
    | docEndpoint opts (A.SubgraphEndpoint sg) = docSubgraph opts sg

  and docSubgraph (opts : options) (A.Subgraph {id, stmts}) : unit P.doc =
    let
      val compact = #compact opts
      val ind = #indent opts
      val hdr =
        case id of
          NONE => P.text "{"
        | SOME gid => P.concat [P.text "subgraph ", P.text (formatId gid), P.text (if compact then " {" else " {")]
      val body =
        case stmts of
          [] => P.empty
        | _ =>
            if compact then
              P.concat (List.map (docStmt opts) stmts)
            else
              P.nest ind (P.concat (List.map (fn s => P.concat [P.hardline, docStmt opts s]) stmts))
      val close =
        if compact orelse List.null stmts then P.text "}"
        else P.concat [P.hardline, P.text "}"]
    in
      P.concat [hdr, body, close]
    end

  fun toPretty (opts : options) (g : A.graph) : unit P.doc =
    let
      val compact = #compact opts
      val ind = #indent opts
      val strictDoc = if #strict g then P.text "strict " else P.empty
      val kindDoc = P.text (case #kind g of A.GraphKind => "graph" | A.DigraphKind => "digraph")
      val idDoc =
        case #id g of
          NONE => P.empty
        | SOME gid => P.concat [P.text " ", P.text (formatId gid)]
      val openDoc = P.text " {"
      val stmts = #stmts g
      val bodyDoc =
        case stmts of
          [] => P.empty
        | _ =>
            if compact then
              P.concat (List.map (docStmt opts) stmts)
            else
              P.nest ind (P.concat (List.map (fn s => P.concat [P.hardline, docStmt opts s]) stmts))
      val closeDoc =
        if compact then P.text "}"
        else if List.null stmts then P.text "}"
        else P.concat [P.hardline, P.text "}"]
      val trail = if compact then P.empty else P.hardline
    in
      P.concat [strictDoc, kindDoc, idDoc, openDoc, bodyDoc, closeDoc, trail]
    end

  fun toStringWith opts g = P.render (#width opts) (toPretty opts g)
  fun toString g = toStringWith defaultOptions g
  fun toCompactString g = toStringWith compactOptions g
end
