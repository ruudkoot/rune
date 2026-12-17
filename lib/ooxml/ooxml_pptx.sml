(* ISO/IEC 29500-1 section 19 & Part 4 PresentationML (.pptx/.pptm/.potx/.ppsx)
   reader with 3-tier Master -> Layout -> Slide inheritance, creator, and
   lossless surgical updater (docs/plans/lib/ooxml.md, M9).

   Implements: OOXML_PPTX *)
structure OoxmlPptx :> OOXML_PPTX =
struct
  type placeholder_ref = {phType : string option, idx : int option}
  type slide_shape = {placeholder : placeholder_ref option, node : OoxmlDrawing.shape_node}
  type slide_transition = {kind : string, speed : string option, advanceOnClick : bool, advanceAfterMs : int option, raw : Xml.element}
  type slide_comment = {authorId : int, authorName : string option, text : string, date : DateTime.instant option}
  type slide_layout = {partName : OpcUri.part_name, name : string, layoutType : string option, shapes : slide_shape list}
  type slide_master = {partName : OpcUri.part_name, theme : OoxmlColor.theme option, colorMap : OoxmlColor.color_map, layouts : slide_layout list, shapes : slide_shape list}
  type slide = {
    index : int, slideId : int, partName : OpcUri.part_name, layoutPart : OpcUri.part_name option,
    hidden : bool, shapes : slide_shape list, notesText : string option,
    comments : slide_comment list, transition : slide_transition option, hasAnimations : bool
  }

  val size16x9 = {width = IntInf.fromInt 12192000, height = IntInf.fromInt 6858000}
  val size4x3  = {width = IntInf.fromInt 9144000,  height = IntInf.fromInt 6858000}

  type presentation = {
    pkg : Opc.package,
    ownsPkg : bool,
    conf : OoxmlNs.conformance,
    presPart : OpcUri.part_name,
    cx : OoxmlUnit.emu,
    cy : OoxmlUnit.emu,
    masterList : slide_master list,
    slideList : slide list
  }

  fun findLoc (el, loc) = List.find (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun findLocs (el, loc) = List.filter (fn c => #localName (#name c) = loc) (Xml.childElements el)
  fun anyAttr (el : Xml.element, loc : string) : string option =
    case List.find (fn a => #localName (#name a) = loc) (#attributes el) of
      SOME a => SOME (#value a) | NONE => NONE
  fun relIdAttr (el : Xml.element) : string option =
    case List.find (fn a => #localName (#name a) = "id" andalso OoxmlNs.isFamily OoxmlNs.NsRel (#name a)) (#attributes el) of
      SOME a => SOME (#value a) | NONE => NONE
  fun parseIntA s = Int.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim s))
  fun parseInfA s = IntInf.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim s))
  fun fmtInf n = if IntInf.< (n, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ n) else IntInf.toString n

  fun findRelPart (pkg : Opc.package, src : OpcUri.part_name option, kind : OoxmlNs.rel_kind) : OpcUri.part_name option =
    let
      val rels = case src of NONE => Opc.packageRelationships pkg | SOME p => Opc.partRelationships (pkg, p)
      val hit = List.find (fn r => case OoxmlNs.classifyRel (#relType r) of SOME (k, _) => k = kind | NONE => false) rels
    in Option.mapPartial (fn r => Opc.resolveRelTarget (pkg, src, r)) hit end

  fun parsePlaceholder (shapeEl : Xml.element) : placeholder_ref option =
    let
      val nvOpt =
        case findLoc (shapeEl, "nvSpPr") of SOME e => SOME e
        | NONE => (case findLoc (shapeEl, "nvPicPr") of SOME e => SOME e | NONE => findLoc (shapeEl, "nvGraphicFramePr"))
      val phOpt = Option.mapPartial (fn nv => Option.mapPartial (fn nvp => findLoc (nvp, "ph")) (findLoc (nv, "nvPr"))) nvOpt
    in
      Option.map (fn ph => {
        phType = anyAttr (ph, "type"),
        idx = Option.mapPartial parseIntA (anyAttr (ph, "idx"))
      }) phOpt
    end

  fun parseSpTree (root : Xml.element) : slide_shape list =
    case Option.mapPartial (fn cs => findLoc (cs, "spTree")) (findLoc (root, "cSld")) of
      NONE => []
    | SOME tree =>
        List.mapPartial (fn ch =>
          case OoxmlDrawing.parseShapeNode ch of
            NONE => NONE
          | SOME sn => SOME {placeholder = parsePlaceholder ch, node = sn}) (Xml.childElements tree)

  fun parseColorMap (root : Xml.element) : OoxmlColor.color_map =
    case findLoc (root, "clrMap") of
      NONE => []
    | SOME cm =>
        let
          fun slotOf s =
            case s of
              "dk1" => SOME OoxmlColor.Dk1 | "lt1" => SOME OoxmlColor.Lt1 | "dk2" => SOME OoxmlColor.Dk2
            | "lt2" => SOME OoxmlColor.Lt2 | "accent1" => SOME OoxmlColor.Accent1 | "accent2" => SOME OoxmlColor.Accent2
            | "accent3" => SOME OoxmlColor.Accent3 | "accent4" => SOME OoxmlColor.Accent4 | "accent5" => SOME OoxmlColor.Accent5
            | "accent6" => SOME OoxmlColor.Accent6 | "hlink" => SOME OoxmlColor.Hlink | "folHlink" => SOME OoxmlColor.FolHlink
            | "bg1" => SOME OoxmlColor.Bg1 | "tx1" => SOME OoxmlColor.Tx1 | "bg2" => SOME OoxmlColor.Bg2 | "tx2" => SOME OoxmlColor.Tx2
            | _ => NONE
        in
          List.mapPartial (fn a =>
            case (slotOf (#localName (#name a)), slotOf (#value a)) of
              (SOME k, SOME v) => SOME (k, v)
            | _ => NONE) (#attributes cm)
        end

  fun parseTransition (root : Xml.element) : slide_transition option =
    case findLoc (root, "transition") of
      NONE => NONE
    | SOME tr =>
        let
          val kind =
            case Xml.childElements tr of
              ch :: _ => #localName (#name ch)
            | [] => "none"
        in
          SOME {
            kind = kind,
            speed = anyAttr (tr, "spd"),
            advanceOnClick = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (anyAttr (tr, "advClick")), true),
            advanceAfterMs = Option.mapPartial parseIntA (anyAttr (tr, "advTm")),
            raw = tr
          }
        end

  fun shapeText (sn : OoxmlDrawing.shape_node) : string list =
    case sn of
      OoxmlDrawing.Shape {txBody = SOME tb, ...} =>
        let val t = OoxmlDrawing.extractText tb in if size t > 0 then [t] else [] end
    | OoxmlDrawing.Group {children, ...} => List.concat (List.map shapeText children)
    | OoxmlDrawing.TableGraphic {rows, ...} =>
        List.map (fn row => String.concatWith "\t" (List.map OoxmlDrawing.extractText row)) rows
    | _ => []

  fun fromPackageOwned (pkg : Opc.package, owns : bool) : presentation =
    let
      val conf = OoxmlNs.detectConformance pkg
      val presPart = Option.getOpt (findRelPart (pkg, NONE, OoxmlNs.RelOfficeDocument), OpcUri.parse "/ppt/presentation.xml")
      val presDoc = Opc.readPartXml (pkg, presPart)
      val root = #root presDoc
      val (cx, cy) =
        case findLoc (root, "sldSz") of
          NONE => (#width size16x9, #height size16x9)
        | SOME sz => (Option.getOpt (Option.mapPartial parseInfA (anyAttr (sz, "cx")), #width size16x9),
                      Option.getOpt (Option.mapPartial parseInfA (anyAttr (sz, "cy")), #height size16x9))
      val presRels = Opc.partRelationships (pkg, presPart)

      (* Parse comment authors if present *)
      val authorMap : string IntMap.map =
        case findRelPart (pkg, SOME presPart, OoxmlNs.RelCommentAuthors) of
          NONE => IntMap.empty
        | SOME apn =>
            if not (Opc.hasPart (pkg, apn)) then IntMap.empty
            else
              let val adoc = Opc.readPartXml (pkg, apn)
              in
                List.foldl (fn (au, m) =>
                  case (Option.mapPartial parseIntA (anyAttr (au, "id")), anyAttr (au, "name")) of
                    (SOME id, SOME nm) => IntMap.insert (m, id, nm)
                  | _ => m) IntMap.empty (findLocs (#root adoc, "cmAuthor"))
              end

      (* Parse Slide Masters & their Slide Layouts *)
      fun parseLayout (lpn : OpcUri.part_name) : slide_layout option =
        if not (Opc.hasPart (pkg, lpn)) then NONE
        else
          let
            val ldoc = Opc.readPartXml (pkg, lpn)
            val lroot = #root ldoc
            val nm = Option.getOpt (Option.mapPartial (fn c => anyAttr (c, "name")) (findLoc (lroot, "cSld")), "")
          in
            SOME {partName = lpn, name = nm, layoutType = anyAttr (lroot, "type"), shapes = parseSpTree lroot}
          end

      val masterList =
        case findLoc (root, "sldMasterIdLst") of
          NONE => []
        | SOME ml =>
            List.mapPartial (fn mId =>
              case Option.mapPartial (fn rid => Opc.findRelById (presRels, rid)) (relIdAttr mId) of
                NONE => NONE
              | SOME rel =>
                  (case Opc.resolveRelTarget (pkg, SOME presPart, rel) of
                     NONE => NONE
                   | SOME mpn =>
                       if not (Opc.hasPart (pkg, mpn)) then NONE
                       else
                         let
                           val mdoc = Opc.readPartXml (pkg, mpn)
                           val mroot = #root mdoc
                           val mRels = Opc.partRelationships (pkg, mpn)
                           val th =
                             case findRelPart (pkg, SOME mpn, OoxmlNs.RelTheme) of
                               SOME tpn => if Opc.hasPart (pkg, tpn) then SOME (OoxmlColor.parseTheme (Opc.readPartXml (pkg, tpn))) else NONE
                             | NONE => NONE
                           val layouts =
                             List.mapPartial (fn r =>
                               case OoxmlNs.classifyRel (#relType r) of
                                 SOME (OoxmlNs.RelSlideLayout, _) =>
                                   Option.mapPartial parseLayout (Opc.resolveRelTarget (pkg, SOME mpn, r))
                               | _ => NONE) mRels
                         in
                           SOME {partName = mpn, theme = th, colorMap = parseColorMap mroot,
                                 layouts = layouts, shapes = parseSpTree mroot}
                         end)) (findLocs (ml, "sldMasterId"))

      (* Parse Slides in sldIdLst presentation order *)
      val sldIds =
        case findLoc (root, "sldIdLst") of
          NONE => []
        | SOME sl => findLocs (sl, "sldId")
      val idxRef = ref 0
      val slideList =
        List.mapPartial (fn sIdEl =>
          case Option.mapPartial (fn rid => Opc.findRelById (presRels, rid)) (relIdAttr sIdEl) of
            NONE => NONE
          | SOME rel =>
              (case Opc.resolveRelTarget (pkg, SOME presPart, rel) of
                 NONE => NONE
               | SOME spn =>
                   if not (Opc.hasPart (pkg, spn)) then NONE
                   else
                     let
                       val idx = !idxRef
                       val () = idxRef := idx + 1
                       val sid = Option.getOpt (Option.mapPartial parseIntA (Xml.attrVal (sIdEl, "id")), 256 + idx)
                       val sdoc = Opc.readPartXml (pkg, spn)
                       val sroot = #root sdoc
                       val hidden = Option.getOpt (Option.mapPartial OoxmlUnit.parseOnOff (anyAttr (sroot, "show")), true) = false
                       val layoutPn = findRelPart (pkg, SOME spn, OoxmlNs.RelSlideLayout)
                       val notesTxt =
                         case findRelPart (pkg, SOME spn, OoxmlNs.RelNotesSlide) of
                           NONE => NONE
                         | SOME npn =>
                             if not (Opc.hasPart (pkg, npn)) then NONE
                             else
                               let
                                 val nshapes = parseSpTree (#root (Opc.readPartXml (pkg, npn)))
                                 val txts = List.concat (List.map (fn s => shapeText (#node s)) nshapes)
                                 val joined = String.concatWith "\n" txts
                               in if size joined > 0 then SOME joined else NONE end
                       val cmts =
                         case findRelPart (pkg, SOME spn, OoxmlNs.RelComments) of
                           NONE => []
                         | SOME cpn =>
                             if not (Opc.hasPart (pkg, cpn)) then []
                             else
                               List.map (fn cm =>
                                 let
                                   val aid = Option.getOpt (Option.mapPartial parseIntA (anyAttr (cm, "authorId")), 0)
                                   val dt = Option.mapPartial (fn s =>
                                     SOME (CalendarFormat.fromRfc3339 {leapMode = DateTime.RejectLeapSecond, leapTable = DateTime.defaultIersLeapTable} s)
                                     handle _ => NONE) (anyAttr (cm, "dt"))
                                 in
                                   {authorId = aid, authorName = IntMap.find (authorMap, aid),
                                    text = case findLoc (cm, "text") of SOME t => Xml.textContent t | NONE => "",
                                    date = dt}
                                 end) (findLocs (#root (Opc.readPartXml (pkg, cpn)), "cm"))
                     in
                       SOME {
                         index = idx, slideId = sid, partName = spn, layoutPart = layoutPn,
                         hidden = hidden, shapes = parseSpTree sroot, notesText = notesTxt,
                         comments = cmts, transition = parseTransition sroot,
                         hasAnimations = isSome (findLoc (sroot, "timing"))
                       }
                     end)) sldIds
    in
      {pkg = pkg, ownsPkg = owns, conf = conf, presPart = presPart, cx = cx, cy = cy,
       masterList = masterList, slideList = slideList}
    end

  fun fromPackage pkg = fromPackageOwned (pkg, false)
  fun openBytes data = fromPackageOwned (Opc.openBytes data, true)
  fun openFile path = fromPackageOwned (Opc.openFile path, true)
  fun close (p : presentation) = if #ownsPkg p then Opc.close (#pkg p) else ()
  fun packageOf p = #pkg p
  fun conformanceOf p = #conf p
  fun slideSize p = {cx = #cx p, cy = #cy p}
  fun hasMacros p = isSome (findRelPart (#pkg p, SOME (#presPart p), OoxmlNs.RelVbaProject))
  fun masters p = #masterList p
  fun slides p = #slideList p

  (* ---- 3-tier Placeholder Inheritance: Slide -> SlideLayout -> SlideMaster ---- *)

  fun xfrmOfNode (sn : OoxmlDrawing.shape_node) : OoxmlDrawing.xfrm option =
    case sn of
      OoxmlDrawing.Shape {spPr, ...} => #xfrm spPr
    | OoxmlDrawing.Picture {spPr, ...} => #xfrm spPr
    | OoxmlDrawing.Connector {spPr, ...} => #xfrm spPr
    | OoxmlDrawing.Group {xfrm, ...} => xfrm
    | OoxmlDrawing.TableGraphic {xfrm, ...} => xfrm
    | OoxmlDrawing.ChartGraphic {xfrm, ...} => xfrm
    | OoxmlDrawing.SmartArtGraphic {xfrm, ...} => xfrm
    | OoxmlDrawing.OtherGraphic {xfrm, ...} => xfrm

  fun matchPlaceholder (target : placeholder_ref, cand : placeholder_ref) : bool =
    case (#idx target, #idx cand) of
      (SOME i1, SOME i2) => i1 = i2
    | _ =>
        (case (#phType target, #phType cand) of
           (SOME "ctrTitle", SOME "title") => true
         | (SOME "subTitle", SOME "body") => true
         | (SOME t1, SOME t2) => t1 = t2
         | _ => false)

  fun findInheritedXfrm (ph : placeholder_ref, shapes : slide_shape list) : OoxmlDrawing.xfrm option =
    case List.find (fn s => case #placeholder s of SOME c => matchPlaceholder (ph, c) | NONE => false) shapes of
      SOME s => xfrmOfNode (#node s)
    | NONE => NONE

  fun resolveShapeXfrm (pres : presentation, sld : slide, sh : slide_shape) : OoxmlDrawing.xfrm option =
    case xfrmOfNode (#node sh) of
      SOME xf => SOME xf
    | NONE =>
        (case (#placeholder sh, #layoutPart sld) of
           (SOME ph, SOME lpn) =>
             let
               fun searchMasters [] = NONE
                 | searchMasters (m :: ms) =
                     case List.find (fn l => OpcUri.equal (#partName l, lpn)) (#layouts m) of
                       SOME lay =>
                         (case findInheritedXfrm (ph, #shapes lay) of
                            SOME xf => SOME xf
                          | NONE => findInheritedXfrm (ph, #shapes m))
                     | NONE => searchMasters ms
             in searchMasters (#masterList pres) end
         | _ => NONE)

  fun extractText (pres : presentation) : string =
    String.concatWith "\n\n"
      (List.map (fn s => String.concatWith "\n" (List.concat (List.map (fn sh => shapeText (#node sh)) (#shapes s)))) (#slideList pres))

  fun toPretty (pres : presentation) : unit Pretty.doc =
    let
      val slds = #slideList pres
      val hdr = Pretty.text ("PPTX (" ^ (case #conf pres of OoxmlNs.Strict => "Strict" | OoxmlNs.Transitional => "Transitional")
                             ^ ", " ^ Int.toString (length slds) ^ " slides)")
      fun vcat [] = Pretty.empty
        | vcat [x] = x
        | vcat (x :: xs) = Pretty.concat [x, Pretty.hardline, vcat xs]
      val lines = List.map (fn s =>
        Pretty.text ("  Slide " ^ Int.toString (#index s + 1) ^ " (id=" ^ Int.toString (#slideId s) ^ "): "
                     ^ String.concatWith " | " (List.concat (List.map (fn sh => shapeText (#node sh)) (#shapes s))))) slds
    in vcat (hdr :: lines) end

  (* ---- From-Scratch Creation & Lossless Surgical Editor ---- *)

  val ctPres = "application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"
  val ctSlide = "application/vnd.openxmlformats-officedocument.presentationml.slide+xml"
  val ctLayout = "application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"
  val ctMaster = "application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"
  val ctNotes = "application/vnd.openxmlformats-officedocument.presentationml.notesSlide+xml"
  val ctTheme = "application/vnd.openxmlformats-officedocument.theme+xml"

  type slide_edit = {
    slideId : int,
    relId : string,
    partName : OpcUri.part_name,
    doc : Xml.document ref,
    dirty : bool ref
  }

  type editor = {
    opcEd : Opc.editor,
    ownsOpc : bool,
    basePkg : Opc.package option,
    conf : OoxmlNs.conformance,
    presPart : OpcUri.part_name,
    presCt : string,
    presDoc : Xml.document ref,
    presDirty : bool ref,
    slidesRef : slide_edit list ref,
    defaultLayoutPart : OpcUri.part_name,
    nextSlideId : int ref,
    nextSlideFile : int ref,
    nextMedia : int ref
  }

  fun mkXmlDoc root : Xml.document = {
    version = XmlName.V1_0, encoding = SOME "UTF-8", standalone = SOME true,
    baseUri = NONE, prolog = [], doctype = NONE, root = root, epilog = []
  }

  fun buildMinimalSlideDoc (conf : OoxmlNs.conformance, shapeNodes : Xml.node list) : Xml.document =
    let
      val p = XmlBuild.ns {prefix = SOME "p", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsPml)}
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsRel)}
    in
      mkXmlDoc (#el p "sld" [#decl p, #decl a, #decl r] [
        #node p "cSld" [] [
          #node p "spTree" [] (
            [#node p "nvGrpSpPr" [] [
               #node p "cNvPr" [XmlBuild.attr ("id", "1"), XmlBuild.attr ("name", "")] [],
               #node p "cNvGrpSpPr" [] [],
               #node p "nvPr" [] []
             ],
             #node p "grpSpPr" [] [
               #node a "xfrm" [] [
                 #node a "off" [XmlBuild.attr ("x", "0"), XmlBuild.attr ("y", "0")] [],
                 #node a "ext" [XmlBuild.attr ("cx", "0"), XmlBuild.attr ("cy", "0")] [],
                 #node a "chOff" [XmlBuild.attr ("x", "0"), XmlBuild.attr ("y", "0")] [],
                 #node a "chExt" [XmlBuild.attr ("cx", "0"), XmlBuild.attr ("cy", "0")] []
               ]
             ]]
            @ shapeNodes
          )
        ]
      ])
    end

  fun makePlaceholderShape (conf : OoxmlNs.conformance, id : int, name : string, phType : string, idxOpt : int option,
                            x : OoxmlUnit.emu, y : OoxmlUnit.emu, cx : OoxmlUnit.emu, cy : OoxmlUnit.emu,
                            paras : string list) : Xml.node =
    let
      val p = XmlBuild.ns {prefix = SOME "p", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsPml)}
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (conf, OoxmlNs.NsDml)}
      val phAttrs = XmlBuild.attr ("type", phType) :: (case idxOpt of SOME i => [XmlBuild.attr ("idx", Int.toString i)] | NONE => [])
      val pNodes =
        if null paras then [#node a "p" [] [#node a "endParaRPr" [XmlBuild.attr ("lang", "en-US")] []]]
        else List.map (fn txt => #node a "p" [] [#node a "r" [] [#node a "rPr" [XmlBuild.attr ("lang", "en-US")] [], #node a "t" [] [XmlBuild.txt txt]]]) paras
    in
      #node p "sp" [] [
        #node p "nvSpPr" [] [
          #node p "cNvPr" [XmlBuild.attr ("id", Int.toString id), XmlBuild.attr ("name", name)] [],
          #node p "cNvSpPr" [] [#node a "spLocks" [XmlBuild.attr ("noGrp", "1")] []],
          #node p "nvPr" [] [#node p "ph" phAttrs []]
        ],
        #node p "spPr" [] [
          #node a "xfrm" [] [
            #node a "off" [XmlBuild.attr ("x", fmtInf x), XmlBuild.attr ("y", fmtInf y)] [],
            #node a "ext" [XmlBuild.attr ("cx", fmtInf cx), XmlBuild.attr ("cy", fmtInf cy)] []
          ]
        ],
        #node p "txBody" [] (#node a "bodyPr" [] [] :: #node a "lstStyle" [] [] :: pNodes)
      ]
    end

  fun createEditor {conformance : OoxmlNs.conformance, width : OoxmlUnit.emu, height : OoxmlUnit.emu} : editor =
    let
      val p = XmlBuild.ns {prefix = SOME "p", uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsPml)}
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsDml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (conformance, OoxmlNs.NsRel)}
      val opcEd = Opc.emptyEditor ()
      val presPn = OpcUri.parse "/ppt/presentation.xml"
      val masterPn = OpcUri.parse "/ppt/slideMasters/slideMaster1.xml"
      val layoutPn = OpcUri.parse "/ppt/slideLayouts/slideLayout1.xml"
      val themePn = OpcUri.parse "/ppt/theme/theme1.xml"

      val () = Opc.setPartXml opcEd {name = themePn, contentType = ctTheme, doc = OoxmlColor.writeTheme conformance OoxmlColor.defaultOfficeTheme}
      val layoutDoc =
        mkXmlDoc (#el p "sldLayout" [#decl p, #decl a, #decl r, XmlBuild.attr ("type", "obj")] [
          #node p "cSld" [XmlBuild.attr ("name", "Title and Content")] [
            #node p "spTree" [] [
              #node p "nvGrpSpPr" [] [
                #node p "cNvPr" [XmlBuild.attr ("id", "1"), XmlBuild.attr ("name", "")] [],
                #node p "cNvGrpSpPr" [] [],
                #node p "nvPr" [] []
              ],
              #node p "grpSpPr" [] [],
              makePlaceholderShape (conformance, 2, "Title 1", "title", NONE,
                IntInf.fromInt 457200, IntInf.fromInt 274638, IntInf.fromInt 8229600, IntInf.fromInt 1143000, []),
              makePlaceholderShape (conformance, 3, "Content 2", "body", SOME 1,
                IntInf.fromInt 457200, IntInf.fromInt 1600200, IntInf.fromInt 8229600, IntInf.fromInt 4525963, [])
            ]
          ]
        ])
      val () = Opc.setPartXml opcEd {name = layoutPn, contentType = ctLayout, doc = layoutDoc}
      val () = ignore (Opc.addPartRel opcEd (layoutPn, {
        relType = OoxmlNs.relUri (conformance, OoxmlNs.RelSlideMaster), target = "../slideMasters/slideMaster1.xml", targetMode = Opc.Internal
      }))

      val masterLayoutRId = Opc.addPartRel opcEd (masterPn, {
        relType = OoxmlNs.relUri (conformance, OoxmlNs.RelSlideLayout), target = "../slideLayouts/slideLayout1.xml", targetMode = Opc.Internal
      })
      val () = ignore (Opc.addPartRel opcEd (masterPn, {
        relType = OoxmlNs.relUri (conformance, OoxmlNs.RelTheme), target = "../theme/theme1.xml", targetMode = Opc.Internal
      }))
      val masterDoc =
        mkXmlDoc (#el p "sldMaster" [#decl p, #decl a, #decl r] [
          #node p "cSld" [] [
            #node p "bg" [] [#node p "bgPr" [] [#node a "solidFill" [] [#node a "srgbClr" [XmlBuild.attr ("val", "FFFFFF")] []], #node a "effectLst" [] []]],
            #node p "spTree" [] [
              #node p "nvGrpSpPr" [] [
                #node p "cNvPr" [XmlBuild.attr ("id", "1"), XmlBuild.attr ("name", "")] [],
                #node p "cNvGrpSpPr" [] [],
                #node p "nvPr" [] []
              ],
              #node p "grpSpPr" [] []
            ]
          ],
          #node p "clrMap" [
            XmlBuild.attr ("bg1", "lt1"), XmlBuild.attr ("tx1", "dk1"),
            XmlBuild.attr ("bg2", "lt2"), XmlBuild.attr ("tx2", "dk2"),
            XmlBuild.attr ("accent1", "accent1"), XmlBuild.attr ("accent2", "accent2"),
            XmlBuild.attr ("accent3", "accent3"), XmlBuild.attr ("accent4", "accent4"),
            XmlBuild.attr ("accent5", "accent5"), XmlBuild.attr ("accent6", "accent6"),
            XmlBuild.attr ("hlink", "hlink"), XmlBuild.attr ("folHlink", "folHlink")
          ] [],
          #node p "sldLayoutIdLst" [] [
            #node p "sldLayoutId" [XmlBuild.attr ("id", "2147483649"), #attr r ("id", masterLayoutRId)] []
          ],
          #node p "txStyles" [] [
            #node p "titleStyle" [] [],
            #node p "bodyStyle" [] [],
            #node p "otherStyle" [] []
          ]
        ])
      val () = Opc.setPartXml opcEd {name = masterPn, contentType = ctMaster, doc = masterDoc}

      val () = ignore (Opc.addPackageRel opcEd {
        relType = OoxmlNs.relUri (conformance, OoxmlNs.RelOfficeDocument), target = "ppt/presentation.xml", targetMode = Opc.Internal
      })
      val masterRId = Opc.addPartRel opcEd (presPn, {
        relType = OoxmlNs.relUri (conformance, OoxmlNs.RelSlideMaster), target = "slideMasters/slideMaster1.xml", targetMode = Opc.Internal
      })
      val presDoc =
        mkXmlDoc (#el p "presentation" [#decl p, #decl a, #decl r] [
          #node p "sldMasterIdLst" [] [
            #node p "sldMasterId" [XmlBuild.attr ("id", "2147483648"), #attr r ("id", masterRId)] []
          ],
          #node p "sldIdLst" [] [],
          #node p "sldSz" [XmlBuild.attr ("cx", fmtInf width), XmlBuild.attr ("cy", fmtInf height)] [],
          #node p "notesSz" [XmlBuild.attr ("cx", "6858000"), XmlBuild.attr ("cy", "9144000")] []
        ])
    in
      {
        opcEd = opcEd, ownsOpc = true, basePkg = NONE, conf = conformance, presPart = presPn, presCt = ctPres,
        presDoc = ref presDoc, presDirty = ref true, slidesRef = ref [], defaultLayoutPart = layoutPn,
        nextSlideId = ref 256, nextSlideFile = ref 1, nextMedia = ref 1
      }
    end

  fun editFromPres (pres : presentation, owns : bool) : editor =
    let
      val pkg = #pkg pres
      val opcEd = Opc.editPackage pkg
      val presDoc = Opc.readPartXml (pkg, #presPart pres)
      val presCt = Option.getOpt (Opc.contentTypeOf (pkg, #presPart pres), ctPres)
      val presRels = Opc.partRelationships (pkg, #presPart pres)
      val sEdits =
        List.map (fn s =>
          let
            val relId =
              case List.find (fn r => Opc.resolveRelTarget (pkg, SOME (#presPart pres), r) = SOME (#partName s)) presRels of
                SOME r => #id r
              | NONE => "rId" ^ Int.toString (#slideId s)
          in
            {slideId = #slideId s, relId = relId, partName = #partName s,
             doc = ref (Opc.readPartXml (pkg, #partName s)), dirty = ref false}
          end) (#slideList pres)
      val maxSid = List.foldl (fn (s, m) => Int.max (#slideId s, m)) 255 (#slideList pres)
      val defLayout =
        case #masterList pres of
          m :: _ => (case #layouts m of l :: _ => #partName l | [] => OpcUri.parse "/ppt/slideLayouts/slideLayout1.xml")
        | [] => OpcUri.parse "/ppt/slideLayouts/slideLayout1.xml"
    in
      {
        opcEd = opcEd, ownsOpc = owns, basePkg = SOME pkg, conf = #conf pres, presPart = #presPart pres, presCt = presCt,
        presDoc = ref presDoc, presDirty = ref false, slidesRef = ref sEdits, defaultLayoutPart = defLayout,
        nextSlideId = ref (maxSid + 1), nextSlideFile = ref (length sEdits + 10), nextMedia = ref 100
      }
    end

  fun editPresentation pres = editFromPres (pres, false)
  fun editBytes data = editFromPres (openBytes data, true)
  fun editFile path = editFromPres (openFile path, true)
  fun closeEditor (ed : editor) =
    (Opc.closeEditor (#opcEd ed);
     if #ownsOpc ed then (case #basePkg ed of SOME p => Opc.close p | NONE => ()) else ())
  fun opcEditorOf ed = #opcEd ed

  fun syncSlideIdLst (ed : editor) =
    let
      val p = XmlBuild.ns {prefix = SOME "p", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsPml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsRel)}
      val sNodes = List.map (fn se => #node p "sldId" [XmlBuild.attr ("id", Int.toString (#slideId se)), #attr r ("id", #relId se)] []) (!(#slidesRef ed))
      val doc = !(#presDoc ed)
      val root = #root doc
      val hasLst = isSome (findLoc (root, "sldIdLst"))
      val chs =
        if hasLst then
          List.map (fn n =>
            case n of
              Xml.Element e => if #localName (#name e) = "sldIdLst" then Xml.Element {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = sNodes} else n
            | _ => n) (#children root)
        else
          #children root @ [#node p "sldIdLst" [] sNodes]
      val () = #presDoc ed := mkXmlDoc {name = #name root, namespaces = #namespaces root, attributes = #attributes root, children = chs}
      val () = #presDirty ed := true
    in () end

  fun addSlideWithDoc (ed : editor, sdoc : Xml.document, layoutPn : OpcUri.part_name) : int =
    let
      val sid = !(#nextSlideId ed)
      val () = #nextSlideId ed := sid + 1
      val fnum = !(#nextSlideFile ed)
      val () = #nextSlideFile ed := fnum + 1
      val target = "slides/slide" ^ Int.toString fnum ^ ".xml"
      val spn = OpcUri.parse ("/ppt/" ^ target)
      val rId = Opc.addPartRel (#opcEd ed) (#presPart ed, {
        relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelSlide), target = target, targetMode = Opc.Internal
      })
      val () = ignore (Opc.addPartRel (#opcEd ed) (spn, {
        relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelSlideLayout),
        target = OpcUri.relativeTarget {sourcePart = SOME spn, targetPart = layoutPn},
        targetMode = Opc.Internal
      }))
      val idx = length (!(#slidesRef ed))
      val se : slide_edit = {slideId = sid, relId = rId, partName = spn, doc = ref sdoc, dirty = ref true}
      val () = #slidesRef ed := !(#slidesRef ed) @ [se]
      val () = syncSlideIdLst ed
    in idx end

  fun addBlankSlide ed = addSlideWithDoc (ed, buildMinimalSlideDoc (#conf ed, []), #defaultLayoutPart ed)

  fun addTitleAndBodySlide ed {title, body} =
    let
      val c = #conf ed
      val sdoc = buildMinimalSlideDoc (c, [
        makePlaceholderShape (c, 2, "Title 1", "title", NONE,
          IntInf.fromInt 457200, IntInf.fromInt 274638, IntInf.fromInt 8229600, IntInf.fromInt 1143000, [title]),
        makePlaceholderShape (c, 3, "Content 2", "body", SOME 1,
          IntInf.fromInt 457200, IntInf.fromInt 1600200, IntInf.fromInt 8229600, IntInf.fromInt 4525963, body)
      ])
    in addSlideWithDoc (ed, sdoc, #defaultLayoutPart ed) end

  fun cloneSlide (ed : editor) (srcIdx : int) : int =
    let
      val src = List.nth (!(#slidesRef ed), srcIdx)
      val newIdx = addSlideWithDoc (ed, !(#doc src), #defaultLayoutPart ed)
      (* Copy non-layout relationships from source slide if backed by basePkg *)
      val () =
        case #basePkg ed of
          NONE => ()
        | SOME pkg =>
            let
              val dstSe = List.nth (!(#slidesRef ed), newIdx)
              val srcRels = Opc.partRelationships (pkg, #partName src)
            in
              List.app (fn r =>
                case OoxmlNs.classifyRel (#relType r) of
                  SOME (OoxmlNs.RelSlideLayout, _) => ()
                | SOME (OoxmlNs.RelNotesSlide, _) => ()
                | _ => Opc.setPartRel (#opcEd ed) (#partName dstSe, r)) srcRels
            end
    in newIdx end

  fun removeSlide (ed : editor) (idx : int) : bool =
    let val cur = !(#slidesRef ed)
    in
      if idx < 0 orelse idx >= length cur then false
      else
        let
          val target = List.nth (cur, idx)
          val () = #slidesRef ed := List.take (cur, idx) @ List.drop (cur, idx + 1)
          val () = ignore (Opc.removePart (#opcEd ed) (#partName target))
          val () = ignore (Opc.removePartRel (#opcEd ed) (#presPart ed, #relId target))
          val () = syncSlideIdLst ed
        in true end
    end

  fun reorderSlides (ed : editor) (perm : int list) =
    let
      val cur = Vector.fromList (!(#slidesRef ed))
      val reordered = List.map (fn i => Vector.sub (cur, i)) perm
    in #slidesRef ed := reordered; syncSlideIdLst ed end

  fun setSlideNotes (ed : editor) {slideIndex, notes} =
    let
      val se = List.nth (!(#slidesRef ed), slideIndex)
      val p = XmlBuild.ns {prefix = SOME "p", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsPml)}
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsDml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsRel)}
      val npn = OpcUri.parse ("/ppt/notesSlides/notesSlide" ^ Int.toString (#slideId se) ^ ".xml")
      val nDoc = mkXmlDoc (#el p "notes" [#decl p, #decl a, #decl r] [
        #node p "cSld" [] [
          #node p "spTree" [] [
            #node p "nvGrpSpPr" [] [
              #node p "cNvPr" [XmlBuild.attr ("id", "1"), XmlBuild.attr ("name", "")] [],
              #node p "cNvGrpSpPr" [] [], #node p "nvPr" [] []
            ],
            #node p "grpSpPr" [] [],
            makePlaceholderShape (#conf ed, 2, "Notes Placeholder 2", "body", SOME 1,
              IntInf.fromInt 685800, IntInf.fromInt 4343400, IntInf.fromInt 5486400, IntInf.fromInt 4114800, [notes])
          ]
        ]
      ])
      val () = Opc.setPartXml (#opcEd ed) {name = npn, contentType = ctNotes, doc = nDoc}
      val () = ignore (Opc.addPartRel (#opcEd ed) (#partName se, {
        relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelNotesSlide),
        target = OpcUri.relativeTarget {sourcePart = SOME (#partName se), targetPart = npn},
        targetMode = Opc.Internal
      }))
      val () = ignore (Opc.addPartRel (#opcEd ed) (npn, {
        relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelSlide),
        target = OpcUri.relativeTarget {sourcePart = SOME npn, targetPart = #partName se},
        targetMode = Opc.Internal
      }))
    in () end

  fun replaceSubstr (src : string, find : string, repl : string) : string * int =
    let val flen = String.size find val slen = String.size src
    in
      if flen = 0 then (src, 0)
      else
        let
          val acc = ref ([] : string list) val cnt = ref 0
          fun lp i =
            if i + flen > slen then (if i < slen then acc := String.extract (src, i, NONE) :: !acc else ())
            else if String.substring (src, i, flen) = find then (cnt := !cnt + 1; acc := repl :: !acc; lp (i + flen))
            else (acc := String.str (String.sub (src, i)) :: !acc; lp (i + 1))
          val () = lp 0
        in (String.concat (List.rev (!acc)), !cnt) end
    end

  fun replaceText (ed : editor) {find, replace} : int =
    let
      val total = ref 0
      fun walk e =
        if #localName (#name e) = "t" then
          let val (nt, c) = replaceSubstr (Xml.textContent e, find, replace)
          in if c = 0 then e else (total := !total + c; {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = [Xml.Text nt]}) end
        else {name = #name e, namespaces = #namespaces e, attributes = #attributes e,
              children = List.map (fn Xml.Element ch => Xml.Element (walk ch) | o' => o') (#children e)}
      val () =
        List.app (fn se =>
          let val prev = !total
              val doc = !(#doc se)
              val r' = walk (#root doc)
          in if !total > prev then (#doc se := mkXmlDoc r'; #dirty se := true) else () end) (!(#slidesRef ed))
    in !total end

  fun replaceSlidePlaceholder (ed : editor) {slideIndex, phType, text} : bool =
    let
      val se = List.nth (!(#slidesRef ed), slideIndex)
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsDml)}
      val hit = ref false
      fun updSp (sp : Xml.element) : Xml.element =
        case parsePlaceholder sp of
          SOME {phType = SOME pt, ...} =>
            if pt = phType then
              (hit := true;
               let
                 val chs = List.map (fn n =>
                   case n of
                     Xml.Element tb =>
                       if #localName (#name tb) = "txBody" then
                         let val keep = List.filter (fn Xml.Element c => #localName (#name c) = "bodyPr" orelse #localName (#name c) = "lstStyle" | _ => false) (#children tb)
                         in Xml.Element {name = #name tb, namespaces = #namespaces tb, attributes = #attributes tb,
                                         children = keep @ [#node a "p" [] [#node a "r" [] [#node a "t" [] [XmlBuild.txt text]]]]} end
                       else n
                   | _ => n) (#children sp)
               in {name = #name sp, namespaces = #namespaces sp, attributes = #attributes sp, children = chs} end)
            else sp
        | _ => sp
      fun walk e =
        let val e1 = if #localName (#name e) = "sp" then updSp e else e
        in {name = #name e1, namespaces = #namespaces e1, attributes = #attributes e1,
            children = List.map (fn Xml.Element ch => Xml.Element (walk ch) | o' => o') (#children e1)} end
      val doc = !(#doc se)
      val r' = walk (#root doc)
    in
      if !hit then (#doc se := mkXmlDoc r'; #dirty se := true; true) else false
    end

  fun addSlideImage (ed : editor) {slideIndex, bytes, name, xfrm} =
    let
      val se = List.nth (!(#slidesRef ed), slideIndex)
      val (ct, ext) =
        case OoxmlDrawing.probeImageEmu bytes of
          SOME info => (#contentType info, #extension info)
        | NONE => ("image/png", "png")
      val idx = !(#nextMedia ed)
      val () = #nextMedia ed := idx + 1
      val mediaPn = OpcUri.parse ("/ppt/media/image" ^ Int.toString idx ^ "." ^ ext)
      val () = Opc.setDefaultContentType (#opcEd ed) {extension = ext, contentType = ct}
      val () = Opc.setPartBytes (#opcEd ed) {name = mediaPn, contentType = ct, data = bytes}
      val rId = Opc.addPartRel (#opcEd ed) (#partName se, {
        relType = OoxmlNs.relUri (#conf ed, OoxmlNs.RelImage),
        target = OpcUri.relativeTarget {sourcePart = SOME (#partName se), targetPart = mediaPn},
        targetMode = Opc.Internal
      })
      val p = XmlBuild.ns {prefix = SOME "p", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsPml)}
      val a = XmlBuild.ns {prefix = SOME "a", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsDml)}
      val r = XmlBuild.ns {prefix = SOME "r", uri = OoxmlNs.nsUri (#conf ed, OoxmlNs.NsRel)}
      val picNode =
        #node p "pic" [] [
          #node p "nvPicPr" [] [
            #node p "cNvPr" [XmlBuild.attr ("id", Int.toString (1000 + idx)), XmlBuild.attr ("name", name)] [],
            #node p "cNvPicPr" [] [],
            #node p "nvPr" [] []
          ],
          #node p "blipFill" [] [
            #node a "blip" [#attr r ("embed", rId)] [],
            #node a "stretch" [] [#node a "fillRect" [] []]
          ],
          #node p "spPr" [] [
            #node a "xfrm" [] [
              #node a "off" [XmlBuild.attr ("x", fmtInf (#offX xfrm)), XmlBuild.attr ("y", fmtInf (#offY xfrm))] [],
              #node a "ext" [XmlBuild.attr ("cx", fmtInf (#extCx xfrm)), XmlBuild.attr ("cy", fmtInf (#extCy xfrm))] []
            ],
            #node a "prstGeom" [XmlBuild.attr ("prst", "rect")] [#node a "avLst" [] []]
          ]
        ]
      fun addPic e =
        if #localName (#name e) = "spTree" then
          {name = #name e, namespaces = #namespaces e, attributes = #attributes e, children = #children e @ [picNode]}
        else
          {name = #name e, namespaces = #namespaces e, attributes = #attributes e,
           children = List.map (fn Xml.Element ch => Xml.Element (addPic ch) | o' => o') (#children e)}
      val doc = !(#doc se)
      val () = #doc se := mkXmlDoc (addPic (#root doc))
      val () = #dirty se := true
    in () end

  fun flushEditor (ed : editor) =
    (if !(#presDirty ed) then
       Opc.setPartXml (#opcEd ed) {name = #presPart ed, contentType = #presCt ed, doc = !(#presDoc ed)}
     else ();
     List.app (fn se =>
       if !(#dirty se) then Opc.setPartXml (#opcEd ed) {name = #partName se, contentType = ctSlide, doc = !(#doc se)}
       else ()) (!(#slidesRef ed)))

  fun commitToBytes wopts ed = (flushEditor ed; Opc.commitToBytes wopts (#opcEd ed))
  fun commitToFile wopts ed outPath = (flushEditor ed; Opc.commitToFile wopts (#opcEd ed) outPath)
  fun commitAtomic wopts ed targetPath = (flushEditor ed; Opc.commitAtomic wopts (#opcEd ed) targetPath)
end
