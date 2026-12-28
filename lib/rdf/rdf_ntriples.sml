(* Streaming W3C N-Triples 1.1/1.2 and N-Quads 1.1/1.2 parser and serializer
   (docs/plans/lib/rdf.md, M4).

   Implements: RDF_NTRIPLES *)
structure RdfNTriples :> RDF_NTRIPLES =
struct
  structure T = RdfTerm
  structure G = RdfGraph

  type parse_options = {
    profile : T.profile,
    generalized : bool,
    limits : RdfLimits.limits
  }

  val defaultOptions : parse_options = {
    profile = T.Rdf1_2,
    generalized = false,
    limits = RdfLimits.defaults
  }

  val rdf11Options : parse_options = {
    profile = T.Rdf1_1,
    generalized = false,
    limits = RdfLimits.defaults
  }

  fun posOf (line, col, off) : RdfError.pos =
    {byteOffset = IntInf.fromInt off, bitOffset = 0, line = line, column = col}
  fun failAt (kind, code, line, col, msg) = RdfError.failAt (kind, code, SOME (posOf (line, col, col - 1)), msg)

  val hexVal = Ascii.hexVal

  fun readHex (s, i, count, line) : int * int =
    let
      val n = String.size s
      fun lp (k, pos, acc) =
        if k = 0 then (acc, pos)
        else if pos >= n then failAt (RdfError.SyntaxError, "RDF-NT-ESC", line, pos + 1, "incomplete unicode escape")
        else
          case hexVal (String.sub (s, pos)) of
            NONE => failAt (RdfError.SyntaxError, "RDF-NT-ESC", line, pos + 1, "invalid hex digit in unicode escape")
          | SOME d => lp (k - 1, pos + 1, acc * 16 + d)
      val (cp, nextPos) = lp (count, i, 0)
    in
      if cp > 0x10FFFF orelse (cp >= 0xD800 andalso cp <= 0xDFFF) then
        failAt (RdfError.SyntaxError, "RDF-NT-SURR", line, i + 1, "invalid Unicode scalar value in escape")
      else (cp, nextPos)
    end

  fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"

  fun skipWs (s, i) =
    let val n = String.size s
    in if i < n andalso isWs (String.sub (s, i)) then skipWs (s, i + 1) else i end

  fun parseIriRef (opts : parse_options, line : int, s : string, i0 : int) : string * int =
    let
      val n = String.size s
      val maxIri = #maxIriBytes (#limits opts)
      fun lp (i, acc, len) =
        if len > maxIri then failAt (RdfError.LimitExceeded, "RDF-NT-IRILEN", line, i + 1, "IRI exceeds maxIriBytes")
        else if i >= n then failAt (RdfError.SyntaxError, "RDF-NT-IRI", line, i + 1, "unterminated IRIREF")
        else
          let val c = String.sub (s, i)
              val b = Char.ord c
          in
            if c = #">" then (String.concat (List.rev acc), i + 1)
            else if c = #"\\" then
              if i + 1 >= n then failAt (RdfError.SyntaxError, "RDF-NT-IRI", line, i + 1, "unterminated escape in IRIREF")
              else
                let val ec = String.sub (s, i + 1)
                    val (cp, nextI) =
                      if ec = #"u" then readHex (s, i + 2, 4, line)
                      else if ec = #"U" then readHex (s, i + 2, 8, line)
                      else failAt (RdfError.SyntaxError, "RDF-NT-IRI", line, i + 2, "invalid escape in IRIREF")
                    val enc = Utf8.encode cp
                in
                  if cp <= 0x20 orelse (cp >= 0x7F andalso cp <= 0x9F)
                     orelse cp = 0x3C orelse cp = 0x3E orelse cp = 0x22
                     orelse cp = 0x7B orelse cp = 0x7D orelse cp = 0x7C orelse cp = 0x5E
                     orelse cp = 0x60 orelse cp = 0x5C then
                    failAt (RdfError.IriError, "RDF-NT-IRICHAR", line, i + 1, "disallowed escaped character in IRIREF")
                  else lp (nextI, enc :: acc, len + String.size enc)
                end
            else if b <= 0x20 orelse b = 0x7F orelse c = #"<" orelse c = #"\"" orelse c = #"{" orelse c = #"}"
                    orelse c = #"|" orelse c = #"^" orelse c = #"`" then
              failAt (RdfError.IriError, "RDF-NT-IRICHAR", line, i + 1, "invalid character in IRIREF")
            else lp (i + 1, String.str c :: acc, len + 1)
          end
      val (raw, nextI) = lp (i0 + 1, [], 0)
    in
      if T.isValidIri raw then (raw, nextI)
      else failAt (RdfError.IriError, "RDF-NT-IRI", line, i0 + 1, "invalid RFC 3987 IRI: " ^ raw)
    end

  fun isBnodeChar (cp : int, isFirst : bool) : bool =
    (cp >= 0x41 andalso cp <= 0x5A) orelse (cp >= 0x61 andalso cp <= 0x7A)
    orelse (cp >= 0x30 andalso cp <= 0x39) orelse cp = 0x5F (* '_' *)
    orelse (not isFirst andalso (cp = 0x2D orelse cp = 0x2E orelse cp = 0xB7)) (* '-', '.', middle dot *)
    orelse (cp >= 0xC0 andalso cp <= 0xD6) orelse (cp >= 0xD8 andalso cp <= 0xF6)
    orelse (cp >= 0xF8 andalso cp <= 0x2FF) orelse (cp >= 0x370 andalso cp <= 0x37D)
    orelse (cp >= 0x37F andalso cp <= 0x1FFF) orelse (cp >= 0x200C andalso cp <= 0x200D)
    orelse (cp >= 0x2070 andalso cp <= 0x218F) orelse (cp >= 0x2C00 andalso cp <= 0x2FEF)
    orelse (cp >= 0x3001 andalso cp <= 0xD7FF) orelse (cp >= 0xF900 andalso cp <= 0xFDCF)
    orelse (cp >= 0xFDF0 andalso cp <= 0xFFFD) orelse (cp >= 0x10000 andalso cp <= 0xEFFFF)
    orelse (not isFirst andalso ((cp >= 0x0300 andalso cp <= 0x036F) orelse (cp >= 0x203F andalso cp <= 0x2040)))

  fun parseBlank (opts : parse_options, line : int, s : string, i0 : int) : string * int =
    let
      val n = String.size s
      val maxLen = #maxIriBytes (#limits opts)
      fun lp (i, isFirst) =
        if i - (i0 + 2) > maxLen then failAt (RdfError.LimitExceeded, "RDF-NT-BNLEN", line, i + 1, "blank node label exceeds maxIriBytes")
        else if i >= n then i
        else
          case Utf8.decode (s, i) of
            NONE => failAt (RdfError.SyntaxError, "RDF-NT-UTF8", line, i + 1, "invalid UTF-8 in blank node")
          | SOME (cp, len) =>
              if isBnodeChar (cp, isFirst) then lp (i + len, false) else i
      val start = i0 + 2
      val endI = lp (start, true)
      val effEnd =
        if endI > start andalso String.sub (s, endI - 1) = #"." then endI - 1
        else endI
    in
      if effEnd <= start then failAt (RdfError.SyntaxError, "RDF-NT-BN", line, i0 + 1, "empty or invalid blank node label")
      else if String.sub (s, effEnd - 1) = #"." then
        failAt (RdfError.SyntaxError, "RDF-NT-BN", line, effEnd, "blank node label cannot end with '.'")
      else (String.substring (s, start, effEnd - start), effEnd)
    end

  fun parseStringLit (opts : parse_options, line : int, s : string, i0 : int) : string * int =
    let
      val n = String.size s
      val maxLit = #maxLiteralBytes (#limits opts)
      fun lp (i, acc, len) =
        if len > maxLit then failAt (RdfError.LimitExceeded, "RDF-NT-LITLEN", line, i + 1, "literal exceeds maxLiteralBytes")
        else if i >= n then failAt (RdfError.SyntaxError, "RDF-NT-STR", line, i + 1, "unterminated string literal")
        else
          let val c = String.sub (s, i)
          in
            if c = #"\"" then (String.concat (List.rev acc), i + 1)
            else if c = #"\n" orelse c = #"\r" then
              failAt (RdfError.SyntaxError, "RDF-NT-STR", line, i + 1, "unescaped newline in N-Triples string")
            else if c = #"\\" then
              if i + 1 >= n then failAt (RdfError.SyntaxError, "RDF-NT-STR", line, i + 1, "unterminated escape")
              else
                case String.sub (s, i + 1) of
                  #"t" => lp (i + 2, "\t" :: acc, len + 1)
                | #"b" => lp (i + 2, "\008" :: acc, len + 1)
                | #"n" => lp (i + 2, "\n" :: acc, len + 1)
                | #"r" => lp (i + 2, "\r" :: acc, len + 1)
                | #"f" => lp (i + 2, "\012" :: acc, len + 1)
                | #"\"" => lp (i + 2, "\"" :: acc, len + 1)
                | #"'" => lp (i + 2, "'" :: acc, len + 1)
                | #"\\" => lp (i + 2, "\\" :: acc, len + 1)
                | #"u" =>
                    let val (cp, nxt) = readHex (s, i + 2, 4, line)
                        val enc = Utf8.encode cp
                    in lp (nxt, enc :: acc, len + String.size enc) end
                | #"U" =>
                    let val (cp, nxt) = readHex (s, i + 2, 8, line)
                        val enc = Utf8.encode cp
                    in lp (nxt, enc :: acc, len + String.size enc) end
                | _ => failAt (RdfError.SyntaxError, "RDF-NT-ESC", line, i + 2, "invalid string escape")
            else if Char.ord c >= 0x80 then
              (case Utf8.decode (s, i) of
                 NONE => failAt (RdfError.SyntaxError, "RDF-NT-UTF8", line, i + 1, "invalid UTF-8 in string literal")
               | SOME (_, sz) => lp (i + sz, String.substring (s, i, sz) :: acc, len + sz))
            else lp (i + 1, String.str c :: acc, len + 1)
          end
    in lp (i0 + 1, [], 0) end

  fun parseTerm (opts : parse_options, depth : int, line : int, s : string, i0 : int) : T.term * int =
    if depth > #maxNestingDepth (#limits opts) then
      failAt (RdfError.LimitExceeded, "RDF-NT-DEPTH", line, i0 + 1, "triple term nesting depth exceeded")
    else
      let
        val i = skipWs (s, i0)
        val n = String.size s
      in
        if i >= n then failAt (RdfError.SyntaxError, "RDF-NT-EOF", line, i + 1, "expected RDF term")
        else if i + 3 <= n andalso String.substring (s, i, 3) = "<<(" then
          if #profile opts = T.Rdf1_1 then
            failAt (RdfError.SyntaxError, "RDF-NT-12", line, i + 1, "triple terms require RDF 1.2 profile")
          else
            let
              val (ts, i1) = parseTerm (opts, depth + 1, line, s, i + 3)
              val (tp, i2) = parseTerm (opts, depth + 1, line, s, i1)
              val (to_, i3) = parseTerm (opts, depth + 1, line, s, i2)
              val i4 = skipWs (s, i3)
            in
              if i4 + 3 <= n andalso String.substring (s, i4, 3) = ")>>" then
                let val tr = {s = ts, p = tp, obj = to_}
                in
                  if T.isWellFormedTriple {profile = #profile opts, generalized = #generalized opts} tr then
                    (T.TripleTerm (ts, tp, to_), i4 + 3)
                  else failAt (RdfError.SyntaxError, "RDF-NT-TT", line, i + 1, "ill-formed triple term")
                end
              else failAt (RdfError.SyntaxError, "RDF-NT-TT", line, i4 + 1, "expected ')>>' closing triple term")
            end
        else
          case String.sub (s, i) of
            #"<" =>
              let val (u, nxt) = parseIriRef (opts, line, s, i)
              in (T.Iri u, nxt) end
          | #"_" =>
              if i + 1 < n andalso String.sub (s, i + 1) = #":" then
                let val (id, nxt) = parseBlank (opts, line, s, i)
                in (T.Blank id, nxt) end
              else failAt (RdfError.SyntaxError, "RDF-NT-BN", line, i + 1, "expected '_:' for blank node")
          | #"\"" =>
              let
                val (lex, i1) = parseStringLit (opts, line, s, i)
              in
                if i1 < n andalso String.sub (s, i1) = #"@" then
                  let
                    fun scanLang j =
                      if j < n andalso (Ascii.isAlphaNum (String.sub (s, j)) orelse String.sub (s, j) = #"-") then scanLang (j + 1)
                      else j
                    val i2 = scanLang (i1 + 1)
                    val rawTag = String.substring (s, i1 + 1, i2 - (i1 + 1))
                    (* Check RDF 1.2 directional separator "--" *)
                    fun findDoubleDash k =
                      if k + 1 >= String.size rawTag then NONE
                      else if String.sub (rawTag, k) = #"-" andalso String.sub (rawTag, k + 1) = #"-" then SOME k
                      else findDoubleDash (k + 1)
                  in
                    case findDoubleDash 0 of
                      NONE =>
                        if Bcp47.isValid rawTag then
                          (T.Literal {lex = lex, datatypeIri = RdfVocab.rdfLangString, lang = SOME rawTag, dir = NONE}, i2)
                        else failAt (RdfError.LangTagError, "RDF-NT-LANG", line, i1 + 2, "invalid BCP 47 language tag: " ^ rawTag)
                    | SOME dd =>
                        if #profile opts = T.Rdf1_1 then
                          failAt (RdfError.SyntaxError, "RDF-NT-12DIR", line, i1 + 2, "directional language tags require RDF 1.2 profile")
                        else
                          let
                            val tg = String.substring (rawTag, 0, dd)
                            val dirStr = String.extract (rawTag, dd + 2, NONE)
                          in
                            case (Bcp47.isValid tg, T.parseDirection dirStr) of
                              (true, SOME d) =>
                                (T.Literal {lex = lex, datatypeIri = RdfVocab.rdfDirLangString, lang = SOME tg, dir = SOME d}, i2)
                            | _ => failAt (RdfError.LangTagError, "RDF-NT-LANGDIR", line, i1 + 2, "invalid directional language tag: " ^ rawTag)
                          end
                  end
                else if i1 + 2 < n andalso String.sub (s, i1) = #"^" andalso String.sub (s, i1 + 1) = #"^"
                        andalso String.sub (s, i1 + 2) = #"<" then
                  let val (dt, i2) = parseIriRef (opts, line, s, i1 + 2)
                  in
                    if dt = RdfVocab.rdfLangString orelse dt = RdfVocab.rdfDirLangString then
                      failAt (RdfError.DatatypeError, "RDF-NT-DT", line, i1 + 3, "cannot use explicit " ^ dt ^ " without language tag")
                    else (T.Literal {lex = lex, datatypeIri = dt, lang = NONE, dir = NONE}, i2)
                  end
                else (T.stringLit lex, i1)
              end
          | c => failAt (RdfError.SyntaxError, "RDF-NT-TOK", line, i + 1, "unexpected character '" ^ String.str c ^ "'")
      end

  fun parseLineCore (allowGraph : bool) (opts : parse_options) (lineNo : int) (line : string) : T.quad option =
    let
      val n = String.size line
      val i0 = skipWs (line, 0)
    in
      if i0 >= n orelse String.sub (line, i0) = #"#" then NONE
      else
        let
          val (s, i1) = parseTerm (opts, 0, lineNo, line, i0)
          val (p, i2) = parseTerm (opts, 0, lineNo, line, i1)
          val (obj, i3) = parseTerm (opts, 0, lineNo, line, i2)
          val i4 = skipWs (line, i3)
          val (g, i5) =
            if allowGraph andalso i4 < n andalso String.sub (line, i4) <> #"." then
              let val (gt, nxt) = parseTerm (opts, 0, lineNo, line, i4)
              in (T.NamedGraph gt, skipWs (line, nxt)) end
            else (T.DefaultGraph, i4)
        in
          if i5 >= n orelse String.sub (line, i5) <> #"." then
            failAt (RdfError.SyntaxError, "RDF-NT-DOT", lineNo, i5 + 1, "expected '.' at end of statement")
          else
            let
              val i6 = skipWs (line, i5 + 1)
            in
              if i6 < n andalso String.sub (line, i6) <> #"#" then
                failAt (RdfError.SyntaxError, "RDF-NT-TRAIL", lineNo, i6 + 1, "unexpected trailing content after '.'")
              else
                let val q = {s = s, p = p, obj = obj, g = g}
                in
                  if T.isWellFormedQuad {profile = #profile opts, generalized = #generalized opts} q then SOME q
                  else failAt (RdfError.SyntaxError, "RDF-NT-WF", lineNo, i0 + 1, "ill-formed RDF statement")
                end
            end
        end
    end

  fun streamNTriplesLine opts lineNo line emit =
    case parseLineCore false opts lineNo line of
      NONE => ()
    | SOME {s, p, obj, ...} => emit {s = s, p = p, obj = obj}

  fun streamNQuadsLine opts lineNo line emit =
    case parseLineCore true opts lineNo line of
      NONE => ()
    | SOME q => emit q

  fun collectBlanksInTerm (t : T.term, acc : StringSet.set) : StringSet.set =
    case t of
      T.Blank id => StringSet.add (acc, id)
    | T.TripleTerm (s, p, obj) => collectBlanksInTerm (obj, collectBlanksInTerm (p, collectBlanksInTerm (s, acc)))
    | _ => acc

  fun splitLines (s : string) : string list =
    let
      val n = String.size s
      fun lp (i, start, acc) =
        if i >= n then List.rev (String.substring (s, start, n - start) :: acc)
        else
          let val c = String.sub (s, i)
          in
            if c = #"\n" then lp (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
            else if c = #"\r" then
              let val nextI = if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2 else i + 1
              in lp (nextI, nextI, String.substring (s, start, i - start) :: acc) end
            else lp (i + 1, start, acc)
          end
    in lp (0, 0, []) end

  fun streamNTriples opts ins emit =
    let
      val maxBytes = #maxInputBytes (#limits opts)
      val maxT = #maxTriples (#limits opts)
      val bytesRead = ref 0
      val cnt = ref 0
      fun lp lineNo =
        case TextIO.inputLine ins of
          NONE => ()
        | SOME ln =>
            let
              val b = !bytesRead + String.size ln
            in
              bytesRead := b;
              if b > maxBytes then RdfError.fail (RdfError.LimitExceeded, "RDF-NT-SIZE", "input exceeds maxInputBytes")
              else
                (List.app (fn subLn =>
                   streamNTriplesLine opts lineNo subLn (fn tr =>
                     let val c = !cnt + 1
                     in
                       cnt := c;
                       if c > maxT then RdfError.fail (RdfError.LimitExceeded, "RDF-NT-MAXT", "triple limit exceeded")
                       else emit tr
                     end)) (splitLines ln);
                 lp (lineNo + 1))
            end
    in lp 1 end

  fun streamNQuads opts ins emit =
    let
      val maxBytes = #maxInputBytes (#limits opts)
      val maxT = #maxTriples (#limits opts)
      val bytesRead = ref 0
      val cnt = ref 0
      fun lp lineNo =
        case TextIO.inputLine ins of
          NONE => ()
        | SOME ln =>
            let
              val b = !bytesRead + String.size ln
            in
              bytesRead := b;
              if b > maxBytes then RdfError.fail (RdfError.LimitExceeded, "RDF-NQ-SIZE", "input exceeds maxInputBytes")
              else
                (List.app (fn subLn =>
                   streamNQuadsLine opts lineNo subLn (fn q =>
                     let val c = !cnt + 1
                     in
                       cnt := c;
                       if c > maxT then RdfError.fail (RdfError.LimitExceeded, "RDF-NQ-MAXQ", "quad limit exceeded")
                       else emit q
                     end)) (splitLines ln);
                 lp (lineNo + 1))
            end
    in lp 1 end

  fun parseNTriples opts s =
    if String.size s > #maxInputBytes (#limits opts) then
      RdfError.fail (RdfError.LimitExceeded, "RDF-NT-SIZE", "input exceeds maxInputBytes")
    else
      let
        val maxT = #maxTriples (#limits opts)
        val maxB = #maxBlankNodes (#limits opts)
        val cnt = ref 0
        val bSet = ref StringSet.empty
        val gRef = ref G.empty
        fun lp (_, []) = !gRef
          | lp (ln, line :: rest) =
              (streamNTriplesLine opts ln line (fn tr as {s, p, obj} =>
                 let
                   val c = !cnt + 1
                   val bs = collectBlanksInTerm (obj, collectBlanksInTerm (p, collectBlanksInTerm (s, !bSet)))
                 in
                   cnt := c;
                   bSet := bs;
                   if c > maxT then RdfError.fail (RdfError.LimitExceeded, "RDF-NT-MAXT", "triple limit exceeded")
                   else if StringSet.size bs > maxB then RdfError.fail (RdfError.LimitExceeded, "RDF-NT-MAXB", "blank node limit exceeded")
                   else gRef := G.add (tr, !gRef)
                 end);
               lp (ln + 1, rest))
      in lp (1, splitLines s) end

  fun parseNQuads opts s =
    if String.size s > #maxInputBytes (#limits opts) then
      RdfError.fail (RdfError.LimitExceeded, "RDF-NQ-SIZE", "input exceeds maxInputBytes")
    else
      let
        val maxT = #maxTriples (#limits opts)
        val maxB = #maxBlankNodes (#limits opts)
        val cnt = ref 0
        val bSet = ref StringSet.empty
        val dRef = ref G.emptyDataset
        fun lp (_, []) = !dRef
          | lp (ln, line :: rest) =
              (streamNQuadsLine opts ln line (fn q as {s, p, obj, g} =>
                 let
                   val c = !cnt + 1
                   val bs0 = collectBlanksInTerm (obj, collectBlanksInTerm (p, collectBlanksInTerm (s, !bSet)))
                   val bs = case g of T.DefaultGraph => bs0 | T.NamedGraph gt => collectBlanksInTerm (gt, bs0)
                 in
                   cnt := c;
                   bSet := bs;
                   if c > maxT then RdfError.fail (RdfError.LimitExceeded, "RDF-NQ-MAXQ", "quad limit exceeded")
                   else if StringSet.size bs > maxB then RdfError.fail (RdfError.LimitExceeded, "RDF-NQ-MAXB", "blank node limit exceeded")
                   else dRef := G.addQuad (q, !dRef)
                 end);
               lp (ln + 1, rest))
      in lp (1, splitLines s) end

  val formatTerm = RdfCanon.formatCanonicalTerm
  fun formatTriple ({s, p, obj} : T.triple) =
    RdfCanon.formatCanonicalQuad {s = s, p = p, obj = obj, g = T.DefaultGraph}
  val formatQuad = RdfCanon.formatCanonicalQuad

  fun toNTriples g = String.concat (List.map formatTriple (G.triples g))
  fun toNQuads ds = String.concat (List.map formatQuad (G.quads ds))

  fun writeNTriples outs g = List.app (fn t => TextIO.output (outs, formatTriple t)) (G.triples g)
  fun writeNQuads outs ds = List.app (fn q => TextIO.output (outs, formatQuad q)) (G.quads ds)
end
