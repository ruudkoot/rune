(* ODF Part 3 sections 16-20 Style Registry and Inheritance Cascade
   (docs/plans/lib/odf.md, M4).

   Implements: ODF_STYLE *)
structure OdfStyle :> ODF_STYLE =
struct
  datatype style_family =
      FamParagraph | FamText | FamSection | FamTable | FamTableColumn
    | FamTableRow | FamTableCell | FamGraphic | FamPresentation
    | FamDrawingPage | FamChart | FamRuby | FamOther of string

  type text_props = {
    fontName : string option,
    fontSizePt : real option,
    bold : bool option,
    italic : bool option,
    underline : string option,
    strike : string option,
    color : Color.t option,
    backgroundColor : Color.t option,
    language : string option,
    country : string option
  }

  type para_props = {
    align : string option,
    marginTopPt : real option,
    marginBottomPt : real option,
    marginLeftPt : real option,
    marginRightPt : real option,
    textIndentPt : real option,
    lineHeight : string option,
    breakBefore : string option,
    keepWithNext : bool option,
    backgroundColor : Color.t option
  }

  type page_layout = {
    name : string,
    widthMm : real,
    heightMm : real,
    landscape : bool,
    marginTopMm : real,
    marginBottomMm : real,
    marginLeftMm : real,
    marginRightMm : real
  }

  type master_page = {
    name : string,
    pageLayoutName : string option,
    nextStyleName : string option,
    headerXml : Xml.element option,
    footerXml : Xml.element option
  }

  type style_def = {
    name : string,
    displayName : string option,
    family : style_family,
    parentStyleName : string option,
    dataStyleName : string option,
    masterPageName : string option,
    isDefault : bool,
    isAutomatic : bool,
    textProps : text_props,
    paraProps : para_props,
    raw : Xml.element option
  }

  type style_sheet = {
    styles : style_def StringMap.map,    (* key: familyStr ^ "\000" ^ name *)
    defaults : style_def StringMap.map,  (* key: familyStr *)
    layouts : page_layout list,
    masters : master_page list
  }

  val emptyTextProps : text_props = {
    fontName = NONE, fontSizePt = NONE, bold = NONE, italic = NONE,
    underline = NONE, strike = NONE, color = NONE, backgroundColor = NONE,
    language = NONE, country = NONE
  }

  val emptyParaProps : para_props = {
    align = NONE, marginTopPt = NONE, marginBottomPt = NONE,
    marginLeftPt = NONE, marginRightPt = NONE, textIndentPt = NONE,
    lineHeight = NONE, breakBefore = NONE, keepWithNext = NONE,
    backgroundColor = NONE
  }

  val emptyStyleSheet : style_sheet = {
    styles = StringMap.empty, defaults = StringMap.empty, layouts = [], masters = []
  }

  fun parseFamily s =
    case Ascii.trim s of
      "paragraph" => FamParagraph
    | "text" => FamText
    | "section" => FamSection
    | "table" => FamTable
    | "table-column" => FamTableColumn
    | "table-row" => FamTableRow
    | "table-cell" => FamTableCell
    | "graphic" => FamGraphic
    | "presentation" => FamPresentation
    | "drawing-page" => FamDrawingPage
    | "chart" => FamChart
    | "ruby" => FamRuby
    | other => FamOther other

  fun familyToString f =
    case f of
      FamParagraph => "paragraph"
    | FamText => "text"
    | FamSection => "section"
    | FamTable => "table"
    | FamTableColumn => "table-column"
    | FamTableRow => "table-row"
    | FamTableCell => "table-cell"
    | FamGraphic => "graphic"
    | FamPresentation => "presentation"
    | FamDrawingPage => "drawing-page"
    | FamChart => "chart"
    | FamRuby => "ruby"
    | FamOther s => s

  fun styleKey (f : style_family, nm : string) = familyToString f ^ "\000" ^ nm

  fun attrQ (el, ns, loc) = Xml.attrValQ (el, {uri = SOME ns, localName = loc})
  fun optPt (el, ns, loc) = Option.map OdfUnit.toPt (Option.mapPartial OdfUnit.parseLength (attrQ (el, ns, loc)))
  fun optMm (el, ns, loc, def) =
    case Option.mapPartial OdfUnit.parseLength (attrQ (el, ns, loc)) of
      SOME l => OdfUnit.toMm l
    | NONE => def

  fun parseTextProps (el : Xml.element) : text_props =
    {
      fontName = case attrQ (el, OdfNs.nsStyle, "font-name") of SOME s => SOME s | NONE => attrQ (el, OdfNs.nsFo, "font-family"),
      fontSizePt = optPt (el, OdfNs.nsFo, "font-size"),
      bold = Option.map (fn w => w = "bold" orelse w = "700" orelse w = "800" orelse w = "900") (attrQ (el, OdfNs.nsFo, "font-weight")),
      italic = Option.map (fn s => s = "italic" orelse s = "oblique") (attrQ (el, OdfNs.nsFo, "font-style")),
      underline = attrQ (el, OdfNs.nsStyle, "text-underline-style"),
      strike = attrQ (el, OdfNs.nsStyle, "text-line-through-style"),
      color = Option.mapPartial OdfUnit.parseColor (attrQ (el, OdfNs.nsFo, "color")),
      backgroundColor = Option.mapPartial OdfUnit.parseColor (attrQ (el, OdfNs.nsFo, "background-color")),
      language = attrQ (el, OdfNs.nsFo, "language"),
      country = attrQ (el, OdfNs.nsFo, "country")
    }

  fun parseParaProps (el : Xml.element) : para_props =
    {
      align = attrQ (el, OdfNs.nsFo, "text-align"),
      marginTopPt = optPt (el, OdfNs.nsFo, "margin-top"),
      marginBottomPt = optPt (el, OdfNs.nsFo, "margin-bottom"),
      marginLeftPt = optPt (el, OdfNs.nsFo, "margin-left"),
      marginRightPt = optPt (el, OdfNs.nsFo, "margin-right"),
      textIndentPt = optPt (el, OdfNs.nsFo, "text-indent"),
      lineHeight = attrQ (el, OdfNs.nsFo, "line-height"),
      breakBefore = attrQ (el, OdfNs.nsFo, "break-before"),
      keepWithNext = Option.map (fn s => s = "always") (attrQ (el, OdfNs.nsFo, "keep-with-next")),
      backgroundColor = Option.mapPartial OdfUnit.parseColor (attrQ (el, OdfNs.nsFo, "background-color"))
    }

  fun parseStyleDef (isDef : bool, isAuto : bool, el : Xml.element) : style_def option =
    case attrQ (el, OdfNs.nsStyle, "family") of
      NONE => NONE
    | SOME famStr =>
        let
          val fam = parseFamily famStr
          val nm = if isDef then "" else Option.getOpt (attrQ (el, OdfNs.nsStyle, "name"), "")
          val tp =
            case Xml.findChild (el, {uri = SOME OdfNs.nsStyle, localName = "text-properties"}) of
              SOME e => parseTextProps e | NONE => emptyTextProps
          val pp =
            case Xml.findChild (el, {uri = SOME OdfNs.nsStyle, localName = "paragraph-properties"}) of
              SOME e => parseParaProps e | NONE => emptyParaProps
        in
          SOME {
            name = nm,
            displayName = attrQ (el, OdfNs.nsStyle, "display-name"),
            family = fam,
            parentStyleName = attrQ (el, OdfNs.nsStyle, "parent-style-name"),
            dataStyleName = attrQ (el, OdfNs.nsStyle, "data-style-name"),
            masterPageName = attrQ (el, OdfNs.nsStyle, "master-page-name"),
            isDefault = isDef,
            isAutomatic = isAuto,
            textProps = tp,
            paraProps = pp,
            raw = SOME el
          }
        end

  fun parseStyleSheet {stylesXml : Xml.document option, contentXml : Xml.document option} : style_sheet =
    let
      val stylesRef = ref StringMap.empty
      val defsRef = ref StringMap.empty
      val layoutsRev = ref ([] : page_layout list)
      val mastersRev = ref ([] : master_page list)

      fun ingestContainer (isAuto : bool, cont : Xml.element) =
        List.app (fn ch =>
          let val loc = #localName (#name ch)
          in
            if #uri (#name ch) = SOME OdfNs.nsStyle then
              if loc = "style" then
                (case parseStyleDef (false, isAuto, ch) of
                   SOME sd => stylesRef := StringMap.insert (!stylesRef, styleKey (#family sd, #name sd), sd)
                 | NONE => ())
              else if loc = "default-style" then
                (case parseStyleDef (true, false, ch) of
                   SOME sd => defsRef := StringMap.insert (!defsRef, familyToString (#family sd), sd)
                 | NONE => ())
              else if loc = "page-layout" then
                let
                  val nm = Option.getOpt (attrQ (ch, OdfNs.nsStyle, "name"), "pm1")
                  val plp = Xml.findChild (ch, {uri = SOME OdfNs.nsStyle, localName = "page-layout-properties"})
                  val pl : page_layout =
                    case plp of
                      NONE => {name = nm, widthMm = 210.0, heightMm = 297.0, landscape = false,
                               marginTopMm = 20.0, marginBottomMm = 20.0, marginLeftMm = 20.0, marginRightMm = 20.0}
                    | SOME pe =>
                        {
                          name = nm,
                          widthMm = optMm (pe, OdfNs.nsFo, "page-width", 210.0),
                          heightMm = optMm (pe, OdfNs.nsFo, "page-height", 297.0),
                          landscape = attrQ (pe, OdfNs.nsStyle, "print-orientation") = SOME "landscape",
                          marginTopMm = optMm (pe, OdfNs.nsFo, "margin-top", 20.0),
                          marginBottomMm = optMm (pe, OdfNs.nsFo, "margin-bottom", 20.0),
                          marginLeftMm = optMm (pe, OdfNs.nsFo, "margin-left", 20.0),
                          marginRightMm = optMm (pe, OdfNs.nsFo, "margin-right", 20.0)
                        }
                in layoutsRev := pl :: !layoutsRev end
              else if loc = "master-page" then
                let
                  val mp : master_page = {
                    name = Option.getOpt (attrQ (ch, OdfNs.nsStyle, "name"), "Standard"),
                    pageLayoutName = attrQ (ch, OdfNs.nsStyle, "page-layout-name"),
                    nextStyleName = attrQ (ch, OdfNs.nsStyle, "next-style-name"),
                    headerXml = Xml.findChild (ch, {uri = SOME OdfNs.nsStyle, localName = "header"}),
                    footerXml = Xml.findChild (ch, {uri = SOME OdfNs.nsStyle, localName = "footer"})
                  }
                in mastersRev := mp :: !mastersRev end
              else ()
            else ()
          end) (Xml.childElements cont)

      fun ingestDoc (docOpt : Xml.document option) =
        case docOpt of
          NONE => ()
        | SOME d =>
            let val root = #root d
            in
              Option.app (fn e => ingestContainer (false, e)) (Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "styles"}));
              Option.app (fn e => ingestContainer (true, e)) (Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "automatic-styles"}));
              Option.app (fn e => ingestContainer (false, e)) (Xml.findChild (root, {uri = SOME OdfNs.nsOffice, localName = "master-styles"}))
            end

      val () = ingestDoc stylesXml
      val () = ingestDoc contentXml
    in
      {styles = !stylesRef, defaults = !defsRef,
       layouts = List.rev (!layoutsRev), masters = List.rev (!mastersRev)}
    end

  fun findStyle (sh : style_sheet, fam : style_family, nm : string) : style_def option =
    StringMap.find (#styles sh, styleKey (fam, nm))

  fun pick (SOME x, _) = SOME x | pick (NONE, y) = y

  fun overlayText (child : text_props, base : text_props) : text_props =
    {
      fontName = pick (#fontName child, #fontName base),
      fontSizePt = pick (#fontSizePt child, #fontSizePt base),
      bold = pick (#bold child, #bold base),
      italic = pick (#italic child, #italic base),
      underline = pick (#underline child, #underline base),
      strike = pick (#strike child, #strike base),
      color = pick (#color child, #color base),
      backgroundColor = pick (#backgroundColor child, #backgroundColor base),
      language = pick (#language child, #language base),
      country = pick (#country child, #country base)
    }

  fun overlayPara (child : para_props, base : para_props) : para_props =
    {
      align = pick (#align child, #align base),
      marginTopPt = pick (#marginTopPt child, #marginTopPt base),
      marginBottomPt = pick (#marginBottomPt child, #marginBottomPt base),
      marginLeftPt = pick (#marginLeftPt child, #marginLeftPt base),
      marginRightPt = pick (#marginRightPt child, #marginRightPt base),
      textIndentPt = pick (#textIndentPt child, #textIndentPt base),
      lineHeight = pick (#lineHeight child, #lineHeight base),
      breakBefore = pick (#breakBefore child, #breakBefore base),
      keepWithNext = pick (#keepWithNext child, #keepWithNext base),
      backgroundColor = pick (#backgroundColor child, #backgroundColor base)
    }

  fun resolveTextProps (sh : style_sheet, fam : style_family, nmOpt : string option) : text_props =
    let
      val defTp =
        case StringMap.find (#defaults sh, familyToString fam) of
          SOME sd => #textProps sd | NONE => emptyTextProps
      fun walk (visited : StringSet.set, NONE) = defTp
        | walk (visited, SOME nm) =
            if StringSet.member (visited, nm) then defTp
            else
              case findStyle (sh, fam, nm) of
                NONE => defTp
              | SOME sd =>
                  let val parentTp = walk (StringSet.add (visited, nm), #parentStyleName sd)
                  in overlayText (#textProps sd, parentTp) end
    in walk (StringSet.empty, nmOpt) end

  fun resolveParaProps (sh : style_sheet, nmOpt : string option) : para_props =
    let
      val defPp =
        case StringMap.find (#defaults sh, familyToString FamParagraph) of
          SOME sd => #paraProps sd | NONE => emptyParaProps
      fun walk (visited : StringSet.set, NONE) = defPp
        | walk (visited, SOME nm) =
            if StringSet.member (visited, nm) then defPp
            else
              case findStyle (sh, FamParagraph, nm) of
                NONE => defPp
              | SOME sd =>
                  let val parentPp = walk (StringSet.add (visited, nm), #parentStyleName sd)
                  in overlayPara (#paraProps sd, parentPp) end
    in walk (StringSet.empty, nmOpt) end

  fun pageLayouts (sh : style_sheet) = #layouts sh
  fun masterPages (sh : style_sheet) = #masters sh
end
