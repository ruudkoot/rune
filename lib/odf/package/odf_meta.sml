(* ODF Part 3 section 4 Metadata (meta.xml) and Part 2 section 3.6 manifest.rdf
   codecs (docs/plans/lib/odf.md, M2).

   Implements: ODF_META *)
structure OdfMeta :> ODF_META =
struct
  datatype user_value =
      UserString of string
    | UserFloat of real
    | UserDate of DateTime.instant
    | UserTime of DateTime.duration
    | UserBool of bool

  type user_defined = {name : string, value : user_value}

  type statistics = {
    tableCount : int option,
    imageCount : int option,
    objectCount : int option,
    pageCount : int option,
    paragraphCount : int option,
    wordCount : int option,
    characterCount : int option,
    cellCount : int option
  }

  type metadata = {
    generator : string option,
    title : string option,
    description : string option,
    subject : string option,
    keywords : string list,
    initialCreator : string option,
    creator : string option,
    printedBy : string option,
    creationDate : DateTime.instant option,
    date : DateTime.instant option,
    printDate : DateTime.instant option,
    language : string option,
    editingCycles : int option,
    editingDuration : DateTime.duration option,
    templateHref : string option,
    statistics : statistics option,
    userDefined : user_defined list
  }

  val emptyMeta : metadata = {
    generator = NONE, title = NONE, description = NONE, subject = NONE,
    keywords = [], initialCreator = NONE, creator = NONE, printedBy = NONE,
    creationDate = NONE, date = NONE, printDate = NONE, language = NONE,
    editingCycles = NONE, editingDuration = NONE, templateHref = NONE,
    statistics = NONE, userDefined = []
  }

  fun parseInstantOpt (s : string) : DateTime.instant option =
    let
      val t = Ascii.trim s
      val withZ =
        if String.isSuffix "Z" t orelse String.isSuffix "z" t
           orelse (size t > 19 andalso (String.sub (t, size t - 6) = #"+" orelse String.sub (t, size t - 6) = #"-"))
        then t else t ^ "Z"
    in
      SOME (CalendarFormat.fromRfc3339
              {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable}
              withZ)
      handle _ => NONE
    end

  fun parseStrictIntOpt (s : string) : int option =
    let
      val t = Ascii.trim s
      val n = String.size t
    in
      if n = 0 orelse n > 24 then NONE
      else
        let
          val (neg, start) =
            if String.sub (t, 0) = #"-" then (true, 1)
            else if String.sub (t, 0) = #"+" then (false, 1)
            else (false, 0)
          val digits = String.extract (t, start, NONE)
        in
          if String.size digits = 0 orelse not (CharVector.all Char.isDigit digits) then NONE
          else
            let val sml = if neg then "~" ^ digits else digits
            in Int.fromString sml handle Overflow => NONE end
        end
    end

  fun parseStrictFloatOpt (s : string) : real option =
    let val t = Ascii.trim s
    in
      if String.size t = 0 then NONE
      else Option.map #value (OdfUnit.parseLength (t ^ "pt"))
    end

  fun childText (el : Xml.element, ns : string, loc : string) : string option =
    Option.map Xml.textContent (Xml.findChild (el, {uri = SOME ns, localName = loc}))

  fun attrInt (el : Xml.element, ns : string, loc : string) : int option =
    Option.mapPartial parseStrictIntOpt (Xml.attrValQ (el, {uri = SOME ns, localName = loc}))

  fun parseMetaElement (metaEl : Xml.element) : metadata =
    let
      val keywords =
        List.map Xml.textContent (Xml.findChildren (metaEl, {uri = SOME OdfNs.nsMeta, localName = "keyword"}))
      val statOpt =
        Option.map (fn se => {
          tableCount = attrInt (se, OdfNs.nsMeta, "table-count"),
          imageCount = attrInt (se, OdfNs.nsMeta, "image-count"),
          objectCount = attrInt (se, OdfNs.nsMeta, "object-count"),
          pageCount = attrInt (se, OdfNs.nsMeta, "page-count"),
          paragraphCount = attrInt (se, OdfNs.nsMeta, "paragraph-count"),
          wordCount = attrInt (se, OdfNs.nsMeta, "word-count"),
          characterCount = attrInt (se, OdfNs.nsMeta, "character-count"),
          cellCount = attrInt (se, OdfNs.nsMeta, "cell-count")
        }) (Xml.findChild (metaEl, {uri = SOME OdfNs.nsMeta, localName = "document-statistic"}))
      val tplHref =
        Option.mapPartial (fn te => Xml.attrValQ (te, {uri = SOME OdfNs.nsXlink, localName = "href"}))
          (Xml.findChild (metaEl, {uri = SOME OdfNs.nsMeta, localName = "template"}))
      val userDefs =
        List.mapPartial (fn ue =>
          case Xml.attrValQ (ue, {uri = SOME OdfNs.nsMeta, localName = "name"}) of
            NONE => NONE
          | SOME nm =>
              let
                val txt = Xml.textContent ue
                val ty = Option.getOpt (Xml.attrValQ (ue, {uri = SOME OdfNs.nsMeta, localName = "value-type"}), "string")
                val v =
                  case ty of
                    "float" =>
                      (case parseStrictFloatOpt txt of
                         SOME r => UserFloat r | NONE => UserString txt)
                  | "boolean" => UserBool (Ascii.trim txt = "true")
                  | "date" => (case parseInstantOpt txt of SOME i => UserDate i | NONE => UserString txt)
                  | "time" => (case OdfUnit.parseIsoDuration txt of SOME d => UserTime d | NONE => UserString txt)
                  | _ => UserString txt
              in SOME {name = nm, value = v} end)
          (Xml.findChildren (metaEl, {uri = SOME OdfNs.nsMeta, localName = "user-defined"}))
    in
      {
        generator = childText (metaEl, OdfNs.nsMeta, "generator"),
        title = childText (metaEl, OdfNs.nsDc, "title"),
        description = childText (metaEl, OdfNs.nsDc, "description"),
        subject = childText (metaEl, OdfNs.nsDc, "subject"),
        keywords = keywords,
        initialCreator = childText (metaEl, OdfNs.nsMeta, "initial-creator"),
        creator = childText (metaEl, OdfNs.nsDc, "creator"),
        printedBy = childText (metaEl, OdfNs.nsMeta, "printed-by"),
        creationDate = Option.mapPartial parseInstantOpt (childText (metaEl, OdfNs.nsMeta, "creation-date")),
        date = Option.mapPartial parseInstantOpt (childText (metaEl, OdfNs.nsDc, "date")),
        printDate = Option.mapPartial parseInstantOpt (childText (metaEl, OdfNs.nsMeta, "print-date")),
        language = childText (metaEl, OdfNs.nsDc, "language"),
        editingCycles = Option.mapPartial parseStrictIntOpt (childText (metaEl, OdfNs.nsMeta, "editing-cycles")),
        editingDuration = Option.mapPartial OdfUnit.parseIsoDuration (childText (metaEl, OdfNs.nsMeta, "editing-duration")),
        templateHref = tplHref,
        statistics = statOpt,
        userDefined = userDefs
      }
    end

  fun parseMeta (doc : Xml.document) : metadata =
    let val root = #root doc
    in
      if #uri (#name root) = SOME OdfNs.nsOffice andalso #localName (#name root) = "meta" then
        parseMetaElement root
      else
        case Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "meta"}) of
          SOME me => parseMetaElement me
        | NONE => emptyMeta
    end

  fun buildMetaElement (m : metadata) : Xml.element =
    let
      val office = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val meta = XmlBuild.ns {prefix = SOME "meta", uri = OdfNs.nsMeta}
      val dc = XmlBuild.ns {prefix = SOME "dc", uri = OdfNs.nsDc}
      val xlink = XmlBuild.ns {prefix = SOME "xlink", uri = OdfNs.nsXlink}
      fun optEl (nsH, loc, optS) =
        case optS of NONE => [] | SOME s => [#node nsH loc [] [XmlBuild.txt s]]
      fun optInst (nsH, loc, optI) =
        case optI of NONE => [] | SOME inst => [#node nsH loc [] [XmlBuild.txt (CalendarFormat.toRfc3339Utc inst)]]
      val kwNodes = List.map (fn k => #node meta "keyword" [] [XmlBuild.txt k]) (#keywords m)
      val tplNodes =
        case #templateHref m of
          NONE => []
        | SOME href => [#node meta "template" [#attr xlink ("href", href), #attr xlink ("type", "simple")] []]
      val statNodes =
        case #statistics m of
          NONE => []
        | SOME st =>
            let
              fun optA (k, optN) = case optN of NONE => [] | SOME n => [#attr meta (k, Int.toString n)]
              val attrs =
                optA ("table-count", #tableCount st) @ optA ("image-count", #imageCount st) @
                optA ("object-count", #objectCount st) @ optA ("page-count", #pageCount st) @
                optA ("paragraph-count", #paragraphCount st) @ optA ("word-count", #wordCount st) @
                optA ("character-count", #characterCount st) @ optA ("cell-count", #cellCount st)
            in if null attrs then [] else [#node meta "document-statistic" attrs []] end
      val udNodes =
        List.map (fn {name, value} =>
          let
            val (ty, txt) =
              case value of
                UserString s => ("string", s)
              | UserFloat r => ("float", OdfUnit.formatReal r)
              | UserDate inst => ("date", CalendarFormat.toRfc3339Utc inst)
              | UserTime dur => ("time", OdfUnit.formatIsoDuration dur)
              | UserBool b => ("boolean", if b then "true" else "false")
          in
            #node meta "user-defined" [#attr meta ("name", name), #attr meta ("value-type", ty)] [XmlBuild.txt txt]
          end) (#userDefined m)
      val children =
        optEl (meta, "generator", #generator m) @
        optEl (dc, "title", #title m) @
        optEl (dc, "description", #description m) @
        optEl (dc, "subject", #subject m) @
        kwNodes @
        optEl (meta, "initial-creator", #initialCreator m) @
        optEl (dc, "creator", #creator m) @
        optEl (meta, "printed-by", #printedBy m) @
        optInst (meta, "creation-date", #creationDate m) @
        optInst (dc, "date", #date m) @
        optInst (meta, "print-date", #printDate m) @
        optEl (dc, "language", #language m) @
        optEl (meta, "editing-cycles", Option.map Int.toString (#editingCycles m)) @
        optEl (meta, "editing-duration", Option.map OdfUnit.formatIsoDuration (#editingDuration m)) @
        tplNodes @ statNodes @ udNodes
    in
      #el office "meta" [] children
    end

  fun writeMeta (ver : OdfNs.odf_version) (m : metadata) : Xml.document =
    let
      val office = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val meta = XmlBuild.ns {prefix = SOME "meta", uri = OdfNs.nsMeta}
      val dc = XmlBuild.ns {prefix = SOME "dc", uri = OdfNs.nsDc}
      val xlink = XmlBuild.ns {prefix = SOME "xlink", uri = OdfNs.nsXlink}
      val root =
        #el office "document-meta"
          [#decl office, #decl meta, #decl dc, #decl xlink,
           #attr office ("version", OdfNs.versionToString ver)]
          [Xml.Element (buildMetaElement m)]
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
        baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
      }
    end

  (* ---- manifest.rdf & RDFa (ODF Part 2 section 3.6 & Part 3, delegated onto lib/rdf) ---- *)

  type rdf_part = {
    path : string,
    rdfType : string,
    about : string option
  }

  val odfRdfBase = "urn:odf:package/"

  fun parseRdfMetadata (doc : Xml.document) : RdfGraph.graph =
    RdfXml.parseXml {baseIri = SOME odfRdfBase, profile = RdfTerm.Rdf1_2, limits = RdfLimits.defaults} doc

  fun writeRdfMetadata (g : RdfGraph.graph) : Xml.document =
    RdfXml.toXml {
      baseIri = NONE,
      prefixes = ("pkg", OdfNs.nsPkg) :: ("odf", OdfNs.nsOdfRdf) :: RdfVocab.standardPrefixes
    } g

  fun extractRdfa {baseIri : string} (doc : Xml.document) : RdfGraph.graph =
    RdfRdfa.extractXml {baseIri = baseIri, defaultVocab = NONE, limits = RdfLimits.defaults} doc

  fun parseManifestRdf (doc : Xml.document) : rdf_part list =
    let
      val g = parseRdfMetadata doc
      val pPath = RdfTerm.Iri (OdfNs.nsPkg ^ "path")
      val pType = RdfTerm.Iri RdfVocab.rdfType
      val pathTriples = RdfGraph.match g {s = NONE, p = SOME pPath, obj = NONE}
      fun stripBase (RdfTerm.Iri u) =
            if String.isPrefix odfRdfBase u then SOME (String.extract (u, String.size odfRdfBase, NONE))
            else SOME u
        | stripBase _ = NONE
    in
      List.map (fn {s, obj, ...} =>
        let
          val pathStr = RdfTerm.lexicalForm obj
          val tys = List.mapPartial (fn RdfTerm.Iri u => SOME u | _ => NONE) (RdfGraph.objectsOf (g, s, pType))
          val nonGeneric = List.find (fn u => u <> OdfNs.nsPkg ^ "MetadataFile" andalso u <> OdfNs.nsPkg ^ "File" andalso u <> OdfNs.nsPkg ^ "Document") tys
          val rdfTy =
            case nonGeneric of
              SOME u => u
            | NONE => (case tys of u :: _ => u | [] => OdfNs.nsPkg ^ "MetadataFile")
        in
          {path = pathStr, rdfType = rdfTy, about = stripBase s}
        end) pathTriples
    end

  fun writeManifestRdf (parts : rdf_part list) : Xml.document =
    let
      val rdf = XmlBuild.ns {prefix = SOME "rdf", uri = OdfNs.nsRdf}
      val pkg = XmlBuild.ns {prefix = SOME "pkg", uri = OdfNs.nsPkg}
      val partNodes =
        List.map (fn {path, rdfType, about} =>
          let
            val aboutA = case about of SOME a => [#attr rdf ("about", a)] | NONE => [#attr rdf ("about", path)]
          in
            #node pkg "hasPart" [] [
              #node pkg "MetadataFile" (aboutA @ [#attr pkg ("path", path)]) [
                #node rdf "type" [#attr rdf ("resource", rdfType)] []
              ]
            ]
          end) parts
      val root =
        #el rdf "RDF" [#decl rdf, #decl pkg] [
          #node pkg "Document" [#attr rdf ("about", "")] partNodes
        ]
    in
      {
        version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
        baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
      }
    end
end
