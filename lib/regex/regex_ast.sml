(* Pattern AST and parser for XML Schema 1.1 Appendix G and XPath 3.1
   section 7.6.1 regular expressions. *)
structure RegexAst =
struct
  datatype dialect = Xsd1_1 | XPath3_1 | IRegexp | IRegexpSearch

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

  datatype expr =
      Empty
    | Char of int
    | CharCI of int
    | Class of RegexClass.t
    | StartAnchor
    | EndAnchor
    | Backref of int
    | Capture of int * expr
    | Seq of expr list
    | Alt of expr list
    | Repeat of {body : expr, min : int, max : int option, greedy : bool}

  datatype class_atom =
      CSingle of int
    | CPred of RegexClass.pred

  fun isXmlSpace cp =
    cp = 0x09 orelse cp = 0x0A orelse cp = 0x0D orelse cp = 0x20

  fun isDigit cp = cp >= 0x30 andalso cp <= 0x39

  fun isBlockNameChar cp =
    (cp >= 0x30 andalso cp <= 0x39)
    orelse (cp >= 0x41 andalso cp <= 0x5A)
    orelse (cp >= 0x61 andalso cp <= 0x7A)
    orelse cp = 0x2D

  fun errCodeOf Xsd1_1 = "XSD-REGEX"
    | errCodeOf XPath3_1 = "FORX0002"
    | errCodeOf IRegexp = "IREGEXP"
    | errCodeOf IRegexpSearch = "IREGEXP"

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

  fun parse {dialect : dialect, flags : flags} (pat : string)
      : {expr : expr, numGroups : int, hasBackref : bool} =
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
      val ci = #caseInsensitive flags
    in
      if dialect = XPath3_1 andalso #literal flags then
        let
          val n = Vector.length rawToks
          fun build (i, acc) =
            if i >= n then List.rev acc
            else build (i + 1, charExpr (ci, #1 (Vector.sub (rawToks, i))) :: acc)
          val e =
            case build (0, []) of
              [] => Empty
            | [x] => x
            | xs => Seq xs
        in
          {expr = e, numGroups = 0, hasBackref = false}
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
          val hasBackref = ref false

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

          fun parseSingleCharEsc (escOff, cp) : int option =
            case cp of
              0x6E => SOME 0x0A (* \n *)
            | 0x72 => SOME 0x0D (* \r *)
            | 0x74 => SOME 0x09 (* \t *)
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
                if dialect = XPath3_1 then SOME 0x24
                else fail (escOff, "escape \\$ is not allowed in XSD 1.1")
            | _ => NONE

          fun parsePropEscape (escOff, negated) : RegexClass.pred =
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
             in
               if negated then RegexClass.Neg basePred else basePred
             end)

          fun parseMultiCharEsc (escOff, cp) : RegexClass.pred option =
            if isIRegexp dialect then
              case cp of
                0x70 => SOME (parsePropEscape (escOff, false))     (* \p{...} *)
              | 0x50 => SOME (parsePropEscape (escOff, true))      (* \P{...} *)
              | _ => NONE
            else
              case cp of
                0x73 => SOME RegexClass.spacePred                  (* \s *)
              | 0x53 => SOME (RegexClass.Neg RegexClass.spacePred) (* \S *)
              | 0x69 => SOME RegexClass.NameStart                  (* \i *)
              | 0x49 => SOME (RegexClass.Neg RegexClass.NameStart) (* \I *)
              | 0x63 => SOME RegexClass.NameChar                   (* \c *)
              | 0x43 => SOME (RegexClass.Neg RegexClass.NameChar)  (* \C *)
              | 0x64 => SOME RegexClass.digitPred                  (* \d *)
              | 0x44 => SOME (RegexClass.Neg RegexClass.digitPred) (* \D *)
              | 0x77 => SOME RegexClass.WordChar                   (* \w *)
              | 0x57 => SOME (RegexClass.Neg RegexClass.WordChar)  (* \W *)
              | 0x70 => SOME (parsePropEscape (escOff, false))     (* \p{...} *)
              | 0x50 => SOME (parsePropEscape (escOff, true))      (* \P{...} *)
              | _ => NONE

          (* Parse a character class expression: '[' charGroup ']' *)
          fun parseCharClass () : RegexClass.pred =
            let
              val startOff = curOff ()
              val _ = bump () (* '[' *)
              val negated =
                case peek () of
                  SOME 0x5E => (ignore (bump ()); true)
                | _ => false

              fun parseRangeEnd () : int =
                case peek () of
                  NONE => fail (startOff, "unterminated character class")
                | SOME 0x5D => fail (curOff (), "missing range endpoint before ']'")
                | SOME 0x5B => fail (curOff (), "unescaped '[' in character range")
                | SOME 0x2D => fail (curOff (), "unescaped '-' cannot be end of character range")
                | SOME 0x5C =>
                    let
                      val escOff = curOff ()
                      val _ = bump ()
                    in
                      case peek () of
                        NONE => fail (escOff, "trailing backslash in character class")
                      | SOME cp =>
                          (ignore (bump ());
                           case parseSingleCharEsc (escOff, cp) of
                             SOME c => c
                           | NONE => fail (escOff, "invalid escape as range endpoint"))
                    end
                | SOME cp => (ignore (bump ()); cp)

              fun parseClassAtom (isFirst : bool) : class_atom =
                case peek () of
                  NONE => fail (startOff, "unterminated character class")
                | SOME 0x5B => fail (curOff (), "unescaped '[' inside character class")
                | SOME 0x5C =>
                    let
                      val escOff = curOff ()
                      val _ = bump ()
                    in
                      case peek () of
                        NONE => fail (escOff, "trailing backslash in character class")
                      | SOME cp =>
                          (ignore (bump ());
                           case parseSingleCharEsc (escOff, cp) of
                             SOME c => CSingle c
                           | NONE =>
                               (case parseMultiCharEsc (escOff, cp) of
                                  SOME p => CPred p
                                | NONE => fail (escOff, "invalid escape in character class")))
                    end
                | SOME 0x2D =>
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
                    if isFirst then fail (startOff, "empty character class")
                    else (rangesAcc, predsAcc)
                | SOME 0x2D =>
                    if peekAt 1 = SOME 0x5B then
                      if isIRegexp dialect then
                        fail (curOff (), "character class subtraction is not supported in I-Regexp")
                      else if isFirst then fail (curOff (), "nothing before character class subtraction")
                      else (rangesAcc, predsAcc)
                    else
                      let
                        val atom = parseClassAtom isFirst
                      in
                        consumeAtom (atom, rangesAcc, predsAcc)
                      end
                | SOME _ =>
                    let
                      val atom = parseClassAtom isFirst
                    in
                      consumeAtom (atom, rangesAcc, predsAcc)
                    end

              and consumeAtom (CSingle c1, rangesAcc, predsAcc) =
                    (case (peek (), peekAt 1) of
                       (SOME 0x2D, SOME nextCp) =>
                         if nextCp <> 0x5D andalso nextCp <> 0x5B then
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
                         if nextCp <> 0x5D andalso nextCp <> 0x5B then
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
                if isIRegexp dialect then basePred
                else
                  case (peek (), peekAt 1) of
                    (SOME 0x2D, SOME 0x5B) =>
                      let
                        val _ = bump () (* '-' *)
                        val subPred = parseCharClass ()
                      in
                        RegexClass.Diff (basePred, subPred)
                      end
                  | _ => basePred
            in
              case peek () of
                SOME 0x5D => (ignore (bump ()); finalPred)
              | _ => fail (curOff (), "expected ']' closing character class")
            end

          fun parseBackref (escOff : int, firstDigit : int) : expr =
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
                  (hasBackref := true; Backref g)
              end

          fun parseNonNegInt (startOff : int) : int =
            let
              val maxBound = 1000000
              fun go (readAny, acc) =
                case peek () of
                  SOME cp =>
                    if isDigit cp then
                      let
                        val d = cp - 0x30
                        val _ = bump ()
                      in
                        if acc > maxBound then fail (startOff, "quantifier bound too large")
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

          fun parseQuantifier () : (int * int option * bool) option =
            let
              fun readReluctant () =
                case peek () of
                  SOME 0x3F =>
                    if isXsdLike dialect then
                      fail (curOff (), "reluctant quantifiers are not supported in this regex dialect")
                    else (ignore (bump ()); false)
                | _ => true
              fun checkNoExtraQuant () =
                case peek () of
                  SOME 0x3F => fail (curOff (), "unexpected quantifier '?'")
                | SOME 0x2A => fail (curOff (), "unexpected quantifier '*'")
                | SOME 0x2B => fail (curOff (), "unexpected quantifier '+'")
                | SOME 0x7B => fail (curOff (), "unexpected quantifier '{'")
                | _ => ()
            in
              case peek () of
                SOME 0x3F => (ignore (bump ()); let val g = readReluctant () in checkNoExtraQuant (); SOME (0, SOME 1, g) end)
              | SOME 0x2A => (ignore (bump ()); let val g = readReluctant () in checkNoExtraQuant (); SOME (0, NONE, g) end)
              | SOME 0x2B => (ignore (bump ()); let val g = readReluctant () in checkNoExtraQuant (); SOME (1, NONE, g) end)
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
                               let
                                 val maxVal = parseNonNegInt qOff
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
                    val g = readReluctant ()
                    val () = checkNoExtraQuant ()
                  in
                    SOME (minVal, maxOpt, g)
                  end
              | _ => NONE
            end

          fun parseRegExp () : expr =
            let
              val first = parseBranch ()
              fun loop acc =
                case peek () of
                  SOME 0x7C => (ignore (bump ()); loop (parseBranch () :: acc))
                | _ =>
                    (case List.rev acc of
                       [e] => e
                     | es => Alt es)
            in
              loop [first]
            end

          and parseBranch () : expr =
            let
              fun loop acc =
                case peek () of
                  NONE => finish acc
                | SOME 0x7C => finish acc
                | SOME 0x29 => finish acc
                | SOME _ => loop (parsePiece () :: acc)
              and finish [] = Empty
                | finish [e] = e
                | finish es = Seq (List.rev es)
            in
              loop []
            end

          and parsePiece () : expr =
            let
              val atom = parseAtom ()
            in
              case parseQuantifier () of
                NONE => atom
              | SOME (minVal, maxOpt, greedy) =>
                  Repeat {body = atom, min = minVal, max = maxOpt, greedy = greedy}
            end

          and parseAtom () : expr =
            case peek () of
              NONE => fail (curOff (), "unexpected end of regular expression")
            | SOME 0x2E =>
                (ignore (bump ());
                 Class (RegexClass.compile (if #dotAll flags then RegexClass.AnyChar else RegexClass.DotNoNewline)))
            | SOME 0x5E =>
                (ignore (bump ());
                 if dialect = XPath3_1 then StartAnchor else Char 0x5E)
            | SOME 0x24 =>
                (ignore (bump ());
                 if dialect = XPath3_1 then EndAnchor else Char 0x24)
            | SOME 0x5B =>
                Class (RegexClass.compile (parseCharClass ()))
            | SOME 0x28 =>
                let
                  val openOff = curOff ()
                  val _ = bump () (* '(' *)
                  val nonCap =
                    case peek () of
                      SOME 0x3F =>
                        if isXsdLike dialect then
                          fail (curOff (), "non-capturing groups are not supported in this regex dialect")
                        else if peekAt 1 = SOME 0x3A then
                          (ignore (bump ()); ignore (bump ()); true)
                        else
                          fail (curOff (), "unsupported group modifier '(?'")
                    | _ => false
                in
                  if nonCap then
                    let
                      val inner = parseRegExp ()
                    in
                      case peek () of
                        SOME 0x29 => (ignore (bump ()); inner)
                      | _ => fail (openOff, "unterminated non-capturing group")
                    end
                  else
                    let
                      val g = !nextGroup + 1
                      val () = nextGroup := g
                      val inner = parseRegExp ()
                    in
                      case peek () of
                        SOME 0x29 =>
                          (ignore (bump ());
                           closedGroups := g :: !closedGroups;
                           if isXsdLike dialect then inner else Capture (g, inner))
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
                       if isDigit cp then parseBackref (escOff, cp - 0x30)
                       else
                         case parseSingleCharEsc (escOff, cp) of
                           SOME c => charExpr (ci, c)
                         | NONE =>
                             (case parseMultiCharEsc (escOff, cp) of
                                SOME p => Class (RegexClass.compile p)
                              | NONE => fail (escOff, "unknown escape sequence")))
                end
            | SOME 0x3F => fail (curOff (), "quantifier '?' has nothing to repeat")
            | SOME 0x2A => fail (curOff (), "quantifier '*' has nothing to repeat")
            | SOME 0x2B => fail (curOff (), "quantifier '+' has nothing to repeat")
            | SOME 0x7B => fail (curOff (), "quantifier '{' has nothing to repeat")
            | SOME 0x7D => fail (curOff (), "unescaped '}' in regular expression")
            | SOME 0x5D => fail (curOff (), "unescaped ']' in regular expression")
            | SOME cp => (ignore (bump ()); charExpr (ci, cp))

          val root = parseRegExp ()
          val () =
            if not (atEnd ()) then fail (curOff (), "unmatched ')' in regular expression")
            else ()
        in
          {expr = root,
           numGroups = if isXsdLike dialect then 0 else !nextGroup,
           hasBackref = !hasBackref}
        end
    end
end
