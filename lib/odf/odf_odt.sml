(* OASIS ODF Part 3 Text Documents (.odt/.ott/.fodt/.odm) reader, creator,
   and lossless surgical editor (docs/plans/lib/odf.md, M5-M6).

   Implements: ODF_ODT *)
structure OdfOdt :> ODF_ODT =
struct
  type table_cell = {
    text : string,
    colSpan : int,
    rowSpan : int,
    styleName : string option
  }

  datatype block =
      Heading of {level : int, text : string, styleName : string option}
    | Paragraph of {text : string, styleName : string option}
    | ListBlock of {items : string list, styleName : string option}
    | TableBlock of {name : string option, rows : table_cell list list}
    | SectionBlock of {name : string, blocks : block list}
    | OtherBlock of Xml.element

  type note = {
    id : string option,
    isEndnote : bool,
    citation : string option,
    text : string
  }

  type annotation = {
    creator : string option,
    date : string option,
    text : string
  }

  type tracked_change = {
    id : string,
    kind : string,
    creator : string option,
    date : string option
  }

  type document = {
    pkg : OdfPackage.package,
    ownsPkg : bool
  }

  type editor = {
    pkgEd : OdfPackage.editor,
    ownedPkg : OdfPackage.package option,
    ownsEd : bool,
    version : OdfNs.odf_version,
    contentDoc : Xml.document ref,
    stylesDoc : Xml.document option ref,
    stylesDirty : bool ref,
    pendingBodyRev : Xml.node list ref,
    usedPaths : StringSet.set ref,
    nextPicIdx : int ref,
    nextObjIdx : int ref
  }

  val maxWalkDepth = 256
  val maxBlockDepth = 128

  fun parseNonNegIntCapped (raw : string, maxVal : int) : int option =
    let
      val t = Ascii.trim raw
      val n = String.size t
      fun lp (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (t, i)
          in
            if not (Char.isDigit c) then NONE
            else
              let
                val d = Char.ord c - Char.ord #"0"
                val next =
                  if acc >= maxVal orelse d > maxVal orelse acc > (maxVal - d) div 10 then maxVal
                  else acc * 10 + d
              in lp (i + 1, next) end
          end
    in
      if n = 0 then NONE else lp (0, 0)
    end

  fun parsePosIntCapped (raw : string, maxVal : int) : int option =
    case parseNonNegIntCapped (raw, maxVal) of
      SOME n => if n >= 1 then SOME n else NONE
    | NONE => NONE

  (* ---- ODF Part 3 section 6.1.2 Whitespace Codec ---- *)

  fun isXmlWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun collapseWsRun (s : string, prevEndedSpace : bool) : string * bool =
    let
      val n = size s
      val buf = CharBuf.new n
      fun loop (i, inSp) =
        if i >= n then (CharBuf.toString buf, inSp)
        else
          let val c = String.sub (s, i)
          in
            if isXmlWs c then
              if inSp then loop (i + 1, true)
              else (CharBuf.pushChar (buf, #" "); loop (i + 1, true))
            else (CharBuf.pushChar (buf, c); loop (i + 1, false))
          end
    in loop (0, prevEndedSpace) end

  fun decodeWhitespaceNodes (nodes : Xml.node list) : string =
    let
      val buf = CharBuf.new 64
      val spaceBudget = ref 65536
      fun walk (depth : int, ns : Xml.node list, prevSp : bool) : bool =
        if depth >= maxWalkDepth then prevSp
        else
          case ns of
            [] => prevSp
          | Xml.Text s :: rest =>
              let val (c, endSp) = collapseWsRun (s, prevSp)
              in CharBuf.pushString (buf, c); walk (depth, rest, endSp) end
          | Xml.Element el :: rest =>
              let
                val uri = Option.getOpt (#uri (#name el), "")
                val loc = #localName (#name el)
              in
                if uri = OdfNs.nsText andalso loc = "s" then
                  let
                    val cnt =
                      case Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "c"}) of
                        NONE => 1
                      | SOME s => Option.getOpt (parseNonNegIntCapped (s, 4096), 1)
                    val capped = Int.min (cnt, !spaceBudget)
                    val () = spaceBudget := !spaceBudget - capped
                    val () = if capped > 0 then CharBuf.pushString (buf, CharVector.tabulate (capped, fn _ => #" ")) else ()
                  in walk (depth, rest, false) end
                else if uri = OdfNs.nsText andalso loc = "tab" then
                  (CharBuf.pushChar (buf, #"\t"); walk (depth, rest, false))
                else if uri = OdfNs.nsText andalso loc = "line-break" then
                  (CharBuf.pushChar (buf, #"\n"); walk (depth, rest, false))
                else if uri = OdfNs.nsOffice andalso loc = "annotation" then
                  walk (depth, rest, prevSp)
                else if uri = OdfNs.nsText andalso loc = "note" then
                  walk (depth, rest, prevSp)
                else
                  let val endSp = walk (depth + 1, #children el, prevSp)
                  in walk (depth, rest, endSp) end
              end
          | _ :: rest => walk (depth, rest, prevSp)
      val _ = walk (0, nodes, false)
    in
      CharBuf.toString buf
    end

  fun encodeWhitespaceNodes (s : string) : Xml.node list =
    let
      val textNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val n = size s
      val accRev = ref ([] : Xml.node list)
      val curBuf = CharBuf.new 64
      fun flushText () =
        if CharBuf.length curBuf > 0 then
          (accRev := Xml.Text (CharBuf.toString curBuf) :: !accRev; CharBuf.clear curBuf)
        else ()
      fun emitSpaces (cnt : int, atStart : bool) =
        if cnt <= 0 then ()
        else if atStart then
          let
            val () = flushText ()
            val attrs = if cnt = 1 then [] else [#attr textNs ("c", Int.toString cnt)]
          in accRev := #node textNs "s" attrs [] :: !accRev end
        else if cnt = 1 then
          CharBuf.pushChar (curBuf, #" ")
        else
          let
            val () = CharBuf.pushChar (curBuf, #" ")
            val () = flushText ()
            val rem = cnt - 1
            val attrs = if rem = 1 then [] else [#attr textNs ("c", Int.toString rem)]
          in accRev := #node textNs "s" attrs [] :: !accRev end
      fun loop (i : int, atStart : bool) =
        if i >= n then flushText ()
        else
          let val c = String.sub (s, i)
          in
            if c = #" " then
              let
                fun countSp j = if j < n andalso String.sub (s, j) = #" " then countSp (j + 1) else j
                val j = countSp (i + 1)
              in emitSpaces (j - i, atStart); loop (j, false) end
            else if c = #"\t" then
              (flushText (); accRev := #node textNs "tab" [] [] :: !accRev; loop (i + 1, false))
            else if c = #"\r" then
              let val nextI = if i + 1 < n andalso String.sub (s, i + 1) = #"\n" then i + 2 else i + 1
              in flushText (); accRev := #node textNs "line-break" [] [] :: !accRev; loop (nextI, false) end
            else if c = #"\n" then
              (flushText (); accRev := #node textNs "line-break" [] [] :: !accRev; loop (i + 1, false))
            else
              (CharBuf.pushChar (curBuf, c); loop (i + 1, false))
          end
      val () = loop (0, true)
    in
      List.rev (!accRev)
    end

  (* ---- Reading ---- *)

  fun fromPackage pkg : document = {pkg = pkg, ownsPkg = false}
  fun openBytes bv : document = {pkg = OdfPackage.openBytes bv, ownsPkg = true}
  fun openFile path : document = {pkg = OdfPackage.openFile path, ownsPkg = true}
  fun close ({pkg, ownsPkg} : document) = if ownsPkg then OdfPackage.close pkg else ()
  fun packageOf ({pkg, ...} : document) = pkg

  fun contentXmlOf (doc : document) : Xml.document =
    OdfPackage.readEntryXml (#pkg doc, "content.xml")

  fun stylesXmlOptOf (doc : document) : Xml.document option =
    if OdfPackage.hasEntry (#pkg doc, "styles.xml") then
      SOME (OdfPackage.readEntryXml (#pkg doc, "styles.xml"))
    else NONE

  fun styleSheet (doc : document) : OdfStyle.style_sheet =
    OdfStyle.parseStyleSheet {stylesXml = stylesXmlOptOf doc, contentXml = SOME (contentXmlOf doc)}

  fun findOfficeText (cDoc : Xml.document) : Xml.element option =
    case Xml.findChild (#root cDoc, {uri = SOME OdfNs.nsOffice, localName = "body"}) of
      SOME body => Xml.findChild (body, {uri = SOME OdfNs.nsOffice, localName = "text"})
    | NONE => NONE

  fun collectCellOrListText (depth : int, parent : Xml.element) : string list =
    if depth >= maxBlockDepth then []
    else
      List.concat (List.map (fn ch =>
        if #uri (#name ch) = SOME OdfNs.nsText then
          case #localName (#name ch) of
            "p" => [decodeWhitespaceNodes (#children ch)]
          | "h" => [decodeWhitespaceNodes (#children ch)]
          | "list" => collectCellOrListText (depth + 1, ch)
          | "list-item" => collectCellOrListText (depth + 1, ch)
          | "list-header" => collectCellOrListText (depth + 1, ch)
          | "section" => collectCellOrListText (depth + 1, ch)
          | _ => []
        else []) (Xml.childElements parent))

  fun parseTable (tblEl : Xml.element) : block =
    let
      val nm = Xml.attrValQ (tblEl, {uri = SOME OdfNs.nsTable, localName = "name"})
      fun collectRows (depth : int, el : Xml.element) : Xml.element list =
        if depth >= maxBlockDepth then []
        else
          List.concat (List.map (fn ch =>
            if #uri (#name ch) = SOME OdfNs.nsTable then
              case #localName (#name ch) of
                "table-row" => [ch]
              | "table-header-rows" => collectRows (depth + 1, ch)
              | "table-rows" => collectRows (depth + 1, ch)
              | "table-row-group" => collectRows (depth + 1, ch)
              | _ => []
            else []) (Xml.childElements el))
      val rowEls = collectRows (0, tblEl)
      fun parseRow (rEl : Xml.element) : table_cell list =
        List.mapPartial (fn ch =>
          if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table-cell" then
            let
              val txt = String.concatWith "\n" (collectCellOrListText (0, ch))
              val cs =
                Option.getOpt (Option.mapPartial (fn s => parsePosIntCapped (s, 1000000))
                  (Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "number-columns-spanned"})), 1)
              val rs =
                Option.getOpt (Option.mapPartial (fn s => parsePosIntCapped (s, 1000000))
                  (Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "number-rows-spanned"})), 1)
              val st = Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "style-name"})
            in SOME {text = txt, colSpan = cs, rowSpan = rs, styleName = st} end
          else NONE) (Xml.childElements rEl)
    in
      TableBlock {name = nm, rows = List.map parseRow rowEls}
    end

  fun parseBlockElemAt (depth : int, el : Xml.element) : block option =
    if depth >= maxBlockDepth then NONE
    else
      let
        val uri = Option.getOpt (#uri (#name el), "")
        val loc = #localName (#name el)
      in
        if uri = OdfNs.nsText then
          case loc of
            "h" =>
              SOME (Heading {
                level =
                  Option.getOpt (Option.mapPartial (fn s => parsePosIntCapped (s, 100))
                    (Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "outline-level"})), 1),
                text = decodeWhitespaceNodes (#children el),
                styleName = Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "style-name"})
              })
          | "p" =>
              SOME (Paragraph {
                text = decodeWhitespaceNodes (#children el),
                styleName = Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "style-name"})
              })
          | "list" =>
              let
                fun collectListItems (d : int, listEl : Xml.element) : string list =
                  if d >= maxBlockDepth then []
                  else
                    List.concat (List.map (fn ch =>
                      if #uri (#name ch) = SOME OdfNs.nsText
                         andalso (#localName (#name ch) = "list-item" orelse #localName (#name ch) = "list-header") then
                        let
                          val ownPs =
                            List.map (fn p => decodeWhitespaceNodes (#children p))
                              (List.filter (fn c =>
                                 #uri (#name c) = SOME OdfNs.nsText
                                 andalso (#localName (#name c) = "p" orelse #localName (#name c) = "h"))
                                 (Xml.childElements ch))
                          val subItems =
                            List.concat (List.map (fn sub => collectListItems (d + 1, sub))
                              (Xml.findChildren (ch, {uri = SOME OdfNs.nsText, localName = "list"})))
                          val headItem = if null ownPs then [] else [String.concatWith "\n" ownPs]
                        in
                          headItem @ subItems
                        end
                      else []) (Xml.childElements listEl))
                val items = collectListItems (depth, el)
              in
                SOME (ListBlock {items = items, styleName = Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "style-name"})})
              end
          | "section" =>
              SOME (SectionBlock {
                name = Option.getOpt (Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "name"}), ""),
                blocks = List.mapPartial (fn c => parseBlockElemAt (depth + 1, c)) (Xml.childElements el)
              })
          | "sequence-decls" => NONE
          | "user-field-decls" => NONE
          | "tracked-changes" => NONE
          | _ => SOME (OtherBlock el)
        else if uri = OdfNs.nsTable andalso loc = "table" then
          SOME (parseTable el)
        else SOME (OtherBlock el)
      end

  fun bodyBlocks (doc : document) : block list =
    case findOfficeText (contentXmlOf doc) of
      NONE => []
    | SOME ot => List.mapPartial (fn c => parseBlockElemAt (0, c)) (Xml.childElements ot)

  fun extractHeaderFooterText (elOpt : Xml.element option) : string option =
    case elOpt of
      NONE => NONE
    | SOME el =>
        let
          val ps = List.map (fn p => decodeWhitespaceNodes (#children p))
            (List.filter (fn c => #uri (#name c) = SOME OdfNs.nsText andalso (#localName (#name c) = "p" orelse #localName (#name c) = "h"))
              (Xml.childElements el))
        in if null ps then NONE else SOME (String.concatWith "\n" ps) end

  fun headers (doc : document) : string list =
    List.mapPartial (fn mp => extractHeaderFooterText (#headerXml mp)) (OdfStyle.masterPages (styleSheet doc))

  fun footers (doc : document) : string list =
    List.mapPartial (fn mp => extractHeaderFooterText (#footerXml mp)) (OdfStyle.masterPages (styleSheet doc))

  fun collectDescendants (pred : Xml.element -> bool, root : Xml.element) : Xml.element list =
    let
      fun walk (el, acc) =
        let val acc' = if pred el then el :: acc else acc
        in List.foldl walk acc' (Xml.childElements el) end
    in List.rev (walk (root, [])) end

  fun notes (doc : document) : note list =
    let
      val cDoc = contentXmlOf doc
      val nEls = collectDescendants (fn e => #uri (#name e) = SOME OdfNs.nsText andalso #localName (#name e) = "note", #root cDoc)
    in
      List.map (fn ne =>
        let
          val bodyTxt =
            case Xml.findChild (ne, {uri = SOME OdfNs.nsText, localName = "note-body"}) of
              SOME nb => String.concatWith "\n" (collectCellOrListText (0, nb))
            | NONE => ""
        in
          {
            id = Xml.attrValQ (ne, {uri = SOME OdfNs.nsText, localName = "id"}),
            isEndnote = Xml.attrValQ (ne, {uri = SOME OdfNs.nsText, localName = "note-class"}) = SOME "endnote",
            citation = Option.map Xml.textContent (Xml.findChild (ne, {uri = SOME OdfNs.nsText, localName = "note-citation"})),
            text = bodyTxt
          }
        end) nEls
    end

  fun annotations (doc : document) : annotation list =
    let
      val cDoc = contentXmlOf doc
      val aEls = collectDescendants (fn e => #uri (#name e) = SOME OdfNs.nsOffice andalso #localName (#name e) = "annotation", #root cDoc)
    in
      List.map (fn ae =>
        let
          val ps =
            List.map (fn p => decodeWhitespaceNodes (#children p))
              (List.filter (fn c =>
                 #uri (#name c) = SOME OdfNs.nsText
                 andalso (#localName (#name c) = "p" orelse #localName (#name c) = "h"))
                 (Xml.childElements ae))
        in
          {
            creator = Option.map Xml.textContent (Xml.findChild (ae, {uri = SOME OdfNs.nsDc, localName = "creator"})),
            date = Option.map Xml.textContent (Xml.findChild (ae, {uri = SOME OdfNs.nsDc, localName = "date"})),
            text = String.concatWith "\n" ps
          }
        end) aEls
    end

  fun trackedChanges (doc : document) : tracked_change list =
    let
      val cDoc = contentXmlOf doc
      val crEls = collectDescendants (fn e => #uri (#name e) = SOME OdfNs.nsText andalso #localName (#name e) = "changed-region", #root cDoc)
    in
      List.map (fn cr =>
        let
          val id = Option.getOpt (Xml.attrValQ (cr, {uri = SOME OdfNs.nsText, localName = "id"}),
                     Option.getOpt (Xml.attrValQ (cr, {uri = SOME XmlName.xmlNamespace, localName = "id"}), ""))
          val childOpt = case Xml.childElements cr of c :: _ => SOME c | [] => NONE
          val (kind, creator, date) =
            case childOpt of
              NONE => ("unknown", NONE, NONE)
            | SOME ch =>
                let
                  val k = #localName (#name ch)
                  val ci = Xml.findChild (ch, {uri = SOME OdfNs.nsOffice, localName = "change-info"})
                  val cr' = Option.mapPartial (fn e => Option.map Xml.textContent (Xml.findChild (e, {uri = SOME OdfNs.nsDc, localName = "creator"}))) ci
                  val dt' = Option.mapPartial (fn e => Option.map Xml.textContent (Xml.findChild (e, {uri = SOME OdfNs.nsDc, localName = "date"}))) ci
                in (k, cr', dt') end
        in {id = id, kind = kind, creator = creator, date = date} end) crEls
    end

  fun userFields (doc : document) : (string * string) list =
    let
      val cDoc = contentXmlOf doc
      val decls = collectDescendants (fn e => #uri (#name e) = SOME OdfNs.nsText andalso #localName (#name e) = "user-field-decl", #root cDoc)
      fun firstAttr (d, []) = ""
        | firstAttr (d, loc :: rest) =
            case Xml.attrValQ (d, {uri = SOME OdfNs.nsOffice, localName = loc}) of
              SOME s => s
            | NONE => firstAttr (d, rest)
    in
      List.mapPartial (fn d =>
        case Xml.attrValQ (d, {uri = SOME OdfNs.nsText, localName = "name"}) of
          NONE => NONE
        | SOME nm =>
            SOME (nm, firstAttr (d, ["string-value", "value", "date-value", "time-value", "boolean-value"]))) decls
    end

  fun blockText (b : block) : string =
    case b of
      Heading {text, ...} => text
    | Paragraph {text, ...} => text
    | ListBlock {items, ...} => String.concatWith "\n" items
    | TableBlock {rows, ...} =>
        String.concatWith "\n" (List.map (fn r => String.concatWith "\t" (List.map #text r)) rows)
    | SectionBlock {blocks, ...} => String.concatWith "\n" (List.map blockText blocks)
    | OtherBlock _ => ""

  fun extractText (doc : document) : string =
    String.concatWith "\n" (List.filter (fn s => s <> "") (List.map blockText (bodyBlocks doc)))

  fun toPretty (doc : document) : unit Pretty.doc =
    Pretty.concat [
      Pretty.text ("ODT (" ^ Int.toString (length (bodyBlocks doc)) ^ " blocks)"),
      Pretty.hardline,
      OdfPackage.toPretty (packageOf doc)
    ]

  (* ---- Creation & Lossless Surgical Editor ---- *)

  fun makeEmptyContentDoc (ver : OdfNs.odf_version) : Xml.document =
    let
      val office = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val style  = XmlBuild.ns {prefix = SOME "style", uri = OdfNs.nsStyle}
      val text   = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val table  = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      val draw   = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val fo     = XmlBuild.ns {prefix = SOME "fo", uri = OdfNs.nsFo}
      val xlink  = XmlBuild.ns {prefix = SOME "xlink", uri = OdfNs.nsXlink}
      val dc     = XmlBuild.ns {prefix = SOME "dc", uri = OdfNs.nsDc}
      val svg    = XmlBuild.ns {prefix = SOME "svg", uri = OdfNs.nsSvg}
      val root =
        #el office "document-content"
          [#decl office, #decl style, #decl text, #decl table, #decl draw,
           #decl fo, #decl xlink, #decl dc, #decl svg,
           #attr office ("version", OdfNs.versionToString ver)]
          [#node office "automatic-styles" [] [],
           #node office "body" [] [#node office "text" [] []]]
    in
      {version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
       baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []}
    end

  fun makeEmptyStylesDoc (ver : OdfNs.odf_version) : Xml.document =
    let
      val office = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val style  = XmlBuild.ns {prefix = SOME "style", uri = OdfNs.nsStyle}
      val text   = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val fo     = XmlBuild.ns {prefix = SOME "fo", uri = OdfNs.nsFo}
      val root =
        #el office "document-styles"
          [#decl office, #decl style, #decl text, #decl fo,
           #attr office ("version", OdfNs.versionToString ver)]
          [#node office "styles" [] [],
           #node office "automatic-styles" [] [
             #node style "page-layout" [#attr style ("name", "Mpm1")] [
               #node style "page-layout-properties" [
                 #attr fo ("page-width", "210mm"), #attr fo ("page-height", "297mm"),
                 #attr fo ("margin-top", "20mm"), #attr fo ("margin-bottom", "20mm"),
                 #attr fo ("margin-left", "20mm"), #attr fo ("margin-right", "20mm")
               ] []
             ]
           ],
           #node office "master-styles" [] [
             #node style "master-page" [#attr style ("name", "Standard"), #attr style ("page-layout-name", "Mpm1")] []
           ]]
    in
      {version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
       baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []}
    end

  fun createEditor {version : OdfNs.odf_version} : editor =
    let
      val pkgEd = OdfPackage.emptyEditor {kind = OdfNs.Text, version = version}
      val cDoc = makeEmptyContentDoc version
      val sDoc = makeEmptyStylesDoc version
      val () = OdfPackage.setEntryXml pkgEd {path = "styles.xml", mediaType = "text/xml", doc = sDoc}
      val () = OdfPackage.setMetadata pkgEd OdfMeta.emptyMeta
    in
      {pkgEd = pkgEd, ownedPkg = NONE, ownsEd = true, version = version,
       contentDoc = ref cDoc, stylesDoc = ref (SOME sDoc), stylesDirty = ref false,
       pendingBodyRev = ref [], usedPaths = ref StringSet.empty,
       nextPicIdx = ref 1, nextObjIdx = ref 1}
    end

  fun normPathKey (p : string) : string =
    let
      val n = String.size p
      val trimmed = if n > 0 andalso String.sub (p, n - 1) = #"/" then String.substring (p, 0, n - 1) else p
    in Ascii.toLower trimmed end

  fun editPackageWithOwnership (pkg : OdfPackage.package, owned : bool) : editor =
    let
      val doc = fromPackage pkg
      val cDoc = contentXmlOf doc
      val sDocOpt = stylesXmlOptOf doc
      val entries = OdfPackage.listEntries pkg
      val subdocs = OdfPackage.subdocuments pkg
      val used0 = List.foldl (fn (p, acc) => StringSet.add (acc, normPathKey p)) StringSet.empty entries
      val used1 = List.foldl (fn ((p, _), acc) => StringSet.add (acc, normPathKey p)) used0 subdocs
      val picCount = List.length (List.filter (fn p => String.isPrefix "pictures/" (Ascii.toLower p)) entries)
      val objCount = List.length subdocs
    in
      {pkgEd = OdfPackage.editPackage pkg,
       ownedPkg = if owned then SOME pkg else NONE,
       ownsEd = true,
       version = OdfPackage.versionOf pkg,
       contentDoc = ref cDoc,
       stylesDoc = ref sDocOpt,
       stylesDirty = ref false,
       pendingBodyRev = ref [],
       usedPaths = ref used1,
       nextPicIdx = ref (picCount + 1),
       nextObjIdx = ref (objCount + 1)}
    end
    handle ex => (if owned then OdfPackage.close pkg else (); raise ex)

  fun editDocument (doc : document) : editor = editPackageWithOwnership (#pkg doc, false)
  fun editBytes bv = editPackageWithOwnership (OdfPackage.openBytes bv, true)
  fun editFile path = editPackageWithOwnership (OdfPackage.openFile path, true)

  fun closeEditor (ed : editor) =
    (if #ownsEd ed then OdfPackage.closeEditor (#pkgEd ed) else ();
     Option.app OdfPackage.close (#ownedPkg ed))

  fun packageEditor (ed : editor) = #pkgEd ed

  fun updateOfficeTextRaw (ed : editor, f : Xml.element -> Xml.element) : unit =
    let
      val doc = !(#contentDoc ed)
      fun mapBody (el : Xml.element) =
        {name = #name el, namespaces = #namespaces el, attributes = #attributes el,
         children = List.map (fn n =>
           case n of
             Xml.Element ch =>
               if #uri (#name ch) = SOME OdfNs.nsOffice andalso #localName (#name ch) = "text" then
                 Xml.Element (f ch)
               else n
           | _ => n) (#children el)}
      val root = #root doc
      val root' =
        {name = #name root, namespaces = #namespaces root, attributes = #attributes root,
         children = List.map (fn n =>
           case n of
             Xml.Element ch =>
               if #uri (#name ch) = SOME OdfNs.nsOffice andalso #localName (#name ch) = "body" then
                 Xml.Element (mapBody ch)
               else n
           | _ => n) (#children root)}
    in
      #contentDoc ed := {
        version = #version doc, encoding = #encoding doc, standalone = #standalone doc,
        baseUri = #baseUri doc, prolog = #prolog doc, doctype = #doctype doc,
        root = root', epilog = #epilog doc
      }
    end

  fun flushPendingBody (ed : editor) : unit =
    case !(#pendingBodyRev ed) of
      [] => ()
    | revNodes =>
        let val nodes = List.rev revNodes
        in
          #pendingBodyRev ed := [];
          updateOfficeTextRaw (ed, fn ot =>
            {name = #name ot, namespaces = #namespaces ot, attributes = #attributes ot,
             children = #children ot @ nodes})
        end

  fun updateOfficeText (ed : editor, f : Xml.element -> Xml.element) : unit =
    (flushPendingBody ed; updateOfficeTextRaw (ed, f))

  fun appendBodyNode (ed : editor, node : Xml.node) : unit =
    #pendingBodyRev ed := node :: !(#pendingBodyRev ed)

  fun appendHeading (ed : editor) {level : int, text : string, styleName : string option} : unit =
    let
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val stA = case styleName of SOME s => [#attr tNs ("style-name", s)] | NONE => []
      val hNode = #node tNs "h" ([#attr tNs ("outline-level", Int.toString (Int.max (1, level)))] @ stA) (encodeWhitespaceNodes text)
    in appendBodyNode (ed, hNode) end

  fun appendParagraph (ed : editor) {text : string, styleName : string option} : unit =
    let
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val stA = case styleName of SOME s => [#attr tNs ("style-name", s)] | NONE => []
      val pNode = #node tNs "p" stA (encodeWhitespaceNodes text)
    in appendBodyNode (ed, pNode) end

  fun appendList (ed : editor) {items : string list, styleName : string option} : unit =
    let
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val stA = case styleName of SOME s => [#attr tNs ("style-name", s)] | NONE => []
      val liNodes = List.map (fn it => #node tNs "list-item" [] [#node tNs "p" [] (encodeWhitespaceNodes it)]) items
    in appendBodyNode (ed, #node tNs "list" stA liNodes) end

  fun appendTable (ed : editor) {name : string, rows : string list list} : unit =
    let
      val tblNs = XmlBuild.ns {prefix = SOME "table", uri = OdfNs.nsTable}
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val offNs = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val maxCols = List.foldl (fn (r, m) => Int.max (m, length r)) 1 rows
      val colNode = #node tblNs "table-column" [#attr tblNs ("number-columns-repeated", Int.toString maxCols)] []
      val rowNodes =
        if null rows then
          [#node tblNs "table-row" [] [#node tblNs "table-cell" [] []]]
        else
          List.map (fn r =>
            #node tblNs "table-row" []
              (List.map (fn cellTxt =>
                #node tblNs "table-cell" [#attr offNs ("value-type", "string")]
                  [#node tNs "p" [] (encodeWhitespaceNodes cellTxt)]) r)) rows
    in
      appendBodyNode (ed, #node tblNs "table" [#attr tblNs ("name", name)] (colNode :: rowNodes))
    end

  fun setTableCellText (ed : editor) {tableIdx : int, row : int, col : int, text : string} : bool =
    if tableIdx < 0 orelse row < 0 orelse col < 0 then false
    else
      let
        val updated = ref false
        val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
        val seenTables = ref 0
        fun editTable (tbl : Xml.element) : Xml.element =
          let
            val rowIdx = ref 0
            fun editRow (rEl : Xml.element) : Xml.element =
              let
                val ri = !rowIdx
                val () = rowIdx := ri + 1
              in
                if ri <> row then rEl
                else
                  let
                    val colIdx = ref 0
                    fun editCell (cEl : Xml.element) : Xml.element =
                      if #uri (#name cEl) = SOME OdfNs.nsTable andalso #localName (#name cEl) = "table-cell" then
                        let
                          val ci = !colIdx
                          val () = colIdx := ci + 1
                        in
                          if ci <> col then cEl
                          else
                            (updated := true;
                             {name = #name cEl, namespaces = #namespaces cEl, attributes = #attributes cEl,
                              children = [#node tNs "p" [] (encodeWhitespaceNodes text)]})
                        end
                      else cEl
                  in
                    {name = #name rEl, namespaces = #namespaces rEl, attributes = #attributes rEl,
                     children = List.map (fn Xml.Element c => Xml.Element (editCell c) | n => n) (#children rEl)}
                  end
              end
            fun walkContainer (el : Xml.element) : Xml.element =
              {name = #name el, namespaces = #namespaces el, attributes = #attributes el,
               children = List.map (fn n =>
                 case n of
                   Xml.Element ch =>
                     if #uri (#name ch) = SOME OdfNs.nsTable then
                       case #localName (#name ch) of
                         "table-row" => Xml.Element (editRow ch)
                       | "table-header-rows" => Xml.Element (walkContainer ch)
                       | "table-rows" => Xml.Element (walkContainer ch)
                       | "table-row-group" => Xml.Element (walkContainer ch)
                       | _ => n
                     else n
                 | _ => n) (#children el)}
          in walkContainer tbl end

        val () =
          updateOfficeText (ed, fn ot =>
            {name = #name ot, namespaces = #namespaces ot, attributes = #attributes ot,
             children = List.map (fn n =>
               case n of
                 Xml.Element ch =>
                   if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table" then
                     let val idx = !seenTables
                         val () = seenTables := idx + 1
                     in if idx = tableIdx then Xml.Element (editTable ch) else n end
                   else n
               | _ => n) (#children ot)})
      in !updated end

  fun replaceAllSub (hay : string, needle : string, rep : string) : string * int =
    let
      val hn = size hay
      val nn = size needle
    in
      if nn = 0 orelse nn > hn then (hay, 0)
      else
        let
          val buf = CharBuf.new hn
          fun matchAt i =
            let fun lp k = k >= nn orelse (String.sub (hay, i + k) = String.sub (needle, k) andalso lp (k + 1))
            in lp 0 end
          fun loop (i, cnt) =
            if i > hn - nn then
              (CharBuf.pushString (buf, String.extract (hay, i, NONE)); (CharBuf.toString buf, cnt))
            else if matchAt i then
              (CharBuf.pushString (buf, rep); loop (i + nn, cnt + 1))
            else
              (CharBuf.pushChar (buf, String.sub (hay, i)); loop (i + 1, cnt))
        in loop (0, 0) end
    end

  fun isWsAtomNode (n : Xml.node) : bool =
    case n of
      Xml.Text _ => true
    | Xml.Element el =>
        #uri (#name el) = SOME OdfNs.nsText andalso
        (#localName (#name el) = "s" orelse #localName (#name el) = "tab" orelse #localName (#name el) = "line-break")
    | _ => false

  fun isInlineTextWrapper (el : Xml.element) : bool =
    #uri (#name el) = SOME OdfNs.nsText andalso (#localName (#name el) = "span" orelse #localName (#name el) = "a")

  fun isOpaquePreserved (el : Xml.element) : bool =
    let
      val uri = Option.getOpt (#uri (#name el), "")
      val loc = #localName (#name el)
    in
      (uri = OdfNs.nsText andalso (loc = "note" orelse loc = "bookmark" orelse loc = "bookmark-start" orelse loc = "bookmark-end"))
      orelse (uri = OdfNs.nsOffice andalso loc = "annotation")
      orelse (uri = OdfNs.nsDraw andalso loc = "frame")
    end

  fun collectOpaqueInline (nodes : Xml.node list) : Xml.node list =
    List.concat (List.map (fn n =>
      case n of
        Xml.Element el =>
          if isOpaquePreserved el then [n]
          else if isInlineTextWrapper el then collectOpaqueInline (#children el)
          else []
      | _ => []) nodes)

  fun replaceText (ed : editor) {find : string, replace : string} : int =
    if find = "" then 0
    else
      let
        val total = ref 0

        fun replaceRuns (depth : int, ns : Xml.node list) : Xml.node list * int =
          if depth >= maxWalkDepth then (ns, 0)
          else
            let
              fun flushRun (runRev : Xml.node list, outRev : Xml.node list, cntAcc : int) : Xml.node list * int =
                case runRev of
                  [] => (outRev, cntAcc)
                | _ =>
                    let
                      val run = List.rev runRev
                      val txt = decodeWhitespaceNodes run
                      val (txt', cnt) = replaceAllSub (txt, find, replace)
                    in
                      if cnt = 0 then (List.revAppend (run, outRev), cntAcc)
                      else (List.revAppend (encodeWhitespaceNodes txt', outRev), cntAcc + cnt)
                    end
              fun lp ([], runRev, outRev, cntAcc) =
                    let val (finalRev, finalCnt) = flushRun (runRev, outRev, cntAcc)
                    in (List.rev finalRev, finalCnt) end
                | lp (n :: rest, runRev, outRev, cntAcc) =
                    if isWsAtomNode n then
                      lp (rest, n :: runRev, outRev, cntAcc)
                    else
                      let
                        val (out1, cnt1) = flushRun (runRev, outRev, cntAcc)
                      in
                        case n of
                          Xml.Element el =>
                            if isInlineTextWrapper el then
                              let
                                val (ch', c2) = replaceRuns (depth + 1, #children el)
                                val el' = {name = #name el, namespaces = #namespaces el, attributes = #attributes el, children = ch'}
                              in lp (rest, [], Xml.Element el' :: out1, cnt1 + c2) end
                            else lp (rest, [], n :: out1, cnt1)
                        | _ => lp (rest, [], n :: out1, cnt1)
                      end
            in lp (ns, [], [], 0) end

        fun walkElem (el : Xml.element) : Xml.element =
          let
            val uri = Option.getOpt (#uri (#name el), "")
            val loc = #localName (#name el)
          in
            if uri = OdfNs.nsText andalso (loc = "p" orelse loc = "h") then
              let
                val (ch1, cnt1) = replaceRuns (0, #children el)
              in
                if cnt1 > 0 then
                  (total := !total + cnt1;
                   {name = #name el, namespaces = #namespaces el, attributes = #attributes el, children = ch1})
                else
                  let
                    val txt = decodeWhitespaceNodes (#children el)
                    val (txt', cnt2) = replaceAllSub (txt, find, replace)
                  in
                    if cnt2 = 0 then el
                    else
                      let val preserved = collectOpaqueInline (#children el)
                      in
                        total := !total + cnt2;
                        {name = #name el, namespaces = #namespaces el, attributes = #attributes el,
                         children = encodeWhitespaceNodes txt' @ preserved}
                      end
                  end
              end
            else
              {name = #name el, namespaces = #namespaces el, attributes = #attributes el,
               children = List.map (fn Xml.Element c => Xml.Element (walkElem c) | n => n) (#children el)}
          end
        val () = updateOfficeText (ed, walkElem)
      in !total end

  fun setUserField (ed : editor) {name : string, value : string} : unit =
    let
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val offNs = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val declNode =
        #node tNs "user-field-decl" [
          #attr offNs ("value-type", "string"),
          #attr offNs ("string-value", value),
          #attr tNs ("name", name)
        ] []
      fun updateGets (el : Xml.element) : Xml.element =
        if #uri (#name el) = SOME OdfNs.nsText andalso #localName (#name el) = "user-field-get"
           andalso Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "name"}) = SOME name then
          {name = #name el, namespaces = #namespaces el, attributes = #attributes el, children = [Xml.Text value]}
        else
          {name = #name el, namespaces = #namespaces el, attributes = #attributes el,
           children = List.map (fn Xml.Element c => Xml.Element (updateGets c) | n => n) (#children el)}
      fun isPreUserDecl (Xml.Element ch) =
            #uri (#name ch) = SOME OdfNs.nsText andalso
            (#localName (#name ch) = "variable-decls" orelse #localName (#name ch) = "sequence-decls")
        | isPreUserDecl _ = false
      fun insertDecls (declsNode : Xml.node, nodes : Xml.node list) : Xml.node list =
        let
          fun lp ([], acc) = List.rev (declsNode :: acc)
            | lp (n :: rest, acc) =
                if isPreUserDecl n then lp (rest, n :: acc)
                else List.rev acc @ (declsNode :: n :: rest)
        in lp (nodes, []) end
    in
      updateOfficeText (ed, fn ot0 =>
        let
          val ot = updateGets ot0
          val hasDecls = isSome (Xml.findChild (ot, {uri = SOME OdfNs.nsText, localName = "user-field-decls"}))
          val children' =
            if hasDecls then
              List.map (fn n =>
                case n of
                  Xml.Element ch =>
                    if #uri (#name ch) = SOME OdfNs.nsText andalso #localName (#name ch) = "user-field-decls" then
                      let
                        val kept = List.filter (fn Xml.Element d =>
                          Xml.attrValQ (d, {uri = SOME OdfNs.nsText, localName = "name"}) <> SOME name
                        | _ => true) (#children ch)
                      in Xml.Element {name = #name ch, namespaces = #namespaces ch, attributes = #attributes ch, children = kept @ [declNode]} end
                    else n
                | _ => n) (#children ot)
            else
              insertDecls (#node tNs "user-field-decls" [] [declNode], #children ot)
        in
          {name = #name ot, namespaces = #namespaces ot, attributes = #attributes ot, children = children'}
        end)
    end

  fun allocUniquePicPath (ed : editor, ext : string) : int * string =
    let
      fun lp idx =
        let
          val path = "Pictures/img" ^ Int.toString idx ^ "." ^ ext
          val k = normPathKey path
        in
          if StringSet.member (!(#usedPaths ed), k) then lp (idx + 1)
          else (#nextPicIdx ed := idx + 1; #usedPaths ed := StringSet.add (!(#usedPaths ed), k); (idx, path))
        end
    in lp (!(#nextPicIdx ed)) end

  fun allocUniqueObjPrefix (ed : editor) : int * string =
    let
      fun lp idx =
        let
          val prefix = "Object " ^ Int.toString idx ^ "/"
          val kPref = normPathKey prefix
          val kContent = normPathKey (prefix ^ "content.xml")
        in
          if StringSet.member (!(#usedPaths ed), kPref) orelse StringSet.member (!(#usedPaths ed), kContent) then
            lp (idx + 1)
          else
            (#nextObjIdx ed := idx + 1;
             #usedPaths ed := StringSet.add (StringSet.add (!(#usedPaths ed), kPref), kContent);
             (idx, prefix))
        end
    in lp (!(#nextObjIdx ed)) end

  fun posFiniteMm (v : real, def : real) : real =
    if Real.isFinite v andalso v > 0.0 then v else def

  fun addImage (ed : editor) {bytes : Word8Vector.vector, widthMm : real option, heightMm : real option, caption : string option} : string =
    let
      val (mt, ext, wDef, hDef) =
        case OdfDraw.probeImageMm bytes of
          SOME {mediaType, extension, widthMm = w, heightMm = h} => (mediaType, extension, w, h)
        | NONE => ("application/octet-stream", "bin", 50.0, 50.0)
      val (idx, path) = allocUniquePicPath (ed, ext)
      val () = OdfPackage.setEntryBytes (#pkgEd ed) {path = path, mediaType = mt, data = bytes}
      val w = posFiniteMm (Option.getOpt (widthMm, wDef), wDef)
      val h = posFiniteMm (Option.getOpt (heightMm, hDef), hDef)
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val dNs = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val svgNs = XmlBuild.ns {prefix = SOME "svg", uri = OdfNs.nsSvg}
      val xlNs = XmlBuild.ns {prefix = SOME "xlink", uri = OdfNs.nsXlink}
      val frame =
        #node dNs "frame" [
          #attr dNs ("name", "Image" ^ Int.toString idx),
          #attr tNs ("anchor-type", "as-char"),
          #attr svgNs ("width", OdfUnit.formatLength {value = w, unit = OdfUnit.Mm}),
          #attr svgNs ("height", OdfUnit.formatLength {value = h, unit = OdfUnit.Mm})
        ] [
          #node dNs "image" [
            #attr xlNs ("href", path), #attr xlNs ("type", "simple"),
            #attr xlNs ("show", "embed"), #attr xlNs ("actuate", "onLoad")
          ] []
        ]
      val extraTxt = case caption of SOME c => encodeWhitespaceNodes (" " ^ c) | NONE => []
      val () = appendBodyNode (ed, #node tNs "p" [] (frame :: extraTxt))
    in path end

  fun addMath (ed : editor) {formula : OdfMath.mathml, widthMm : real, heightMm : real} : string =
    let
      val (idx, prefix) = allocUniqueObjPrefix ed
      val contentPath = prefix ^ "content.xml"
      val mathDoc = OdfMath.writeDocument formula
      val () = OdfPackage.setEntryXml (#pkgEd ed) {path = contentPath, mediaType = "text/xml", doc = mathDoc}
      val w = posFiniteMm (widthMm, 20.0)
      val h = posFiniteMm (heightMm, 10.0)
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val dNs = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val svgNs = XmlBuild.ns {prefix = SOME "svg", uri = OdfNs.nsSvg}
      val xlNs = XmlBuild.ns {prefix = SOME "xlink", uri = OdfNs.nsXlink}
      val frame =
        #node dNs "frame" [
          #attr dNs ("name", "Formula" ^ Int.toString idx),
          #attr tNs ("anchor-type", "as-char"),
          #attr svgNs ("width", OdfUnit.formatLength {value = w, unit = OdfUnit.Mm}),
          #attr svgNs ("height", OdfUnit.formatLength {value = h, unit = OdfUnit.Mm})
        ] [
          #node dNs "object" [
            #attr xlNs ("href", "./" ^ prefix), #attr xlNs ("type", "simple"),
            #attr xlNs ("show", "embed"), #attr xlNs ("actuate", "onLoad")
          ] []
        ]
      val () = appendBodyNode (ed, #node tNs "p" [] [frame])
    in prefix end

  fun addComment (ed : editor) {creator : string, date : string option, text : string} : unit =
    let
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val offNs = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val dcNs = XmlBuild.ns {prefix = SOME "dc", uri = OdfNs.nsDc}
      val dNodes = case date of SOME d => [#node dcNs "date" [] [XmlBuild.txt d]] | NONE => []
      val ann =
        #node offNs "annotation" []
          ([#node dcNs "creator" [] [XmlBuild.txt creator]] @ dNodes @
           [#node tNs "p" [] (encodeWhitespaceNodes text)])
    in appendBodyNode (ed, #node tNs "p" [] [ann]) end

  fun addFootnote (ed : editor) {id : string, citation : string, text : string} : unit =
    let
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val fnNode =
        #node tNs "note" [#attr tNs ("id", id), #attr tNs ("note-class", "footnote")] [
          #node tNs "note-citation" [] [XmlBuild.txt citation],
          #node tNs "note-body" [] [#node tNs "p" [] (encodeWhitespaceNodes text)]
        ]
    in appendBodyNode (ed, #node tNs "p" [] [fnNode]) end

  fun setHeaderOrFooter (ed : editor, loc : string, txt : string) : unit =
    let
      val sDoc =
        case !(#stylesDoc ed) of
          SOME d => d
        | NONE => makeEmptyStylesDoc (#version ed)
      val offNs = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val stNs = XmlBuild.ns {prefix = SOME "style", uri = OdfNs.nsStyle}
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val hfNode = #node stNs loc [] [#node tNs "p" [] (encodeWhitespaceNodes txt)]
      fun updMaster (mp : Xml.element) : Xml.element =
        let
          val kept = List.filter (fn Xml.Element ch =>
            not (#uri (#name ch) = SOME OdfNs.nsStyle andalso #localName (#name ch) = loc)
          | _ => true) (#children mp)
        in {name = #name mp, namespaces = #namespaces mp, attributes = #attributes mp, children = kept @ [hfNode]} end
      fun updMasters (ms : Xml.element) : Xml.element =
        let
          val done = ref false
          val ch' = List.map (fn n =>
            case n of
              Xml.Element mp =>
                if not (!done) andalso #uri (#name mp) = SOME OdfNs.nsStyle andalso #localName (#name mp) = "master-page" then
                  (done := true; Xml.Element (updMaster mp))
                else n
            | _ => n) (#children ms)
          val finalCh =
            if !done then ch'
            else ch' @ [#node stNs "master-page" [#attr stNs ("name", "Standard")] [hfNode]]
        in {name = #name ms, namespaces = #namespaces ms, attributes = #attributes ms, children = finalCh} end
      val root = #root sDoc
      val hadMasters = ref false
      val rootCh1 =
        List.map (fn n =>
          case n of
            Xml.Element ch =>
              if #uri (#name ch) = SOME OdfNs.nsOffice andalso #localName (#name ch) = "master-styles" then
                (hadMasters := true; Xml.Element (updMasters ch))
              else n
          | _ => n) (#children root)
      val rootCh' =
        if !hadMasters then rootCh1
        else rootCh1 @ [#node offNs "master-styles" [] [#node stNs "master-page" [#attr stNs ("name", "Standard")] [hfNode]]]
      val root' =
        {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = rootCh'}
    in
      #stylesDoc ed := SOME {
        version = #version sDoc, encoding = #encoding sDoc, standalone = #standalone sDoc,
        baseUri = #baseUri sDoc, prolog = #prolog sDoc, doctype = #doctype sDoc,
        root = root', epilog = #epilog sDoc
      };
      #stylesDirty ed := true
    end

  fun setHeader ed txt = setHeaderOrFooter (ed, "header", txt)
  fun setFooter ed txt = setHeaderOrFooter (ed, "footer", txt)

  (* Tracked-change resolution (acceptAllRevisions / rejectAllRevisions):
     tracks active skipped insertion IDs by change-id, descends into elements
     across paragraph boundaries so change-end is never missed, and unwraps
     deleted paragraph payloads when restored inline inside an existing <text:p>. *)
  fun resolveChanges (ed : editor, accept : bool) : int =
    let
      val count = ref 0
      val () =
        updateOfficeText (ed, fn ot =>
          let
            val delMap = ref StringMap.empty
            val insSet = ref StringSet.empty
            val () =
              case Xml.findChild (ot, {uri = SOME OdfNs.nsText, localName = "tracked-changes"}) of
                NONE => ()
              | SOME tc =>
                  List.app (fn cr =>
                    let
                      val id = Option.getOpt (Xml.attrValQ (cr, {uri = SOME OdfNs.nsText, localName = "id"}),
                                 Option.getOpt (Xml.attrValQ (cr, {uri = SOME XmlName.xmlNamespace, localName = "id"}), ""))
                    in
                      count := !count + 1;
                      case Xml.findChild (cr, {uri = SOME OdfNs.nsText, localName = "deletion"}) of
                        SOME delEl =>
                          let
                            val payload = List.filter (fn Xml.Element c =>
                              not (#uri (#name c) = SOME OdfNs.nsOffice andalso #localName (#name c) = "change-info")
                            | _ => true) (#children delEl)
                          in delMap := StringMap.insert (!delMap, id, payload) end
                      | NONE =>
                          if isSome (Xml.findChild (cr, {uri = SOME OdfNs.nsText, localName = "insertion"})) then
                            insSet := StringSet.add (!insSet, id)
                          else ()
                    end) (Xml.findChildren (tc, {uri = SOME OdfNs.nsText, localName = "changed-region"}))

            val activeSkipIds = ref StringSet.empty
            fun isSkipping () = not (StringSet.isEmpty (!activeSkipIds))

            fun unwrapInlinePayload (nodes : Xml.node list) : Xml.node list =
              List.concat (List.map (fn n =>
                case n of
                  Xml.Element p =>
                    if #uri (#name p) = SOME OdfNs.nsText andalso (#localName (#name p) = "p" orelse #localName (#name p) = "h") then
                      #children p
                    else [n]
                | other => [other]) nodes)

            fun filterNodes (inPara : bool, ns : Xml.node list) : Xml.node list =
              List.concat (List.map (fn n =>
                case n of
                  Xml.Element ch =>
                    let
                      val uri = Option.getOpt (#uri (#name ch), "")
                      val loc = #localName (#name ch)
                    in
                      if uri = OdfNs.nsText andalso loc = "tracked-changes" then []
                      else if uri = OdfNs.nsText andalso loc = "change-start" then
                        let val cid = Option.getOpt (Xml.attrValQ (ch, {uri = SOME OdfNs.nsText, localName = "change-id"}), "")
                        in
                          if not accept andalso StringSet.member (!insSet, cid) then
                            activeSkipIds := StringSet.add (!activeSkipIds, cid)
                          else ();
                          []
                        end
                      else if uri = OdfNs.nsText andalso loc = "change-end" then
                        let val cid = Option.getOpt (Xml.attrValQ (ch, {uri = SOME OdfNs.nsText, localName = "change-id"}), "")
                        in activeSkipIds := StringSet.remove (!activeSkipIds, cid); [] end
                      else if uri = OdfNs.nsText andalso loc = "change" then
                        let val cid = Option.getOpt (Xml.attrValQ (ch, {uri = SOME OdfNs.nsText, localName = "change-id"}), "")
                        in
                          if not accept andalso not (isSkipping ()) then
                            let val raw = Option.getOpt (StringMap.find (!delMap, cid), [])
                            in if inPara then unwrapInlinePayload raw else raw end
                          else []
                        end
                      else
                        let
                          val wasSkip = isSkipping ()
                          val childInPara = inPara orelse (uri = OdfNs.nsText andalso (loc = "p" orelse loc = "h"))
                          val kids' = filterNodes (childInPara, #children ch)
                          val stillSkip = isSkipping ()
                        in
                          if wasSkip andalso stillSkip andalso null kids' then []
                          else [Xml.Element {name = #name ch, namespaces = #namespaces ch, attributes = #attributes ch,
                                             children = kids'}]
                        end
                    end
                | other => if isSkipping () then [] else [other]) ns)
          in
            {name = #name ot, namespaces = #namespaces ot, attributes = #attributes ot,
             children = filterNodes (false, #children ot)}
          end)
    in !count end

  fun acceptAllRevisions ed = resolveChanges (ed, true)
  fun rejectAllRevisions ed = resolveChanges (ed, false)

  fun flushEditor (ed : editor) : unit =
    (flushPendingBody ed;
     OdfPackage.setEntryXml (#pkgEd ed) {path = "content.xml", mediaType = "text/xml", doc = !(#contentDoc ed)};
     if !(#stylesDirty ed) then
       (case !(#stylesDoc ed) of
          SOME sd => OdfPackage.setEntryXml (#pkgEd ed) {path = "styles.xml", mediaType = "text/xml", doc = sd}
        | NONE => ())
     else ())

  fun commitToBytes opts ed = (flushEditor ed; OdfPackage.commitToBytes opts (#pkgEd ed))
  fun commitToFile opts ed p = (flushEditor ed; OdfPackage.commitToFile opts (#pkgEd ed) p)
  fun commitAtomic opts ed p = (flushEditor ed; OdfPackage.commitAtomic opts (#pkgEd ed) p)
  fun commitToFlatXml ed = (flushEditor ed; OdfPackage.commitToFlatXml (#pkgEd ed))
end
