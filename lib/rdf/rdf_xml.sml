(* W3C RDF/XML 1.1 & 1.2 parser and serializer over lib/xml
   (docs/plans/lib/rdf.md, M6).

   Implements: RDF_XML *)
structure RdfXml :> RDF_XML =
struct
  structure T = RdfTerm
  structure G = RdfGraph

  type parse_options = {
    baseIri : string option,
    profile : T.profile,
    limits : RdfLimits.limits
  }

  type write_options = {
    baseIri : string option,
    prefixes : (string * string) list
  }

  val defaultParseOptions : parse_options = {
    baseIri = NONE,
    profile = T.Rdf1_2,
    limits = RdfLimits.defaults
  }

  val rdf11ParseOptions : parse_options = {
    baseIri = NONE,
    profile = T.Rdf1_1,
    limits = RdfLimits.defaults
  }

  val defaultWriteOptions : write_options = {
    baseIri = NONE,
    prefixes = RdfVocab.standardPrefixes
  }

  fun qnameIri ({uri, localName, ...} : XmlName.qname) : string =
    case uri of
      SOME u => u ^ localName
    | NONE => RdfError.fail (RdfError.XmlError, "RDF-XML-NS", "unqualified XML element/attribute '" ^ localName ^ "' in RDF/XML")

  fun isRdfName (qn : XmlName.qname, loc : string) =
    #uri qn = SOME RdfVocab.nsRdf andalso #localName qn = loc

  fun isXmlAttr (a : Xml.attribute) =
    #uri (#name a) = SOME XmlName.xmlNamespace

  fun isItsDirAttr (a : Xml.attribute) =
    #uri (#name a) = SOME RdfVocab.nsIts andalso #localName (#name a) = "dir"

  fun isRdfCoreSyntax (loc : string) =
    loc = "RDF" orelse loc = "ID" orelse loc = "about" orelse loc = "parseType"
    orelse loc = "resource" orelse loc = "nodeID" orelse loc = "datatype"

  fun isOldRdfTerm (loc : string) =
    loc = "aboutEach" orelse loc = "aboutEachPrefix" orelse loc = "bagID"

  fun isForbiddenNodeElement (qn : XmlName.qname) =
    #uri qn = SOME RdfVocab.nsRdf
    andalso (isRdfCoreSyntax (#localName qn) orelse #localName qn = "li" orelse isOldRdfTerm (#localName qn))

  fun isForbiddenPropElement (qn : XmlName.qname) =
    #uri qn = SOME RdfVocab.nsRdf
    andalso (isRdfCoreSyntax (#localName qn) orelse #localName qn = "Description" orelse isOldRdfTerm (#localName qn))

  fun isForbiddenPropAttr (qn : XmlName.qname) =
    #uri qn = SOME RdfVocab.nsRdf
    andalso (isRdfCoreSyntax (#localName qn) orelse #localName qn = "li" orelse #localName qn = "Description" orelse isOldRdfTerm (#localName qn))

  fun attrRdf (el : Xml.element, loc : string) : string option =
    Xml.attrValQ (el, {uri = SOME RdfVocab.nsRdf, localName = loc})

  fun attrXml (el : Xml.element, loc : string) : string option =
    Xml.attrValQ (el, {uri = SOME XmlName.xmlNamespace, localName = loc})

  fun attrItsDir (el : Xml.element) : string option =
    Xml.attrValQ (el, {uri = SOME RdfVocab.nsIts, localName = "dir"})

  fun isWsText (s : string) = CharVector.all (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") s

  fun parseXml (opts : parse_options) (doc : Xml.document) : G.graph =
    let
      val lim = #limits opts
      val maxT = #maxTriples lim
      val maxD = #maxNestingDepth lim
      val maxB = #maxBlankNodes lim
      val maxLit = #maxLiteralBytes lim
      val maxIri = #maxIriBytes lim
      val triplesRev = ref ([] : T.triple list)
      val count = ref 0
      val bnodeCtr = ref 0
      val usedBlanks = ref StringSet.empty
      val genBlanks = ref StringSet.empty
      val userBlankMap = ref (StringMap.empty : string StringMap.map)
      val seenIds = ref StringSet.empty

      fun emit (tr : T.triple) =
        let val c = !count + 1
        in
          count := c;
          if c > maxT then RdfError.fail (RdfError.LimitExceeded, "RDF-XML-MAXT", "RDF/XML triple limit exceeded")
          else triplesRev := tr :: !triplesRev
        end

      fun allocFreshBlankId (pfx : string) : string =
        let
          fun next () =
            let val k = !bnodeCtr
                val () = bnodeCtr := k + 1
                val cand = pfx ^ Int.toString k
            in
              if StringSet.member (!usedBlanks, cand) then next ()
              else cand
            end
        in
          if StringSet.size (!usedBlanks) >= maxB then
            RdfError.fail (RdfError.LimitExceeded, "RDF-XML-MAXB", "RDF/XML blank node limit exceeded")
          else
            let val id = next ()
            in usedBlanks := StringSet.add (!usedBlanks, id); id end
        end

      fun freshBlank () =
        let val id = allocFreshBlankId "x"
        in genBlanks := StringSet.add (!genBlanks, id); T.Blank id end

      fun internNodeId (nid : string) : T.term =
        if not (XmlName.isNCName nid) then
          RdfError.fail (RdfError.XmlError, "RDF-XML-NODEID", "rdf:nodeID must be NCName: " ^ nid)
        else if String.size nid > maxIri then
          RdfError.fail (RdfError.LimitExceeded, "RDF-XML-BNLEN", "rdf:nodeID exceeds maxIriBytes")
        else
          case StringMap.find (!userBlankMap, nid) of
            SOME mapped => T.Blank mapped
          | NONE =>
              if StringSet.member (!genBlanks, nid) then
                let val fresh = allocFreshBlankId "u"
                in userBlankMap := StringMap.insert (!userBlankMap, nid, fresh); T.Blank fresh end
              else if StringSet.size (!usedBlanks) >= maxB then
                RdfError.fail (RdfError.LimitExceeded, "RDF-XML-MAXB", "RDF/XML blank node limit exceeded")
              else
                (usedBlanks := StringSet.add (!usedBlanks, nid);
                 userBlankMap := StringMap.insert (!userBlankMap, nid, nid);
                 T.Blank nid)

      fun checkIriLen (u : string) : string =
        if String.size u > maxIri then RdfError.fail (RdfError.LimitExceeded, "RDF-XML-IRILEN", "IRI exceeds maxIriBytes")
        else u

      fun checkLitLen (lex : string) : string =
        if String.size lex > maxLit then RdfError.fail (RdfError.LimitExceeded, "RDF-XML-LITLEN", "literal exceeds maxLiteralBytes")
        else lex

      fun resolveRel (baseOpt : string option, rel : string) : string =
        let
          val full =
            if T.isValidIri rel then rel
            else
              case baseOpt of
                SOME b => T.resolveIri {base = b, refIri = rel}
              | NONE => RdfError.fail (RdfError.IriError, "RDF-XML-BASE", "relative URI '" ^ rel ^ "' requires base IRI or xml:base")
        in checkIriLen full end

      fun resolveRdfId (baseOpt : string option, id : string) : string =
        if not (XmlName.isNCName id) then
          RdfError.fail (RdfError.XmlError, "RDF-XML-ID", "rdf:ID must be an XML NCName: " ^ id)
        else
          let
            val full = resolveRel (baseOpt, "#" ^ id)
          in
            if StringSet.member (!seenIds, full) then
              RdfError.fail (RdfError.XmlError, "RDF-XML-DUPID", "duplicate rdf:ID in same base scope: " ^ full)
            else (seenIds := StringSet.add (!seenIds, full); full)
          end

      fun updateCtx (baseOpt, langOpt, dirOpt, nsInh, el : Xml.element) =
        let
          val base' =
            case attrXml (el, "base") of
              NONE => baseOpt
            | SOME xb =>
                if xb = "" then baseOpt
                else SOME (resolveRel (baseOpt, xb))
          val lang' =
            case attrXml (el, "lang") of
              NONE => langOpt
            | SOME "" => NONE
            | SOME lg =>
                if Bcp47.isValid lg then SOME lg
                else RdfError.fail (RdfError.LangTagError, "RDF-XML-LANG", "invalid xml:lang: " ^ lg)
          val dir' =
            case attrItsDir el of
              NONE => dirOpt
            | SOME ds =>
                if #profile opts = T.Rdf1_1 then dirOpt
                else T.parseDirection (Ascii.toLower ds)
          val ns' = Xml.inScopeNamespaces (nsInh, el)
        in (base', lang', dir', ns') end

      fun mkPlainOrLangLit (lex : string, langOpt : string option, dirOpt : T.direction option) : T.term =
        let val s = checkLitLen lex
        in
          case (langOpt, dirOpt) of
            (SOME tg, SOME d) => T.Literal {lex = s, datatypeIri = RdfVocab.rdfDirLangString, lang = SOME tg, dir = SOME d}
          | (SOME tg, NONE) => T.Literal {lex = s, datatypeIri = RdfVocab.rdfLangString, lang = SOME tg, dir = NONE}
          | _ => T.stringLit s
        end

      fun propAttrsOf (el : Xml.element) : Xml.attribute list =
        List.filter (fn a =>
          let val qn = #name a
          in
            not (isXmlAttr a)
            andalso not (isItsDirAttr a)
            andalso not (isRdfName (qn, "about"))
            andalso not (isRdfName (qn, "ID"))
            andalso not (isRdfName (qn, "nodeID"))
            andalso not (isRdfName (qn, "resource"))
            andalso not (isRdfName (qn, "parseType"))
            andalso not (isRdfName (qn, "datatype"))
            andalso not (isRdfName (qn, "annotation"))
            andalso not (isRdfName (qn, "annotationNodeID"))
            andalso not (isRdfName (qn, "version"))
            andalso not (isRdfName (qn, "itsVersion"))
          end) (#attributes el)

      fun emitPropAttrs (baseOpt, langOpt, dirOpt, subj : T.term, attrs : Xml.attribute list) =
        List.app (fn a =>
          let val qn = #name a
          in
            if isForbiddenPropAttr qn then
              RdfError.fail (RdfError.XmlError, "RDF-XML-ATTR", "forbidden property attribute rdf:" ^ #localName qn)
            else if isRdfName (qn, "type") then
              emit {s = subj, p = T.Iri RdfVocab.rdfType, obj = T.Iri (resolveRel (baseOpt, #value a))}
            else
              emit {s = subj, p = T.Iri (qnameIri qn), obj = mkPlainOrLangLit (#value a, langOpt, dirOpt)}
          end) attrs

      fun parseNodeElement (depth, base0, lang0, dir0, ns0, el : Xml.element) : T.term =
        if depth > maxD then RdfError.fail (RdfError.LimitExceeded, "RDF-XML-DEPTH", "RDF/XML nesting depth exceeded")
        else if isForbiddenNodeElement (#name el) then
          RdfError.fail (RdfError.XmlError, "RDF-XML-NODE", "forbidden nodeElement rdf:" ^ #localName (#name el))
        else
          let
            val (base, lang, dir, ns) = updateCtx (base0, lang0, dir0, ns0, el)
            val aboutOpt = attrRdf (el, "about")
            val idOpt = attrRdf (el, "ID")
            val nodeIdOpt = attrRdf (el, "nodeID")
            val subjCount =
              (if Option.isSome aboutOpt then 1 else 0)
              + (if Option.isSome idOpt then 1 else 0)
              + (if Option.isSome nodeIdOpt then 1 else 0)
            val () =
              if subjCount > 1 then
                RdfError.fail (RdfError.XmlError, "RDF-XML-SUBJ", "nodeElement may have at most one of rdf:about, rdf:ID, rdf:nodeID")
              else ()
            val subj =
              case (aboutOpt, idOpt, nodeIdOpt) of
                (SOME ab, _, _) => T.Iri (resolveRel (base, ab))
              | (_, SOME id, _) => T.Iri (resolveRdfId (base, id))
              | (_, _, SOME nid) => internNodeId nid
              | _ => freshBlank ()
            (* Typed nodeElement emits rdf:type *)
            val () =
              if not (isRdfName (#name el, "Description")) then
                emit {s = subj, p = T.Iri RdfVocab.rdfType, obj = T.Iri (qnameIri (#name el))}
              else ()
            (* Property attributes *)
            val () = emitPropAttrs (base, lang, dir, subj, propAttrsOf el)
            (* Property element children *)
            val liCtr = ref 1
            val () = List.app (fn ch =>
              case ch of
                Xml.Element propEl => parsePropElement (depth + 1, base, lang, dir, ns, subj, liCtr, propEl)
              | Xml.Text s =>
                  if isWsText s then ()
                  else RdfError.fail (RdfError.XmlError, "RDF-XML-TEXT", "unexpected non-whitespace text inside nodeElement")
              | _ => ()) (#children el)
          in subj end

      and parsePropElement (depth, base0, lang0, dir0, ns0, subj : T.term, liCtr : int ref, el : Xml.element) : unit =
        if depth > maxD then RdfError.fail (RdfError.LimitExceeded, "RDF-XML-DEPTH", "RDF/XML nesting depth exceeded")
        else if isForbiddenPropElement (#name el) then
          RdfError.fail (RdfError.XmlError, "RDF-XML-PROP", "forbidden propertyElement rdf:" ^ #localName (#name el))
        else
          let
            val (base, lang, dir, ns) = updateCtx (base0, lang0, dir0, ns0, el)
            val predIri =
              if isRdfName (#name el, "li") then
                let val k = !liCtr in liCtr := k + 1; RdfVocab.rdfMember k end
              else qnameIri (#name el)
            val pred = T.Iri predIri
            val idOpt = attrRdf (el, "ID")
            val resOpt = attrRdf (el, "resource")
            val nidOpt = attrRdf (el, "nodeID")
            val dtOpt = attrRdf (el, "datatype")
            val ptOpt = attrRdf (el, "parseType")
            val annOpt = attrRdf (el, "annotation")
            val annNidOpt = attrRdf (el, "annotationNodeID")
            val pAttrs = propAttrsOf el
            val childEls = Xml.childElements el

            fun emitWithReify (obj : T.term) =
              (emit {s = subj, p = pred, obj = obj};
               (case idOpt of
                  SOME rid =>
                    let val rNode = T.Iri (resolveRdfId (base, rid))
                    in
                      emit {s = rNode, p = T.Iri RdfVocab.rdfType, obj = T.Iri RdfVocab.rdfStatement};
                      emit {s = rNode, p = T.Iri RdfVocab.rdfSubject, obj = subj};
                      emit {s = rNode, p = T.Iri RdfVocab.rdfPredicate, obj = pred};
                      emit {s = rNode, p = T.Iri RdfVocab.rdfObject, obj = obj}
                    end
                | NONE => ());
               (case (annOpt, annNidOpt) of
                  (SOME a, NONE) =>
                    if #profile opts = T.Rdf1_2 then
                      emit {s = T.Iri (resolveRel (base, a)), p = T.Iri RdfVocab.rdfReifies, obj = T.TripleTerm (subj, pred, obj)}
                    else ()
                | (NONE, SOME an) =>
                    if #profile opts = T.Rdf1_2 then
                      emit {s = internNodeId an, p = T.Iri RdfVocab.rdfReifies, obj = T.TripleTerm (subj, pred, obj)}
                    else ()
                | (SOME _, SOME _) => RdfError.fail (RdfError.XmlError, "RDF-XML-ANN", "cannot combine rdf:annotation and rdf:annotationNodeID")
                | _ => ()))
            fun ensureNoNonWsText () =
              List.app (fn Xml.Text s =>
                if isWsText s then ()
                else RdfError.fail (RdfError.XmlError, "RDF-XML-TEXT", "unexpected non-whitespace text inside propertyElement")
              | _ => ()) (#children el)
          in
            case ptOpt of
              SOME "Literal" =>
                if Option.isSome resOpt orelse Option.isSome nidOpt orelse Option.isSome dtOpt orelse not (null pAttrs) then
                  RdfError.fail (RdfError.XmlError, "RDF-XML-PT", "rdf:parseType=\"Literal\" forbids rdf:resource, rdf:nodeID, rdf:datatype, and property attributes")
                else
                  let
                    val c14n = checkLitLen (Xml.canonicalNodes (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}, ns) (#children el))
                  in emitWithReify (T.xmlLit c14n) end
            | SOME "Resource" =>
                if Option.isSome resOpt orelse Option.isSome nidOpt orelse Option.isSome dtOpt orelse not (null pAttrs) then
                  RdfError.fail (RdfError.XmlError, "RDF-XML-PT", "rdf:parseType=\"Resource\" forbids rdf:resource, rdf:nodeID, rdf:datatype, and property attributes")
                else
                  let
                    val () = ensureNoNonWsText ()
                    val bn = freshBlank ()
                    val () = emitWithReify bn
                    val subLi = ref 1
                    val () = List.app (fn cEl => parsePropElement (depth + 1, base, lang, dir, ns, bn, subLi, cEl)) childEls
                  in () end
            | SOME "Collection" =>
                if Option.isSome resOpt orelse Option.isSome nidOpt orelse Option.isSome dtOpt orelse not (null pAttrs) then
                  RdfError.fail (RdfError.XmlError, "RDF-XML-PT", "rdf:parseType=\"Collection\" forbids rdf:resource, rdf:nodeID, rdf:datatype, and property attributes")
                else
                  let
                    val () = ensureNoNonWsText ()
                    val items = List.map (fn cEl => parseNodeElement (depth + 1, base, lang, dir, ns, cEl)) childEls
                    val (head, listTs) = G.buildList {freshBlank = fn () => case freshBlank () of T.Blank id => id | _ => "c"} items
                    val () = List.app emit listTs
                  in emitWithReify head end
            | SOME _ =>
                (* W3C RDF/XML section 7.2.20: unknown parseType treated as Literal *)
                let
                  val c14n = checkLitLen (Xml.canonicalNodes (Xml.W3cExcC14n1_0 {withComments = false, inclusivePrefixes = []}, ns) (#children el))
                in emitWithReify (T.xmlLit c14n) end
            | NONE =>
                if Option.isSome resOpt andalso Option.isSome nidOpt then
                  RdfError.fail (RdfError.XmlError, "RDF-XML-OBJ", "cannot have both rdf:resource and rdf:nodeID")
                else if Option.isSome resOpt orelse Option.isSome nidOpt orelse not (null pAttrs) then
                  if Option.isSome dtOpt then
                    RdfError.fail (RdfError.XmlError, "RDF-XML-DT", "cannot combine rdf:datatype with rdf:resource, rdf:nodeID, or property attributes")
                  else if not (null childEls) then
                    RdfError.fail (RdfError.XmlError, "RDF-XML-EMPTY", "empty propertyElement cannot have element children")
                  else
                    let
                      val () = ensureNoNonWsText ()
                      val obj =
                        case (resOpt, nidOpt) of
                          (SOME r, _) => T.Iri (resolveRel (base, r))
                        | (_, SOME nid) => internNodeId nid
                        | _ => freshBlank ()
                      val () = emitWithReify obj
                      val () = emitPropAttrs (base, lang, dir, obj, pAttrs)
                    in () end
                else if not (null childEls) then
                  if Option.isSome dtOpt then
                    RdfError.fail (RdfError.XmlError, "RDF-XML-DT", "rdf:datatype propertyElement cannot have element children")
                  else
                    (ensureNoNonWsText ();
                     case childEls of
                       [singleNode] =>
                         let val obj = parseNodeElement (depth + 1, base, lang, dir, ns, singleNode)
                         in emitWithReify obj end
                     | _ => RdfError.fail (RdfError.XmlError, "RDF-XML-MULTI", "resource propertyElement may contain only one nodeElement"))
                else
                  let
                    val txt = checkLitLen (Xml.textContent el)
                    val obj =
                      case dtOpt of
                        SOME dt => T.Literal {lex = txt, datatypeIri = resolveRel (base, dt), lang = NONE, dir = NONE}
                      | NONE => mkPlainOrLangLit (txt, lang, dir)
                  in emitWithReify obj end
          end

      val root = #root doc
      val initBase = case #baseIri opts of SOME b => SOME b | NONE => #baseUri doc
      val (rBase, rLang, rDir, rNs) = updateCtx (initBase, NONE, NONE, [], root)
      val () =
        if isRdfName (#name root, "RDF") then
          List.app (fn ch =>
            case ch of
              Xml.Element el => ignore (parseNodeElement (0, rBase, rLang, rDir, rNs, el))
            | _ => ()) (#children root)
        else
          ignore (parseNodeElement (0, initBase, NONE, NONE, [], root))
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
      RdfError.fail (RdfError.LimitExceeded, "RDF-XML-DEPTH", "RDF/XML nesting depth exceeded")
    else
      List.app (fn n =>
        case n of
          Xml.UnexpandedEntity name =>
            RdfError.fail (RdfError.XmlError, "RDF-XML-XXE", "External entity reference '&" ^ name ^ ";' is not allowed")
        | Xml.Element ch => checkNoUnexpanded (depth + 1, maxD, ch)
        | _ => ()) (#children el)

  fun parse opts s =
    if String.size s > #maxInputBytes (#limits opts) then
      RdfError.fail (RdfError.LimitExceeded, "RDF-XML-SIZE", "RDF/XML input exceeds maxInputBytes")
    else
      let
        val xdoc =
          Xml.parseWith (xmlConfigFor (#limits opts)) s
          handle XmlPos.XmlError {category, message, ...} =>
            if category = XmlPos.Limit then
              RdfError.fail (RdfError.LimitExceeded, "RDF-XML-LIMIT", message)
            else RdfError.fail (RdfError.XmlError, "RDF-XML-PARSE", message)
        val () = checkNoUnexpanded (0, #maxNestingDepth (#limits opts) + 8, #root xdoc)
      in parseXml opts xdoc end

  (* ---- Striped RDF/XML Serializer over XmlBuild ---- *)

  fun splitPropertyIri (u : string) : (string * string) option =
    let
      val n = String.size u
      fun findSplit i =
        if i <= 0 then NONE
        else
          let val c = String.sub (u, i - 1)
          in
            if c = #"#" orelse c = #"/" orelse c = #":" then
              let val loc = String.extract (u, i, NONE)
              in
                if String.size loc > 0 andalso XmlName.isNCName loc then
                  SOME (String.substring (u, 0, i), loc)
                else NONE
              end
            else findSplit (i - 1)
          end
    in findSplit n end

  fun toXml (opts : write_options) (g : G.graph) : Xml.document =
    let
      val rdfNs = XmlBuild.ns {prefix = SOME "rdf", uri = RdfVocab.nsRdf}
      val nsDeclsRef = ref ([("rdf", RdfVocab.nsRdf)] : (string * string) list)
      val nsCtr = ref 0
      val existingNcNames =
        List.foldl (fn (id, acc) => if XmlName.isNCName id then StringSet.add (acc, id) else acc)
          StringSet.empty (G.blankNodes g)
      val usedNcNames = ref existingNcNames
      val blankNcMap = ref (StringMap.empty : string StringMap.map)
      val bnSerCtr = ref 0

      fun safeNodeId (id : string) : string =
        if XmlName.isNCName id then id
        else
          case StringMap.find (!blankNcMap, id) of
            SOME mapped => mapped
          | NONE =>
              let
                fun next () =
                  let val k = !bnSerCtr
                      val () = bnSerCtr := k + 1
                      val cand = "bn" ^ Int.toString k
                  in if StringSet.member (!usedNcNames, cand) then next () else cand end
                val mapped = next ()
              in
                usedNcNames := StringSet.add (!usedNcNames, mapped);
                blankNcMap := StringMap.insert (!blankNcMap, id, mapped);
                mapped
              end

      fun ensurePrefix (nsUri : string) : string =
        case List.find (fn (_, u) => u = nsUri) (!nsDeclsRef) of
          SOME (p, _) => p
        | NONE =>
            let
              val cand =
                case List.find (fn (_, u) => u = nsUri) (#prefixes opts) of
                  SOME (p, _) => if p = "" orelse List.exists (fn (k, _) => k = p) (!nsDeclsRef) then NONE else SOME p
                | NONE => NONE
              val pfx =
                case cand of
                  SOME p => p
                | NONE =>
                    let val k = !nsCtr in nsCtr := k + 1; "ns" ^ Int.toString k end
            in nsDeclsRef := (pfx, nsUri) :: !nsDeclsRef; pfx end

      fun emitPropNode (p : T.term, o_ : T.term) : Xml.node =
        let
          val pUri = case p of T.Iri u => u | _ => RdfError.fail (RdfError.XmlError, "RDF-XML-SER", "RDF/XML predicate must be IRI")
          val (nsUri, loc) =
            case splitPropertyIri pUri of
              SOME pair => pair
            | NONE => RdfError.fail (RdfError.XmlError, "RDF-XML-SPLIT", "cannot split predicate IRI into XML QName: " ^ pUri)
          val pfx = ensurePrefix nsUri
          val pNs = XmlBuild.ns {prefix = SOME pfx, uri = nsUri}
        in
          case o_ of
            T.Iri u => #node pNs loc [#attr rdfNs ("resource", u)] []
          | T.Blank id => #node pNs loc [#attr rdfNs ("nodeID", safeNodeId id)] []
          | T.Literal {lex, datatypeIri, lang, dir} =>
              if datatypeIri = RdfVocab.rdfXmlLiteral then
                let
                  val fragNodes = Xml.parseFragment XmlConfig.default lex handle _ => [XmlBuild.txt lex]
                in #node pNs loc [#attr rdfNs ("parseType", "Literal")] fragNodes end
              else
                let
                  val langAttr = case lang of SOME tg => [XmlBuild.xmlLang tg] | NONE => []
                  val dirAttr =
                    case dir of
                      SOME d =>
                        let val itsP = ensurePrefix RdfVocab.nsIts
                            val itsNs = XmlBuild.ns {prefix = SOME itsP, uri = RdfVocab.nsIts}
                        in [#attr itsNs ("dir", T.directionToString d)] end
                    | NONE => []
                  val dtAttr =
                    if Option.isSome lang orelse datatypeIri = RdfVocab.xsdString then []
                    else [#attr rdfNs ("datatype", datatypeIri)]
                in #node pNs loc (langAttr @ dirAttr @ dtAttr) [XmlBuild.txt lex] end
          | T.TripleTerm _ =>
              RdfError.fail (RdfError.XmlError, "RDF-XML-TT", "cannot serialize bare triple term in RDF/XML without rdf:reifies")
        end

      val descNodes =
        List.map (fn s =>
          let
            val sAttr =
              case s of
                T.Iri u => [#attr rdfNs ("about", u)]
              | T.Blank id => [#attr rdfNs ("nodeID", safeNodeId id)]
              | _ => []
            val ts = G.match g {s = SOME s, p = NONE, obj = NONE}
            val propNodes = List.map (fn {p, obj, ...} => emitPropNode (p, obj)) ts
          in #node rdfNs "Description" sAttr propNodes end) (G.subjects g)

      val declAttrs =
        List.map (fn (p, u) => #decl (XmlBuild.ns {prefix = SOME p, uri = u})) (List.rev (!nsDeclsRef))
        @ (case #baseIri opts of SOME b => [XmlBuild.attrQ ({prefix = SOME "xml", uri = SOME XmlName.xmlNamespace, localName = "base"}, b)] | NONE => [])
      val rootEl = #el rdfNs "RDF" declAttrs descNodes
    in XmlBuild.doc rootEl end

  fun toString opts g = Xml.toString (toXml opts g)
  fun toPrettyString opts width g = Pretty.render width (Xml.toDoc Xml.defaultPrettyConfig (toXml opts g))
end
