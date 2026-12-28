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

  type style_entry = {
    def : style_def,
    fontSizePct : real option
  }

  type style_sheet = {
    commonStyles : style_entry StringMap.map, (* key: familyStr ^ "\000" ^ name *)
    autoStyles : style_entry StringMap.map,   (* key: familyStr ^ "\000" ^ name *)
    defaults : style_def StringMap.map,       (* key: familyStr *)
    layouts : page_layout list,
    masters : master_page list
  }

  val maxStyleDepth = 1024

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
    commonStyles = StringMap.empty,
    autoStyles = StringMap.empty,
    defaults = StringMap.empty,
    layouts = [],
    masters = []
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

  fun optAbsPt (el, ns, loc) : real option =
    case Option.mapPartial OdfUnit.parseLength (attrQ (el, ns, loc)) of
      SOME {unit = OdfUnit.Pct, ...} => NONE
    | SOME l =>
        let val pt = OdfUnit.toPt l
        in if Real.isFinite pt then SOME pt else NONE end
    | NONE => NONE

  fun optAbsMmOpt (el, ns, loc) : real option =
    case Option.mapPartial OdfUnit.parseLength (attrQ (el, ns, loc)) of
      SOME {unit = OdfUnit.Pct, ...} => NONE
    | SOME l =>
        let val mm = OdfUnit.toMm l
        in if Real.isFinite mm then SOME mm else NONE end
    | NONE => NONE

  fun optMm (el, ns, loc, def) : real =
    Option.getOpt (optAbsMmOpt (el, ns, loc), def)

  fun parseFontSize (el : Xml.element) : real option * real option =
    case Option.mapPartial OdfUnit.parseLength (attrQ (el, OdfNs.nsFo, "font-size")) of
      SOME {value, unit = OdfUnit.Pct} =>
        if Real.isFinite value andalso value > 0.0 then (NONE, SOME value) else (NONE, NONE)
    | SOME l =>
        let val pt = OdfUnit.toPt l
        in if Real.isFinite pt andalso pt > 0.0 then (SOME pt, NONE) else (NONE, NONE) end
    | NONE => (NONE, NONE)

  fun parseTextProps (el : Xml.element) : text_props * real option =
    let
      val (szPt, szPct) = parseFontSize el
      val tp : text_props = {
        fontName = case attrQ (el, OdfNs.nsStyle, "font-name") of SOME s => SOME s | NONE => attrQ (el, OdfNs.nsFo, "font-family"),
        fontSizePt = szPt,
        bold = Option.map (fn w =>
          let val t = Ascii.toLower (Ascii.trim w)
          in t = "bold" orelse t = "600" orelse t = "700" orelse t = "800" orelse t = "900" end)
          (attrQ (el, OdfNs.nsFo, "font-weight")),
        italic = Option.map (fn s =>
          let val t = Ascii.toLower (Ascii.trim s)
          in t = "italic" orelse t = "oblique" end)
          (attrQ (el, OdfNs.nsFo, "font-style")),
        underline = attrQ (el, OdfNs.nsStyle, "text-underline-style"),
        strike = attrQ (el, OdfNs.nsStyle, "text-line-through-style"),
        color = Option.mapPartial OdfUnit.parseColor (attrQ (el, OdfNs.nsFo, "color")),
        backgroundColor = Option.mapPartial OdfUnit.parseColor (attrQ (el, OdfNs.nsFo, "background-color")),
        language = attrQ (el, OdfNs.nsFo, "language"),
        country = attrQ (el, OdfNs.nsFo, "country")
      }
    in (tp, szPct) end

  fun optFallback (SOME x, _) = SOME x
    | optFallback (NONE, y) = y

  fun parseParaProps (el : Xml.element) : para_props =
    let
      val marginAll = optAbsPt (el, OdfNs.nsFo, "margin")
    in
      {
        align = attrQ (el, OdfNs.nsFo, "text-align"),
        marginTopPt = optFallback (optAbsPt (el, OdfNs.nsFo, "margin-top"), marginAll),
        marginBottomPt = optFallback (optAbsPt (el, OdfNs.nsFo, "margin-bottom"), marginAll),
        marginLeftPt = optFallback (optAbsPt (el, OdfNs.nsFo, "margin-left"), marginAll),
        marginRightPt = optFallback (optAbsPt (el, OdfNs.nsFo, "margin-right"), marginAll),
        textIndentPt = optAbsPt (el, OdfNs.nsFo, "text-indent"),
        lineHeight = attrQ (el, OdfNs.nsFo, "line-height"),
        breakBefore = attrQ (el, OdfNs.nsFo, "break-before"),
        keepWithNext = Option.map (fn s => Ascii.toLower (Ascii.trim s) = "always") (attrQ (el, OdfNs.nsFo, "keep-with-next")),
        backgroundColor = Option.mapPartial OdfUnit.parseColor (attrQ (el, OdfNs.nsFo, "background-color"))
      }
    end

  fun parseStyleDef (isDef : bool, isAuto : bool, el : Xml.element) : style_entry option =
    case attrQ (el, OdfNs.nsStyle, "family") of
      NONE => NONE
    | SOME famStr =>
        let
          val nmOpt = if isDef then SOME "" else attrQ (el, OdfNs.nsStyle, "name")
        in
          case nmOpt of
            NONE => NONE
          | SOME nm =>
              if not isDef andalso nm = "" then NONE
              else
                let
                  val fam = parseFamily famStr
                  val (tp, szPct) =
                    case Xml.findChild (el, {uri = SOME OdfNs.nsStyle, localName = "text-properties"}) of
                      SOME e => parseTextProps e | NONE => (emptyTextProps, NONE)
                  val pp =
                    case Xml.findChild (el, {uri = SOME OdfNs.nsStyle, localName = "paragraph-properties"}) of
                      SOME e => parseParaProps e | NONE => emptyParaProps
                  val sd : style_def = {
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
                in
                  SOME {def = sd, fontSizePct = szPct}
                end
        end

  fun parseStyleSheet {stylesXml : Xml.document option, contentXml : Xml.document option} : style_sheet =
    let
      val commonRef = ref StringMap.empty
      val autoRef = ref StringMap.empty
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
                   SOME se =>
                     let val k = styleKey (#family (#def se), #name (#def se))
                     in
                       if isAuto then autoRef := StringMap.insert (!autoRef, k, se)
                       else commonRef := StringMap.insert (!commonRef, k, se)
                     end
                 | NONE => ())
              else if loc = "default-style" then
                (case parseStyleDef (true, false, ch) of
                   SOME se => defsRef := StringMap.insert (!defsRef, familyToString (#family (#def se)), #def se)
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
                        let
                          val defM = Option.getOpt (optAbsMmOpt (pe, OdfNs.nsFo, "margin"), 20.0)
                          val orient = Option.map (fn s => Ascii.toLower (Ascii.trim s)) (attrQ (pe, OdfNs.nsStyle, "print-orientation"))
                        in
                          {
                            name = nm,
                            widthMm = optMm (pe, OdfNs.nsFo, "page-width", 210.0),
                            heightMm = optMm (pe, OdfNs.nsFo, "page-height", 297.0),
                            landscape = orient = SOME "landscape",
                            marginTopMm = optMm (pe, OdfNs.nsFo, "margin-top", defM),
                            marginBottomMm = optMm (pe, OdfNs.nsFo, "margin-bottom", defM),
                            marginLeftMm = optMm (pe, OdfNs.nsFo, "margin-left", defM),
                            marginRightMm = optMm (pe, OdfNs.nsFo, "margin-right", defM)
                          }
                        end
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
      {commonStyles = !commonRef, autoStyles = !autoRef, defaults = !defsRef,
       layouts = List.rev (!layoutsRev), masters = List.rev (!mastersRev)}
    end

  fun findStyleEntry (sh : style_sheet, fam : style_family, nm : string, preferCommon : bool) : (bool * style_entry) option =
    let val k = styleKey (fam, nm)
    in
      if preferCommon then
        case StringMap.find (#commonStyles sh, k) of
          SOME se => SOME (false, se)
        | NONE => Option.map (fn se => (true, se)) (StringMap.find (#autoStyles sh, k))
      else
        case StringMap.find (#autoStyles sh, k) of
          SOME se => SOME (true, se)
        | NONE => Option.map (fn se => (false, se)) (StringMap.find (#commonStyles sh, k))
    end

  fun findStyle (sh : style_sheet, fam : style_family, nm : string) : style_def option =
    Option.map (fn (_, se) => #def se) (findStyleEntry (sh, fam, nm, false))

  fun pick (SOME x, _) = SOME x | pick (NONE, y) = y

  fun overlayText (child : text_props, pctOpt : real option, base : text_props) : text_props =
    let
      val resolvedSize =
        case (#fontSizePt child, pctOpt, #fontSizePt base) of
          (SOME pt, _, _) => SOME pt
        | (NONE, SOME pct, SOME basePt) =>
            let val scaled = basePt * (pct / 100.0)
            in if Real.isFinite scaled andalso scaled > 0.0 then SOME scaled else SOME basePt end
        | (NONE, _, b) => b
    in
      {
        fontName = pick (#fontName child, #fontName base),
        fontSizePt = resolvedSize,
        bold = pick (#bold child, #bold base),
        italic = pick (#italic child, #italic base),
        underline = pick (#underline child, #underline base),
        strike = pick (#strike child, #strike base),
        color = pick (#color child, #color base),
        backgroundColor = pick (#backgroundColor child, #backgroundColor base),
        language = pick (#language child, #language base),
        country = pick (#country child, #country base)
      }
    end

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

  (* Tail-recursively collect ancestor-to-child chain with cycle and depth bounds. *)
  fun collectChain (sh : style_sheet, fam : style_family, nmOpt : string option) : style_entry list =
    let
      fun lp (visited : StringSet.set, depth : int, preferCommon : bool, curOpt : string option, acc : style_entry list) =
        if depth >= maxStyleDepth then acc
        else
          case curOpt of
            NONE => acc
          | SOME nm =>
              (case findStyleEntry (sh, fam, nm, preferCommon) of
                 NONE => acc
               | SOME (isAuto, se) =>
                   let val visitKey = (if isAuto then "A\000" else "C\000") ^ nm
                   in
                     if StringSet.member (visited, visitKey) then acc
                     else lp (StringSet.add (visited, visitKey), depth + 1, true, #parentStyleName (#def se), se :: acc)
                   end)
    in
      lp (StringSet.empty, 0, false, nmOpt, [])
    end

  fun resolveTextProps (sh : style_sheet, fam : style_family, nmOpt : string option) : text_props =
    let
      val defTp =
        case StringMap.find (#defaults sh, familyToString fam) of
          SOME sd => #textProps sd | NONE => emptyTextProps
      val chain = collectChain (sh, fam, nmOpt)
    in
      List.foldl (fn (se, acc) => overlayText (#textProps (#def se), #fontSizePct se, acc)) defTp chain
    end

  fun resolveParaProps (sh : style_sheet, nmOpt : string option) : para_props =
    let
      val defPp =
        case StringMap.find (#defaults sh, familyToString FamParagraph) of
          SOME sd => #paraProps sd | NONE => emptyParaProps
      val chain = collectChain (sh, FamParagraph, nmOpt)
    in
      List.foldl (fn (se, acc) => overlayPara (#paraProps (#def se), acc)) defPp chain
    end

  fun pageLayouts (sh : style_sheet) = #layouts sh
  fun masterPages (sh : style_sheet) = #masters sh
end
