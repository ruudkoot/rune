(* Eclipse Layout Kernel (ELK) JSON and ELKT text DSL parser, emitter, and
   compound hierarchy `Graph.t` converter.

   Implements: ELK_IO *)
structure ElkIo :> ELK_IO =
struct
  datatype ext_json =
      JsonNull
    | JsonBool of bool
    | JsonNumber of string
    | JsonString of string
    | JsonArray of ext_json list
    | JsonObject of (string * ext_json) list

  type point = {x : real, y : real}

  type edge_section = {
    id : string option,
    startPoint : point,
    endPoint : point,
    bendPoints : point list,
    incomingShape : string option,
    outgoingShape : string option,
    incomingSections : string list,
    outgoingSections : string list
  }

  type elk_label = {
    id : string option,
    text : string,
    x : real option,
    y : real option,
    width : real option,
    height : real option,
    layoutOptions : (string * string) list
  }

  type elk_port = {
    id : string,
    x : real option,
    y : real option,
    width : real option,
    height : real option,
    labels : elk_label list,
    layoutOptions : (string * string) list,
    properties : (string * ext_json) list
  }

  type elk_edge = {
    id : string,
    sources : string list,
    targets : string list,
    labels : elk_label list,
    sections : edge_section list,
    junctionPoints : point list,
    layoutOptions : (string * string) list,
    properties : (string * ext_json) list
  }

  datatype elk_node = ElkNode of {
    id : string,
    x : real option,
    y : real option,
    width : real option,
    height : real option,
    labels : elk_label list,
    ports : elk_port list,
    children : elk_node list,
    edges : elk_edge list,
    layoutOptions : (string * string) list,
    properties : (string * ext_json) list
  }

  fun failSyn msg = GraphIoError.fail (GraphIoError.SyntaxError, "ELK", msg)
  fun failSynAt (msg, p) = GraphIoError.failAt (GraphIoError.SyntaxError, "ELK", msg, p)
  fun failVal msg = GraphIoError.fail (GraphIoError.ValidationError, "ELK", msg)

  fun mapJsonExn (JsonPos.JsonError err) =
        let
          val code =
            case #category err of
              JsonPos.Limit => GraphIoError.LimitExceeded
            | JsonPos.Io => GraphIoError.IoError
            | JsonPos.Serialization => GraphIoError.ValidationError
            | _ => GraphIoError.SyntaxError
        in
          raise GraphIoError.GraphIoError {
            code = code,
            format = "ELK",
            message = JsonPos.formatError err,
            pos = SOME (#startPos (#span err))
          }
        end
    | mapJsonExn ex = raise ex

  fun fromJsonVal (lim : GraphIoLimits.limits, depth : int, jv : Json.value) : ext_json =
    let
      val () = GraphIoLimits.checkDepth (lim, depth)
    in
      case jv of
        Json.Null => JsonNull
      | Json.Bool b => JsonBool b
      | Json.Number s => JsonNumber s
      | Json.String s => JsonString s
      | Json.Array xs => JsonArray (map (fn x => fromJsonVal (lim, depth + 1, x)) xs)
      | Json.Object ms => JsonObject (map (fn (k, v) => (k, fromJsonVal (lim, depth + 1, v))) ms)
    end

  fun toJsonVal (ev : ext_json) : Json.value =
    case ev of
      JsonNull => Json.Null
    | JsonBool b => Json.Bool b
    | JsonNumber s => Json.Number s
    | JsonString s => Json.String s
    | JsonArray xs => Json.Array (map toJsonVal xs)
    | JsonObject ms => Json.Object (map (fn (k, v) => (k, toJsonVal v)) ms)

  fun getField (k : string, ms : (string * Json.value) list) : Json.value option =
    case List.find (fn (k0, _) => k0 = k) ms of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun optRealField (k : string, ms : (string * Json.value) list) : real option =
    case getField (k, ms) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (v as Json.Number _) =>
        (case Json.toReal v of
           SOME r => if Real.isFinite r then SOME r else failVal ("non-finite number in field '" ^ k ^ "'")
         | NONE => failVal ("invalid real in field '" ^ k ^ "'"))
    | SOME _ => failVal ("expected numeric field '" ^ k ^ "'")

  fun reqRealField (k : string, ms : (string * Json.value) list) : real =
    case optRealField (k, ms) of
      SOME r => r
    | NONE => failSyn ("missing required numeric field '" ^ k ^ "'")

  fun optStringField (k : string, ms : (string * Json.value) list) : string option =
    case getField (k, ms) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME (Json.String s) => SOME s
    | SOME _ => failVal ("expected string field '" ^ k ^ "'")

  fun parseStringListField (k : string, ms : (string * Json.value) list) : string list =
    case getField (k, ms) of
      NONE => []
    | SOME (Json.Array xs) =>
        map (fn Json.String s => s | _ => failVal ("expected string element in '" ^ k ^ "'")) xs
    | SOME _ => failVal ("expected array field '" ^ k ^ "'")

  fun jsonScalarToOptString (Json.String s) = s
    | jsonScalarToOptString (Json.Number s) = s
    | jsonScalarToOptString (Json.Bool true) = "true"
    | jsonScalarToOptString (Json.Bool false) = "false"
    | jsonScalarToOptString Json.Null = "null"
    | jsonScalarToOptString v = Json.encode v

  fun parseLayoutOptions (lim : GraphIoLimits.limits, ms : (string * Json.value) list, attrCount : int ref) : (string * string) list =
    let
      fun readObj k =
        case getField (k, ms) of
          NONE => []
        | SOME (Json.Object opts) =>
            map (fn (ok, ov) =>
              (attrCount := !attrCount + 1;
               GraphIoLimits.checkAttrs (lim, !attrCount);
               (ok, jsonScalarToOptString ov))) opts
        | SOME _ => failVal ("expected object for '" ^ k ^ "'")
    in
      readObj "layoutOptions" @ readObj "properties"
    end

  fun parsePoint (v : Json.value) : point =
    case v of
      Json.Object ms => {x = reqRealField ("x", ms), y = reqRealField ("y", ms)}
    | _ => failSyn "expected point object {x, y}"

  fun parseLabels (lim : GraphIoLimits.limits, ms : (string * Json.value) list, attrCount : int ref) : elk_label list =
    case getField ("labels", ms) of
      NONE => []
    | SOME (Json.Array xs) =>
        map (fn
          Json.Object lms =>
            {
              id = optStringField ("id", lms),
              text = case optStringField ("text", lms) of SOME t => t | NONE => "",
              x = optRealField ("x", lms),
              y = optRealField ("y", lms),
              width = optRealField ("width", lms),
              height = optRealField ("height", lms),
              layoutOptions = parseLayoutOptions (lim, lms, attrCount)
            }
        | _ => failSyn "expected label object") xs
    | SOME _ => failVal "expected array for 'labels'"

  fun parsePort (lim : GraphIoLimits.limits, depth : int, v : Json.value, attrCount : int ref) : elk_port =
    case v of
      Json.Object ms =>
        let
          val id =
            case optStringField ("id", ms) of
              SOME s => s
            | NONE => failSyn "ELK port missing 'id'"
          val known = ["id", "x", "y", "width", "height", "labels", "layoutOptions", "properties"]
          val extra =
            List.mapPartial (fn (k, jv) =>
              if List.exists (fn s => s = k) known then NONE
              else SOME (k, fromJsonVal (lim, depth + 1, jv))) ms
        in
          {
            id = id,
            x = optRealField ("x", ms),
            y = optRealField ("y", ms),
            width = optRealField ("width", ms),
            height = optRealField ("height", ms),
            labels = parseLabels (lim, ms, attrCount),
            layoutOptions = parseLayoutOptions (lim, ms, attrCount),
            properties = extra
          }
        end
    | _ => failSyn "expected port object"

  fun parseSection (v : Json.value) : edge_section =
    case v of
      Json.Object ms =>
        let
          val sp =
            case getField ("startPoint", ms) of
              SOME p => parsePoint p
            | NONE => failSyn "edge section missing 'startPoint'"
          val ep =
            case getField ("endPoint", ms) of
              SOME p => parsePoint p
            | NONE => failSyn "edge section missing 'endPoint'"
          val bends =
            case getField ("bendPoints", ms) of
              NONE => []
            | SOME (Json.Array xs) => map parsePoint xs
            | SOME _ => failVal "expected array for 'bendPoints'"
        in
          {
            id = optStringField ("id", ms),
            startPoint = sp,
            endPoint = ep,
            bendPoints = bends,
            incomingShape = optStringField ("incomingShape", ms),
            outgoingShape = optStringField ("outgoingShape", ms),
            incomingSections = parseStringListField ("incomingSections", ms),
            outgoingSections = parseStringListField ("outgoingSections", ms)
          }
        end
    | _ => failSyn "expected edge section object"

  fun parseEdge (lim : GraphIoLimits.limits, depth : int, v : Json.value,
                 edgeCount : int ref, attrCount : int ref) : elk_edge =
    case v of
      Json.Object ms =>
        let
          val () = (edgeCount := !edgeCount + 1; GraphIoLimits.checkEdges (lim, !edgeCount))
          val id =
            case optStringField ("id", ms) of
              SOME s => s
            | NONE => "e" ^ Int.toString (!edgeCount - 1)
          val srcs =
            case parseStringListField ("sources", ms) of
              xs as (_ :: _) => xs
            | [] =>
                (case optStringField ("sourcePort", ms) of
                   SOME sp => [sp]
                 | NONE =>
                     (case optStringField ("source", ms) of
                        SOME s => [s]
                      | NONE => []))
          val dsts =
            case parseStringListField ("targets", ms) of
              xs as (_ :: _) => xs
            | [] =>
                (case optStringField ("targetPort", ms) of
                   SOME tp => [tp]
                 | NONE =>
                     (case optStringField ("target", ms) of
                        SOME t => [t]
                      | NONE => []))
          val sections =
            case getField ("sections", ms) of
              NONE => []
            | SOME (Json.Array xs) => map parseSection xs
            | SOME _ => failVal "expected array for 'sections'"
          val junc =
            case getField ("junctionPoints", ms) of
              NONE => []
            | SOME (Json.Array xs) => map parsePoint xs
            | SOME _ => failVal "expected array for 'junctionPoints'"
          val known = ["id", "sources", "targets", "source", "target", "sourcePort", "targetPort",
                       "labels", "sections", "junctionPoints", "layoutOptions", "properties"]
          val extra =
            List.mapPartial (fn (k, jv) =>
              if List.exists (fn s => s = k) known then NONE
              else SOME (k, fromJsonVal (lim, depth + 1, jv))) ms
        in
          {
            id = id,
            sources = srcs,
            targets = dsts,
            labels = parseLabels (lim, ms, attrCount),
            sections = sections,
            junctionPoints = junc,
            layoutOptions = parseLayoutOptions (lim, ms, attrCount),
            properties = extra
          }
        end
    | _ => failSyn "expected edge object"

  fun parseNode (lim : GraphIoLimits.limits, depth : int, v : Json.value,
                 nodeCount : int ref, edgeCount : int ref, attrCount : int ref, isRoot : bool) : elk_node =
    let
      val () = GraphIoLimits.checkDepth (lim, depth)
    in
      case v of
        Json.Object ms =>
          let
            val () =
              if isRoot then ()
              else (nodeCount := !nodeCount + 1; GraphIoLimits.checkNodes (lim, !nodeCount))
            val id =
              case optStringField ("id", ms) of
                SOME s => s
              | NONE => if isRoot then "root" else failSyn "ELK node missing 'id'"
            val ports =
              case getField ("ports", ms) of
                NONE => []
              | SOME (Json.Array xs) => map (fn pv => parsePort (lim, depth + 1, pv, attrCount)) xs
              | SOME _ => failVal "expected array for 'ports'"
            val children =
              case getField ("children", ms) of
                NONE => []
              | SOME (Json.Array xs) =>
                  map (fn cv => parseNode (lim, depth + 1, cv, nodeCount, edgeCount, attrCount, false)) xs
              | SOME _ => failVal "expected array for 'children'"
            val edges =
              case getField ("edges", ms) of
                NONE => []
              | SOME (Json.Array xs) =>
                  map (fn ev => parseEdge (lim, depth + 1, ev, edgeCount, attrCount)) xs
              | SOME _ => failVal "expected array for 'edges'"
            val known = ["id", "x", "y", "width", "height", "labels", "ports", "children",
                         "edges", "layoutOptions", "properties"]
            val extra =
              List.mapPartial (fn (k, jv) =>
                if List.exists (fn s => s = k) known then NONE
                else SOME (k, fromJsonVal (lim, depth + 1, jv))) ms
          in
            ElkNode {
              id = id,
              x = optRealField ("x", ms),
              y = optRealField ("y", ms),
              width = optRealField ("width", ms),
              height = optRealField ("height", ms),
              labels = parseLabels (lim, ms, attrCount),
              ports = ports,
              children = children,
              edges = edges,
              layoutOptions = parseLayoutOptions (lim, ms, attrCount),
              properties = extra
            }
          end
      | _ => failSyn "expected ELK node object"
    end

  fun decodeJsonWith (lim : GraphIoLimits.limits) (text : string) : elk_node =
    let
      val () = GraphIoLimits.validate lim
      val () = GraphIoLimits.checkBytes (lim, size text)
      val cfg = GraphIoLimits.toJsonConfig lim
      val jv = Json.parseWith cfg text handle ex => mapJsonExn ex
      val nodeCount = ref 0
      val edgeCount = ref 0
      val attrCount = ref 0
    in
      parseNode (lim, 0, jv, nodeCount, edgeCount, attrCount, true)
    end

  fun decodeJson text = decodeJsonWith GraphIoLimits.defaultLimits text

  fun decodeJsonFile (lim : GraphIoLimits.limits) (path : string) : elk_node =
    let
      val () = GraphIoLimits.validate lim
      val text =
        FileIo.readTextBounded (IntInf.fromInt (#maxXmlBytes lim), path)
        handle FileIo.FileTooLarge {limit, ...} =>
          GraphIoError.fail (GraphIoError.LimitExceeded, "ELK",
            "file size exceeds cap " ^ IntInf.toString limit)
        | IO.Io {name, ...} =>
          GraphIoError.fail (GraphIoError.IoError, "ELK", "failed to read " ^ name)
    in
      decodeJsonWith lim text
    end

  (* ---- ELK JSON Encoding ---- *)

  fun optRealF (k, NONE) = []
    | optRealF (k, SOME x) = [(k, JsonBuild.real x)] handle ex => mapJsonExn ex

  fun optStrF (k, NONE) = []
    | optStrF (k, SOME s) = [(k, JsonBuild.str s)] handle ex => mapJsonExn ex

  fun encodePoint ({x, y} : point) : Json.value =
    Json.Object [("x", JsonBuild.real x), ("y", JsonBuild.real y)]
    handle ex => mapJsonExn ex

  fun encodeLayoutOpts [] = []
    | encodeLayoutOpts opts =
        [("layoutOptions", Json.Object (map (fn (k, v) => (k, Json.String v)) opts))]

  fun encodeLabel (lbl : elk_label) : Json.value =
    Json.Object (
      optStrF ("id", #id lbl)
      @ [("text", Json.String (#text lbl))]
      @ optRealF ("x", #x lbl)
      @ optRealF ("y", #y lbl)
      @ optRealF ("width", #width lbl)
      @ optRealF ("height", #height lbl)
      @ encodeLayoutOpts (#layoutOptions lbl)
    )

  fun encodePort (p : elk_port) : Json.value =
    Json.Object (
      [("id", Json.String (#id p))]
      @ optRealF ("x", #x p)
      @ optRealF ("y", #y p)
      @ optRealF ("width", #width p)
      @ optRealF ("height", #height p)
      @ (case #labels p of [] => [] | ls => [("labels", Json.Array (map encodeLabel ls))])
      @ encodeLayoutOpts (#layoutOptions p)
      @ map (fn (k, v) => (k, toJsonVal v)) (#properties p)
    )

  fun encodeSection (s : edge_section) : Json.value =
    Json.Object (
      optStrF ("id", #id s)
      @ [("startPoint", encodePoint (#startPoint s)),
         ("endPoint", encodePoint (#endPoint s))]
      @ (case #bendPoints s of [] => [] | bs => [("bendPoints", Json.Array (map encodePoint bs))])
      @ optStrF ("incomingShape", #incomingShape s)
      @ optStrF ("outgoingShape", #outgoingShape s)
      @ (case #incomingSections s of [] => [] | xs => [("incomingSections", Json.Array (map Json.String xs))])
      @ (case #outgoingSections s of [] => [] | xs => [("outgoingSections", Json.Array (map Json.String xs))])
    )

  fun encodeEdge (e : elk_edge) : Json.value =
    Json.Object (
      [("id", Json.String (#id e)),
       ("sources", Json.Array (map Json.String (#sources e))),
       ("targets", Json.Array (map Json.String (#targets e)))]
      @ (case #labels e of [] => [] | ls => [("labels", Json.Array (map encodeLabel ls))])
      @ (case #sections e of [] => [] | ss => [("sections", Json.Array (map encodeSection ss))])
      @ (case #junctionPoints e of [] => [] | js => [("junctionPoints", Json.Array (map encodePoint js))])
      @ encodeLayoutOpts (#layoutOptions e)
      @ map (fn (k, v) => (k, toJsonVal v)) (#properties e)
    )

  fun nodeToJson (ElkNode n) : Json.value =
    Json.Object (
      [("id", Json.String (#id n))]
      @ optRealF ("x", #x n)
      @ optRealF ("y", #y n)
      @ optRealF ("width", #width n)
      @ optRealF ("height", #height n)
      @ (case #labels n of [] => [] | ls => [("labels", Json.Array (map encodeLabel ls))])
      @ (case #ports n of [] => [] | ps => [("ports", Json.Array (map encodePort ps))])
      @ (case #children n of [] => [] | cs => [("children", Json.Array (map nodeToJson cs))])
      @ (case #edges n of [] => [] | es => [("edges", Json.Array (map encodeEdge es))])
      @ encodeLayoutOpts (#layoutOptions n)
      @ map (fn (k, v) => (k, toJsonVal v)) (#properties n)
    )

  fun encodeJson node = Json.encode (nodeToJson node) handle ex => mapJsonExn ex
  fun encodeJsonPretty width node = Json.pretty width (nodeToJson node) handle ex => mapJsonExn ex

  (* ---- ELKT Text DSL Lexer & Parser ---- *)

  datatype elkt_tok =
      ETokLBrace | ETokRBrace | ETokLBracket | ETokRBracket
    | ETokColon | ETokComma | ETokArrow | ETokPipe
    | ETokString of string
    | ETokIdent of string

  fun advPos (p : SourcePos.pos, c : char) : SourcePos.pos =
    if c = #"\n" then
      {byteOffset = #byteOffset p + IntInf.fromInt 1, bitOffset = 0, line = #line p + 1, column = 1}
    else
      {byteOffset = #byteOffset p + IntInf.fromInt 1, bitOffset = 0, line = #line p, column = #column p + 1}

  fun isElktIdentChar c =
    Char.isAlphaNum c orelse c = #"_" orelse c = #"." orelse c = #"-" orelse c = #"+"

  fun tokenizeElkt (s : string) : (elkt_tok * SourcePos.pos) vector =
    let
      val n = size s
      val out = DynArray.new (64, (ETokLBrace, SourcePos.start))
      fun loop (i, p) =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in
            if c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n" then
              loop (i + 1, advPos (p, c))
            else if c = #"/" andalso i + 1 < n andalso String.sub (s, i + 1) = #"/" then
              let
                fun skipLine (j, q) =
                  if j >= n then (j, q)
                  else
                    let val ch = String.sub (s, j)
                    in if ch = #"\n" orelse ch = #"\r" then (j + 1, advPos (q, ch)) else skipLine (j + 1, advPos (q, ch)) end
                val (j1, q1) = skipLine (i + 2, advPos (advPos (p, #"/"), #"/"))
              in loop (j1, q1) end
            else if c = #"/" andalso i + 1 < n andalso String.sub (s, i + 1) = #"*" then
              let
                fun skipBlock (j, q) =
                  if j + 1 >= n then failSynAt ("unterminated block comment", p)
                  else if String.sub (s, j) = #"*" andalso String.sub (s, j + 1) = #"/" then
                    (j + 2, advPos (advPos (q, #"*"), #"/"))
                  else skipBlock (j + 1, advPos (q, String.sub (s, j)))
                val (j1, q1) = skipBlock (i + 2, advPos (advPos (p, #"/"), #"*"))
              in loop (j1, q1) end
            else if c = #"{" then (DynArray.push (out, (ETokLBrace, p)); loop (i + 1, advPos (p, c)))
            else if c = #"}" then (DynArray.push (out, (ETokRBrace, p)); loop (i + 1, advPos (p, c)))
            else if c = #"[" then (DynArray.push (out, (ETokLBracket, p)); loop (i + 1, advPos (p, c)))
            else if c = #"]" then (DynArray.push (out, (ETokRBracket, p)); loop (i + 1, advPos (p, c)))
            else if c = #":" then (DynArray.push (out, (ETokColon, p)); loop (i + 1, advPos (p, c)))
            else if c = #"," then (DynArray.push (out, (ETokComma, p)); loop (i + 1, advPos (p, c)))
            else if c = #"|" then (DynArray.push (out, (ETokPipe, p)); loop (i + 1, advPos (p, c)))
            else if c = #"-" andalso i + 1 < n andalso String.sub (s, i + 1) = #">" then
              (DynArray.push (out, (ETokArrow, p)); loop (i + 2, advPos (advPos (p, #"-"), #">")))
            else if c = #"\"" then
              let
                val buf = CharBuf.new 32
                fun scanStr (j, q) =
                  if j >= n then failSynAt ("unterminated string literal in ELKT", p)
                  else
                    let val ch = String.sub (s, j)
                    in
                      if ch = #"\"" then
                        (DynArray.push (out, (ETokString (CharBuf.toString buf), p));
                         loop (j + 1, advPos (q, ch)))
                      else if ch = #"\\" then
                        if j + 1 >= n then failSynAt ("unterminated escape in ELKT string", q)
                        else
                          let
                            val esc = String.sub (s, j + 1)
                            val dec =
                              case esc of
                                #"n" => #"\n"
                              | #"r" => #"\r"
                              | #"t" => #"\t"
                              | #"\"" => #"\""
                              | #"\\" => #"\\"
                              | _ => esc
                          in
                            CharBuf.pushChar (buf, dec);
                            scanStr (j + 2, advPos (advPos (q, ch), esc))
                          end
                      else
                        (CharBuf.pushChar (buf, ch);
                         scanStr (j + 1, advPos (q, ch)))
                    end
              in
                scanStr (i + 1, advPos (p, c))
              end
            else if isElktIdentChar c then
              let
                fun scanId (j, q) =
                  if j < n then
                    let val ch = String.sub (s, j)
                    in
                      if isElktIdentChar ch
                         andalso not (ch = #"-" andalso j + 1 < n andalso String.sub (s, j + 1) = #">") then
                        scanId (j + 1, advPos (q, ch))
                      else (j, q)
                    end
                  else (j, q)
                val (j1, q1) = scanId (i + 1, advPos (p, c))
                val idStr = String.substring (s, i, j1 - i)
              in
                DynArray.push (out, (ETokIdent idStr, p));
                loop (j1, q1)
              end
            else failSynAt ("unexpected character '" ^ Char.toString c ^ "' in ELKT", p)
          end
    in
      loop (0, SourcePos.start);
      DynArray.toVector out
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

  fun parseElktReal (s : string, p : SourcePos.pos) : real =
    if not (isStrictRealLexeme s) then failSynAt ("invalid number: " ^ s, p)
    else
      case Real.fromString (normRealForSml s) of
        SOME x => if Real.isFinite x then x else failSynAt ("non-finite number: " ^ s, p)
      | NONE => failSynAt ("invalid number: " ^ s, p)

  fun decodeElktWith (lim : GraphIoLimits.limits) (text : string) : elk_node =
    let
      val () = GraphIoLimits.validate lim
      val () = GraphIoLimits.checkBytes (lim, size text)
      val toks = tokenizeElkt text
      val len = Vector.length toks
      val posRef = ref 0
      val nodeCount = ref 0
      val edgeCount = ref 0
      val attrCount = ref 0

      fun peek () = if !posRef < len then SOME (Vector.sub (toks, !posRef)) else NONE
      fun peekAt k = if !posRef + k < len then SOME (Vector.sub (toks, !posRef + k)) else NONE
      fun nextTok () =
        let val v = Vector.sub (toks, !posRef)
        in posRef := !posRef + 1; v end
      fun expect (pred, what) =
        case peek () of
          SOME (t, p) => if pred t then (posRef := !posRef + 1; (t, p)) else failSynAt ("expected " ^ what, p)
        | NONE => failSyn ("unexpected EOF, expected " ^ what)

      fun tokText (ETokIdent s) = s
        | tokText (ETokString s) = s
        | tokText _ = ""

      fun parseNumPair () : point =
        let
          val (xt, xp) = expect (fn ETokIdent _ => true | _ => false, "x coordinate")
          val _ = expect (fn ETokComma => true | _ => false, "','")
          val (yt, yp) = expect (fn ETokIdent _ => true | _ => false, "y coordinate")
        in
          {x = parseElktReal (tokText xt, xp), y = parseElktReal (tokText yt, yp)}
        end

      fun parsePointList (acc : point list) : point list =
        let
          val pt = parseNumPair ()
          val acc1 = pt :: acc
        in
          case peek () of
            SOME (ETokPipe, _) => (ignore (nextTok ()); parsePointList acc1)
          | _ => List.rev acc1
        end

      fun parseLayoutBlock (depth : int) : {
        x : real option, y : real option, w : real option, h : real option,
        sections : edge_section list, junctionPoints : point list
      } =
        let
          val () = GraphIoLimits.checkDepth (lim, depth)
          val _ = expect (fn ETokLBracket => true | _ => false, "'['")
          val xRef = ref NONE
          val yRef = ref NONE
          val wRef = ref NONE
          val hRef = ref NONE
          val secsRef = ref ([] : edge_section list)
          val juncRef = ref ([] : point list)

          fun parseSectionBlock (sidOpt : string option) : edge_section =
            let
              val _ = expect (fn ETokLBracket => true | _ => false, "'['")
              val spRef = ref ({x = 0.0, y = 0.0} : point)
              val epRef = ref ({x = 0.0, y = 0.0} : point)
              val bendsRef = ref ([] : point list)
              fun loop () =
                case peek () of
                  NONE => failSyn "unclosed section '['"
                | SOME (ETokRBracket, _) => (ignore (nextTok ()); ())
                | SOME (ETokIdent k, p) =>
                    (ignore (nextTok ());
                     ignore (expect (fn ETokColon => true | _ => false, "':'"));
                     if k = "start" then spRef := parseNumPair ()
                     else if k = "end" then epRef := parseNumPair ()
                     else if k = "bends" then bendsRef := parsePointList []
                     else failSynAt ("unknown section field '" ^ k ^ "'", p);
                     loop ())
                | SOME (_, p) => failSynAt ("unexpected token in section", p)
            in
              loop ();
              {
                id = sidOpt,
                startPoint = !spRef,
                endPoint = !epRef,
                bendPoints = !bendsRef,
                incomingShape = NONE,
                outgoingShape = NONE,
                incomingSections = [],
                outgoingSections = []
              }
            end

          fun loop () =
            case peek () of
              NONE => failSyn "unclosed layout '['"
            | SOME (ETokRBracket, _) => (ignore (nextTok ()); ())
            | SOME (ETokIdent "position", _) =>
                (ignore (nextTok ());
                 ignore (expect (fn ETokColon => true | _ => false, "':'"));
                 let val pt = parseNumPair ()
                 in xRef := SOME (#x pt); yRef := SOME (#y pt) end;
                 loop ())
            | SOME (ETokIdent "size", _) =>
                (ignore (nextTok ());
                 ignore (expect (fn ETokColon => true | _ => false, "':'"));
                 let val pt = parseNumPair ()
                 in wRef := SOME (#x pt); hRef := SOME (#y pt) end;
                 loop ())
            | SOME (ETokIdent "junctionPoints", _) =>
                (ignore (nextTok ());
                 ignore (expect (fn ETokColon => true | _ => false, "':'"));
                 juncRef := List.revAppend (parsePointList [], !juncRef);
                 loop ())
            | SOME (ETokIdent "section", _) =>
                (ignore (nextTok ());
                 let
                   val sid =
                     case peek () of
                       SOME (ETokIdent s, _) => (ignore (nextTok ()); SOME s)
                     | SOME (ETokString s, _) => (ignore (nextTok ()); SOME s)
                     | _ => NONE
                 in
                   secsRef := parseSectionBlock sid :: !secsRef;
                   loop ()
                 end)
            | SOME (_, p) => failSynAt ("unexpected token in layout [...]", p)
        in
          loop ();
          {
            x = !xRef, y = !yRef, w = !wRef, h = !hRef,
            sections = List.rev (!secsRef), junctionPoints = List.rev (!juncRef)
          }
        end

      fun parsePropertyValue () : string =
        case peek () of
          SOME (ETokString s, _) => (ignore (nextTok ()); s)
        | SOME (ETokIdent s, _) => (ignore (nextTok ()); s)
        | SOME (ETokLBracket, p) =>
            let
              val _ = nextTok ()
              val buf = CharBuf.new 16
              fun loop () =
                case peek () of
                  NONE => failSynAt ("unclosed '[' in property value", p)
                | SOME (ETokRBracket, _) => (ignore (nextTok ()); CharBuf.toString buf)
                | SOME (t, _) =>
                    (ignore (nextTok ());
                     if CharBuf.length buf > 0 then CharBuf.pushChar (buf, #" ") else ();
                     CharBuf.pushString (buf, case t of ETokComma => "," | ETokString x => x | ETokIdent x => x | _ => "");
                     loop ())
            in
              loop ()
            end
        | SOME (_, p) => failSynAt ("expected property value", p)
        | NONE => failSyn "expected property value"

      fun parseLabelStmt (depth : int) : elk_label =
        let
          val () = GraphIoLimits.checkDepth (lim, depth)
          val _ = nextTok () (* consume "label" *)
          val (idOpt, txt) =
            case (peek (), peekAt 1) of
              (SOME (ETokString t, _), _) => (ignore (nextTok ()); (NONE, t))
            | (SOME (ETokIdent id, _), SOME (ETokColon, _)) =>
                (ignore (nextTok ()); ignore (nextTok ());
                 let val (st, _) = expect (fn ETokString _ => true | _ => false, "label text string")
                 in (SOME id, tokText st) end)
            | (SOME (ETokIdent t, _), _) => (ignore (nextTok ()); (NONE, t))
            | (SOME (_, p), _) => failSynAt ("expected label text", p)
            | (NONE, _) => failSyn "expected label text"
          val xRef = ref NONE
          val yRef = ref NONE
          val wRef = ref NONE
          val hRef = ref NONE
          val optsRef = ref ([] : (string * string) list)
          val () =
            case peek () of
              SOME (ETokLBrace, _) =>
                let
                  val _ = nextTok ()
                  fun loop () =
                    case peek () of
                      NONE => failSyn "unclosed label '{'"
                    | SOME (ETokRBrace, _) => (ignore (nextTok ()); ())
                    | SOME (ETokIdent "layout", _) =>
                        (ignore (nextTok ());
                         let val ly = parseLayoutBlock (depth + 1)
                         in
                           (case #x ly of SOME v => xRef := SOME v | NONE => ());
                           (case #y ly of SOME v => yRef := SOME v | NONE => ());
                           (case #w ly of SOME v => wRef := SOME v | NONE => ());
                           (case #h ly of SOME v => hRef := SOME v | NONE => ())
                         end;
                         loop ())
                    | SOME (ETokIdent k, _) =>
                        (ignore (nextTok ());
                         ignore (expect (fn ETokColon => true | _ => false, "':'"));
                         attrCount := !attrCount + 1;
                         GraphIoLimits.checkAttrs (lim, !attrCount);
                         optsRef := (k, parsePropertyValue ()) :: !optsRef;
                         loop ())
                    | SOME (ETokString k, _) =>
                        (ignore (nextTok ());
                         ignore (expect (fn ETokColon => true | _ => false, "':'"));
                         attrCount := !attrCount + 1;
                         GraphIoLimits.checkAttrs (lim, !attrCount);
                         optsRef := (k, parsePropertyValue ()) :: !optsRef;
                         loop ())
                    | SOME (_, p) => failSynAt ("unexpected token in label body", p)
                in
                  loop ()
                end
            | _ => ()
        in
          {
            id = idOpt, text = txt,
            x = !xRef, y = !yRef, width = !wRef, height = !hRef,
            layoutOptions = List.rev (!optsRef)
          }
        end

      fun parsePortStmt (depth : int) : elk_port =
        let
          val () = GraphIoLimits.checkDepth (lim, depth)
          val _ = nextTok () (* consume "port" *)
          val (idTok, _) = expect (fn ETokIdent _ => true | ETokString _ => true | _ => false, "port id")
          val id = tokText idTok
          val xRef = ref NONE
          val yRef = ref NONE
          val wRef = ref NONE
          val hRef = ref NONE
          val lblsRef = ref ([] : elk_label list)
          val optsRef = ref ([] : (string * string) list)
          val () =
            case peek () of
              SOME (ETokLBrace, _) =>
                let
                  val _ = nextTok ()
                  fun loop () =
                    case peek () of
                      NONE => failSyn "unclosed port '{'"
                    | SOME (ETokRBrace, _) => (ignore (nextTok ()); ())
                    | SOME (ETokIdent "label", _) =>
                        (lblsRef := parseLabelStmt (depth + 1) :: !lblsRef; loop ())
                    | SOME (ETokIdent "layout", _) =>
                        (ignore (nextTok ());
                         let val ly = parseLayoutBlock (depth + 1)
                         in
                           (case #x ly of SOME v => xRef := SOME v | NONE => ());
                           (case #y ly of SOME v => yRef := SOME v | NONE => ());
                           (case #w ly of SOME v => wRef := SOME v | NONE => ());
                           (case #h ly of SOME v => hRef := SOME v | NONE => ())
                         end;
                         loop ())
                    | SOME (ETokIdent k, _) =>
                        (ignore (nextTok ());
                         ignore (expect (fn ETokColon => true | _ => false, "':'"));
                         attrCount := !attrCount + 1;
                         GraphIoLimits.checkAttrs (lim, !attrCount);
                         optsRef := (k, parsePropertyValue ()) :: !optsRef;
                         loop ())
                    | SOME (ETokString k, _) =>
                        (ignore (nextTok ());
                         ignore (expect (fn ETokColon => true | _ => false, "':'"));
                         attrCount := !attrCount + 1;
                         GraphIoLimits.checkAttrs (lim, !attrCount);
                         optsRef := (k, parsePropertyValue ()) :: !optsRef;
                         loop ())
                    | SOME (_, p) => failSynAt ("unexpected token in port body", p)
                in
                  loop ()
                end
            | _ => ()
        in
          {
            id = id,
            x = !xRef, y = !yRef, width = !wRef, height = !hRef,
            labels = List.rev (!lblsRef),
            layoutOptions = List.rev (!optsRef),
            properties = []
          }
        end

      fun parseEndpointList (acc : string list) : string list =
        let
          val (t, _) = expect (fn ETokIdent _ => true | ETokString _ => true | _ => false, "endpoint id")
          val acc1 = tokText t :: acc
        in
          case peek () of
            SOME (ETokComma, _) => (ignore (nextTok ()); parseEndpointList acc1)
          | _ => List.rev acc1
        end

      fun parseEdgeStmt (depth : int) : elk_edge =
        let
          val () = GraphIoLimits.checkDepth (lim, depth)
          val () = (edgeCount := !edgeCount + 1; GraphIoLimits.checkEdges (lim, !edgeCount))
          val _ = nextTok () (* consume "edge" *)
          val eid =
            case (peek (), peekAt 1) of
              (SOME (ETokIdent s, _), SOME (ETokColon, _)) =>
                (ignore (nextTok ()); ignore (nextTok ()); s)
            | (SOME (ETokString s, _), SOME (ETokColon, _)) =>
                (ignore (nextTok ()); ignore (nextTok ()); s)
            | _ => "e" ^ Int.toString (!edgeCount - 1)
          val srcs = parseEndpointList []
          val _ = expect (fn ETokArrow => true | _ => false, "'->'")
          val dsts = parseEndpointList []
          val lblsRef = ref ([] : elk_label list)
          val secsRef = ref ([] : edge_section list)
          val juncRef = ref ([] : point list)
          val optsRef = ref ([] : (string * string) list)
          val () =
            case peek () of
              SOME (ETokLBrace, _) =>
                let
                  val _ = nextTok ()
                  fun loop () =
                    case peek () of
                      NONE => failSyn "unclosed edge '{'"
                    | SOME (ETokRBrace, _) => (ignore (nextTok ()); ())
                    | SOME (ETokIdent "label", _) =>
                        (lblsRef := parseLabelStmt (depth + 1) :: !lblsRef; loop ())
                    | SOME (ETokIdent "layout", _) =>
                        (ignore (nextTok ());
                         let val ly = parseLayoutBlock (depth + 1)
                         in
                           secsRef := List.revAppend (#sections ly, !secsRef);
                           juncRef := List.revAppend (#junctionPoints ly, !juncRef)
                         end;
                         loop ())
                    | SOME (ETokIdent k, _) =>
                        (ignore (nextTok ());
                         ignore (expect (fn ETokColon => true | _ => false, "':'"));
                         attrCount := !attrCount + 1;
                         GraphIoLimits.checkAttrs (lim, !attrCount);
                         optsRef := (k, parsePropertyValue ()) :: !optsRef;
                         loop ())
                    | SOME (ETokString k, _) =>
                        (ignore (nextTok ());
                         ignore (expect (fn ETokColon => true | _ => false, "':'"));
                         attrCount := !attrCount + 1;
                         GraphIoLimits.checkAttrs (lim, !attrCount);
                         optsRef := (k, parsePropertyValue ()) :: !optsRef;
                         loop ())
                    | SOME (_, p) => failSynAt ("unexpected token in edge body", p)
                in
                  loop ()
                end
            | _ => ()
        in
          {
            id = eid,
            sources = srcs,
            targets = dsts,
            labels = List.rev (!lblsRef),
            sections = List.rev (!secsRef),
            junctionPoints = List.rev (!juncRef),
            layoutOptions = List.rev (!optsRef),
            properties = []
          }
        end

      fun parseNodeBody (depth : int, id : string, isRoot : bool) : elk_node =
        let
          val () = GraphIoLimits.checkDepth (lim, depth)
          val xRef = ref NONE
          val yRef = ref NONE
          val wRef = ref NONE
          val hRef = ref NONE
          val lblsRef = ref ([] : elk_label list)
          val portsRef = ref ([] : elk_port list)
          val childrenRef = ref ([] : elk_node list)
          val edgesRef = ref ([] : elk_edge list)
          val optsRef = ref ([] : (string * string) list)

          fun loop () =
            case peek () of
              NONE => if isRoot then () else failSyn "unclosed node '{'"
            | SOME (ETokRBrace, p) =>
                if isRoot then failSynAt ("unexpected '}' at top level", p)
                else (ignore (nextTok ()); ())
            | SOME (ETokIdent "node", _) =>
                (ignore (nextTok ());
                 nodeCount := !nodeCount + 1;
                 GraphIoLimits.checkNodes (lim, !nodeCount);
                 let
                   val (cidTok, _) = expect (fn ETokIdent _ => true | ETokString _ => true | _ => false, "node id")
                   val cid = tokText cidTok
                   val child =
                     case peek () of
                       SOME (ETokLBrace, _) =>
                         (ignore (nextTok ()); parseNodeBody (depth + 1, cid, false))
                     | _ =>
                         ElkNode {
                           id = cid, x = NONE, y = NONE, width = NONE, height = NONE,
                           labels = [], ports = [], children = [], edges = [],
                           layoutOptions = [], properties = []
                         }
                 in
                   childrenRef := child :: !childrenRef
                 end;
                 loop ())
            | SOME (ETokIdent "port", _) =>
                (portsRef := parsePortStmt (depth + 1) :: !portsRef; loop ())
            | SOME (ETokIdent "label", _) =>
                (lblsRef := parseLabelStmt (depth + 1) :: !lblsRef; loop ())
            | SOME (ETokIdent "edge", _) =>
                (edgesRef := parseEdgeStmt (depth + 1) :: !edgesRef; loop ())
            | SOME (ETokIdent "layout", _) =>
                (ignore (nextTok ());
                 let val ly = parseLayoutBlock (depth + 1)
                 in
                   (case #x ly of SOME v => xRef := SOME v | NONE => ());
                   (case #y ly of SOME v => yRef := SOME v | NONE => ());
                   (case #w ly of SOME v => wRef := SOME v | NONE => ());
                   (case #h ly of SOME v => hRef := SOME v | NONE => ())
                 end;
                 loop ())
            | SOME (ETokIdent k, _) =>
                (ignore (nextTok ());
                 ignore (expect (fn ETokColon => true | _ => false, "':'"));
                 attrCount := !attrCount + 1;
                 GraphIoLimits.checkAttrs (lim, !attrCount);
                 optsRef := (k, parsePropertyValue ()) :: !optsRef;
                 loop ())
            | SOME (ETokString k, _) =>
                (ignore (nextTok ());
                 ignore (expect (fn ETokColon => true | _ => false, "':'"));
                 attrCount := !attrCount + 1;
                 GraphIoLimits.checkAttrs (lim, !attrCount);
                 optsRef := (k, parsePropertyValue ()) :: !optsRef;
                 loop ())
            | SOME (_, p) => failSynAt ("unexpected token in ELKT", p)
        in
          loop ();
          ElkNode {
            id = id,
            x = !xRef, y = !yRef, width = !wRef, height = !hRef,
            labels = List.rev (!lblsRef),
            ports = List.rev (!portsRef),
            children = List.rev (!childrenRef),
            edges = List.rev (!edgesRef),
            layoutOptions = List.rev (!optsRef),
            properties = []
          }
        end
    in
      parseNodeBody (0, "root", true)
    end

  fun decodeElkt text = decodeElktWith GraphIoLimits.defaultLimits text

  fun decodeElktFile (lim : GraphIoLimits.limits) (path : string) : elk_node =
    let
      val () = GraphIoLimits.validate lim
      val text =
        FileIo.readTextBounded (IntInf.fromInt (#maxXmlBytes lim), path)
        handle FileIo.FileTooLarge {limit, ...} =>
          GraphIoError.fail (GraphIoError.LimitExceeded, "ELK",
            "file size exceeds cap " ^ IntInf.toString limit)
        | IO.Io {name, ...} =>
          GraphIoError.fail (GraphIoError.IoError, "ELK", "failed to read " ^ name)
    in
      decodeElktWith lim text
    end

  (* ---- ELKT Emitter ---- *)

  fun escapeElktString (s : string) : string =
    let
      val buf = CharBuf.new (size s + 4)
      val () = CharBuf.pushChar (buf, #"\"")
      fun loop i =
        if i >= size s then ()
        else
          let val c = String.sub (s, i)
          in
            (case c of
               #"\"" => CharBuf.pushString (buf, "\\\"")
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

  fun fmtElktId (s : string) : string =
    if size s > 0 andalso CharVector.all isElktIdentChar s then s
    else escapeElktString s

  fun fmtElktReal (x : real) : string =
    if not (Real.isFinite x) then failVal "cannot emit non-finite real in ELKT"
    else String.translate (fn #"~" => "-" | c => String.str c) (Real.toString x)

  fun fmtPt ({x, y} : point) = fmtElktReal x ^ ", " ^ fmtElktReal y

  fun encodeElkt (ElkNode root) : string =
    let
      val buf = CharBuf.new 256
      fun indent k =
        if k <= 0 then () else (CharBuf.pushString (buf, "  "); indent (k - 1))
      fun line (k, s) = (indent k; CharBuf.pushString (buf, s); CharBuf.pushChar (buf, #"\n"))

      fun isReservedKey k =
        k = "node" orelse k = "edge" orelse k = "port" orelse k = "label" orelse k = "layout"

      fun fmtOptKey k =
        if not (isReservedKey k) andalso size k > 0 andalso CharVector.all isElktIdentChar k then k
        else escapeElktString k

      fun emitOpts (k, opts) =
        List.app (fn (key, v) =>
          let
            val vStr =
              if size v > 0 andalso CharVector.all isElktIdentChar v then v
              else escapeElktString v
          in
            line (k, fmtOptKey key ^ ": " ^ vStr)
          end) opts

      fun emitGeom (k, xOpt, yOpt, wOpt, hOpt) =
        let
          val posPart =
            case (xOpt, yOpt) of
              (SOME x, SOME y) => ["position: " ^ fmtElktReal x ^ ", " ^ fmtElktReal y]
            | _ => []
          val sizePart =
            case (wOpt, hOpt) of
              (SOME w, SOME h) => ["size: " ^ fmtElktReal w ^ ", " ^ fmtElktReal h]
            | _ => []
          val parts = posPart @ sizePart
        in
          case parts of
            [] => ()
          | _ => line (k, "layout [ " ^ String.concatWith " " parts ^ " ]")
        end

      fun emitLabel (k, lbl : elk_label) =
        let
          val head =
            case #id lbl of
              NONE => "label " ^ escapeElktString (#text lbl)
            | SOME lid => "label " ^ fmtElktId lid ^ ": " ^ escapeElktString (#text lbl)
          val hasBody =
            Option.isSome (#x lbl) orelse Option.isSome (#width lbl) orelse not (null (#layoutOptions lbl))
        in
          if not hasBody then line (k, head)
          else
            (line (k, head ^ " {");
             emitGeom (k + 1, #x lbl, #y lbl, #width lbl, #height lbl);
             emitOpts (k + 1, #layoutOptions lbl);
             line (k, "}"))
        end

      fun emitPort (k, p : elk_port) =
        let
          val hasBody =
            Option.isSome (#x p) orelse Option.isSome (#width p)
            orelse not (null (#labels p)) orelse not (null (#layoutOptions p))
        in
          if not hasBody then line (k, "port " ^ fmtElktId (#id p))
          else
            (line (k, "port " ^ fmtElktId (#id p) ^ " {");
             emitGeom (k + 1, #x p, #y p, #width p, #height p);
             List.app (fn l => emitLabel (k + 1, l)) (#labels p);
             emitOpts (k + 1, #layoutOptions p);
             line (k, "}"))
        end

      fun emitEdge (k, e : elk_edge) =
        let
          val srcs = String.concatWith ", " (map fmtElktId (#sources e))
          val dsts = String.concatWith ", " (map fmtElktId (#targets e))
          val head = "edge " ^ fmtElktId (#id e) ^ ": " ^ srcs ^ " -> " ^ dsts
          val hasBody =
            not (null (#labels e)) orelse not (null (#sections e))
            orelse not (null (#junctionPoints e)) orelse not (null (#layoutOptions e))
        in
          if not hasBody then line (k, head)
          else
            (line (k, head ^ " {");
             List.app (fn l => emitLabel (k + 1, l)) (#labels e);
             if null (#sections e) andalso null (#junctionPoints e) then ()
             else
               (line (k + 1, "layout [");
                List.app (fn (sec : edge_section) =>
                  let
                    val sidPart = case #id sec of NONE => "" | SOME s => " " ^ fmtElktId s
                    val bendsPart =
                      case #bendPoints sec of
                        [] => ""
                      | bs => " bends: " ^ String.concatWith " | " (map fmtPt bs)
                  in
                    line (k + 2, "section" ^ sidPart ^ " [ start: " ^ fmtPt (#startPoint sec)
                                 ^ bendsPart ^ " end: " ^ fmtPt (#endPoint sec) ^ " ]")
                  end) (#sections e);
                (case #junctionPoints e of
                   [] => ()
                 | js => line (k + 2, "junctionPoints: " ^ String.concatWith " | " (map fmtPt js)));
                line (k + 1, "]"));
             emitOpts (k + 1, #layoutOptions e);
             line (k, "}"))
        end

      fun emitNode (k, ElkNode n) =
        let
          val hasBody =
            Option.isSome (#x n) orelse Option.isSome (#width n)
            orelse not (null (#labels n)) orelse not (null (#ports n))
            orelse not (null (#children n)) orelse not (null (#edges n))
            orelse not (null (#layoutOptions n))
        in
          if not hasBody then line (k, "node " ^ fmtElktId (#id n))
          else
            (line (k, "node " ^ fmtElktId (#id n) ^ " {");
             emitGeom (k + 1, #x n, #y n, #width n, #height n);
             List.app (fn l => emitLabel (k + 1, l)) (#labels n);
             List.app (fn p => emitPort (k + 1, p)) (#ports n);
             List.app (fn c => emitNode (k + 1, c)) (#children n);
             List.app (fn e => emitEdge (k + 1, e)) (#edges n);
             emitOpts (k + 1, #layoutOptions n);
             line (k, "}"))
        end
    in
      emitOpts (0, #layoutOptions root);
      List.app (fn l => emitLabel (0, l)) (#labels root);
      List.app (fn p => emitPort (0, p)) (#ports root);
      List.app (fn c => emitNode (0, c)) (#children root);
      List.app (fn e => emitEdge (0, e)) (#edges root);
      CharBuf.toString buf
    end

  (* ---- Graph Conversion ---- *)

  fun toGraphWithLimits (lim : GraphIoLimits.limits) (ElkNode root) =
    let
      val () = GraphIoLimits.validate lim
      val nodeIndex : int StringTable.table = StringTable.new 64
      val portIndex : (int * string) StringTable.table = StringTable.new 64
      val qualPortIndex : int StringTable.table = StringTable.new 64
      val nodesArr = DynArray.new (32, ElkNode root)
      val nodeIdsAcc = DynArray.new (32, ("", 0))
      val portOwnersAcc = DynArray.new (32, ("", ""))
      val nodeClusterAcc = DynArray.new (32, 0)
      val clusterParents = DynArray.new (8, NONE : int option)
      val () = DynArray.push (clusterParents, NONE) (* cluster 0 = root *)
      val rawEdges = DynArray.new (32, ({id = "", sources = [], targets = [], labels = [], sections = [], junctionPoints = [], layoutOptions = [], properties = []} : elk_edge))

      fun collectNode (depth : int, parentCluster : int, nd as ElkNode n) =
        let
          val () = GraphIoLimits.checkDepth (lim, depth)
          val nid = #id n
          val () =
            case StringTable.find (nodeIndex, nid) of
              SOME _ => failVal ("duplicate ELK node id: " ^ nid)
            | NONE => ()
          val uid = DynArray.length nodesArr
          val () = GraphIoLimits.checkNodes (lim, uid + 1)
          val () = StringTable.insert (nodeIndex, nid, uid)
          val () = DynArray.push (nodesArr, nd)
          val () = DynArray.push (nodeIdsAcc, (nid, uid))
          val myCluster =
            if null (#children n) then parentCluster
            else
              let val cid = DynArray.length clusterParents
              in
                DynArray.push (clusterParents, SOME parentCluster);
                cid
              end
          val () = DynArray.push (nodeClusterAcc, myCluster)
          val () = List.app (fn (p : elk_port) =>
            (StringTable.insert (portIndex, #id p, (uid, nid));
             StringTable.insert (qualPortIndex, nid ^ "." ^ #id p, uid);
             DynArray.push (portOwnersAcc, (#id p, nid)))) (#ports n)
          val () = List.app (fn ch => collectNode (depth + 1, myCluster, ch)) (#children n)
          val () = List.app (fn e =>
            (GraphIoLimits.checkEdges (lim, DynArray.length rawEdges + 1);
             DynArray.push (rawEdges, e))) (#edges n)
        in
          ()
        end

      val () = List.app (fn ch => collectNode (1, 0, ch)) (#children root)
      val () = List.app (fn e =>
        (GraphIoLimits.checkEdges (lim, DynArray.length rawEdges + 1);
         DynArray.push (rawEdges, e))) (#edges root)

      fun resolveEndpoint (ep : string) : int =
        case StringTable.find (nodeIndex, ep) of
          SOME u => u
        | NONE =>
            (case StringTable.find (qualPortIndex, ep) of
               SOME u => u
             | NONE =>
                 (case StringTable.find (portIndex, ep) of
                    SOME (u, _) => u
                  | NONE => failVal ("ELK edge references unknown endpoint: " ^ ep)))

      val expandedCount = ref (IntInf.fromInt 0)
      val edgesAcc = DynArray.new (32, (0, 0, {id = "", sources = [], targets = [], labels = [], sections = [], junctionPoints = [], layoutOptions = [], properties = []} : elk_edge))
      val () =
        DynArray.app (fn (e : elk_edge) =>
          let
            val nSrc = IntInf.fromInt (length (#sources e))
            val nDst = IntInf.fromInt (length (#targets e))
            val nextTotal = !expandedCount + nSrc * nDst
            val () = GraphIoLimits.checkEdgesInf (lim, nextTotal)
            val () = expandedCount := nextTotal
            val resolvedDsts = map resolveEndpoint (#targets e)
          in
            List.app (fn s =>
              let val u = resolveEndpoint s
              in
                List.app (fn v => DynArray.push (edgesAcc, (u, v, e))) resolvedDsts
              end) (#sources e)
          end) rawEdges

      val edgesList = DynArray.toList edgesAcc

      val graph =
        Graph.fromEdgesWithLimits (GraphIoLimits.toGraphLimits lim) GraphCsr.Directed {
          nodes = DynArray.toList nodesArr,
          edges = edgesList
        }

      val hierarchy =
        if DynArray.length nodesArr = 0 then GraphHierarchy.empty ()
        else
          GraphHierarchy.fromParentArray {
            clusterCount = DynArray.length clusterParents,
            clusterParents = DynArray.toVector clusterParents,
            nodeClusters = DynArray.toVector nodeClusterAcc
          }
    in
      {
        graph = graph,
        hierarchy = hierarchy,
        nodeIds = DynArray.toList nodeIdsAcc,
        portOwners = DynArray.toList portOwnersAcc
      }
    end

  fun toGraph root = toGraphWithLimits GraphIoLimits.defaultLimits root

  fun fromGraph {rootId, layoutOptions, graph, hierarchy, nodeInfo, edgeInfo} : elk_node =
    let
      val edgesOut =
        List.rev (Graph.foldEdges (fn (eid, info, acc) =>
          let
            val ei = edgeInfo (eid, #data info)
            val srcNode = nodeInfo (#src info, Graph.nodeLabel (graph, #src info))
            val dstNode = nodeInfo (#dst info, Graph.nodeLabel (graph, #dst info))
            val srcId = case #srcPort ei of SOME p => p | NONE => #id srcNode
            val dstId = case #dstPort ei of SOME p => p | NONE => #id dstNode
            val lbls =
              case #label ei of
                NONE => []
              | SOME t => [{id = NONE, text = t, x = NONE, y = NONE, width = NONE, height = NONE, layoutOptions = []}]
          in
            {
              id = #id ei,
              sources = [srcId],
              targets = [dstId],
              labels = lbls,
              sections = #sections ei,
              junctionPoints = #junctionPoints ei,
              layoutOptions = #layoutOptions ei,
              properties = []
            } :: acc
          end) [] graph)

      fun mkLeaf (u : Graph.node_id) : elk_node =
        let
          val ni = nodeInfo (u, Graph.nodeLabel (graph, u))
          val lbls =
            case #label ni of
              NONE => []
            | SOME t => [{id = NONE, text = t, x = NONE, y = NONE, width = NONE, height = NONE, layoutOptions = []}]
        in
          ElkNode {
            id = #id ni,
            x = #x ni,
            y = #y ni,
            width = #width ni,
            height = #height ni,
            labels = lbls,
            ports = #ports ni,
            children = [],
            edges = [],
            layoutOptions = #layoutOptions ni,
            properties = []
          }
        end

      val children =
        case hierarchy of
          NONE => List.rev (Graph.foldNodes (fn (u, _, acc) => mkLeaf u :: acc) [] graph)
        | SOME h =>
            if GraphHierarchy.clusterCount h <= 1 then
              List.rev (Graph.foldNodes (fn (u, _, acc) => mkLeaf u :: acc) [] graph)
            else
              let
                val usedIds : unit StringTable.table = StringTable.new 64
                val () =
                  Graph.foldNodes (fn (u, nl, ()) =>
                    StringTable.insert (usedIds, #id (nodeInfo (u, nl)), ())) () graph
                fun freshClusterId (ch : int) : string =
                  let
                    val base = "cluster_" ^ Int.toString ch
                    fun pick k =
                      let val cand = if k = 0 then base else base ^ "_" ^ Int.toString k
                      in
                        case StringTable.find (usedIds, cand) of
                          NONE => (StringTable.insert (usedIds, cand, ()); cand)
                        | SOME () => pick (k + 1)
                      end
                  in
                    pick 0
                  end
                fun buildCluster (c : GraphHierarchy.cluster_id) : elk_node list =
                  let
                    val direct =
                      List.mapPartial (fn u =>
                        if Graph.hasNode (graph, u) then SOME (mkLeaf u) else NONE)
                        (GraphHierarchy.directNodes (h, c))
                    val subs =
                      map (fn ch =>
                        ElkNode {
                          id = freshClusterId ch,
                          x = NONE, y = NONE, width = NONE, height = NONE,
                          labels = [], ports = [],
                          children = buildCluster ch,
                          edges = [],
                          layoutOptions = [], properties = []
                        }) (GraphHierarchy.children (h, c))
                  in
                    direct @ subs
                  end
              in
                buildCluster (GraphHierarchy.root h)
              end
    in
      ElkNode {
        id = rootId,
        x = NONE, y = NONE, width = NONE, height = NONE,
        labels = [],
        ports = [],
        children = children,
        edges = edgesOut,
        layoutOptions = layoutOptions,
        properties = []
      }
    end
end
