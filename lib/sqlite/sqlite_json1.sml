(* file: lib/sqlite/sqlite_json1.sml *)
(* SQLite 3 JSON1 scalar/aggregate functions and eponymous read-only virtual
   tables (`json_each`, `json_tree`) over `lib/json`, `lib/unicode`,
   `SqliteValue`, and `SqliteVtab`. *)
structure SqliteJson1 =
struct
  exception JsonError of string

  datatype arg_val =
      Plain of SqliteValue.value
    | JsonTagged of SqliteValue.value

  datatype path_step =
      KeyStep of string
    | IndexStep of int
    | TailStep of int
    | TailAppend

  datatype ('a, 'b) parse_res =
      ParseOk of 'a
    | ParseErr of 'b

  (* ---- JSON5-capable parser producing Json.value (with byte error offset) ---- *)

  fun decodeJson5 (s : string) : (Json.value, int * string) parse_res =
    let
      val n = String.size s
      fun at i = if i < n then String.sub (s, i) else #"\000"

      fun isWs c =
        c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
        orelse c = #"\011" orelse c = #"\012"

      fun skipWsAndComments i =
        if i >= n then i
        else
          let
            val c = at i
          in
            if isWs c then skipWsAndComments (i + 1)
            else if c = #"/" andalso at (i + 1) = #"/" then
              let
                fun skipLine j =
                  if j >= n then j
                  else if at j = #"\n" orelse at j = #"\r" then j + 1
                  else skipLine (j + 1)
              in
                skipWsAndComments (skipLine (i + 2))
              end
            else if c = #"/" andalso at (i + 1) = #"*" then
              let
                fun skipBlock j =
                  if j + 1 >= n then ~1
                  else if at j = #"*" andalso at (j + 1) = #"/" then j + 2
                  else skipBlock (j + 1)
                val nextI = skipBlock (i + 2)
              in
                if nextI < 0 then ~(i + 1) else skipWsAndComments nextI
              end
            else i
          end

      fun hexValOf c = Ascii.hexVal c

      fun parseHexDigits (i, count) =
        let
          fun loop (k, idx, acc) =
            if k >= count then SOME (acc, idx)
            else if idx >= n then NONE
            else
              case hexValOf (at idx) of
                NONE => NONE
              | SOME d => loop (k + 1, idx + 1, acc * 16 + d)
        in
          loop (0, i, 0)
        end

      fun parseString (quoteChar : char, startIdx : int) : (string * int, int * string) parse_res =
        let
          val buf = CharBuf.new 32
          fun loop i =
            if i >= n then ParseErr (i, "unterminated JSON string")
            else
              let
                val c = at i
              in
                if c = quoteChar then
                  ParseOk (CharBuf.contents buf, i + 1)
                else if c = #"\\" then
                  if i + 1 >= n then ParseErr (i, "unterminated escape in JSON string")
                  else
                    case at (i + 1) of
                      #"\"" => (CharBuf.pushChar (buf, #"\""); loop (i + 2))
                    | #"'" => (CharBuf.pushChar (buf, #"'"); loop (i + 2))
                    | #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (i + 2))
                    | #"/" => (CharBuf.pushChar (buf, #"/"); loop (i + 2))
                    | #"b" => (CharBuf.pushChar (buf, #"\b"); loop (i + 2))
                    | #"f" => (CharBuf.pushChar (buf, #"\f"); loop (i + 2))
                    | #"n" => (CharBuf.pushChar (buf, #"\n"); loop (i + 2))
                    | #"r" => (CharBuf.pushChar (buf, #"\r"); loop (i + 2))
                    | #"t" => (CharBuf.pushChar (buf, #"\t"); loop (i + 2))
                    | #"v" => (CharBuf.pushChar (buf, #"\011"); loop (i + 2))
                    | #"0" =>
                        if i + 2 < n andalso Ascii.isDigit (at (i + 2)) then
                          ParseErr (i, "invalid \\0 escape")
                        else
                          (CharBuf.pushChar (buf, #"\000"); loop (i + 2))
                    | #"\n" => loop (i + 2)
                    | #"\r" =>
                        if at (i + 2) = #"\n" then loop (i + 3) else loop (i + 2)
                    | #"x" =>
                        (case parseHexDigits (i + 2, 2) of
                           NONE => ParseErr (i + 2, "expected 2 hex digits")
                         | SOME (cp, nextI) =>
                             (CharBuf.pushString (buf, Utf8.encode cp); loop nextI))
                    | #"u" =>
                        (case parseHexDigits (i + 2, 4) of
                           NONE => ParseErr (i + 2, "expected 4 hex digits")
                         | SOME (c1, nextI) =>
                             if c1 >= 0xD800 andalso c1 <= 0xDBFF then
                               if nextI + 1 < n andalso at nextI = #"\\" andalso at (nextI + 1) = #"u" then
                                 (case parseHexDigits (nextI + 2, 4) of
                                    SOME (c2, nextI2) =>
                                      if c2 >= 0xDC00 andalso c2 <= 0xDFFF then
                                        let
                                          val cp = 0x10000 + (c1 - 0xD800) * 0x400 + (c2 - 0xDC00)
                                        in
                                          CharBuf.pushString (buf, Utf8.encode cp);
                                          loop nextI2
                                        end
                                      else ParseErr (nextI, "invalid low surrogate")
                                  | NONE => ParseErr (nextI + 2, "expected 4 hex digits"))
                               else ParseErr (i, "unpaired high surrogate")
                             else if c1 >= 0xDC00 andalso c1 <= 0xDFFF then
                               ParseErr (i, "unpaired low surrogate")
                             else
                               (CharBuf.pushString (buf, Utf8.encode c1); loop nextI))
                    | other =>
                        if Char.ord other < 0x20 then ParseErr (i + 1, "control char in escape")
                        else (CharBuf.pushChar (buf, other); loop (i + 2))
                else if Char.ord c < 0x20 then
                  ParseErr (i, "unescaped control character in string")
                else if Char.ord c < 0x80 then
                  (CharBuf.pushChar (buf, c); loop (i + 1))
                else
                  case Utf8.decode (s, i) of
                    SOME (_, k) =>
                      (CharBuf.pushString (buf, String.substring (s, i, k)); loop (i + k))
                  | NONE => ParseErr (i, "invalid UTF-8 in JSON string")
              end
        in
          loop startIdx
        end

      fun isIdentStart c =
        Ascii.isAlpha c orelse c = #"_" orelse c = #"$" orelse Char.ord c >= 0x80

      fun isIdentCont c =
        isIdentStart c orelse Ascii.isDigit c

      fun parseIdent (i : int) : (string * int) option =
        if i >= n orelse not (isIdentStart (at i)) then NONE
        else
          let
            fun loop j =
              if j < n andalso isIdentCont (at j) then loop (j + 1)
              else j
            val endI = loop (i + 1)
          in
            SOME (String.substring (s, i, endI - i), endI)
          end

      fun matchLiteral (i : int, lit : string) : bool =
        let
          val len = String.size lit
        in
          i + len <= n andalso String.substring (s, i, len) = lit
        end

      fun parseHexNumber (neg : bool, i : int) : (Json.value * int, int * string) parse_res =
        let
          fun loop (idx, acc : IntInf.int, count : int) =
            if idx >= n then (acc, idx, count)
            else
              case hexValOf (at idx) of
                NONE => (acc, idx, count)
              | SOME d =>
                  loop (idx + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 16), IntInf.fromInt d), count + 1)
          val (v, nextI, count) = loop (i, IntInf.fromInt 0, 0)
        in
          if count = 0 then ParseErr (i, "expected hex digits")
          else
            let
              val signed = if neg then IntInf.~ v else v
              val dec = String.map (fn #"~" => #"-" | c => c) (IntInf.toString signed)
            in
              ParseOk (Json.Number dec, nextI)
            end
        end

      fun parseNumberOrKeyword (i : int) : (Json.value * int, int * string) parse_res =
        let
          val (neg, hasSign, i1) =
            if at i = #"-" then (true, true, i + 1)
            else if at i = #"+" then (false, true, i + 1)
            else (false, false, i)
        in
          if matchLiteral (i1, "Infinity") then
            ParseOk (Json.Number (if neg then "-9e999" else "9e999"), i1 + 8)
          else if matchLiteral (i1, "NaN") then
            ParseOk (Json.Null, i1 + 3)
          else if at i1 = #"0" andalso (at (i1 + 1) = #"x" orelse at (i1 + 1) = #"X") then
            parseHexNumber (neg, i1 + 2)
          else
            let
              fun scanDigits j =
                if j < n andalso Ascii.isDigit (at j) then scanDigits (j + 1) else j
              val iIntEnd = scanDigits i1
              val hasInt = iIntEnd > i1
              val (hasDot, fracStart, fracEnd, afterFrac) =
                if iIntEnd < n andalso at iIntEnd = #"." then
                  let val fe = scanDigits (iIntEnd + 1)
                  in (true, iIntEnd + 1, fe, fe) end
                else (false, iIntEnd, iIntEnd, iIntEnd)
              val hasFrac = fracEnd > fracStart
            in
              if not (hasInt orelse hasFrac) then
                ParseErr (if hasSign then i1 else i, "expected JSON value")
              else
                let
                  val intPart =
                    if hasInt then
                      (* Strip leading zeros if JSON5 e.g. 00 -> 0 *)
                      let
                        val rawInt = String.substring (s, i1, iIntEnd - i1)
                        fun stripZeros idx =
                          if idx + 1 < String.size rawInt andalso String.sub (rawInt, idx) = #"0" then
                            stripZeros (idx + 1)
                          else String.extract (rawInt, idx, NONE)
                      in
                        stripZeros 0
                      end
                    else "0"
                  val fracPart =
                    if hasDot then
                      if hasFrac then "." ^ String.substring (s, fracStart, fracEnd - fracStart)
                      else ".0"
                    else ""
                  val (expPart, nextI) =
                    if afterFrac < n andalso (at afterFrac = #"e" orelse at afterFrac = #"E") then
                      let
                        val e0 = afterFrac + 1
                        val (eSign, e1) =
                          if at e0 = #"-" then ("-", e0 + 1)
                          else if at e0 = #"+" then ("+", e0 + 1)
                          else ("", e0)
                        val e2 = scanDigits e1
                      in
                        if e2 > e1 then
                          ("e" ^ eSign ^ String.substring (s, e1, e2 - e1), e2)
                        else
                          ("", ~1)
                      end
                    else ("", afterFrac)
                in
                  if nextI < 0 then ParseErr (afterFrac, "invalid exponent")
                  else
                    let
                      val signStr = if neg then "-" else ""
                    in
                      ParseOk (Json.Number (signStr ^ intPart ^ fracPart ^ expPart), nextI)
                    end
                end
            end
        end

      fun parseValue (i0 : int, depth : int) : (Json.value * int, int * string) parse_res =
        let
          val i = skipWsAndComments i0
        in
          if i < 0 then ParseErr (~i - 1, "unterminated block comment")
          else if i >= n then ParseErr (i, "unexpected end of JSON input")
          else
            case at i of
              #"{" =>
                if depth >= Json.maxDepth then ParseErr (i, "JSON nested too deeply")
                else parseObject (i + 1, depth + 1)
            | #"[" =>
                if depth >= Json.maxDepth then ParseErr (i, "JSON nested too deeply")
                else parseArray (i + 1, depth + 1)
            | #"\"" =>
                (case parseString (#"\"", i + 1) of
                   ParseOk (str, j) => ParseOk (Json.String str, j)
                 | ParseErr e => ParseErr e)
            | #"'" =>
                (case parseString (#"'", i + 1) of
                   ParseOk (str, j) => ParseOk (Json.String str, j)
                 | ParseErr e => ParseErr e)
            | #"t" =>
                if matchLiteral (i, "true") andalso (i + 4 >= n orelse not (isIdentCont (at (i + 4)))) then
                  ParseOk (Json.Bool true, i + 4)
                else ParseErr (i, "expected JSON value")
            | #"f" =>
                if matchLiteral (i, "false") andalso (i + 5 >= n orelse not (isIdentCont (at (i + 5)))) then
                  ParseOk (Json.Bool false, i + 5)
                else ParseErr (i, "expected JSON value")
            | #"n" =>
                if matchLiteral (i, "null") andalso (i + 4 >= n orelse not (isIdentCont (at (i + 4)))) then
                  ParseOk (Json.Null, i + 4)
                else ParseErr (i, "expected JSON value")
            | _ => parseNumberOrKeyword i
        end

      and parseArray (i0 : int, depth : int) : (Json.value * int, int * string) parse_res =
        let
          fun loop (i : int, acc : Json.value list) =
            let
              val j = skipWsAndComments i
            in
              if j < 0 then ParseErr (~j - 1, "unterminated block comment")
              else if j >= n then ParseErr (j, "unterminated array")
              else if at j = #"]" then ParseOk (Json.Array (List.rev acc), j + 1)
              else
                case parseValue (j, depth) of
                  ParseErr e => ParseErr e
                | ParseOk (v, k) =>
                    let
                      val k2 = skipWsAndComments k
                    in
                      if k2 < 0 then ParseErr (~k2 - 1, "unterminated block comment")
                      else if at k2 = #"," then loop (k2 + 1, v :: acc)
                      else if at k2 = #"]" then ParseOk (Json.Array (List.rev (v :: acc)), k2 + 1)
                      else ParseErr (k2, "expected , or ]")
                    end
            end
        in
          loop (i0, [])
        end

      and parseObject (i0 : int, depth : int) : (Json.value * int, int * string) parse_res =
        let
          fun loop (i : int, acc : (string * Json.value) list) =
            let
              val j = skipWsAndComments i
            in
              if j < 0 then ParseErr (~j - 1, "unterminated block comment")
              else if j >= n then ParseErr (j, "unterminated object")
              else if at j = #"}" then ParseOk (Json.Object (List.rev acc), j + 1)
              else
                let
                  val keyRes =
                    if at j = #"\"" then parseString (#"\"", j + 1)
                    else if at j = #"'" then parseString (#"'", j + 1)
                    else
                      case parseIdent j of
                        SOME pair => ParseOk pair
                      | NONE => ParseErr (j, "expected object key")
                in
                  case keyRes of
                    ParseErr e => ParseErr e
                  | ParseOk (kName, kEnd) =>
                      let
                        val colonPos = skipWsAndComments kEnd
                      in
                        if colonPos < 0 then ParseErr (~colonPos - 1, "unterminated block comment")
                        else if at colonPos <> #":" then ParseErr (colonPos, "expected :")
                        else
                          case parseValue (colonPos + 1, depth) of
                            ParseErr e => ParseErr e
                          | ParseOk (v, vEnd) =>
                              let
                                val afterPos = skipWsAndComments vEnd
                              in
                                if afterPos < 0 then ParseErr (~afterPos - 1, "unterminated block comment")
                                else if at afterPos = #"," then loop (afterPos + 1, (kName, v) :: acc)
                                else if at afterPos = #"}" then ParseOk (Json.Object (List.rev ((kName, v) :: acc)), afterPos + 1)
                                else ParseErr (afterPos, "expected , or }")
                              end
                      end
                end
            end
        in
          loop (i0, [])
        end
    in
      case parseValue (0, 0) of
        ParseErr e => ParseErr e
      | ParseOk (v, endIdx) =>
          let
            val tailIdx = skipWsAndComments endIdx
          in
            if tailIdx < 0 then ParseErr (~tailIdx - 1, "unterminated block comment")
            else if tailIdx < n then ParseErr (tailIdx, "trailing content after JSON value")
            else ParseOk v
          end
    end

  fun parseJsonStrictOrJson5 (s : string) : Json.value =
    (Json.decode s)
    handle Json.Syntax _ =>
      (case decodeJson5 s of
         ParseOk v => v
       | ParseErr (_, msg) => raise JsonError ("malformed JSON: " ^ msg))

  fun parseArgToJson (arg : arg_val) : Json.value =
    case arg of
      JsonTagged (SqliteValue.Text s) => parseJsonStrictOrJson5 s
    | JsonTagged (SqliteValue.Null) => Json.Null
    | JsonTagged (SqliteValue.Int i) =>
        let
          val s = SqliteValue.toText (SqliteValue.Int i)
        in
          Json.Number s
        end
    | JsonTagged (SqliteValue.Real r) =>
        if not (Real.isFinite r) then
          if Real.isNan r then Json.Null
          else if r < 0.0 then Json.Number "-9e999"
          else Json.Number "9e999"
        else Json.Number (SqliteValue.toText (SqliteValue.Real r))
    | JsonTagged (SqliteValue.Blob _) => raise JsonError "JSON cannot hold BLOB values"
    | Plain v =>
        case v of
          SqliteValue.Null => Json.Null
        | SqliteValue.Int i => Json.Number (SqliteValue.toText (SqliteValue.Int i))
        | SqliteValue.Real r =>
            if not (Real.isFinite r) then
              if Real.isNan r then Json.Null
              else if r < 0.0 then Json.Number "-9e999"
              else Json.Number "9e999"
            else Json.Number (SqliteValue.toText (SqliteValue.Real r))
        | SqliteValue.Text s => Json.String s
        | SqliteValue.Blob _ => raise JsonError "JSON cannot hold BLOB values"

  fun parseInputJsonVal (v : SqliteValue.value) : Json.value option =
    case v of
      SqliteValue.Null => NONE
    | SqliteValue.Blob _ => raise JsonError "JSON cannot hold BLOB values"
    | SqliteValue.Int i => SOME (Json.Number (SqliteValue.toText (SqliteValue.Int i)))
    | SqliteValue.Real r =>
        if not (Real.isFinite r) then NONE
        else SOME (Json.Number (SqliteValue.toText (SqliteValue.Real r)))
    | SqliteValue.Text s => SOME (parseJsonStrictOrJson5 s)

  fun jsonNumberToSql (numStr : string) : SqliteValue.value =
    let
      val isFloat =
        CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") numStr
      val smlStr =
        String.translate
          (fn #"-" => "~" | #"+" => "" | #"e" => "E" | c => String.str c)
          numStr
    in
      if not isFloat then
        case Int64.fromString smlStr of
          SOME iv => SqliteValue.Int iv
        | NONE =>
            (case Real.fromString smlStr of
               SOME rv => if Real.isNan rv then SqliteValue.Null else SqliteValue.Real rv
             | NONE => SqliteValue.Null)
      else
        case Real.fromString smlStr of
          SOME rv =>
            if Real.isNan rv then SqliteValue.Null
            else SqliteValue.Real rv
        | NONE =>
            if String.isSubstring "9e999" numStr orelse String.isSubstring "9E999" numStr then
              if String.size numStr > 0 andalso String.sub (numStr, 0) = #"-" then
                SqliteValue.Real Real.negInf
              else
                SqliteValue.Real Real.posInf
            else
              SqliteValue.Null
    end

  fun jsonToSqlVal (jv : Json.value) : SqliteValue.value =
    case jv of
      Json.Null => SqliteValue.Null
    | Json.Bool true => SqliteValue.Int (1 : Int64.int)
    | Json.Bool false => SqliteValue.Int (0 : Int64.int)
    | Json.Number s => jsonNumberToSql s
    | Json.String s => SqliteValue.Text s
    | Json.Array _ => SqliteValue.Text (Json.encode jv)
    | Json.Object _ => SqliteValue.Text (Json.encode jv)

  fun jsonTypeName (jv : Json.value) : string =
    case jv of
      Json.Null => "null"
    | Json.Bool true => "true"
    | Json.Bool false => "false"
    | Json.Number s =>
        if CharVector.exists (fn c => c = #"." orelse c = #"e" orelse c = #"E") s then "real"
        else
          let
            val smlStr = String.translate (fn #"-" => "~" | c => String.str c) s
          in
            case Int64.fromString smlStr of
              SOME _ => "integer"
            | NONE => "real"
          end
    | Json.String _ => "text"
    | Json.Array _ => "array"
    | Json.Object _ => "object"

  (* ---- JSON Path parsing and evaluation ---- *)

  fun parsePath (p : string) : path_step list =
    let
      val n = String.size p
      fun parseQuotedKey i =
        let
          val buf = CharBuf.new 16
          fun loop j =
            if j >= n then raise JsonError ("JSON path error near " ^ p)
            else
              let
                val c = String.sub (p, j)
              in
                if c = #"\"" then (CharBuf.contents buf, j + 1)
                else if c = #"\\" then
                  if j + 1 >= n then raise JsonError ("JSON path error near " ^ p)
                  else
                    let
                      val esc = String.sub (p, j + 1)
                    in
                      case esc of
                        #"\"" => (CharBuf.pushChar (buf, #"\""); loop (j + 2))
                      | #"\\" => (CharBuf.pushChar (buf, #"\\"); loop (j + 2))
                      | #"/" => (CharBuf.pushChar (buf, #"/"); loop (j + 2))
                      | #"b" => (CharBuf.pushChar (buf, #"\b"); loop (j + 2))
                      | #"f" => (CharBuf.pushChar (buf, #"\f"); loop (j + 2))
                      | #"n" => (CharBuf.pushChar (buf, #"\n"); loop (j + 2))
                      | #"r" => (CharBuf.pushChar (buf, #"\r"); loop (j + 2))
                      | #"t" => (CharBuf.pushChar (buf, #"\t"); loop (j + 2))
                      | _ => (CharBuf.pushChar (buf, esc); loop (j + 2))
                    end
                else
                  (CharBuf.pushChar (buf, c); loop (j + 1))
              end
        in
          loop i
        end
      fun loop (i, acc) =
        if i >= n then List.rev acc
        else
          let
            val c = String.sub (p, i)
          in
            if c = #"." then
              if i + 1 >= n then raise JsonError ("JSON path error near " ^ p)
              else if String.sub (p, i + 1) = #"\"" then
                let val (k, nextI) = parseQuotedKey (i + 2)
                in loop (nextI, KeyStep k :: acc) end
              else
                let
                  fun scanKey j =
                    if j >= n then j
                    else
                      let val ch = String.sub (p, j)
                      in if ch = #"." orelse ch = #"[" then j else scanKey (j + 1) end
                  val endI = scanKey (i + 1)
                in
                  if endI = i + 1 then raise JsonError ("JSON path error near " ^ p)
                  else loop (endI, KeyStep (String.substring (p, i + 1, endI - (i + 1))) :: acc)
                end
            else if c = #"[" then
              if i + 1 >= n then raise JsonError ("JSON path error near " ^ p)
              else if String.sub (p, i + 1) = #"#" then
                if i + 2 < n andalso String.sub (p, i + 2) = #"]" then
                  if i + 3 = n then List.rev (TailAppend :: acc)
                  else raise JsonError ("JSON path error near " ^ p)
                else if i + 3 < n andalso String.sub (p, i + 2) = #"-" then
                  let
                    fun scanD j =
                      if j < n andalso Ascii.isDigit (String.sub (p, j)) then scanD (j + 1) else j
                    val endD = scanD (i + 3)
                  in
                    if endD = i + 3 orelse endD >= n orelse String.sub (p, endD) <> #"]" then
                      raise JsonError ("JSON path error near " ^ p)
                    else
                      case Int.fromString (String.substring (p, i + 3, endD - (i + 3))) of
                        SOME offset =>
                          if offset <= 0 then raise JsonError ("JSON path error near " ^ p)
                          else loop (endD + 1, TailStep offset :: acc)
                      | NONE => raise JsonError ("JSON path error near " ^ p)
                  end
                else
                  raise JsonError ("JSON path error near " ^ p)
              else
                let
                  fun scanD j =
                    if j < n andalso Ascii.isDigit (String.sub (p, j)) then scanD (j + 1) else j
                  val endD = scanD (i + 1)
                in
                  if endD = i + 1 orelse endD >= n orelse String.sub (p, endD) <> #"]" then
                    raise JsonError ("JSON path error near " ^ p)
                  else
                    case Int.fromString (String.substring (p, i + 1, endD - (i + 1))) of
                      SOME idx => loop (endD + 1, IndexStep idx :: acc)
                    | NONE => raise JsonError ("JSON path error near " ^ p)
                end
            else
              raise JsonError ("JSON path error near " ^ p)
          end
    in
      if n = 0 orelse String.sub (p, 0) <> #"$" then
        raise JsonError ("JSON path error near " ^ p)
      else
        loop (1, [])
    end

  fun parseArrowPath (v : SqliteValue.value) : path_step list =
    case v of
      SqliteValue.Int i =>
        if i >= 0 then
          (let val ii = Int64.toInt i
           in [IndexStep ii]
           end
           handle Overflow => [IndexStep ~1])
        else
          [KeyStep (SqliteValue.toText v)]
    | SqliteValue.Real r =>
        [KeyStep (SqliteValue.toText (SqliteValue.Real r))]
    | SqliteValue.Text s =>
        if String.size s > 0 andalso String.sub (s, 0) = #"$" then
          parsePath s
        else if String.size s > 0 andalso String.sub (s, 0) = #"[" then
          parsePath ("$" ^ s)
        else if String.size s > 0 andalso CharVector.all Ascii.isDigit s then
          (case Int.fromString s of
             SOME idx => [IndexStep idx]
           | NONE => [IndexStep ~1])
        else
          [KeyStep s]
    | SqliteValue.Blob _ =>
        let val s = SqliteValue.toText v
        in
          if String.size s > 0 andalso String.sub (s, 0) = #"$" then
            parsePath s
          else if String.size s > 0 andalso String.sub (s, 0) = #"[" then
            parsePath ("$" ^ s)
          else if String.size s > 0 andalso CharVector.all Ascii.isDigit s then
            (case Int.fromString s of
               SOME idx => [IndexStep idx]
             | NONE => [IndexStep ~1])
          else
            [KeyStep s]
        end
    | SqliteValue.Null => []

  fun resolveArrayIdx (len : int, step : path_step) : int option =
    case step of
      IndexStep idx => if idx >= 0 andalso idx < len then SOME idx else NONE
    | TailStep off =>
        let val idx = len - off
        in if idx >= 0 andalso idx < len then SOME idx else NONE end
    | _ => NONE

  fun extractAtPath (jv : Json.value, steps : path_step list) : Json.value option =
    case steps of
      [] => SOME jv
    | step :: rest =>
        (case (jv, step) of
           (Json.Object kvs, KeyStep k) =>
             let
               fun findKey [] = NONE
                 | findKey ((key, v) :: xs) =
                     if key = k then SOME v else findKey xs
             in
               case findKey kvs of
                 NONE => NONE
               | SOME child => extractAtPath (child, rest)
             end
         | (Json.Array xs, _) =>
             (case resolveArrayIdx (List.length xs, step) of
                NONE => NONE
              | SOME idx => extractAtPath (List.nth (xs, idx), rest))
         | _ => NONE)

  datatype mutate_mode =
      MutInsert
    | MutReplace
    | MutSet

  fun mutateAtPath (mode : mutate_mode, jv : Json.value, steps : path_step list, newVal : Json.value) : Json.value =
    case steps of
      [] =>
        (case mode of
           MutInsert => jv
         | MutReplace => newVal
         | MutSet => newVal)
    | [lastStep] =>
        (case (jv, lastStep) of
           (Json.Object kvs, KeyStep k) =>
             let
               fun exists [] = false
                 | exists ((key, _) :: xs) = key = k orelse exists xs
               fun replaceFirst [] = []
                 | replaceFirst ((key, v) :: xs) =
                     if key = k then (key, newVal) :: xs
                     else (key, v) :: replaceFirst xs
             in
               if exists kvs then
                 (case mode of
                    MutInsert => jv
                  | MutReplace => Json.Object (replaceFirst kvs)
                  | MutSet => Json.Object (replaceFirst kvs))
               else
                 (case mode of
                    MutReplace => jv
                  | MutInsert => Json.Object (kvs @ [(k, newVal)])
                  | MutSet => Json.Object (kvs @ [(k, newVal)]))
             end
         | (Json.Array xs, TailAppend) =>
             (case mode of
                MutReplace => jv
              | MutInsert => Json.Array (xs @ [newVal])
              | MutSet => Json.Array (xs @ [newVal]))
         | (Json.Array xs, _) =>
             (case resolveArrayIdx (List.length xs, lastStep) of
                NONE => jv
              | SOME idx =>
                  (case mode of
                     MutInsert => jv
                   | MutReplace =>
                       Json.Array (List.tabulate (List.length xs, fn i => if i = idx then newVal else List.nth (xs, i)))
                   | MutSet =>
                       Json.Array (List.tabulate (List.length xs, fn i => if i = idx then newVal else List.nth (xs, i)))))
         | _ => jv)
    | step :: rest =>
        (case (jv, step) of
           (Json.Object kvs, KeyStep k) =>
             let
               fun updateFirst [] = []
                 | updateFirst ((key, v) :: xs) =
                     if key = k then (key, mutateAtPath (mode, v, rest, newVal)) :: xs
                     else (key, v) :: updateFirst xs
             in
               Json.Object (updateFirst kvs)
             end
         | (Json.Array xs, _) =>
             (case resolveArrayIdx (List.length xs, step) of
                NONE => jv
              | SOME idx =>
                  Json.Array
                    (List.tabulate
                       (List.length xs,
                        fn i => if i = idx then mutateAtPath (mode, List.nth (xs, i), rest, newVal)
                                else List.nth (xs, i))))
         | _ => jv)

  fun removeAtPath (jv : Json.value, steps : path_step list) : Json.value option =
    case steps of
      [] => NONE
    | [lastStep] =>
        (case (jv, lastStep) of
           (Json.Object kvs, KeyStep k) =>
             SOME (Json.Object (List.filter (fn (key, _) => key <> k) kvs))
         | (Json.Array xs, _) =>
             (case resolveArrayIdx (List.length xs, lastStep) of
                NONE => SOME jv
              | SOME idx =>
                  let
                    fun dropIdx (_, []) = []
                      | dropIdx (i, x :: rest) =
                          if i = idx then rest else x :: dropIdx (i + 1, rest)
                  in
                    SOME (Json.Array (dropIdx (0, xs)))
                  end)
         | _ => SOME jv)
    | step :: rest =>
        (case (jv, step) of
           (Json.Object kvs, KeyStep k) =>
             let
               fun updateFirst [] = []
                 | updateFirst ((key, v) :: xs) =
                     if key = k then
                       case removeAtPath (v, rest) of
                         NONE => xs
                       | SOME v2 => (key, v2) :: xs
                     else (key, v) :: updateFirst xs
             in
               SOME (Json.Object (updateFirst kvs))
             end
         | (Json.Array xs, _) =>
             (case resolveArrayIdx (List.length xs, step) of
                NONE => SOME jv
              | SOME idx =>
                  let
                    fun loop (_, []) = []
                      | loop (i, x :: restXs) =
                          if i = idx then
                            case removeAtPath (x, rest) of
                              NONE => restXs
                            | SOME x2 => x2 :: restXs
                          else x :: loop (i + 1, restXs)
                  in
                    SOME (Json.Array (loop (0, xs)))
                  end)
         | _ => SOME jv)

  (* ---- RFC 7396 JSON Merge Patch ---- *)

  fun mergePatch (target : Json.value, patch : Json.value) : Json.value =
    case patch of
      Json.Object patchKvs =>
        let
          val baseKvs =
            case target of
              Json.Object kvs => kvs
            | _ => []
          fun applyEntry ((k, pVal), accKvs) =
            case pVal of
              Json.Null => List.filter (fn (bk, _) => bk <> k) accKvs
            | _ =>
                let
                  fun findAndReplace ([], found, out) =
                        if found then List.rev out
                        else List.rev ((k, mergePatch (Json.Object [], pVal)) :: out)
                    | findAndReplace ((bk, bv) :: rest, found, out) =
                        if bk = k then
                          if found then findAndReplace (rest, true, out)
                          else findAndReplace (rest, true, (bk, mergePatch (bv, pVal)) :: out)
                        else findAndReplace (rest, found, (bk, bv) :: out)
                in
                  findAndReplace (accKvs, false, [])
                end
        in
          Json.Object (List.foldl applyEntry baseKvs patchKvs)
        end
    | _ => patch

  (* ---- Public scalar JSON1 functions ---- *)

  fun fnJson (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [v] =>
        (case parseInputJsonVal v of
           NONE => SqliteValue.Null
         | SOME jv => SqliteValue.Text (Json.encode jv))
    | _ => raise JsonError "json() takes 1 argument"

  fun fnJsonArrayTagged (args : arg_val list) : SqliteValue.value =
    SqliteValue.Text (Json.encode (Json.Array (List.map parseArgToJson args)))

  fun fnJsonArray (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonArrayTagged (List.map Plain args)

  fun fnJsonObjectTagged (args : arg_val list) : SqliteValue.value =
    let
      fun pairUp ([], acc) = List.rev acc
        | pairUp ([_], _) = raise JsonError "json_object() requires an even number of arguments"
        | pairUp (kArg :: vArg :: rest, acc) =
            let
              val keyVal =
                case kArg of
                  Plain v => v
                | JsonTagged v => v
              val keyStr =
                case keyVal of
                  SqliteValue.Text s => s
                | _ => raise JsonError "json_object() labels must be TEXT"
              val jv = parseArgToJson vArg
            in
              pairUp (rest, (keyStr, jv) :: acc)
            end
    in
      SqliteValue.Text (Json.encode (Json.Object (pairUp (args, []))))
    end

  fun fnJsonObject (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonObjectTagged (List.map Plain args)

  fun fnJsonArrayLength (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [x] =>
        (case parseInputJsonVal x of
           NONE => SqliteValue.Null
         | SOME (Json.Array xs) => SqliteValue.Int (Int64.fromInt (List.length xs))
         | SOME _ => SqliteValue.Int (0 : Int64.int))
    | [x, p] =>
        (case (parseInputJsonVal x, p) of
           (NONE, _) => SqliteValue.Null
         | (_, SqliteValue.Null) => SqliteValue.Null
         | (SOME jv, SqliteValue.Text pStr) =>
             (case extractAtPath (jv, parsePath pStr) of
                NONE => SqliteValue.Null
              | SOME (Json.Array xs) => SqliteValue.Int (Int64.fromInt (List.length xs))
              | SOME _ => SqliteValue.Int (0 : Int64.int))
         | (SOME _, _) => raise JsonError "JSON path must be TEXT")
    | _ => raise JsonError "json_array_length() requires 1 or 2 arguments"

  fun fnJsonErrorPosition (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [SqliteValue.Null] => SqliteValue.Null
    | [SqliteValue.Blob _] => raise JsonError "JSON cannot hold BLOB values"
    | [v] =>
        let
          val s = SqliteValue.toText v
        in
          case decodeJson5 s of
            ParseOk _ => SqliteValue.Int (0 : Int64.int)
          | ParseErr (pos, _) => SqliteValue.Int (Int64.fromInt (pos + 1))
        end
    | _ => raise JsonError "json_error_position() requires 1 argument"

  fun fnJsonValid (args : SqliteValue.value list) : SqliteValue.value =
    let
      fun check (v : SqliteValue.value, flags : int) : SqliteValue.value =
        if flags <= 0 orelse flags > 15 then
          raise JsonError "FLAGS parameter to json_valid() must be between 1 and 15"
        else
          case v of
            SqliteValue.Null => SqliteValue.Null
          | SqliteValue.Blob _ => SqliteValue.Int (0 : Int64.int)
          | _ =>
              let
                val s = SqliteValue.toText v
                val strictOk =
                  ((Json.decode s; true) handle Json.Syntax _ => false)
                val json5Ok =
                  if strictOk then true
                  else case decodeJson5 s of ParseOk _ => true | ParseErr _ => false
                val allowRfc = (flags mod 2) = 1
                val allowJson5 = ((flags div 2) mod 2) = 1
                val ok =
                  (allowRfc andalso strictOk)
                  orelse (allowJson5 andalso json5Ok)
              in
                SqliteValue.Int (if ok then 1 : Int64.int else 0 : Int64.int)
              end
    in
      case args of
        [v] => check (v, 1)
      | [v, SqliteValue.Null] => SqliteValue.Null
      | [v, fVal] => check (v, Int64.toInt (SqliteValue.toInt64 fVal) handle Overflow => 0)
      | _ => raise JsonError "json_valid() requires 1 or 2 arguments"
    end

  fun fnJsonType (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [v] =>
        (case parseInputJsonVal v of
           NONE => SqliteValue.Null
         | SOME jv => SqliteValue.Text (jsonTypeName jv))
    | [v, p] =>
        (case (parseInputJsonVal v, p) of
           (NONE, _) => SqliteValue.Null
         | (_, SqliteValue.Null) => SqliteValue.Null
         | (SOME jv, SqliteValue.Text pStr) =>
             (case extractAtPath (jv, parsePath pStr) of
                NONE => SqliteValue.Null
              | SOME target => SqliteValue.Text (jsonTypeName target))
         | (SOME _, _) => raise JsonError "JSON path must be TEXT")
    | _ => raise JsonError "json_type() requires 1 or 2 arguments"

  fun isJsonContainer (jv : Json.value) : bool =
    case jv of
      Json.Array _ => true
    | Json.Object _ => true
    | _ => false

  fun fnJsonExtractWithSubtype (args : SqliteValue.value list) : SqliteValue.value * bool =
    case args of
      [] => raise JsonError "json_extract() requires at least 1 argument"
    | [x] =>
        (case parseInputJsonVal x of
           NONE => (SqliteValue.Null, false)
         | SOME jv => (jsonToSqlVal jv, isJsonContainer jv))
    | x :: [p] =>
        (case (parseInputJsonVal x, p) of
           (NONE, _) => (SqliteValue.Null, false)
         | (_, SqliteValue.Null) => (SqliteValue.Null, false)
         | (SOME jv, SqliteValue.Text pStr) =>
             (case extractAtPath (jv, parsePath pStr) of
                NONE => (SqliteValue.Null, false)
              | SOME target => (jsonToSqlVal target, isJsonContainer target))
         | (SOME _, _) => raise JsonError "JSON path must be TEXT")
    | x :: paths =>
        (case parseInputJsonVal x of
           NONE => (SqliteValue.Null, false)
         | SOME jv =>
             if List.exists SqliteValue.isNull paths then (SqliteValue.Null, false)
             else
               let
                 fun evalOne p =
                   case p of
                     SqliteValue.Text pStr =>
                       (case extractAtPath (jv, parsePath pStr) of
                          NONE => Json.Null
                        | SOME target => target)
                   | _ => raise JsonError "JSON path must be TEXT"
               in
                 (SqliteValue.Text (Json.encode (Json.Array (List.map evalOne paths))), true)
               end)

  fun fnJsonExtract (args : SqliteValue.value list) : SqliteValue.value =
    #1 (fnJsonExtractWithSubtype args)

  fun fnJsonExtractArrow (x : SqliteValue.value, p : SqliteValue.value) : SqliteValue.value =
    case (parseInputJsonVal x, p) of
      (NONE, _) => SqliteValue.Null
    | (_, SqliteValue.Null) => SqliteValue.Null
    | (SOME jv, _) =>
        (case extractAtPath (jv, parseArrowPath p) of
           NONE => SqliteValue.Null
         | SOME target => SqliteValue.Text (Json.encode target))

  fun fnJsonExtractArrowText (x : SqliteValue.value, p : SqliteValue.value) : SqliteValue.value =
    case (parseInputJsonVal x, p) of
      (NONE, _) => SqliteValue.Null
    | (_, SqliteValue.Null) => SqliteValue.Null
    | (SOME jv, _) =>
        (case extractAtPath (jv, parseArrowPath p) of
           NONE => SqliteValue.Null
         | SOME target => jsonToSqlVal target)

  fun applyMutate (mode : mutate_mode, args : arg_val list) : SqliteValue.value =
    case args of
      [] => raise JsonError "missing JSON input argument"
    | xArg :: rest =>
        let
          val xVal = case xArg of Plain v => v | JsonTagged v => v
        in
          case parseInputJsonVal xVal of
            NONE => SqliteValue.Null
          | SOME initJv =>
              let
                fun stepPairs ([], jv) = jv
                  | stepPairs ([_], _) = raise JsonError "expected path/value pairs"
                  | stepPairs (pArg :: vArg :: more, jv) =
                      let
                        val pVal = case pArg of Plain v => v | JsonTagged v => v
                      in
                        case pVal of
                          SqliteValue.Null => stepPairs (more, jv)
                        | SqliteValue.Text pStr =>
                            let
                              val steps = parsePath pStr
                              val newVal = parseArgToJson vArg
                              val nextJv = mutateAtPath (mode, jv, steps, newVal)
                            in
                              stepPairs (more, nextJv)
                            end
                        | _ => raise JsonError "JSON path must be TEXT"
                      end
              in
                SqliteValue.Text (Json.encode (stepPairs (rest, initJv)))
              end
        end

  fun fnJsonInsertTagged (args : arg_val list) : SqliteValue.value = applyMutate (MutInsert, args)
  fun fnJsonReplaceTagged (args : arg_val list) : SqliteValue.value = applyMutate (MutReplace, args)
  fun fnJsonSetTagged (args : arg_val list) : SqliteValue.value = applyMutate (MutSet, args)

  fun fnJsonInsert (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonInsertTagged (List.map Plain args)

  fun fnJsonReplace (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonReplaceTagged (List.map Plain args)

  fun fnJsonSet (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonSetTagged (List.map Plain args)

  fun fnJsonRemove (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [] => raise JsonError "json_remove() requires at least 1 argument"
    | x :: paths =>
        (case parseInputJsonVal x of
           NONE => SqliteValue.Null
         | SOME initJv =>
             let
               fun step ([], SOME jv) = SOME jv
                 | step (_, NONE) = NONE
                 | step (p :: rest, SOME jv) =
                     case p of
                       SqliteValue.Null => NONE
                     | SqliteValue.Text pStr => step (rest, removeAtPath (jv, parsePath pStr))
                     | _ => raise JsonError "JSON path must be TEXT"
             in
               case step (paths, SOME initJv) of
                 NONE => SqliteValue.Null
               | SOME res => SqliteValue.Text (Json.encode res)
             end)

  fun fnJsonPatch (args : SqliteValue.value list) : SqliteValue.value =
    case args of
      [tVal, pVal] =>
        (case (parseInputJsonVal tVal, parseInputJsonVal pVal) of
           (NONE, _) => SqliteValue.Null
         | (_, NONE) => SqliteValue.Null
         | (SOME targetJv, SOME patchJv) =>
             SqliteValue.Text (Json.encode (mergePatch (targetJv, patchJv))))
    | _ => raise JsonError "json_patch() requires 2 arguments"

  fun fnJsonQuoteTagged (args : arg_val list) : SqliteValue.value =
    case args of
      [arg] => SqliteValue.Text (Json.encode (parseArgToJson arg))
    | _ => raise JsonError "json_quote() requires 1 argument"

  fun fnJsonQuote (args : SqliteValue.value list) : SqliteValue.value =
    fnJsonQuoteTagged (List.map Plain args)

  (* ---- Aggregate / Window accumulators ---- *)

  type group_array_acc = Json.value list ref

  fun groupArrayNew () : group_array_acc = ref []

  fun groupArrayStepTagged (acc : group_array_acc, arg : arg_val) : unit =
    acc := parseArgToJson arg :: (!acc)

  fun groupArrayStep (acc : group_array_acc, v : SqliteValue.value) : unit =
    groupArrayStepTagged (acc, Plain v)

  fun groupArrayInverse (acc : group_array_acc, _ : SqliteValue.value) : unit =
    let
      fun dropLast [] = []
        | dropLast [_] = []
        | dropLast (x :: xs) = x :: dropLast xs
    in
      acc := dropLast (!acc)
    end

  fun groupArrayValue (acc : group_array_acc) : SqliteValue.value =
    SqliteValue.Text (Json.encode (Json.Array (List.rev (!acc))))

  fun groupArrayFinal (acc : group_array_acc) : SqliteValue.value =
    groupArrayValue acc

  type group_object_acc = (string * Json.value) list ref

  fun groupObjectNew () : group_object_acc = ref []

  fun groupObjectStepTagged (acc : group_object_acc, kVal : SqliteValue.value, vArg : arg_val) : unit =
    case kVal of
      SqliteValue.Null => ()
    | SqliteValue.Blob _ => raise JsonError "json_group_object() labels must be TEXT"
    | _ =>
        let
          val kStr = SqliteValue.toText kVal
          val jv = parseArgToJson vArg
        in
          acc := (kStr, jv) :: (!acc)
        end

  fun groupObjectStep (acc : group_object_acc, kVal : SqliteValue.value, vVal : SqliteValue.value) : unit =
    groupObjectStepTagged (acc, kVal, Plain vVal)

  fun groupObjectValue (acc : group_object_acc) : SqliteValue.value =
    SqliteValue.Text (Json.encode (Json.Object (List.rev (!acc))))

  fun groupObjectFinal (acc : group_object_acc) : SqliteValue.value =
    groupObjectValue acc

  (* ---- Eponymous read-only virtual tables: json_each and json_tree ---- *)

  type vtab_row =
    {key : SqliteValue.value,
     value : SqliteValue.value,
     typ : SqliteValue.value,
     atom : SqliteValue.value,
     id : Int64.int,
     parent : SqliteValue.value,
     fullkey : SqliteValue.value,
     path : SqliteValue.value}

  fun quotePathKey (k : string) : string =
    let
      fun isSimpleChar c =
        Ascii.isAlphaNum c orelse c = #"_" orelse c = #"$"
      val isSimple =
        String.size k > 0 andalso CharVector.all isSimpleChar k
    in
      if isSimple then "." ^ k
      else "." ^ Json.encode (Json.String k)
    end

  fun atomOfJson (jv : Json.value) : SqliteValue.value =
    case jv of
      Json.Array _ => SqliteValue.Null
    | Json.Object _ => SqliteValue.Null
    | _ => jsonToSqlVal jv

  fun makeVtabRow (keyVal : SqliteValue.value, jv : Json.value, id : int,
                   parentOpt : int option, fullkeyStr : string, pathStr : string) : vtab_row =
    {key = keyVal,
     value = jsonToSqlVal jv,
     typ = SqliteValue.Text (jsonTypeName jv),
     atom = atomOfJson jv,
     id = Int64.fromInt id,
     parent =
       (case parentOpt of
          NONE => SqliteValue.Null
        | SOME pid => SqliteValue.Int (Int64.fromInt pid)),
     fullkey = SqliteValue.Text fullkeyStr,
     path = SqliteValue.Text pathStr}

  fun resolveTargetWithContext (jv : Json.value, steps : path_step list)
      : (Json.value * SqliteValue.value * string * string) option =
    let
      fun walk (cur : Json.value, rem : path_step list, curKey : SqliteValue.value,
                curFull : string, curParentPath : string) =
        case rem of
          [] => SOME (cur, curKey, curFull, curParentPath)
        | step :: rest =>
            (case (cur, step) of
               (Json.Object kvs, KeyStep k) =>
                 let
                   fun findK [] = NONE
                     | findK ((key, v) :: xs) = if key = k then SOME v else findK xs
                 in
                   case findK kvs of
                     NONE => NONE
                   | SOME child =>
                       walk (child, rest, SqliteValue.Text k, curFull ^ quotePathKey k, curFull)
                 end
             | (Json.Array xs, _) =>
                 (case resolveArrayIdx (List.length xs, step) of
                    NONE => NONE
                  | SOME idx =>
                      walk (List.nth (xs, idx), rest, SqliteValue.Int (Int64.fromInt idx),
                            curFull ^ "[" ^ Int.toString idx ^ "]", curFull))
             | _ => NONE)
    in
      walk (jv, steps, SqliteValue.Null, "$", "$")
    end

  fun buildEachRows (rootJv : Json.value, pathOpt : string option) : vtab_row vector =
    let
      val steps = case pathOpt of NONE => [] | SOME p => parsePath p
    in
      case resolveTargetWithContext (rootJv, steps) of
        NONE => Vector.fromList []
      | SOME (target, keyVal, fullPath, parentPath) =>
          (case target of
             Json.Array xs =>
               let
                 fun build (i, [], acc) = List.rev acc
                   | build (i, x :: rest, acc) =
                       let
                         val fk = fullPath ^ "[" ^ Int.toString i ^ "]"
                         val r = makeVtabRow (SqliteValue.Int (Int64.fromInt i), x, i + 1, NONE, fk, fullPath)
                       in
                         build (i + 1, rest, r :: acc)
                       end
               in
                 Vector.fromList (build (0, xs, []))
               end
           | Json.Object kvs =>
               let
                 fun build (i, [], acc) = List.rev acc
                   | build (i, (k, v) :: rest, acc) =
                       let
                         val fk = fullPath ^ quotePathKey k
                         val r = makeVtabRow (SqliteValue.Text k, v, i + 1, NONE, fk, fullPath)
                       in
                         build (i + 1, rest, r :: acc)
                       end
               in
                 Vector.fromList (build (0, kvs, []))
               end
           | _ =>
               Vector.fromList [makeVtabRow (keyVal, target, 0, NONE, fullPath, parentPath)])
    end

  fun buildTreeRows (rootJv : Json.value, pathOpt : string option) : vtab_row vector =
    let
      val steps = case pathOpt of NONE => [] | SOME p => parsePath p
    in
      case resolveTargetWithContext (rootJv, steps) of
        NONE => Vector.fromList []
      | SOME (target, keyVal, fullPath, parentPath) =>
          let
            val nextId = ref 0
            val rows = ref ([] : vtab_row list)
            fun emit (kv, jv, parentOpt, fk, pth) =
              let
                val myId = !nextId
                val () = nextId := myId + 1
                val r = makeVtabRow (kv, jv, myId, parentOpt, fk, pth)
                val () = rows := r :: (!rows)
              in
                case jv of
                  Json.Array xs =>
                    let
                      fun loop (_, []) = ()
                        | loop (i, x :: rest) =
                            (emit (SqliteValue.Int (Int64.fromInt i), x, SOME myId,
                                   fk ^ "[" ^ Int.toString i ^ "]", fk);
                             loop (i + 1, rest))
                    in
                      loop (0, xs)
                    end
                | Json.Object kvs =>
                    List.app
                      (fn (k, v) =>
                         emit (SqliteValue.Text k, v, SOME myId, fk ^ quotePathKey k, fk))
                      kvs
                | _ => ()
              end
            val () = emit (keyVal, target, NONE, fullPath, parentPath)
          in
            Vector.fromList (List.rev (!rows))
          end
    end

  fun makeJsonVtabModule (isTree : bool) : SqliteVtab.module_impl =
    let
      val schemaSql =
        "CREATE TABLE x(key,value,type,atom,id,parent,fullkey,path,root HIDDEN,path HIDDEN)"

      fun bestIndex (info : SqliteVtab.index_info) : SqliteVtab.index_plan =
        let
          val constraints = #constraints info
          val hasRoot =
            List.exists
              (fn c => #usable c andalso #col c = 8 andalso #cOp c = SqliteVtab.Eq)
              constraints
          val hasPath =
            List.exists
              (fn c => #usable c andalso #col c = 9 andalso #cOp c = SqliteVtab.Eq)
              constraints
          val rootArgIdx = if hasRoot then 1 else 0
          val pathArgIdx = if hasPath then (if hasRoot then 2 else 1) else 0
          val usedRoot = ref false
          val usedPath = ref false
          fun mapConstraint (c : SqliteVtab.index_constraint) : SqliteVtab.constraint_usage =
            if #usable c andalso #cOp c = SqliteVtab.Eq andalso #col c = 8 andalso not (!usedRoot) then
              (usedRoot := true; {argvIndex = SOME rootArgIdx, omit = true})
            else if #usable c andalso #cOp c = SqliteVtab.Eq andalso #col c = 9 andalso not (!usedPath) then
              (usedPath := true; {argvIndex = SOME pathArgIdx, omit = true})
            else
              {argvIndex = NONE, omit = false}
          val usage = List.map mapConstraint constraints
          val idxNum = (if hasRoot then 1 else 0) + (if hasPath then 2 else 0)
        in
          {usage = usage,
           idxNum = idxNum,
           idxStr = "",
           orderByConsumed = false,
           estimatedCost = if hasRoot then 1.0 else 1.0e10,
           estimatedRows = if hasRoot then 25 : Int64.int else 1000000 : Int64.int,
           unique = false}
        end

      fun openCursor () : SqliteVtab.cursor =
        let
          val rowsRef : vtab_row vector ref = ref (Vector.fromList [])
          val posRef : int ref = ref 0
          val rootArgRef : SqliteValue.value ref = ref SqliteValue.Null
          val pathArgRef : SqliteValue.value ref = ref SqliteValue.Null

          fun filter (idxNum : int, _ : string, args : SqliteValue.value list) : unit =
            let
              val hasRoot = (idxNum mod 2) = 1
              val hasPath = ((idxNum div 2) mod 2) = 1
              val (rootVal, restArgs) =
                if hasRoot then
                  case args of
                    v :: rest => (v, rest)
                  | [] => (SqliteValue.Null, [])
                else
                  (SqliteValue.Null, args)
              val pathVal =
                if hasPath then
                  case restArgs of
                    v :: _ => v
                  | [] => SqliteValue.Null
                else
                  SqliteValue.Null
              val () = rootArgRef := rootVal
              val () = pathArgRef := pathVal
              val () = posRef := 0
            in
              if not hasRoot orelse SqliteValue.isNull rootVal then
                rowsRef := Vector.fromList []
              else if hasPath andalso SqliteValue.isNull pathVal then
                rowsRef := Vector.fromList []
              else
                let
                  val jvOpt = parseInputJsonVal rootVal
                  val pathOpt =
                    if hasPath then
                      case pathVal of
                        SqliteValue.Text pStr => SOME pStr
                      | _ => raise JsonError "JSON path must be TEXT"
                    else
                      NONE
                in
                  case jvOpt of
                    NONE => rowsRef := Vector.fromList []
                  | SOME jv =>
                      rowsRef :=
                        (if isTree then buildTreeRows (jv, pathOpt)
                         else buildEachRows (jv, pathOpt))
                end
            end

          fun next () : unit = posRef := !posRef + 1

          fun eof () : bool = !posRef >= Vector.length (!rowsRef)

          fun column (colIdx : int) : SqliteValue.value =
            if eof () then SqliteValue.Null
            else
              let
                val r = Vector.sub (!rowsRef, !posRef)
              in
                case colIdx of
                  0 => #key r
                | 1 => #value r
                | 2 => #typ r
                | 3 => #atom r
                | 4 => SqliteValue.Int (#id r)
                | 5 => #parent r
                | 6 => #fullkey r
                | 7 => #path r
                | 8 => !rootArgRef
                | 9 => !pathArgRef
                | _ => SqliteValue.Null
              end

          fun rowid () : Int64.int =
            if eof () then 0 : Int64.int
            else #id (Vector.sub (!rowsRef, !posRef))

          fun close () : unit =
            (rowsRef := Vector.fromList []; posRef := 0)
        in
          {filter = filter,
           next = next,
           eof = eof,
           column = column,
           rowid = rowid,
           close = close}
        end

      fun connect (_ : SqliteVtab.exec_sql, _ : string, _ : string, _ : string list) : SqliteVtab.vtab =
        {schemaSql = schemaSql,
         bestIndex = bestIndex,
         openCursor = openCursor,
         update = NONE,
         beginTx = NONE,
         syncTx = NONE,
         commitTx = NONE,
         rollbackTx = NONE,
         savepoint = NONE,
         release = NONE,
         rollbackTo = NONE,
         rename = NONE,
         disconnect = fn () => (),
         destroy = fn () => ()}
    in
      SqliteVtab.readOnlyModule connect
    end

  val jsonEachModule : SqliteVtab.module_impl = makeJsonVtabModule false
  val jsonTreeModule : SqliteVtab.module_impl = makeJsonVtabModule true
end
