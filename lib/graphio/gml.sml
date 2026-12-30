(* GML (Graph Modeling Language) iterative depth-capped lexer, parser, AST,
   `lib/pretty` serializer, and `Graph.t` converter.

   Implements: GML *)
structure Gml :> GML =
struct
  datatype value =
      GmlInt of IntInf.int
    | GmlReal of real
    | GmlString of string
    | GmlList of (string * value) list

  type document = (string * value) list

  type node_payload = {
    gmlId : IntInf.int,
    label : string option,
    attrs : (string * value) list
  }

  type edge_payload = {
    label : string option,
    attrs : (string * value) list
  }

  datatype token =
      TokLBracket
    | TokRBracket
    | TokKey of string
    | TokInt of IntInf.int
    | TokReal of real
    | TokString of string

  fun failSynAt (msg, p) = GraphIoError.failAt (GraphIoError.SyntaxError, "GML", msg, p)
  fun failSyn msg = GraphIoError.fail (GraphIoError.SyntaxError, "GML", msg)
  fun failVal msg = GraphIoError.fail (GraphIoError.ValidationError, "GML", msg)

  fun isKeyStart c =
    (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z") orelse c = #"_"

  fun isKeyChar c =
    isKeyStart c orelse (c >= #"0" andalso c <= #"9")

  fun isValidKey (k : string) : bool =
    size k > 0 andalso isKeyStart (String.sub (k, 0)) andalso CharVector.all isKeyChar k

  fun isStrictIntLexeme (s : string) : bool =
    let val n = size s
    in
      if n = 0 orelse n > 1024 then false
      else
        let
          val c0 = String.sub (s, 0)
          val i0 = if c0 = #"+" orelse c0 = #"-" then 1 else 0
          fun allDigits i =
            if i >= n then true
            else Char.isDigit (String.sub (s, i)) andalso allDigits (i + 1)
        in
          i0 < n andalso allDigits i0
        end
    end

  fun isStrictRealLexeme (s : string) : bool =
    let val n = size s
    in
      if n = 0 orelse n > 1024 then false
      else
        let
          val c0 = String.sub (s, 0)
          val i0 = if c0 = #"+" orelse c0 = #"-" then 1 else 0
          fun skipDigits i =
            if i < n andalso Char.isDigit (String.sub (s, i)) then skipDigits (i + 1) else i
          val i1 = skipDigits i0
          val hasIntDigits = i1 > i0
          val (i2, hasFracDigits) =
            if i1 < n andalso String.sub (s, i1) = #"." then
              let val j = skipDigits (i1 + 1)
              in (j, j > i1 + 1) end
            else (i1, false)
        in
          if not (hasIntDigits orelse hasFracDigits) then false
          else if i2 = n then true
          else
            let val ce = String.sub (s, i2)
            in
              if ce = #"e" orelse ce = #"E" then
                let
                  val e0 = i2 + 1
                  val e1 =
                    if e0 < n andalso (String.sub (s, e0) = #"+" orelse String.sub (s, e0) = #"-") then e0 + 1
                    else e0
                  val e2 = skipDigits e1
                in
                  e2 > e1 andalso e2 = n
                end
              else false
            end
        end
    end

  fun normRealForSml (s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new (n + 2)
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            (if c = #"-" then CharBuf.pushChar (buf, #"~")
             else if c = #"+" then ()
             else CharBuf.pushChar (buf, c));
            loop (i + 1)
          end
    in
      loop 0;
      CharBuf.toString buf
    end

  fun advancePos (p : SourcePos.pos, c : char) : SourcePos.pos =
    if c = #"\n" then
      {byteOffset = #byteOffset p + IntInf.fromInt 1, bitOffset = 0, line = #line p + 1, column = 1}
    else
      {byteOffset = #byteOffset p + IntInf.fromInt 1, bitOffset = 0, line = #line p, column = #column p + 1}

  fun decodeEntity (ent : string) : string option =
    if ent = "quot" then SOME "\""
    else if ent = "amp" then SOME "&"
    else if ent = "lt" then SOME "<"
    else if ent = "gt" then SOME ">"
    else if ent = "apos" then SOME "'"
    else if size ent >= 2 andalso String.sub (ent, 0) = #"#" then
      let
        val cpOpt =
          if size ent >= 3 andalso (String.sub (ent, 1) = #"x" orelse String.sub (ent, 1) = #"X") then
            let
              val hex = String.extract (ent, 2, NONE)
              fun parseHex (i, acc) =
                if i >= size hex then SOME acc
                else
                  let
                    val c = String.sub (hex, i)
                    val dOpt =
                      if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
                      else if c >= #"a" andalso c <= #"f" then SOME (10 + Char.ord c - Char.ord #"a")
                      else if c >= #"A" andalso c <= #"F" then SOME (10 + Char.ord c - Char.ord #"A")
                      else NONE
                  in
                    case dOpt of
                      NONE => NONE
                    | SOME d =>
                        let val next = acc * 16 + d
                        in if next > 0x10FFFF then NONE else parseHex (i + 1, next) end
                  end
            in
              if size hex = 0 then NONE else parseHex (0, 0)
            end
          else
            let
              val dec = String.extract (ent, 1, NONE)
              fun parseDec (i, acc) =
                if i >= size dec then SOME acc
                else
                  let val c = String.sub (dec, i)
                  in
                    if Char.isDigit c then
                      let val next = acc * 10 + (Char.ord c - Char.ord #"0")
                      in if next > 0x10FFFF then NONE else parseDec (i + 1, next) end
                    else NONE
                  end
            in
              if size dec = 0 then NONE else parseDec (0, 0)
            end
      in
        case cpOpt of
          SOME cp => if Utf8.isScalar cp then SOME (Utf8.encode cp) else NONE
        | NONE => NONE
      end
    else NONE

  fun lexNext (s : string, n : int, idx : int, pos : SourcePos.pos) : (token * int * SourcePos.pos) option =
    let
      fun skipWS (i, p) =
        if i >= n then (i, p)
        else
          let val c = String.sub (s, i)
          in
            if c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n" then
              skipWS (i + 1, advancePos (p, c))
            else if c = #"#" then
              let
                fun skipLine (j, q) =
                  if j >= n then (j, q)
                  else
                    let val ch = String.sub (s, j)
                    in
                      if ch = #"\n" orelse ch = #"\r" then skipWS (j + 1, advancePos (q, ch))
                      else skipLine (j + 1, advancePos (q, ch))
                    end
              in
                skipLine (i + 1, advancePos (p, c))
              end
            else (i, p)
          end
      val (i0, p0) = skipWS (idx, pos)
    in
      if i0 >= n then NONE
      else
        let val c0 = String.sub (s, i0)
        in
          if c0 = #"[" then SOME (TokLBracket, i0 + 1, advancePos (p0, c0))
          else if c0 = #"]" then SOME (TokRBracket, i0 + 1, advancePos (p0, c0))
          else if c0 = #"\"" then
            let
              val buf = CharBuf.new 32
              fun scanStr (j, p) =
                if j >= n then failSynAt ("unterminated string literal", p0)
                else
                  let val ch = String.sub (s, j)
                  in
                    if ch = #"\"" then
                      SOME (TokString (CharBuf.toString buf), j + 1, advancePos (p, ch))
                    else if ch = #"\\" then
                      if j + 1 >= n then failSynAt ("unterminated escape in string", p)
                      else
                        let
                          val esc = String.sub (s, j + 1)
                          val decoded =
                            case esc of
                              #"n" => #"\n"
                            | #"r" => #"\r"
                            | #"t" => #"\t"
                            | #"\"" => #"\""
                            | #"\\" => #"\\"
                            | _ => esc
                          val p1 = advancePos (advancePos (p, ch), esc)
                        in
                          CharBuf.pushChar (buf, decoded);
                          scanStr (j + 2, p1)
                        end
                    else if ch = #"&" then
                      let
                        fun findSemi k =
                          if k >= n orelse k - j > 16 then NONE
                          else if String.sub (s, k) = #";" then SOME k
                          else if String.sub (s, k) = #"\"" orelse String.sub (s, k) = #"&" then NONE
                          else findSemi (k + 1)
                      in
                        case findSemi (j + 1) of
                          SOME semi =>
                            let val ent = String.substring (s, j + 1, semi - j - 1)
                            in
                              case decodeEntity ent of
                                SOME rep =>
                                  let
                                    fun adv (k, q) =
                                      if k > semi then q else adv (k + 1, advancePos (q, String.sub (s, k)))
                                  in
                                    CharBuf.pushString (buf, rep);
                                    scanStr (semi + 1, adv (j, p))
                                  end
                              | NONE =>
                                  (CharBuf.pushChar (buf, ch);
                                   scanStr (j + 1, advancePos (p, ch)))
                            end
                        | NONE =>
                            (CharBuf.pushChar (buf, ch);
                             scanStr (j + 1, advancePos (p, ch)))
                      end
                    else
                      (CharBuf.pushChar (buf, ch);
                       scanStr (j + 1, advancePos (p, ch)))
                  end
            in
              scanStr (i0 + 1, advancePos (p0, c0))
            end
          else if isKeyStart c0 then
            let
              fun scanKey (j, p) =
                if j < n andalso isKeyChar (String.sub (s, j)) then
                  scanKey (j + 1, advancePos (p, String.sub (s, j)))
                else (j, p)
              val (j1, p1) = scanKey (i0 + 1, advancePos (p0, c0))
            in
              SOME (TokKey (String.substring (s, i0, j1 - i0)), j1, p1)
            end
          else if Char.isDigit c0 orelse c0 = #"-" orelse c0 = #"+" orelse c0 = #"." then
            let
              fun isNumChar ch =
                Char.isDigit ch orelse ch = #"." orelse ch = #"e" orelse ch = #"E"
                orelse ch = #"+" orelse ch = #"-"
              fun scanNum (j, p, isFloat) =
                if j < n andalso isNumChar (String.sub (s, j)) then
                  let
                    val ch = String.sub (s, j)
                    val fl = isFloat orelse ch = #"." orelse ch = #"e" orelse ch = #"E"
                  in
                    scanNum (j + 1, advancePos (p, ch), fl)
                  end
                else (j, p, isFloat)
              val (j1, p1, isFloat) = scanNum (i0 + 1, advancePos (p0, c0), c0 = #".")
              val lexeme = String.substring (s, i0, j1 - i0)
            in
              if isFloat then
                if not (isStrictRealLexeme lexeme) then
                  failSynAt ("invalid real literal: " ^ lexeme, p0)
                else
                  case Real.fromString (normRealForSml lexeme) of
                    SOME x =>
                      if Real.isFinite x then SOME (TokReal x, j1, p1)
                      else failSynAt ("non-finite real literal: " ^ lexeme, p0)
                  | NONE => failSynAt ("invalid real literal: " ^ lexeme, p0)
              else
                if not (isStrictIntLexeme lexeme) then
                  failSynAt ("invalid integer literal: " ^ lexeme, p0)
                else
                  let
                    val smlInt =
                      if String.sub (lexeme, 0) = #"+" then String.extract (lexeme, 1, NONE)
                      else if String.sub (lexeme, 0) = #"-" then "~" ^ String.extract (lexeme, 1, NONE)
                      else lexeme
                  in
                    case IntInf.fromString smlInt of
                      SOME v => SOME (TokInt v, j1, p1)
                    | NONE => failSynAt ("invalid integer literal: " ^ lexeme, p0)
                  end
            end
          else
            failSynAt ("unexpected character '" ^ Char.toString c0 ^ "'", p0)
        end
    end

  fun decodeWith (lim : GraphIoLimits.limits) (text : string) : document =
    let
      val () = GraphIoLimits.validate lim
      val () = GraphIoLimits.checkBytes (lim, size text)
      val n = size text
      val attrCount = ref 0
      fun countAttr p =
        (attrCount := !attrCount + 1;
         if !attrCount > #maxAttrCount lim then
           GraphIoError.failAt (GraphIoError.LimitExceeded, "GML",
             "attribute count exceeds maxAttrCount", p)
         else ())

      (* Explicit iterative stack: each frame is (pendingKeyOpt, revItems). *)
      fun parseLoop (idx : int, pos : SourcePos.pos, stack : (string * (string * value) list) list, cur : (string * value) list, depth : int) : document =
        case lexNext (text, n, idx, pos) of
          NONE =>
            (case stack of
               [] => List.rev cur
             | _ => failSynAt ("unclosed '[' list in GML input", pos))
        | SOME (TokRBracket, idx1, pos1) =>
            (case stack of
               [] => failSynAt ("unexpected ']' without matching '['", pos)
             | (key, parentCur) :: rest =>
                 let val closed = (key, GmlList (List.rev cur))
                 in parseLoop (idx1, pos1, rest, closed :: parentCur, depth - 1) end)
        | SOME (TokKey k, idx1, pos1) =>
            (countAttr pos;
             case lexNext (text, n, idx1, pos1) of
               NONE => failSynAt ("expected value after key '" ^ k ^ "'", pos1)
             | SOME (TokLBracket, idx2, pos2) =>
                 let val d1 = depth + 1
                 in
                   GraphIoLimits.checkDepth (lim, d1);
                   parseLoop (idx2, pos2, (k, cur) :: stack, [], d1)
                 end
             | SOME (TokInt v, idx2, pos2) =>
                 parseLoop (idx2, pos2, stack, (k, GmlInt v) :: cur, depth)
             | SOME (TokReal v, idx2, pos2) =>
                 parseLoop (idx2, pos2, stack, (k, GmlReal v) :: cur, depth)
             | SOME (TokString v, idx2, pos2) =>
                 parseLoop (idx2, pos2, stack, (k, GmlString v) :: cur, depth)
             | SOME (TokRBracket, _, _) =>
                 failSynAt ("expected value after key '" ^ k ^ "', got ']'", pos1)
             | SOME (TokKey k2, _, _) =>
                 failSynAt ("expected value after key '" ^ k ^ "', got key '" ^ k2 ^ "'", pos1))
        | SOME (_, _, _) =>
            failSynAt ("expected GML key or ']'", pos)
    in
      parseLoop (0, SourcePos.start, [], [], 0)
    end

  fun decode text = decodeWith GraphIoLimits.defaultLimits text

  fun decodeFile (lim : GraphIoLimits.limits) (path : string) : document =
    let
      val () = GraphIoLimits.validate lim
      val text =
        FileIo.readTextBounded (IntInf.fromInt (#maxXmlBytes lim), path)
        handle FileIo.FileTooLarge {limit, ...} =>
          GraphIoError.fail (GraphIoError.LimitExceeded, "GML",
            "file size exceeds cap " ^ IntInf.toString limit)
        | IO.Io {name, ...} =>
          GraphIoError.fail (GraphIoError.IoError, "GML", "failed to read " ^ name)
    in
      decodeWith lim text
    end

  (* ---- Pretty Printing ---- *)

  fun escapeGmlString (s : string) : string =
    let
      val buf = CharBuf.new (size s + 4)
      val () = CharBuf.pushChar (buf, #"\"")
      fun loop i =
        if i >= size s then ()
        else
          let val c = String.sub (s, i)
          in
            (case c of
               #"\"" => CharBuf.pushString (buf, "&quot;")
             | #"&" => CharBuf.pushString (buf, "&amp;")
             | #"\\" => CharBuf.pushString (buf, "\\\\")
             | #"\n" => CharBuf.pushString (buf, "\\n")
             | #"\r" => CharBuf.pushString (buf, "\\r")
             | #"\t" => CharBuf.pushString (buf, "\\t")
             | _ => CharBuf.pushChar (buf, c));
            loop (i + 1)
          end
      val () = loop 0
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  fun formatIntInf (v : IntInf.int) : string =
    if v < IntInf.fromInt 0 then "-" ^ IntInf.toString (IntInf.~ v)
    else IntInf.toString v

  fun formatReal (x : real) : string =
    if not (Real.isFinite x) then failVal "cannot serialize non-finite real in GML"
    else
      let
        val raw = Real.toString x
        val ascii = String.translate (fn #"~" => "-" | c => String.str c) raw
      in
        if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") ascii then ascii
        else ascii ^ ".0"
      end

  fun kvToDoc (k : string, v : value) : unit Pretty.doc =
    let
      val () =
        if isValidKey k then ()
        else failVal ("invalid GML key identifier: '" ^ k ^ "'")
    in
      case v of
        GmlInt n => Pretty.concat [Pretty.text k, Pretty.text " ", Pretty.text (formatIntInf n)]
      | GmlReal r => Pretty.concat [Pretty.text k, Pretty.text " ", Pretty.text (formatReal r)]
      | GmlString s => Pretty.concat [Pretty.text k, Pretty.text " ", Pretty.text (escapeGmlString s)]
      | GmlList [] => Pretty.concat [Pretty.text k, Pretty.text " []"]
      | GmlList kvs =>
          let
            val body =
              Pretty.concat (List.map (fn item => Pretty.concat [Pretty.hardline, kvToDoc item]) kvs)
          in
            Pretty.concat [
              Pretty.text k, Pretty.text " [",
              Pretty.nest 2 body,
              Pretty.hardline,
              Pretty.text "]"
            ]
          end
    end

  fun toDoc (doc : document) : unit Pretty.doc =
    let
      fun join [] = []
        | join [x] = [kvToDoc x]
        | join (x :: xs) = kvToDoc x :: Pretty.hardline :: join xs
    in
      Pretty.concat (join doc)
    end

  fun encodePretty width doc = Pretty.render width (toDoc doc) ^ "\n"
  fun encode doc = encodePretty 80 doc

  fun encodeFile path doc =
    FileIo.writeTextAtomic (path, encode doc)
    handle IO.Io {name, ...} =>
      GraphIoError.fail (GraphIoError.IoError, "GML", "failed to write " ^ name)

  (* ---- AST Helpers ---- *)

  fun findAttr (key : string, kvs : (string * value) list) : value option =
    case List.find (fn (k, _) => k = key) kvs of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun findInt (key, kvs) =
    case findAttr (key, kvs) of
      SOME (GmlInt n) => SOME n
    | _ => NONE

  fun findReal (key, kvs) =
    case findAttr (key, kvs) of
      SOME (GmlReal r) => SOME r
    | SOME (GmlInt n) => SOME (Real.fromLargeInt n)
    | _ => NONE

  fun findString (key, kvs) =
    case findAttr (key, kvs) of
      SOME (GmlString s) => SOME s
    | _ => NONE

  fun findList (key, kvs) =
    case findAttr (key, kvs) of
      SOME (GmlList xs) => SOME xs
    | _ => NONE

  (* ---- Graph Conversion ---- *)

  fun toGraphWithLimits (lim : GraphIoLimits.limits) (doc : document) =
    let
      val () = GraphIoLimits.validate lim
      val graphEntries =
        case findList ("graph", doc) of
          SOME xs => xs
        | NONE => failVal "GML document missing top-level 'graph [ ... ]' block"

      val isDirected =
        case findInt ("directed", graphEntries) of
          SOME n => n <> IntInf.fromInt 0
        | NONE => false

      val dirMode = if isDirected then GraphCsr.Directed else GraphCsr.Undirected

      val idMap : int StringTable.table = StringTable.new 64
      val nodesAcc = DynArray.new (32, {gmlId = IntInf.fromInt 0, label = NONE, attrs = []} : node_payload)
      val nodeIdsAcc = DynArray.new (32, (IntInf.fromInt 0, 0))
      val rawEdges = DynArray.new (32, (IntInf.fromInt 0, IntInf.fromInt 0, {label = NONE, attrs = []} : edge_payload))
      val graphAttrsAcc = ref ([] : (string * value) list)

      fun collectEntry ("node", GmlList attrs) =
            let
              val gid =
                case findInt ("id", attrs) of
                  SOME n => n
                | NONE => failVal "GML node missing integer 'id'"
              val key = formatIntInf gid
              val () =
                case StringTable.find (idMap, key) of
                  SOME _ => failVal ("duplicate GML node id: " ^ key)
                | NONE => ()
              val uid = DynArray.length nodesAcc
              val () = GraphIoLimits.checkNodes (lim, uid + 1)
              val () = StringTable.insert (idMap, key, uid)
              val lbl = findString ("label", attrs)
              val extra = List.filter (fn (k, _) => k <> "id" andalso k <> "label") attrs
            in
              DynArray.push (nodesAcc, {gmlId = gid, label = lbl, attrs = extra});
              DynArray.push (nodeIdsAcc, (gid, uid))
            end
        | collectEntry ("node", _) = failVal "GML 'node' entry must be a list"
        | collectEntry ("edge", GmlList attrs) =
            let
              val src =
                case findInt ("source", attrs) of
                  SOME n => n
                | NONE => failVal "GML edge missing integer 'source'"
              val dst =
                case findInt ("target", attrs) of
                  SOME n => n
                | NONE => failVal "GML edge missing integer 'target'"
              val () = GraphIoLimits.checkEdges (lim, DynArray.length rawEdges + 1)
              val lbl = findString ("label", attrs)
              val extra = List.filter (fn (k, _) => k <> "source" andalso k <> "target" andalso k <> "label") attrs
            in
              DynArray.push (rawEdges, (src, dst, {label = lbl, attrs = extra}))
            end
        | collectEntry ("edge", _) = failVal "GML 'edge' entry must be a list"
        | collectEntry ("directed", _) = ()
        | collectEntry kv = graphAttrsAcc := kv :: !graphAttrsAcc

      val () = List.app collectEntry graphEntries

      val edgesList =
        DynArray.foldr (fn ((src, dst, payload), acc) =>
          let
            val sk = formatIntInf src
            val dk = formatIntInf dst
            val u =
              case StringTable.find (idMap, sk) of
                SOME i => i
              | NONE => failVal ("GML edge references unknown source id: " ^ sk)
            val v =
              case StringTable.find (idMap, dk) of
                SOME i => i
              | NONE => failVal ("GML edge references unknown target id: " ^ dk)
          in
            (u, v, payload) :: acc
          end) [] rawEdges

      val graph =
        Graph.fromEdgesWithLimits (GraphIoLimits.toGraphLimits lim) dirMode {
          nodes = DynArray.toList nodesAcc,
          edges = edgesList
        }
    in
      {
        graph = graph,
        nodeIds = DynArray.toList nodeIdsAcc,
        graphAttrs = List.rev (!graphAttrsAcc)
      }
    end

  fun toGraph doc = toGraphWithLimits GraphIoLimits.defaultLimits doc

  fun fromGraph {graph, graphAttrs} : document =
    let
      val dirVal =
        case Graph.direction graph of
          GraphCsr.Undirected => IntInf.fromInt 0
        | _ => IntInf.fromInt 1
      val nodeEntries =
        List.rev (Graph.foldNodes (fn (_, nl : node_payload, acc) =>
          let
            val lblPart =
              case #label nl of
                NONE => []
              | SOME s => [("label", GmlString s)]
            val extra = List.filter (fn (k, _) => k <> "id" andalso k <> "label") (#attrs nl)
          in
            ("node", GmlList (("id", GmlInt (#gmlId nl)) :: lblPart @ extra)) :: acc
          end) [] graph)
      val edgeEntries =
        List.rev (Graph.foldEdges (fn (_, info, acc) =>
          let
            val srcId = #gmlId (Graph.nodeLabel (graph, #src info))
            val dstId = #gmlId (Graph.nodeLabel (graph, #dst info))
            val ed : edge_payload = #data info
            val lblPart =
              case #label ed of
                NONE => []
              | SOME s => [("label", GmlString s)]
            val extra = List.filter (fn (k, _) => k <> "source" andalso k <> "target" andalso k <> "label") (#attrs ed)
          in
            ("edge", GmlList (("source", GmlInt srcId) :: ("target", GmlInt dstId) :: lblPart @ extra)) :: acc
          end) [] graph)
      val cleanGraphAttrs = List.filter (fn (k, _) => k <> "directed" andalso k <> "node" andalso k <> "edge") graphAttrs
    in
      [("graph", GmlList (("directed", GmlInt dirVal) :: cleanGraphAttrs @ nodeEntries @ edgeEntries))]
    end
end
