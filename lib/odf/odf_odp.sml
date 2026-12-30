(* OASIS ODF Part 3 Presentations (.odp/.otp/.fodp) and Drawings (.odg/.otg/.fodg)
   reader, creator, and lossless surgical editor (docs/plans/lib/odf.md, M9).

   Implements: ODF_ODP *)
structure OdfOdp :> ODF_ODP =
struct
  type page = {
    index : int,
    name : string,
    masterPageName : string option,
    layoutName : string option,
    shapes : OdfDraw.shape list,
    notes : string option,
    transition : string option
  }

  type deck = {
    pkg : OdfPackage.package,
    ownsPkg : bool
  }

  type editor = {
    pkgEd : OdfPackage.editor,
    ownedPkg : OdfPackage.package option,
    ownsEd : bool,
    isDraw : bool,
    version : OdfNs.odf_version,
    contentDoc : Xml.document ref,
    usedPaths : StringSet.set ref,
    nextPicIdx : int ref
  }

  val maxWalkDepth = 256

  fun fromPackage pkg : deck = {pkg = pkg, ownsPkg = false}
  fun openBytes bv : deck = {pkg = OdfPackage.openBytes bv, ownsPkg = true}
  fun openFile path : deck = {pkg = OdfPackage.openFile path, ownsPkg = true}
  fun close ({pkg, ownsPkg} : deck) = if ownsPkg then OdfPackage.close pkg else ()
  fun packageOf ({pkg, ...} : deck) = pkg

  fun isDrawing (d : deck) : bool =
    case OdfPackage.kindOf (#pkg d) of
      OdfNs.Graphics => true
    | OdfNs.GraphicsTemplate => true
    | _ => false

  fun contentXmlOf (d : deck) : Xml.document = OdfPackage.readEntryXml (#pkg d, "content.xml")
  fun stylesXmlOptOf (d : deck) : Xml.document option =
    if OdfPackage.hasEntry (#pkg d, "styles.xml") then SOME (OdfPackage.readEntryXml (#pkg d, "styles.xml")) else NONE

  fun styleSheet d = OdfStyle.parseStyleSheet {stylesXml = stylesXmlOptOf d, contentXml = SOME (contentXmlOf d)}

  fun findBodyContainer (doc : Xml.document) : Xml.element option =
    case Xml.findChild (#root doc, {uri = SOME OdfNs.nsOffice, localName = "body"}) of
      NONE => NONE
    | SOME b =>
        (case Xml.findChild (b, {uri = SOME OdfNs.nsOffice, localName = "presentation"}) of
           SOME p => SOME p
         | NONE => Xml.findChild (b, {uri = SOME OdfNs.nsOffice, localName = "drawing"}))

  fun parseNotesText (pageEl : Xml.element) : string option =
    case Xml.findChild (pageEl, {uri = SOME OdfNs.nsPresentation, localName = "notes"}) of
      NONE => NONE
    | SOME ne =>
        let
          val shapes = OdfDraw.parseShapes ne
          val txts = List.filter (fn s => s <> "") (List.map OdfDraw.extractShapeText shapes)
        in if null txts then NONE else SOME (String.concatWith "\n" txts) end

  (* Index smil:type transitions from <style:drawing-page-properties> in styles/automatic-styles. *)
  fun buildTransitionMap (stylesOpt : Xml.document option, contentDoc : Xml.document) : string StringMap.map =
    let
      val mRef = ref StringMap.empty
      fun ingestContainer (cont : Xml.element) =
        List.app (fn ch =>
          if #uri (#name ch) = SOME OdfNs.nsStyle andalso #localName (#name ch) = "style" then
            case Xml.attrValQ (ch, {uri = SOME OdfNs.nsStyle, localName = "name"}) of
              NONE => ()
            | SOME nm =>
                (case Xml.findChild (ch, {uri = SOME OdfNs.nsStyle, localName = "drawing-page-properties"}) of
                   NONE => ()
                 | SOME dpp =>
                     (case Xml.attrValQ (dpp, {uri = SOME OdfNs.nsSmil, localName = "type"}) of
                        SOME tr => mRef := StringMap.insert (!mRef, nm, tr)
                      | NONE => ()))
          else ()) (Xml.childElements cont)
      fun ingestDoc (d : Xml.document) =
        let val root = #root d
        in
          Option.app ingestContainer (Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "styles"}));
          Option.app ingestContainer (Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "automatic-styles"}))
        end
      val () = Option.app ingestDoc stylesOpt
      val () = ingestDoc contentDoc
    in !mRef end

  fun pagesFromDocs (stylesOpt : Xml.document option, doc : Xml.document) : page list =
    case findBodyContainer doc of
      NONE => []
    | SOME cont =>
        let
          val transMap = buildTransitionMap (stylesOpt, doc)
          val pEls = Xml.findChildren (cont, {uri = SOME OdfNs.nsDraw, localName = "page"})
          fun pageTransition (pe : Xml.element) : string option =
            case Xml.attrValQ (pe, {uri = SOME OdfNs.nsSmil, localName = "type"}) of
              SOME t => SOME t
            | NONE =>
                Option.mapPartial (fn sn => StringMap.find (transMap, sn))
                  (Xml.attrValQ (pe, {uri = SOME OdfNs.nsDraw, localName = "style-name"}))
          fun go (_, [], acc) = List.rev acc
            | go (i, pe :: rest, acc) =
                let
                  val pg : page = {
                    index = i,
                    name = Option.getOpt (Xml.attrValQ (pe, {uri = SOME OdfNs.nsDraw, localName = "name"}), "page" ^ Int.toString (i + 1)),
                    masterPageName = Xml.attrValQ (pe, {uri = SOME OdfNs.nsDraw, localName = "master-page-name"}),
                    layoutName = Xml.attrValQ (pe, {uri = SOME OdfNs.nsPresentation, localName = "presentation-page-layout-name"}),
                    shapes = OdfDraw.parseShapes pe,
                    notes = parseNotesText pe,
                    transition = pageTransition pe
                  }
                in go (i + 1, rest, pg :: acc) end
        in go (0, pEls, []) end

  fun pages d = pagesFromDocs (stylesXmlOptOf d, contentXmlOf d)

  fun pageCount (d : deck) : int =
    case findBodyContainer (contentXmlOf d) of
      NONE => 0
    | SOME cont => length (Xml.findChildren (cont, {uri = SOME OdfNs.nsDraw, localName = "page"}))

  fun extractText (d : deck) : string =
    String.concatWith "\n\n" (List.map (fn pg =>
      let
        val shapeTxts = List.filter (fn s => s <> "") (List.map OdfDraw.extractShapeText (#shapes pg))
        val noteTxts = case #notes pg of SOME n => ["[Notes] " ^ n] | NONE => []
      in String.concatWith "\n" (shapeTxts @ noteTxts) end) (pages d))

  fun toPretty (d : deck) : unit Pretty.doc =
    Pretty.concat [
      Pretty.text ((if isDrawing d then "ODG" else "ODP") ^ " (" ^ Int.toString (pageCount d) ^ " pages)"),
      Pretty.hardline,
      OdfPackage.toPretty (packageOf d)
    ]

  (* ---- Creation & Lossless Surgical Editor ---- *)

  fun makeEmptyDeckContent (isDraw : bool, ver : OdfNs.odf_version) : Xml.document =
    let
      val office = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val style  = XmlBuild.ns {prefix = SOME "style", uri = OdfNs.nsStyle}
      val text   = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val draw   = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val pres   = XmlBuild.ns {prefix = SOME "presentation", uri = OdfNs.nsPresentation}
      val svg    = XmlBuild.ns {prefix = SOME "svg", uri = OdfNs.nsSvg}
      val xlink  = XmlBuild.ns {prefix = SOME "xlink", uri = OdfNs.nsXlink}
      val bodyLoc = if isDraw then "drawing" else "presentation"
      val root =
        #el office "document-content"
          [#decl office, #decl style, #decl text, #decl draw, #decl pres, #decl svg, #decl xlink,
           #attr office ("version", OdfNs.versionToString ver)]
          [#node office "automatic-styles" [] [],
           #node office "body" [] [#node office bodyLoc [] []]]
    in
      {version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
       baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []}
    end

  fun makeEmptyDeckStyles (ver : OdfNs.odf_version) : Xml.document =
    let
      val office = XmlBuild.ns {prefix = SOME "office", uri = OdfNs.nsOffice}
      val style  = XmlBuild.ns {prefix = SOME "style", uri = OdfNs.nsStyle}
      val fo     = XmlBuild.ns {prefix = SOME "fo", uri = OdfNs.nsFo}
      val root =
        #el office "document-styles"
          [#decl office, #decl style, #decl fo,
           #attr office ("version", OdfNs.versionToString ver)]
          [#node office "styles" [] [],
           #node office "automatic-styles" [] [
             #node style "page-layout" [#attr style ("name", "PM1")] [
               #node style "page-layout-properties" [
                 #attr fo ("page-width", "280mm"), #attr fo ("page-height", "210mm"),
                 #attr style ("print-orientation", "landscape")
               ] []
             ]
           ],
           #node office "master-styles" [] [
             #node style "master-page" [#attr style ("name", "Default"), #attr style ("page-layout-name", "PM1")] []
           ]]
    in
      {version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = NONE,
       baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []}
    end

  fun createEditorKind (isDraw : bool, version : OdfNs.odf_version) : editor =
    let
      val kind = if isDraw then OdfNs.Graphics else OdfNs.Presentation
      val pkgEd = OdfPackage.emptyEditor {kind = kind, version = version}
      val cDoc = makeEmptyDeckContent (isDraw, version)
      val sDoc = makeEmptyDeckStyles version
      val () = OdfPackage.setEntryXml pkgEd {path = "styles.xml", mediaType = "text/xml", doc = sDoc}
      val () = OdfPackage.setMetadata pkgEd OdfMeta.emptyMeta
    in
      {pkgEd = pkgEd, ownedPkg = NONE, ownsEd = true, isDraw = isDraw, version = version,
       contentDoc = ref cDoc, usedPaths = ref StringSet.empty, nextPicIdx = ref 1}
    end

  fun createPresentationEditor {version} = createEditorKind (false, version)
  fun createDrawingEditor {version} = createEditorKind (true, version)

  fun normPathKey (p : string) : string =
    let
      val n = String.size p
      val trimmed = if n > 0 andalso String.sub (p, n - 1) = #"/" then String.substring (p, 0, n - 1) else p
    in Ascii.toLower trimmed end

  fun editPackageWithOwnership (pkg : OdfPackage.package, owned : bool) : editor =
    let
      val d = fromPackage pkg
      val cDoc = contentXmlOf d
      val entries = OdfPackage.listEntries pkg
      val used = List.foldl (fn (p, acc) => StringSet.add (acc, normPathKey p)) StringSet.empty entries
      val picCount = List.length (List.filter (fn p => String.isPrefix "pictures/" (Ascii.toLower p)) entries)
    in
      {pkgEd = OdfPackage.editPackage pkg,
       ownedPkg = if owned then SOME pkg else NONE,
       ownsEd = true,
       isDraw = isDrawing d,
       version = OdfPackage.versionOf pkg,
       contentDoc = ref cDoc,
       usedPaths = ref used,
       nextPicIdx = ref (picCount + 1)}
    end
    handle ex => (if owned then OdfPackage.close pkg else (); raise ex)

  fun editDeck (d : deck) : editor = editPackageWithOwnership (#pkg d, false)
  fun editBytes bv = editPackageWithOwnership (OdfPackage.openBytes bv, true)
  fun editFile path = editPackageWithOwnership (OdfPackage.openFile path, true)

  fun closeEditor (ed : editor) =
    (if #ownsEd ed then OdfPackage.closeEditor (#pkgEd ed) else ();
     Option.app OdfPackage.close (#ownedPkg ed))

  fun packageEditor (ed : editor) = #pkgEd ed

  fun updateBodyContainer (ed : editor, f : Xml.element -> Xml.element) : unit =
    let
      val doc = !(#contentDoc ed)
      val targetLoc = if #isDraw ed then "drawing" else "presentation"
      fun mapBody (el : Xml.element) =
        {name = #name el, namespaces = #namespaces el, attributes = #attributes el,
         children = List.map (fn n =>
           case n of
             Xml.Element ch =>
               if #uri (#name ch) = SOME OdfNs.nsOffice andalso
                  (#localName (#name ch) = targetLoc orelse #localName (#name ch) = "presentation" orelse #localName (#name ch) = "drawing") then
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

  fun fmtMm x = OdfUnit.formatLength {value = if Real.isFinite x then x else 0.0, unit = OdfUnit.Mm}
  fun fmtNonNegMm x = OdfUnit.formatLength {value = if Real.isFinite x andalso x > 0.0 then x else 0.0, unit = OdfUnit.Mm}

  fun boxAttrs ({x, y, width, height} : OdfDraw.box_mm) =
    let val svg = XmlBuild.ns {prefix = SOME "svg", uri = OdfNs.nsSvg}
    in [#attr svg ("x", fmtMm x), #attr svg ("y", fmtMm y),
        #attr svg ("width", fmtNonNegMm width), #attr svg ("height", fmtNonNegMm height)] end

  fun isTrailingDeckNode (Xml.Element ch) =
        let
          val uri = Option.getOpt (#uri (#name ch), "")
          val loc = #localName (#name ch)
        in
          (uri = OdfNs.nsPresentation andalso loc = "settings")
          orelse (uri = OdfNs.nsTable andalso
                  (loc = "named-expressions" orelse loc = "database-ranges"
                   orelse loc = "data-pilot-tables" orelse loc = "consolidation" orelse loc = "dde-links"))
        end
    | isTrailingDeckNode _ = false

  fun insertPageNode (children : Xml.node list, pageNode : Xml.node) : Xml.node list =
    let
      fun lp ([], acc) = List.rev (pageNode :: acc)
        | lp (n :: rest, acc) =
            if isTrailingDeckNode n then List.rev acc @ (pageNode :: n :: rest)
            else lp (rest, n :: acc)
    in lp (children, []) end

  fun addBlankPage (ed : editor) (name : string) : int =
    let
      val draw = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val newIdx = ref 0
      val pageNode = #node draw "page" [#attr draw ("name", name), #attr draw ("master-page-name", "Default")] []
      val () =
        updateBodyContainer (ed, fn cont =>
          let
            val curCnt = length (Xml.findChildren (cont, {uri = SOME OdfNs.nsDraw, localName = "page"}))
            val () = newIdx := curCnt
          in {name = #name cont, namespaces = #namespaces cont, attributes = #attributes cont,
              children = insertPageNode (#children cont, pageNode)} end)
    in !newIdx end

  fun makeNotesNode (txt : string) : Xml.node =
    let
      val pres = XmlBuild.ns {prefix = SOME "presentation", uri = OdfNs.nsPresentation}
      val draw = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val text = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
    in
      #node pres "notes" [] [
        #node draw "frame" ([#attr pres ("class", "notes")] @ boxAttrs {x = 20.0, y = 140.0, width = 170.0, height = 100.0}) [
          #node draw "text-box" [] [#node text "p" [] (OdfOdt.encodeWhitespaceNodes txt)]
        ]
      ]
    end

  fun addTitleAndBodySlide (ed : editor) {name : string, title : string, bullets : string list, notes : string option} : int =
    let
      val draw = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val pres = XmlBuild.ns {prefix = SOME "presentation", uri = OdfNs.nsPresentation}
      val text = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val titleFrame =
        #node draw "frame" ([#attr pres ("class", "title")] @ boxAttrs {x = 14.0, y = 8.0, width = 252.0, height = 35.0}) [
          #node draw "text-box" [] [#node text "p" [] (OdfOdt.encodeWhitespaceNodes title)]
        ]
      val bodyPs = List.map (fn b => #node text "p" [] (OdfOdt.encodeWhitespaceNodes b)) bullets
      val bodyFrame =
        #node draw "frame" ([#attr pres ("class", "outline")] @ boxAttrs {x = 14.0, y = 48.0, width = 252.0, height = 140.0}) [
          #node draw "text-box" [] bodyPs
        ]
      val noteNodes = case notes of SOME n => [makeNotesNode n] | NONE => []
      val pageNode =
        #node draw "page" [#attr draw ("name", name), #attr draw ("master-page-name", "Default")]
          ([titleFrame, bodyFrame] @ noteNodes)
      val newIdx = ref 0
      val () =
        updateBodyContainer (ed, fn cont =>
          let
            val curCnt = length (Xml.findChildren (cont, {uri = SOME OdfNs.nsDraw, localName = "page"}))
            val () = newIdx := curCnt
          in {name = #name cont, namespaces = #namespaces cont, attributes = #attributes cont,
              children = insertPageNode (#children cont, pageNode)} end)
    in !newIdx end

  fun stripXmlIds (el : Xml.element) : Xml.element =
    let
      val attrs' = List.filter (fn a =>
        not (#uri (#name a) = SOME XmlName.xmlNamespace andalso #localName (#name a) = "id")) (#attributes el)
      val ch' = List.map (fn Xml.Element c => Xml.Element (stripXmlIds c) | n => n) (#children el)
    in
      {name = #name el, namespaces = #namespaces el, attributes = attrs', children = ch'}
    end

  fun clonePage (ed : editor) {pageIdx : int, newName : string} : int =
    let
      val newIdx = ref ~1
      val () =
        updateBodyContainer (ed, fn cont =>
          let
            val pEls = Xml.findChildren (cont, {uri = SOME OdfNs.nsDraw, localName = "page"})
          in
            if pageIdx < 0 orelse pageIdx >= length pEls then cont
            else
              let
                val orig = stripXmlIds (List.nth (pEls, pageIdx))
                val attrs' =
                  List.filter (fn a => not (#uri (#name a) = SOME OdfNs.nsDraw andalso #localName (#name a) = "name")) (#attributes orig)
                  @ [{name = {uri = SOME OdfNs.nsDraw, localName = "name", prefix = SOME "draw"},
                      value = newName, attrType = XmlDtd.CData, specified = true}]
                val cloned = {name = #name orig, namespaces = #namespaces orig, attributes = attrs', children = #children orig}
                val () = newIdx := length pEls
              in {name = #name cont, namespaces = #namespaces cont, attributes = #attributes cont,
                  children = insertPageNode (#children cont, Xml.Element cloned)} end
          end)
    in !newIdx end

  fun removePage (ed : editor) (pageIdx : int) : bool =
    let
      val removed = ref false
      val () =
        updateBodyContainer (ed, fn cont =>
          let
            val idx = ref 0
            val ch' = List.filter (fn n =>
              case n of
                Xml.Element ch =>
                  if #uri (#name ch) = SOME OdfNs.nsDraw andalso #localName (#name ch) = "page" then
                    let val i = !idx val () = idx := i + 1
                    in if i = pageIdx then (removed := true; false) else true end
                  else true
              | _ => true) (#children cont)
          in {name = #name cont, namespaces = #namespaces cont, attributes = #attributes cont, children = ch'} end)
    in !removed end

  fun reorderPages (ed : editor) (newOrder : int list) : unit =
    updateBodyContainer (ed, fn cont =>
      let
        fun isPageNode (Xml.Element ch) =
              #uri (#name ch) = SOME OdfNs.nsDraw andalso #localName (#name ch) = "page"
          | isPageNode _ = false
        val pEls = Vector.fromList (Xml.findChildren (cont, {uri = SOME OdfNs.nsDraw, localName = "page"}))
        val n = Vector.length pEls
        fun splitNonPages ([], _, befRev, aftRev) = (List.rev befRev, List.rev aftRev)
          | splitNonPages (node :: rest, sawPage, befRev, aftRev) =
              if isPageNode node then splitNonPages (rest, true, befRev, aftRev)
              else if isTrailingDeckNode node orelse sawPage then
                splitNonPages (rest, sawPage, befRev, node :: aftRev)
              else
                splitNonPages (rest, sawPage, node :: befRev, aftRev)
        val (beforePages, afterPages) = splitNonPages (#children cont, false, [], [])
        val reordered = List.mapPartial (fn i => if i >= 0 andalso i < n then SOME (Xml.Element (Vector.sub (pEls, i))) else NONE) newOrder
      in {name = #name cont, namespaces = #namespaces cont, attributes = #attributes cont,
          children = beforePages @ reordered @ afterPages} end)

  fun updatePageAt (ed : editor, pageIdx : int, f : Xml.element -> Xml.element) : bool =
    let
      val found = ref false
      val () =
        updateBodyContainer (ed, fn cont =>
          let
            val idx = ref 0
            val ch' = List.map (fn n =>
              case n of
                Xml.Element ch =>
                  if #uri (#name ch) = SOME OdfNs.nsDraw andalso #localName (#name ch) = "page" then
                    let val i = !idx val () = idx := i + 1
                    in if i = pageIdx then (found := true; Xml.Element (f ch)) else n end
                  else n
              | _ => n) (#children cont)
          in {name = #name cont, namespaces = #namespaces cont, attributes = #attributes cont, children = ch'} end)
    in !found end

  fun setSlideNotes (ed : editor) {pageIdx : int, notes : string} : bool =
    updatePageAt (ed, pageIdx, fn pe =>
      let
        val kept = List.filter (fn Xml.Element ch =>
          not (#uri (#name ch) = SOME OdfNs.nsPresentation andalso #localName (#name ch) = "notes")
        | _ => true) (#children pe)
      in {name = #name pe, namespaces = #namespaces pe, attributes = #attributes pe, children = kept @ [makeNotesNode notes]} end)

  fun replaceAllSub (hay : string, needle : string, rep : string) : string * int =
    let
      val hn = size hay val nn = size needle
    in
      if nn = 0 orelse nn > hn then (hay, 0)
      else
        let
          val buf = CharBuf.new hn
          fun matchAt i =
            let fun lp k = k >= nn orelse (String.sub (hay, i + k) = String.sub (needle, k) andalso lp (k + 1))
            in lp 0 end
          fun loop (i, cnt) =
            if i > hn - nn then (CharBuf.pushString (buf, String.extract (hay, i, NONE)); (CharBuf.toString buf, cnt))
            else if matchAt i then (CharBuf.pushString (buf, rep); loop (i + nn, cnt + 1))
            else (CharBuf.pushChar (buf, String.sub (hay, i)); loop (i + 1, cnt))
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
                      val txt = OdfOdt.decodeWhitespaceNodes run
                      val (txt', cnt) = replaceAllSub (txt, find, replace)
                    in
                      if cnt = 0 then (List.revAppend (run, outRev), cntAcc)
                      else (List.revAppend (OdfOdt.encodeWhitespaceNodes txt', outRev), cntAcc + cnt)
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

        fun walk (el : Xml.element) : Xml.element =
          if #uri (#name el) = SOME OdfNs.nsText andalso (#localName (#name el) = "p" orelse #localName (#name el) = "h") then
            let
              val (ch1, cnt1) = replaceRuns (0, #children el)
            in
              if cnt1 > 0 then
                (total := !total + cnt1;
                 {name = #name el, namespaces = #namespaces el, attributes = #attributes el, children = ch1})
              else
                let
                  val txt = OdfOdt.decodeWhitespaceNodes (#children el)
                  val (txt', cnt2) = replaceAllSub (txt, find, replace)
                in
                  if cnt2 = 0 then el
                  else
                    let val preserved = collectOpaqueInline (#children el)
                    in
                      total := !total + cnt2;
                      {name = #name el, namespaces = #namespaces el, attributes = #attributes el,
                       children = OdfOdt.encodeWhitespaceNodes txt' @ preserved}
                    end
                end
            end
          else
            {name = #name el, namespaces = #namespaces el, attributes = #attributes el,
             children = List.map (fn Xml.Element c => Xml.Element (walk c) | n => n) (#children el)}
        val () = updateBodyContainer (ed, walk)
      in !total end

  (* Insert a shape element into `<draw:page>` BEFORE `<presentation:notes>` so
     the element order always conforms to OASIS ODF 1.3 RELAX NG! *)
  fun insertShapeNode (children : Xml.node list, shapeNode : Xml.node) : Xml.node list =
    let
      fun isTrailing (Xml.Element ch) =
            #uri (#name ch) = SOME OdfNs.nsPresentation andalso #localName (#name ch) = "notes"
        | isTrailing _ = false
      fun lp ([], acc) = List.rev (shapeNode :: acc)
        | lp (n :: rest, acc) =
            if isTrailing n then List.rev acc @ (shapeNode :: n :: rest)
            else lp (rest, n :: acc)
    in lp (children, []) end

  fun addRectShape (ed : editor) {pageIdx : int, name : string, box : OdfDraw.box_mm, text : string option} : bool =
    let
      val draw = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val tNs = XmlBuild.ns {prefix = SOME "text", uri = OdfNs.nsText}
      val ch = case text of NONE => [] | SOME s => [#node tNs "p" [] (OdfOdt.encodeWhitespaceNodes s)]
      val node = #node draw "rect" (#attr draw ("name", name) :: boxAttrs box) ch
    in
      updatePageAt (ed, pageIdx, fn pe =>
        {name = #name pe, namespaces = #namespaces pe, attributes = #attributes pe,
         children = insertShapeNode (#children pe, node)})
    end

  fun addPathShape (ed : editor) {pageIdx : int, name : string, box : OdfDraw.box_mm, viewBox : string, svgD : string} : bool =
    let
      val draw = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val svg = XmlBuild.ns {prefix = SOME "svg", uri = OdfNs.nsSvg}
      val node =
        #node draw "path"
          ([#attr draw ("name", name)] @ boxAttrs box @ [#attr svg ("viewBox", viewBox), #attr svg ("d", svgD)]) []
    in
      updatePageAt (ed, pageIdx, fn pe =>
        {name = #name pe, namespaces = #namespaces pe, attributes = #attributes pe,
         children = insertShapeNode (#children pe, node)})
    end

  fun allocUniquePicPath (ed : editor, ext : string) : int * string =
    let
      fun lp idx =
        let
          val path = "Pictures/slide_img" ^ Int.toString idx ^ "." ^ ext
          val k = normPathKey path
        in
          if StringSet.member (!(#usedPaths ed), k) then lp (idx + 1)
          else (#nextPicIdx ed := idx + 1; #usedPaths ed := StringSet.add (!(#usedPaths ed), k); (idx, path))
        end
    in lp (!(#nextPicIdx ed)) end

  fun addImage (ed : editor) {pageIdx : int, box : OdfDraw.box_mm, bytes : Word8Vector.vector} : string option =
    let
      val (mt, ext) =
        case OdfDraw.probeImageMm bytes of
          SOME {mediaType, extension, ...} => (mediaType, extension)
        | NONE => ("application/octet-stream", "bin")
      val (idx, path) = allocUniquePicPath (ed, ext)
      val draw = XmlBuild.ns {prefix = SOME "draw", uri = OdfNs.nsDraw}
      val xl = XmlBuild.ns {prefix = SOME "xlink", uri = OdfNs.nsXlink}
      val frame =
        #node draw "frame" ([#attr draw ("name", "Image" ^ Int.toString idx)] @ boxAttrs box) [
          #node draw "image" [
            #attr xl ("href", path), #attr xl ("type", "simple"),
            #attr xl ("show", "embed"), #attr xl ("actuate", "onLoad")
          ] []
        ]
      val ok =
        updatePageAt (ed, pageIdx, fn pe =>
          {name = #name pe, namespaces = #namespaces pe, attributes = #attributes pe,
           children = insertShapeNode (#children pe, frame)})
    in
      if ok then (OdfPackage.setEntryBytes (#pkgEd ed) {path = path, mediaType = mt, data = bytes}; SOME path)
      else NONE
    end

  fun flushEditor (ed : editor) : unit =
    OdfPackage.setEntryXml (#pkgEd ed) {path = "content.xml", mediaType = "text/xml", doc = !(#contentDoc ed)}

  fun commitToBytes opts ed = (flushEditor ed; OdfPackage.commitToBytes opts (#pkgEd ed))
  fun commitToFile opts ed p = (flushEditor ed; OdfPackage.commitToFile opts (#pkgEd ed) p)
  fun commitAtomic opts ed p = (flushEditor ed; OdfPackage.commitAtomic opts (#pkgEd ed) p)
  fun commitToFlatXml ed = (flushEditor ed; OdfPackage.commitToFlatXml (#pkgEd ed))
end
