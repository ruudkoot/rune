(* W3C RDFa 1.1 Core extractor over lib/xml (docs/plans/lib/rdf.md, M6).

   Implements: RDF_RDFA *)
structure RdfRdfa :> RDF_RDFA =
struct
  structure T = RdfTerm
  structure G = RdfGraph

  type extract_options = {
    baseIri : string,
    defaultVocab : string option,
    limits : RdfLimits.limits
  }

  fun findAttrAny (el : Xml.element, localName : string) : string option =
    case Xml.attrVal (el, localName) of
      SOME v => SOME v
    | NONE => Xml.attrValQ (el, {uri = SOME RdfVocab.nsXhtml, localName = localName})

  fun parsePrefixAttr (s : string) : (string * string) list =
    let
      val toks = String.tokens Char.isSpace s
      fun pairs (k :: u :: rest) =
            if String.isSuffix ":" k andalso String.size k > 1 then
              let val p = Ascii.toLower (String.substring (k, 0, String.size k - 1))
              in (p, u) :: pairs rest end
            else pairs (u :: rest)
        | pairs _ = []
    in pairs toks end

  fun extractXml (opts : extract_options) (doc : Xml.document) : G.graph =
    let
      val lim = #limits opts
      val maxT = #maxTriples lim
      val maxD = #maxNestingDepth lim
      val maxB = #maxBlankNodes lim
      val triplesRev = ref ([] : T.triple list)
      val count = ref 0
      val bCtr = ref 0
      val usedBlanks = ref StringSet.empty
      val genBlanks = ref StringSet.empty
      val userBlankMap = ref (StringMap.empty : string StringMap.map)

      fun emit tr =
        let val c = !count + 1
        in
          count := c;
          if c > maxT then RdfError.fail (RdfError.LimitExceeded, "RDF-RDFA-MAXT", "RDFa triple limit exceeded")
          else triplesRev := tr :: !triplesRev
        end

      fun allocFreshBlankId (pfx : string) : string =
        let
          fun next () =
            let val k = !bCtr
                val () = bCtr := k + 1
                val cand = pfx ^ Int.toString k
            in if StringSet.member (!usedBlanks, cand) then next () else cand end
        in
          if StringSet.size (!usedBlanks) >= maxB then
            RdfError.fail (RdfError.LimitExceeded, "RDF-RDFA-MAXB", "RDFa blank node limit exceeded")
          else
            let val id = next ()
            in usedBlanks := StringSet.add (!usedBlanks, id); id end
        end

      fun freshBlank () =
        let val id = allocFreshBlankId "rdfa"
        in genBlanks := StringSet.add (!genBlanks, id); T.Blank id end

      fun internExplicitBlank (raw : string) : T.term option =
        if raw = "" then NONE
        else
          case StringMap.find (!userBlankMap, raw) of
            SOME mapped => SOME (T.Blank mapped)
          | NONE =>
              if StringSet.member (!genBlanks, raw) then
                let val fresh = allocFreshBlankId "rdfau"
                in userBlankMap := StringMap.insert (!userBlankMap, raw, fresh); SOME (T.Blank fresh) end
              else if StringSet.size (!usedBlanks) >= maxB then
                RdfError.fail (RdfError.LimitExceeded, "RDF-RDFA-MAXB", "RDFa blank node limit exceeded")
              else
                (usedBlanks := StringSet.add (!usedBlanks, raw);
                 userBlankMap := StringMap.insert (!userBlankMap, raw, raw);
                 SOME (T.Blank raw))

      fun expandTermOrCurie (base : string, vocab : string option, pfxs : (string * string) list, raw : string) : string option =
        let
          val s = Ascii.trim raw
          val s1 = if String.isPrefix "[" s andalso String.isSuffix "]" s then String.substring (s, 1, String.size s - 2) else s
        in
          if s1 = "" then NONE
          else
            let
              fun findColon i =
                if i >= String.size s1 then NONE
                else if String.sub (s1, i) = #":" then SOME i
                else findColon (i + 1)
            in
              case findColon 0 of
                SOME ci =>
                  let val p = Ascii.toLower (String.substring (s1, 0, ci))
                      val loc = String.extract (s1, ci + 1, NONE)
                  in
                    case List.find (fn (k, _) => k = p) pfxs of
                      SOME (_, ns) =>
                        let val u = ns ^ loc
                        in if T.isValidIri u then SOME u else NONE end
                    | NONE => if T.isValidIri s1 then SOME s1 else NONE
                  end
              | NONE =>
                  (case vocab of
                     SOME v =>
                       let val u = v ^ s1
                       in if T.isValidIri u then SOME u else NONE end
                   | NONE =>
                       (let val u = RdfTerm.resolveIri {base = base, refIri = s1}
                        in if T.isValidIri u then SOME u else NONE end) handle _ => NONE)
            end
        end

      fun resolveSafeResource (base, pfxs, raw) : T.term option =
        let val s = Ascii.trim raw
        in
          if String.isPrefix "_:" s then internExplicitBlank (String.extract (s, 2, NONE))
          else if String.isPrefix "[_:" s andalso String.isSuffix "]" s andalso String.size s >= 4 then
            internExplicitBlank (String.substring (s, 3, String.size s - 4))
          else if String.isPrefix "[" s andalso String.isSuffix "]" s then
            Option.map T.Iri (expandTermOrCurie (base, NONE, pfxs, s))
          else
            ((let val u = RdfTerm.resolveIri {base = base, refIri = s}
              in if T.isValidIri u then SOME (T.Iri u) else NONE end) handle _ => NONE)
        end

      val initPfxs = List.map (fn (p, u) => (Ascii.toLower p, u)) RdfVocab.standardPrefixes

      fun walk (depth : int, base0 : string, vocab0 : string option, lang0 : string option, pfxs0 : (string * string) list, curSubj0 : T.term, el : Xml.element) : unit =
        if depth > maxD then
          RdfError.fail (RdfError.LimitExceeded, "RDF-RDFA-DEPTH", "RDFa element nesting depth exceeded")
        else
          let
            val base =
              case Xml.attrValQ (el, {uri = SOME XmlName.xmlNamespace, localName = "base"}) of
                SOME xb => (RdfTerm.resolveIri {base = base0, refIri = xb} handle _ => base0)
              | NONE => base0
            val vocab =
              case findAttrAny (el, "vocab") of
                SOME "" => NONE
              | SOME v => SOME v
              | NONE => vocab0
            val lang =
              case Xml.attrValQ (el, {uri = SOME XmlName.xmlNamespace, localName = "lang"}) of
                SOME "" => NONE
              | SOME l => SOME l
              | NONE =>
                  (case Xml.attrVal (el, "lang") of
                     SOME "" => NONE
                   | SOME l => SOME l
                   | NONE => lang0)
            val nsPfxs = List.mapPartial (fn {prefix = SOME p, uri} => SOME (Ascii.toLower p, uri) | _ => NONE) (#namespaces el)
            val attrPfxs = case findAttrAny (el, "prefix") of SOME s => parsePrefixAttr s | NONE => []
            val pfxs = attrPfxs @ nsPfxs @ pfxs0

          val aboutOpt = findAttrAny (el, "about")
          val srcOpt = findAttrAny (el, "src")
          val resOpt = findAttrAny (el, "resource")
          val hrefOpt = findAttrAny (el, "href")
          val typeofOpt = findAttrAny (el, "typeof")
          val propOpt = findAttrAny (el, "property")
          val relOpt = findAttrAny (el, "rel")
          val revOpt = findAttrAny (el, "rev")
          val contentOpt = findAttrAny (el, "content")
          val dtOpt = findAttrAny (el, "datatype")

          val explicitSubj =
            case aboutOpt of
              SOME a => resolveSafeResource (base, pfxs, a)
            | NONE =>
                (case (propOpt, relOpt, revOpt, typeofOpt) of
                   (NONE, NONE, NONE, SOME _) =>
                     (case resOpt of SOME r => resolveSafeResource (base, pfxs, r)
                      | NONE => (case hrefOpt of SOME h => resolveSafeResource (base, pfxs, h) | NONE => SOME (freshBlank ())))
                 | _ => NONE)

          val subj = Option.getOpt (explicitSubj, curSubj0)

          val resTarget =
            case resOpt of SOME r => resolveSafeResource (base, pfxs, r)
            | NONE =>
                (case hrefOpt of SOME h => resolveSafeResource (base, pfxs, h)
                 | NONE => Option.mapPartial (fn s => resolveSafeResource (base, pfxs, s)) srcOpt)

          val typedSubj =
            case (typeofOpt, aboutOpt, resTarget) of
              (SOME _, NONE, SOME rt) => rt
            | _ => subj

          val () =
            case typeofOpt of
              NONE => ()
            | SOME tys =>
                List.app (fn tok =>
                  case expandTermOrCurie (base, vocab, pfxs, tok) of
                    SOME tyIri => emit {s = typedSubj, p = T.Iri RdfVocab.rdfType, obj = T.Iri tyIri}
                  | NONE => ()) (String.tokens Char.isSpace tys)

          val () =
            case propOpt of
              NONE => ()
            | SOME props =>
                let
                  val obj =
                    case (contentOpt, dtOpt, resTarget, relOpt, revOpt) of
                      (NONE, NONE, SOME rt, NONE, NONE) => rt
                    | _ =>
                        let val lex = Option.getOpt (contentOpt, Xml.textContent el)
                        in
                          case dtOpt of
                            SOME "" => T.stringLit lex
                          | SOME dt =>
                              (case expandTermOrCurie (base, vocab, pfxs, dt) of
                                 SOME dIri => T.Literal {lex = lex, datatypeIri = dIri, lang = NONE, dir = NONE}
                               | NONE => T.stringLit lex)
                          | NONE =>
                              (case lang of
                                 SOME lg => if Bcp47.isValid lg then T.langLit (lex, lg) else T.stringLit lex
                               | NONE => T.stringLit lex)
                        end
                in
                  List.app (fn tok =>
                    case expandTermOrCurie (base, vocab, pfxs, tok) of
                      SOME pIri => emit {s = subj, p = T.Iri pIri, obj = obj}
                    | NONE => ()) (String.tokens Char.isSpace props)
                end

          val () =
            case (relOpt, resTarget) of
              (SOME rels, SOME rt) =>
                List.app (fn tok =>
                  case expandTermOrCurie (base, vocab, pfxs, tok) of
                    SOME pIri => emit {s = subj, p = T.Iri pIri, obj = rt}
                  | NONE => ()) (String.tokens Char.isSpace rels)
            | _ => ()

          val () =
            case (revOpt, resTarget) of
              (SOME revs, SOME rt) =>
                List.app (fn tok =>
                  case expandTermOrCurie (base, vocab, pfxs, tok) of
                    SOME pIri => emit {s = rt, p = T.Iri pIri, obj = subj}
                  | NONE => ()) (String.tokens Char.isSpace revs)
            | _ => ()

          val nextSubj = Option.getOpt (resTarget, typedSubj)
        in
          List.app (fn cEl => walk (depth + 1, base, vocab, lang, pfxs, nextSubj, cEl)) (Xml.childElements el)
        end

      val () = walk (0, #baseIri opts, #defaultVocab opts, NONE, initPfxs, T.Iri (#baseIri opts), #root doc)
    in G.fromTriples (List.rev (!triplesRev)) end

  fun xmlConfigFor (lim : RdfLimits.limits) : XmlConfig.config =
    let
      val xmlLim : XmlConfig.limits = {
        maxInputBytes = SOME (#maxInputBytes lim),
        maxElementDepth = SOME (#maxNestingDepth lim + 8),
        maxEntityDepth = SOME 32,
        maxEntityExpansions = SOME 10000,
        maxExpandedBytes = SOME (#maxInputBytes lim),
        maxAttributes = SOME 4096,
        maxTokenBytes = SOME (#maxInputBytes lim),
        maxDtdStates = SOME 4096
      }
    in XmlConfig.withLimits xmlLim (XmlConfig.withResolver XmlConfig.Deny XmlConfig.default) end

  fun checkNoUnexpanded (depth : int, maxD : int, el : Xml.element) : unit =
    if depth > maxD then
      RdfError.fail (RdfError.LimitExceeded, "RDF-RDFA-DEPTH", "RDFa nesting depth exceeded")
    else
      List.app (fn n =>
        case n of
          Xml.UnexpandedEntity name =>
            RdfError.fail (RdfError.XmlError, "RDF-RDFA-XXE", "External entity reference '&" ^ name ^ ";' is not allowed")
        | Xml.Element ch => checkNoUnexpanded (depth + 1, maxD, ch)
        | _ => ()) (#children el)

  fun extractString opts s =
    if String.size s > #maxInputBytes (#limits opts) then
      RdfError.fail (RdfError.LimitExceeded, "RDF-RDFA-SIZE", "RDFa input exceeds maxInputBytes")
    else
      let
        val doc =
          Xml.parseWith (xmlConfigFor (#limits opts)) s
          handle XmlPos.XmlError {category, message, ...} =>
            if category = XmlPos.Limit then
              RdfError.fail (RdfError.LimitExceeded, "RDF-RDFA-LIMIT", message)
            else RdfError.fail (RdfError.XmlError, "RDF-RDFA-XML", message)
        val () = checkNoUnexpanded (0, #maxNestingDepth (#limits opts) + 8, #root doc)
      in extractXml opts doc end
end
