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
    ownsEd : bool,
    version : OdfNs.odf_version,
    contentDoc : Xml.document ref,
    stylesDoc : Xml.document option ref,
    stylesDirty : bool ref,
    nextPicIdx : int ref,
    nextObjIdx : int ref
  }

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
      fun walk (ns : Xml.node list, prevSp : bool) : bool =
        case ns of
          [] => prevSp
        | Xml.Text s :: rest =>
            let val (c, endSp) = collapseWsRun (s, prevSp)
            in CharBuf.pushString (buf, c); walk (rest, endSp) end
        | Xml.Element el :: rest =>
            let
              val uri = Option.getOpt (#uri (#name el), "")
              val loc = #localName (#name el)
            in
              if uri = OdfNs.nsText andalso loc = "s" then
                let
                  val cnt = Option.getOpt (Option.mapPartial Int.fromString
                    (Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "c"})), 1)
                  val capped = Int.min (Int.max (0, cnt), 4096)
                  val () = CharBuf.pushString (buf, CharVector.tabulate (capped, fn _ => #" "))
                in walk (rest, false) end
              else if uri = OdfNs.nsText andalso loc = "tab" then
                (CharBuf.pushChar (buf, #"\t"); walk (rest, false))
              else if uri = OdfNs.nsText andalso loc = "line-break" then
                (CharBuf.pushChar (buf, #"\n"); walk (rest, false))
              else if uri = OdfNs.nsOffice andalso loc = "annotation" then
                walk (rest, prevSp)
              else if uri = OdfNs.nsText andalso loc = "note" then
                walk (rest, prevSp)
              else
                let val endSp = walk (#children el, prevSp)
                in walk (rest, endSp) end
            end
        | _ :: rest => walk (rest, prevSp)
      val _ = walk (nodes, false)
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

  fun parseTable (tblEl : Xml.element) : block =
    let
      val nm = Xml.attrValQ (tblEl, {uri = SOME OdfNs.nsTable, localName = "name"})
      fun collectRows (el : Xml.element) : Xml.element list =
        List.concat (List.map (fn ch =>
          if #uri (#name ch) = SOME OdfNs.nsTable then
            case #localName (#name ch) of
              "table-row" => [ch]
            | "table-header-rows" => collectRows ch
            | "table-rows" => collectRows ch
            | "table-row-group" => collectRows ch
            | _ => []
          else []) (Xml.childElements el))
      val rowEls = collectRows tblEl
      fun parseRow (rEl : Xml.element) : table_cell list =
        List.mapPartial (fn ch =>
          if #uri (#name ch) = SOME OdfNs.nsTable andalso #localName (#name ch) = "table-cell" then
            let
              val txt = String.concatWith "\n" (List.map (fn p => decodeWhitespaceNodes (#children p))
                (List.filter (fn c => #uri (#name c) = SOME OdfNs.nsText andalso (#localName (#name c) = "p" orelse #localName (#name c) = "h"))
                  (Xml.childElements ch)))
              val cs = Option.getOpt (Option.mapPartial Int.fromString (Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "number-columns-spanned"})), 1)
              val rs = Option.getOpt (Option.mapPartial Int.fromString (Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "number-rows-spanned"})), 1)
              val st = Xml.attrValQ (ch, {uri = SOME OdfNs.nsTable, localName = "style-name"})
            in SOME {text = txt, colSpan = cs, rowSpan = rs, styleName = st} end
          else NONE) (Xml.childElements rEl)
    in
      TableBlock {name = nm, rows = List.map parseRow rowEls}
    end

  fun parseBlockElem (el : Xml.element) : block option =
    let
      val uri = Option.getOpt (#uri (#name el), "")
      val loc = #localName (#name el)
    in
      if uri = OdfNs.nsText then
        case loc of
          "h" =>
            SOME (Heading {
              level = Option.getOpt (Option.mapPartial Int.fromString (Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "outline-level"})), 1),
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
              val items =
                List.map (fn li =>
                  String.concatWith "\n" (List.map (fn p => decodeWhitespaceNodes (#children p))
                    (List.filter (fn c => #uri (#name c) = SOME OdfNs.nsText andalso (#localName (#name c) = "p" orelse #localName (#name c) = "h"))
                      (Xml.childElements li))))
                  (Xml.findChildren (el, {uri = SOME OdfNs.nsText, localName = "list-item"}))
            in
              SOME (ListBlock {items = items, styleName = Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "style-name"})})
            end
        | "section" =>
            SOME (SectionBlock {
              name = Option.getOpt (Xml.attrValQ (el, {uri = SOME OdfNs.nsText, localName = "name"}), ""),
              blocks = List.mapPartial parseBlockElem (Xml.childElements el)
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
    | SOME ot => List.mapPartial parseBlockElem (Xml.childElements ot)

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
              SOME nb =>
                String.concatWith "\n" (List.map (fn p => decodeWhitespaceNodes (#children p))
                  (Xml.findChildren (nb, {uri = SOME OdfNs.nsText, localName = "p"})))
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
          val ps = List.map (fn p => decodeWhitespaceNodes (#children p))
            (Xml.findChildren (ae, {uri = SOME OdfNs.nsText, localName = "p"}))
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
    in
      List.mapPartial (fn d =>
        case Xml.attrValQ (d, {uri = SOME OdfNs.nsText, localName = "name"}) of
          NONE => NONE
        | SOME nm =>
            let
              val v =
                case Xml.attrValQ (d, {uri = SOME OdfNs.nsOffice, localName = "string-value"}) of
                  SOME s => s
                | NONE => Option.getOpt (Xml.attrValQ (d, {uri = SOME OdfNs.nsOffice, localName = "value"}), "")
            in SOME (nm, v) end) decls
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
      {pkgEd = pkgEd, ownsEd = true, version = version,
       contentDoc = ref cDoc, stylesDoc = ref (SOME sDoc), stylesDirty = ref false,
       nextPicIdx = ref 1, nextObjIdx = ref 1}
    end

  fun editDocument (doc : document) : editor =
    let
      val pkg = #pkg doc
      val cDoc = contentXmlOf doc
      val sDocOpt = stylesXmlOptOf doc
      val picCount = List.length (List.filter (String.isPrefix "Pictures/") (OdfPackage.listEntries pkg))
      val objCount = List.length (OdfPackage.subdocuments pkg)
    in
      {pkgEd = OdfPackage.editPackage pkg, ownsEd = true, version = OdfPackage.versionOf pkg,
       contentDoc = ref cDoc, stylesDoc = ref sDocOpt, stylesDirty = ref false,
       nextPicIdx = ref (picCount + 1), nextObjIdx = ref (objCount + 1)}
    end

  fun editBytes bv = editDocument (openBytes bv)
  fun editFile path = editDocument (openFile path)
  fun closeEditor (ed : editor) = if #ownsEd ed then OdfPackage.closeEditor (#pkgEd ed) else ()
  fun packageEditor (ed : editor) = #pkgEd ed

  fun updateOfficeText (ed : editor, f : Xml.element -> Xml.element) : unit =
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

  fun appendBodyNode (ed : editor, node : Xml.node) : unit =
    updateOfficeText (ed, fn ot =>
      {name = #name ot, namespaces = #namespaces ot, attributes = #attributes ot,
       children = #children ot @ [node]})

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
        List.map (fn r =>
          #node tblNs "table-row" []
            (List.map (fn cellTxt =>
              #node tblNs "table-cell" [#attr offNs ("value-type", "string")]
                [#node tNs "p" [] (encodeWhitespaceNodes cellTxt)]) r)) rows
    in
      appendBodyNode (ed, #node tblNs "table" [#attr tblNs ("name", name)] (colNode :: rowNodes))
    end

  fun setTableCellText (ed : editor) {tableIdx : int, row : int, col : int, text : string} : bool =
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

  fun replaceText (ed : editor) {find : string, replace : string} : int =
    let
      val total = ref 0
      fun walkElem (el : Xml.element) : Xml.element =
        let
          val uri = Option.getOpt (#uri (#name el), "")
          val loc = #localName (#name el)
        in
          if uri = OdfNs.nsText andalso (loc = "p" orelse loc = "h") then
            let
              val txt = decodeWhitespaceNodes (#children el)
              val (txt', cnt) = replaceAllSub (txt, find, replace)
            in
              if cnt = 0 then el
              else
                (total := !total + cnt;
                 {name = #name el, namespaces = #namespaces el, attributes = #attributes el,
                  children = encodeWhitespaceNodes txt'})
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
              #node tNs "user-field-decls" [] [declNode] :: #children ot
        in
          {name = #name ot, namespaces = #namespaces ot, attributes = #attributes ot, children = children'}
        end)
    end

  fun addImage (ed : editor) {bytes : Word8Vector.vector, widthMm : real option, heightMm : real option, caption : string option} : string =
    let
      val idx = !(#nextPicIdx ed)
      val () = #nextPicIdx ed := idx + 1
      val (mt, ext, wDef, hDef) =
        case OdfDraw.probeImageMm bytes of
          SOME {mediaType, extension, widthMm = w, heightMm = h} => (mediaType, extension, w, h)
        | NONE => ("application/octet-stream", "bin", 50.0, 50.0)
      val path = "Pictures/img" ^ Int.toString idx ^ "." ^ ext
      val () = OdfPackage.setEntryBytes (#pkgEd ed) {path = path, mediaType = mt, data = bytes}
      val w = Option.getOpt (widthMm, wDef)
      val h = Option.getOpt (heightMm, hDef)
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
      val idx = !(#nextObjIdx ed)
      val () = #nextObjIdx ed := idx + 1
      val prefix = "Object " ^ Int.toString idx ^ "/"
      val contentPath = prefix ^ "content.xml"
      val mathDoc = OdfMath.writeDocument formula
      val () = OdfPackage.setEntryXml (#pkgEd ed) {path = contentPath, mediaType = "text/xml", doc = mathDoc}
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val dNs = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val svgNs = XmlBuild.ns {prefix = SOME "svg", uri = OdfNs.nsSvg}
      val xlNs = XmlBuild.ns {prefix = SOME "xlink", uri = OdfNs.nsXlink}
      val frame =
        #node dNs "frame" [
          #attr dNs ("name", "Formula" ^ Int.toString idx),
          #attr tNs ("anchor-type", "as-char"),
          #attr svgNs ("width", OdfUnit.formatLength {value = widthMm, unit = OdfUnit.Mm}),
          #attr svgNs ("height", OdfUnit.formatLength {value = heightMm, unit = OdfUnit.Mm})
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
        in {name = #name ms, namespaces = #namespaces ms, attributes = #attributes ms, children = ch'} end
      val root = #root sDoc
      val root' =
        {name = #name root, namespaces = #namespaces root, attributes = #attributes root,
         children = List.map (fn n =>
           case n of
             Xml.Element ch =>
               if #uri (#name ch) = SOME OdfNs.nsOffice andalso #localName (#name ch) = "master-styles" then
                 Xml.Element (updMasters ch)
               else n
           | _ => n) (#children root)}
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

  (* Tracked-change resolution (acceptAllRevisions / rejectAllRevisions) *)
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

            val skipIns = ref false
            fun filterNodes (ns : Xml.node list) : Xml.node list =
              List.concat (List.map (fn n =>
                case n of
                  Xml.Element ch =>
                    let val uri = Option.getOpt (#uri (#name ch), "")
                        val loc = #localName (#name ch)
                    in
                      if uri = OdfNs.nsText andalso loc = "tracked-changes" then []
                      else if uri = OdfNs.nsText andalso loc = "change-start" then
                        let val cid = Option.getOpt (Xml.attrValQ (ch, {uri = SOME OdfNs.nsText, localName = "change-id"}), "")
                        in if not accept andalso StringSet.member (!insSet, cid) then skipIns := true else (); [] end
                      else if uri = OdfNs.nsText andalso loc = "change-end" then
                        (skipIns := false; [])
                      else if uri = OdfNs.nsText andalso loc = "change" then
                        let val cid = Option.getOpt (Xml.attrValQ (ch, {uri = SOME OdfNs.nsText, localName = "change-id"}), "")
                        in
                          if not accept then Option.getOpt (StringMap.find (!delMap, cid), [])
                          else []
                        end
                      else if !skipIns then []
                      else [Xml.Element {name = #name ch, namespaces = #namespaces ch, attributes = #attributes ch,
                                         children = filterNodes (#children ch)}]
                    end
                | other => if !skipIns then [] else [other]) ns)
          in
            {name = #name ot, namespaces = #namespaces ot, attributes = #attributes ot,
             children = filterNodes (#children ot)}
          end)
    in !count end

  fun acceptAllRevisions ed = resolveChanges (ed, true)
  fun rejectAllRevisions ed = resolveChanges (ed, false)

  fun flushEditor (ed : editor) : unit =
    (OdfPackage.setEntryXml (#pkgEd ed) {path = "content.xml", mediaType = "text/xml", doc = !(#contentDoc ed)};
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
