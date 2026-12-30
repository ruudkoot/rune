(* W3C Turtle 1.1/1.2 and TriG 1.1/1.2 parser and compact Pretty serializer
   (docs/plans/lib/rdf.md, M5).

   Implements: RDF_TURTLE *)
structure RdfTurtle :> RDF_TURTLE =
struct
  structure T = RdfTerm
  structure G = RdfGraph

  type parse_options = {
    baseIri : string option,
    profile : T.profile,
    generalized : bool,
    limits : RdfLimits.limits
  }

  type write_options = {
    baseIri : string option,
    prefixes : (string * string) list,
    width : int
  }

  val defaultParseOptions : parse_options = {
    baseIri = NONE,
    profile = T.Rdf1_2,
    generalized = false,
    limits = RdfLimits.defaults
  }

  val rdf11ParseOptions : parse_options = {
    baseIri = NONE,
    profile = T.Rdf1_1,
    generalized = false,
    limits = RdfLimits.defaults
  }

  val defaultWriteOptions : write_options = {
    baseIri = NONE,
    prefixes = RdfVocab.standardPrefixes,
    width = 80
  }

  structure StrMap = StringMap
  structure StrSet = StringSet

  (* ---- Mutable Scanner State ---- *)
  type state = {
    src : string,
    len : int,
    pos : int ref,
    line : int ref,
    col : int ref,
    base : string option ref,
    prefixes : string StrMap.map ref,
    bnodeCtr : int ref,
    usedBlanks : StrSet.set ref,
    genBlanks : StrSet.set ref,
    userBlankMap : string StrMap.map ref,
    quadCount : int ref,
    quadsRev : T.quad list ref,
    profile : T.profile ref,
    allowTriG : bool,
    generalized : bool,
    limits : RdfLimits.limits
  }

  fun curPos (st : state) : RdfError.pos =
    {byteOffset = IntInf.fromInt (!(#pos st)), bitOffset = 0, line = !(#line st), column = !(#col st)}
  fun fail (st : state, kind, code, msg) = RdfError.failAt (kind, code, SOME (curPos st), msg)

  fun eof (st : state) = !(#pos st) >= #len st
  fun peek (st : state) = String.sub (#src st, !(#pos st))
  fun peekAt (st : state, d) =
    let val i = !(#pos st) + d
    in if i < #len st then SOME (String.sub (#src st, i)) else NONE end

  fun startsWith (st : state, lit : string) : bool =
    let val n = String.size lit val p = !(#pos st)
    in p + n <= #len st andalso String.substring (#src st, p, n) = lit end

  fun advance (st : state) : char =
    let
      val i = !(#pos st)
      val c = String.sub (#src st, i)
    in
      #pos st := i + 1;
      if c = #"\n" then (#line st := !(#line st) + 1; #col st := 1)
      else #col st := !(#col st) + 1;
      c
    end

  fun advanceN (st : state, k : int) : unit =
    if k <= 0 then () else (ignore (advance st); advanceN (st, k - 1))

  fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun skipWsAndComments (st : state) : unit =
    if eof st then ()
    else
      let val c = peek st
      in
        if isWs c then (ignore (advance st); skipWsAndComments st)
        else if c = #"#" then
          let fun skipLine () = if eof st then () else if advance st = #"\n" then () else skipLine ()
          in skipLine (); skipWsAndComments st end
        else ()
      end

  fun allocFreshBlankId (st : state, pfx : string) : string =
    let
      val maxB = #maxBlankNodes (#limits st)
      fun next () =
        let val k = !(#bnodeCtr st)
            val () = #bnodeCtr st := k + 1
            val cand = pfx ^ Int.toString k
        in
          if StrSet.member (!(#usedBlanks st), cand) then next ()
          else cand
        end
    in
      if StrSet.size (!(#usedBlanks st)) >= maxB then
        fail (st, RdfError.LimitExceeded, "RDF-TTL-BN", "blank node limit exceeded")
      else
        let val id = next ()
        in #usedBlanks st := StrSet.add (!(#usedBlanks st), id); id end
    end

  fun freshBlank (st : state) : T.term =
    let val id = allocFreshBlankId (st, "b")
    in
      #genBlanks st := StrSet.add (!(#genBlanks st), id);
      T.Blank id
    end

  fun internExplicitBlank (st : state, raw : string) : string =
    case StrMap.find (!(#userBlankMap st), raw) of
      SOME mapped => mapped
    | NONE =>
        if StrSet.member (!(#genBlanks st), raw) then
          let val fresh = allocFreshBlankId (st, "u")
          in #userBlankMap st := StrMap.insert (!(#userBlankMap st), raw, fresh); fresh end
        else if StrSet.size (!(#usedBlanks st)) >= #maxBlankNodes (#limits st) then
          fail (st, RdfError.LimitExceeded, "RDF-TTL-BN", "blank node limit exceeded")
        else
          (#usedBlanks st := StrSet.add (!(#usedBlanks st), raw);
           #userBlankMap st := StrMap.insert (!(#userBlankMap st), raw, raw);
           raw)

  fun emitQuad (st : state, q : T.quad) : unit =
    let
      val c = !(#quadCount st) + 1
    in
      #quadCount st := c;
      if c > #maxTriples (#limits st) then
        fail (st, RdfError.LimitExceeded, "RDF-TTL-MAXT", "triple/quad limit exceeded")
      else if not (T.isWellFormedQuad {profile = !(#profile st), generalized = #generalized st} q) then
        fail (st, RdfError.SyntaxError, "RDF-TTL-WF", "ill-formed RDF triple/quad")
      else #quadsRev st := q :: !(#quadsRev st)
    end

  val hexVal = Ascii.hexVal

  fun readHexU (st : state, count : int) : int =
    let
      fun lp (0, acc) = acc
        | lp (k, acc) =
            if eof st then fail (st, RdfError.SyntaxError, "RDF-TTL-ESC", "incomplete unicode escape")
            else
              case hexVal (advance st) of
                NONE => fail (st, RdfError.SyntaxError, "RDF-TTL-ESC", "invalid hex digit in escape")
              | SOME d => lp (k - 1, acc * 16 + d)
      val cp = lp (count, 0)
    in
      if cp > 0x10FFFF orelse (cp >= 0xD800 andalso cp <= 0xDFFF) then
        fail (st, RdfError.SyntaxError, "RDF-TTL-SURR", "invalid Unicode scalar in escape")
      else cp
    end

  fun resolveAgainstBase (st : state, raw : string) : string =
    if T.isValidIri raw then raw
    else
      case !(#base st) of
        SOME b =>
          (T.resolveIri {base = b, refIri = raw}
           handle RdfError.Error e => fail (st, #kind e, #code e, #message e))
      | NONE =>
          fail (st, RdfError.IriError, "RDF-TTL-RELIRI", "relative IRI <" ^ raw ^ "> without @base")

  fun parseIriRef (st : state) : string =
    let
      val () = if eof st orelse advance st <> #"<" then fail (st, RdfError.SyntaxError, "RDF-TTL-IRI", "expected '<'") else ()
      val maxIri = #maxIriBytes (#limits st)
      fun lp (acc, n) =
        if n > maxIri then fail (st, RdfError.LimitExceeded, "RDF-TTL-IRILEN", "IRI exceeds maxIriBytes")
        else if eof st then fail (st, RdfError.SyntaxError, "RDF-TTL-IRI", "unterminated IRIREF")
        else
          let val c = advance st val b = Char.ord c
          in
            if c = #">" then String.concat (List.rev acc)
            else if c = #"\\" then
              if eof st then fail (st, RdfError.SyntaxError, "RDF-TTL-IRI", "unterminated escape in IRIREF")
              else
                let
                  val ec = advance st
                  val cp =
                    if ec = #"u" then readHexU (st, 4)
                    else if ec = #"U" then readHexU (st, 8)
                    else fail (st, RdfError.SyntaxError, "RDF-TTL-IRI", "invalid escape in IRIREF")
                  val enc = Utf8.encode cp
                in
                  if cp <= 0x20 orelse (cp >= 0x7F andalso cp <= 0x9F)
                     orelse cp = 0x3C orelse cp = 0x3E orelse cp = 0x22
                     orelse cp = 0x7B orelse cp = 0x7D orelse cp = 0x7C orelse cp = 0x5E
                     orelse cp = 0x60 orelse cp = 0x5C then
                    fail (st, RdfError.IriError, "RDF-TTL-IRICHAR", "disallowed character in IRIREF")
                  else lp (enc :: acc, n + String.size enc)
                end
            else if b <= 0x20 orelse b = 0x7F orelse c = #"<" orelse c = #"\"" orelse c = #"{" orelse c = #"}"
                    orelse c = #"|" orelse c = #"^" orelse c = #"`" then
              fail (st, RdfError.IriError, "RDF-TTL-IRICHAR", "disallowed character in IRIREF")
            else lp (String.str c :: acc, n + 1)
          end
      val raw = lp ([], 0)
    in resolveAgainstBase (st, raw) end

  fun isPnCharsBase cp =
    (cp >= 0x41 andalso cp <= 0x5A) orelse (cp >= 0x61 andalso cp <= 0x7A)
    orelse (cp >= 0xC0 andalso cp <= 0xD6) orelse (cp >= 0xD8 andalso cp <= 0xF6)
    orelse (cp >= 0xF8 andalso cp <= 0x2FF) orelse (cp >= 0x370 andalso cp <= 0x37D)
    orelse (cp >= 0x37F andalso cp <= 0x1FFF) orelse (cp >= 0x200C andalso cp <= 0x200D)
    orelse (cp >= 0x2070 andalso cp <= 0x218F) orelse (cp >= 0x2C00 andalso cp <= 0x2FEF)
    orelse (cp >= 0x3001 andalso cp <= 0xD7FF) orelse (cp >= 0xF900 andalso cp <= 0xFDCF)
    orelse (cp >= 0xFDF0 andalso cp <= 0xFFFD) orelse (cp >= 0x10000 andalso cp <= 0xEFFFF)

  fun isPnCharsU cp = isPnCharsBase cp orelse cp = 0x5F
  fun isPnChars cp =
    isPnCharsU cp orelse cp = 0x2D orelse (cp >= 0x30 andalso cp <= 0x39)
    orelse cp = 0xB7 orelse (cp >= 0x0300 andalso cp <= 0x036F) orelse (cp >= 0x203F andalso cp <= 0x2040)

  fun isPnLocalEsc c =
    c = #"_" orelse c = #"~" orelse c = #"." orelse c = #"-" orelse c = #"!"
    orelse c = #"$" orelse c = #"&" orelse c = #"'" orelse c = #"(" orelse c = #")"
    orelse c = #"*" orelse c = #"+" orelse c = #"," orelse c = #";" orelse c = #"="
    orelse c = #"/" orelse c = #"?" orelse c = #"#" orelse c = #"@" orelse c = #"%"

  fun decodePeekUtf8 (st : state) : (int * int) option =
    if eof st then NONE
    else Utf8.decode (#src st, !(#pos st))

  fun parsePnPrefix (st : state) : string =
    let
      fun lp (isFirst, acc) =
        case decodePeekUtf8 st of
          NONE => String.concat (List.rev acc)
        | SOME (cp, sz) =>
            if (isFirst andalso isPnCharsBase cp) orelse (not isFirst andalso (isPnChars cp orelse cp = 0x2E)) then
              let val chunk = String.substring (#src st, !(#pos st), sz)
              in advanceN (st, sz); lp (false, chunk :: acc) end
            else String.concat (List.rev acc)
      val raw = lp (true, [])
    in
      if String.size raw > 0 andalso String.sub (raw, String.size raw - 1) = #"." then
        fail (st, RdfError.SyntaxError, "RDF-TTL-PFX", "prefix name cannot end with '.'")
      else raw
    end

  fun parsePnLocal (st : state) : string =
    let
      fun lp (isFirst, acc) =
        if eof st then String.concat (List.rev acc)
        else
          let val c = peek st
          in
            if c = #"\\" then
              (case peekAt (st, 1) of
                 SOME ec =>
                   if isPnLocalEsc ec then (advanceN (st, 2); lp (false, String.str ec :: acc))
                   else fail (st, RdfError.SyntaxError, "RDF-TTL-PNESC", "invalid PN_LOCAL escape")
               | NONE => fail (st, RdfError.SyntaxError, "RDF-TTL-PNESC", "dangling backslash in prefixed name"))
            else if c = #"%" then
              (case (peekAt (st, 1), peekAt (st, 2)) of
                 (SOME h1, SOME h2) =>
                   if Option.isSome (hexVal h1) andalso Option.isSome (hexVal h2) then
                     let val chunk = String.substring (#src st, !(#pos st), 3)
                     in advanceN (st, 3); lp (false, chunk :: acc) end
                   else fail (st, RdfError.SyntaxError, "RDF-TTL-PCT", "invalid percent-escape in prefixed name")
               | _ => fail (st, RdfError.SyntaxError, "RDF-TTL-PCT", "incomplete percent-escape in prefixed name"))
            else if c = #":" then (ignore (advance st); lp (false, ":" :: acc))
            else if c = #"." andalso not isFirst then
              (* Peek ahead: only consume '.' if another valid PN_LOCAL char follows! *)
              let
                val savedPos = !(#pos st) val savedLine = !(#line st) val savedCol = !(#col st)
                val _ = advance st
                val cont =
                  if eof st then false
                  else
                    let val nc = peek st
                    in
                      nc = #"\\" orelse nc = #"%" orelse nc = #":" orelse nc = #"."
                      orelse (case decodePeekUtf8 st of SOME (cp, _) => isPnChars cp | NONE => false)
                    end
              in
                if cont then lp (false, "." :: acc)
                else (#pos st := savedPos; #line st := savedLine; #col st := savedCol; String.concat (List.rev acc))
              end
            else
              case decodePeekUtf8 st of
                NONE => String.concat (List.rev acc)
              | SOME (cp, sz) =>
                  let val ok = if isFirst then isPnCharsU cp orelse (cp >= 0x30 andalso cp <= 0x39) else isPnChars cp
                  in
                    if ok then
                      let val chunk = String.substring (#src st, !(#pos st), sz)
                      in advanceN (st, sz); lp (false, chunk :: acc) end
                    else String.concat (List.rev acc)
                  end
          end
      val res = lp (true, [])
    in
      if String.size res > 0 andalso String.sub (res, String.size res - 1) = #"." then
        fail (st, RdfError.SyntaxError, "RDF-TTL-PN", "prefixed name local part cannot end with '.'")
      else res
    end

  fun parseBlankLabel (st : state) : string =
    let
      val () = if startsWith (st, "_:") then advanceN (st, 2) else fail (st, RdfError.SyntaxError, "RDF-TTL-BN", "expected '_:'")
      fun lp (isFirst, acc) =
        if eof st then String.concat (List.rev acc)
        else if peek st = #"." andalso not isFirst then
          let
            val savedPos = !(#pos st) val savedLine = !(#line st) val savedCol = !(#col st)
            val _ = advance st
            val cont =
              case decodePeekUtf8 st of
                SOME (cp, _) => isPnChars cp orelse cp = 0x2E
              | NONE => false
          in
            if cont then lp (false, "." :: acc)
            else (#pos st := savedPos; #line st := savedLine; #col st := savedCol; String.concat (List.rev acc))
          end
        else
          case decodePeekUtf8 st of
            NONE => String.concat (List.rev acc)
          | SOME (cp, sz) =>
              let val ok = if isFirst then isPnCharsU cp orelse (cp >= 0x30 andalso cp <= 0x39) else isPnChars cp
              in
                if ok then
                  let val chunk = String.substring (#src st, !(#pos st), sz)
                  in advanceN (st, sz); lp (false, chunk :: acc) end
                else String.concat (List.rev acc)
              end
      val lbl = lp (true, [])
    in
      if lbl = "" then fail (st, RdfError.SyntaxError, "RDF-TTL-BN", "empty blank node label")
      else if String.size lbl > #maxIriBytes (#limits st) then fail (st, RdfError.LimitExceeded, "RDF-TTL-BNLEN", "blank node label exceeds maxIriBytes")
      else if String.sub (lbl, String.size lbl - 1) = #"." then fail (st, RdfError.SyntaxError, "RDF-TTL-BN", "blank node label cannot end with '.'")
      else internExplicitBlank (st, lbl)
    end

  fun parseString (st : state) : string =
    let
      val qChar = peek st
      val isLong =
        (qChar = #"\"" andalso startsWith (st, "\"\"\""))
        orelse (qChar = #"'" andalso startsWith (st, "'''"))
      val delim = if isLong then String.implode [qChar, qChar, qChar] else String.str qChar
      val () = advanceN (st, String.size delim)
      val maxLit = #maxLiteralBytes (#limits st)
      fun countQuotes k =
        if k >= 6 then 6
        else case peekAt (st, k) of SOME c => if c = qChar then countQuotes (k + 1) else k | NONE => k
      fun lp (acc, n) =
        if n > maxLit then fail (st, RdfError.LimitExceeded, "RDF-TTL-LITLEN", "literal exceeds maxLiteralBytes")
        else if eof st then fail (st, RdfError.SyntaxError, "RDF-TTL-STR", "unterminated string literal")
        else if isLong andalso startsWith (st, delim) then
          let val qc = countQuotes 0
          in
            if qc = 4 then (advanceN (st, 4); String.concat (List.rev (String.str qChar :: acc)))
            else if qc = 5 then (advanceN (st, 5); String.concat (List.rev (String.implode [qChar, qChar] :: acc)))
            else (advanceN (st, 3); String.concat (List.rev acc))
          end
        else if not isLong andalso peek st = qChar then (ignore (advance st); String.concat (List.rev acc))
        else
          let val c = peek st
          in
            if not isLong andalso (c = #"\n" orelse c = #"\r") then
              fail (st, RdfError.SyntaxError, "RDF-TTL-STR", "unescaped newline in short string")
            else if c = #"\\" then
              (ignore (advance st);
               if eof st then fail (st, RdfError.SyntaxError, "RDF-TTL-ESC", "unterminated escape")
               else
                 case advance st of
                   #"t" => lp ("\t" :: acc, n + 1)
                 | #"b" => lp ("\008" :: acc, n + 1)
                 | #"n" => lp ("\n" :: acc, n + 1)
                 | #"r" => lp ("\r" :: acc, n + 1)
                 | #"f" => lp ("\012" :: acc, n + 1)
                 | #"\"" => lp ("\"" :: acc, n + 1)
                 | #"'" => lp ("'" :: acc, n + 1)
                 | #"\\" => lp ("\\" :: acc, n + 1)
                 | #"u" =>
                     let val enc = Utf8.encode (readHexU (st, 4))
                     in lp (enc :: acc, n + String.size enc) end
                 | #"U" =>
                     let val enc = Utf8.encode (readHexU (st, 8))
                     in lp (enc :: acc, n + String.size enc) end
                 | _ => fail (st, RdfError.SyntaxError, "RDF-TTL-ESC", "invalid escape in string"))
            else if Char.ord c >= 0x80 then
              (case decodePeekUtf8 st of
                 NONE => fail (st, RdfError.SyntaxError, "RDF-TTL-UTF8", "invalid UTF-8 in string literal")
               | SOME (_, sz) =>
                   let val chunk = String.substring (#src st, !(#pos st), sz)
                   in advanceN (st, sz); lp (chunk :: acc, n + sz) end)
            else (ignore (advance st); lp (String.str c :: acc, n + 1))
          end
    in lp ([], 0) end

  fun parseIriOrPrefixed (st : state) : string =
    if not (eof st) andalso peek st = #"<" then parseIriRef st
    else
      let
        val pfx = parsePnPrefix st
        val () = if eof st orelse advance st <> #":" then fail (st, RdfError.SyntaxError, "RDF-TTL-COLON", "expected ':' in prefixed name") else ()
        val loc = parsePnLocal st
      in
        case StrMap.find (!(#prefixes st), pfx) of
          SOME ns =>
            let val full = ns ^ loc
            in
              if String.size full > #maxIriBytes (#limits st) then
                fail (st, RdfError.LimitExceeded, "RDF-TTL-IRILEN", "expanded prefixed IRI exceeds maxIriBytes")
              else if T.isValidIri full then full
              else fail (st, RdfError.IriError, "RDF-TTL-IRI", "invalid expanded prefixed IRI: " ^ full)
            end
        | NONE => fail (st, RdfError.SyntaxError, "RDF-TTL-UNDEF", "undeclared prefix '" ^ pfx ^ ":'")
      end

  fun parseNumeric (st : state) : T.term =
    let
      val start = !(#pos st)
      val _ = if not (eof st) andalso (peek st = #"+" orelse peek st = #"-") then ignore (advance st) else ()
      fun eatDigits () =
        let fun lp k = if not (eof st) andalso Ascii.isDigit (peek st) then (ignore (advance st); lp (k + 1)) else k
        in lp 0 end
      val d1 = eatDigits ()
      val hasDot =
        if not (eof st) andalso peek st = #"." then
          case peekAt (st, 1) of
            SOME nc => if Ascii.isDigit nc orelse (d1 > 0 andalso (nc = #"e" orelse nc = #"E")) then (ignore (advance st); true) else false
          | NONE => false
        else false
      val d2 = if hasDot then eatDigits () else 0
      val hasExp =
        if not (eof st) andalso (peek st = #"e" orelse peek st = #"E") then
          (ignore (advance st);
           if not (eof st) andalso (peek st = #"+" orelse peek st = #"-") then ignore (advance st) else ();
           let val de = eatDigits ()
           in if de = 0 then fail (st, RdfError.SyntaxError, "RDF-TTL-NUM", "missing exponent digits") else true end)
        else false
      val lex = String.substring (#src st, start, !(#pos st) - start)
    in
      if String.size lex > #maxLiteralBytes (#limits st) then
        fail (st, RdfError.LimitExceeded, "RDF-TTL-LITLEN", "numeric literal exceeds maxLiteralBytes")
      else if d1 = 0 andalso d2 = 0 then fail (st, RdfError.SyntaxError, "RDF-TTL-NUM", "invalid numeric literal")
      else if hasExp then T.Literal {lex = lex, datatypeIri = RdfVocab.xsdDouble, lang = NONE, dir = NONE}
      else if hasDot then T.Literal {lex = lex, datatypeIri = RdfVocab.xsdDecimal, lang = NONE, dir = NONE}
      else T.Literal {lex = lex, datatypeIri = RdfVocab.xsdInteger, lang = NONE, dir = NONE}
    end

  fun parseWordCaseInsensitive (st : state, word : string) : bool =
    let
      val n = String.size word
      val p = !(#pos st)
    in
      if p + n > #len st then false
      else if Ascii.toLower (String.substring (#src st, p, n)) = Ascii.toLower word then
        let
          val nextOk =
            if p + n >= #len st then true
            else
              let val c = String.sub (#src st, p + n)
              in isWs c orelse c = #"<" orelse c = #"#" orelse c = #"{" orelse c = #"\"" orelse c = #"'" end
        in
          if nextOk then (advanceN (st, n); true) else false
        end
      else false
    end

  fun checkKeyword (st : state, kw : string) : bool =
    let
      val n = String.size kw
      val p = !(#pos st)
    in
      if p + n > #len st then false
      else if String.substring (#src st, p, n) = kw then
        if p + n >= #len st then true
        else
          let val c = String.sub (#src st, p + n)
          in not (Ascii.isAlphaNum c orelse c = #"_" orelse c = #":" orelse c = #"-") end
      else false
    end

  fun parseLiteral (st : state) : T.term =
    let
      val lex = parseString st
    in
      if not (eof st) andalso peek st = #"@" then
        let
          val _ = advance st
          val start = !(#pos st)
          fun scan () =
            if not (eof st) andalso (Ascii.isAlphaNum (peek st) orelse peek st = #"-") then (ignore (advance st); scan ()) else ()
          val () = scan ()
          val rawTag = String.substring (#src st, start, !(#pos st) - start)
          fun findDD k =
            if k + 1 >= String.size rawTag then NONE
            else if String.sub (rawTag, k) = #"-" andalso String.sub (rawTag, k + 1) = #"-" then SOME k
            else findDD (k + 1)
        in
          case findDD 0 of
            NONE =>
              if Bcp47.isValid rawTag then
                T.Literal {lex = lex, datatypeIri = RdfVocab.rdfLangString, lang = SOME rawTag, dir = NONE}
              else fail (st, RdfError.LangTagError, "RDF-TTL-LANG", "invalid BCP 47 language tag: " ^ rawTag)
          | SOME dd =>
              if !(#profile st) = T.Rdf1_1 then
                fail (st, RdfError.SyntaxError, "RDF-TTL-12DIR", "directional language tags require RDF 1.2")
              else
                let val tg = String.substring (rawTag, 0, dd)
                    val ds = String.extract (rawTag, dd + 2, NONE)
                in
                  case (Bcp47.isValid tg, T.parseDirection ds) of
                    (true, SOME d) => T.Literal {lex = lex, datatypeIri = RdfVocab.rdfDirLangString, lang = SOME tg, dir = SOME d}
                  | _ => fail (st, RdfError.LangTagError, "RDF-TTL-LANGDIR", "invalid directional language tag: " ^ rawTag)
                end
        end
      else if startsWith (st, "^^") then
        let
          val () = advanceN (st, 2)
          val dt = parseIriOrPrefixed st
        in
          if dt = RdfVocab.rdfLangString orelse dt = RdfVocab.rdfDirLangString then
            fail (st, RdfError.DatatypeError, "RDF-TTL-DT", "cannot use explicit " ^ dt ^ " without language tag")
          else T.Literal {lex = lex, datatypeIri = dt, lang = NONE, dir = NONE}
        end
      else T.stringLit lex
    end

  fun parseObject (st : state, depth : int, curG : T.graph_name) : T.term =
    if depth > #maxNestingDepth (#limits st) then
      fail (st, RdfError.LimitExceeded, "RDF-TTL-DEPTH", "Turtle nesting depth exceeded")
    else
      let val () = skipWsAndComments st
      in
        if eof st then fail (st, RdfError.SyntaxError, "RDF-TTL-EOF", "expected RDF object")
        else if startsWith (st, "<<(") then
          if !(#profile st) = T.Rdf1_1 then
            fail (st, RdfError.SyntaxError, "RDF-TTL-12", "triple terms require RDF 1.2")
          else
            let
              val () = advanceN (st, 3)
              val ts = parseSubject (st, depth + 1, curG)
              val tp = parseVerb (st, curG)
              val to_ = parseObject (st, depth + 1, curG)
              val () = skipWsAndComments st
              val () = if startsWith (st, ")>>") then advanceN (st, 3)
                       else fail (st, RdfError.SyntaxError, "RDF-TTL-TT", "expected ')>>'")
            in T.TripleTerm (ts, tp, to_) end
        else if startsWith (st, "<<") then
          parseReifiedTriple (st, depth + 1, curG)
        else
          let val c = peek st
          in
            if c = #"<" then T.Iri (parseIriRef st)
            else if c = #"\"" orelse c = #"'" then parseLiteral st
            else if c = #"[" then
              let
                val _ = advance st
                val () = skipWsAndComments st
                val bn = freshBlank st
              in
                if not (eof st) andalso peek st = #"]" then (ignore (advance st); bn)
                else
                  (parsePredObjList (st, depth + 1, curG, bn);
                   skipWsAndComments st;
                   if not (eof st) andalso peek st = #"]" then (ignore (advance st); bn)
                   else fail (st, RdfError.SyntaxError, "RDF-TTL-BRACK", "expected ']'"))
              end
            else if c = #"(" then
              let
                val _ = advance st
                val maxItems = Int.min (#maxTriples (#limits st), #maxBlankNodes (#limits st))
                fun readItems (cnt, acc) =
                  (skipWsAndComments st;
                   if eof st then fail (st, RdfError.SyntaxError, "RDF-TTL-LIST", "unterminated collection '('")
                   else if peek st = #")" then (ignore (advance st); List.rev acc)
                   else if cnt >= maxItems then fail (st, RdfError.LimitExceeded, "RDF-TTL-LISTMAX", "collection exceeds triple/blank-node limit")
                   else readItems (cnt + 1, parseObject (st, depth + 1, curG) :: acc))
                val items = readItems (0, [])
                val (head, ts) = G.buildList {freshBlank = fn () => case freshBlank st of T.Blank id => id | _ => "b"} items
                val () = List.app (fn {s, p, obj} => emitQuad (st, {s = s, p = p, obj = obj, g = curG})) ts
              in head end
            else if startsWith (st, "_:") then T.Blank (parseBlankLabel st)
            else if Ascii.isDigit c orelse c = #"+" orelse c = #"-" orelse (c = #"." andalso Option.getOpt (Option.map Ascii.isDigit (peekAt (st, 1)), false)) then
              parseNumeric st
            else if checkKeyword (st, "true") then (advanceN (st, 4); T.boolLit true)
            else if checkKeyword (st, "false") then (advanceN (st, 5); T.boolLit false)
            else T.Iri (parseIriOrPrefixed st)
          end
      end

  and parseReifiedTriple (st : state, depth : int, curG : T.graph_name) : T.term =
    if !(#profile st) = T.Rdf1_1 then
      fail (st, RdfError.SyntaxError, "RDF-TTL-12", "reified triples << ... >> require RDF 1.2")
    else
      let
        val () = advanceN (st, 2)
        val ts = parseSubject (st, depth + 1, curG)
        val tp = parseVerb (st, curG)
        val to_ = parseObject (st, depth + 1, curG)
        val () = skipWsAndComments st
        val reifier =
          if not (eof st) andalso peek st = #"~" then
            (ignore (advance st);
             skipWsAndComments st;
             if startsWith (st, ">>") then freshBlank st
             else if startsWith (st, "_:") then T.Blank (parseBlankLabel st)
             else T.Iri (parseIriOrPrefixed st))
          else freshBlank st
        val () = skipWsAndComments st
        val () = if startsWith (st, ">>") then advanceN (st, 2)
                 else fail (st, RdfError.SyntaxError, "RDF-TTL-RT", "expected '>>'")
        val () = emitQuad (st, {s = reifier, p = T.Iri RdfVocab.rdfReifies, obj = T.TripleTerm (ts, tp, to_), g = curG})
      in reifier end

  and parseSubjectWithFlag (st : state, depth : int, curG : T.graph_name) : T.term * bool =
    if depth > #maxNestingDepth (#limits st) then
      fail (st, RdfError.LimitExceeded, "RDF-TTL-DEPTH", "Turtle nesting depth exceeded")
    else
      let val () = skipWsAndComments st
      in
        if eof st then fail (st, RdfError.SyntaxError, "RDF-TTL-EOF", "expected subject")
        else if startsWith (st, "<<") andalso not (startsWith (st, "<<(")) then
          (parseReifiedTriple (st, depth + 1, curG), true)
        else
          let val c = peek st
          in
            if c = #"<" then (T.Iri (parseIriRef st), false)
            else if startsWith (st, "_:") then (T.Blank (parseBlankLabel st), false)
            else if c = #"[" then
              let
                val _ = advance st
                val () = skipWsAndComments st
                val bn = freshBlank st
              in
                if not (eof st) andalso peek st = #"]" then (ignore (advance st); (bn, false))
                else
                  (parsePredObjList (st, depth + 1, curG, bn);
                   skipWsAndComments st;
                   if not (eof st) andalso peek st = #"]" then (ignore (advance st); (bn, true))
                   else fail (st, RdfError.SyntaxError, "RDF-TTL-BRACK", "expected ']'"))
              end
            else if c = #"(" then (parseObject (st, depth + 1, curG), false)
            else if #generalized st then (parseObject (st, depth + 1, curG), false)
            else (T.Iri (parseIriOrPrefixed st), false)
          end
      end

  and parseSubject (st : state, depth : int, curG : T.graph_name) : T.term =
    #1 (parseSubjectWithFlag (st, depth, curG))

  and parseVerb (st : state, _ : T.graph_name) : T.term =
    let val () = skipWsAndComments st
    in
      if eof st then fail (st, RdfError.SyntaxError, "RDF-TTL-EOF", "expected predicate")
      else if checkKeyword (st, "a") then (ignore (advance st); T.Iri RdfVocab.rdfType)
      else if peek st = #"<" then T.Iri (parseIriRef st)
      else if #generalized st andalso startsWith (st, "_:") then T.Blank (parseBlankLabel st)
      else T.Iri (parseIriOrPrefixed st)
    end

  and parseAnnotations (st : state, depth : int, curG : T.graph_name, s : T.term, p : T.term, obj : T.term) : unit =
    if depth > #maxNestingDepth (#limits st) then
      fail (st, RdfError.LimitExceeded, "RDF-TTL-DEPTH", "Turtle annotation nesting depth exceeded")
    else
      let
        val () = skipWsAndComments st
      in
        if not (eof st) andalso (peek st = #"~" orelse startsWith (st, "{|")) then
          if !(#profile st) = T.Rdf1_1 then
            fail (st, RdfError.SyntaxError, "RDF-TTL-12ANN", "annotations require RDF 1.2")
          else
            let
              val reifier =
                if peek st = #"~" then
                  (ignore (advance st);
                   skipWsAndComments st;
                   if startsWith (st, "{|") orelse (not (eof st) andalso (peek st = #"," orelse peek st = #";" orelse peek st = #"." orelse peek st = #"]" orelse peek st = #"}" orelse peek st = #"~")) then
                     freshBlank st
                   else if startsWith (st, "_:") then T.Blank (parseBlankLabel st)
                   else T.Iri (parseIriOrPrefixed st))
                else freshBlank st
              val () = emitQuad (st, {s = reifier, p = T.Iri RdfVocab.rdfReifies, obj = T.TripleTerm (s, p, obj), g = curG})
              val () = skipWsAndComments st
              val () =
                if startsWith (st, "{|") then
                  (advanceN (st, 2);
                   parsePredObjList (st, depth + 1, curG, reifier);
                   skipWsAndComments st;
                   if startsWith (st, "|}") then advanceN (st, 2)
                   else fail (st, RdfError.SyntaxError, "RDF-TTL-ANN", "expected '|}'"))
                else ()
            in parseAnnotations (st, depth, curG, s, p, obj) end
        else ()
      end

  and parsePredObjList (st : state, depth : int, curG : T.graph_name, subj : T.term) : unit =
    let
      fun eatObjects pred =
        let
          val obj = parseObject (st, depth + 1, curG)
          val () = emitQuad (st, {s = subj, p = pred, obj = obj, g = curG})
          val () = parseAnnotations (st, depth + 1, curG, subj, pred, obj)
          val () = skipWsAndComments st
        in
          if not (eof st) andalso peek st = #"," then (ignore (advance st); eatObjects pred)
          else ()
        end
      fun loop () =
        let
          val pred = parseVerb (st, curG)
          val () = eatObjects pred
          fun eatSemis seen =
            (skipWsAndComments st;
             if not (eof st) andalso peek st = #";" then (ignore (advance st); eatSemis true)
             else seen)
        in
          if eatSemis false then
            (skipWsAndComments st;
             if eof st orelse peek st = #"." orelse peek st = #"]" orelse peek st = #"}" orelse startsWith (st, "|}") then ()
             else loop ())
          else ()
        end
    in loop () end

  fun parseDirective (st : state) : bool =
    let val () = skipWsAndComments st
    in
      if eof st then false
      else if startsWith (st, "@prefix") andalso checkKeyword (st, "@prefix") then
        let
          val () = advanceN (st, 7)
          val () = skipWsAndComments st
          val pfx = parsePnPrefix st
          val () = if eof st orelse advance st <> #":" then fail (st, RdfError.SyntaxError, "RDF-TTL-DIR", "expected ':' in @prefix") else ()
          val () = skipWsAndComments st
          val ns = parseIriRef st
          val () = skipWsAndComments st
          val () = if eof st orelse advance st <> #"." then fail (st, RdfError.SyntaxError, "RDF-TTL-DIR", "expected '.' after @prefix") else ()
        in #prefixes st := StrMap.insert (!(#prefixes st), pfx, ns); true end
      else if startsWith (st, "@base") andalso checkKeyword (st, "@base") then
        let
          val () = advanceN (st, 5)
          val () = skipWsAndComments st
          val b = parseIriRef st
          val () = skipWsAndComments st
          val () = if eof st orelse advance st <> #"." then fail (st, RdfError.SyntaxError, "RDF-TTL-DIR", "expected '.' after @base") else ()
        in #base st := SOME b; true end
      else if startsWith (st, "@version") andalso checkKeyword (st, "@version") then
        if !(#profile st) = T.Rdf1_1 then fail (st, RdfError.SyntaxError, "RDF-TTL-12VER", "@version requires RDF 1.2")
        else
          let
            val () = advanceN (st, 8)
            val () = skipWsAndComments st
            val _ = parseString st
            val () = skipWsAndComments st
            val () = if eof st orelse advance st <> #"." then fail (st, RdfError.SyntaxError, "RDF-TTL-DIR", "expected '.' after @version") else ()
          in true end
      else if parseWordCaseInsensitive (st, "PREFIX") then
        let
          val () = skipWsAndComments st
          val pfx = parsePnPrefix st
          val () = if eof st orelse advance st <> #":" then fail (st, RdfError.SyntaxError, "RDF-TTL-DIR", "expected ':' in PREFIX") else ()
          val () = skipWsAndComments st
          val ns = parseIriRef st
        in #prefixes st := StrMap.insert (!(#prefixes st), pfx, ns); true end
      else if parseWordCaseInsensitive (st, "BASE") then
        let
          val () = skipWsAndComments st
          val b = parseIriRef st
        in #base st := SOME b; true end
      else if parseWordCaseInsensitive (st, "VERSION") then
        if !(#profile st) = T.Rdf1_1 then fail (st, RdfError.SyntaxError, "RDF-TTL-12VER", "VERSION requires RDF 1.2")
        else (skipWsAndComments st; ignore (parseString st); true)
      else false
    end

  fun parseGraphBlock (st : state, gName : T.graph_name) : unit =
    let
      val () = skipWsAndComments st
      val () = if eof st orelse advance st <> #"{" then fail (st, RdfError.SyntaxError, "RDF-TRIG-BLK", "expected '{'") else ()
      fun loop () =
        (skipWsAndComments st;
         if eof st then fail (st, RdfError.SyntaxError, "RDF-TRIG-BLK", "unterminated '{' graph block")
         else if peek st = #"}" then ignore (advance st)
         else
           let
             val (subj, canOmitPo) = parseSubjectWithFlag (st, 0, gName)
             val () = skipWsAndComments st
             val () =
               if canOmitPo andalso not (eof st) andalso (peek st = #"." orelse peek st = #"}") then ()
               else parsePredObjList (st, 0, gName, subj)
             val () = skipWsAndComments st
           in
             if not (eof st) andalso peek st = #"." then (ignore (advance st); loop ())
             else if not (eof st) andalso peek st = #"}" then ignore (advance st)
             else fail (st, RdfError.SyntaxError, "RDF-TRIG-DOT", "expected '.' or '}' inside graph block")
           end)
    in loop () end

  fun parseDocument (allowTriG : bool) (opts : parse_options) (src : string) : G.dataset =
    if String.size src > #maxInputBytes (#limits opts) then
      RdfError.fail (RdfError.LimitExceeded, "RDF-TTL-SIZE", "input exceeds maxInputBytes")
    else
      let
        val st : state = {
          src = src, len = String.size src,
          pos = ref 0, line = ref 1, col = ref 1,
          base = ref (#baseIri opts),
          prefixes = ref StrMap.empty,
          bnodeCtr = ref 0,
          usedBlanks = ref StrSet.empty,
          genBlanks = ref StrSet.empty,
          userBlankMap = ref StrMap.empty,
          quadCount = ref 0,
          quadsRev = ref [],
          profile = ref (#profile opts),
          allowTriG = allowTriG,
          generalized = #generalized opts,
          limits = #limits opts
        }
        fun loop () =
          (skipWsAndComments st;
           if eof st then ()
           else if parseDirective st then loop ()
           else if allowTriG andalso peek st = #"{" then
             (parseGraphBlock (st, T.DefaultGraph); loop ())
           else if allowTriG andalso parseWordCaseInsensitive (st, "GRAPH") then
             let
               val () = skipWsAndComments st
               val gTerm =
                 if startsWith (st, "_:") then T.Blank (parseBlankLabel st)
                 else if peek st = #"[" then
                   (ignore (advance st); skipWsAndComments st;
                    if eof st orelse advance st <> #"]" then fail (st, RdfError.SyntaxError, "RDF-TRIG-G", "expected ']' in anonymous graph name")
                    else freshBlank st)
                 else T.Iri (parseIriOrPrefixed st)
             in parseGraphBlock (st, T.NamedGraph gTerm); loop () end
           else
             let
               val (subj, canOmitPo) = parseSubjectWithFlag (st, 0, T.DefaultGraph)
               val () = skipWsAndComments st
             in
               if allowTriG andalso not (eof st) andalso peek st = #"{" then
                 (parseGraphBlock (st, T.NamedGraph subj); loop ())
               else if canOmitPo andalso not (eof st) andalso peek st = #"." then
                 (ignore (advance st); loop ())
               else
                 (parsePredObjList (st, 0, T.DefaultGraph, subj);
                  skipWsAndComments st;
                  if eof st orelse advance st <> #"." then
                    fail (st, RdfError.SyntaxError, "RDF-TTL-DOT", "expected '.' terminating triple statement")
                  else loop ())
             end)
        val () = loop ()
      in G.fromQuads (List.rev (!(#quadsRev st))) end

  fun parseTurtle opts s = G.defaultGraph (parseDocument false opts s)
  fun parseTriG opts s = parseDocument true opts s

  (* ---- Compact Pretty-Printing Serializer over lib/pretty ---- *)

  fun isSimpleLocal (s : string) : bool =
    let val n = String.size s
    in
      n > 0 andalso CharVector.all (fn c => Ascii.isAlphaNum c orelse c = #"_" orelse c = #"-") s
      andalso (Ascii.isAlpha (String.sub (s, 0)) orelse String.sub (s, 0) = #"_")
    end

  fun serializeGraphBody (opts : write_options, usedPfxRef : (string * string) list ref, g : G.graph) : unit Pretty.doc =
    let
      val P = Pretty.text
      val prefixes = #prefixes opts
      val baseOpt = Option.map (fn b => Uri.parse (Uri.Rfc3987, b)) (#baseIri opts) handle _ => NONE

      fun abbreviateIri (u : string) : string =
        let
          fun findBest ([], best) = best
            | findBest ((p, ns) :: rest, best) =
                if String.isPrefix ns u then
                  let val loc = String.extract (u, String.size ns, NONE)
                  in
                    if isSimpleLocal loc then
                      case best of
                        NONE => findBest (rest, SOME (p, ns, loc))
                      | SOME (_, bns, _) => if String.size ns > String.size bns then findBest (rest, SOME (p, ns, loc)) else findBest (rest, best)
                    else findBest (rest, best)
                  end
                else findBest (rest, best)
        in
          case findBest (prefixes, NONE) of
            SOME (p, ns, loc) =>
              (if not (List.exists (fn (k, _) => k = p) (!usedPfxRef)) then usedPfxRef := (p, ns) :: !usedPfxRef else ();
               p ^ ":" ^ loc)
          | NONE =>
              (case baseOpt of
                 SOME b =>
                   ((let val rel = Uri.relativize {base = b, target = Uri.parse (Uri.Rfc3987, u)}
                     in RdfCanon.formatCanonicalTerm (T.Iri (Uri.toString rel)) end) handle _ => RdfCanon.formatCanonicalTerm (T.Iri u))
               | NONE => RdfCanon.formatCanonicalTerm (T.Iri u))
        end

      fun isTurtleIntLex (lex : string) : bool =
        let
          val n = String.size lex
          val start = if n > 0 andalso (String.sub (lex, 0) = #"-" orelse String.sub (lex, 0) = #"+") then 1 else 0
          fun allDig i = if i >= n then true else Ascii.isDigit (String.sub (lex, i)) andalso allDig (i + 1)
        in n > start andalso allDig start end

      fun fmtTerm (t : T.term) : string =
        case t of
          T.Iri u => abbreviateIri u
        | T.Blank id => "_:" ^ id
        | T.Literal {lex, datatypeIri, lang, dir} =>
            if datatypeIri = RdfVocab.xsdInteger andalso isTurtleIntLex lex then lex
            else if datatypeIri = RdfVocab.xsdBoolean andalso (lex = "true" orelse lex = "false") then lex
            else if Option.isSome lang orelse Option.isSome dir orelse datatypeIri = RdfVocab.xsdString then
              RdfCanon.formatCanonicalTerm t
            else
              let val baseQ = RdfCanon.formatCanonicalTerm (T.stringLit lex)
              in baseQ ^ "^^" ^ abbreviateIri datatypeIri end
        | T.TripleTerm (s, p, obj) =>
            "<<( " ^ fmtTerm s ^ " " ^ fmtTerm p ^ " " ^ fmtTerm obj ^ " )>>"

      val subjs = G.subjects g
      fun emitSubject (s : T.term) : unit Pretty.doc =
        let
          val ts = G.match g {s = SOME s, p = NONE, obj = NONE}
          (* G.match yields triples in sorted (s, p, obj) order, so equal predicates are adjacent *)
          fun groupPred ([], curOpt, acc) =
                (case curOpt of
                   NONE => List.rev acc
                 | SOME (p, objsRev) => List.rev ((p, List.rev objsRev) :: acc))
            | groupPred (x :: xs, NONE, acc) = groupPred (xs, SOME (#p x, [#obj x]), acc)
            | groupPred (x :: xs, SOME (p, objsRev), acc) =
                if T.sameTerm (#p x, p) then groupPred (xs, SOME (p, #obj x :: objsRev), acc)
                else groupPred (xs, SOME (#p x, [#obj x]), (p, List.rev objsRev) :: acc)
          val groups = groupPred (ts, NONE, [])
          fun joinComma [] = Pretty.empty
            | joinComma [d] = d
            | joinComma (d :: ds) = Pretty.concat [d, P ",", Pretty.line, joinComma ds]
          fun emitPO (p, objs) =
            let
              val pStr = if T.sameTerm (p, T.Iri RdfVocab.rdfType) then "a" else fmtTerm p
              val oDocs = List.map (fn o_ => P (fmtTerm o_)) objs
              val objLine = joinComma oDocs
            in Pretty.group (Pretty.concat [P (pStr ^ " "), Pretty.nest 2 objLine]) end
          val poDocs = List.map emitPO groups
          fun joinSemi [] = Pretty.empty
            | joinSemi [d] = d
            | joinSemi (d :: ds) = Pretty.concat [d, P " ;", Pretty.hardline, joinSemi ds]
        in
          Pretty.concat [P (fmtTerm s ^ " "), Pretty.nest 2 (joinSemi poDocs), P " ."]
        end
      fun joinV [] = Pretty.empty
        | joinV [d] = d
        | joinV (d :: ds) = Pretty.concat [d, Pretty.hardline, joinV ds]
    in
      joinV (List.map emitSubject subjs)
    end

  fun renderHeader (opts : write_options, usedPfx : (string * string) list) : string =
    let
      val baseLine = case #baseIri opts of SOME b => "@base " ^ RdfCanon.formatCanonicalTerm (T.Iri b) ^ " .\n" | NONE => ""
      val sortedPfx = ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) usedPfx
      val pfxLines = String.concat (List.map (fn (p, ns) => "@prefix " ^ p ^ ": " ^ RdfCanon.formatCanonicalTerm (T.Iri ns) ^ " .\n") sortedPfx)
      val hdr = baseLine ^ pfxLines
    in if hdr = "" then "" else hdr ^ "\n" end

  fun toTurtle opts g =
    let
      val usedPfx = ref ([] : (string * string) list)
      val bodyDoc = serializeGraphBody (opts, usedPfx, g)
      val body = Pretty.render (#width opts) bodyDoc
    in renderHeader (opts, !usedPfx) ^ (if body = "" then "" else body ^ "\n") end

  fun toTriG opts ds =
    let
      val usedPfx = ref ([] : (string * string) list)
      val defG = G.defaultGraph ds
      val defStr = if G.isEmpty defG then "" else Pretty.render (#width opts) (serializeGraphBody (opts, usedPfx, defG)) ^ "\n"
      val namedStrs =
        List.map (fn nm =>
          let
            val gr = Option.valOf (G.namedGraph (ds, nm))
            val inner = Pretty.render (#width opts) (Pretty.nest 2 (serializeGraphBody (opts, usedPfx, gr)))
            val nmStr = RdfCanon.formatCanonicalTerm nm
          in "GRAPH " ^ nmStr ^ " {\n  " ^ inner ^ "\n}\n" end) (G.namedGraphNames ds)
    in renderHeader (opts, !usedPfx) ^ defStr ^ String.concat namedStrs end
end
