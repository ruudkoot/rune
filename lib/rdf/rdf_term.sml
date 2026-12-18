(* RDF 1.1 / 1.2 Terms, Triples, Quads, XSD 1.1 Datatype Validation/Equality
   over XdmAtomic & XsdDatatypes, and Skolemization (docs/plans/lib/rdf.md, M2).

   Implements: RDF_TERM *)
structure RdfTerm :> RDF_TERM =
struct
  datatype profile = Rdf1_1 | Rdf1_2

  datatype direction = Ltr | Rtl

  type literal = {
    lex : string,
    datatypeIri : string,
    lang : string option,
    dir : direction option
  }

  datatype term =
      Iri of string
    | Blank of string
    | Literal of literal
    | TripleTerm of term * term * term

  type triple = {
    s : term,
    p : term,
    obj : term
  }

  datatype graph_name =
      DefaultGraph
    | NamedGraph of term

  type quad = {
    s : term,
    p : term,
    obj : term,
    g : graph_name
  }

  fun directionToString Ltr = "ltr"
    | directionToString Rtl = "rtl"

  fun parseDirection "ltr" = SOME Ltr
    | parseDirection "rtl" = SOME Rtl
    | parseDirection _ = NONE

  fun isValidIri (s : string) : bool =
    if String.size s = 0 then false
    else
      let val u = Uri.parse (Uri.Rfc3987, s)
      in Uri.hasScheme u end
      handle Uri.InvalidUri _ => false

  fun iri (s : string) : term =
    if isValidIri s then Iri s
    else RdfError.fail (RdfError.IriError, "RDF-IRI-001", "invalid RFC 3987 IRI: " ^ s)

  fun resolveIri {base : string, refIri : string} : string =
    let
      val b = Uri.parse (Uri.Rfc3987, base)
              handle Uri.InvalidUri (_, m) => RdfError.fail (RdfError.IriError, "RDF-IRI-002", "invalid base IRI: " ^ m)
      val r = Uri.parse (Uri.Rfc3987, refIri)
              handle Uri.InvalidUri (_, m) => RdfError.fail (RdfError.IriError, "RDF-IRI-003", "invalid reference IRI '" ^ refIri ^ "': " ^ m)
      val out = Uri.resolve {base = b, reference = r}
                handle Uri.InvalidUri (_, m) => RdfError.fail (RdfError.IriError, "RDF-IRI-004", "IRI resolution failed: " ^ m)
    in Uri.toString out end

  fun blank (id : string) : term =
    if String.size id = 0 then
      RdfError.fail (RdfError.SyntaxError, "RDF-BN-001", "blank node identifier cannot be empty")
    else Blank id

  fun stringLit (s : string) : term =
    Literal {lex = s, datatypeIri = RdfVocab.xsdString, lang = NONE, dir = NONE}

  fun langLit (s : string, tag : string) : term =
    if not (Bcp47.isValid tag) then
      RdfError.fail (RdfError.LangTagError, "RDF-LANG-001", "invalid BCP 47 language tag: " ^ tag)
    else
      Literal {lex = s, datatypeIri = RdfVocab.rdfLangString, lang = SOME tag, dir = NONE}

  fun dirLangLit (s : string, tag : string, d : direction) : term =
    if not (Bcp47.isValid tag) then
      RdfError.fail (RdfError.LangTagError, "RDF-LANG-002", "invalid BCP 47 language tag: " ^ tag)
    else
      Literal {lex = s, datatypeIri = RdfVocab.rdfDirLangString, lang = SOME tag, dir = SOME d}

  fun typedLit (lex : string, dt : string) : term =
    if not (isValidIri dt) then
      RdfError.fail (RdfError.IriError, "RDF-DT-001", "invalid datatypeIri IRI: " ^ dt)
    else if dt = RdfVocab.rdfLangString orelse dt = RdfVocab.rdfDirLangString then
      RdfError.fail (RdfError.DatatypeError, "RDF-DT-002", "use langLit/dirLangLit for " ^ dt)
    else
      Literal {lex = lex, datatypeIri = dt, lang = NONE, dir = NONE}

  fun intLit (n : IntInf.int) : term =
    let
      val s = IntInf.toString n
      val lex = if String.size s > 0 andalso String.sub (s, 0) = #"~" then "-" ^ String.extract (s, 1, NONE) else s
    in Literal {lex = lex, datatypeIri = RdfVocab.xsdInteger, lang = NONE, dir = NONE} end

  fun decimalLit (s : string) : term =
    Literal {lex = s, datatypeIri = RdfVocab.xsdDecimal, lang = NONE, dir = NONE}

  fun doubleLit (x : real) : term =
    let
      val lex =
        if Real.isNan x then "NaN"
        else if not (Real.isFinite x) then (if x < 0.0 then "-INF" else "INF")
        else
          let val raw = Real.toString x
          in String.translate (fn #"~" => "-" | c => String.str c) raw end
    in Literal {lex = lex, datatypeIri = RdfVocab.xsdDouble, lang = NONE, dir = NONE} end

  fun boolLit (b : bool) : term =
    Literal {lex = if b then "true" else "false", datatypeIri = RdfVocab.xsdBoolean, lang = NONE, dir = NONE}

  fun xmlLit (frag : string) : term =
    Literal {lex = frag, datatypeIri = RdfVocab.rdfXmlLiteral, lang = NONE, dir = NONE}

  fun jsonLit (v : Json.value) : term =
    Literal {lex = Json.encodeCanonical v, datatypeIri = RdfVocab.rdfJson, lang = NONE, dir = NONE}

  fun tripleTerm ({s, p, obj} : triple) : term = TripleTerm (s, p, obj)

  fun containsTripleTerm (t : term) : bool =
    case t of
      TripleTerm _ => true
    | _ => false

  fun isWellFormedTriple {profile, generalized} ({s, p, obj} : triple) : bool =
    let
      fun checkTerm t =
        case t of
          Iri u => isValidIri u
        | Blank id => String.size id > 0
        | Literal {datatypeIri, lang, dir, ...} =>
            isValidIri datatypeIri
            andalso (case (lang, dir) of
                       (NONE, NONE) => datatypeIri <> RdfVocab.rdfLangString andalso datatypeIri <> RdfVocab.rdfDirLangString
                     | (SOME tg, NONE) => datatypeIri = RdfVocab.rdfLangString andalso Bcp47.isValid tg
                     | (SOME tg, SOME _) => profile = Rdf1_2 andalso datatypeIri = RdfVocab.rdfDirLangString andalso Bcp47.isValid tg
                     | (NONE, SOME _) => false)
        | TripleTerm (ts, tp, to_) =>
            profile = Rdf1_2
            andalso isWellFormedTriple {profile = profile, generalized = generalized} {s = ts, p = tp, obj = to_}
      val subOk =
        if generalized then true
        else case s of Iri _ => true | Blank _ => true | _ => false
      val predOk =
        if generalized then true
        else case p of Iri _ => true | _ => false
      val objOk =
        if generalized then true
        else
          case obj of
            TripleTerm _ => profile = Rdf1_2
          | _ => true
    in
      subOk andalso predOk andalso objOk
      andalso checkTerm s andalso checkTerm p andalso checkTerm obj
      andalso (profile = Rdf1_2 orelse (not (containsTripleTerm s) andalso not (containsTripleTerm p) andalso not (containsTripleTerm obj)))
    end

  fun isWellFormedQuad cfg ({s, p, obj, g} : quad) : bool =
    isWellFormedTriple cfg {s = s, p = p, obj = obj}
    andalso (case g of
               DefaultGraph => true
             | NamedGraph gt =>
                 if #generalized cfg then true
                 else case gt of Iri u => isValidIri u | Blank id => String.size id > 0 | _ => false)

  (* ---- XSD 1.1 & RDF Datatype Semantics ---- *)

  fun xsdLocalName (dt : string) : string option =
    if String.isPrefix RdfVocab.nsXsd dt then
      SOME (String.extract (dt, String.size RdfVocab.nsXsd, NONE))
    else NONE

  fun literalToAtomic ({lex, datatypeIri, lang, dir} : literal) : XdmAtomic.atomic option =
    if Option.isSome lang orelse Option.isSome dir then NONE
    else
      case xsdLocalName datatypeIri of
        NONE => NONE
      | SOME loc =>
          (case XdmAtomic.builtinFromName loc of
             NONE => NONE
           | SOME bt => (SOME (XdmAtomic.parseLexical (bt, lex)) handle XdmAtomic.CastError _ => NONE))

  fun isWellTypedLiteral (lit as {lex, datatypeIri, lang, dir} : literal) : bool =
    if datatypeIri = RdfVocab.rdfLangString then
      (case (lang, dir) of (SOME tg, NONE) => Bcp47.isValid tg | _ => false)
    else if datatypeIri = RdfVocab.rdfDirLangString then
      (case (lang, dir) of (SOME tg, SOME _) => Bcp47.isValid tg | _ => false)
    else if Option.isSome lang orelse Option.isSome dir then false
    else if datatypeIri = RdfVocab.rdfJson then
      ((ignore (Json.decode lex); true) handle JsonPos.JsonError _ => false)
    else if datatypeIri = RdfVocab.rdfXmlLiteral then
      ((ignore (Xml.parseFragment XmlConfig.default lex); true) handle XmlPos.XmlError _ => false)
    else if datatypeIri = RdfVocab.rdfHtml then true
    else
      case xsdLocalName datatypeIri of
        NONE => isValidIri datatypeIri
      | SOME loc =>
          if XsdDatatypes.isKnownType loc then
            (case XsdDatatypes.validate {xsd1_0 = false, typeName = loc, params = [], context = XsdDatatypes.emptyContext} lex of
               Xsd.Ok () => true
             | Xsd.Err _ => false)
          else Option.isSome (literalToAtomic lit)

  fun canonicalizeLiteral (lit as {lex, datatypeIri, lang, dir} : literal) : literal =
    if datatypeIri = RdfVocab.rdfLangString then
      {lex = lex, datatypeIri = datatypeIri, lang = Option.map Bcp47.toLower lang, dir = NONE}
    else if datatypeIri = RdfVocab.rdfDirLangString then
      {lex = lex, datatypeIri = datatypeIri, lang = Option.map Bcp47.toLower lang, dir = dir}
    else if datatypeIri = RdfVocab.rdfJson then
      ({lex = Json.encodeCanonical (Json.decode lex), datatypeIri = datatypeIri, lang = NONE, dir = NONE}
       handle _ => lit)
    else
      case literalToAtomic lit of
        SOME a => {lex = XdmAtomic.canonicalString a, datatypeIri = datatypeIri, lang = NONE, dir = NONE}
      | NONE => lit

  fun literalValueEqual (l1 : literal, l2 : literal) : bool =
    if #datatypeIri l1 = RdfVocab.rdfLangString andalso #datatypeIri l2 = RdfVocab.rdfLangString then
      #lex l1 = #lex l2
      andalso Option.map Bcp47.toLower (#lang l1) = Option.map Bcp47.toLower (#lang l2)
    else if #datatypeIri l1 = RdfVocab.rdfDirLangString andalso #datatypeIri l2 = RdfVocab.rdfDirLangString then
      #lex l1 = #lex l2
      andalso Option.map Bcp47.toLower (#lang l1) = Option.map Bcp47.toLower (#lang l2)
      andalso #dir l1 = #dir l2
    else if #datatypeIri l1 = RdfVocab.rdfJson andalso #datatypeIri l2 = RdfVocab.rdfJson then
      ((Json.encodeCanonical (Json.decode (#lex l1)) = Json.encodeCanonical (Json.decode (#lex l2)))
       handle _ => #lex l1 = #lex l2)
    else
      case (literalToAtomic l1, literalToAtomic l2) of
        (SOME a1, SOME a2) =>
          (case XdmAtomic.compareNumericExact (a1, a2) of
             SOME EQUAL => true
           | SOME _ => false
           | NONE => XdmAtomic.sameKey (a1, a2))
      | _ =>
          #datatypeIri l1 = #datatypeIri l2
          andalso #lex l1 = #lex l2
          andalso Option.map Bcp47.toLower (#lang l1) = Option.map Bcp47.toLower (#lang l2)
          andalso #dir l1 = #dir l2

  fun sameTerm (t1 : term, t2 : term) : bool =
    case (t1, t2) of
      (Iri a, Iri b) => a = b
    | (Blank a, Blank b) => a = b
    | (Literal a, Literal b) =>
        #lex a = #lex b
        andalso #datatypeIri a = #datatypeIri b
        andalso Option.map Bcp47.toLower (#lang a) = Option.map Bcp47.toLower (#lang b)
        andalso #dir a = #dir b
    | (TripleTerm (s1, p1, o1), TripleTerm (s2, p2, o2)) =>
        sameTerm (s1, s2) andalso sameTerm (p1, p2) andalso sameTerm (o1, o2)
    | _ => false

  (* ---- Deterministic Total Ordering ---- *)

  fun cmpOpt _ (NONE, NONE) = EQUAL
    | cmpOpt _ (NONE, SOME _) = LESS
    | cmpOpt _ (SOME _, NONE) = GREATER
    | cmpOpt cmp (SOME a, SOME b) = cmp (a, b)

  fun cmpDir (Ltr, Ltr) = EQUAL
    | cmpDir (Ltr, Rtl) = LESS
    | cmpDir (Rtl, Ltr) = GREATER
    | cmpDir (Rtl, Rtl) = EQUAL

  fun compareTerm (t1 : term, t2 : term) : order =
    case (t1, t2) of
      (Iri a, Iri b) => String.compare (a, b)
    | (Iri _, _) => LESS
    | (_, Iri _) => GREATER
    | (Blank a, Blank b) => String.compare (a, b)
    | (Blank _, _) => LESS
    | (_, Blank _) => GREATER
    | (Literal a, Literal b) =>
        (case String.compare (#lex a, #lex b) of
           EQUAL =>
             (case String.compare (#datatypeIri a, #datatypeIri b) of
                EQUAL =>
                  (case cmpOpt String.compare (Option.map Bcp47.toLower (#lang a), Option.map Bcp47.toLower (#lang b)) of
                     EQUAL => cmpOpt cmpDir (#dir a, #dir b)
                   | ord => ord)
              | ord => ord)
         | ord => ord)
    | (Literal _, _) => LESS
    | (_, Literal _) => GREATER
    | (TripleTerm (s1, p1, o1), TripleTerm (s2, p2, o2)) =>
        (case compareTerm (s1, s2) of
           EQUAL =>
             (case compareTerm (p1, p2) of
                EQUAL => compareTerm (o1, o2)
              | ord => ord)
         | ord => ord)

  fun compareTriple (a : triple, b : triple) : order =
    case compareTerm (#s a, #s b) of
      EQUAL =>
        (case compareTerm (#p a, #p b) of
           EQUAL => compareTerm (#obj a, #obj b)
         | ord => ord)
    | ord => ord

  fun compareGraphName (g1 : graph_name, g2 : graph_name) : order =
    case (g1, g2) of
      (DefaultGraph, DefaultGraph) => EQUAL
    | (DefaultGraph, NamedGraph _) => LESS
    | (NamedGraph _, DefaultGraph) => GREATER
    | (NamedGraph a, NamedGraph b) => compareTerm (a, b)

  fun compareQuad (a : quad, b : quad) : order =
    case compareGraphName (#g a, #g b) of
      EQUAL => compareTriple ({s = #s a, p = #p a, obj = #obj a}, {s = #s b, p = #p b, obj = #obj b})
    | ord => ord

  (* ---- Skolemization ---- *)

  fun skolemPrefix baseOrigin =
    let
      val n = String.size baseOrigin
      val clean = if n > 0 andalso String.sub (baseOrigin, n - 1) = #"/" then String.substring (baseOrigin, 0, n - 1) else baseOrigin
    in clean ^ "/.well-known/genid/" end

  fun skolemizeTerm {baseOrigin : string} (t : term) : term =
    let val pfx = skolemPrefix baseOrigin
        fun go (Blank id) = Iri (pfx ^ Uri.encodeForUri id)
          | go (TripleTerm (s, p, obj)) = TripleTerm (go s, go p, go obj)
          | go x = x
    in go t end

  fun deskolemizeTerm {baseOrigin : string} (t : term) : term =
    let val pfx = skolemPrefix baseOrigin
        val pn = String.size pfx
        fun go (Iri u) =
              if String.isPrefix pfx u then
                let val rest = String.extract (u, pn, NONE)
                in Blank (Option.getOpt (Uri.percentDecode rest, rest)) end
              else Iri u
          | go (TripleTerm (s, p, obj)) = TripleTerm (go s, go p, go obj)
          | go x = x
    in go t end

  fun isIri (Iri _) = true | isIri _ = false
  fun isBlank (Blank _) = true | isBlank _ = false
  fun isLiteral (Literal _) = true | isLiteral _ = false
  fun isTripleTerm (TripleTerm _) = true | isTripleTerm _ = false

  fun lexicalForm (Iri s) = s
    | lexicalForm (Blank s) = s
    | lexicalForm (Literal {lex, ...}) = lex
    | lexicalForm (TripleTerm _) = ""
end
