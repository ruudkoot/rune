(* ISO/IEC 29500-1 section 17 & Part 4 WordprocessingML (.docx/.docm/.dotx/.dotm)
   reader, style/numbering cascade resolver, creator, and lossless surgical
   updater (docs/plans/lib/ooxml.md, M5-M6).

   Implements: OOXML_DOCX *)
structure OoxmlDocx :> OOXML_DOCX =
struct
  type run_props = {
    styleId : string option,
    bold : bool option,
    italic : bool option,
    underline : string option,
    strike : bool option,
    smallCaps : bool option,
    allCaps : bool option,
    vanish : bool option,
    fontAscii : string option,
    fontHAnsi : string option,
    fontEastAsia : string option,
    fontCs : string option,
    sizeHalfPt : int option,
    color : string option,
    highlight : string option,
    vertAlign : string option,
    lang : string option,
    rtl : bool option,
    raw : Xml.element option
  }

  val emptyRunProps : run_props = {
    styleId = NONE, bold = NONE, italic = NONE, underline = NONE, strike = NONE,
    smallCaps = NONE, allCaps = NONE, vanish = NONE, fontAscii = NONE,
    fontHAnsi = NONE, fontEastAsia = NONE, fontCs = NONE, sizeHalfPt = NONE,
    color = NONE, highlight = NONE, vertAlign = NONE, lang = NONE, rtl = NONE,
    raw = NONE
  }

  datatype run_item =
      RText of string
    | RTab
    | RBreak of string
    | RCr
    | RSoftHyphen
    | RNoBreakHyphen
    | RSym of {font : string, charHex : string}
    | RDrawing of OoxmlDrawing.word_drawing
    | RPict of OoxmlDrawing.vml_shape
    | RFootnoteRef of int
    | REndnoteRef of int
    | RCommentRef of int
    | RFldChar of {kind : string, dirty : bool}
    | RInstrText of string
    | RDelText of string
    | RPageNum
    | RRaw of Xml.element

  type run = {props : run_props, items : run_item list, raw : Xml.element option}

  datatype inline_node =
      IRun of run
    | IHyperlink of {relId : string option, anchor : string option, tooltip : string option, children : inline_node list, raw : Xml.element option}
    | ISimpleField of {instr : string, children : inline_node list, raw : Xml.element option}
    | IMath of OoxmlMath.math_expr
    | IBookmarkStart of {id : int, name : string}
    | IBookmarkEnd of int
    | ICommentRangeStart of int
    | ICommentRangeEnd of int
    | IIns of {id : int, author : string, date : string option, children : inline_node list}
    | IDel of {id : int, author : string, date : string option, children : inline_node list}
    | ISdtInline of {tag : string option, alias : string option, xpathBinding : string option, children : inline_node list, raw : Xml.element option}
    | IRaw of Xml.element

  type para_props = {
    styleId : string option,
    align : string option,
    outlineLvl : int option,
    numId : int option,
    ilvl : int option,
    spaceBeforeTwip : int option,
    spaceAfterTwip : int option,
    lineSpacingTwip : int option,
    indentLeftTwip : int option,
    indentRightTwip : int option,
    indentFirstLineTwip : int option,
    keepNext : bool option,
    keepLines : bool option,
    pageBreakBefore : bool option,
    bidi : bool option,
    raw : Xml.element option
  }

  val emptyParaProps : para_props = {
    styleId = NONE, align = NONE, outlineLvl = NONE, numId = NONE, ilvl = NONE,
    spaceBeforeTwip = NONE, spaceAfterTwip = NONE, lineSpacingTwip = NONE,
    indentLeftTwip = NONE, indentRightTwip = NONE, indentFirstLineTwip = NONE,
    keepNext = NONE, keepLines = NONE, pageBreakBefore = NONE, bidi = NONE, raw = NONE
  }

  type paragraph = {props : para_props, inlines : inline_node list, raw : Xml.element option}

  type 'b table_cell_data = {
    gridSpan : int, vMerge : string option, widthTwip : int option,
    blocks : 'b list, raw : Xml.element option
  }
  type 'b table_row_data = {isHeader : bool, cantSplit : bool, cells : 'b table_cell_data list, raw : Xml.element option}
  type 'b table_data = {styleId : string option, gridColsTwip : int list, rows : 'b table_row_data list, raw : Xml.element option}
  datatype block =
      BParagraph of paragraph
    | BTable of block table_data
    | BSdtBlock of {tag : string option, alias : string option, xpathBinding : string option, blocks : block list, raw : Xml.element option}
    | BRaw of Xml.element
  type table_cell = block table_cell_data
  type table_row = block table_row_data
  type table = block table_data

  type section_props = {
    pageWidthTwip : int, pageHeightTwip : int, landscape : bool,
    marginTopTwip : int, marginBottomTwip : int, marginLeftTwip : int, marginRightTwip : int,
    differentFirstPage : bool,
    headerRels : (string * string) list,
    footerRels : (string * string) list,
    raw : Xml.element option
  }

  type comment = {
    id : int, author : string, initials : string option, date : DateTime.instant option,
    paraId : string option, parentParaId : string option, resolved : bool, blocks : block list
  }

  type note = {id : int, noteType : string option, blocks : block list}

  type style_def = {
    id : string, kind : string, name : string option, basedOn : string option,
    isDefault : bool, pPr : para_props option, rPr : run_props option
  }

  type num_lvl = {ilvl : int, start : int, numFmt : string, lvlText : string}

  type document = {
    pkg : Opc.package,
    ownsPkg : bool,
    conf : OoxmlNs.conformance,
    mainPart : OpcUri.part_name,
    mainXml : Xml.document,
    docDefaultPPr : para_props,
    docDefaultRPr : run_props,
    styleList : style_def list,
    styleMap : style_def StringMap.map,
    numMap : (int * num_lvl list) IntMap.map
  }

  (* ---- XML Helpers ---- *)

  fun findLoc (el, loc) = List.find (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun findLocs (el, loc) = List.filter (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun wAttr (el : Xml.element, loc : string) : string option =
    case List.find (fn a => #localName (#name a) = loc) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE
  fun parseIntA s = Int.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim s))
  fun fmtIntA n = if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n)) else Int.toString n
  fun childVal (el, loc) = Option.mapPartial (fn c => wAttr (c, "val")) (findLoc (el, loc))
  fun childBool (el, loc) : bool option =
    case findLoc (el, loc) of
      NONE => NONE
    | SOME c =>
        (case wAttr (c, "val") of
           NONE => SOME true
         | SOME s => OoxmlUnit.parseOnOff s)

  fun mceCfg (conf : OoxmlNs.conformance) : OpcMce.config =
    OpcMce.defaultConfig [
      OoxmlNs.nsUri (conf, OoxmlNs.NsWml),
      OoxmlNs.nsUri (conf, OoxmlNs.NsDml),
      OoxmlNs.nsUri (conf, OoxmlNs.NsDmlWp),
      OoxmlNs.nsUri (conf, OoxmlNs.NsDmlPic),
      OoxmlNs.nsUri (conf, OoxmlNs.NsDmlChart),
      OoxmlNs.nsUri (conf, OoxmlNs.NsMath),
      OoxmlNs.nsUri (conf, OoxmlNs.NsRel),
      OoxmlNs.nsUri (conf, OoxmlNs.NsVml),
      OoxmlNs.nsUri (conf, OoxmlNs.NsW14),
      OoxmlNs.nsUri (conf, OoxmlNs.NsW15)
    ]

  fun parseRunProps (el : Xml.element) : run_props =
    let
      val rFonts = findLoc (el, "rFonts")
    in
      {
        styleId = childVal (el, "rStyle"),
        bold = childBool (el, "b"),
        italic = childBool (el, "i"),
        underline = childVal (el, "u"),
        strike = childBool (el, "strike"),
        smallCaps = childBool (el, "smallCaps"),
        allCaps = childBool (el, "caps"),
        vanish = childBool (el, "vanish"),
        fontAscii = Option.mapPartial (fn f => wAttr (f, "ascii")) rFonts,
        fontHAnsi = Option.mapPartial (fn f => wAttr (f, "hAnsi")) rFonts,
        fontEastAsia = Option.mapPartial (fn f => wAttr (f, "eastAsia")) rFonts,
        fontCs = Option.mapPartial (fn f => wAttr (f, "cs")) rFonts,
        sizeHalfPt = Option.mapPartial parseIntA (childVal (el, "sz")),
        color = childVal (el, "color"),
        highlight = childVal (el, "highlight"),
        vertAlign = childVal (el, "vertAlign"),
        lang = Option.mapPartial (fn l => wAttr (l, "val")) (findLoc (el, "lang")),
        rtl = childBool (el, "rtl"),
        raw = SOME el
      }
    end

  fun parseParaProps (el : Xml.element) : para_props =
    let
      val spacing = findLoc (el, "spacing")
      val ind = findLoc (el, "ind")
      val numPr = findLoc (el, "numPr")
    in
      {
        styleId = childVal (el, "pStyle"),
        align = childVal (el, "jc"),
        outlineLvl = Option.mapPartial parseIntA (childVal (el, "outlineLvl")),
        numId = Option.mapPartial (fn np => Option.mapPartial parseIntA (childVal (np, "numId"))) numPr,
        ilvl = Option.mapPartial (fn np => Option.mapPartial parseIntA (childVal (np, "ilvl"))) numPr,
        spaceBeforeTwip = Option.mapPartial (fn sp => Option.mapPartial parseIntA (wAttr (sp, "before"))) spacing,
        spaceAfterTwip = Option.mapPartial (fn sp => Option.mapPartial parseIntA (wAttr (sp, "after"))) spacing,
        lineSpacingTwip = Option.mapPartial (fn sp => Option.mapPartial parseIntA (wAttr (sp, "line"))) spacing,
        indentLeftTwip = Option.mapPartial (fn i => Option.mapPartial parseIntA (wAttr (i, "left"))) ind,
        indentRightTwip = Option.mapPartial (fn i => Option.mapPartial parseIntA (wAttr (i, "right"))) ind,
        indentFirstLineTwip = Option.mapPartial (fn i => Option.mapPartial parseIntA (wAttr (i, "firstLine"))) ind,
        keepNext = childBool (el, "keepNext"),
        keepLines = childBool (el, "keepLines"),
        pageBreakBefore = childBool (el, "pageBreakBefore"),
        bidi = childBool (el, "bidi"),
        raw = SOME el
      }
    end

  fun parseRun (el : Xml.element) : run =
    let
      val pr = case findLoc (el, "rPr") of SOME e => parseRunProps e | NONE => emptyRunProps
      val items =
        List.mapPartial
          (fn ch =>
            case #localName (#name ch) of
              "rPr" => NONE
            | "t" => SOME (RText (Xml.textContent ch))
            | "delText" => SOME (RDelText (Xml.textContent ch))
            | "tab" => SOME RTab
            | "br" => SOME (RBreak (Option.getOpt (wAttr (ch, "type"), "textWrapping")))
            | "cr" => SOME RCr
            | "softHyphen" => SOME RSoftHyphen
            | "noBreakHyphen" => SOME RNoBreakHyphen
            | "sym" => SOME (RSym {font = Option.getOpt (wAttr (ch, "font"), ""), charHex = Option.getOpt (wAttr (ch, "char"), "")})
            | "drawing" => (case OoxmlDrawing.parseWordDrawing ch of SOME wd => SOME (RDrawing wd) | NONE => SOME (RRaw ch))
            | "pict" => SOME (RPict {id = NONE, shapeType = NONE, style = NONE, text = SOME (Xml.textContent ch), raw = ch})
            | "footnoteReference" => SOME (RFootnoteRef (Option.getOpt (Option.mapPartial parseIntA (wAttr (ch, "id")), 0)))
            | "endnoteReference" => SOME (REndnoteRef (Option.getOpt (Option.mapPartial parseIntA (wAttr (ch, "id")), 0)))
            | "commentReference" => SOME (RCommentRef (Option.getOpt (Option.mapPartial parseIntA (wAttr (ch, "id")), 0)))
            | "fldChar" =>
                SOME (RFldChar {kind = Option.getOpt (wAttr (ch, "fldCharType"), "begin"),
                                dirty = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (wAttr (ch, "dirty")), false)})
            | "instrText" => SOME (RInstrText (Xml.textContent ch))
            | "pgNum" => SOME RPageNum
            | _ => SOME (RRaw ch))
          (Xml.childElements el)
    in {props = pr, items = items, raw = SOME el} end

  fun parseSdtMeta (el : Xml.element) : string option * string option * string option =
    case findLoc (el, "sdtPr") of
      NONE => (NONE, NONE, NONE)
    | SOME pr =>
        let
          val tag = childVal (pr, "tag")
          val alias = childVal (pr, "alias")
          val xp = Option.mapPartial (fn db => wAttr (db, "xpath")) (findLoc (pr, "dataBinding"))
        in (tag, alias, xp) end

  fun parseInline (el : Xml.element) : inline_node option =
    case #localName (#name el) of
      "pPr" => NONE
    | "r" => SOME (IRun (parseRun el))
    | "hyperlink" =>
        SOME (IHyperlink {
          relId = wAttr (el, "id"),
          anchor = wAttr (el, "anchor"),
          tooltip = wAttr (el, "tooltip"),
          children = List.mapPartial parseInline (Xml.childElements el),
          raw = SOME el
        })
    | "fldSimple" =>
        SOME (ISimpleField {
          instr = Option.getOpt (wAttr (el, "instr"), ""),
          children = List.mapPartial parseInline (Xml.childElements el),
          raw = SOME el
        })
    | "oMath" => (case OoxmlMath.parseElement el of SOME m => SOME (IMath m) | NONE => SOME (IRaw el))
    | "oMathPara" => (case OoxmlMath.parseElement el of SOME m => SOME (IMath m) | NONE => SOME (IRaw el))
    | "bookmarkStart" =>
        SOME (IBookmarkStart {
          id = Option.getOpt (Option.mapPartial parseIntA (wAttr (el, "id")), 0),
          name = Option.getOpt (wAttr (el, "name"), "")
        })
    | "bookmarkEnd" => SOME (IBookmarkEnd (Option.getOpt (Option.mapPartial parseIntA (wAttr (el, "id")), 0)))
    | "commentRangeStart" => SOME (ICommentRangeStart (Option.getOpt (Option.mapPartial parseIntA (wAttr (el, "id")), 0)))
    | "commentRangeEnd" => SOME (ICommentRangeEnd (Option.getOpt (Option.mapPartial parseIntA (wAttr (el, "id")), 0)))
    | "ins" =>
        SOME (IIns {
          id = Option.getOpt (Option.mapPartial parseIntA (wAttr (el, "id")), 0),
          author = Option.getOpt (wAttr (el, "author"), ""),
          date = wAttr (el, "date"),
          children = List.mapPartial parseInline (Xml.childElements el)
        })
    | "del" =>
        SOME (IDel {
          id = Option.getOpt (Option.mapPartial parseIntA (wAttr (el, "id")), 0),
          author = Option.getOpt (wAttr (el, "author"), ""),
          date = wAttr (el, "date"),
          children = List.mapPartial parseInline (Xml.childElements el)
        })
    | "sdt" =>
        let
          val (tag, alias, xp) = parseSdtMeta el
          val chs = case findLoc (el, "sdtContent") of SOME sc => List.mapPartial parseInline (Xml.childElements sc) | NONE => []
        in SOME (ISdtInline {tag = tag, alias = alias, xpathBinding = xp, children = chs, raw = SOME el}) end
    | _ => SOME (IRaw el)

  fun parseParagraph (el : Xml.element) : paragraph =
    let
      val pr = case findLoc (el, "pPr") of SOME e => parseParaProps e | NONE => emptyParaProps
      val ins = List.mapPartial parseInline (Xml.childElements el)
    in {props = pr, inlines = ins, raw = SOME el} end

  fun parseBlock (el : Xml.element) : block option =
    case #localName (#name el) of
      "sectPr" => NONE
    | "p" => SOME (BParagraph (parseParagraph el))
    | "tbl" =>
        let
          val styleId = Option.mapPartial (fn tp => childVal (tp, "tblStyle")) (findLoc (el, "tblPr"))
          val grid =
            case findLoc (el, "tblGrid") of
              NONE => []
            | SOME tg => List.mapPartial (fn gc => Option.mapPartial parseIntA (wAttr (gc, "w"))) (findLocs (tg, "gridCol"))
          val rows =
            List.map
              (fn tr =>
                let
                  val trPr = findLoc (tr, "trPr")
                  val isHdr = Option.getOpt (Option.mapPartial (fn tp => childBool (tp, "tblHeader")) trPr, false)
                  val cantSp = Option.getOpt (Option.mapPartial (fn tp => childBool (tp, "cantSplit")) trPr, false)
                  val cells =
                    List.map
                      (fn tc =>
                        let
                          val tcPr = findLoc (tc, "tcPr")
                          val gs = Option.getOpt (Option.mapPartial (fn tp => Option.mapPartial parseIntA (childVal (tp, "gridSpan"))) tcPr, 1)
                          val vm =
                            case Option.mapPartial (fn tp => findLoc (tp, "vMerge")) tcPr of
                              NONE => NONE
                            | SOME vmEl => SOME (Option.getOpt (wAttr (vmEl, "val"), "continue"))
                          val tw = Option.mapPartial (fn tp => Option.mapPartial (fn w => Option.mapPartial parseIntA (wAttr (w, "w"))) (findLoc (tp, "tcW"))) tcPr
                          val blks = List.mapPartial parseBlock (Xml.childElements tc)
                        in {gridSpan = gs, vMerge = vm, widthTwip = tw, blocks = blks, raw = SOME tc} end)
                      (findLocs (tr, "tc"))
                in {isHeader = isHdr, cantSplit = cantSp, cells = cells, raw = SOME tr} end)
              (findLocs (el, "tr"))
        in SOME (BTable {styleId = styleId, gridColsTwip = grid, rows = rows, raw = SOME el}) end
    | "sdt" =>
        let
          val (tag, alias, xp) = parseSdtMeta el
          val blks = case findLoc (el, "sdtContent") of SOME sc => List.mapPartial parseBlock (Xml.childElements sc) | NONE => []
        in SOME (BSdtBlock {tag = tag, alias = alias, xpathBinding = xp, blocks = blks, raw = SOME el}) end
    | _ => SOME (BRaw el)

  val defaultSection : section_props = {
    pageWidthTwip = 12240, pageHeightTwip = 15840, landscape = false,
    marginTopTwip = 1440, marginBottomTwip = 1440, marginLeftTwip = 1440, marginRightTwip = 1440,
    differentFirstPage = false, headerRels = [], footerRels = [], raw = NONE
  }

  fun parseSection (el : Xml.element) : section_props =
    let
      val pgSz = findLoc (el, "pgSz")
      val pgMar = findLoc (el, "pgMar")
      val w = Option.getOpt (Option.mapPartial (fn e => Option.mapPartial parseIntA (wAttr (e, "w"))) pgSz, 12240)
      val h = Option.getOpt (Option.mapPartial (fn e => Option.mapPartial parseIntA (wAttr (e, "h"))) pgSz, 15840)
      val land = Option.mapPartial (fn e => wAttr (e, "orient")) pgSz = SOME "landscape"
      fun mar (nm, def) = Option.getOpt (Option.mapPartial (fn e => Option.mapPartial parseIntA (wAttr (e, nm))) pgMar, def)
      val hdrs = List.mapPartial (fn c =>
        if #localName (#name c) = "headerReference" then
          SOME (Option.getOpt (wAttr (c, "type"), "default"), Option.getOpt (wAttr (c, "id"), ""))
        else NONE) (Xml.childElements el)
      val ftrs = List.mapPartial (fn c =>
        if #localName (#name c) = "footerReference" then
          SOME (Option.getOpt (wAttr (c, "type"), "default"), Option.getOpt (wAttr (c, "id"), ""))
        else NONE) (Xml.childElements el)
    in
      {
        pageWidthTwip = w, pageHeightTwip = h, landscape = land,
        marginTopTwip = mar ("top", 1440), marginBottomTwip = mar ("bottom", 1440),
        marginLeftTwip = mar ("left", 1440), marginRightTwip = mar ("right", 1440),
        differentFirstPage = Option.getOpt (childBool (el, "titlePg"), false),
        headerRels = hdrs, footerRels = ftrs, raw = SOME el
      }
    end

  fun findRelPart (pkg : Opc.package, src : OpcUri.part_name option, kind : OoxmlNs.rel_kind) : OpcUri.part_name option =
    let
      val rels = case src of NONE => Opc.packageRelationships pkg | SOME p => Opc.partRelationships (pkg, p)
      val hit = List.find (fn r => case OoxmlNs.classifyRel (#relType r) of SOME (k, _) => k = kind | NONE => false) rels
    in
      Option.mapPartial (fn r => Opc.resolveRelTarget (pkg, src, r)) hit
    end

  fun parseStyles (pkg : Opc.package, mainPart : OpcUri.part_name, conf : OoxmlNs.conformance)
      : para_props * run_props * style_def list * style_def StringMap.map =
    case findRelPart (pkg, SOME mainPart, OoxmlNs.RelStyles) of
      NONE => (emptyParaProps, emptyRunProps, [], StringMap.empty)
    | SOME spn =>
        if not (Opc.hasPart (pkg, spn)) then (emptyParaProps, emptyRunProps, [], StringMap.empty)
        else
          let
            val doc = Opc.readPartXmlMce (mceCfg conf) (pkg, spn)
            val root = #root doc
            val (defP, defR) =
              case findLoc (root, "docDefaults") of
                NONE => (emptyParaProps, emptyRunProps)
              | SOME dd =>
                  let
                    val dp = case Option.mapPartial (fn x => findLoc (x, "pPr")) (findLoc (dd, "pPrDefault")) of
                               SOME e => parseParaProps e | NONE => emptyParaProps
                    val dr = case Option.mapPartial (fn x => findLoc (x, "rPr")) (findLoc (dd, "rPrDefault")) of
                               SOME e => parseRunProps e | NONE => emptyRunProps
                  in (dp, dr) end
            val defs =
              List.mapPartial
                (fn st =>
                  case wAttr (st, "styleId") of
                    NONE => NONE
                  | SOME sid =>
                      SOME {
                        id = sid,
                        kind = Option.getOpt (wAttr (st, "type"), "paragraph"),
                        name = childVal (st, "name"),
                        basedOn = childVal (st, "basedOn"),
                        isDefault = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (wAttr (st, "default")), false),
                        pPr = Option.map parseParaProps (findLoc (st, "pPr")),
                        rPr = Option.map parseRunProps (findLoc (st, "rPr"))
                      })
                (findLocs (root, "style"))
            val smap = List.foldl (fn (d, m) => StringMap.insert (m, #id d, d)) StringMap.empty defs
          in (defP, defR, defs, smap) end

  fun parseNumbering (pkg : Opc.package, mainPart : OpcUri.part_name, conf : OoxmlNs.conformance)
      : (int * num_lvl list) IntMap.map =
    case findRelPart (pkg, SOME mainPart, OoxmlNs.RelNumbering) of
      NONE => IntMap.empty
    | SOME npn =>
        if not (Opc.hasPart (pkg, npn)) then IntMap.empty
        else
          let
            val doc = Opc.readPartXmlMce (mceCfg conf) (pkg, npn)
            val root = #root doc
            fun parseLvls parent =
              List.map (fn lv => {
                ilvl = Option.getOpt (Option.mapPartial parseIntA (wAttr (lv, "ilvl")), 0),
                start = Option.getOpt (Option.mapPartial parseIntA (childVal (lv, "start")), 1),
                numFmt = Option.getOpt (childVal (lv, "numFmt"), "decimal"),
                lvlText = Option.getOpt (childVal (lv, "lvlText"), "%1.")
              }) (findLocs (parent, "lvl"))
            val absMap =
              List.foldl (fn (an, m) =>
                case Option.mapPartial parseIntA (wAttr (an, "abstractNumId")) of
                  SOME aid => IntMap.insert (m, aid, parseLvls an)
                | NONE => m) IntMap.empty (findLocs (root, "abstractNum"))
          in
            List.foldl (fn (numEl, m) =>
              case (Option.mapPartial parseIntA (wAttr (numEl, "numId")),
                    Option.mapPartial parseIntA (childVal (numEl, "abstractNumId"))) of
                (SOME nid, SOME aid) =>
                  let val baseLvls = Option.getOpt (IntMap.find (absMap, aid), [])
                  in IntMap.insert (m, nid, (aid, baseLvls)) end
              | _ => m) IntMap.empty (findLocs (root, "num"))
          end

  fun fromPackageOwned (pkg : Opc.package, owns : bool) : document =
    let
      val conf = OoxmlNs.detectConformance pkg
      val mainPart =
        case findRelPart (pkg, NONE, OoxmlNs.RelOfficeDocument) of
          SOME p => p
        | NONE => OpcUri.parse "/word/document.xml"
      val mainXml = Opc.readPartXmlMce (mceCfg conf) (pkg, mainPart)
      val (defP, defR, stList, stMap) = parseStyles (pkg, mainPart, conf)
      val numMap = parseNumbering (pkg, mainPart, conf)
    in
      {
        pkg = pkg, ownsPkg = owns, conf = conf, mainPart = mainPart, mainXml = mainXml,
        docDefaultPPr = defP, docDefaultRPr = defR, styleList = stList, styleMap = stMap,
        numMap = numMap
      }
    end

  fun fromPackage pkg = fromPackageOwned (pkg, false)
  fun openBytes data = fromPackageOwned (Opc.openBytes data, true)
  fun openFile path = fromPackageOwned (Opc.openFile path, true)
  fun close (d : document) = if #ownsPkg d then Opc.close (#pkg d) else ()
  fun packageOf (d : document) = #pkg d
  fun conformanceOf (d : document) = #conf d
  fun styles (d : document) = #styleList d

  fun bodyBlocks (d : document) : block list =
    case findLoc (#root (#mainXml d), "body") of
      SOME body => List.mapPartial parseBlock (Xml.childElements body)
    | NONE => []

  fun finalSection (d : document) : section_props =
    case Option.mapPartial (fn b => findLoc (b, "sectPr")) (findLoc (#root (#mainXml d), "body")) of
      SOME sp => parseSection sp
    | NONE => defaultSection

  (* ---- Style cascade resolution ---- *)

  fun optOr (SOME x, _) = SOME x | optOr (NONE, y) = y

  fun mergeParaProps (child : para_props, base : para_props) : para_props = {
    styleId = optOr (#styleId child, #styleId base),
    align = optOr (#align child, #align base),
    outlineLvl = optOr (#outlineLvl child, #outlineLvl base),
    numId = optOr (#numId child, #numId base),
    ilvl = optOr (#ilvl child, #ilvl base),
    spaceBeforeTwip = optOr (#spaceBeforeTwip child, #spaceBeforeTwip base),
    spaceAfterTwip = optOr (#spaceAfterTwip child, #spaceAfterTwip base),
    lineSpacingTwip = optOr (#lineSpacingTwip child, #lineSpacingTwip base),
    indentLeftTwip = optOr (#indentLeftTwip child, #indentLeftTwip base),
    indentRightTwip = optOr (#indentRightTwip child, #indentRightTwip base),
    indentFirstLineTwip = optOr (#indentFirstLineTwip child, #indentFirstLineTwip base),
    keepNext = optOr (#keepNext child, #keepNext base),
    keepLines = optOr (#keepLines child, #keepLines base),
    pageBreakBefore = optOr (#pageBreakBefore child, #pageBreakBefore base),
    bidi = optOr (#bidi child, #bidi base),
    raw = #raw child
  }

  fun mergeRunProps (child : run_props, base : run_props) : run_props = {
    styleId = optOr (#styleId child, #styleId base),
    bold = optOr (#bold child, #bold base),
    italic = optOr (#italic child, #italic base),
    underline = optOr (#underline child, #underline base),
    strike = optOr (#strike child, #strike base),
    smallCaps = optOr (#smallCaps child, #smallCaps base),
    allCaps = optOr (#allCaps child, #allCaps base),
    vanish = optOr (#vanish child, #vanish base),
    fontAscii = optOr (#fontAscii child, #fontAscii base),
    fontHAnsi = optOr (#fontHAnsi child, #fontHAnsi base),
    fontEastAsia = optOr (#fontEastAsia child, #fontEastAsia base),
    fontCs = optOr (#fontCs child, #fontCs base),
    sizeHalfPt = optOr (#sizeHalfPt child, #sizeHalfPt base),
    color = optOr (#color child, #color base),
    highlight = optOr (#highlight child, #highlight base),
    vertAlign = optOr (#vertAlign child, #vertAlign base),
    lang = optOr (#lang child, #lang base),
    rtl = optOr (#rtl child, #rtl base),
    raw = #raw child
  }

  fun styleChain (smap : style_def StringMap.map, sidOpt : string option) : style_def list =
    let
      fun walk (NONE, _, acc) = List.rev acc
        | walk (SOME sid, visited, acc) =
            if StringSet.member (visited, sid) then List.rev acc
            else
              case StringMap.find (smap, sid) of
                NONE => List.rev acc
              | SOME st => walk (#basedOn st, StringSet.add (visited, sid), st :: acc)
    in walk (sidOpt, StringSet.empty, []) end

  fun resolveParaProps (d : document) (p : paragraph) : para_props =
    let
      val chain = styleChain (#styleMap d, #styleId (#props p))
      val fromStyles = List.foldl (fn (st, acc) => case #pPr st of SOME pp => mergeParaProps (acc, pp) | NONE => acc) (#props p) chain
    in mergeParaProps (fromStyles, #docDefaultPPr d) end

  fun resolveRunProps (d : document) (p : paragraph, r : run) : run_props =
    let
      val rChain = styleChain (#styleMap d, #styleId (#props r))
      val pChain = styleChain (#styleMap d, #styleId (#props p))
      val r1 = List.foldl (fn (st, acc) => case #rPr st of SOME rp => mergeRunProps (acc, rp) | NONE => acc) (#props r) rChain
      val r2 = List.foldl (fn (st, acc) => case #rPr st of SOME rp => mergeRunProps (acc, rp) | NONE => acc) r1 pChain
    in mergeRunProps (r2, #docDefaultRPr d) end

  fun toRoman (n : int) : string =
    let
      val tbl = [(1000,"M"),(900,"CM"),(500,"D"),(400,"CD"),(100,"C"),(90,"XC"),
                 (50,"L"),(40,"XL"),(10,"X"),(9,"IX"),(5,"V"),(4,"IV"),(1,"I")]
      fun lp (k, []) = ""
        | lp (k, (v, s) :: rest) = if k >= v then s ^ lp (k - v, (v, s) :: rest) else lp (k, rest)
    in if n <= 0 then Int.toString n else lp (n, tbl) end

  fun toAlpha (n : int) : string =
    if n <= 0 then "" else OoxmlFormula.colToLetters (n - 1)

  fun formatCounter (fmt : string, n : int) : string =
    case fmt of
      "decimal" => Int.toString n
    | "lowerRoman" => Ascii.toLower (toRoman n)
    | "upperRoman" => toRoman n
    | "lowerLetter" => Ascii.toLower (toAlpha n)
    | "upperLetter" => toAlpha n
    | "bullet" => "*"
    | _ => Int.toString n

  fun resolveNumberLabel (d : document) {numId, ilvl, counters} : string option =
    case IntMap.find (#numMap d, numId) of
      NONE => NONE
    | SOME (_, lvls) =>
        (case List.find (fn l => #ilvl l = ilvl) lvls of
           NONE => NONE
         | SOME lv =>
             let
               val pat = #lvlText lv
               val n = String.size pat
               val outRev = ref ([] : string list)
               fun lp i =
                 if i >= n then ()
                 else if String.sub (pat, i) = #"%" andalso i + 1 < n
                         andalso Char.isDigit (String.sub (pat, i + 1)) then
                   let
                     val idx = Char.ord (String.sub (pat, i + 1)) - Char.ord #"1"
                     val cVal = if idx >= 0 andalso idx < length counters then List.nth (counters, idx) else #start lv
                     val cFmt = case List.find (fn l => #ilvl l = idx) lvls of SOME l2 => #numFmt l2 | NONE => #numFmt lv
                   in outRev := formatCounter (cFmt, cVal) :: !outRev; lp (i + 2) end
                 else (outRev := String.str (String.sub (pat, i)) :: !outRev; lp (i + 1))
               val () = lp 0
             in SOME (String.concat (List.rev (!outRev))) end)

  (* ---- Headers, Footers, Notes, Comments, Theme, Charts, Macros ---- *)

  fun readRelBlocks (d : document, rels : (string * string) list) : (string * block list) list =
    let val partRels = Opc.partRelationships (#pkg d, #mainPart d)
    in
      List.mapPartial (fn (kind, rId) =>
        case Opc.findRelById (partRels, rId) of
          NONE => NONE
        | SOME rel =>
            (case Opc.resolveRelTarget (#pkg d, SOME (#mainPart d), rel) of
               SOME pn =>
                 if Opc.hasPart (#pkg d, pn) then
                   let val doc = Opc.readPartXmlMce (mceCfg (#conf d)) (#pkg d, pn)
                   in SOME (kind, List.mapPartial parseBlock (Xml.childElements (#root doc))) end
                 else NONE
             | NONE => NONE)) rels
    end

  fun headers d = readRelBlocks (d, #headerRels (finalSection d))
  fun footers d = readRelBlocks (d, #footerRels (finalSection d))

  fun readNotes (d : document, relKind : OoxmlNs.rel_kind, tag : string) : note list =
    case findRelPart (#pkg d, SOME (#mainPart d), relKind) of
      NONE => []
    | SOME pn =>
        if not (Opc.hasPart (#pkg d, pn)) then []
        else
          let val doc = Opc.readPartXmlMce (mceCfg (#conf d)) (#pkg d, pn)
          in
            List.map (fn el => {
              id = Option.getOpt (Option.mapPartial parseIntA (wAttr (el, "id")), 0),
              noteType = wAttr (el, "type"),
              blocks = List.mapPartial parseBlock (Xml.childElements el)
            }) (findLocs (#root doc, tag))
          end

  fun footnotes d = readNotes (d, OoxmlNs.RelFootnotes, "footnote")
  fun endnotes d = readNotes (d, OoxmlNs.RelEndnotes, "endnote")

  fun comments (d : document) : comment list =
    let
      (* Load commentsExtended.xml if present for threaded parentParaId & done status *)
      val extMap : (string option * bool) StringMap.map =
        case findRelPart (#pkg d, SOME (#mainPart d), OoxmlNs.RelCommentsExtended) of
          NONE => StringMap.empty
        | SOME epn =>
            if not (Opc.hasPart (#pkg d, epn)) then StringMap.empty
            else
              let val edoc = Opc.readPartXml (#pkg d, epn)
              in
                List.foldl (fn (ce, m) =>
                  case wAttr (ce, "paraId") of
                    SOME pid =>
                      let val parent = wAttr (ce, "paraIdParent")
                          val doneB = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (wAttr (ce, "done")), false)
                      in StringMap.insert (m, pid, (parent, doneB)) end
                  | NONE => m) StringMap.empty (findLocs (#root edoc, "commentEx"))
              end
    in
      case findRelPart (#pkg d, SOME (#mainPart d), OoxmlNs.RelComments) of
        NONE => []
      | SOME cpn =>
          if not (Opc.hasPart (#pkg d, cpn)) then []
          else
            let val doc = Opc.readPartXmlMce (mceCfg (#conf d)) (#pkg d, cpn)
            in
              List.map (fn el =>
                let
                  val firstParaId =
                    case findLoc (el, "p") of
                      SOME p => wAttr (p, "paraId")
                    | NONE => NONE
                  val (parId, res) =
                    case Option.mapPartial (fn pid => StringMap.find (extMap, pid)) firstParaId of
                      SOME pair => pair
                    | NONE => (NONE, false)
                  val dateOpt =
                    Option.mapPartial (fn s =>
                      SOME (CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s)
                      handle _ => NONE) (wAttr (el, "date"))
                in
                  {
                    id = Option.getOpt (Option.mapPartial parseIntA (wAttr (el, "id")), 0),
                    author = Option.getOpt (wAttr (el, "author"), ""),
                    initials = wAttr (el, "initials"),
                    date = dateOpt,
                    paraId = firstParaId,
                    parentParaId = parId,
                    resolved = res,
                    blocks = List.mapPartial parseBlock (Xml.childElements el)
                  }
                end) (findLocs (#root doc, "comment"))
            end
    end

  fun theme (d : document) : OoxmlColor.theme option =
    case findRelPart (#pkg d, SOME (#mainPart d), OoxmlNs.RelTheme) of
      SOME pn => if Opc.hasPart (#pkg d, pn) then SOME (OoxmlColor.parseTheme (Opc.readPartXml (#pkg d, pn))) else NONE
    | NONE => NONE

  fun charts (d : document) : (OpcUri.part_name * OoxmlChart.chart) list =
    let val rels = Opc.partRelationships (#pkg d, #mainPart d)
    in
      List.mapPartial (fn r =>
        case OoxmlNs.classifyRel (#relType r) of
          SOME (OoxmlNs.RelChart, _) =>
            (case Opc.resolveRelTarget (#pkg d, SOME (#mainPart d), r) of
               SOME pn => if Opc.hasPart (#pkg d, pn) then SOME (pn, OoxmlChart.parse (Opc.readPartXml (#pkg d, pn))) else NONE
             | NONE => NONE)
        | _ => NONE) rels
    end

  fun hasMacros (d : document) : bool =
    isSome (findRelPart (#pkg d, SOME (#mainPart d), OoxmlNs.RelVbaProject))

  (* ---- Text Extraction & Pretty ---- *)

  fun itemText (it : run_item) : string =
    case it of
      RText s => s
    | RTab => "\t"
    | RBreak _ => "\n"
    | RCr => "\n"
    | RNoBreakHyphen => "-"
    | _ => ""

  fun inlineText (inl : inline_node) : string =
    case inl of
      IRun r => String.concat (List.map itemText (#items r))
    | IHyperlink {children, ...} => String.concat (List.map inlineText children)
    | ISimpleField {children, ...} => String.concat (List.map inlineText children)
    | IMath m => OoxmlMath.toPlainText m
    | IIns {children, ...} => String.concat (List.map inlineText children)
    | ISdtInline {children, ...} => String.concat (List.map inlineText children)
    | _ => ""

  fun blockText (b : block) : string =
    case b of
      BParagraph p => String.concat (List.map inlineText (#inlines p))
    | BTable t =>
        String.concatWith "\n"
          (List.map (fn row =>
            String.concatWith "\t" (List.map (fn cell => String.concatWith " " (List.map blockText (#blocks cell))) (#cells row)))
            (#rows t))
    | BSdtBlock {blocks, ...} => String.concatWith "\n" (List.map blockText blocks)
    | BRaw _ => ""

  fun extractText (d : document) : string =
    String.concatWith "\n" (List.map blockText (bodyBlocks d))

  fun toPretty (d : document) : unit Pretty.doc =
    let
      val blks = bodyBlocks d
      val hdr = Pretty.text ("DOCX (" ^ (case #conf d of OoxmlNs.Strict => "Strict" | OoxmlNs.Transitional => "Transitional")
                             ^ ", " ^ Int.toString (length blks) ^ " blocks)")
      fun vcat [] = Pretty.empty
        | vcat [x] = x
        | vcat (x :: xs) = Pretty.concat [x, Pretty.hardline, vcat xs]
      val lines = List.map (fn b => Pretty.text ("  " ^ blockText b)) blks
    in vcat (hdr :: lines) end

  (* ---- Convenience Constructors ---- *)

  fun simpleRun (s : string) : run = {props = emptyRunProps, items = [RText s], raw = NONE}
  fun simpleParagraph (s : string) : paragraph = {props = emptyParaProps, inlines = [IRun (simpleRun s)], raw = NONE}
  fun styledParagraph {styleId, runs} : paragraph = {
    props = {
      styleId = styleId, align = NONE, outlineLvl = NONE, numId = NONE, ilvl = NONE,
      spaceBeforeTwip = NONE, spaceAfterTwip = NONE, lineSpacingTwip = NONE,
      indentLeftTwip = NONE, indentRightTwip = NONE, indentFirstLineTwip = NONE,
      keepNext = NONE, keepLines = NONE, pageBreakBefore = NONE, bidi = NONE, raw = NONE
    },
    inlines = List.map IRun runs,
    raw = NONE
  }

  fun simpleTable (rows : string list list) : table = {
    styleId = SOME "TableGrid",
    gridColsTwip = case rows of r :: _ => List.map (fn _ => 2400) r | [] => [],
    rows = List.map (fn cols => {
      isHeader = false, cantSplit = false,
      cells = List.map (fn txt => {gridSpan = 1, vMerge = NONE, widthTwip = SOME 2400, blocks = [BParagraph (simpleParagraph txt)], raw = NONE}) cols,
      raw = NONE
    }) rows,
    raw = NONE
  }

  (* ---- XML Serializers (Strict & Transitional schema-valid) ---- *)

  fun mkXmlDoc root : Xml.document = {
    version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
    baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
  }

  fun serializeRun (conf : OoxmlNs.conformance) (r : run) : Xml.element =
    case #raw r of
      SOME e => e
    | NONE =>
        let
          val w = XmlBuild.ns {prefix = SOME "w", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsWml)}
          val pr = #props r
          fun wVal (loc, v) = #node w loc [#attr w ("val", v)] []
          fun wBool (loc, SOME true) = [#node w loc [] []]
            | wBool (loc, SOME false) = [wVal (loc, OoxmlUnit.formatOnOff conf false)]
            | wBool (_, NONE) = []
          val rFontsAttrs =
            (case #fontAscii pr of SOME f => [#attr w ("ascii", f)] | NONE => [])
            @ (case #fontHAnsi pr of SOME f => [#attr w ("hAnsi", f)] | NONE => [])
            @ (case #fontEastAsia pr of SOME f => [#attr w ("eastAsia", f)] | NONE => [])
            @ (case #fontCs pr of SOME f => [#attr w ("cs", f)] | NONE => [])
          val rPrChs =
            (case #styleId pr of SOME s => [wVal ("rStyle", s)] | NONE => [])
            @ (if null rFontsAttrs then [] else [#node w "rFonts" rFontsAttrs []])
            @ wBool ("b", #bold pr)
            @ wBool ("i", #italic pr)
            @ wBool ("caps", #allCaps pr)
            @ wBool ("smallCaps", #smallCaps pr)
            @ wBool ("strike", #strike pr)
            @ wBool ("vanish", #vanish pr)
            @ (case #color pr of SOME c => [wVal ("color", c)] | NONE => [])
            @ (case #sizeHalfPt pr of SOME sz => [wVal ("sz", Int.toString sz), wVal ("szCs", Int.toString sz)] | NONE => [])
            @ (case #highlight pr of SOME h => [wVal ("highlight", h)] | NONE => [])
            @ (case #underline pr of SOME u => [wVal ("u", u)] | NONE => [])
            @ (case #vertAlign pr of SOME va => [wVal ("vertAlign", va)] | NONE => [])
            @ wBool ("rtl", #rtl pr)
            @ (case #lang pr of SOME l => [wVal ("lang", l)] | NONE => [])
          val rPrNode = if null rPrChs then [] else [#node w "rPr" [] rPrChs]
          fun serItem it =
            case it of
              RText s =>
                let val spAttr =
                  if size s > 0 andalso (String.sub (s, 0) = #" " orelse String.sub (s, size s - 1) = #" "
                                         orelse String.sub (s, 0) = #"\t" orelse String.sub (s, size s - 1) = #"\t")
                  then [XmlBuild.xmlSpace true] else []
                in #node w "t" spAttr [XmlBuild.txt s] end
            | RTab => #node w "tab" [] []
            | RBreak ty => if ty = "textWrapping" then #node w "br" [] [] else #node w "br" [#attr w ("type", ty)] []
            | RCr => #node w "cr" [] []
            | RSoftHyphen => #node w "softHyphen" [] []
            | RNoBreakHyphen => #node w "noBreakHyphen" [] []
            | RSym {font, charHex} => #node w "sym" [#attr w ("font", font), #attr w ("char", charHex)] []
            | RDrawing wd => Xml.Element (OoxmlDrawing.writeWordDrawing conf wd)
            | RPict v => Xml.Element (#raw v)
            | RFootnoteRef id => #node w "footnoteReference" [#attr w ("id", Int.toString id)] []
            | REndnoteRef id => #node w "endnoteReference" [#attr w ("id", Int.toString id)] []
            | RCommentRef id => #node w "commentReference" [#attr w ("id", Int.toString id)] []
            | RFldChar {kind, dirty} =>
                let val dAttr = if dirty then [#attr w ("dirty", OoxmlUnit.formatOnOff conf true)] else []
                in #node w "fldChar" (#attr w ("fldCharType", kind) :: dAttr) [] end
            | RInstrText s => #node w "instrText" [XmlBuild.xmlSpace true] [XmlBuild.txt s]
            | RDelText s => #node w "delText" [XmlBuild.xmlSpace true] [XmlBuild.txt s]
            | RPageNum => #node w "pgNum" [] []
            | RRaw e => Xml.Element e
        in
          #el w "r" [] (rPrNode @ List.map serItem (#items r))
        end

  fun serializeInline (conf : OoxmlNs.conformance) (inl : inline_node) : Xml.node =
    let
      val w = XmlBuild.ns {prefix = SOME "w", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsWml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsRel)}
    in
      case inl of
        IRun run => Xml.Element (serializeRun conf run)
      | IHyperlink {raw = SOME e, ...} => Xml.Element e
      | IHyperlink {relId, anchor, tooltip, children, raw = NONE} =>
          let
            val attrs =
              (case relId of SOME id => [#attr r ("id", id)] | NONE => [])
              @ (case anchor of SOME a => [#attr w ("anchor", a)] | NONE => [])
              @ (case tooltip of SOME t => [#attr w ("tooltip", t)] | NONE => [])
          in #node w "hyperlink" attrs (List.map (serializeInline conf) children) end
      | ISimpleField {raw = SOME e, ...} => Xml.Element e
      | ISimpleField {instr, children, raw = NONE} =>
          #node w "fldSimple" [#attr w ("instr", instr)] (List.map (serializeInline conf) children)
      | IMath m => Xml.Element (OoxmlMath.writeElement conf m)
      | IBookmarkStart {id, name} => #node w "bookmarkStart" [#attr w ("id", Int.toString id), #attr w ("name", name)] []
      | IBookmarkEnd id => #node w "bookmarkEnd" [#attr w ("id", Int.toString id)] []
      | ICommentRangeStart id => #node w "commentRangeStart" [#attr w ("id", Int.toString id)] []
      | ICommentRangeEnd id => #node w "commentRangeEnd" [#attr w ("id", Int.toString id)] []
      | IIns {id, author, date, children} =>
          let val dAttr = case date of SOME d => [#attr w ("date", d)] | NONE => []
          in #node w "ins" (#attr w ("id", Int.toString id) :: #attr w ("author", author) :: dAttr) (List.map (serializeInline conf) children) end
      | IDel {id, author, date, children} =>
          let val dAttr = case date of SOME d => [#attr w ("date", d)] | NONE => []
          in #node w "del" (#attr w ("id", Int.toString id) :: #attr w ("author", author) :: dAttr) (List.map (serializeInline conf) children) end
      | ISdtInline {raw = SOME e, ...} => Xml.Element e
      | ISdtInline {tag, alias, children, ...} =>
          let
            val prChs =
              (case alias of SOME a => [#node w "alias" [#attr w ("val", a)] []] | NONE => [])
              @ (case tag of SOME t => [#node w "tag" [#attr w ("val", t)] []] | NONE => [])
          in
            #node w "sdt" [] [
              #node w "sdtPr" [] prChs,
              #node w "sdtContent" [] (List.map (serializeInline conf) children)
            ]
          end
      | IRaw e => Xml.Element e
    end

  fun serializeParagraph (conf : OoxmlNs.conformance) (p : paragraph) : Xml.element =
    case #raw p of
      SOME e => e
    | NONE =>
        let
          val w = XmlBuild.ns {prefix = SOME "w", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsWml)}
          val pr = #props p
          fun wVal (loc, v) = #node w loc [#attr w ("val", v)] []
          fun wBool (loc, SOME true) = [#node w loc [] []]
            | wBool (loc, SOME false) = [wVal (loc, OoxmlUnit.formatOnOff conf false)]
            | wBool (_, NONE) = []
          val spAttrs =
            (case #spaceBeforeTwip pr of SOME n => [#attr w ("before", fmtIntA n)] | NONE => [])
            @ (case #spaceAfterTwip pr of SOME n => [#attr w ("after", fmtIntA n)] | NONE => [])
            @ (case #lineSpacingTwip pr of SOME n => [#attr w ("line", fmtIntA n)] | NONE => [])
          val indAttrs =
            (case #indentLeftTwip pr of SOME n => [#attr w ("left", fmtIntA n)] | NONE => [])
            @ (case #indentRightTwip pr of SOME n => [#attr w ("right", fmtIntA n)] | NONE => [])
            @ (case #indentFirstLineTwip pr of SOME n => [#attr w ("firstLine", fmtIntA n)] | NONE => [])
          val numNode =
            case (#numId pr, #ilvl pr) of
              (SOME nid, ilOpt) => [#node w "numPr" [] [wVal ("ilvl", Int.toString (Option.getOpt (ilOpt, 0))), wVal ("numId", Int.toString nid)]]
            | _ => []
          val pPrChs =
            (case #styleId pr of SOME s => [wVal ("pStyle", s)] | NONE => [])
            @ wBool ("keepNext", #keepNext pr)
            @ wBool ("keepLines", #keepLines pr)
            @ wBool ("pageBreakBefore", #pageBreakBefore pr)
            @ numNode
            @ wBool ("bidi", #bidi pr)
            @ (if null spAttrs then [] else [#node w "spacing" spAttrs []])
            @ (if null indAttrs then [] else [#node w "ind" indAttrs []])
            @ (case #align pr of SOME a => [wVal ("jc", a)] | NONE => [])
            @ (case #outlineLvl pr of SOME ol => [wVal ("outlineLvl", Int.toString ol)] | NONE => [])
          val pPrNode = if null pPrChs then [] else [#node w "pPr" [] pPrChs]
        in
          #el w "p" [] (pPrNode @ List.map (serializeInline conf) (#inlines p))
        end

  fun serializeTable (conf : OoxmlNs.conformance) (t : table) : Xml.element =
    case #raw t of
      SOME e => e
    | NONE =>
        let
          val w = XmlBuild.ns {prefix = SOME "w", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsWml)}
          val tblPrChs =
            (case #styleId t of SOME s => [#node w "tblStyle" [#attr w ("val", s)] []] | NONE => [])
            @ [#node w "tblW" [#attr w ("w", "0"), #attr w ("type", "auto")] []]
          val gridCols = List.map (fn cw => #node w "gridCol" [#attr w ("w", Int.toString cw)] []) (#gridColsTwip t)
          fun serCell (c : table_cell) =
            let
              val tcPrChs =
                (case #widthTwip c of SOME tw => [#node w "tcW" [#attr w ("w", Int.toString tw), #attr w ("type", "dxa")] []] | NONE => [])
                @ (if #gridSpan c > 1 then [#node w "gridSpan" [#attr w ("val", Int.toString (#gridSpan c))] []] else [])
                @ (case #vMerge c of SOME "restart" => [#node w "vMerge" [#attr w ("val", "restart")] []]
                                   | SOME _ => [#node w "vMerge" [] []]
                                   | NONE => [])
              val tcPrNode = if null tcPrChs then [] else [#node w "tcPr" [] tcPrChs]
              val blks = if null (#blocks c) then [BParagraph (simpleParagraph "")] else #blocks c
            in #node w "tc" [] (tcPrNode @ List.map (serializeBlock conf) blks) end
          fun serRow (row : table_row) =
            let
              val trPrChs =
                (if #cantSplit row then [#node w "cantSplit" [] []] else [])
                @ (if #isHeader row then [#node w "tblHeader" [] []] else [])
              val trPrNode = if null trPrChs then [] else [#node w "trPr" [] trPrChs]
            in #node w "tr" [] (trPrNode @ List.map serCell (#cells row)) end
        in
          #el w "tbl" [] (
            [#node w "tblPr" [] tblPrChs, #node w "tblGrid" [] gridCols]
            @ List.map serRow (#rows t)
          )
        end

  and serializeBlock (conf : OoxmlNs.conformance) (b : block) : Xml.node =
    case b of
      BParagraph p => Xml.Element (serializeParagraph conf p)
    | BTable t => Xml.Element (serializeTable conf t)
    | BSdtBlock {raw = SOME e, ...} => Xml.Element e
    | BSdtBlock {tag, alias, blocks, ...} =>
        let
          val w = XmlBuild.ns {prefix = SOME "w", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsWml)}
          val prChs =
            (case alias of SOME a => [#node w "alias" [#attr w ("val", a)] []] | NONE => [])
            @ (case tag of SOME t => [#node w "tag" [#attr w ("val", t)] []] | NONE => [])
        in #node w "sdt" [] [#node w "sdtPr" [] prChs, #node w "sdtContent" [] (List.map (serializeBlock conf) blocks)] end
    | BRaw e => Xml.Element e

  (* ---- Lossless Surgical Editor ---- *)

  type editor = {
    opcEd : Opc.editor,
    ownsOpc : bool,
    conf : OoxmlNs.conformance,
    mainPart : OpcUri.part_name,
    mainCt : string,
    mainDoc : Xml.document ref,
    nextId : int ref,
    nextMedia : int ref,
    nextHeader : int ref,
    nextFooter : int ref,
    commentsDoc : Xml.document option ref,
    footnotesDoc : Xml.document option ref,
    basePkg : Opc.package option
  }

  val ctDocxMain = "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"
  val ctStyles = "application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"
  val ctSettings = "application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"
  val ctComments = "application/vnd.openxmlformats-officedocument.wordprocessingml.comments+xml"
  val ctFootnotes = "application/vnd.openxmlformats-officedocument.wordprocessingml.footnotes+xml"
  val ctHeader = "application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"
  val ctFooter = "application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"

  fun maxIdInDoc (doc : Xml.document) : int =
    let
      val mx = ref 1
      fun walk (e : Xml.element) =
        (case Option.mapPartial parseIntA (wAttr (e, "id")) of
           SOME n => if n > !mx then mx := n else ()
         | NONE => ();
         List.app walk (Xml.childElements e))
      val () = walk (#root doc)
    in !mx + 1 end

  fun createEditor {conformance : OoxmlNs.conformance} : editor =
    let
      val w = XmlBuild.ns {prefix = SOME "w", uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsWml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsRel)}
      val wp = XmlBuild.ns {prefix = SOME "wp", uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsDmlWp)}
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsDml)}
      val m = XmlBuild.ns {prefix = SOME "m", uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsMath)}

      val docRoot =
        #el w "document" [#decl w, #decl r, #decl wp, #decl a, #decl m] [
          #node w "body" [] [
            #node w "sectPr" [] [
              #node w "pgSz" [#attr w ("w", "12240"), #attr w ("h", "15840")] [],
              #node w "pgMar" [#attr w ("top", "1440"), #attr w ("right", "1440"),
                               #attr w ("bottom", "1440"), #attr w ("left", "1440"),
                               #attr w ("header", "720"), #attr w ("footer", "720"), #attr w ("gutter", "0")] []
            ]
          ]
        ]
      val stylesRoot =
        #el w "styles" [#decl w] [
          #node w "docDefaults" [] [
            #node w "rPrDefault" [] [#node w "rPr" [] [
              #node w "rFonts" [#attr w ("ascii", "Calibri"), #attr w ("hAnsi", "Calibri")] [],
              #node w "sz" [#attr w ("val", "22")] [],
              #node w "szCs" [#attr w ("val", "22")] []
            ]],
            #node w "pPrDefault" [] []
          ],
          #node w "style" [#attr w ("type", "paragraph"), #attr w ("default", OoxmlUnit.formatOnOff conformance true), #attr w ("styleId", "Normal")] [
            #node w "name" [#attr w ("val", "Normal")] []
          ],
          #node w "style" [#attr w ("type", "paragraph"), #attr w ("styleId", "Heading1")] [
            #node w "name" [#attr w ("val", "heading 1")] [],
            #node w "basedOn" [#attr w ("val", "Normal")] [],
            #node w "pPr" [] [#node w "keepNext" [] [], #node w "outlineLvl" [#attr w ("val", "0")] []],
            #node w "rPr" [] [#node w "b" [] [], #node w "sz" [#attr w ("val", "32")] []]
          ],
          #node w "style" [#attr w ("type", "table"), #attr w ("styleId", "TableGrid")] [
            #node w "name" [#attr w ("val", "Table Grid")] [],
            #node w "tblPr" [] [
              #node w "tblBorders" [] [
                #node w "top" [#attr w ("val", "single"), #attr w ("sz", "4"), #attr w ("space", "0"), #attr w ("color", "auto")] [],
                #node w "left" [#attr w ("val", "single"), #attr w ("sz", "4"), #attr w ("space", "0"), #attr w ("color", "auto")] [],
                #node w "bottom" [#attr w ("val", "single"), #attr w ("sz", "4"), #attr w ("space", "0"), #attr w ("color", "auto")] [],
                #node w "right" [#attr w ("val", "single"), #attr w ("sz", "4"), #attr w ("space", "0"), #attr w ("color", "auto")] [],
                #node w "insideH" [#attr w ("val", "single"), #attr w ("sz", "4"), #attr w ("space", "0"), #attr w ("color", "auto")] [],
                #node w "insideV" [#attr w ("val", "single"), #attr w ("sz", "4"), #attr w ("space", "0"), #attr w ("color", "auto")] []
              ]
            ]
          ]
        ]
      val settingsRoot =
        #el w "settings" [#decl w] [
          #node w "compat" [] [
            #node w "compatSetting" [
              #attr w ("name", "compatibilityMode"),
              #attr w ("uri", "http://schemas.microsoft.com/office/word"),
              #attr w ("val", "15")
            ] []
          ]
        ]

      val opcEd = Opc.emptyEditor ()
      val mainPn = OpcUri.parse "/word/document.xml"
      val () = Opc.setPartXml opcEd {name = OpcUri.parse "/word/styles.xml", contentType = ctStyles, doc = mkXmlDoc stylesRoot}
      val () = Opc.setPartXml opcEd {name = OpcUri.parse "/word/settings.xml", contentType = ctSettings, doc = mkXmlDoc settingsRoot}
      val () = ignore (Opc.addPackageRel opcEd {relType = OoxmlNs.relUri (conformance, OoxmlNs.RelOfficeDocument), target = "word/document.xml", targetMode = Opc.Internal})
      val () = ignore (Opc.addPartRel opcEd (mainPn, {relType = OoxmlNs.relUri (conformance, OoxmlNs.RelStyles), target = "styles.xml", targetMode = Opc.Internal}))
      val () = ignore (Opc.addPartRel opcEd (mainPn, {relType = OoxmlNs.relUri (conformance, OoxmlNs.RelSettings), target = "settings.xml", targetMode = Opc.Internal}))
    in
      {
        opcEd = opcEd, ownsOpc = true, conf = conformance, mainPart = mainPn, mainCt = ctDocxMain,
        mainDoc = ref (mkXmlDoc docRoot), nextId = ref 1, nextMedia = ref 1, nextHeader = ref 1, nextFooter = ref 1,
        commentsDoc = ref NONE, footnotesDoc = ref NONE, basePkg = NONE
      }
    end

  fun editFromPkg (pkg : Opc.package, owns : bool) : editor =
    let
      val conf = OoxmlNs.detectConformance pkg
      val mainPn = Option.getOpt (findRelPart (pkg, NONE, OoxmlNs.RelOfficeDocument), OpcUri.parse "/word/document.xml")
      val mainCt = Option.getOpt (Opc.contentTypeOf (pkg, mainPn), ctDocxMain)
      (* Keep LOSSLESS un-preprocessed XML for surgical edits! *)
      val mainDoc = Opc.readPartXml (pkg, mainPn)
      val opcEd = Opc.editPackage pkg
    in
      {
        opcEd = opcEd, ownsOpc = owns, conf = conf, mainPart = mainPn, mainCt = mainCt,
        mainDoc = ref mainDoc, nextId = ref (maxIdInDoc mainDoc), nextMedia = ref 100,
        nextHeader = ref 10, nextFooter = ref 10,
        commentsDoc = ref NONE, footnotesDoc = ref NONE, basePkg = SOME pkg
      }
    end

  fun editDocument (d : document) = editFromPkg (#pkg d, false)
  fun editBytes data = editFromPkg (Opc.openBytes data, true)
  fun editFile path = editFromPkg (Opc.openFile path, true)

  fun closeEditor (ed : editor) =
    (Opc.closeEditor (#opcEd ed);
     if #ownsOpc ed then (case #basePkg ed of SOME p => Opc.close p | NONE => ()) else ())

  fun opcEditorOf (ed : editor) = #opcEd ed

  fun allocId (ed : editor) : int =
    let val id = !(#nextId ed) in #nextId ed := id + 1; id end

  (* Modify <w:body> children cleanly while preserving trailing <w:sectPr> *)
  fun updateBodyChildren (ed : editor, f : Xml.node list -> Xml.node list) =
    let
      val doc = !(#mainDoc ed)
      val root = #root doc
      val newChildren =
        List.map (fn n =>
          case n of
            Xml.Element e =>
              if #localName (#name e) = "body" then
                Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = f (#children e)}
              else n
          | other => other) (#children root)
      val newRoot = {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = newChildren}
    in
      #mainDoc ed := {
        version = #version doc, encoding = #encoding doc, standalone = #standalone doc,
        baseUri = #baseUri doc, prolog = #prolog doc, doctype = #doctype doc,
        root = newRoot, epilog = #epilog doc
      }
    end

  fun splitTrailingSectPr (nodes : Xml.node list) : Xml.node list * Xml.node list =
    case List.rev nodes of
      (last as Xml.Element e) :: revInit =>
        if #localName (#name e) = "sectPr" then (List.rev revInit, [last])
        else (nodes, [])
    | _ => (nodes, [])

  fun appendParagraph (ed : editor) (p : paragraph) =
    let val pNode = Xml.Element (serializeParagraph (#conf ed) p)
    in updateBodyChildren (ed, fn ch => let val (init, tail) = splitTrailingSectPr ch in init @ [pNode] @ tail end) end

  fun insertParagraphAt (ed : editor) (idx : int, p : paragraph) =
    let val pNode = Xml.Element (serializeParagraph (#conf ed) p)
    in
      updateBodyChildren (ed, fn ch =>
        let
          val (init, tail) = splitTrailingSectPr ch
          val k = Int.max (0, Int.min (idx, length init))
        in List.take (init, k) @ [pNode] @ List.drop (init, k) @ tail end)
    end

  fun appendTable (ed : editor) (t : table) =
    let val tNode = Xml.Element (serializeTable (#conf ed) t)
    in updateBodyChildren (ed, fn ch => let val (init, tail) = splitTrailingSectPr ch in init @ [tNode] @ tail end) end

  fun setTableCellText (ed : editor) {tableIndex, row, col, text} =
    let
      val pNode = Xml.Element (serializeParagraph (#conf ed) (simpleParagraph text))
      val tblSeen = ref 0
      fun updCell (tc : Xml.element) : Xml.element =
        let
          val tcPr = List.filter (fn Xml.Element e => #localName (#name e) = "tcPr" | _ => false) (#children tc)
        in {name = #name tc, namespaces = #namespaces tc, attributes = #attributes tc, children = tcPr @ [pNode]} end
      fun updRow (tr : Xml.element) : Xml.element =
        let
          val cIdx = ref 0
          val chs = List.map (fn n =>
            case n of
              Xml.Element e =>
                if #localName (#name e) = "tc" then
                  let val i = !cIdx val () = cIdx := i + 1
                  in if i = col then Xml.Element (updCell e) else n end
                else n
            | _ => n) (#children tr)
        in {name = #name tr, namespaces = #namespaces tr, attributes = #attributes tr, children = chs} end
      fun updTbl (tbl : Xml.element) : Xml.element =
        let
          val rIdx = ref 0
          val chs = List.map (fn n =>
            case n of
              Xml.Element e =>
                if #localName (#name e) = "tr" then
                  let val i = !rIdx val () = rIdx := i + 1
                  in if i = row then Xml.Element (updRow e) else n end
                else n
            | _ => n) (#children tbl)
        in {name = #name tbl, namespaces = #namespaces tbl, attributes = #attributes tbl, children = chs} end
    in
      updateBodyChildren (ed, fn chs =>
        List.map (fn n =>
          case n of
            Xml.Element e =>
              if #localName (#name e) = "tbl" then
                let val ti = !tblSeen val () = tblSeen := ti + 1
                in if ti = tableIndex then Xml.Element (updTbl e) else n end
              else n
          | _ => n) chs)
    end

  fun replaceAllSubstr (src : string, find : string, repl : string) : string * int =
    let
      val flen = String.size find
      val slen = String.size src
    in
      if flen = 0 then (src, 0)
      else
        let
          val partsRev = ref ([] : string list)
          val count = ref 0
          fun lp i =
            if i + flen > slen then
              if i < slen then partsRev := String.extract (src, i, NONE) :: !partsRev else ()
            else if String.substring (src, i, flen) = find then
              (count := !count + 1; partsRev := repl :: !partsRev; lp (i + flen))
            else
              (partsRev := String.str (String.sub (src, i)) :: !partsRev; lp (i + 1))
          val () = lp 0
        in (String.concat (List.rev (!partsRev)), !count) end
    end

  fun mapXmlTree (f : Xml.element -> Xml.element) (doc : Xml.document) : Xml.document =
    let
      fun walk e =
        let val e1 = {name = #name e, namespaces = #namespaces e, attributes = #attributes e,
                      children = List.map (fn Xml.Element ch => Xml.Element (walk ch) | other => other) (#children e)}
        in f e1 end
    in
      {version = #version doc, encoding = #encoding doc, standalone = #standalone doc,
       baseUri = #baseUri doc, prolog = #prolog doc, doctype = #doctype doc,
       root = walk (#root doc), epilog = #epilog doc}
    end

  fun replaceText (ed : editor) {find, replace} : int =
    let
      val total = ref 0
      fun updEl (e : Xml.element) =
        if #localName (#name e) = "t" then
          let
            val oldTxt = Xml.textContent e
            val (newTxt, c) = replaceAllSubstr (oldTxt, find, replace)
          in
            if c = 0 then e
            else
              let
                val () = total := !total + c
                val needSp = size newTxt > 0 andalso (String.sub (newTxt, 0) = #" " orelse String.sub (newTxt, size newTxt - 1) = #" ")
                val attrs1 =
                  if needSp andalso not (List.exists (fn a => #localName (#name a) = "space") (#attributes e)) then
                    {name = {uri = SOME XmlName.xmlNamespace, prefix = SOME "xml", localName = "space"},
                     value = "preserve", attrType = XmlDtd.CData, specified = true} :: #attributes e
                  else #attributes e
              in {name = #name e, namespaces = #namespaces e, attributes = attrs1, children = [Xml.Text newTxt]} end
          end
        else e
      val () = #mainDoc ed := mapXmlTree updEl (!(#mainDoc ed))
    in !total end

  fun extractMergeFieldName (instr : string) : string option =
    let val toks = String.tokens Char.isSpace instr
    in
      case toks of
        kw :: fieldName :: _ =>
          if Ascii.toUpper kw = "MERGEFIELD" then
            SOME (String.implode (List.filter (fn c => c <> #"\"") (String.explode fieldName)))
          else NONE
      | _ => NONE
    end

  fun fillMergeFields (ed : editor) (bindings : (string * string) list) : int =
    let
      val count = ref 0
      fun lookup nm =
        Option.map #2 (List.find (fn (k, _) => Ascii.toLower k = Ascii.toLower nm) bindings)
      fun updEl (e : Xml.element) =
        if #localName (#name e) = "fldSimple" then
          case Option.mapPartial extractMergeFieldName (wAttr (e, "instr")) of
            SOME fnm =>
              (case lookup fnm of
                 SOME valStr =>
                   (count := !count + 1;
                    {name = #name e, namespaces = #namespaces e, attributes = #attributes e,
                     children = [Xml.Element (serializeRun (#conf ed) (simpleRun valStr))]})
               | NONE => e)
          | NONE => e
        else e
      val () = #mainDoc ed := mapXmlTree updEl (!(#mainDoc ed))
    in !count end

  fun setSdtTextByTag (ed : editor) {tag, text} : int =
    let
      val count = ref 0
      fun updEl (e : Xml.element) =
        if #localName (#name e) = "sdt" then
          let val (tOpt, _, _) = parseSdtMeta e
          in
            if tOpt = SOME tag then
              (count := !count + 1;
               let
                 val chs = List.map (fn n =>
                   case n of
                     Xml.Element sc =>
                       if #localName (#name sc) = "sdtContent" then
                         let
                           val hasPara = List.exists (fn Xml.Element c => #localName (#name c) = "p" | _ => false) (#children sc)
                           val newNode =
                             if hasPara then Xml.Element (serializeParagraph (#conf ed) (simpleParagraph text))
                             else Xml.Element (serializeRun (#conf ed) (simpleRun text))
                         in Xml.Element {name = #name sc, namespaces = #namespaces sc, attributes = #attributes sc, children = [newNode]} end
                       else n
                   | _ => n) (#children e)
               in {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = chs} end)
            else e
          end
        else e
      val () = #mainDoc ed := mapXmlTree updEl (!(#mainDoc ed))
    in !count end

  fun addImage (ed : editor) {bytes, name, descr, cx, cy} : OoxmlDrawing.word_drawing =
    let
      val probed = OoxmlDrawing.probeImageEmu bytes
      val (ct, ext, defCx, defCy) =
        case probed of
          SOME info => (#contentType info, #extension info, #cx info, #cy info)
        | NONE => ("image/png", "png", OoxmlUnit.inchToEmu 2.0, OoxmlUnit.inchToEmu 1.5)
      val idx = !(#nextMedia ed)
      val () = #nextMedia ed := idx + 1
      val target = "media/image" ^ Int.toString idx ^ "." ^ ext
      val pn = OpcUri.parse ("/word/" ^ target)
      val () = Opc.setDefaultContentType (#opcEd ed) {extension = ext, contentType = ct}
      val () = Opc.setPartBytes (#opcEd ed) {name = pn, contentType = ct, data = bytes}
      val rId = Opc.addPartRel (#opcEd ed) (#mainPart ed, {
        relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelImage), target = target, targetMode = Opc.Internal
      })
      val docPrId = allocId ed
      val effCx = Option.getOpt (cx, defCx)
      val effCy = Option.getOpt (cy, defCy)
    in
      OoxmlDrawing.WpInline {
        cx = effCx, cy = effCy, id = docPrId, name = name, descr = descr,
        content = OoxmlDrawing.Picture {
          id = docPrId, name = name, descr = descr,
          blip = OoxmlDrawing.BlipFill {embedRelId = SOME rId, linkRelId = NONE, svgRelId = NONE, stretch = true},
          spPr = {xfrm = NONE, geometry = NONE, fill = NONE, line = NONE, has3d = false, raw = NONE},
          raw = NONE
        },
        raw = NONE
      }
    end

  fun addComment (ed : editor) {author, initials, date, text} : int =
    let
      val w = XmlBuild.ns {prefix = SOME "w", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsWml)}
      val id = allocId ed
      val cdoc =
        case !(#commentsDoc ed) of
          SOME d => d
        | NONE =>
            let
              val existing =
                case #basePkg ed of
                  SOME pkg =>
                    (case findRelPart (pkg, SOME (#mainPart ed), OoxmlNs.RelComments) of
                       SOME pn => if Opc.hasPart (pkg, pn) then SOME (Opc.readPartXml (pkg, pn)) else NONE
                     | NONE => NONE)
                | NONE => NONE
            in
              case existing of
                SOME d => d
              | NONE =>
                  (ignore (Opc.addPartRel (#opcEd ed) (#mainPart ed, {
                     relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelComments),
                     target = "comments.xml", targetMode = Opc.Internal
                   }));
                   mkXmlDoc (#el w "comments" [#decl w] []))
            end
      val attrs =
        [#attr w ("id", Int.toString id), #attr w ("author", author)]
        @ (case initials of SOME s => [#attr w ("initials", s)] | NONE => [])
        @ (case date of SOME inst => [#attr w ("date", CalendarFormat.toRfc3339Utc inst)] | NONE => [])
      val cEl = #node w "comment" attrs [Xml.Element (serializeParagraph (#conf ed) (simpleParagraph text))]
      val root = #root cdoc
      val newRoot = {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = #children root @ [cEl]}
    in
      #commentsDoc ed := SOME (mkXmlDoc newRoot);
      id
    end

  fun addFootnote (ed : editor) (text : string) : int =
    let
      val w = XmlBuild.ns {prefix = SOME "w", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsWml)}
      val id = allocId ed
      val fdoc =
        case !(#footnotesDoc ed) of
          SOME d => d
        | NONE =>
            let
              val existing =
                case #basePkg ed of
                  SOME pkg =>
                    (case findRelPart (pkg, SOME (#mainPart ed), OoxmlNs.RelFootnotes) of
                       SOME pn => if Opc.hasPart (pkg, pn) then SOME (Opc.readPartXml (pkg, pn)) else NONE
                     | NONE => NONE)
                | NONE => NONE
            in
              case existing of
                SOME d => d
              | NONE =>
                  (ignore (Opc.addPartRel (#opcEd ed) (#mainPart ed, {
                     relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelFootnotes),
                     target = "footnotes.xml", targetMode = Opc.Internal
                   }));
                   mkXmlDoc (#el w "footnotes" [#decl w] []))
            end
      val fEl = #node w "footnote" [#attr w ("id", Int.toString id)] [Xml.Element (serializeParagraph (#conf ed) (simpleParagraph text))]
      val root = #root fdoc
      val newRoot = {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = #children root @ [fEl]}
    in
      #footnotesDoc ed := SOME (mkXmlDoc newRoot);
      id
    end

  fun setHeaderOrFooter (ed : editor, isHeader : bool, kind : string, blocks : block list) =
    let
      val w = XmlBuild.ns {prefix = SOME "w", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsWml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsRel)}
      val idx = if isHeader then let val i = !(#nextHeader ed) in #nextHeader ed := i + 1; i end
                else let val i = !(#nextFooter ed) in #nextFooter ed := i + 1; i end
      val (tag, refTag, target, ct, relKind) =
        if isHeader then ("hdr", "headerReference", "header" ^ Int.toString idx ^ ".xml", ctHeader, OoxmlNs.RelHeader)
        else ("ftr", "footerReference", "footer" ^ Int.toString idx ^ ".xml", ctFooter, OoxmlNs.RelFooter)
      val partXml = mkXmlDoc (#el w tag [#decl w, #decl r] (List.map (serializeBlock (#conf ed)) blocks))
      val () = Opc.setPartXml (#opcEd ed) {name = OpcUri.parse ("/word/" ^ target), contentType = ct, doc = partXml}
      val rId = Opc.addPartRel (#opcEd ed) (#mainPart ed, {relType = OoxmlNs.relUri (#conf ed, relKind), target = target, targetMode = Opc.Internal})
      val refNode = #node w refTag [#attr w ("type", kind), #attr r ("id", rId)] []
    in
      updateBodyChildren (ed, fn chs =>
        let val (init, tail) = splitTrailingSectPr chs
        in
          case tail of
            [Xml.Element sp] =>
              let
                val filtered = List.filter (fn Xml.Element e => not (#localName (#name e) = refTag andalso wAttr (e, "type") = SOME kind) | _ => true) (#children sp)
              in init @ [Xml.Element {name = #name sp, namespaces = #namespaces sp, attributes = #attributes sp, children = refNode :: filtered}] end
          | _ => init @ [Xml.Element (#el w "sectPr" [] [refNode])]
        end)
    end

  fun setHeader ed {kind, blocks} = setHeaderOrFooter (ed, true, kind, blocks)
  fun setFooter ed {kind, blocks} = setHeaderOrFooter (ed, false, kind, blocks)

  fun acceptAllRevisions (ed : editor) : int =
    let
      val count = ref 0
      fun transformNodes (ns : Xml.node list) : Xml.node list =
        List.concat (List.map (fn n =>
          case n of
            Xml.Element e =>
              (case #localName (#name e) of
                 "ins" => (count := !count + 1; transformNodes (#children e))
               | "del" => (count := !count + 1; [])
               | _ => [Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = transformNodes (#children e)}])
          | other => [other]) ns)
      val doc = !(#mainDoc ed)
      val root = #root doc
      val () = #mainDoc ed := {
        version = #version doc, encoding = #encoding doc, standalone = #standalone doc,
        baseUri = #baseUri doc, prolog = #prolog doc, doctype = #doctype doc,
        root = {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = transformNodes (#children root)},
        epilog = #epilog doc
      }
    in !count end

  fun rejectAllRevisions (ed : editor) : int =
    let
      val count = ref 0
      fun restoreDelText (n : Xml.node) : Xml.node =
        case n of
          Xml.Element e =>
            let
              val nm =
                if #localName (#name e) = "delText" then
                  {uri = #uri (#name e), prefix = #prefix (#name e), localName = "t"}
                else #name e
            in Xml.Element {name = nm, namespaces = #namespaces e, attributes = #attributes e, children = List.map restoreDelText (#children e)} end
        | other => other
      fun transformNodes (ns : Xml.node list) : Xml.node list =
        List.concat (List.map (fn n =>
          case n of
            Xml.Element e =>
              (case #localName (#name e) of
                 "ins" => (count := !count + 1; [])
               | "del" => (count := !count + 1; List.map restoreDelText (transformNodes (#children e)))
               | _ => [Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = transformNodes (#children e)}])
          | other => [other]) ns)
      val doc = !(#mainDoc ed)
      val root = #root doc
      val () = #mainDoc ed := {
        version = #version doc, encoding = #encoding doc, standalone = #standalone doc,
        baseUri = #baseUri doc, prolog = #prolog doc, doctype = #doctype doc,
        root = {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = transformNodes (#children root)},
        epilog = #epilog doc
      }
    in !count end

  fun flushEditor (ed : editor) =
    (Opc.setPartXml (#opcEd ed) {name = #mainPart ed, contentType = #mainCt ed, doc = !(#mainDoc ed)};
     (case !(#commentsDoc ed) of
        SOME cd => Opc.setPartXml (#opcEd ed) {name = OpcUri.parse "/word/comments.xml", contentType = ctComments, doc = cd}
      | NONE => ());
     (case !(#footnotesDoc ed) of
        SOME fd => Opc.setPartXml (#opcEd ed) {name = OpcUri.parse "/word/footnotes.xml", contentType = ctFootnotes, doc = fd}
      | NONE => ()))

  fun commitToBytes wopts ed = (flushEditor ed; Opc.commitToBytes wopts (#opcEd ed))
  fun commitToFile wopts ed outPath = (flushEditor ed; Opc.commitToFile wopts (#opcEd ed) outPath)
  fun commitAtomic wopts ed targetPath = (flushEditor ed; Opc.commitAtomic wopts (#opcEd ed) targetPath)
end
