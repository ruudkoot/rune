(* Pattern AST and parser for XML Schema 1.1 Appendix G, XPath 3.1 section
   7.6.1, RFC 9485 I-Regexp, and PCRE-lite regular expressions. *)
structure RegexAst =
struct
  datatype dialect = Xsd1_1 | XPath3_1 | IRegexp | IRegexpSearch | PcreLite

  fun isIRegexp IRegexp = true
    | isIRegexp IRegexpSearch = true
    | isIRegexp _ = false

  fun isXsdLike d = d = Xsd1_1 orelse isIRegexp d

  type flags = {
    dotAll : bool,
    multiLine : bool,
    caseInsensitive : bool,
    ignoreWhitespace : bool,
    literal : bool
  }

  exception SyntaxError of {code : string, offset : int, message : string}

  datatype repeat_mode = Greedy | Reluctant | Possessive

  datatype expr =
      Empty
    | Char of int
    | CharCI of int
    | Class of RegexClass.t
    | StartAnchor of bool
    | EndAnchor of bool
    | InputStart
    | InputEnd
    | InputEndOptNL
    | WordBoundary of bool
    | Backref of int * bool
    | Capture of int * expr
    | Seq of expr list
    | Alt of expr list
    | Repeat of {body : expr, min : int, max : int option, mode : repeat_mode}
    | Atomic of expr
    | Lookahead of bool * expr
    | Lookbehind of bool * int * expr

  datatype class_atom =
      CSingle of int
    | CPred of RegexClass.pred

  datatype atom_res =
      AtomExpr of expr
    | AtomDirective

  fun isXmlSpace cp =
    cp = 0x09 orelse cp = 0x0A orelse cp = 0x0D orelse cp = 0x20

  fun isPcreXSpace cp =
    cp = 0x20 orelse (cp >= 0x09 andalso cp <= 0x0D)

  fun isDigit cp = cp >= 0x30 andalso cp <= 0x39

  fun isGroupNameStart cp =
    (cp >= 0x41 andalso cp <= 0x5A)
    orelse (cp >= 0x61 andalso cp <= 0x7A)
    orelse cp = 0x5F

  fun isGroupNameChar cp =
    isGroupNameStart cp orelse isDigit cp

  fun isPcrePunctEsc cp =
    (cp >= 0x20 andalso cp <= 0x2F)
    orelse (cp >= 0x3A andalso cp <= 0x40)
    orelse (cp >= 0x5B andalso cp <= 0x60)
    orelse (cp >= 0x7B andalso cp <= 0x7E)

  fun isBlockNameChar cp =
    (cp >= 0x30 andalso cp <= 0x39)
    orelse (cp >= 0x41 andalso cp <= 0x5A)
    orelse (cp >= 0x61 andalso cp <= 0x7A)
    orelse cp = 0x2D

  fun errCodeOf Xsd1_1 = "XSD-REGEX"
    | errCodeOf XPath3_1 = "FORX0002"
    | errCodeOf IRegexp = "IREGEXP"
    | errCodeOf IRegexpSearch = "IREGEXP"
    | errCodeOf PcreLite = "PCRE-REGEX"

  fun decodePattern (errCode : string, pat : string) : (int * int) vector =
    let
      val n = size pat
      fun go (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          case Utf8.decode (pat, i) of
            SOME (cp, len) => go (i + len, (cp, i) :: acc)
          | NONE =>
              raise SyntaxError {
                code = errCode,
                offset = i,
                message = "invalid UTF-8 byte sequence in regular expression"
              }
    in
      go (0, [])
    end

  (* Strip unescaped XML whitespace outside character classes for XPath x flag *)
  fun stripWhitespaceOutsideClasses (toks : (int * int) vector) : (int * int) vector =
    let
      val n = Vector.length toks
      fun go (i, depth, esc, dash, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val tok as (cp, _) = Vector.sub (toks, i)
          in
            if depth = 0 then
              if isXmlSpace cp then
                go (i + 1, 0, esc, false, acc)
              else if esc then
                go (i + 1, 0, false, false, tok :: acc)
              else if cp = 0x5C then
                go (i + 1, 0, true, false, tok :: acc)
              else if cp = 0x5B then
                go (i + 1, 1, false, false, tok :: acc)
              else
                go (i + 1, 0, false, false, tok :: acc)
            else
              if esc then
                go (i + 1, depth, false, false, tok :: acc)
              else if cp = 0x5C then
                go (i + 1, depth, true, false, tok :: acc)
              else if cp = 0x2D then
                go (i + 1, depth, false, true, tok :: acc)
              else if cp = 0x5B andalso dash then
                go (i + 1, depth + 1, false, false, tok :: acc)
              else if cp = 0x5D then
                go (i + 1, depth - 1, false, false, tok :: acc)
              else
                go (i + 1, depth, false, false, tok :: acc)
          end
    in
      go (0, 0, false, false, [])
    end

  fun charExpr (ci : bool, cp : int) : expr =
    if ci andalso RegexClass.hasCaseVariants cp then
      CharCI (RegexClass.foldCodePoint cp)
    else
      Char cp

  val pcreCasedLettersPred : RegexClass.pred =
    RegexClass.unionPred
      [RegexClass.Category CodePoint.UppercaseLetter,
       RegexClass.Category CodePoint.LowercaseLetter,
       RegexClass.Category CodePoint.TitlecaseLetter]

  fun fixedWidth (e : expr) : int option =
    case e of
      Empty => SOME 0
    | Char _ => SOME 1
    | CharCI _ => SOME 1
    | Class _ => SOME 1
    | StartAnchor _ => SOME 0
    | EndAnchor _ => SOME 0
    | InputStart => SOME 0
    | InputEnd => SOME 0
    | InputEndOptNL => SOME 0
    | WordBoundary _ => SOME 0
    | Backref _ => NONE
    | Capture (_, inner) => fixedWidth inner
    | Atomic inner => fixedWidth inner
    | Lookahead _ => SOME 0
    | Lookbehind _ => SOME 0
    | Seq es =>
        let
          fun sum ([], acc) = SOME acc
            | sum (x :: xs, acc) =
                case fixedWidth x of
                  NONE => NONE
                | SOME w =>
                    let val next = acc + w
                    in if next > 1000000 then NONE else sum (xs, next) end
        in
          sum (es, 0)
        end
    | Alt [] => SOME 0
    | Alt (first :: rest) =>
        (case fixedWidth first of
           NONE => NONE
         | SOME w =>
             if List.all (fn x => fixedWidth x = SOME w) rest then SOME w
             else NONE)
    | Repeat {body, min, max, ...} =>
        (case max of
           NONE =>
             if fixedWidth body = SOME 0 then SOME 0 else NONE
         | SOME m =>
             if min = m then
               if m = 0 then SOME 0
               else
                 (case fixedWidth body of
                    NONE => NONE
                  | SOME w =>
                      if w > 0 andalso m > 1000000 div w then NONE
                      else SOME (m * w))
             else if fixedWidth body = SOME 0 then SOME 0
             else NONE)

  fun parse {dialect : dialect, flags : flags} (pat : string)
      : {expr : expr, numGroups : int, groupNames : (string * int) list, usesBacktrackVm : bool} =
    let
      val errCode = errCodeOf dialect
      fun fail (off, msg) = raise SyntaxError {code = errCode, offset = off, message = msg}

      val () =
        if isXsdLike dialect andalso
           (#dotAll flags orelse #multiLine flags orelse #caseInsensitive flags
            orelse #ignoreWhitespace flags orelse #literal flags)
        then
          raise SyntaxError {
            code = "FORX0001",
            offset = 0,
            message = "flags are not supported in this regex dialect"
          }
        else ()

      val rawToks = decodePattern (errCode, pat)
      val topCi = #caseInsensitive flags
    in
      if (dialect = XPath3_1 orelse dialect = PcreLite) andalso #literal flags then
        let
          val n = Vector.length rawToks
          fun build (i, acc) =
            if i >= n then List.rev acc
            else build (i + 1, charExpr (topCi, #1 (Vector.sub (rawToks, i))) :: acc)
          val e =
            case build (0, []) of
              [] => Empty
            | [x] => x
            | xs => Seq xs
        in
          {expr = e, numGroups = 0, groupNames = [], usesBacktrackVm = false}
        end
      else
        let
          val toks =
            if dialect = XPath3_1 andalso #ignoreWhitespace flags then
              stripWhitespaceOutsideClasses rawToks
            else rawToks
          val n = Vector.length toks
          val patLen = size pat
          val pos = ref 0
          val nextGroup = ref 0
          val closedGroups : int list ref = ref []
          val groupNamesRev : (string * int) list ref = ref []
          val usesBacktrackVm = ref false

          fun atEnd () = !pos >= n
          fun curOff () = if !pos < n then #2 (Vector.sub (toks, !pos)) else patLen
          fun peek () = if !pos < n then SOME (#1 (Vector.sub (toks, !pos))) else NONE
          fun peekAt k =
            let val idx = !pos + k
            in if idx < n then SOME (#1 (Vector.sub (toks, idx))) else NONE end
          fun bump () =
            let val tok = Vector.sub (toks, !pos)
            in pos := !pos + 1; tok end

          fun isClosed g = List.exists (fn x => x = g) (!closedGroups)

          fun skipX (fl : flags) : unit =
            if dialect = PcreLite andalso #ignoreWhitespace fl then
              case peek () of
                SOME cp =>
                  if isPcreXSpace cp then (ignore (bump ()); skipX fl)
                  else if cp = 0x23 then
                    let
                      fun skipLine () =
                        case peek () of
                          NONE => ()
                        | SOME 0x0A => ignore (bump ())
                        | SOME _ => (ignore (bump ()); skipLine ())
                    in
                      ignore (bump ());
                      skipLine ();
                      skipX fl
                    end
                  else ()
              | NONE => ()
            else ()

          fun hexVal (cp : int) : int option =
            if cp >= 0x30 andalso cp <= 0x39 then SOME (cp - 0x30)
            else if cp >= 0x41 andalso cp <= 0x46 then SOME (cp - 0x41 + 10)
            else if cp >= 0x61 andalso cp <= 0x66 then SOME (cp - 0x61 + 10)
            else NONE

          fun parseHexFixed (escOff : int, count : int) : int =
            let
              fun go (0, acc) = acc
                | go (k, acc) =
                    case peek () of
                      SOME cp =>
                        (case hexVal cp of
                           SOME d => (ignore (bump ()); go (k - 1, acc * 16 + d))
                         | NONE => fail (escOff, "invalid hexadecimal escape sequence"))
                    | NONE => fail (escOff, "truncated hexadecimal escape sequence")
            in
              go (count, 0)
            end

          fun parseHexBraced (escOff : int) : int =
            let
              val _ = bump () (* '{' *)
              fun go (readAny, acc) =
                case peek () of
                  NONE => fail (escOff, "unterminated braced hex escape")
                | SOME 0x7D =>
                    (ignore (bump ());
                     if not readAny then fail (escOff, "empty braced hex escape")
                     else if not (Utf8.isScalar acc) then
                       fail (escOff, "hex escape is not a valid Unicode scalar")
                     else acc)
                | SOME cp =>
                    (case hexVal cp of
                       SOME d =>
                         (ignore (bump ());
                          if acc > 0x10FFFF then fail (escOff, "hex escape exceeds 0x10FFFF")
                          else go (true, acc * 16 + d))
                     | NONE => fail (escOff, "invalid hexadecimal digit in braced escape"))
            in
              go (false, 0)
            end

          fun parseSingleCharEsc (inClass : bool) (escOff, cp) : int option =
            case cp of
              0x6E => SOME 0x0A (* \n *)
            | 0x72 => SOME 0x0D (* \r *)
            | 0x74 => SOME 0x09 (* \t *)
            | 0x76 => if dialect = PcreLite then SOME 0x0B else NONE (* \v *)
            | 0x66 => if dialect = PcreLite then SOME 0x0C else NONE (* \f *)
            | 0x62 => if dialect = PcreLite andalso inClass then SOME 0x08 else NONE (* [\b] *)
            | 0x78 => (* \xNN or \x{H...} *)
                if dialect = PcreLite then
                  (case peek () of
                     SOME 0x7B => SOME (parseHexBraced escOff)
                   | _ => SOME (parseHexFixed (escOff, 2)))
                else NONE
            | 0x75 => (* \uNNNN or \u{H...} *)
                if dialect = PcreLite then
                  (case peek () of
                     SOME 0x7B => SOME (parseHexBraced escOff)
                   | _ =>
                       let val v = parseHexFixed (escOff, 4)
                       in
                         if Utf8.isScalar v then SOME v
                         else fail (escOff, "Unicode escape is a surrogate code point")
                       end)
                else NONE
            | 0x5C => SOME 0x5C (* \\ *)
            | 0x7C => SOME 0x7C (* \| *)
            | 0x2E => SOME 0x2E (* \. *)
            | 0x2D => SOME 0x2D (* \- *)
            | 0x5E => SOME 0x5E (* \^ *)
            | 0x3F => SOME 0x3F (* \? *)
            | 0x2A => SOME 0x2A (* \* *)
            | 0x2B => SOME 0x2B (* \+ *)
            | 0x7B => SOME 0x7B (* \{ *)
            | 0x7D => SOME 0x7D (* \} *)
            | 0x28 => SOME 0x28 (* \( *)
            | 0x29 => SOME 0x29 (* \) *)
            | 0x5B => SOME 0x5B (* \[ *)
            | 0x5D => SOME 0x5D (* \] *)
            | 0x24 =>
                if dialect = XPath3_1 orelse dialect = PcreLite then SOME 0x24
                else fail (escOff, "escape \\$ is not allowed in this regex dialect")
            | _ =>
                if dialect = PcreLite andalso isPcrePunctEsc cp then SOME cp
                else NONE

          fun applyPcreCiPred (ci : bool, p : RegexClass.pred) : RegexClass.pred =
            if not ci orelse dialect <> PcreLite then p
            else
              case p of
                RegexClass.Category CodePoint.UppercaseLetter => pcreCasedLettersPred
              | RegexClass.Category CodePoint.LowercaseLetter => pcreCasedLettersPred
              | RegexClass.Category CodePoint.TitlecaseLetter => pcreCasedLettersPred
              | RegexClass.Neg inner => RegexClass.Neg (applyPcreCiPred (ci, inner))
              | _ => p

          fun parsePropEscape (ci : bool, escOff : int, negated : bool) : RegexClass.pred =
            (case peek () of
               SOME 0x7B => (ignore (bump ()); ())
             | _ => fail (escOff, "expected '{' after \\p or \\P");
             let
               fun readName acc =
                 case peek () of
                   NONE => fail (escOff, "unterminated \\p{...} escape")
                 | SOME 0x7D => (ignore (bump ()); String.implode (List.rev acc))
                 | SOME cp =>
                     if cp < 128 then (ignore (bump ()); readName (Char.chr cp :: acc))
                     else fail (curOff (), "non-ASCII character in Unicode property name")
               val name = readName []
               val () = if size name = 0 then fail (escOff, "empty Unicode property name") else ()
               val basePred =
                 if size name >= 2 andalso String.sub (name, 0) = #"I" andalso String.sub (name, 1) = #"s" then
                   if isIRegexp dialect then
                     fail (escOff, "Unicode blocks are not supported in I-Regexp: " ^ name)
                   else
                     let
                       val blockRaw = String.extract (name, 2, NONE)
                       val () =
                         if size blockRaw = 0 orelse
                            not (CharVector.all (fn c => isBlockNameChar (Char.ord c)) blockRaw)
                         then fail (escOff, "invalid Unicode block name: " ^ name)
                         else ()
                     in
                       case RegexClass.lookupBlock blockRaw of
                         SOME (lo, hi) => RegexClass.rangesPred [(lo, hi)]
                       | NONE => fail (escOff, "unknown Unicode block: " ^ name)
                     end
                 else if isIRegexp dialect andalso name = "Cs" then
                   fail (escOff, "surrogate category Cs is not allowed in I-Regexp")
                 else
                   case RegexClass.lookupCategory name of
                     SOME p => p
                   | NONE => fail (escOff, "unknown Unicode category: " ^ name)
               val finalBase = applyPcreCiPred (ci, basePred)
             in
               if negated then RegexClass.Neg finalBase else finalBase
             end)

          fun parseMultiCharEsc (ci : bool, escOff : int, cp : int) : RegexClass.pred option =
            if isIRegexp dialect then
              case cp of
                0x70 => SOME (parsePropEscape (ci, escOff, false))     (* \p{...} *)
              | 0x50 => SOME (parsePropEscape (ci, escOff, true))      (* \P{...} *)
              | _ => NONE
            else if dialect = PcreLite then
              case cp of
                0x73 => SOME RegexClass.PcreSpace                      (* \s *)
              | 0x53 => SOME (RegexClass.Neg RegexClass.PcreSpace)     (* \S *)
              | 0x64 => SOME RegexClass.digitPred                      (* \d *)
              | 0x44 => SOME (RegexClass.Neg RegexClass.digitPred)     (* \D *)
              | 0x77 => SOME RegexClass.PcreWordChar                   (* \w *)
              | 0x57 => SOME (RegexClass.Neg RegexClass.PcreWordChar)  (* \W *)
              | 0x70 => SOME (parsePropEscape (ci, escOff, false))     (* \p{...} *)
              | 0x50 => SOME (parsePropEscape (ci, escOff, true))      (* \P{...} *)
              | _ => NONE
            else
              case cp of
                0x73 => SOME RegexClass.spacePred                      (* \s *)
              | 0x53 => SOME (RegexClass.Neg RegexClass.spacePred)     (* \S *)
              | 0x69 => SOME RegexClass.NameStart                      (* \i *)
              | 0x49 => SOME (RegexClass.Neg RegexClass.NameStart)     (* \I *)
              | 0x63 => SOME RegexClass.NameChar                       (* \c *)
              | 0x43 => SOME (RegexClass.Neg RegexClass.NameChar)      (* \C *)
              | 0x64 => SOME RegexClass.digitPred                      (* \d *)
              | 0x44 => SOME (RegexClass.Neg RegexClass.digitPred)     (* \D *)
              | 0x77 => SOME RegexClass.WordChar                       (* \w *)
              | 0x57 => SOME (RegexClass.Neg RegexClass.WordChar)      (* \W *)
              | 0x70 => SOME (parsePropEscape (ci, escOff, false))     (* \p{...} *)
              | 0x50 => SOME (parsePropEscape (ci, escOff, true))      (* \P{...} *)
              | _ => NONE

          val maxNestingDepth = 256

          fun checkDepth (depth : int, off : int) : unit =
            if depth >= maxNestingDepth then
              fail (off, "regular expression nesting depth limit exceeded")
            else ()

          fun addGroupName (openOff : int, name : string, g : int) : unit =
            if List.exists (fn (nm, _) => nm = name) (!groupNamesRev) then
              fail (openOff, "duplicate capture group name: " ^ name)
            else
              groupNamesRev := (name, g) :: !groupNamesRev

          (* Parse a character class expression: '[' charGroup ']' *)
          fun parseCharClass (depth : int, ci : bool) : RegexClass.pred =
            let
              val startOff = curOff ()
              val () = checkDepth (depth, startOff)
              val _ = bump () (* '[' *)
              val negated =
                case peek () of
                  SOME 0x5E => (ignore (bump ()); true)
                | _ => false

              fun parseRangeEnd () : int =
                case peek () of
                  NONE => fail (startOff, "unterminated character class")
                | SOME 0x5D => fail (curOff (), "missing range endpoint before ']'")
                | SOME 0x5B =>
                    if dialect = PcreLite then (ignore (bump ()); 0x5B)
                    else fail (curOff (), "unescaped '[' in character range")
                | SOME 0x2D =>
                    if dialect = PcreLite then (ignore (bump ()); 0x2D)
                    else fail (curOff (), "unescaped '-' cannot be end of character range")
                | SOME 0x5C =>
                    let
                      val escOff = curOff ()
                      val _ = bump ()
                    in
                      case peek () of
                        NONE => fail (escOff, "trailing backslash in character class")
                      | SOME cp =>
                          (ignore (bump ());
                           case parseSingleCharEsc true (escOff, cp) of
                             SOME c => c
                           | NONE => fail (escOff, "invalid escape as range endpoint"))
                    end
                | SOME cp => (ignore (bump ()); cp)

              fun parseClassAtom (isFirst : bool) : class_atom =
                case peek () of
                  NONE => fail (startOff, "unterminated character class")
                | SOME 0x5B =>
                    if dialect = PcreLite then (ignore (bump ()); CSingle 0x5B)
                    else fail (curOff (), "unescaped '[' inside character class")
                | SOME 0x5C =>
                    let
                      val escOff = curOff ()
                      val _ = bump ()
                    in
                      case peek () of
                        NONE => fail (escOff, "trailing backslash in character class")
                      | SOME cp =>
                          (ignore (bump ());
                           case parseSingleCharEsc true (escOff, cp) of
                             SOME c => CSingle c
                           | NONE =>
                               (case parseMultiCharEsc (ci, escOff, cp) of
                                  SOME p => CPred p
                                | NONE => fail (escOff, "invalid escape in character class")))
                    end
                | SOME 0x2D =>
                    if dialect = PcreLite then (ignore (bump ()); CSingle 0x2D)
                    else
                      let val off = curOff ()
                      in
                        if peekAt 1 = SOME 0x2D then
                          fail (off, "unescaped '--' inside character class")
                        else if isFirst orelse peekAt 1 = SOME 0x5D then (ignore (bump ()); CSingle 0x2D)
                        else fail (off, "unescaped '-' inside character class")
                      end
                | SOME cp => (ignore (bump ()); CSingle cp)

              fun addRange (lo, hi, rangesAcc) =
                if ci then
                  List.revAppend (RegexClass.expandCaseRanges [(lo, hi)], rangesAcc)
                else
                  (lo, hi) :: rangesAcc

              fun parseItems (isFirst, rangesAcc, predsAcc) =
                case peek () of
                  NONE => fail (startOff, "unterminated character class")
                | SOME 0x5D =>
                    if isFirst then
                      if dialect = PcreLite then
                        (ignore (bump ());
                         consumeAtom (CSingle 0x5D, rangesAcc, predsAcc))
                      else
                        fail (startOff, "empty character class")
                    else (rangesAcc, predsAcc)
                | SOME 0x2D =>
                    if dialect <> PcreLite andalso peekAt 1 = SOME 0x5B then
                      if isIRegexp dialect then
                        fail (curOff (), "character class subtraction is not supported in I-Regexp")
                      else if isFirst then fail (curOff (), "nothing before character class subtraction")
                      else (rangesAcc, predsAcc)
                    else
                      let val atom = parseClassAtom isFirst
                      in consumeAtom (atom, rangesAcc, predsAcc) end
                | SOME _ =>
                    let val atom = parseClassAtom isFirst
                    in consumeAtom (atom, rangesAcc, predsAcc) end

              and consumeAtom (CSingle c1, rangesAcc, predsAcc) =
                    (case (peek (), peekAt 1) of
                       (SOME 0x2D, SOME nextCp) =>
                         if nextCp <> 0x5D andalso (dialect = PcreLite orelse nextCp <> 0x5B) then
                           let
                             val dashOff = curOff ()
                             val _ = bump () (* '-' *)
                             val c2 = parseRangeEnd ()
                             val () =
                               if c1 > c2 then fail (dashOff, "character range start exceeds end")
                               else ()
                           in
                             parseItems (false, addRange (c1, c2, rangesAcc), predsAcc)
                           end
                         else
                           parseItems (false, addRange (c1, c1, rangesAcc), predsAcc)
                     | _ =>
                         parseItems (false, addRange (c1, c1, rangesAcc), predsAcc))
                | consumeAtom (CPred p, rangesAcc, predsAcc) =
                    (case (peek (), peekAt 1) of
                       (SOME 0x2D, SOME nextCp) =>
                         if dialect <> PcreLite andalso nextCp <> 0x5D andalso nextCp <> 0x5B then
                           fail (curOff (), "character class escape cannot start a range")
                         else
                           parseItems (false, rangesAcc, p :: predsAcc)
                     | _ => parseItems (false, rangesAcc, p :: predsAcc))

              val (rangesAcc, predsAcc) = parseItems (true, [], [])
              val allPreds =
                case rangesAcc of
                  [] => List.rev predsAcc
                | _ => RegexClass.rangesPred rangesAcc :: List.rev predsAcc
              val posPred = RegexClass.unionPred allPreds
              val basePred = if negated then RegexClass.Neg posPred else posPred
              val finalPred =
                if isIRegexp dialect orelse dialect = PcreLite then basePred
                else
                  case (peek (), peekAt 1) of
                    (SOME 0x2D, SOME 0x5B) =>
                      let
                        val _ = bump () (* '-' *)
                        val subPred = parseCharClass (depth + 1, ci)
                      in
                        RegexClass.Diff (basePred, subPred)
                      end
                  | _ => basePred
            in
              case peek () of
                SOME 0x5D => (ignore (bump ()); finalPred)
              | _ => fail (curOff (), "expected ']' closing character class")
            end

          fun parseBackref (ci : bool, escOff : int, firstDigit : int) : expr =
            if isXsdLike dialect then
              fail (escOff, "backreferences are not supported in this regex dialect")
            else if firstDigit = 0 then
              fail (escOff, "invalid backreference \\0")
            else
              let
                val maxOpened = !nextGroup
                fun extend acc =
                  case peek () of
                    SOME cp =>
                      if isDigit cp then
                        let val next = acc * 10 + (cp - 0x30)
                        in
                          if next <= maxOpened andalso next <= 99 then
                            (ignore (bump ()); extend next)
                          else acc
                        end
                      else acc
                  | NONE => acc
                val g = extend firstDigit
              in
                if g > maxOpened orelse not (isClosed g) then
                  fail (escOff, "invalid backreference \\" ^ Int.toString g)
                else
                  (usesBacktrackVm := true; Backref (g, ci))
              end

          fun parseNonNegInt (startOff : int) : int =
            let
              val maxBound = 200000
              fun go (readAny, acc) =
                case peek () of
                  SOME cp =>
                    if isDigit cp then
                      let
                        val d = cp - 0x30
                        val _ = bump ()
                      in
                        if acc > (maxBound - d) div 10 then
                          fail (startOff, "quantifier bound too large")
                        else go (true, acc * 10 + d)
                      end
                    else if readAny then acc
                    else fail (curOff (), "expected digit in quantifier")
                | NONE =>
                    if readAny then acc
                    else fail (startOff, "unterminated quantifier")
            in
              go (false, 0)
            end

          fun parseQuantifier () : (int * int option * repeat_mode) option =
            let
              fun readMode () =
                case peek () of
                  SOME 0x3F =>
                    if isXsdLike dialect then
                      fail (curOff (), "reluctant quantifiers are not supported in this regex dialect")
                    else (ignore (bump ()); Reluctant)
                | SOME 0x2B =>
                    if dialect = PcreLite then
                      (ignore (bump ()); usesBacktrackVm := true; Possessive)
                    else fail (curOff (), "unexpected quantifier '+'")
                | _ => Greedy
              fun checkNoExtraQuant () =
                case peek () of
                  SOME 0x3F => fail (curOff (), "unexpected quantifier '?'")
                | SOME 0x2A => fail (curOff (), "unexpected quantifier '*'")
                | SOME 0x2B => fail (curOff (), "unexpected quantifier '+'")
                | SOME 0x7B => fail (curOff (), "unexpected quantifier '{'")
                | _ => ()
            in
              case peek () of
                SOME 0x3F => (ignore (bump ()); let val m = readMode () in checkNoExtraQuant (); SOME (0, SOME 1, m) end)
              | SOME 0x2A => (ignore (bump ()); let val m = readMode () in checkNoExtraQuant (); SOME (0, NONE, m) end)
              | SOME 0x2B => (ignore (bump ()); let val m = readMode () in checkNoExtraQuant (); SOME (1, NONE, m) end)
              | SOME 0x7B =>
                  let
                    val qOff = curOff ()
                    val _ = bump () (* '{' *)
                    val minVal = parseNonNegInt qOff
                    val maxOpt =
                      case peek () of
                        SOME 0x7D => (ignore (bump ()); SOME minVal)
                      | SOME 0x2C =>
                          (ignore (bump ());
                           case peek () of
                             SOME 0x7D => (ignore (bump ()); NONE)
                           | _ =>
                               let val maxVal = parseNonNegInt qOff
                               in
                                 case peek () of
                                   SOME 0x7D =>
                                     (ignore (bump ());
                                      if maxVal < minVal then
                                        fail (qOff, "quantifier maximum is less than minimum")
                                      else SOME maxVal)
                                 | _ => fail (curOff (), "expected '}' closing quantifier")
                               end)
                      | _ => fail (curOff (), "expected ',' or '}' in quantifier")
                    val m = readMode ()
                    val () = checkNoExtraQuant ()
                  in
                    SOME (minVal, maxOpt, m)
                  end
              | _ => NONE
            end

          fun parseGroupName (openOff : int) : string =
            let
              fun readRest acc =
                case peek () of
                  NONE => fail (openOff, "unterminated named capture group")
                | SOME 0x3E =>
                    (ignore (bump ()); String.implode (List.rev acc))
                | SOME cp =>
                    if isGroupNameChar cp then
                      (ignore (bump ()); readRest (Char.chr cp :: acc))
                    else fail (curOff (), "invalid character in capture group name")
            in
              case peek () of
                NONE => fail (openOff, "unterminated named capture group")
              | SOME 0x3E => fail (curOff (), "empty capture group name")
              | SOME cp =>
                  if isGroupNameStart cp then
                    (ignore (bump ()); readRest [Char.chr cp])
                  else fail (curOff (), "invalid start of capture group name")
            end

          fun setFlag (letter : int, on : bool, fl : flags) : flags =
            case letter of
              0x69 => {dotAll = #dotAll fl, multiLine = #multiLine fl,
                       caseInsensitive = on, ignoreWhitespace = #ignoreWhitespace fl,
                       literal = #literal fl}
            | 0x6D => {dotAll = #dotAll fl, multiLine = on,
                       caseInsensitive = #caseInsensitive fl,
                       ignoreWhitespace = #ignoreWhitespace fl,
                       literal = #literal fl}
            | 0x73 => {dotAll = on, multiLine = #multiLine fl,
                       caseInsensitive = #caseInsensitive fl,
                       ignoreWhitespace = #ignoreWhitespace fl,
                       literal = #literal fl}
            | 0x78 => {dotAll = #dotAll fl, multiLine = #multiLine fl,
                       caseInsensitive = #caseInsensitive fl,
                       ignoreWhitespace = on, literal = #literal fl}
            | _ => fail (curOff (), "unsupported inline flag")

          fun isInlineFlagLetter cp =
            cp = 0x69 orelse cp = 0x6D orelse cp = 0x73 orelse cp = 0x78

          fun parseInlineFlags (baseFlags : flags, startOff : int) : flags =
            let
              fun readPos (fl, count) =
                case peek () of
                  SOME cp =>
                    if isInlineFlagLetter cp then
                      (ignore (bump ()); readPos (setFlag (cp, true, fl), count + 1))
                    else (fl, count)
                | NONE => fail (startOff, "unterminated inline flag modifier")
              val (fl1, posCount) = readPos (baseFlags, 0)
            in
              case peek () of
                SOME 0x2D =>
                  let
                    val _ = bump () (* '-' *)
                    fun readNeg (fl, count) =
                      case peek () of
                        SOME cp =>
                          if isInlineFlagLetter cp then
                            (ignore (bump ()); readNeg (setFlag (cp, false, fl), count + 1))
                          else (fl, count)
                      | NONE => fail (startOff, "unterminated inline flag modifier")
                    val (fl2, negCount) = readNeg (fl1, 0)
                  in
                    if negCount = 0 then fail (curOff (), "expected flag after '-' in inline flags")
                    else fl2
                  end
              | _ =>
                  if posCount = 0 then fail (curOff (), "unsupported group modifier '(?'")
                  else fl1
            end

          fun parseRegExp (depth : int, initFlags : flags) : expr =
            let
              val curFlags = ref initFlags
              fun loop acc =
                let val b = parseBranch (depth, curFlags)
                in
                  case peek () of
                    SOME 0x7C => (ignore (bump ()); loop (b :: acc))
                  | _ =>
                      (case List.rev (b :: acc) of
                         [e] => e
                       | es => Alt es)
                end
            in
              loop []
            end

          and parseBranch (depth : int, curFlags : flags ref) : expr =
            let
              fun finish [] = Empty
                | finish [e] = e
                | finish es = Seq (List.rev es)
              fun loop acc =
                (skipX (!curFlags);
                 case peek () of
                   NONE => finish acc
                 | SOME 0x7C => finish acc
                 | SOME 0x29 => finish acc
                 | SOME _ =>
                     (case parsePiece (depth, curFlags) of
                        NONE => loop acc
                      | SOME e => loop (e :: acc)))
            in
              loop []
            end

          and parsePiece (depth : int, curFlags : flags ref) : expr option =
            case parseAtom (depth, curFlags) of
              AtomDirective =>
                (skipX (!curFlags);
                 case peek () of
                   SOME 0x3F => fail (curOff (), "quantifier '?' has nothing to repeat")
                 | SOME 0x2A => fail (curOff (), "quantifier '*' has nothing to repeat")
                 | SOME 0x2B => fail (curOff (), "quantifier '+' has nothing to repeat")
                 | SOME 0x7B => fail (curOff (), "quantifier '{' has nothing to repeat")
                 | _ => NONE)
            | AtomExpr atom =>
                (skipX (!curFlags);
                 case parseQuantifier () of
                   NONE => SOME atom
                 | SOME (minVal, maxOpt, mode) =>
                     SOME (Repeat {body = atom, min = minVal, max = maxOpt, mode = mode}))

          and parseAtom (depth : int, curFlags : flags ref) : atom_res =
            let val fl = !curFlags
            in
              case peek () of
                NONE => fail (curOff (), "unexpected end of regular expression")
              | SOME 0x2E =>
                  (ignore (bump ());
                   AtomExpr (Class (RegexClass.compile (if #dotAll fl then RegexClass.AnyChar else RegexClass.DotNoNewline))))
              | SOME 0x5E =>
                  (ignore (bump ());
                   if dialect = XPath3_1 orelse dialect = PcreLite then
                     AtomExpr (StartAnchor (#multiLine fl))
                   else AtomExpr (Char 0x5E))
              | SOME 0x24 =>
                  (ignore (bump ());
                   if dialect = XPath3_1 orelse dialect = PcreLite then
                     AtomExpr (EndAnchor (#multiLine fl))
                   else AtomExpr (Char 0x24))
              | SOME 0x5B =>
                  AtomExpr (Class (RegexClass.compile (parseCharClass (depth, #caseInsensitive fl))))
              | SOME 0x28 =>
                  let
                    val openOff = curOff ()
                    val _ = bump () (* '(' *)
                  in
                    case peek () of
                      SOME 0x3F =>
                        if isXsdLike dialect then
                          fail (curOff (), "non-capturing groups are not supported in this regex dialect")
                        else if dialect = XPath3_1 then
                          if peekAt 1 = SOME 0x3A then
                            let
                              val () = checkDepth (depth, openOff)
                              val _ = bump () (* '?' *)
                              val _ = bump () (* ':' *)
                              val inner = parseRegExp (depth + 1, fl)
                            in
                              case peek () of
                                SOME 0x29 => (ignore (bump ()); AtomExpr inner)
                              | _ => fail (openOff, "unterminated non-capturing group")
                            end
                          else fail (curOff (), "unsupported group modifier '(?'")
                        else
                          (* PcreLite '(?...' *)
                          let
                            val _ = bump () (* '?' *)
                          in
                            case peek () of
                              SOME 0x3A => (* (?:...) *)
                                let
                                  val () = checkDepth (depth, openOff)
                                  val _ = bump ()
                                  val inner = parseRegExp (depth + 1, fl)
                                in
                                  case peek () of
                                    SOME 0x29 => (ignore (bump ()); AtomExpr inner)
                                  | _ => fail (openOff, "unterminated non-capturing group")
                                end
                            | SOME 0x3E => (* (?>...) *)
                                let
                                  val () = checkDepth (depth, openOff)
                                  val _ = bump ()
                                  val () = usesBacktrackVm := true
                                  val inner = parseRegExp (depth + 1, fl)
                                in
                                  case peek () of
                                    SOME 0x29 => (ignore (bump ()); AtomExpr (Atomic inner))
                                  | _ => fail (openOff, "unterminated atomic group")
                                end
                            | SOME 0x3D => (* (?=...) *)
                                let
                                  val () = checkDepth (depth, openOff)
                                  val _ = bump ()
                                  val () = usesBacktrackVm := true
                                  val inner = parseRegExp (depth + 1, fl)
                                in
                                  case peek () of
                                    SOME 0x29 => (ignore (bump ()); AtomExpr (Lookahead (true, inner)))
                                  | _ => fail (openOff, "unterminated lookahead assertion")
                                end
                            | SOME 0x21 => (* (?!...) *)
                                let
                                  val () = checkDepth (depth, openOff)
                                  val _ = bump ()
                                  val () = usesBacktrackVm := true
                                  val inner = parseRegExp (depth + 1, fl)
                                in
                                  case peek () of
                                    SOME 0x29 => (ignore (bump ()); AtomExpr (Lookahead (false, inner)))
                                  | _ => fail (openOff, "unterminated negative lookahead assertion")
                                end
                            | SOME 0x3C => (* (?<=...), (?<!...), (?<name>...) *)
                                let
                                  val () = checkDepth (depth, openOff)
                                  val _ = bump () (* '<' *)
                                in
                                  case peek () of
                                    SOME 0x3D =>
                                      let
                                        val _ = bump ()
                                        val () = usesBacktrackVm := true
                                        val inner = parseRegExp (depth + 1, fl)
                                        val () =
                                          case peek () of
                                            SOME 0x29 => ignore (bump ())
                                          | _ => fail (openOff, "unterminated lookbehind assertion")
                                      in
                                        case fixedWidth inner of
                                          SOME w => AtomExpr (Lookbehind (true, w, inner))
                                        | NONE => fail (openOff, "lookbehind assertion is not fixed width")
                                      end
                                  | SOME 0x21 =>
                                      let
                                        val _ = bump ()
                                        val () = usesBacktrackVm := true
                                        val inner = parseRegExp (depth + 1, fl)
                                        val () =
                                          case peek () of
                                            SOME 0x29 => ignore (bump ())
                                          | _ => fail (openOff, "unterminated negative lookbehind assertion")
                                      in
                                        case fixedWidth inner of
                                          SOME w => AtomExpr (Lookbehind (false, w, inner))
                                        | NONE => fail (openOff, "lookbehind assertion is not fixed width")
                                      end
                                  | _ =>
                                      let
                                        val name = parseGroupName openOff
                                        val g = !nextGroup + 1
                                        val () = nextGroup := g
                                        val () = addGroupName (openOff, name, g)
                                        val inner = parseRegExp (depth + 1, fl)
                                      in
                                        case peek () of
                                          SOME 0x29 =>
                                            (ignore (bump ());
                                             closedGroups := g :: !closedGroups;
                                             AtomExpr (Capture (g, inner)))
                                        | _ => fail (openOff, "unterminated named capturing group")
                                      end
                                end
                            | SOME 0x50 => (* (?P<name>...) *)
                                let
                                  val () = checkDepth (depth, openOff)
                                  val _ = bump () (* 'P' *)
                                  val () =
                                    case peek () of
                                      SOME 0x3C => ignore (bump ())
                                    | _ => fail (openOff, "expected '<' after '(?P'")
                                  val name = parseGroupName openOff
                                  val g = !nextGroup + 1
                                  val () = nextGroup := g
                                  val () = addGroupName (openOff, name, g)
                                  val inner = parseRegExp (depth + 1, fl)
                                in
                                  case peek () of
                                    SOME 0x29 =>
                                      (ignore (bump ());
                                       closedGroups := g :: !closedGroups;
                                       AtomExpr (Capture (g, inner)))
                                  | _ => fail (openOff, "unterminated named capturing group")
                                end
                            | SOME 0x23 => (* (?#comment) *)
                                let
                                  fun skipComment () =
                                    case peek () of
                                      NONE => fail (openOff, "unterminated inline comment '(?#'")
                                    | SOME 0x29 => ignore (bump ())
                                    | SOME _ => (ignore (bump ()); skipComment ())
                                in
                                  ignore (bump ());
                                  skipComment ();
                                  AtomDirective
                                end
                            | _ => (* (?flags:...) or (?flags) *)
                                let
                                  val newFl = parseInlineFlags (fl, openOff)
                                in
                                  case peek () of
                                    SOME 0x3A =>
                                      let
                                        val () = checkDepth (depth, openOff)
                                        val _ = bump () (* ':' *)
                                        val inner = parseRegExp (depth + 1, newFl)
                                      in
                                        case peek () of
                                          SOME 0x29 => (ignore (bump ()); AtomExpr inner)
                                        | _ => fail (openOff, "unterminated inline flag group")
                                      end
                                  | SOME 0x29 =>
                                      (ignore (bump ());
                                       curFlags := newFl;
                                       AtomDirective)
                                  | _ => fail (curOff (), "expected ':' or ')' after inline flags")
                                end
                          end
                    | _ =>
                        let
                          val () = checkDepth (depth, openOff)
                          val g = !nextGroup + 1
                          val () = nextGroup := g
                          val inner = parseRegExp (depth + 1, fl)
                        in
                          case peek () of
                            SOME 0x29 =>
                              (ignore (bump ());
                               closedGroups := g :: !closedGroups;
                               if isXsdLike dialect then AtomExpr inner
                               else AtomExpr (Capture (g, inner)))
                          | _ => fail (openOff, "unterminated capturing group")
                        end
                  end
              | SOME 0x5C =>
                  let
                    val escOff = curOff ()
                    val _ = bump () (* '\' *)
                  in
                    case peek () of
                      NONE => fail (escOff, "trailing backslash in regular expression")
                    | SOME cp =>
                        (ignore (bump ());
                         if isDigit cp then AtomExpr (parseBackref (#caseInsensitive fl, escOff, cp - 0x30))
                         else if dialect = PcreLite andalso cp = 0x41 then AtomExpr InputStart
                         else if dialect = PcreLite andalso cp = 0x7A then AtomExpr InputEnd
                         else if dialect = PcreLite andalso cp = 0x5A then AtomExpr InputEndOptNL
                         else if dialect = PcreLite andalso cp = 0x62 then AtomExpr (WordBoundary true)
                         else if dialect = PcreLite andalso cp = 0x42 then AtomExpr (WordBoundary false)
                         else
                           case parseSingleCharEsc false (escOff, cp) of
                             SOME c => AtomExpr (charExpr (#caseInsensitive fl, c))
                           | NONE =>
                               (case parseMultiCharEsc (#caseInsensitive fl, escOff, cp) of
                                  SOME p => AtomExpr (Class (RegexClass.compile p))
                                | NONE => fail (escOff, "unknown escape sequence")))
                  end
              | SOME 0x3F => fail (curOff (), "quantifier '?' has nothing to repeat")
              | SOME 0x2A => fail (curOff (), "quantifier '*' has nothing to repeat")
              | SOME 0x2B => fail (curOff (), "quantifier '+' has nothing to repeat")
              | SOME 0x7B => fail (curOff (), "quantifier '{' has nothing to repeat")
              | SOME 0x7D => fail (curOff (), "unescaped '}' in regular expression")
              | SOME 0x5D => fail (curOff (), "unescaped ']' in regular expression")
              | SOME cp => (ignore (bump ()); AtomExpr (charExpr (#caseInsensitive fl, cp)))
            end

          val root = parseRegExp (0, flags)
          val () =
            if not (atEnd ()) then fail (curOff (), "unmatched ')' in regular expression")
            else ()
        in
          {expr = root,
           numGroups = if isXsdLike dialect then 0 else !nextGroup,
           groupNames = List.rev (!groupNamesRev),
           usesBacktrackVm = !usesBacktrackVm}
        end
    end
end
