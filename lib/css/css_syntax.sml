(* CSS Syntax Level 3 tokenizer, error-recovering component-value/declaration/
   stylesheet parser, and lossless, minified, and Pretty-backed serializers
   (docs/plans/lib/svg.md, M4). *)

(* Implements: CSS_SYNTAX *)
structure CssSyntax : CSS_SYNTAX =
struct
  type span = CssPos.span

  datatype token =
      Ident of string
    | Function of string
    | AtKeyword of string
    | Hash of {value : string, isId : bool}
    | String of string
    | BadString of string
    | Url of string
    | BadUrl of string
    | Delim of char
    | Number of {value : real, repr : string, isInteger : bool}
    | Percentage of {value : real, repr : string}
    | Dimension of {value : real, repr : string, isInteger : bool, unit : string}
    | Whitespace
    | Cdo
    | Cdc
    | Colon
    | Semicolon
    | Comma
    | LBracket | RBracket
    | LParen | RParen
    | LBrace | RBrace

  type spanned_token = {token : token, span : span}

  datatype component_value =
      Token of token
    | CurlyBlock of component_value list
    | ParenBlock of component_value list
    | BracketBlock of component_value list
    | FunctionBlock of {name : string, args : component_value list}

  type declaration = {
    name : string,
    value : component_value list,
    important : bool
  }

  datatype rule =
      QualifiedRule of {
        prelude : component_value list,
        block : component_value list
      }
    | AtRule of {
        name : string,
        prelude : component_value list,
        block : component_value list option
      }

  datatype decl_item =
      Decl of declaration
    | NestedAtRule of {
        name : string,
        prelude : component_value list,
        block : component_value list option
      }

  type stylesheet = rule list

  (* ---- ASCII and code-point helpers ---- *)

  val asciiLower = Ascii.toLower

  fun isDigit cp = cp >= 0x30 andalso cp <= 0x39
  fun isUpper cp = cp >= 0x41 andalso cp <= 0x5A
  fun isLower cp = cp >= 0x61 andalso cp <= 0x7A
  fun isLetter cp = isUpper cp orelse isLower cp

  fun isHexDigit cp =
    cp >= 0 andalso cp < 128 andalso Ascii.isHexDigit (Char.chr cp)

  fun hexVal cp =
    if cp >= 0 andalso cp < 128 then
      Option.getOpt (Ascii.hexVal (Char.chr cp), 0)
    else 0

  fun isWs cp = cp = 0x0A orelse cp = 0x09 orelse cp = 0x20

  fun isNonAscii cp = cp >= 0x80

  fun isIdentStart cp = isLetter cp orelse isNonAscii cp orelse cp = 0x5F

  fun isIdentCp cp = isIdentStart cp orelse isDigit cp orelse cp = 0x2D

  fun isNonPrintable cp =
    (cp >= 0x00 andalso cp <= 0x08)
    orelse cp = 0x0B
    orelse (cp >= 0x0E andalso cp <= 0x1F)
    orelse cp = 0x7F

  fun encodeCp cp =
    if cp >= 0 andalso cp < 0x80 then String.str (Char.chr cp)
    else if Utf8.isScalar cp then Utf8.encode cp
    else Utf8.encode Utf8.replacement

  fun parseCssReal (repr : string) : real =
    let
      val n = String.size repr
      fun build (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val c = String.sub (repr, i)
          in
            if c = #"-" then build (i + 1, #"~" :: acc)
            else if c = #"+" then
              if i = 0 orelse (i > 0 andalso (String.sub (repr, i - 1) = #"e" orelse String.sub (repr, i - 1) = #"E"))
              then build (i + 1, acc)
              else build (i + 1, c :: acc)
            else build (i + 1, c :: acc)
          end
      val s0 = build (0, [])
      val s1 =
        if String.isPrefix "." s0 then "0" ^ s0
        else if String.isPrefix "~." s0 then "~0" ^ String.extract (s0, 1, NONE)
        else s0
    in
      case Real.fromString s1 of
        SOME v => v
      | NONE => 0.0
    end

  fun sanitizeRepr (repr : string) : string =
    CharVector.tabulate (String.size repr, fn i =>
      let val c = String.sub (repr, i)
      in if c = #"~" then #"-" else c end)

  fun formatRealClean (x : real) : string =
    if not (Real.isFinite x) then "0"
    else if Real.== (x, 0.0) then "0"
    else
      let
        val neg = x < 0.0
        val ax = if neg then ~x else x
        val sign = if neg then "-" else ""
        val rounded = Real.realRound ax
        val nearInt = Real.abs (ax - rounded) <= 1e~12 andalso ax < 1e15
      in
        if nearInt then
          let
            val s = Real.fmt (StringCvt.FIX (SOME 0)) rounded
          in
            if s = "0" then "0" else sign ^ s
          end
        else
          let
            val s = Real.fmt (StringCvt.FIX (SOME 6)) ax
            fun trimTrailing str =
              let
                val len = String.size str
                fun hasDot i = i < len andalso (String.sub (str, i) = #"." orelse hasDot (i + 1))
                fun strip i =
                  if i <= 0 then 0
                  else if String.sub (str, i - 1) = #"0" then strip (i - 1)
                  else if String.sub (str, i - 1) = #"." then i - 1
                  else i
              in
                if hasDot 0 then String.substring (str, 0, strip len) else str
              end
            val t = trimTrailing s
          in
            if t = "0" orelse t = "" then "0" else sign ^ t
          end
      end

  (* ---- Section 3.3 input preprocessing ---- *)

  type stream = {
    cps : int vector,
    starts : int vector,
    ends : int vector,
    lines : int vector,
    cols : int vector,
    endLines : int vector,
    endCols : int vector,
    len : int
  }

  fun preprocess (src : string) : stream =
    let
      val n = String.size src
      fun loop (i, line, col, cAcc, sAcc, eAcc, lAcc, colAcc, elAcc, ecAcc) =
        if i >= n then
          let
            val cps = Vector.fromList (List.rev cAcc)
          in
            {
              cps = cps,
              starts = Vector.fromList (List.rev sAcc),
              ends = Vector.fromList (List.rev eAcc),
              lines = Vector.fromList (List.rev lAcc),
              cols = Vector.fromList (List.rev colAcc),
              endLines = Vector.fromList (List.rev elAcc),
              endCols = Vector.fromList (List.rev ecAcc),
              len = Vector.length cps
            }
          end
        else
          let
            val (cp0, step0) = Utf8.next (src, i)
            val (cp, step) =
              if cp0 = 0x0D then
                if i + 1 < n andalso Char.ord (String.sub (src, i + 1)) = 0x0A
                then (0x0A, 2)
                else (0x0A, 1)
              else if cp0 = 0x0C then (0x0A, 1)
              else if cp0 = 0x00 then (Utf8.replacement, 1)
              else (cp0, step0)
            val (nextLine, nextCol) =
              if cp = 0x0A then (line + 1, 1) else (line, col + 1)
          in
            loop (i + step, nextLine, nextCol,
                  cp :: cAcc, i :: sAcc, (i + step) :: eAcc,
                  line :: lAcc, col :: colAcc, nextLine :: elAcc, nextCol :: ecAcc)
          end
    in
      loop (0, 1, 1, [], [], [], [], [], [], [])
    end

  (* ---- Section 4.3 tokenizer ---- *)

  fun tokenize (src : string) : spanned_token list =
    let
      val st = preprocess src
      val len = #len st
      val cps = #cps st
      val starts = #starts st
      val ends = #ends st
      val lines = #lines st
      val cols = #cols st

      val pos = ref 0

      fun peek offset =
        let val idx = !pos + offset
        in if idx < len then Vector.sub (cps, idx) else ~1 end

      fun advance () =
        let val idx = !pos
        in if idx < len then (pos := idx + 1; Vector.sub (cps, idx)) else ~1 end

      fun isValidEscape (c1, c2) =
        c1 = 0x5C andalso c2 <> 0x0A

      fun wouldStartIdent (c1, c2, c3) =
        if c1 = 0x2D then
          isIdentStart c2 orelse c2 = 0x2D orelse isValidEscape (c2, c3)
        else if isIdentStart c1 then true
        else if c1 = 0x5C then isValidEscape (c1, c2)
        else false

      fun wouldStartNumber (c1, c2, c3) =
        if c1 = 0x2B orelse c1 = 0x2D then
          isDigit c2 orelse (c2 = 0x2E andalso isDigit c3)
        else if c1 = 0x2E then isDigit c2
        else isDigit c1

      (* Assumes leading backslash has already been consumed. *)
      fun consumeEscaped () : int =
        let val c = peek 0
        in
          if c < 0 then Utf8.replacement
          else if isHexDigit c then
            let
              fun hexLoop (count, acc) =
                if count >= 6 then acc
                else
                  let val d = peek 0
                  in
                    if isHexDigit d then
                      (ignore (advance ());
                       hexLoop (count + 1, acc * 16 + hexVal d))
                    else acc
                  end
              val cp = hexLoop (0, 0)
              val () = if isWs (peek 0) then ignore (advance ()) else ()
            in
              if cp = 0 orelse cp > 0x10FFFF orelse (cp >= 0xD800 andalso cp <= 0xDFFF)
              then Utf8.replacement
              else cp
            end
          else advance ()
        end

      fun consumeIdentSeq () : string =
        let
          fun loop acc =
            let val c = peek 0
            in
              if isIdentCp c then
                (ignore (advance ()); loop (encodeCp c :: acc))
              else if isValidEscape (c, peek 1) then
                (ignore (advance ());
                 let val esc = consumeEscaped ()
                 in loop (encodeCp esc :: acc) end)
              else String.concat (List.rev acc)
            end
        in
          loop []
        end

      fun consumeNumber () : {value : real, repr : string, isInteger : bool} =
        let
          val acc = ref ([] : string list)
          val isInt = ref true
          fun pushCp c = acc := encodeCp c :: !acc
          val c0 = peek 0
          val () =
            if c0 = 0x2B orelse c0 = 0x2D then pushCp (advance ())
            else ()
          fun digits () =
            while isDigit (peek 0) do pushCp (advance ())
          val () = digits ()
          val () =
            if peek 0 = 0x2E andalso isDigit (peek 1) then
              (isInt := false;
               pushCp (advance ());
               digits ())
            else ()
          val () =
            let
              val e0 = peek 0
              val e1 = peek 1
              val e2 = peek 2
            in
              if (e0 = 0x65 orelse e0 = 0x45)
                 andalso (isDigit e1
                          orelse ((e1 = 0x2B orelse e1 = 0x2D) andalso isDigit e2))
              then
                (isInt := false;
                 pushCp (advance ());
                 if peek 0 = 0x2B orelse peek 0 = 0x2D then pushCp (advance ()) else ();
                 digits ())
              else ()
            end
          val repr = String.concat (List.rev (!acc))
        in
          {value = parseCssReal repr, repr = repr, isInteger = !isInt}
        end

      fun consumeNumeric () : token =
        let
          val {value, repr, isInteger} = consumeNumber ()
        in
          if wouldStartIdent (peek 0, peek 1, peek 2) then
            let val u = consumeIdentSeq ()
            in Dimension {value = value, repr = repr, isInteger = isInteger, unit = u} end
          else if peek 0 = 0x25 then
            (ignore (advance ()); Percentage {value = value, repr = repr})
          else
            Number {value = value, repr = repr, isInteger = isInteger}
        end

      fun consumeString (quote : int) : token =
        let
          fun loop acc =
            let val c = peek 0
            in
              if c < 0 then String (String.concat (List.rev acc))
              else if c = quote then (ignore (advance ()); String (String.concat (List.rev acc)))
              else if c = 0x0A then BadString (String.concat (List.rev acc))
              else if c = 0x5C then
                (ignore (advance ());
                 let val nxt = peek 0
                 in
                   if nxt < 0 then String (String.concat (List.rev acc))
                   else if nxt = 0x0A then (ignore (advance ()); loop acc)
                   else loop (encodeCp (consumeEscaped ()) :: acc)
                 end)
              else (ignore (advance ()); loop (encodeCp c :: acc))
            end
        in
          loop []
        end

      fun consumeBadUrlRemnants (accRev : string list) : token =
        let
          fun loop acc =
            let val c = peek 0
            in
              if c < 0 then BadUrl (String.concat (List.rev acc))
              else if c = 0x29 then (ignore (advance ()); BadUrl (String.concat (List.rev acc)))
              else if isValidEscape (c, peek 1) then
                (ignore (advance ());
                 loop (encodeCp (consumeEscaped ()) :: acc))
              else (ignore (advance ()); loop (encodeCp c :: acc))
            end
        in
          loop accRev
        end

      fun consumeUrl () : token =
        let
          val () = while isWs (peek 0) do ignore (advance ())
          fun loop acc =
            let val c = peek 0
            in
              if c < 0 then Url (String.concat (List.rev acc))
              else if c = 0x29 then (ignore (advance ()); Url (String.concat (List.rev acc)))
              else if isWs c then
                let
                  val () = while isWs (peek 0) do ignore (advance ())
                  val nxt = peek 0
                in
                  if nxt < 0 then Url (String.concat (List.rev acc))
                  else if nxt = 0x29 then (ignore (advance ()); Url (String.concat (List.rev acc)))
                  else consumeBadUrlRemnants acc
                end
              else if c = 0x22 orelse c = 0x27 orelse c = 0x28 orelse isNonPrintable c then
                (ignore (advance ()); consumeBadUrlRemnants (encodeCp c :: acc))
              else if c = 0x5C then
                if isValidEscape (c, peek 1) then
                  (ignore (advance ()); loop (encodeCp (consumeEscaped ()) :: acc))
                else
                  (ignore (advance ()); consumeBadUrlRemnants ("\\" :: acc))
              else (ignore (advance ()); loop (encodeCp c :: acc))
            end
        in
          loop []
        end

      fun consumeIdentLike () : token =
        let
          val s = consumeIdentSeq ()
        in
          if asciiLower s = "url" andalso peek 0 = 0x28 then
            let
              val () = ignore (advance ()) (* consume '(' *)
              fun peekPastWs off =
                if isWs (peek off) then peekPastWs (off + 1) else peek off
              val afterWs = peekPastWs 0
            in
              if afterWs = 0x22 orelse afterWs = 0x27 then Function s
              else consumeUrl ()
            end
          else if peek 0 = 0x28 then
            (ignore (advance ()); Function s)
          else Ident s
        end

      fun skipComments () =
        if peek 0 = 0x2F andalso peek 1 = 0x2A then
          let
            val () = (ignore (advance ()); ignore (advance ()))
            fun scan () =
              let val c = peek 0
              in
                if c < 0 then ()
                else if c = 0x2A andalso peek 1 = 0x2F then
                  (ignore (advance ()); ignore (advance ()))
                else (ignore (advance ()); scan ())
              end
          in
            scan ();
            skipComments ()
          end
        else ()

      fun nextToken () : spanned_token option =
        let
          val () = skipComments ()
          val startIdx = !pos
        in
          if startIdx >= len then NONE
          else
            let
              val c = peek 0
              val tok =
                if isWs c then
                  (while isWs (peek 0) do ignore (advance ()); Whitespace)
                else if c = 0x22 orelse c = 0x27 then
                  (ignore (advance ()); consumeString c)
                else if c = 0x23 then
                  (ignore (advance ());
                   if isIdentCp (peek 0) orelse isValidEscape (peek 0, peek 1) then
                     let
                       val idFlag = wouldStartIdent (peek 0, peek 1, peek 2)
                       val v = consumeIdentSeq ()
                     in
                       Hash {value = v, isId = idFlag}
                     end
                   else Delim #"#")
                else if c = 0x28 then (ignore (advance ()); LParen)
                else if c = 0x29 then (ignore (advance ()); RParen)
                else if c = 0x2B then
                  if wouldStartNumber (c, peek 1, peek 2) then consumeNumeric ()
                  else (ignore (advance ()); Delim #"+")
                else if c = 0x2C then (ignore (advance ()); Comma)
                else if c = 0x2D then
                  if wouldStartNumber (c, peek 1, peek 2) then consumeNumeric ()
                  else if peek 1 = 0x2D andalso peek 2 = 0x3E then
                    (ignore (advance ()); ignore (advance ()); ignore (advance ()); Cdc)
                  else if wouldStartIdent (c, peek 1, peek 2) then consumeIdentLike ()
                  else (ignore (advance ()); Delim #"-")
                else if c = 0x2E then
                  if wouldStartNumber (c, peek 1, peek 2) then consumeNumeric ()
                  else (ignore (advance ()); Delim #".")
                else if c = 0x3A then (ignore (advance ()); Colon)
                else if c = 0x3B then (ignore (advance ()); Semicolon)
                else if c = 0x3C then
                  if peek 1 = 0x21 andalso peek 2 = 0x2D andalso peek 3 = 0x2D then
                    (ignore (advance ()); ignore (advance ());
                     ignore (advance ()); ignore (advance ()); Cdo)
                  else (ignore (advance ()); Delim #"<")
                else if c = 0x40 then
                  if wouldStartIdent (peek 1, peek 2, peek 3) then
                    (ignore (advance ()); AtKeyword (consumeIdentSeq ()))
                  else (ignore (advance ()); Delim #"@")
                else if c = 0x5B then (ignore (advance ()); LBracket)
                else if c = 0x5C then
                  if isValidEscape (c, peek 1) then consumeIdentLike ()
                  else (ignore (advance ()); Delim #"\\")
                else if c = 0x5D then (ignore (advance ()); RBracket)
                else if c = 0x7B then (ignore (advance ()); LBrace)
                else if c = 0x7D then (ignore (advance ()); RBrace)
                else if isDigit c then consumeNumeric ()
                else if isIdentStart c then consumeIdentLike ()
                else (ignore (advance ()); Delim (Char.chr c))
              val endIdx = !pos
              val lastIdx = if endIdx > startIdx then endIdx - 1 else startIdx
              val sp : span = {
                source = NONE,
                startPos = {
                  byteOffset = IntInf.fromInt (Vector.sub (starts, startIdx)),
                  bitOffset = 0,
                  line = Vector.sub (lines, startIdx),
                  column = Vector.sub (cols, startIdx)
                },
                endPos = {
                  byteOffset = IntInf.fromInt (Vector.sub (ends, lastIdx)),
                  bitOffset = 0,
                  line = Vector.sub (#endLines st, lastIdx),
                  column = Vector.sub (#endCols st, lastIdx)
                }
              }
            in
              SOME {token = tok, span = sp}
            end
        end

      fun allTokens acc =
        case nextToken () of
          NONE => List.rev acc
        | SOME stTok => allTokens (stTok :: acc)
    in
      allTokens []
    end

  (* ---- Section 5 component values, declarations, and stylesheets ---- *)

  datatype frame_kind = FCurly | FParen | FBracket | FFunc of string

  val maxBlockDepth = 128

  fun closeFrame (kind : frame_kind, itemsRev : component_value list) : component_value =
    let val items = List.rev itemsRev
    in
      case kind of
        FCurly => CurlyBlock items
      | FParen => ParenBlock items
      | FBracket => BracketBlock items
      | FFunc name => FunctionBlock {name = name, args = items}
    end

  fun matchesClose (kind : frame_kind, tok : token) : bool =
    case (kind, tok) of
      (FCurly, RBrace) => true
    | (FParen, RParen) => true
    | (FBracket, RBracket) => true
    | (FFunc _, RParen) => true
    | _ => false

  (* Iterative O(n) block/function builder with nesting cap to prevent stack overflow.
     Open delimiters beyond `maxBlockDepth` are tracked in `excess` as flat tokens
     inside the deepest block so matching closers balance without deepening the AST. *)
  fun parseComponentValuesFromTokens (toks : token list) : component_value list =
    let
      fun pushCv (cv, [], topRev) = ([], cv :: topRev)
        | pushCv (cv, (k, accRev) :: fs, topRev) = ((k, cv :: accRev) :: fs, topRev)

      fun unwindAll ([], topRev) = List.rev topRev
        | unwindAll ((k, accRev) :: fs, topRev) =
            let val blk = closeFrame (k, accRev)
            in
              case fs of
                [] => List.rev (blk :: topRev)
              | (pk, pAcc) :: pfs => unwindAll ((pk, blk :: pAcc) :: pfs, topRev)
            end

      fun openKind (t : token) : frame_kind option =
        case t of
          LBrace => SOME FCurly
        | LParen => SOME FParen
        | LBracket => SOME FBracket
        | Function name => SOME (FFunc name)
        | _ => NONE

      fun loop ([], frames, _, _, topRev) = unwindAll (frames, topRev)
        | loop (t :: rest, frames, depth, excess, topRev) =
            case frames of
              (k, accRev) :: fs =>
                (case excess of
                   ek :: exRest =>
                     if matchesClose (ek, t) then
                       loop (rest, (k, Token t :: accRev) :: fs, depth, exRest, topRev)
                     else
                       (case openKind t of
                          SOME nk => loop (rest, (k, Token t :: accRev) :: fs, depth, nk :: excess, topRev)
                        | NONE => loop (rest, (k, Token t :: accRev) :: fs, depth, excess, topRev))
                 | [] =>
                     if matchesClose (k, t) then
                       let
                         val blk = closeFrame (k, accRev)
                         val (frames', topRev') = pushCv (blk, fs, topRev)
                       in
                         loop (rest, frames', depth - 1, [], topRev')
                       end
                     else
                       (case openKind t of
                          SOME nk =>
                            if depth < maxBlockDepth then
                              loop (rest, (nk, []) :: frames, depth + 1, [], topRev)
                            else
                              loop (rest, (k, Token t :: accRev) :: fs, depth, [nk], topRev)
                        | NONE => loop (rest, (k, Token t :: accRev) :: fs, depth, [], topRev)))
            | [] =>
                (case openKind t of
                   SOME nk => loop (rest, [(nk, [])], 1, [], topRev)
                 | NONE => loop (rest, [], 0, [], Token t :: topRev))
    in
      loop (toks, [], 0, [], [])
    end

  fun parseComponentValues (src : string) : component_value list =
    parseComponentValuesFromTokens (List.map #token (tokenize src))

  fun isWsCv (Token Whitespace) = true
    | isWsCv _ = false

  fun dropLeadingWs [] = []
    | dropLeadingWs (cv :: rest) = if isWsCv cv then dropLeadingWs rest else cv :: rest

  fun trimWs cvs = List.rev (dropLeadingWs (List.rev (dropLeadingWs cvs)))

  fun splitImportant (cvs : component_value list) : component_value list * bool =
    let
      val revTrim = dropLeadingWs (List.rev cvs)
    in
      case revTrim of
        Token (Ident kw) :: afterKw =>
          if asciiLower kw = "important" then
            (case dropLeadingWs afterKw of
               Token (Delim #"!") :: afterBang =>
                 (List.rev (dropLeadingWs afterBang), true)
             | _ => (List.rev revTrim, false))
          else (List.rev revTrim, false)
      | _ => (List.rev revTrim, false)
    end

  fun skipToSemicolon [] = []
    | skipToSemicolon (Token Semicolon :: rest) = rest
    | skipToSemicolon (_ :: rest) = skipToSemicolon rest

  fun takeUntilSemicolon ([], accRev) = (List.rev accRev, [])
    | takeUntilSemicolon (Token Semicolon :: rest, accRev) = (List.rev accRev, rest)
    | takeUntilSemicolon (cv :: rest, accRev) = takeUntilSemicolon (rest, cv :: accRev)

  fun consumeAtRuleFromCvs (name : string, rest : component_value list)
      : {name : string, prelude : component_value list, block : component_value list option} * component_value list =
    let
      fun loop ([], preRev) =
            ({name = name, prelude = trimWs (List.rev preRev), block = NONE}, [])
        | loop (Token Semicolon :: xs, preRev) =
            ({name = name, prelude = trimWs (List.rev preRev), block = NONE}, xs)
        | loop (CurlyBlock blk :: xs, preRev) =
            ({name = name, prelude = trimWs (List.rev preRev), block = SOME blk}, xs)
        | loop (cv :: xs, preRev) = loop (xs, cv :: preRev)
    in
      loop (rest, [])
    end

  fun parseDeclarationListFromCvs (cvs : component_value list) : decl_item list =
    let
      fun loop ([], accRev) = List.rev accRev
        | loop (Token Whitespace :: rest, accRev) = loop (rest, accRev)
        | loop (Token Semicolon :: rest, accRev) = loop (rest, accRev)
        | loop (Token (AtKeyword name) :: rest, accRev) =
            let val (atItem, rest') = consumeAtRuleFromCvs (name, rest)
            in loop (rest', NestedAtRule atItem :: accRev) end
        | loop (Token (Ident name) :: rest, accRev) =
            (case dropLeadingWs rest of
               Token Colon :: afterColon =>
                 let
                   val (rawVal, rest') = takeUntilSemicolon (afterColon, [])
                   val trimmed = dropLeadingWs rawVal
                   val (vals, imp) = splitImportant trimmed
                   val decl : declaration = {
                     name = name,
                     value = vals,
                     important = imp
                   }
                 in
                   loop (rest', Decl decl :: accRev)
                 end
             | other => loop (skipToSemicolon other, accRev))
        | loop (_ :: rest, accRev) =
            loop (skipToSemicolon rest, accRev)
    in
      loop (cvs, [])
    end

  fun parseDeclarationList (src : string) : decl_item list =
    parseDeclarationListFromCvs (parseComponentValues src)

  fun parseDeclarations (src : string) : declaration list =
    let
      fun keep ([], accRev) = List.rev accRev
        | keep (Decl d :: rest, accRev) = keep (rest, d :: accRev)
        | keep (NestedAtRule _ :: rest, accRev) = keep (rest, accRev)
    in
      keep (parseDeclarationList src, [])
    end

  fun parseRulesFromCvs (topLevel : bool, cvs : component_value list) : stylesheet =
    let
      fun consumeQualified (firstCv, rest) =
        let
          fun scan ([], _) = (NONE, [])
            | scan (CurlyBlock blk :: xs, preRev) =
                (SOME (QualifiedRule {
                   prelude = trimWs (List.rev preRev),
                   block = blk
                 }), xs)
            | scan (cv :: xs, preRev) = scan (xs, cv :: preRev)
        in
          case firstCv of
            CurlyBlock blk =>
              (SOME (QualifiedRule {prelude = [], block = blk}), rest)
          | _ => scan (rest, [firstCv])
        end

      fun loop ([], accRev) = List.rev accRev
        | loop (Token Whitespace :: rest, accRev) = loop (rest, accRev)
        | loop (Token Cdo :: rest, accRev) =
            if topLevel then loop (rest, accRev)
            else
              (case consumeQualified (Token Cdo, rest) of
                 (SOME r, rest') => loop (rest', r :: accRev)
               | (NONE, rest') => loop (rest', accRev))
        | loop (Token Cdc :: rest, accRev) =
            if topLevel then loop (rest, accRev)
            else
              (case consumeQualified (Token Cdc, rest) of
                 (SOME r, rest') => loop (rest', r :: accRev)
               | (NONE, rest') => loop (rest', accRev))
        | loop (Token (AtKeyword name) :: rest, accRev) =
            let val (atRule, rest') = consumeAtRuleFromCvs (name, rest)
            in loop (rest', AtRule atRule :: accRev) end
        | loop (cv :: rest, accRev) =
            (case consumeQualified (cv, rest) of
               (SOME r, rest') => loop (rest', r :: accRev)
             | (NONE, rest') => loop (rest', accRev))
    in
      loop (cvs, [])
    end

  fun parseStylesheet (src : string) : stylesheet =
    parseRulesFromCvs (true, parseComponentValues src)

  (* ---- Serialization ---- *)

  fun hexEscapeCp (cp : int) : string =
    "\\" ^ Ascii.toLower (Int.fmt StringCvt.HEX cp) ^ " "

  fun escapeIdent (s : string) : string =
    let
      val n = String.size s
      fun loop (i, idx, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val (cp, step) = Utf8.next (s, i)
            val piece =
              if cp = 0x00 then encodeCp Utf8.replacement
              else if (cp >= 0x01 andalso cp <= 0x1F) orelse cp = 0x7F then
                hexEscapeCp cp
              else if idx = 0 andalso isDigit cp then
                hexEscapeCp cp
              else if idx = 1 andalso isDigit cp andalso String.sub (s, 0) = #"-" then
                hexEscapeCp cp
              else if idx = 0 andalso n = 1 andalso cp = 0x2D then
                "\\-"
              else if isIdentCp cp then
                encodeCp cp
              else
                "\\" ^ encodeCp cp
          in
            loop (i + step, idx + 1, piece :: acc)
          end
    in
      loop (0, 0, [])
    end

  fun escapeHashValue (s : string, isId : bool) : string =
    if isId then escapeIdent s
    else
      let
        val n = String.size s
        fun loop (i, acc) =
          if i >= n then String.concat (List.rev acc)
          else
            let
              val (cp, step) = Utf8.next (s, i)
              val piece =
                if cp = 0x00 then encodeCp Utf8.replacement
                else if isIdentCp cp then encodeCp cp
                else if (cp >= 0x01 andalso cp <= 0x1F) orelse cp = 0x7F then hexEscapeCp cp
                else "\\" ^ encodeCp cp
            in
              loop (i + step, piece :: acc)
            end
      in
        loop (0, [])
      end

  fun escapeString (s : string) : string =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val (cp, step) = Utf8.next (s, i)
            val piece =
              if cp = 0x22 then "\\\""
              else if cp = 0x5C then "\\\\"
              else if cp = 0x0A then "\\a "
              else if cp = 0x0D then "\\d "
              else if cp = 0x0C then "\\c "
              else if cp = 0x00 then encodeCp Utf8.replacement
              else encodeCp cp
          in
            loop (i + step, piece :: acc)
          end
    in
      loop (0, [])
    end

  fun escapeUrlInner (s : string) : string =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val (cp, step) = Utf8.next (s, i)
            val piece =
              if isWs cp orelse cp = 0x22 orelse cp = 0x27
                 orelse cp = 0x28 orelse cp = 0x29 orelse cp = 0x5C
              then "\\" ^ encodeCp cp
              else if isNonPrintable cp then hexEscapeCp cp
              else encodeCp cp
          in
            loop (i + step, piece :: acc)
          end
    in
      loop (0, [])
    end

  fun formatNumberRepr (value : real, repr : string) : string =
    if repr <> "" then sanitizeRepr repr else formatRealClean value

  (* CSS Syntax 3 section 9: detect adjacent component values whose
     concatenated text would merge into a different token. *)
  datatype edge_kind =
      EIdent | EAt | EHash | EDimension | ENumber | EPercent | EFunction | EUrl
    | EDelim of char | ELParen | ECdc | EOther

  fun rightEdge (cv : component_value) : edge_kind =
    case cv of
      Token (Ident _) => EIdent
    | Token (AtKeyword _) => EAt
    | Token (Hash _) => EHash
    | Token (Dimension _) => EDimension
    | Token (Number _) => ENumber
    | Token (Percentage _) => EPercent
    | Token (Function _) => EFunction
    | Token (Url _) => EUrl
    | Token (Delim c) => EDelim c
    | Token LParen => ELParen
    | Token Cdc => ECdc
    | _ => EOther

  fun leftEdge (cv : component_value) : edge_kind =
    case cv of
      Token (Ident _) => EIdent
    | Token (AtKeyword _) => EAt
    | Token (Hash _) => EHash
    | Token (Dimension _) => EDimension
    | Token (Number _) => ENumber
    | Token (Percentage _) => EPercent
    | Token (Function _) => EFunction
    | Token (Url _) => EUrl
    | Token (Delim c) => EDelim c
    | Token LParen => ELParen
    | Token Cdc => ECdc
    | ParenBlock _ => ELParen
    | FunctionBlock _ => EFunction
    | _ => EOther

  fun needsCommentSep (prevCv : component_value, nextCv : component_value) : bool =
    let
      val r = rightEdge prevCv
      val l = leftEdge nextCv
      fun isIdentLikeKind k =
        case k of
          EIdent => true
        | EFunction => true
        | EUrl => true
        | _ => false
      fun isNumericKind k =
        case k of
          ENumber => true
        | EPercent => true
        | EDimension => true
        | _ => false
    in
      case (r, l) of
        (EIdent, _) =>
          isIdentLikeKind l orelse isNumericKind l orelse l = EDelim #"-"
          orelse l = ECdc orelse l = ELParen
      | (EAt, _) =>
          isIdentLikeKind l orelse isNumericKind l orelse l = EDelim #"-" orelse l = ECdc
      | (EHash, _) =>
          isIdentLikeKind l orelse isNumericKind l orelse l = EDelim #"-" orelse l = ECdc
      | (EDimension, _) =>
          isIdentLikeKind l orelse isNumericKind l orelse l = EDelim #"-" orelse l = ECdc
      | (EDelim #"#", _) =>
          isIdentLikeKind l orelse isNumericKind l orelse l = EDelim #"-" orelse l = ECdc
      | (EDelim #"-", _) =>
          isIdentLikeKind l orelse isNumericKind l orelse l = EDelim #"-" orelse l = ECdc
      | (ENumber, _) =>
          isIdentLikeKind l orelse isNumericKind l orelse l = EDelim #"%"
          orelse l = EDelim #"."
      | (EDelim #"@", _) =>
          isIdentLikeKind l orelse l = EDelim #"-"
      | (EDelim #".", _) => isNumericKind l
      | (EDelim #"+", _) => isNumericKind l
      | (EDelim #"/", EDelim #"*") => true
      | _ => false
    end

  fun formatToken (tok : token) : string =
    case tok of
      Ident s => escapeIdent s
    | Function name => escapeIdent name ^ "("
    | AtKeyword s => "@" ^ escapeIdent s
    | Hash {value, isId} => "#" ^ escapeHashValue (value, isId)
    | String s => "\"" ^ escapeString s ^ "\""
    | BadString s => "\"" ^ s
    | Url s => "url(" ^ escapeUrlInner s ^ ")"
    | BadUrl s => "url(" ^ s ^ ")"
    | Delim c => String.str c
    | Number {value, repr, ...} => formatNumberRepr (value, repr)
    | Percentage {value, repr} => formatNumberRepr (value, repr) ^ "%"
    | Dimension {value, repr, unit, ...} => formatNumberRepr (value, repr) ^ escapeIdent unit
    | Whitespace => " "
    | Cdo => "<!--"
    | Cdc => "-->"
    | Colon => ":"
    | Semicolon => ";"
    | Comma => ","
    | LBracket => "["
    | RBracket => "]"
    | LParen => "("
    | RParen => ")"
    | LBrace => "{"
    | RBrace => "}"

  fun formatCv (cv : component_value) : string =
    case cv of
      Token t => formatToken t
    | CurlyBlock inner => "{" ^ formatValues inner ^ "}"
    | ParenBlock inner => "(" ^ formatValues inner ^ ")"
    | BracketBlock inner => "[" ^ formatValues inner ^ "]"
    | FunctionBlock {name, args} => escapeIdent name ^ "(" ^ formatValues args ^ ")"

  and formatValues (cvs : component_value list) : string =
    let
      fun loop ([], accRev) = String.concat (List.rev accRev)
        | loop ([cv], accRev) = String.concat (List.rev (formatCv cv :: accRev))
        | loop (cv1 :: (rest as (cv2 :: _)), accRev) =
            let
              val s1 = formatCv cv1
              val acc' =
                if needsCommentSep (cv1, cv2) then "/**/" :: s1 :: accRev
                else s1 :: accRev
            in
              loop (rest, acc')
            end
    in
      loop (cvs, [])
    end

  fun formatDeclaration ({name, value, important} : declaration) : string =
    escapeIdent name ^ ": " ^ formatValues value
    ^ (if important then " !important" else "")

  fun formatDeclarations (decls : declaration list) : string =
    String.concatWith "; " (List.map formatDeclaration decls)

  fun isNestedRuleAt (name : string) : bool =
    let val lo = asciiLower name
    in
      lo = "media" orelse lo = "supports" orelse lo = "document"
      orelse lo = "layer" orelse lo = "container" orelse lo = "scope"
      orelse lo = "keyframes"
    end

  fun formatBlockDecls (blk : component_value list) : string =
    let
      val items = parseDeclarationListFromCvs blk
      fun fmtItem (Decl d) = formatDeclaration d ^ ";"
        | fmtItem (NestedAtRule {name, prelude, block = NONE}) =
            "@" ^ escapeIdent name
            ^ (if List.null prelude then "" else " " ^ formatValues prelude) ^ ";"
        | fmtItem (NestedAtRule {name, prelude, block = SOME b}) =
            "@" ^ escapeIdent name
            ^ (if List.null prelude then "" else " " ^ formatValues prelude)
            ^ " { " ^ formatBlockDecls b ^ " }"
    in
      if List.null items then formatValues (trimWs blk)
      else String.concatWith " " (List.map fmtItem items)
    end

  fun formatRule (r : rule) : string =
    case r of
      QualifiedRule {prelude, block} =>
        let val inner = formatBlockDecls block
        in
          formatValues prelude
          ^ (if inner = "" then " {}" else " { " ^ inner ^ " }")
        end
    | AtRule {name, prelude, block = NONE} =>
        "@" ^ escapeIdent name
        ^ (if List.null prelude then "" else " " ^ formatValues prelude) ^ ";"
    | AtRule {name, prelude, block = SOME blk} =>
        let
          val head =
            "@" ^ escapeIdent name
            ^ (if List.null prelude then "" else " " ^ formatValues prelude)
        in
          if isNestedRuleAt name then
            let
              val nested = parseRulesFromCvs (false, blk)
              val body = String.concatWith "\n" (List.map formatRule nested)
            in
              if body = "" then head ^ " {}"
              else head ^ " {\n" ^ body ^ "\n}"
            end
          else
            let val inner = formatBlockDecls blk
            in head ^ (if inner = "" then " {}" else " { " ^ inner ^ " }") end
        end

  fun formatStylesheet (sheet : stylesheet) : string =
    String.concatWith "\n" (List.map formatRule sheet)

  (* ---- Minifier ---- *)

  fun isMathFunc (name : string) : bool =
    let val lo = asciiLower name
    in lo = "calc" orelse lo = "min" orelse lo = "max" orelse lo = "clamp" end

  fun dropWsAround (keepAddSubWs : bool, cvs : component_value list) : component_value list =
    let
      fun isTightOp cv =
        case cv of
          Token Comma => true
        | Token Semicolon => true
        | Token (Delim #">") => true
        | Token (Delim #"~") => true
        | Token (Delim #"=") => true
        | Token (Delim #"/") => true
        | Token (Delim #"*") => keepAddSubWs
        | Token (Delim #"+") => not keepAddSubWs
        | _ => false

      fun recurseCv cv =
        case cv of
          CurlyBlock inner => CurlyBlock (dropWsAround (false, inner))
        | ParenBlock inner => ParenBlock (dropWsAround (keepAddSubWs, inner))
        | BracketBlock inner => BracketBlock (dropWsAround (false, inner))
        | FunctionBlock {name, args} =>
            FunctionBlock {name = name, args = dropWsAround (isMathFunc name, args)}
        | Token _ => cv

      fun collapse ([], accRev) = List.rev accRev
        | collapse (Token Whitespace :: Token Whitespace :: rest, accRev) =
            collapse (Token Whitespace :: rest, accRev)
        | collapse (cv :: rest, accRev) = collapse (rest, recurseCv cv :: accRev)

      val collapsed = trimWs (collapse (cvs, []))

      fun strip ([], accRev) = List.rev accRev
        | strip (Token Whitespace :: (rest as (nxt :: _)), accRev) =
            let
              val prevTight = case accRev of p :: _ => isTightOp p | [] => true
              val nextTight = isTightOp nxt
            in
              if prevTight orelse nextTight then strip (rest, accRev)
              else strip (rest, Token Whitespace :: accRev)
            end
        | strip (cv :: rest, accRev) = strip (rest, cv :: accRev)
    in
      strip (collapsed, [])
    end

  fun minifyDecl ({name, value, important} : declaration) : string =
    escapeIdent name ^ ":" ^ formatValues (dropWsAround (false, value))
    ^ (if important then "!important" else "")

  fun minifyBlockDecls (blk : component_value list) : string =
    let
      val items = parseDeclarationListFromCvs blk
      fun fmtItem (Decl d) = minifyDecl d
        | fmtItem (NestedAtRule {name, prelude, block = NONE}) =
            "@" ^ escapeIdent name
            ^ (if List.null prelude then "" else " " ^ formatValues (dropWsAround (false, prelude)))
        | fmtItem (NestedAtRule {name, prelude, block = SOME b}) =
            "@" ^ escapeIdent name
            ^ (if List.null prelude then "" else " " ^ formatValues (dropWsAround (false, prelude)))
            ^ "{" ^ minifyBlockDecls b ^ "}"
    in
      if List.null items then formatValues (dropWsAround (false, blk))
      else String.concatWith ";" (List.map fmtItem items)
    end

  fun minifyRule (r : rule) : string =
    case r of
      QualifiedRule {prelude, block} =>
        formatValues (dropWsAround (false, prelude)) ^ "{" ^ minifyBlockDecls block ^ "}"
    | AtRule {name, prelude, block = NONE} =>
        "@" ^ escapeIdent name
        ^ (if List.null prelude then "" else " " ^ formatValues (dropWsAround (false, prelude))) ^ ";"
    | AtRule {name, prelude, block = SOME blk} =>
        let
          val head =
            "@" ^ escapeIdent name
            ^ (if List.null prelude then "" else " " ^ formatValues (dropWsAround (false, prelude)))
        in
          if isNestedRuleAt name then
            let val nested = parseRulesFromCvs (false, blk)
            in head ^ "{" ^ String.concat (List.map minifyRule nested) ^ "}" end
          else
            head ^ "{" ^ minifyBlockDecls blk ^ "}"
        end

  fun minifyStylesheet (sheet : stylesheet) : string =
    String.concat (List.map minifyRule sheet)

  (* ---- Pretty printer over lib/pretty ---- *)

  fun sepBy (sep : 'a Pretty.doc) (ds : 'a Pretty.doc list) : 'a Pretty.doc =
    case ds of
      [] => Pretty.empty
    | [d] => d
    | d :: rest => Pretty.concat [d, sep, sepBy sep rest]

  fun prettyDeclItem (item : decl_item) : unit Pretty.doc =
    case item of
      Decl d => Pretty.text (formatDeclaration d ^ ";")
    | NestedAtRule {name, prelude, block = NONE} =>
        Pretty.text ("@" ^ escapeIdent name
          ^ (if List.null prelude then "" else " " ^ formatValues prelude) ^ ";")
    | NestedAtRule {name, prelude, block = SOME b} =>
        let
          val head =
            "@" ^ escapeIdent name
            ^ (if List.null prelude then "" else " " ^ formatValues prelude)
          val inner = parseDeclarationListFromCvs b
        in
          if List.null inner then Pretty.text (head ^ " {}")
          else
            Pretty.group (Pretty.concat [
              Pretty.text (head ^ " {"),
              Pretty.nest 2 (Pretty.concat [Pretty.line, sepBy Pretty.line (List.map prettyDeclItem inner)]),
              Pretty.line,
              Pretty.text "}"
            ])
        end

  fun prettyRule (r : rule) : unit Pretty.doc =
    case r of
      QualifiedRule {prelude, block} =>
        let
          val head = formatValues prelude
          val items = parseDeclarationListFromCvs block
        in
          if List.null items then
            let val raw = formatValues (trimWs block)
            in
              if raw = "" then Pretty.text (head ^ " {}")
              else Pretty.text (head ^ " { " ^ raw ^ " }")
            end
          else
            Pretty.group (Pretty.concat [
              Pretty.text (head ^ " {"),
              Pretty.nest 2 (Pretty.concat [
                Pretty.hardline,
                sepBy Pretty.hardline (List.map prettyDeclItem items)
              ]),
              Pretty.hardline,
              Pretty.text "}"
            ])
        end
    | AtRule {name, prelude, block = NONE} =>
        Pretty.text ("@" ^ escapeIdent name
          ^ (if List.null prelude then "" else " " ^ formatValues prelude) ^ ";")
    | AtRule {name, prelude, block = SOME blk} =>
        let
          val head =
            "@" ^ escapeIdent name
            ^ (if List.null prelude then "" else " " ^ formatValues prelude)
        in
          if isNestedRuleAt name then
            let val nested = parseRulesFromCvs (false, blk)
            in
              if List.null nested then Pretty.text (head ^ " {}")
              else
                Pretty.concat [
                  Pretty.text (head ^ " {"),
                  Pretty.nest 2 (Pretty.concat [
                    Pretty.hardline,
                    sepBy Pretty.hardline (List.map prettyRule nested)
                  ]),
                  Pretty.hardline,
                  Pretty.text "}"
                ]
            end
          else
            let val items = parseDeclarationListFromCvs blk
            in
              if List.null items then
                let val raw = formatValues (trimWs blk)
                in
                  if raw = "" then Pretty.text (head ^ " {}")
                  else Pretty.text (head ^ " { " ^ raw ^ " }")
                end
              else
                Pretty.concat [
                  Pretty.text (head ^ " {"),
                  Pretty.nest 2 (Pretty.concat [
                    Pretty.hardline,
                    sepBy Pretty.hardline (List.map prettyDeclItem items)
                  ]),
                  Pretty.hardline,
                  Pretty.text "}"
                ]
            end
        end

  fun prettyStylesheet (width : int) (sheet : stylesheet) : string =
    Pretty.render width (sepBy Pretty.hardline (List.map prettyRule sheet))
end
