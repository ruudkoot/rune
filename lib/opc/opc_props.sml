(* ISO/IEC 29500-2 section 11 Core, Extended/App, and Custom Properties
   (docs/plans/lib/ooxml.md, M2).

   Implements: OPC_PROPS *)
structure OpcProps :> OPC_PROPS =
struct
  val nsCp = "http://schemas.openxmlformats.org/package/2006/metadata/core-properties"
  val nsDc = "http://purl.org/dc/elements/1.1/"
  val nsDcterms = "http://purl.org/dc/terms/"
  val nsXsi = "http://www.w3.org/2001/XMLSchema-instance"
  val nsApp = "http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"
  val nsCustom = "http://schemas.openxmlformats.org/officeDocument/2006/custom-properties"
  val nsVt = "http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes"

  val defaultCustomFmtid = "{D5CDD505-2E9C-101B-9397-08002B2CF9AE}"

  type core_properties = {
    category : string option,
    contentStatus : string option,
    created : DateTime.instant option,
    creator : string option,
    description : string option,
    identifier : string option,
    keywords : string option,
    language : string option,
    lastModifiedBy : string option,
    lastPrinted : DateTime.instant option,
    modified : DateTime.instant option,
    revision : string option,
    subject : string option,
    title : string option,
    version : string option
  }

  val emptyCore : core_properties = {
    category = NONE, contentStatus = NONE, created = NONE, creator = NONE,
    description = NONE, identifier = NONE, keywords = NONE, language = NONE,
    lastModifiedBy = NONE, lastPrinted = NONE, modified = NONE, revision = NONE,
    subject = NONE, title = NONE, version = NONE
  }

  type app_properties = {
    application : string option,
    appVersion : string option,
    company : string option,
    manager : string option,
    template : string option,
    totalTime : int option,
    pages : int option,
    words : int option,
    characters : int option,
    charactersWithSpaces : int option,
    lines : int option,
    paragraphs : int option,
    slides : int option,
    notes : int option,
    hiddenSlides : int option,
    docSecurity : int option,
    extraElements : Xml.element list
  }

  val emptyApp : app_properties = {
    application = NONE, appVersion = NONE, company = NONE, manager = NONE,
    template = NONE, totalTime = NONE, pages = NONE, words = NONE,
    characters = NONE, charactersWithSpaces = NONE, lines = NONE,
    paragraphs = NONE, slides = NONE, notes = NONE, hiddenSlides = NONE,
    docSecurity = NONE, extraElements = []
  }

  datatype variant =
      VtEmpty
    | VtNull
    | VtLpwstr of string
    | VtBstr of string
    | VtBool of bool
    | VtI1 of int
    | VtI2 of int
    | VtI4 of IntInf.int
    | VtI8 of IntInf.int
    | VtUi1 of int
    | VtUi2 of int
    | VtUi4 of IntInf.int
    | VtUi8 of IntInf.int
    | VtR4 of real
    | VtR8 of real
    | VtDecimal of string
    | VtFiletime of DateTime.instant
    | VtBlob of Word8Vector.vector
    | VtClsid of string
    | VtVector of variant list
    | VtOther of Xml.element

  type custom_property = {
    fmtid : string,
    pid : int,
    name : string,
    value : variant
  }

  fun parseW3cInstant (s : string) : DateTime.instant option =
    let val trimmed = Ascii.trim s
    in
      SOME (CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} trimmed)
      handle _ =>
        (SOME (DateTime.instantFromUtcPlain (CalendarFormat.fromIsoPlain DateTime.RejectLeapSecond trimmed))
         handle _ =>
           (SOME (DateTime.instantFromUtcPlain (DateTime.makePlain (CalendarFormat.fromIsoDate trimmed, TimeOfDay.midnight)))
            handle _ => NONE))
    end

  fun formatW3cInstant (inst : DateTime.instant) : string =
    CalendarFormat.toRfc3339Utc inst

  fun formatAsciiInt (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n))
    else Int.toString n

  fun formatAsciiIntInf (n : IntInf.int) : string =
    if IntInf.< (n, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ n)
    else IntInf.toString n

  fun isAsciiIntStr (s : string) : bool =
    let val n = String.size s
    in
      if n = 0 then false
      else
        let
          val start = if String.sub (s, 0) = #"-" orelse String.sub (s, 0) = #"+" then 1 else 0
        in
          start < n andalso
          let
            fun lp i =
              if i >= n then true
              else
                let val c = String.sub (s, i)
                in c >= #"0" andalso c <= #"9" andalso lp (i + 1) end
          in lp start end
        end
    end

  fun parseAsciiInt (s : string) : int option =
    let val t = Ascii.trim s
    in
      if not (isAsciiIntStr t) then NONE
      else
        (if String.sub (t, 0) = #"-" then
           Int.fromString ("~" ^ String.extract (t, 1, NONE))
         else Int.fromString t)
        handle Overflow => NONE
    end

  fun parseAsciiIntInf (s : string) : IntInf.int option =
    let val t = Ascii.trim s
    in
      if not (isAsciiIntStr t) then NONE
      else if String.sub (t, 0) = #"-" then
        IntInf.fromString ("~" ^ String.extract (t, 1, NONE))
      else IntInf.fromString t
    end

  fun parseAsciiReal (s : string) : real option =
    let
      val t = Ascii.trim s
      val sml = String.map (fn #"-" => #"~" | c => c) t
    in
      Real.fromString sml handle Overflow => NONE
    end

  fun formatAsciiReal (r : real) : string =
    String.map (fn #"~" => #"-" | c => c) (Real.fmt (StringCvt.GEN (SOME 15)) r)

  fun makeXmlDoc (root : Xml.element) : Xml.document = {
    version = XmlName.V1_0,
    encoding = SOME "UTF-8",
    standalone = SOME true,
    baseUri = NONE,
    prolog = [],
    doctype = NONE,
    root = root,
    epilog = []
  }

  fun parseCore (doc : Xml.document) : core_properties =
    let
      val root = #root doc
      fun getText (uri, loc) =
        case Xml.findChild (root, {uri = SOME uri, localName = loc}) of
          NONE => NONE
        | SOME e => SOME (Xml.textContent e)
      fun getInst (uri, loc) =
        case getText (uri, loc) of
          NONE => NONE
        | SOME s => parseW3cInstant s
    in
      {
        category = getText (nsCp, "category"),
        contentStatus = getText (nsCp, "contentStatus"),
        created = getInst (nsDcterms, "created"),
        creator = getText (nsDc, "creator"),
        description = getText (nsDc, "description"),
        identifier = getText (nsDc, "identifier"),
        keywords = getText (nsCp, "keywords"),
        language = getText (nsDc, "language"),
        lastModifiedBy = getText (nsCp, "lastModifiedBy"),
        lastPrinted = getInst (nsCp, "lastPrinted"),
        modified = getInst (nsDcterms, "modified"),
        revision = getText (nsCp, "revision"),
        subject = getText (nsDc, "subject"),
        title = getText (nsDc, "title"),
        version = getText (nsCp, "version")
      }
    end

  fun writeCore (p : core_properties) : Xml.document =
    let
      val cp = XmlBuild.ns {prefix = SOME "cp", uri = nsCp}
      val dc = XmlBuild.ns {prefix = SOME "dc", uri = nsDc}
      val dcterms = XmlBuild.ns {prefix = SOME "dcterms", uri = nsDcterms}
      val xsi = XmlBuild.ns {prefix = SOME "xsi", uri = nsXsi}
      val childrenRev = ref ([] : Xml.node list)
      fun addOpt (nsObj : {node : string -> XmlBuild.attr_item list -> Xml.node list -> Xml.node,
                           decl : XmlBuild.attr_item, qname : string -> XmlName.qname,
                           el : string -> XmlBuild.attr_item list -> Xml.node list -> Xml.element,
                           attr : string * string -> XmlBuild.attr_item},
                  loc, vOpt) =
        case vOpt of
          NONE => ()
        | SOME v => childrenRev := #node nsObj loc [] [XmlBuild.txt v] :: !childrenRev
      fun addW3c (nsObj : {node : string -> XmlBuild.attr_item list -> Xml.node list -> Xml.node,
                           decl : XmlBuild.attr_item, qname : string -> XmlName.qname,
                           el : string -> XmlBuild.attr_item list -> Xml.node list -> Xml.element,
                           attr : string * string -> XmlBuild.attr_item},
                  loc, withXsi, instOpt) =
        case instOpt of
          NONE => ()
        | SOME inst =>
            let val attrs = if withXsi then [#attr xsi ("type", "dcterms:W3CDTF")] else []
            in childrenRev := #node nsObj loc attrs [XmlBuild.txt (formatW3cInstant inst)] :: !childrenRev end
      val () = addOpt (dc, "title", #title p)
      val () = addOpt (dc, "subject", #subject p)
      val () = addOpt (dc, "creator", #creator p)
      val () = addOpt (cp, "keywords", #keywords p)
      val () = addOpt (dc, "description", #description p)
      val () = addOpt (cp, "lastModifiedBy", #lastModifiedBy p)
      val () = addOpt (cp, "revision", #revision p)
      val () = addW3c (cp, "lastPrinted", false, #lastPrinted p)
      val () = addW3c (dcterms, "created", true, #created p)
      val () = addW3c (dcterms, "modified", true, #modified p)
      val () = addOpt (cp, "category", #category p)
      val () = addOpt (cp, "contentStatus", #contentStatus p)
      val () = addOpt (dc, "identifier", #identifier p)
      val () = addOpt (dc, "language", #language p)
      val () = addOpt (cp, "version", #version p)
      val root =
        #el cp "coreProperties" [#decl cp, #decl dc, #decl dcterms, #decl xsi] (List.rev (!childrenRev))
    in
      makeXmlDoc root
    end

  fun parseApp (doc : Xml.document) : app_properties =
    let
      val root = #root doc
      val appRef = ref (NONE : string option)
      val verRef = ref (NONE : string option)
      val compRef = ref (NONE : string option)
      val mgrRef = ref (NONE : string option)
      val tplRef = ref (NONE : string option)
      val timeRef = ref (NONE : int option)
      val pagesRef = ref (NONE : int option)
      val wordsRef = ref (NONE : int option)
      val charsRef = ref (NONE : int option)
      val charsSpRef = ref (NONE : int option)
      val linesRef = ref (NONE : int option)
      val parasRef = ref (NONE : int option)
      val slidesRef = ref (NONE : int option)
      val notesRef = ref (NONE : int option)
      val hiddenRef = ref (NONE : int option)
      val secRef = ref (NONE : int option)
      val extraRev = ref ([] : Xml.element list)
      val () =
        List.app
          (fn ch =>
            let val txt = Xml.textContent ch
            in
              case #localName (#name ch) of
                "Application" => appRef := SOME txt
              | "AppVersion" => verRef := SOME txt
              | "Company" => compRef := SOME txt
              | "Manager" => mgrRef := SOME txt
              | "Template" => tplRef := SOME txt
              | "TotalTime" => timeRef := parseAsciiInt txt
              | "Pages" => pagesRef := parseAsciiInt txt
              | "Words" => wordsRef := parseAsciiInt txt
              | "Characters" => charsRef := parseAsciiInt txt
              | "CharactersWithSpaces" => charsSpRef := parseAsciiInt txt
              | "Lines" => linesRef := parseAsciiInt txt
              | "Paragraphs" => parasRef := parseAsciiInt txt
              | "Slides" => slidesRef := parseAsciiInt txt
              | "Notes" => notesRef := parseAsciiInt txt
              | "HiddenSlides" => hiddenRef := parseAsciiInt txt
              | "DocSecurity" => secRef := parseAsciiInt txt
              | _ => extraRev := ch :: !extraRev
            end)
          (Xml.childElements root)
    in
      {
        application = !appRef, appVersion = !verRef, company = !compRef,
        manager = !mgrRef, template = !tplRef, totalTime = !timeRef,
        pages = !pagesRef, words = !wordsRef, characters = !charsRef,
        charactersWithSpaces = !charsSpRef, lines = !linesRef,
        paragraphs = !parasRef, slides = !slidesRef, notes = !notesRef,
        hiddenSlides = !hiddenRef, docSecurity = !secRef,
        extraElements = List.rev (!extraRev)
      }
    end

  fun writeApp (p : app_properties) : Xml.document =
    let
      val ap = XmlBuild.ns {prefix = NONE, uri = nsApp}
      val vt = XmlBuild.ns {prefix = SOME "vt", uri = nsVt}
      val childrenRev = ref ([] : Xml.node list)
      fun addStr (loc, SOME v) = childrenRev := #node ap loc [] [XmlBuild.txt v] :: !childrenRev
        | addStr (_, NONE) = ()
      fun addInt (loc, SOME n) = childrenRev := #node ap loc [] [XmlBuild.txt (formatAsciiInt n)] :: !childrenRev
        | addInt (_, NONE) = ()
      val () = addStr ("Template", #template p)
      val () = addInt ("TotalTime", #totalTime p)
      val () = addInt ("Pages", #pages p)
      val () = addInt ("Words", #words p)
      val () = addInt ("Characters", #characters p)
      val () = addStr ("Application", #application p)
      val () = addInt ("DocSecurity", #docSecurity p)
      val () = addInt ("Lines", #lines p)
      val () = addInt ("Paragraphs", #paragraphs p)
      val () = addInt ("Slides", #slides p)
      val () = addInt ("Notes", #notes p)
      val () = addInt ("HiddenSlides", #hiddenSlides p)
      val () = addStr ("Manager", #manager p)
      val () = addStr ("Company", #company p)
      val () = addInt ("CharactersWithSpaces", #charactersWithSpaces p)
      val () = addStr ("AppVersion", #appVersion p)
      val () = List.app (fn e => childrenRev := Xml.Element e :: !childrenRev) (#extraElements p)
      val root = #el ap "Properties" [#decl ap, #decl vt] (List.rev (!childrenRev))
    in
      makeXmlDoc root
    end

  fun parseVariant (e : Xml.element) : variant =
    let val txt = Xml.textContent e
    in
      case #localName (#name e) of
        "empty" => VtEmpty
      | "null" => VtNull
      | "lpwstr" => VtLpwstr txt
      | "bstr" => VtBstr txt
      | "bool" => VtBool (Ascii.toLower (Ascii.trim txt) = "true" orelse Ascii.trim txt = "1")
      | "i1" => (case parseAsciiInt txt of SOME n => VtI1 n | NONE => VtOther e)
      | "i2" => (case parseAsciiInt txt of SOME n => VtI2 n | NONE => VtOther e)
      | "i4" => (case parseAsciiIntInf txt of SOME n => VtI4 n | NONE => VtOther e)
      | "i8" => (case parseAsciiIntInf txt of SOME n => VtI8 n | NONE => VtOther e)
      | "ui1" => (case parseAsciiInt txt of SOME n => VtUi1 n | NONE => VtOther e)
      | "ui2" => (case parseAsciiInt txt of SOME n => VtUi2 n | NONE => VtOther e)
      | "ui4" => (case parseAsciiIntInf txt of SOME n => VtUi4 n | NONE => VtOther e)
      | "ui8" => (case parseAsciiIntInf txt of SOME n => VtUi8 n | NONE => VtOther e)
      | "r4" => (case parseAsciiReal txt of SOME r => VtR4 r | NONE => VtOther e)
      | "r8" => (case parseAsciiReal txt of SOME r => VtR8 r | NONE => VtOther e)
      | "decimal" => VtDecimal (Ascii.trim txt)
      | "filetime" => (case parseW3cInstant txt of SOME inst => VtFiletime inst | NONE => VtOther e)
      | "blob" =>
          let val cleaned = String.implode (List.filter (fn c => not (Char.isSpace c)) (String.explode txt))
          in case Base64.decode cleaned of SOME bv => VtBlob bv | NONE => VtOther e end
      | "clsid" => VtClsid (Ascii.trim txt)
      | "variant" => (case Xml.childElements e of [inner] => parseVariant inner | _ => VtOther e)
      | "vector" => VtVector (List.map parseVariant (Xml.childElements e))
      | _ => VtOther e
    end

  fun writeVariant (vt : {node : string -> XmlBuild.attr_item list -> Xml.node list -> Xml.node,
                          decl : XmlBuild.attr_item, qname : string -> XmlName.qname,
                          el : string -> XmlBuild.attr_item list -> Xml.node list -> Xml.element,
                          attr : string * string -> XmlBuild.attr_item}) (v : variant) : Xml.node =
    case v of
      VtEmpty => #node vt "empty" [] []
    | VtNull => #node vt "null" [] []
    | VtLpwstr s => #node vt "lpwstr" [] [XmlBuild.txt s]
    | VtBstr s => #node vt "bstr" [] [XmlBuild.txt s]
    | VtBool b => #node vt "bool" [] [XmlBuild.txt (if b then "true" else "false")]
    | VtI1 n => #node vt "i1" [] [XmlBuild.txt (formatAsciiInt n)]
    | VtI2 n => #node vt "i2" [] [XmlBuild.txt (formatAsciiInt n)]
    | VtI4 n => #node vt "i4" [] [XmlBuild.txt (formatAsciiIntInf n)]
    | VtI8 n => #node vt "i8" [] [XmlBuild.txt (formatAsciiIntInf n)]
    | VtUi1 n => #node vt "ui1" [] [XmlBuild.txt (formatAsciiInt n)]
    | VtUi2 n => #node vt "ui2" [] [XmlBuild.txt (formatAsciiInt n)]
    | VtUi4 n => #node vt "ui4" [] [XmlBuild.txt (formatAsciiIntInf n)]
    | VtUi8 n => #node vt "ui8" [] [XmlBuild.txt (formatAsciiIntInf n)]
    | VtR4 r => #node vt "r4" [] [XmlBuild.txt (formatAsciiReal r)]
    | VtR8 r => #node vt "r8" [] [XmlBuild.txt (formatAsciiReal r)]
    | VtDecimal s => #node vt "decimal" [] [XmlBuild.txt s]
    | VtFiletime inst => #node vt "filetime" [] [XmlBuild.txt (formatW3cInstant inst)]
    | VtBlob bv => #node vt "blob" [] [XmlBuild.txt (Base64.encode bv)]
    | VtClsid s => #node vt "clsid" [] [XmlBuild.txt s]
    | VtVector vs =>
        #node vt "vector"
          [XmlBuild.attr ("size", Int.toString (length vs)), XmlBuild.attr ("baseType", "variant")]
          (List.map (fn item => #node vt "variant" [] [writeVariant vt item]) vs)
    | VtOther e => Xml.Element e

  fun parseCustom (doc : Xml.document) : custom_property list =
    List.mapPartial
      (fn ch =>
        if #localName (#name ch) <> "property" then NONE
        else
          let
            val fmtid = Option.getOpt (Xml.attrVal (ch, "fmtid"), defaultCustomFmtid)
            val pid = Option.getOpt (Option.mapPartial parseAsciiInt (Xml.attrVal (ch, "pid")), 2)
            val name = Option.getOpt (Xml.attrVal (ch, "name"), "")
            val v =
              case Xml.childElements ch of
                ve :: _ => parseVariant ve
              | [] => VtEmpty
          in
            SOME {fmtid = fmtid, pid = pid, name = name, value = v}
          end)
      (Xml.childElements (#root doc))

  fun writeCustom (props : custom_property list) : Xml.document =
    let
      val cp = XmlBuild.ns {prefix = NONE, uri = nsCustom}
      val vt = XmlBuild.ns {prefix = SOME "vt", uri = nsVt}
      val nodes =
        List.map
          (fn {fmtid, pid, name, value} =>
            #node cp "property"
              [XmlBuild.attr ("fmtid", fmtid),
               XmlBuild.attr ("pid", formatAsciiInt pid),
               XmlBuild.attr ("name", name)]
              [writeVariant vt value])
          props
      val root = #el cp "Properties" [#decl cp, #decl vt] nodes
    in
      makeXmlDoc root
    end
end
