(* Internal lossless span-preserving Concrete Syntax Tree (CST) for JSON, JSONC,
   and JSON5 documents. Shared by JsonDoc (M7) and JsonCursor (M8).

   Every byte of the original source text (after optional UTF-8 BOM) belongs to
   exactly one Clean raw_slice in document order, guaranteeing exact zero-edit
   round-trip identity: render (parse s) = s. *)
structure JsonCst =
struct
  type raw_slice = {startOff : int, endOff : int}

  datatype raw_text =
      Clean of raw_slice
    | Dirty of string

  datatype node =
      NNull of raw_text
    | NBool of bool * raw_text
    | NNumber of string * raw_text
    | NString of string * raw_text
    | NArray of {
        raw : raw_slice option,
        openTok : raw_text,
        items : arr_item list,
        trailingTrivia : raw_text,
        closeTok : raw_text
      }
    | NObject of {
        raw : raw_slice option,
        openTok : raw_text,
        members : obj_member list,
        trailingTrivia : raw_text,
        closeTok : raw_text
      }

  and arr_item = ArrItem of {
      leadTrivia : raw_text,
      value : node,
      afterValTrivia : raw_text,
      comma : raw_text option,
      inlineTrivia : raw_text
    }

  and obj_member = ObjMember of {
      leadTrivia : raw_text,
      key : string,
      keyRaw : raw_text,
      afterKeyTrivia : raw_text,
      colon : raw_text,
      beforeValTrivia : raw_text,
      value : node,
      afterValTrivia : raw_text,
      comma : raw_text option,
      inlineTrivia : raw_text
    }

  datatype doc = Doc of {
      source : string,
      cfg : JsonConfig.config,
      bom : bool,
      eol : string,
      leadTrivia : raw_text,
      root : node,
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

  fun sliceText (src : string, {startOff, endOff} : raw_slice) : string =
    if endOff <= startOff then ""
    else String.substring (src, startOff, endOff - startOff)

  fun rawToString (src : string, Clean sl) = sliceText (src, sl)
    | rawToString (_, Dirty s) = s

  fun pushRaw (src : string, buf : CharBuf.t, Clean {startOff, endOff}) =
        if endOff > startOff then
          CharBuf.pushSubstring (buf, Substring.substring (src, startOff, endOff - startOff))
        else ()
    | pushRaw (_, buf, Dirty s) = CharBuf.pushString (buf, s)

  fun detectEol (s : string) : string =
    let
      val n = size s
      fun go i =
        if i >= n then "\n"
        else
          let val c = String.sub (s, i)
          in
            if c = #"\r" then
              if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then "\r\n" else "\n"
            else if c = #"\n" then "\n"
            else go (i + 1)
          end
    in
      go 0
    end

  fun hasNewline (s : string) : bool =
    let
      val n = size s
      fun go i =
        if i >= n then false
        else
          let val c = String.sub (s, i)
          in c = #"\n" orelse c = #"\r" orelse go (i + 1) end
    in go 0 end

  (* Leading indentation (spaces/tabs) after the last newline in `s` *)
  fun trailingIndent (s : string) : string =
    let
      val n = size s
      fun findLastNl i =
        if i < 0 then 0
        else
          let val c = String.sub (s, i)
          in if c = #"\n" orelse c = #"\r" then i + 1 else findLastNl (i - 1) end
      val lineStart = findLastNl (n - 1)
      fun scanWs i =
        if i < n andalso (String.sub (s, i) = #" " orelse String.sub (s, i) = #"\t")
        then scanWs (i + 1) else i
      val wsEnd = scanWs lineStart
    in
      String.substring (s, lineStart, wsEnd - lineStart)
    end

  fun isWhitespaceOnly (s : string) : bool =
    CharVector.all (fn c => c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r") s

  (* Scan same-line inline trivia starting at `fromOff` up to (not including)
     newline or `limitOff`. Allows spaces, tabs, same-line // comment, and
     same-line /* ... */ comments. Keeps same-line inter-element whitespace as
     the next element's leadTrivia when no comment or newline follows. *)
  fun scanInlineEnd (src : string, fromOff : int, limitOff : int, allowComments : bool, isJson5 : bool) : int =
    let
      fun isLineSep j =
        let val c = String.sub (src, j)
        in
          c = #"\n" orelse c = #"\r"
          orelse (isJson5 andalso j + 2 < limitOff
                  andalso Char.ord c = 0xE2
                  andalso Char.ord (String.sub (src, j + 1)) = 0x80
                  andalso let val b2 = Char.ord (String.sub (src, j + 2))
                          in b2 = 0xA8 orelse b2 = 0xA9 end)
        end
      fun go (i, lastCommit) =
        if i >= limitOff then lastCommit
        else
          let val c = String.sub (src, i)
          in
            if c = #" " orelse c = #"\t" then go (i + 1, lastCommit)
            else if isLineSep i then i
            else if allowComments andalso c = #"/" andalso i + 1 < limitOff then
              let val c2 = String.sub (src, i + 1)
              in
                if c2 = #"/" then
                  let
                    fun toEol j =
                      if j >= limitOff then limitOff
                      else if isLineSep j then j
                      else toEol (j + 1)
                  in toEol (i + 2) end
                else if c2 = #"*" then
                  let
                    fun toClose j =
                      if j + 1 >= limitOff then lastCommit
                      else if isLineSep j then lastCommit
                      else if String.sub (src, j) = #"*" andalso String.sub (src, j + 1) = #"/" then
                        go (j + 2, j + 2)
                      else toClose (j + 1)
                  in toClose (i + 2) end
                else lastCommit
              end
            else lastCommit
          end
    in
      go (fromOff, fromOff)
    end

  (* ---- CST Parser over JsonLexer tokens ---- *)

  fun parseWith (cfg : JsonConfig.config) (src : string) : doc =
    let
      val n = size src
      val hasBom =
        n >= 3 andalso Char.ord (String.sub (src, 0)) = 0xEF
        andalso Char.ord (String.sub (src, 1)) = 0xBB
        andalso Char.ord (String.sub (src, 2)) = 0xBF
      val bomOff = if hasBom andalso JsonConfig.allowBomOf cfg then 3 else 0
      val dialect = JsonConfig.dialectOf cfg
      val allowComments = (dialect = JsonConfig.Jsonc orelse dialect = JsonConfig.Json5)
      val allowTrailing = allowComments
      val isJson5 = (dialect = JsonConfig.Json5)
      val limits = JsonConfig.limitsOf cfg

      (* Lex all non-comment tokens with exact byte spans *)
      fun collectTokens () =
        let
          val lex0 = JsonLexer.markEof (JsonLexer.feedBytes (JsonLexer.init (cfg, false), src))
          fun loop (lex, acc) =
            case JsonLexer.nextToken lex of
              JsonLexer.NeedMore _ =>
                raise JsonPos.JsonError {
                  category = JsonPos.Syntax, code = "E_EOF",
                  message = "unexpected end of input", span = JsonPos.emptySpan, context = NONE}
            | JsonLexer.Tok (JsonLexer.TComment _, _, lex') => loop (lex', acc)
            | JsonLexer.Tok (tok as JsonLexer.TEof, sp, _) => Vector.fromList (List.rev ((tok, sp) :: acc))
            | JsonLexer.Tok (tok, sp, lex') => loop (lex', (tok, sp) :: acc)
        in
          loop (lex0, [])
        end

      val toks = collectTokens ()
      val idx = ref 0
      fun peek () = Vector.sub (toks, !idx)
      fun bump () = let val t = Vector.sub (toks, !idx) in idx := !idx + 1; t end
      fun spStart (sp : JsonPos.span) = IntInf.toInt (#byteOffset (#startPos sp))
      fun spEnd (sp : JsonPos.span) = IntInf.toInt (#byteOffset (#endPos sp))
      fun clean (a, b) = Clean {startOff = a, endOff = b}

      fun fail (cat, code, msg, sp) =
        raise JsonPos.JsonError {category = cat, code = code, message = msg, span = sp, context = NONE}

      fun checkDepth (d, sp) =
        case #maxDepth limits of
          SOME lim =>
            if d > lim then fail (JsonPos.Limit, "E_MAX_DEPTH", "nesting depth exceeds maxDepth", sp) else ()
        | NONE => ()

      fun checkArrayItems (c, sp) =
        case #maxArrayItems limits of
          SOME lim =>
            if c > lim then fail (JsonPos.Limit, "E_MAX_ARRAY_ITEMS", "array exceeds maxArrayItems", sp) else ()
        | NONE => ()

      fun checkObjectMembers (c, sp) =
        case #maxObjectMembers limits of
          SOME lim =>
            if c > lim then fail (JsonPos.Limit, "E_MAX_OBJECT_MEMBERS", "object exceeds maxObjectMembers", sp) else ()
        | NONE => ()

      fun parseVal (depth : int) : node * int * int =
        let
          val (tok, sp) = bump ()
          val st = spStart sp
          val en = spEnd sp
        in
          case tok of
            JsonLexer.TNull => (NNull (clean (st, en)), st, en)
          | JsonLexer.TBool b => (NBool (b, clean (st, en)), st, en)
          | JsonLexer.TNumber s => (NNumber (s, clean (st, en)), st, en)
          | JsonLexer.TString s => (NString (s, clean (st, en)), st, en)
          | JsonLexer.TLBracket =>
              let
                val () = checkDepth (depth + 1, sp)
                val (items, trailStart, closeSp) = parseArrayItems (depth + 1, en, 0, [])
                val cStart = spStart closeSp
                val cEnd = spEnd closeSp
                val nd = NArray {
                  raw = SOME {startOff = st, endOff = cEnd},
                  openTok = clean (st, en),
                  items = items,
                  trailingTrivia = clean (trailStart, cStart),
                  closeTok = clean (cStart, cEnd)
                }
              in
                (nd, st, cEnd)
              end
          | JsonLexer.TLBrace =>
              let
                val () = checkDepth (depth + 1, sp)
                val (members, trailStart, closeSp) = parseObjectMembers (depth + 1, en, 0, JsonUtil.StrMap.empty, [])
                val cStart = spStart closeSp
                val cEnd = spEnd closeSp
                val nd = NObject {
                  raw = SOME {startOff = st, endOff = cEnd},
                  openTok = clean (st, en),
                  members = members,
                  trailingTrivia = clean (trailStart, cStart),
                  closeTok = clean (cStart, cEnd)
                }
              in
                (nd, st, cEnd)
              end
          | JsonLexer.TEof => fail (JsonPos.Syntax, "E_EOF", "unexpected end of input while expecting a value", sp)
          | _ => fail (JsonPos.Syntax, "E_VALUE", "expected a JSON value", sp)
        end

      and parseArrayItems (depth, cursorOff, count, acc) =
        let
          val (nextTok, nextSp) = peek ()
        in
          case nextTok of
            JsonLexer.TRBracket =>
              let val _ = bump () in (List.rev acc, cursorOff, nextSp) end
          | _ =>
              let
                val c' = count + 1
                val () = checkArrayItems (c', nextSp)
                val (vNode, vStart, vEnd) = parseVal depth
                val lead = clean (cursorOff, vStart)
                val (sepTok, sepSp) = peek ()
              in
                case sepTok of
                  JsonLexer.TComma =>
                    let
                      val _ = bump ()
                      val cmStart = spStart sepSp
                      val cmEnd = spEnd sepSp
                      val (_, afterTokSp) = peek ()
                      val nextStart = spStart afterTokSp
                      val inlEnd = scanInlineEnd (src, cmEnd, nextStart, allowComments, isJson5)
                      val item = ArrItem {
                        leadTrivia = lead,
                        value = vNode,
                        afterValTrivia = clean (vEnd, cmStart),
                        comma = SOME (clean (cmStart, cmEnd)),
                        inlineTrivia = clean (cmEnd, inlEnd)
                      }
                      val (peekAfter, peekAfterSp) = peek ()
                    in
                      case peekAfter of
                        JsonLexer.TRBracket =>
                          if allowTrailing then
                            let val _ = bump () in (List.rev (item :: acc), inlEnd, peekAfterSp) end
                          else
                            fail (JsonPos.Syntax, "E_TRAILING_COMMA",
                                  "trailing comma in array is not allowed in strict RFC 8259 JSON", peekAfterSp)
                      | _ => parseArrayItems (depth, inlEnd, c', item :: acc)
                    end
                | JsonLexer.TRBracket =>
                    let
                      val _ = bump ()
                      val closeStart = spStart sepSp
                      val inlEnd = scanInlineEnd (src, vEnd, closeStart, allowComments, isJson5)
                      val item = ArrItem {
                        leadTrivia = lead,
                        value = vNode,
                        afterValTrivia = clean (vEnd, vEnd),
                        comma = NONE,
                        inlineTrivia = clean (vEnd, inlEnd)
                      }
                    in
                      (List.rev (item :: acc), inlEnd, sepSp)
                    end
                | _ => fail (JsonPos.Syntax, "E_ARRAY_SEP", "expected ',' or ']' in array", sepSp)
              end
        end

      and parseObjKey () : string * int * int * JsonPos.span =
        let val (tok, sp) = bump ()
        in
          case tok of
            JsonLexer.TString k => (k, spStart sp, spEnd sp, sp)
          | JsonLexer.TIdent k => (k, spStart sp, spEnd sp, sp)
          | JsonLexer.TBool b =>
              if isJson5 then (if b then "true" else "false", spStart sp, spEnd sp, sp)
              else fail (JsonPos.Syntax, "E_KEY", "expected object key string", sp)
          | JsonLexer.TNull =>
              if isJson5 then ("null", spStart sp, spEnd sp, sp)
              else fail (JsonPos.Syntax, "E_KEY", "expected object key string", sp)
          | JsonLexer.TNumber s =>
              if isJson5 andalso (s = "Infinity" orelse s = "NaN") then (s, spStart sp, spEnd sp, sp)
              else fail (JsonPos.Syntax, "E_KEY", "expected object key string", sp)
          | _ => fail (JsonPos.Syntax, "E_KEY", "expected object property name", sp)
        end

      and parseObjectMembers (depth, cursorOff, count, seen, acc) =
        let
          val (nextTok, nextSp) = peek ()
        in
          case nextTok of
            JsonLexer.TRBrace =>
              let val _ = bump () in (List.rev acc, cursorOff, nextSp) end
          | _ =>
              let
                val c' = count + 1
                val () = checkObjectMembers (c', nextSp)
                val (key, kStart, kEnd, kSp) = parseObjKey ()
                val seen' =
                  case JsonConfig.duplicateKeysOf cfg of
                    JsonConfig.RejectDuplicate =>
                      (case JsonUtil.StrMap.find (seen, key) of
                         SOME () =>
                           fail (JsonPos.DuplicateKey, "E_DUPLICATE_KEY", "duplicate object key '" ^ key ^ "'", kSp)
                       | NONE => JsonUtil.StrMap.insert (seen, key, ()))
                  | _ => seen
                val (colTok, colSp) = bump ()
                val () =
                  case colTok of
                    JsonLexer.TColon => ()
                  | _ => fail (JsonPos.Syntax, "E_COLON", "expected ':' after object key", colSp)
                val colStart = spStart colSp
                val colEnd = spEnd colSp
                val (vNode, vStart, vEnd) = parseVal depth
                val lead = clean (cursorOff, kStart)
                val (sepTok, sepSp) = peek ()
              in
                case sepTok of
                  JsonLexer.TComma =>
                    let
                      val _ = bump ()
                      val cmStart = spStart sepSp
                      val cmEnd = spEnd sepSp
                      val (_, afterTokSp) = peek ()
                      val nextStart = spStart afterTokSp
                      val inlEnd = scanInlineEnd (src, cmEnd, nextStart, allowComments, isJson5)
                      val mem = ObjMember {
                        leadTrivia = lead,
                        key = key,
                        keyRaw = clean (kStart, kEnd),
                        afterKeyTrivia = clean (kEnd, colStart),
                        colon = clean (colStart, colEnd),
                        beforeValTrivia = clean (colEnd, vStart),
                        value = vNode,
                        afterValTrivia = clean (vEnd, cmStart),
                        comma = SOME (clean (cmStart, cmEnd)),
                        inlineTrivia = clean (cmEnd, inlEnd)
                      }
                      val (peekAfter, peekAfterSp) = peek ()
                    in
                      case peekAfter of
                        JsonLexer.TRBrace =>
                          if allowTrailing then
                            let val _ = bump () in (List.rev (mem :: acc), inlEnd, peekAfterSp) end
                          else
                            fail (JsonPos.Syntax, "E_TRAILING_COMMA",
                                  "trailing comma in object is not allowed in strict RFC 8259 JSON", peekAfterSp)
                      | _ => parseObjectMembers (depth, inlEnd, c', seen', mem :: acc)
                    end
                | JsonLexer.TRBrace =>
                    let
                      val _ = bump ()
                      val closeStart = spStart sepSp
                      val inlEnd = scanInlineEnd (src, vEnd, closeStart, allowComments, isJson5)
                      val mem = ObjMember {
                        leadTrivia = lead,
                        key = key,
                        keyRaw = clean (kStart, kEnd),
                        afterKeyTrivia = clean (kEnd, colStart),
                        colon = clean (colStart, colEnd),
                        beforeValTrivia = clean (colEnd, vStart),
                        value = vNode,
                        afterValTrivia = clean (vEnd, vEnd),
                        comma = NONE,
                        inlineTrivia = clean (vEnd, inlEnd)
                      }
                    in
                      (List.rev (mem :: acc), inlEnd, sepSp)
                    end
                | _ => fail (JsonPos.Syntax, "E_OBJECT_SEP", "expected ',' or '}' in object", sepSp)
              end
        end

      val (firstTok, firstSp) = peek ()
      val () =
        case firstTok of
          JsonLexer.TEof => fail (JsonPos.Syntax, "E_EMPTY", "empty JSON input", firstSp)
        | _ => ()
      val (rootNode, rootStart, rootEnd) = parseVal 0
      val (eofTok, eofSp) = peek ()
      val () =
        case eofTok of
          JsonLexer.TEof => ()
        | _ => fail (JsonPos.Syntax, "E_TRAILING", "unexpected trailing token after root value", eofSp)
    in
      Doc {
        source = src,
        cfg = cfg,
        bom = hasBom andalso bomOff = 3,
        eol = detectEol src,
        leadTrivia = clean (bomOff, rootStart),
        root = rootNode,
        trailTrivia = clean (rootEnd, n),
        rewritten = 0,
        inserted = 0,
        deleted = 0
      }
    end

  (* ---- Projection to Json.value ---- *)

  fun nodeToValue (nd : node) : Json.value =
    case nd of
      NNull _ => Json.Null
    | NBool (b, _) => Json.Bool b
    | NNumber (s, _) => Json.Number s
    | NString (s, _) => Json.String s
    | NArray {items, ...} => Json.Array (List.map (fn ArrItem it => nodeToValue (#value it)) items)
    | NObject {members, ...} => Json.Object (List.map (fn ObjMember m => (#key m, nodeToValue (#value m))) members)

  fun toValue (Doc d) = nodeToValue (#root d)

  (* ---- Fresh dirty node construction matching indentation & line ending ---- *)

  fun formatDirtyValue (v : Json.value, indentStr : string, step : string, eol : string) : node =
    let
      val escOpts = {canonical = false, asciiOnly = false, latin1Fallback = false}
      fun mk (curIndent, vl) =
        case vl of
          Json.Null => NNull (Dirty "null")
        | Json.Bool b => NBool (b, Dirty (if b then "true" else "false"))
        | Json.Number s =>
            if JsonUtil.isValidRfcNumber s then NNumber (s, Dirty s)
            else raise JsonPos.JsonError {
                   category = JsonPos.Serialization, code = "E_INVALID_NUMBER",
                   message = "invalid JSON number '" ^ s ^ "'",
                   span = JsonPos.emptySpan, context = NONE}
        | Json.String s => NString (s, Dirty (JsonUtil.escapeString escOpts s))
        | Json.Array [] =>
            NArray {raw = NONE, openTok = Dirty "[", items = [], trailingTrivia = Dirty "", closeTok = Dirty "]"}
        | Json.Array xs =>
            let
              val childIndent = curIndent ^ step
              val singleLine = step = ""
              val sepLead = if singleLine then " " else eol ^ childIndent
              val firstLead = if singleLine then "" else eol ^ childIndent
              val trail = if singleLine then "" else eol ^ curIndent
              fun buildItems (_, []) = []
                | buildItems (isFirst, [x]) =
                    [ArrItem {
                      leadTrivia = Dirty (if isFirst then firstLead else sepLead),
                      value = mk (childIndent, x),
                      afterValTrivia = Dirty "",
                      comma = NONE,
                      inlineTrivia = Dirty ""
                    }]
                | buildItems (isFirst, x :: rest) =
                    ArrItem {
                      leadTrivia = Dirty (if isFirst then firstLead else sepLead),
                      value = mk (childIndent, x),
                      afterValTrivia = Dirty "",
                      comma = SOME (Dirty ","),
                      inlineTrivia = Dirty ""
                    } :: buildItems (false, rest)
            in
              NArray {
                raw = NONE,
                openTok = Dirty "[",
                items = buildItems (true, xs),
                trailingTrivia = Dirty trail,
                closeTok = Dirty "]"
              }
            end
        | Json.Object [] =>
            NObject {raw = NONE, openTok = Dirty "{", members = [], trailingTrivia = Dirty "", closeTok = Dirty "}"}
        | Json.Object ms =>
            let
              val childIndent = curIndent ^ step
              val singleLine = step = ""
              val sepLead = if singleLine then " " else eol ^ childIndent
              val firstLead = if singleLine then "" else eol ^ childIndent
              val trail = if singleLine then "" else eol ^ curIndent
              val colonSp = if singleLine then ": " else " "
              fun buildMembers (_, []) = []
                | buildMembers (isFirst, [(k, x)]) =
                    [ObjMember {
                      leadTrivia = Dirty (if isFirst then firstLead else sepLead),
                      key = k,
                      keyRaw = Dirty (JsonUtil.escapeString escOpts k),
                      afterKeyTrivia = Dirty "",
                      colon = Dirty ":",
                      beforeValTrivia = Dirty (if singleLine then " " else colonSp),
                      value = mk (childIndent, x),
                      afterValTrivia = Dirty "",
                      comma = NONE,
                      inlineTrivia = Dirty ""
                    }]
                | buildMembers (isFirst, (k, x) :: rest) =
                    ObjMember {
                      leadTrivia = Dirty (if isFirst then firstLead else sepLead),
                      key = k,
                      keyRaw = Dirty (JsonUtil.escapeString escOpts k),
                      afterKeyTrivia = Dirty "",
                      colon = Dirty ":",
                      beforeValTrivia = Dirty (if singleLine then " " else colonSp),
                      value = mk (childIndent, x),
                      afterValTrivia = Dirty "",
                      comma = SOME (Dirty ","),
                      inlineTrivia = Dirty ""
                    } :: buildMembers (false, rest)
            in
              NObject {
                raw = NONE,
                openTok = Dirty "{",
                members = buildMembers (true, ms),
                trailingTrivia = Dirty trail,
                closeTok = Dirty "}"
              }
            end
    in
      mk (indentStr, v)
    end

  (* ---- Container formatting inference ---- *)

  fun inferObjStyle (src : string, members : obj_member list, trailingTrivia : raw_text,
                     parentIndent : string, eol : string, allowTrailing : bool) =
    let
      val trailStr = rawToString (src, trailingTrivia)
      val multiLine =
        hasNewline trailStr
        orelse List.exists (fn ObjMember m => hasNewline (rawToString (src, #leadTrivia m))) members
      val itemIndent =
        case members of
          ObjMember m :: _ =>
            let val lt = rawToString (src, #leadTrivia m)
            in if hasNewline lt then trailingIndent lt else parentIndent ^ "  " end
        | [] => parentIndent ^ "  "
      val beforeVal =
        case members of
          ObjMember m :: _ => rawToString (src, #beforeValTrivia m)
        | [] => " "
      val useTrailingComma =
        allowTrailing andalso
        (case List.rev members of
           ObjMember m :: _ => Option.isSome (#comma m)
         | [] => false)
      val step =
        if size itemIndent > size parentIndent andalso String.isPrefix parentIndent itemIndent then
          String.extract (itemIndent, size parentIndent, NONE)
        else "  "
    in
      {multiLine = multiLine, itemIndent = itemIndent, beforeVal = beforeVal,
       useTrailingComma = useTrailingComma, step = if multiLine then step else "", eol = eol}
    end

  fun inferArrStyle (src : string, items : arr_item list, trailingTrivia : raw_text,
                     parentIndent : string, eol : string, allowTrailing : bool) =
    let
      val trailStr = rawToString (src, trailingTrivia)
      val multiLine =
        hasNewline trailStr
        orelse List.exists (fn ArrItem it => hasNewline (rawToString (src, #leadTrivia it))) items
      val itemIndent =
        case items of
          ArrItem it :: _ =>
            let val lt = rawToString (src, #leadTrivia it)
            in if hasNewline lt then trailingIndent lt else parentIndent ^ "  " end
        | [] => parentIndent ^ "  "
      val useTrailingComma =
        allowTrailing andalso
        (case List.rev items of
           ArrItem it :: _ => Option.isSome (#comma it)
         | [] => false)
      val step =
        if size itemIndent > size parentIndent andalso String.isPrefix parentIndent itemIndent then
          String.extract (itemIndent, size parentIndent, NONE)
        else "  "
    in
      {multiLine = multiLine, itemIndent = itemIndent,
       useTrailingComma = useTrailingComma, step = if multiLine then step else "", eol = eol}
    end

  fun setMemberComma (ObjMember m, cm : raw_text option) =
    ObjMember {
      leadTrivia = #leadTrivia m, key = #key m, keyRaw = #keyRaw m,
      afterKeyTrivia = #afterKeyTrivia m, colon = #colon m, beforeValTrivia = #beforeValTrivia m,
      value = #value m, afterValTrivia = #afterValTrivia m, comma = cm, inlineTrivia = #inlineTrivia m
    }

  fun setItemComma (ArrItem it, cm : raw_text option) =
    ArrItem {
      leadTrivia = #leadTrivia it, value = #value it,
      afterValTrivia = #afterValTrivia it, comma = cm, inlineTrivia = #inlineTrivia it
    }

  fun ensureLastMemberComma [] = []
    | ensureLastMemberComma [m as ObjMember r] =
        (case #comma r of SOME _ => [m] | NONE => [setMemberComma (m, SOME (Dirty ","))])
    | ensureLastMemberComma (m :: ms) = m :: ensureLastMemberComma ms

  fun stripLastMemberComma [] = []
    | stripLastMemberComma [m] = [setMemberComma (m, NONE)]
    | stripLastMemberComma (m :: ms) = m :: stripLastMemberComma ms

  fun ensureLastItemComma [] = []
    | ensureLastItemComma [it as ArrItem r] =
        (case #comma r of SOME _ => [it] | NONE => [setItemComma (it, SOME (Dirty ","))])
    | ensureLastItemComma (it :: its) = it :: ensureLastItemComma its

  fun stripLastItemComma [] = []
    | stripLastItemComma [it] = [setItemComma (it, NONE)]
    | stripLastItemComma (it :: its) = it :: stripLastItemComma its

  fun mkNewMember (key : string, v : Json.value, style : {multiLine : bool, itemIndent : string, beforeVal : string, useTrailingComma : bool, step : string, eol : string}, isFirst : bool, hasComma : bool) : obj_member =
    let
      val escOpts = {canonical = false, asciiOnly = false, latin1Fallback = false}
      val lead =
        if #multiLine style then (#eol style) ^ (#itemIndent style)
        else if isFirst then "" else " "
    in
      ObjMember {
        leadTrivia = Dirty lead,
        key = key,
        keyRaw = Dirty (JsonUtil.escapeString escOpts key),
        afterKeyTrivia = Dirty "",
        colon = Dirty ":",
        beforeValTrivia = Dirty (#beforeVal style),
        value = formatDirtyValue (v, #itemIndent style, #step style, #eol style),
        afterValTrivia = Dirty "",
        comma = if hasComma then SOME (Dirty ",") else NONE,
        inlineTrivia = Dirty ""
      }
    end

  fun mkNewItem (v : Json.value, style : {multiLine : bool, itemIndent : string, useTrailingComma : bool, step : string, eol : string}, isFirst : bool, hasComma : bool) : arr_item =
    let
      val lead =
        if #multiLine style then (#eol style) ^ (#itemIndent style)
        else if isFirst then "" else " "
    in
      ArrItem {
        leadTrivia = Dirty lead,
        value = formatDirtyValue (v, #itemIndent style, #step style, #eol style),
        afterValTrivia = Dirty "",
        comma = if hasComma then SOME (Dirty ",") else NONE,
        inlineTrivia = Dirty ""
      }
    end

  (* Fix trailing commas and first-item leading space after a deletion *)
  fun fixMembersAfterDelete (src : string, members : obj_member list, useTrailing : bool, multiLine : bool) : obj_member list =
    case members of
      [] => []
    | ObjMember m :: rest =>
        let
          val m' =
            if not multiLine then
              let val lt = rawToString (src, #leadTrivia m)
              in
                if String.isPrefix " " lt then
                  ObjMember {
                    leadTrivia = Dirty (Ascii.trimLeft lt), key = #key m, keyRaw = #keyRaw m,
                    afterKeyTrivia = #afterKeyTrivia m, colon = #colon m, beforeValTrivia = #beforeValTrivia m,
                    value = #value m, afterValTrivia = #afterValTrivia m, comma = #comma m, inlineTrivia = #inlineTrivia m
                  }
                else ObjMember m
              end
            else ObjMember m
          val ms' = m' :: rest
        in
          if useTrailing then ms' else stripLastMemberComma ms'
        end

  fun fixItemsAfterDelete (src : string, items : arr_item list, useTrailing : bool, multiLine : bool) : arr_item list =
    case items of
      [] => []
    | ArrItem it :: rest =>
        let
          val it' =
            if not multiLine then
              let val lt = rawToString (src, #leadTrivia it)
              in
                if String.isPrefix " " lt then
                  ArrItem {
                    leadTrivia = Dirty (Ascii.trimLeft lt), value = #value it,
                    afterValTrivia = #afterValTrivia it, comma = #comma it, inlineTrivia = #inlineTrivia it
                  }
                else ArrItem it
              end
            else ArrItem it
          val its' = it' :: rest
        in
          if useTrailing then its' else stripLastItemComma its'
        end

  fun ensureMemberComma (m as ObjMember r) =
    case #comma r of SOME _ => m | NONE => setMemberComma (m, SOME (Dirty ","))

  fun ensureItemComma (it as ArrItem r) =
    case #comma r of SOME _ => it | NONE => setItemComma (it, SOME (Dirty ","))

  fun ensureLeadingNewline (src : string, r : raw_text, eol : string) : raw_text =
    let val s = rawToString (src, r)
    in if hasNewline s then r else Dirty (eol ^ s) end

  (* ---- Comment extraction & update helpers ---- *)

  fun splitCommentLines (isJson5 : bool, text : string) : string list =
    let
      val n = size text
      fun isLs j =
        isJson5 andalso j + 2 < n
        andalso Char.ord (String.sub (text, j)) = 0xE2
        andalso Char.ord (String.sub (text, j + 1)) = 0x80
        andalso let val b2 = Char.ord (String.sub (text, j + 2))
                in b2 = 0xA8 orelse b2 = 0xA9 end
      fun go (startIdx, i, acc) =
        if i >= n then List.rev (String.substring (text, startIdx, i - startIdx) :: acc)
        else
          let val c = String.sub (text, i)
          in
            if c = #"\n" then
              go (i + 1, i + 1, String.substring (text, startIdx, i - startIdx) :: acc)
            else if c = #"\r" then
              let val nextI = if i + 1 < n andalso String.sub (text, i + 1) = #"\n" then i + 2 else i + 1
              in go (nextI, nextI, String.substring (text, startIdx, i - startIdx) :: acc) end
            else if isLs i then
              go (i + 3, i + 3, String.substring (text, startIdx, i - startIdx) :: acc)
            else go (startIdx, i + 1, acc)
          end
    in
      go (0, 0, [])
    end

  fun validateCommentText (cfg : JsonConfig.config, text : string, allowNewlines : bool) : unit =
    if not (Utf8.isValid text) then
      raise JsonPos.JsonError {
        category = JsonPos.Utf8,
        code = "E_UTF8",
        message = "invalid UTF-8 byte sequence in JSON comment",
        span = JsonPos.emptySpan,
        context = NONE
      }
    else if not allowNewlines then
      if CharVector.exists (fn c => c = #"\n" orelse c = #"\r") text
         orelse (JsonConfig.dialectOf cfg = JsonConfig.Json5
                 andalso (String.isSubstring "\226\128\168" text orelse String.isSubstring "\226\128\169" text))
      then
        raise JsonPos.JsonError {
          category = JsonPos.Serialization,
          code = "E_COMMENT_NEWLINE",
          message = "inline // comment cannot contain line terminators",
          span = JsonPos.emptySpan,
          context = NONE
        }
      else ()
    else ()

  fun extractHeaderComment (trivia : string) : string option =
    let
      val n = size trivia
      fun collect (i, acc) =
        if i >= n then List.rev acc
        else
          let val c = String.sub (trivia, i)
          in
            if c = #"/" andalso i + 1 < n then
              let val c2 = String.sub (trivia, i + 1)
              in
                if c2 = #"/" then
                  let
                    fun toEol j =
                      if j >= n then j
                      else
                        let val ch = String.sub (trivia, j)
                        in if ch = #"\n" orelse ch = #"\r" then j else toEol (j + 1) end
                    val e = toEol (i + 2)
                    val body = Ascii.trim (String.substring (trivia, i + 2, e - (i + 2)))
                  in collect (e, body :: acc) end
                else if c2 = #"*" then
                  let
                    fun toClose j =
                      if j + 1 >= n then n
                      else if String.sub (trivia, j) = #"*" andalso String.sub (trivia, j + 1) = #"/" then j
                      else toClose (j + 1)
                    val e = toClose (i + 2)
                    val rawBody = String.substring (trivia, i + 2, e - (i + 2))
                    val nextI = if e + 2 <= n then e + 2 else n
                    val cleaned = List.map Ascii.trim (splitCommentLines (false, rawBody))
                    val nonEmpty =
                      case cleaned of
                        [single] => [single]
                      | ls => List.filter (fn l => size l > 0) ls
                    val acc' = List.foldl (fn (l, a) => l :: a) acc nonEmpty
                  in collect (nextI, acc') end
                else collect (i + 1, acc)
              end
            else collect (i + 1, acc)
          end
    in
      case collect (0, []) of
        [] => NONE
      | cs => SOME (String.concatWith "\n" cs)
    end

  fun replaceHeaderComment (cfg : JsonConfig.config, oldTrivia : string, commentOpt : string option, eol : string, isRoot : bool) : raw_text =
    let
      val hadLeadingNl = hasNewline oldTrivia
      val indent = if hadLeadingNl orelse isRoot then trailingIndent oldTrivia else ""
      val prefix = if isRoot then "" else eol
    in
      case commentOpt of
        NONE =>
          if isRoot then Dirty indent
          else if hadLeadingNl then Dirty (eol ^ indent)
          else Dirty (trailingIndent oldTrivia)
      | SOME text =>
          let
            val () = validateCommentText (cfg, text, true)
            val clines = splitCommentLines (JsonConfig.dialectOf cfg = JsonConfig.Json5, text)
            val formatted =
              String.concat (List.map (fn l =>
                if size l = 0 then indent ^ "//" ^ eol
                else indent ^ "// " ^ l ^ eol) clines)
          in
            Dirty (prefix ^ formatted ^ indent)
          end
    end

  fun extractInlineComment (trivia : string) : string option =
    let val t = Ascii.trim trivia
    in
      if String.isPrefix "//" t then
        SOME (Ascii.trimLeft (String.extract (t, 2, NONE)))
      else if String.isPrefix "/*" t andalso String.isSuffix "*/" t andalso size t >= 4 then
        SOME (Ascii.trim (String.substring (t, 2, size t - 4)))
      else NONE
    end

  fun replaceInlineComment (cfg : JsonConfig.config, commentOpt : string option) : raw_text =
    case commentOpt of
      NONE => Dirty ""
    | SOME text => (validateCommentText (cfg, text, false); Dirty (" // " ^ text))

  (* ---- Rendering & Diff Statistics ---- *)

  fun renderWithStats (Doc d) : string * diff_stats =
    let
      val src = #source d
      val buf = CharBuf.new (Int.max (64, size src))
      val preserved = ref 0
      fun emitRaw r =
        (case r of
           Clean {startOff, endOff} =>
             if endOff > startOff then preserved := !preserved + (endOff - startOff) else ()
         | Dirty _ => ();
         pushRaw (src, buf, r))
      fun emitNode nd =
        case nd of
          NNull r => emitRaw r
        | NBool (_, r) => emitRaw r
        | NNumber (_, r) => emitRaw r
        | NString (_, r) => emitRaw r
        | NArray {raw = SOME sl, ...} => emitRaw (Clean sl)
        | NArray {raw = NONE, openTok, items, trailingTrivia, closeTok} =>
            (emitRaw openTok;
             List.app (fn ArrItem it =>
               (emitRaw (#leadTrivia it);
                emitNode (#value it);
                emitRaw (#afterValTrivia it);
                Option.app emitRaw (#comma it);
                emitRaw (#inlineTrivia it))) items;
             emitRaw trailingTrivia;
             emitRaw closeTok)
        | NObject {raw = SOME sl, ...} => emitRaw (Clean sl)
        | NObject {raw = NONE, openTok, members, trailingTrivia, closeTok} =>
            (emitRaw openTok;
             List.app (fn ObjMember m =>
               (emitRaw (#leadTrivia m);
                emitRaw (#keyRaw m);
                emitRaw (#afterKeyTrivia m);
                emitRaw (#colon m);
                emitRaw (#beforeValTrivia m);
                emitNode (#value m);
                emitRaw (#afterValTrivia m);
                Option.app emitRaw (#comma m);
                emitRaw (#inlineTrivia m))) members;
             emitRaw trailingTrivia;
             emitRaw closeTok)
      val () = emitRaw (#leadTrivia d)
      val () = emitNode (#root d)
      val () = emitRaw (#trailTrivia d)
      val text = CharBuf.toString buf
      val stats : diff_stats = {
        totalBytes = size text,
        preservedBytes = !preserved,
        rewrittenNodes = #rewritten d,
        insertedNodes = #inserted d,
        deletedNodes = #deleted d
      }
    in
      (text, stats)
    end

  fun toString d = #1 (renderWithStats d)
  fun diffStats d = #2 (renderWithStats d)

  fun toBytes (d as Doc r) : Word8Vector.vector =
    let
      val text = toString d
      val full = if #bom r then "\239\187\191" ^ text else text
    in
      Byte.stringToBytes full
    end
end
