(* RFC 9535 JSONPath (February 2024) compiler and evaluator.

   Implements the complete RFC 9535 grammar, I-JSON 53-bit integer index bounds,
   strict ValueType / LogicalType / NodesType filter type checking, built-in
   functions (length, count, match, search, value) powered by lib/regex
   RFC 9485 I-Regexp (precompiled for literal patterns), RFC 9535 section 2.7
   normalized paths, iterative stack-safe descendant traversal, and parser
   depth / evaluation node limits. *)

(* Implements: JSON_PATH *)
structure JsonPath :> JSON_PATH =
struct
  type node = {normalizedPath : string, value : Json.value}
  type limits = {maxDepth : int, maxEvalNodes : int}

  val defaultLimits : limits = {maxDepth = 256, maxEvalNodes = 100000}

  fun checkLimits ({maxDepth, maxEvalNodes} : limits) : unit =
    if maxDepth <= 0 orelse maxEvalNodes <= 0 then raise Domain else ()

  (* ---- AST ---- *)

  datatype cmp_op = CmpEq | CmpNe | CmpLt | CmpLe | CmpGt | CmpGe

  datatype func_ret = RetValue | RetLogical | RetNodes

  datatype compiled_re =
      ReCompiled of Regex.regex option
    | ReDynamic of val_expr

  and selector =
      NameSel of string
    | WildcardSel
    | IndexSel of IntInf.int
    | SliceSel of {start : IntInf.int option, stop : IntInf.int option, step : IntInf.int option}
    | FilterSel of logical_expr

  and segment =
      ChildSeg of selector list * bool   (* bool = had whitespace inside [...] *)
    | DescendantSeg of selector list

  and singular_step =
      SingName of string
    | SingIndex of IntInf.int

  and query_ref =
      RootQuery of segment list
    | CurrentQuery of segment list

  and singular_query =
      SingRoot of singular_step list
    | SingCurrent of singular_step list

  and func_arg =
      ArgVal of val_expr
    | ArgNodes of query_ref
    | ArgLogical of logical_expr

  and func_call = FCall of string * func_arg list

  and val_expr =
      VLit of Json.value
    | VSing of singular_query
    | VFunc of func_call

  and logical_expr =
      LOr of logical_expr list
    | LAnd of logical_expr list
    | LNot of logical_expr
    | LCmp of val_expr * cmp_op * val_expr
    | LTestQuery of query_ref
    | LMatch of val_expr * compiled_re
    | LSearch of val_expr * compiled_re
    | LTestFunc of func_call

  datatype query = Query of {source : string, segments : segment list}

  val minIJsonInt = valOf (IntInf.fromString "~9007199254740991")
  val maxIJsonInt = valOf (IntInf.fromString "9007199254740991")
  val maxIntInf = Option.map IntInf.fromInt Int.maxInt

  fun posAt (src : string, target : int) : JsonPos.pos =
    let
      val lim = Int.min (Int.max (0, target), size src)
      fun go (i, line, col) =
        if i >= lim then
          {byteOffset = IntInf.fromInt lim, bitOffset = 0, line = line, column = col}
        else
          let val c = String.sub (src, i) in
            if c = #"\n" then go (i + 1, line + 1, 1)
            else if c = #"\r" then
              if i + 1 < lim andalso String.sub (src, i + 1) = #"\n" then go (i + 2, line + 1, 1)
              else go (i + 1, line + 1, 1)
            else if Char.ord c < 0x80 then go (i + 1, line, col + 1)
            else
              case Utf8.decode (src, i) of
                SOME (_, k) => go (i + k, line, col + 1)
              | NONE => go (i + 1, line, col + 1)
          end
    in
      go (0, 1, 1)
    end

  fun failCatAt (cat : JsonPos.error_category, src : string, pos : int, code : string, msg : string) =
    let
      val p = posAt (src, pos)
    in
      raise JsonPos.JsonError {
        category = cat,
        code = code,
        message = msg,
        span = {source = NONE, startPos = p, endPos = p},
        context = SOME src
      }
    end

  fun failAt (src, pos, code, msg) = failCatAt (JsonPos.Path, src, pos, code, msg)
  fun failLimit (src, pos, code, msg) = failCatAt (JsonPos.Limit, src, pos, code, msg)

  (* ---- RFC 9535 s.2.7 Normalized Path Escaping ---- *)

  datatype path_step = PName of string | PIdx of int

  fun hexLow n = if n < 10 then Char.chr (48 + n) else Char.chr (87 + n)

  fun pushEscapedNormName (buf : CharBuf.t, s : string) : unit =
    let
      val n = size s
      fun go i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
              val b = Char.ord c
          in
            case c of
              #"\b" => CharBuf.pushString (buf, "\\b")
            | #"\f" => CharBuf.pushString (buf, "\\f")
            | #"\n" => CharBuf.pushString (buf, "\\n")
            | #"\r" => CharBuf.pushString (buf, "\\r")
            | #"\t" => CharBuf.pushString (buf, "\\t")
            | #"'"  => CharBuf.pushString (buf, "\\'")
            | #"\\" => CharBuf.pushString (buf, "\\\\")
            | _ =>
                if b < 0x20 then
                  (CharBuf.pushString (buf, "\\u00");
                   CharBuf.pushChar (buf, hexLow (b div 16));
                   CharBuf.pushChar (buf, hexLow (b mod 16)))
                else CharBuf.pushChar (buf, c);
            go (i + 1)
          end
    in
      go 0
    end

  fun formatNormPath (revSteps : path_step list) : string =
    let
      val buf = CharBuf.new 32
      val () = CharBuf.pushChar (buf, #"$")
      fun go [] = CharBuf.toString buf
        | go (PName k :: rest) =
            (CharBuf.pushString (buf, "['");
             pushEscapedNormName (buf, k);
             CharBuf.pushString (buf, "']");
             go rest)
        | go (PIdx i :: rest) =
            (CharBuf.pushChar (buf, #"[");
             CharBuf.pushString (buf, Int.toString i);
             CharBuf.pushChar (buf, #"]");
             go rest)
    in
      go (List.rev revSteps)
    end

  (* ---- RFC 9535 Parser ---- *)

  fun isBlank c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun isNameFirstCp cp =
    (cp >= 0x41 andalso cp <= 0x5A)
    orelse (cp >= 0x61 andalso cp <= 0x7A)
    orelse cp = 0x5F
    orelse (cp >= 0x80 andalso cp <= 0xD7FF)
    orelse (cp >= 0xE000 andalso cp <= 0x10FFFF)

  fun isNameCharCp cp =
    isNameFirstCp cp orelse (cp >= 0x30 andalso cp <= 0x39)

  fun isFuncFirst c = c >= #"a" andalso c <= #"z"
  fun isFuncChar c = isFuncFirst c orelse c = #"_" orelse Ascii.isDigit c

  (* Declared RFC 9535 function signatures *)
  fun funcSignature (name : string) : (func_ret list * func_ret) option =
    case name of
      "length" => SOME ([RetValue], RetValue)
    | "count"  => SOME ([RetNodes], RetValue)
    | "match"  => SOME ([RetValue, RetValue], RetLogical)
    | "search" => SOME ([RetValue, RetValue], RetLogical)
    | "value"  => SOME ([RetNodes], RetValue)
    | _ => NONE

  fun precompileRegex (dialect : Regex.dialect, pat : string) : Regex.regex option =
    SOME (Regex.compile {dialect = dialect, flags = Regex.defaultFlags, maxSteps = NONE} pat)
    handle Regex.RegexError _ => NONE

  fun makeTestFunc (fc as FCall (name, args) : func_call) : logical_expr =
    case (name, args) of
      ("match", [ArgVal a, ArgVal (VLit (Json.String pat))]) =>
        LMatch (a, ReCompiled (precompileRegex (Regex.IRegexp, pat)))
    | ("match", [ArgVal a, ArgVal b]) =>
        LMatch (a, ReDynamic b)
    | ("search", [ArgVal a, ArgVal (VLit (Json.String pat))]) =>
        LSearch (a, ReCompiled (precompileRegex (Regex.IRegexpSearch, pat)))
    | ("search", [ArgVal a, ArgVal b]) =>
        LSearch (a, ReDynamic b)
    | _ => LTestFunc fc

  fun parseWith (lim : limits) (src : string) : query =
    let
      val () = checkLimits lim
      val maxDepth = #maxDepth lim
      val n = size src
      val pos = ref 0
      val depth = ref 0

      fun fail (code, msg) = failAt (src, !pos, code, msg)
      fun withDepth (f : unit -> 'a) : 'a =
        let val d = !depth + 1 in
          if d > maxDepth then
            failLimit (src, !pos, "E_PATH_DEPTH",
                       "JSONPath query exceeds maximum nesting depth (" ^ Int.toString maxDepth ^ ")")
          else
            (depth := d;
             (f () before depth := d - 1)
             handle e => (depth := d - 1; raise e))
        end

      fun atEnd () = !pos >= n
      fun peek () = if !pos < n then SOME (String.sub (src, !pos)) else NONE
      fun peekAt k = if !pos + k < n then SOME (String.sub (src, !pos + k)) else NONE
      fun bump () = let val c = String.sub (src, !pos) in pos := !pos + 1; c end

      fun skipS () =
        case peek () of
          SOME c => if isBlank c then (pos := !pos + 1; skipS ()) else ()
        | NONE => ()

      fun parseHex4 () =
        if !pos + 4 > n then fail ("E_PATH_ESCAPE", "incomplete \\u escape in JSONPath string")
        else
          case (Ascii.hexVal (String.sub (src, !pos)),
                Ascii.hexVal (String.sub (src, !pos + 1)),
                Ascii.hexVal (String.sub (src, !pos + 2)),
                Ascii.hexVal (String.sub (src, !pos + 3))) of
            (SOME a, SOME b, SOME c, SOME d) =>
              (pos := !pos + 4; a * 4096 + b * 256 + c * 16 + d)
          | _ => fail ("E_PATH_ESCAPE", "invalid hex digits in \\u escape")

      (* RFC 9535 s.2.3.1.1 string-literal *)
      fun parseString () : string =
        let
          val q = bump () (* '"' or '\'' *)
          val buf = CharBuf.new 16
          fun go () =
            if atEnd () then fail ("E_PATH_STR", "unterminated string literal in JSONPath")
            else
              let val c = String.sub (src, !pos)
                  val b = Char.ord c
              in
                if c = q then (pos := !pos + 1; CharBuf.toString buf)
                else if c = #"\\" then
                  (pos := !pos + 1;
                   if atEnd () then fail ("E_PATH_ESCAPE", "trailing backslash in JSONPath string")
                   else
                     let val e = bump ()
                     in
                       case e of
                         #"b" => (CharBuf.pushChar (buf, #"\b"); go ())
                       | #"f" => (CharBuf.pushChar (buf, #"\f"); go ())
                       | #"n" => (CharBuf.pushChar (buf, #"\n"); go ())
                       | #"r" => (CharBuf.pushChar (buf, #"\r"); go ())
                       | #"t" => (CharBuf.pushChar (buf, #"\t"); go ())
                       | #"/" => (CharBuf.pushChar (buf, #"/"); go ())
                       | #"\\" => (CharBuf.pushChar (buf, #"\\"); go ())
                       | #"\"" =>
                           if q = #"\"" then (CharBuf.pushChar (buf, #"\""); go ())
                           else fail ("E_PATH_ESCAPE", "\\\" is not allowed inside single-quoted string")
                       | #"'" =>
                           if q = #"'" then (CharBuf.pushChar (buf, #"'"); go ())
                           else fail ("E_PATH_ESCAPE", "\\' is not allowed inside double-quoted string")
                       | #"u" =>
                           let val u1 = parseHex4 ()
                           in
                             if u1 >= 0xD800 andalso u1 <= 0xDBFF then
                               if !pos + 6 <= n andalso String.sub (src, !pos) = #"\\"
                                  andalso String.sub (src, !pos + 1) = #"u" then
                                 let val () = pos := !pos + 2
                                     val u2 = parseHex4 ()
                                 in
                                   if u2 >= 0xDC00 andalso u2 <= 0xDFFF then
                                     let val cp = 0x10000 + (u1 - 0xD800) * 0x400 + (u2 - 0xDC00)
                                     in CharBuf.pushString (buf, Utf8.encode cp); go () end
                                   else fail ("E_PATH_SURROGATE", "high surrogate not followed by low surrogate")
                                 end
                               else fail ("E_PATH_SURROGATE", "lone high surrogate in JSONPath string")
                             else if u1 >= 0xDC00 andalso u1 <= 0xDFFF then
                               fail ("E_PATH_SURROGATE", "lone low surrogate in JSONPath string")
                             else (CharBuf.pushString (buf, Utf8.encode u1); go ())
                           end
                       | _ => fail ("E_PATH_ESCAPE", "invalid escape sequence in JSONPath string")
                     end)
                else if b < 0x20 then
                  fail ("E_PATH_CONTROL", "unescaped control character in JSONPath string")
                else if b < 0x80 then
                  (pos := !pos + 1; CharBuf.pushChar (buf, c); go ())
                else
                  case Utf8.decode (src, !pos) of
                    SOME (_, k) =>
                      (CharBuf.pushString (buf, String.substring (src, !pos, k));
                       pos := !pos + k; go ())
                  | NONE => fail ("E_PATH_UTF8", "invalid UTF-8 in JSONPath string")
              end
        in
          go ()
        end

      (* RFC 9535 s.2.5.1.1 member-name-shorthand *)
      fun parseMemberName () : string =
        let
          val startPos = !pos
          fun go isFirst =
            if atEnd () then ()
            else
              case Utf8.decode (src, !pos) of
                SOME (cp, k) =>
                  if (if isFirst then isNameFirstCp cp else isNameCharCp cp) then
                    (pos := !pos + k; go false)
                  else ()
              | NONE => fail ("E_PATH_UTF8", "invalid UTF-8 in JSONPath member name")
          val () = go true
        in
          if !pos = startPos then fail ("E_PATH_NAME", "expected member name after '.'")
          else String.substring (src, startPos, !pos - startPos)
        end

      (* Strict RFC 9535 s.2.3.3.1 int: "0" / (["-"] DIGIT1 *DIGIT), bounded to I-JSON safe range *)
      fun parseIndexInt () : IntInf.int =
        let
          val neg =
            case peek () of
              SOME #"-" => (pos := !pos + 1; true)
            | _ => false
          val dStart = !pos
          val () =
            case peek () of
              SOME #"0" =>
                if neg then fail ("E_PATH_INT", "'-0' is not allowed as array index or slice bound")
                else
                  (pos := !pos + 1;
                   case peek () of
                     SOME c => if Ascii.isDigit c then fail ("E_PATH_INT", "leading zero in integer") else ()
                   | NONE => ())
            | SOME c =>
                if c >= #"1" andalso c <= #"9" then
                  let fun digits () =
                        case peek () of
                          SOME ch => if Ascii.isDigit ch then (pos := !pos + 1; digits ()) else ()
                        | NONE => ()
                  in digits () end
                else fail ("E_PATH_INT", "expected integer")
            | NONE => fail ("E_PATH_INT", "expected integer")
          val dLen = !pos - dStart
          val () =
            if dLen > 16 then
              fail ("E_PATH_INT_RANGE", "JSONPath index integer outside I-JSON safe range")
            else ()
          val raw = String.substring (src, dStart, dLen)
          val mag = valOf (IntInf.fromString raw)
          val v = if neg then IntInf.~ mag else mag
        in
          if IntInf.< (v, minIJsonInt) orelse IntInf.> (v, maxIJsonInt) then
            fail ("E_PATH_INT_RANGE", "JSONPath index integer outside I-JSON safe range")
          else v
        end

      (* Filter number literal: (int / "-0") [ frac ] [ exp ] *)
      fun parseFilterNumber () : string =
        let
          val startPos = !pos
          val _ = case peek () of SOME #"-" => (pos := !pos + 1) | _ => ()
          val () =
            case peek () of
              SOME #"0" =>
                (pos := !pos + 1;
                 case peek () of
                   SOME c => if Ascii.isDigit c then fail ("E_PATH_NUM", "leading zero in number literal") else ()
                 | NONE => ())
            | SOME c =>
                if c >= #"1" andalso c <= #"9" then
                  let fun ds () =
                        case peek () of SOME ch => if Ascii.isDigit ch then (pos := !pos + 1; ds ()) else () | NONE => ()
                  in ds () end
                else fail ("E_PATH_NUM", "expected digit in number literal")
            | NONE => fail ("E_PATH_NUM", "expected digit in number literal")
          val () =
            case peek () of
              SOME #"." =>
                (pos := !pos + 1;
                 case peek () of
                   SOME c =>
                     if Ascii.isDigit c then
                       let fun ds () =
                             case peek () of SOME ch => if Ascii.isDigit ch then (pos := !pos + 1; ds ()) else () | NONE => ()
                       in ds () end
                     else fail ("E_PATH_NUM", "expected fractional digits after '.'")
                 | NONE => fail ("E_PATH_NUM", "expected fractional digits after '.'"))
            | _ => ()
          fun parseExp () =
            (pos := !pos + 1;
             (case peek () of
                SOME #"+" => pos := !pos + 1
              | SOME #"-" => pos := !pos + 1
              | _ => ());
             case peek () of
               SOME c =>
                 if Ascii.isDigit c then
                   let fun ds () =
                         case peek () of SOME ch => if Ascii.isDigit ch then (pos := !pos + 1; ds ()) else () | NONE => ()
                   in ds () end
                 else fail ("E_PATH_NUM", "expected exponent digits")
             | NONE => fail ("E_PATH_NUM", "expected exponent digits"))
          val () =
            case peek () of
              SOME #"e" => parseExp ()
            | SOME #"E" => parseExp ()
            | _ => ()
        in
          String.substring (src, startPos, !pos - startPos)
        end

      (* ---- Segments & Selectors ---- *)

      fun parseSegments () : segment list =
        let
          fun loop acc =
            let
              val saved = !pos
              val () = skipS ()
            in
              case peek () of
                SOME #"[" =>
                  let val (sels, hadSp) = parseBracketed ()
                  in loop (ChildSeg (sels, hadSp) :: acc) end
              | SOME #"." =>
                  if peekAt 1 = SOME #"." then
                    (pos := !pos + 2;
                     let
                       val sels =
                         case peek () of
                           SOME #"[" => #1 (parseBracketed ())
                         | SOME #"*" => (pos := !pos + 1; [WildcardSel])
                         | _ => [NameSel (parseMemberName ())]
                     in
                       loop (DescendantSeg sels :: acc)
                     end)
                  else
                    (pos := !pos + 1;
                     let
                       val sel =
                         case peek () of
                           SOME #"*" => (pos := !pos + 1; WildcardSel)
                         | _ => NameSel (parseMemberName ())
                     in
                       loop (ChildSeg ([sel], false) :: acc)
                     end)
              | _ => (pos := saved; List.rev acc)
            end
        in
          loop []
        end

      and parseBracketed () : selector list * bool =
        let
          val _ = bump () (* '[' *)
          val p0 = !pos
          val () = skipS ()
          val spBefore = !pos > p0
          val first = parseSelector ()
          fun loop (acc, hadSp) =
            let val p1 = !pos
                val () = skipS ()
                val hadSp' = hadSp orelse (!pos > p1)
            in
              case peek () of
                SOME #"," => (pos := !pos + 1; skipS (); loop (parseSelector () :: acc, true))
              | SOME #"]" => (pos := !pos + 1; (List.rev acc, hadSp'))
              | _ => fail ("E_PATH_BRACKET", "expected ',' or ']' in bracketed selection")
            end
        in
          loop ([first], spBefore)
        end

      and parseSelector () : selector =
        case peek () of
          SOME #"\"" => NameSel (parseString ())
        | SOME #"'"  => NameSel (parseString ())
        | SOME #"*"  => (pos := !pos + 1; WildcardSel)
        | SOME #"?"  => (pos := !pos + 1; skipS (); withDepth (fn () => FilterSel (parseLogicalOr ())))
        | SOME #":"  => parseSlice NONE
        | SOME c =>
            if c = #"-" orelse Ascii.isDigit c then
              let
                val idx = parseIndexInt ()
                val saved = !pos
                val () = skipS ()
              in
                case peek () of
                  SOME #":" => parseSlice (SOME idx)
                | _ => (pos := saved; IndexSel idx)
              end
            else fail ("E_PATH_SEL", "unexpected character in JSONPath selector")
        | NONE => fail ("E_PATH_SEL", "unexpected end of JSONPath selector")

      and parseSlice (startOpt : IntInf.int option) : selector =
        let
          val _ = bump () (* first ':' *)
          val () = skipS ()
          val stopOpt =
            case peek () of
              SOME c => if c = #"-" orelse Ascii.isDigit c then SOME (parseIndexInt ()) else NONE
            | NONE => NONE
          val () = skipS ()
          val stepOpt =
            case peek () of
              SOME #":" =>
                (pos := !pos + 1; skipS ();
                 case peek () of
                   SOME c => if c = #"-" orelse Ascii.isDigit c then SOME (parseIndexInt ()) else NONE
                 | NONE => NONE)
            | _ => NONE
        in
          SliceSel {start = startOpt, stop = stopOpt, step = stepOpt}
        end

      (* ---- Filter Expressions (RFC 9535 s.2.3.5 + s.2.4 strict typing) ---- *)

      and parseLogicalOr () : logical_expr =
        let
          val first = parseLogicalAnd ()
          fun loop acc =
            let val saved = !pos
                val () = skipS ()
            in
              if peek () = SOME #"|" andalso peekAt 1 = SOME #"|" then
                (pos := !pos + 2; skipS (); loop (parseLogicalAnd () :: acc))
              else (pos := saved;
                    case acc of
                      [single] => single
                    | _ => LOr (List.rev acc))
            end
        in
          loop [first]
        end

      and parseLogicalAnd () : logical_expr =
        let
          val first = parseBasicExpr ()
          fun loop acc =
            let val saved = !pos
                val () = skipS ()
            in
              if peek () = SOME #"&" andalso peekAt 1 = SOME #"&" then
                (pos := !pos + 2; skipS (); loop (parseBasicExpr () :: acc))
              else (pos := saved;
                    case acc of
                      [single] => single
                    | _ => LAnd (List.rev acc))
            end
        in
          loop [first]
        end

      and peekCmpOp () : (cmp_op * int) option =
        case (peek (), peekAt 1) of
          (SOME #"=", SOME #"=") => SOME (CmpEq, 2)
        | (SOME #"!", SOME #"=") => SOME (CmpNe, 2)
        | (SOME #"<", SOME #"=") => SOME (CmpLe, 2)
        | (SOME #">", SOME #"=") => SOME (CmpGe, 2)
        | (SOME #"<", _) => SOME (CmpLt, 1)
        | (SOME #">", _) => SOME (CmpGt, 1)
        | _ => NONE

      and toSingular (q : query_ref) : singular_query option =
        let
          fun conv [] = SOME []
            | conv (ChildSeg ([NameSel s], false) :: rest) =
                Option.map (fn xs => SingName s :: xs) (conv rest)
            | conv (ChildSeg ([IndexSel i], false) :: rest) =
                Option.map (fn xs => SingIndex i :: xs) (conv rest)
            | conv _ = NONE
        in
          case q of
            RootQuery segs => Option.map SingRoot (conv segs)
          | CurrentQuery segs => Option.map SingCurrent (conv segs)
        end

      and parseQueryRef () : query_ref =
        case bump () of
          #"$" => RootQuery (parseSegments ())
        | #"@" => CurrentQuery (parseSegments ())
        | _ => fail ("E_PATH_QUERY", "expected '$' or '@' in filter query")

      and parseLiteral () : Json.value =
        case peek () of
          SOME #"\"" => Json.String (parseString ())
        | SOME #"'"  => Json.String (parseString ())
        | SOME c =>
            if c = #"-" orelse Ascii.isDigit c then Json.Number (parseFilterNumber ())
            else if !pos + 4 <= n andalso String.substring (src, !pos, 4) = "true"
                    andalso (not (!pos + 4 < n andalso isFuncChar (String.sub (src, !pos + 4)))) then
              (pos := !pos + 4; Json.Bool true)
            else if !pos + 5 <= n andalso String.substring (src, !pos, 5) = "false"
                    andalso (not (!pos + 5 < n andalso isFuncChar (String.sub (src, !pos + 5)))) then
              (pos := !pos + 5; Json.Bool false)
            else if !pos + 4 <= n andalso String.substring (src, !pos, 4) = "null"
                    andalso (not (!pos + 4 < n andalso isFuncChar (String.sub (src, !pos + 4)))) then
              (pos := !pos + 4; Json.Null)
            else fail ("E_PATH_LIT", "expected literal in JSONPath filter")
        | NONE => fail ("E_PATH_LIT", "unexpected end of filter literal")

      and isFuncCallAhead () : bool =
        case peek () of
          SOME c =>
            if isFuncFirst c then
              let
                fun scan k =
                  case peekAt k of
                    SOME ch =>
                      if isFuncChar ch then scan (k + 1)
                      else ch = #"("
                  | NONE => false
              in scan 1 end
            else false
        | NONE => false

      and parseFuncCall () : func_call * func_ret =
        withDepth (fn () =>
          let
            val startPos = !pos
            fun scanName () =
              case peek () of
                SOME c => if isFuncChar c then (pos := !pos + 1; scanName ()) else ()
              | NONE => ()
            val () = scanName ()
            val name = String.substring (src, startPos, !pos - startPos)
            val (paramTypes, retType) =
              case funcSignature name of
                SOME sigInfo => sigInfo
              | NONE => fail ("E_PATH_FUNC", "unknown JSONPath function '" ^ name ^ "'")
            val () =
              case peek () of
                SOME #"(" => pos := !pos + 1
              | _ => fail ("E_PATH_FUNC", "expected '(' immediately after function name '" ^ name ^ "'")
            val () = skipS ()
            fun parseArgs ([], acc) =
                  (case peek () of
                     SOME #")" => (pos := !pos + 1; List.rev acc)
                   | _ => fail ("E_PATH_FUNC_ARITY", "too many arguments to function '" ^ name ^ "'"))
              | parseArgs (pt :: pts, acc) =
                  let
                    val arg = parseTypedFuncArg (name, pt)
                    val () = skipS ()
                  in
                    case pts of
                      [] =>
                        (case peek () of
                           SOME #")" => (pos := !pos + 1; List.rev (arg :: acc))
                         | _ => fail ("E_PATH_FUNC_ARITY", "expected ')' after arguments to '" ^ name ^ "'"))
                    | _ =>
                        (case peek () of
                           SOME #"," => (pos := !pos + 1; skipS (); parseArgs (pts, arg :: acc))
                         | _ => fail ("E_PATH_FUNC_ARITY", "expected ',' and more arguments to '" ^ name ^ "'"))
                  end
            val args = parseArgs (paramTypes, [])
          in
            (FCall (name, args), retType)
          end)

      and parseTypedFuncArg (fname : string, expected : func_ret) : func_arg =
        case expected of
          RetNodes =>
            (case peek () of
               SOME #"$" => ArgNodes (parseQueryRef ())
             | SOME #"@" => ArgNodes (parseQueryRef ())
             | _ =>
                 if isFuncCallAhead () then
                   let val (_, rt) = parseFuncCall ()
                   in
                     if rt = RetNodes then
                       fail ("E_PATH_INTERNAL", "no built-in function returns NodesType")
                     else fail ("E_PATH_TYPE", "function '" ^ fname ^ "' requires a NodesType argument")
                   end
                 else fail ("E_PATH_TYPE", "function '" ^ fname ^ "' requires a NodesType query argument"))
        | RetValue =>
            (case peek () of
               SOME #"$" =>
                 let val q = parseQueryRef ()
                 in
                   case toSingular q of
                     SOME sq => ArgVal (VSing sq)
                   | NONE => fail ("E_PATH_TYPE", "function '" ^ fname ^ "' requires a singular query for ValueType parameter")
                 end
             | SOME #"@" =>
                 let val q = parseQueryRef ()
                 in
                   case toSingular q of
                     SOME sq => ArgVal (VSing sq)
                   | NONE => fail ("E_PATH_TYPE", "function '" ^ fname ^ "' requires a singular query for ValueType parameter")
                 end
             | _ =>
                 if isFuncCallAhead () then
                   let val (fc, rt) = parseFuncCall ()
                   in
                     if rt = RetValue then ArgVal (VFunc fc)
                     else fail ("E_PATH_TYPE", "function '" ^ fname ^ "' requires a ValueType argument")
                   end
                 else ArgVal (VLit (parseLiteral ())))
        | RetLogical => ArgLogical (parseLogicalOr ())

      and parseComparable () : val_expr =
        case peek () of
          SOME #"$" =>
            let val q = parseQueryRef ()
            in
              case toSingular q of
                SOME sq => VSing sq
              | NONE => fail ("E_PATH_SINGULAR", "non-singular query is not allowed in comparison")
            end
        | SOME #"@" =>
            let val q = parseQueryRef ()
            in
              case toSingular q of
                SOME sq => VSing sq
              | NONE => fail ("E_PATH_SINGULAR", "non-singular query is not allowed in comparison")
            end
        | _ =>
            if isFuncCallAhead () then
              let val (fc, rt) = parseFuncCall ()
              in
                if rt = RetValue then VFunc fc
                else fail ("E_PATH_TYPE", "only ValueType functions are allowed in comparisons")
              end
            else VLit (parseLiteral ())

      and parseParenExpr () : logical_expr =
        withDepth (fn () =>
          let
            val _ = bump () (* '(' *)
            val () = skipS ()
            val inner = parseLogicalOr ()
            val () = skipS ()
          in
            case peek () of
              SOME #")" => (pos := !pos + 1; inner)
            | _ => fail ("E_PATH_PAREN", "expected ')' closing parenthesized filter expression")
          end)

      and parseBasicExpr () : logical_expr =
        case peek () of
          SOME #"!" =>
            (pos := !pos + 1;
             skipS ();
             case peek () of
               SOME #"(" => LNot (parseParenExpr ())
             | SOME #"$" => LNot (LTestQuery (parseQueryRef ()))
             | SOME #"@" => LNot (LTestQuery (parseQueryRef ()))
             | _ =>
                 if isFuncCallAhead () then
                   let val (fc, rt) = parseFuncCall ()
                   in
                     if rt = RetLogical orelse rt = RetNodes then LNot (makeTestFunc fc)
                     else fail ("E_PATH_TYPE", "ValueType function cannot be used as test expression")
                   end
                 else fail ("E_PATH_NOT", "expected '(', query, or logical function after '!'"))
        | SOME #"(" => parseParenExpr ()
        | SOME #"$" => parseQueryOrCmp ()
        | SOME #"@" => parseQueryOrCmp ()
        | _ =>
            if isFuncCallAhead () then
              let
                val (fc, rt) = parseFuncCall ()
                val saved = !pos
                val () = skipS ()
              in
                case peekCmpOp () of
                  SOME (opK, opLen) =>
                    if rt = RetValue then
                      (pos := !pos + opLen; skipS (); LCmp (VFunc fc, opK, parseComparable ()))
                    else fail ("E_PATH_TYPE", "non-ValueType function cannot appear in comparison")
                | NONE =>
                    (pos := saved;
                     if rt = RetLogical orelse rt = RetNodes then makeTestFunc fc
                     else fail ("E_PATH_TYPE", "ValueType function cannot be used directly as test expression"))
              end
            else
              (* Must be a literal starting a comparison-expr *)
              let
                val lhs = VLit (parseLiteral ())
                val () = skipS ()
              in
                case peekCmpOp () of
                  SOME (opK, opLen) => (pos := !pos + opLen; skipS (); LCmp (lhs, opK, parseComparable ()))
                | NONE => fail ("E_PATH_TEST", "bare literal is not a valid RFC 9535 test expression")
              end

      and parseQueryOrCmp () : logical_expr =
        let
          val q = parseQueryRef ()
          val saved = !pos
          val () = skipS ()
        in
          case peekCmpOp () of
            SOME (opK, opLen) =>
              (case toSingular q of
                 SOME sq => (pos := !pos + opLen; skipS (); LCmp (VSing sq, opK, parseComparable ()))
               | NONE => fail ("E_PATH_SINGULAR", "non-singular query cannot appear on left side of comparison"))
          | NONE => (pos := saved; LTestQuery q)
        end

      val () =
        case peek () of
          SOME #"$" => pos := !pos + 1
        | _ => fail ("E_PATH_ROOT", "RFC 9535 JSONPath query must begin with '$'")
      val segs = parseSegments ()
      val () =
        if not (atEnd ()) then fail ("E_PATH_TRAILING", "unexpected trailing characters in JSONPath query")
        else ()
    in
      Query {source = src, segments = segs}
    end

  fun parse src = parseWith defaultLimits src

  fun toString (Query {source, ...}) = source

  (* ---- RFC 9535 Evaluator ---- *)

  datatype eval_val = Val of Json.value | Nothing

  type inode = {steps : path_step list, value : Json.value}

  type eval_ctx = {
    root : Json.value,
    source : string,
    budget : int ref,
    maxNodes : int
  }

  fun charge (ctx : eval_ctx, k : int) : unit =
    let
      val rem = !(#budget ctx) - k
    in
      if rem < 0 then
        failLimit (#source ctx, 0, "E_PATH_LIMIT",
                   "JSONPath evaluation exceeded node limit (" ^ Int.toString (#maxNodes ctx) ^ ")")
      else #budget ctx := rem
    end

  fun utf8ScalarCount (s : string) : int =
    let
      val n = size s
      fun go (i, acc) =
        if i >= n then acc
        else
          case Utf8.decode (s, i) of
            SOME (_, k) => go (i + k, acc + 1)
          | NONE => go (i + 1, acc + 1)
    in
      go (0, 0)
    end

  fun evalCmp (opK : cmp_op, a : eval_val, b : eval_val) : bool =
    let
      fun eq () =
        case (a, b) of
          (Nothing, Nothing) => true
        | (Val va, Val vb) => Json.equal (va, vb)
        | _ => false
      fun lt (x, y) =
        case (x, y) of
          (Val (Json.Number na), Val (Json.Number nb)) =>
            Json.equalNumber (na, na) andalso Json.equalNumber (nb, nb)
            andalso Json.compareNumber (na, nb) = LESS
        | (Val (Json.String sa), Val (Json.String sb)) => String.compare (sa, sb) = LESS
        | _ => false
    in
      case opK of
        CmpEq => eq ()
      | CmpNe => not (eq ())
      | CmpLt => lt (a, b)
      | CmpLe => lt (a, b) orelse eq ()
      | CmpGt => lt (b, a)
      | CmpGe => lt (b, a) orelse eq ()
    end

  fun arrayGetNonNeg (xs : Json.value list, idx : IntInf.int) : (int * Json.value) option =
    let
      val fits = case maxIntInf of SOME m => IntInf.<= (idx, m) | NONE => true
    in
      if not fits then NONE
      else
        let
          val target = IntInf.toInt idx
          fun go (_, []) = NONE
            | go (i, x :: rest) = if i = target then SOME (target, x) else go (i + 1, rest)
        in go (0, xs) end
    end

  fun arrayGetIndex (xs : Json.value list, idx : IntInf.int) : (int * Json.value) option =
    if IntInf.>= (idx, IntInf.fromInt 0) then arrayGetNonNeg (xs, idx)
    else
      let
        val len = IntInf.fromInt (List.length xs)
        val normIdx = IntInf.+ (len, idx)
      in
        if IntInf.< (normIdx, IntInf.fromInt 0) then NONE
        else arrayGetNonNeg (xs, normIdx)
      end

  (* Iterative pre-order DFS descendant traversal with lazy worklist frames. *)
  datatype desc_frame =
      DFNode of inode
    | DFArr of path_step list * int * Json.value list
    | DFObj of path_step list * (string * Json.value) list

  fun collectDescendants (ctx : eval_ctx, trackPath : bool, startNode : inode) : inode list =
    let
      fun loop ([], acc) = List.rev acc
        | loop (DFNode nd :: stack, acc) =
            (charge (ctx, 1);
             let
               val st = #steps nd
               val stack' =
                 case #value nd of
                   Json.Array [] => stack
                 | Json.Array xs => DFArr (st, 0, xs) :: stack
                 | Json.Object [] => stack
                 | Json.Object ms => DFObj (st, ms) :: stack
                 | _ => stack
             in loop (stack', nd :: acc) end)
        | loop (DFArr (_, _, []) :: stack, acc) = loop (stack, acc)
        | loop (DFArr (st, i, x :: rest) :: stack, acc) =
            let
              val child = {steps = if trackPath then PIdx i :: st else [], value = x}
              val stack' = case rest of [] => stack | _ => DFArr (st, i + 1, rest) :: stack
            in loop (DFNode child :: stack', acc) end
        | loop (DFObj (_, []) :: stack, acc) = loop (stack, acc)
        | loop (DFObj (st, (k, v) :: rest) :: stack, acc) =
            let
              val child = {steps = if trackPath then PName k :: st else [], value = v}
              val stack' = case rest of [] => stack | _ => DFObj (st, rest) :: stack
            in loop (DFNode child :: stack', acc) end
    in
      loop ([DFNode startNode], [])
    end

  fun evalSingular (rootVal : Json.value, curVal : Json.value, sq : singular_query) : eval_val =
    let
      val (startVal, steps) =
        case sq of
          SingRoot ss => (rootVal, ss)
        | SingCurrent ss => (curVal, ss)
      fun walk ([], v) = Val v
        | walk (SingName k :: rest, Json.Object ms) =
            (case Json.member (k, Json.Object ms) of
               SOME v' => walk (rest, v')
             | NONE => Nothing)
        | walk (SingIndex idx :: rest, Json.Array xs) =
            (case arrayGetIndex (xs, idx) of
               SOME (_, v') => walk (rest, v')
             | NONE => Nothing)
        | walk _ = Nothing
    in
      walk (steps, startVal)
    end

  fun evalSlice (ctx : eval_ctx, trackPath : bool, xs : Json.value list, baseSteps : path_step list,
                 {start, stop, step} : {start : IntInf.int option, stop : IntInf.int option, step : IntInf.int option},
                 acc : inode list) : inode list =
    let
      val stp = case step of SOME s => s | NONE => IntInf.fromInt 1
    in
      if IntInf.compare (stp, IntInf.fromInt 0) = EQUAL then acc
      else
        let
          val vec = Vector.fromList xs
          val lenInt = Vector.length vec
          val len = IntInf.fromInt lenInt
          val zero = IntInf.fromInt 0
          val negOne = IntInf.fromInt ~1
          fun norm i = if IntInf.< (i, zero) then IntInf.+ (len, i) else i
          fun clamp (x, lo, hi) =
            if IntInf.< (x, lo) then lo
            else if IntInf.> (x, hi) then hi
            else x
        in
          if IntInf.> (stp, zero) then
            let
              val nStart = case start of SOME s => norm s | NONE => zero
              val nEnd = case stop of SOME e => norm e | NONE => len
              val lower = clamp (nStart, zero, len)
              val upper = clamp (nEnd, zero, len)
              fun loop (i, a) =
                if IntInf.>= (i, upper) then a
                else
                  let
                    val () = charge (ctx, 1)
                    val idx = IntInf.toInt i
                    val nd = {steps = if trackPath then PIdx idx :: baseSteps else [],
                              value = Vector.sub (vec, idx)}
                  in loop (IntInf.+ (i, stp), nd :: a) end
            in loop (lower, acc) end
          else
            let
              val nStart = case start of SOME s => norm s | NONE => IntInf.- (len, IntInf.fromInt 1)
              val nEnd = case stop of SOME e => norm e | NONE => IntInf.- (IntInf.~ len, IntInf.fromInt 1)
              val upper = clamp (nStart, negOne, IntInf.- (len, IntInf.fromInt 1))
              val lower = clamp (nEnd, negOne, IntInf.- (len, IntInf.fromInt 1))
              fun loop (i, a) =
                if IntInf.<= (i, lower) then a
                else
                  let
                    val () = charge (ctx, 1)
                    val idx = IntInf.toInt i
                    val nd = {steps = if trackPath then PIdx idx :: baseSteps else [],
                              value = Vector.sub (vec, idx)}
                  in loop (IntInf.+ (i, stp), nd :: a) end
            in loop (upper, acc) end
        end
    end

  fun evalRegexDynamic (dialect : Regex.dialect, s : string, pat : string) : bool =
    let
      val re = Regex.compile {dialect = dialect, flags = Regex.defaultFlags, maxSteps = NONE} pat
    in
      Regex.isMatch (re, s)
    end
    handle Regex.RegexError _ => false

  fun evalRegex (dialect : Regex.dialect, ctx : eval_ctx, curVal : Json.value,
                 strExpr : val_expr, reSpec : compiled_re) : bool =
    case evalVal (ctx, curVal, strExpr) of
      Val (Json.String s) =>
        (case reSpec of
           ReCompiled (SOME re) => (Regex.isMatch (re, s) handle Regex.RegexError _ => false)
         | ReCompiled NONE => false
         | ReDynamic patExpr =>
             (case evalVal (ctx, curVal, patExpr) of
                Val (Json.String pat) => evalRegexDynamic (dialect, s, pat)
              | _ => false))
    | _ => false

  and evalSegments (ctx : eval_ctx, trackPath : bool, segs : segment list, nodes : inode list) : inode list =
    List.foldl (fn (seg, curNodes) =>
      case seg of
        ChildSeg (sels, _) =>
          List.rev (List.foldl (fn (nd, acc) => evalSelectors (ctx, trackPath, sels, nd, acc)) [] curNodes)
      | DescendantSeg sels =>
          List.rev (List.foldl (fn (nd, acc) =>
            let val descs = collectDescendants (ctx, trackPath, nd)
            in List.foldl (fn (d, a) => evalSelectors (ctx, trackPath, sels, d, a)) acc descs end)
            [] curNodes))
      nodes segs

  and evalSelectors (ctx : eval_ctx, trackPath : bool, sels : selector list, nd : inode, acc : inode list) : inode list =
    List.foldl (fn (sel, a) => evalSelector (ctx, trackPath, sel, nd, a)) acc sels

  and evalSelector (ctx : eval_ctx, trackPath : bool, sel : selector, nd : inode, acc : inode list) : inode list =
    let
      val v = #value nd
      val bs = #steps nd
    in
      case sel of
        NameSel k =>
          (case v of
             Json.Object ms =>
               List.foldl (fn ((k0, v0), a) =>
                 if k0 = k then
                   (charge (ctx, 1);
                    {steps = if trackPath then PName k0 :: bs else [], value = v0} :: a)
                 else a) acc ms
           | _ => acc)
      | WildcardSel =>
          (case v of
             Json.Object ms =>
               List.foldl (fn ((k0, v0), a) =>
                 (charge (ctx, 1);
                  {steps = if trackPath then PName k0 :: bs else [], value = v0} :: a)) acc ms
           | Json.Array xs =>
               let
                 fun go (_, [], a) = a
                   | go (i, x :: rest, a) =
                       (charge (ctx, 1);
                        go (i + 1, rest, {steps = if trackPath then PIdx i :: bs else [], value = x} :: a))
               in go (0, xs, acc) end
           | _ => acc)
      | IndexSel idx =>
          (case v of
             Json.Array xs =>
               (case arrayGetIndex (xs, idx) of
                  SOME (i, x) =>
                    (charge (ctx, 1);
                     {steps = if trackPath then PIdx i :: bs else [], value = x} :: acc)
                | NONE => acc)
           | _ => acc)
      | SliceSel sl =>
          (case v of
             Json.Array xs => evalSlice (ctx, trackPath, xs, bs, sl, acc)
           | _ => acc)
      | FilterSel lexpr =>
          (case v of
             Json.Array xs =>
               let
                 fun go (_, [], a) = a
                   | go (i, x :: rest, a) =
                       (charge (ctx, 1);
                        if evalLogical (ctx, x, lexpr) then
                          go (i + 1, rest, {steps = if trackPath then PIdx i :: bs else [], value = x} :: a)
                        else go (i + 1, rest, a))
               in go (0, xs, acc) end
           | Json.Object ms =>
               List.foldl (fn ((k0, v0), a) =>
                 (charge (ctx, 1);
                  if evalLogical (ctx, v0, lexpr) then
                    {steps = if trackPath then PName k0 :: bs else [], value = v0} :: a
                  else a)) acc ms
           | _ => acc)
    end

  and evalQueryRef (ctx : eval_ctx, curVal : Json.value, qr : query_ref) : inode list =
    case qr of
      RootQuery segs => evalSegments (ctx, false, segs, [{steps = [], value = #root ctx}])
    | CurrentQuery segs => evalSegments (ctx, false, segs, [{steps = [], value = curVal}])

  and evalVal (ctx : eval_ctx, curVal : Json.value, ve : val_expr) : eval_val =
    case ve of
      VLit v => Val v
    | VSing sq => evalSingular (#root ctx, curVal, sq)
    | VFunc (FCall (name, args)) =>
        (case (name, args) of
           ("length", [ArgVal a]) =>
             (case evalVal (ctx, curVal, a) of
                Val (Json.String s) => Val (Json.int (utf8ScalarCount s))
              | Val (Json.Array xs) => Val (Json.int (List.length xs))
              | Val (Json.Object ms) => Val (Json.int (List.length ms))
              | _ => Nothing)
         | ("count", [ArgNodes q]) =>
             Val (Json.int (List.length (evalQueryRef (ctx, curVal, q))))
         | ("value", [ArgNodes q]) =>
             (case evalQueryRef (ctx, curVal, q) of
                [nd] => Val (#value nd)
              | _ => Nothing)
         | _ => Nothing)

  and evalLogical (ctx : eval_ctx, curVal : Json.value, le : logical_expr) : bool =
    case le of
      LOr xs => List.exists (fn x => evalLogical (ctx, curVal, x)) xs
    | LAnd xs => List.all (fn x => evalLogical (ctx, curVal, x)) xs
    | LNot a => not (evalLogical (ctx, curVal, a))
    | LCmp (a, opK, b) => evalCmp (opK, evalVal (ctx, curVal, a), evalVal (ctx, curVal, b))
    | LTestQuery q => not (List.null (evalQueryRef (ctx, curVal, q)))
    | LMatch (a, reSpec) => evalRegex (Regex.IRegexp, ctx, curVal, a, reSpec)
    | LSearch (a, reSpec) => evalRegex (Regex.IRegexpSearch, ctx, curVal, a, reSpec)
    | LTestFunc _ => false

  fun evalTop (lim : limits, trackPath : bool, Query {source, segments}, doc : Json.value) : inode list =
    let
      val () = checkLimits lim
      val ctx : eval_ctx = {
        root = doc,
        source = source,
        budget = ref (#maxEvalNodes lim),
        maxNodes = #maxEvalNodes lim
      }
    in
      evalSegments (ctx, trackPath, segments, [{steps = [], value = doc}])
    end

  fun queryNodesWith lim (q, doc) =
    List.map (fn {steps, value} => {normalizedPath = formatNormPath steps, value = value})
             (evalTop (lim, true, q, doc))

  fun queryWith lim (q, doc) =
    List.map #value (evalTop (lim, false, q, doc))

  fun queryNodes (q, doc) = queryNodesWith defaultLimits (q, doc)

  fun query (q, doc) = queryWith defaultLimits (q, doc)

  fun queryFirst (q, doc) =
    case evalTop (defaultLimits, false, q, doc) of
      nd :: _ => SOME (#value nd)
    | [] => NONE

  fun exists (q, doc) = not (List.null (evalTop (defaultLimits, false, q, doc)))
end
