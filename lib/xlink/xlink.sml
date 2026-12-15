(* W3C XML Linking Language (XLink) Version 1.1 implementation
   (docs/plans/lib/xml-part2.md, M3). *)

(* Implements: XLINK *)
structure XLink :> XLINK =
struct
  val xlinkNamespace = "http://www.w3.org/1999/xlink"

  datatype link_type =
      Simple
    | Extended
    | Locator
    | Arc
    | Resource
    | Title
    | NoLink

  datatype show = New | Replace | Embed | OtherShow | NoneShow
  datatype actuate = OnLoad | OnRequest | OtherActuate | NoneActuate

  type simple_link = {
    href : string option,
    role : string option,
    arcrole : string option,
    title : string option,
    show : show option,
    actuate : actuate option,
    baseUri : Uri.t option,
    element : XmlName.qname
  }

  type arc_traversal = {
    fromLabel : string option,
    toLabel : string option,
    arcrole : string option,
    title : string option,
    show : show option,
    actuate : actuate option
  }

  type extended_link = {
    role : string option,
    title : string option,
    locators : {label : string option, href : string, role : string option, title : string option} list,
    resources : {label : string option, role : string option, title : string option} list,
    arcs : arc_traversal list,
    baseUri : Uri.t option,
    element : XmlName.qname
  }

  datatype link =
      SimpleLink of simple_link
    | ExtendedLink of extended_link

  exception XLinkError of {code : string, message : string, span : XmlPos.span option}

  fun fail (code : string, message : string, span : XmlPos.span option) =
    raise XLinkError {code = code, message = message, span = span}

  (* ---- URI / xml:base resolution helpers ---- *)

  fun removeDotSegments (input : string) : string =
    let
      fun dropLast [] = []
        | dropLast (_ :: xs) = xs
      fun nextSeg s =
        let
          val n = size s
          val start = if n > 0 andalso String.sub (s, 0) = #"/" then 1 else 0
          fun find i =
            if i >= n then n
            else if String.sub (s, i) = #"/" then i
            else find (i + 1)
          val j = find start
        in
          (String.substring (s, 0, j), String.extract (s, j, NONE))
        end
      fun loop (buf, outRev) =
        if size buf = 0 then String.concat (List.rev outRev)
        else if String.isPrefix "../" buf then
          loop (String.extract (buf, 3, NONE), outRev)
        else if String.isPrefix "./" buf then
          loop (String.extract (buf, 2, NONE), outRev)
        else if String.isPrefix "/./" buf then
          loop ("/" ^ String.extract (buf, 3, NONE), outRev)
        else if buf = "/." then
          loop ("/", outRev)
        else if String.isPrefix "/../" buf then
          loop ("/" ^ String.extract (buf, 4, NONE), dropLast outRev)
        else if buf = "/.." then
          loop ("/", dropLast outRev)
        else if buf = "." orelse buf = ".." then
          loop ("", outRev)
        else
          let val (seg, rest) = nextSeg buf
          in loop (rest, seg :: outRev) end
    in
      loop (input, [])
    end

  fun mergeSchemelessPath (basePath : string, relPath : string) : string =
    let
      fun lastSlash i =
        if i < 0 then ~1
        else if String.sub (basePath, i) = #"/" then i
        else lastSlash (i - 1)
      val idx = lastSlash (size basePath - 1)
    in
      if idx < 0 then relPath
      else String.substring (basePath, 0, idx + 1) ^ relPath
    end

  fun resolveUri (base : Uri.t, refUri : Uri.t) : Uri.t =
    if Uri.hasScheme base then
      Uri.resolve {base = base, reference = refUri}
    else if Uri.hasScheme refUri then
      refUri
    else
      let
        val bc = Uri.components base
        val rc = Uri.components refUri
        val (tAuth, tPath, tQuery) =
          case #authority rc of
            SOME ra => (SOME ra, removeDotSegments (#path rc), #query rc)
          | NONE =>
              if #path rc = "" then
                (#authority bc, #path bc,
                 case #query rc of SOME rq => SOME rq | NONE => #query bc)
              else if String.sub (#path rc, 0) = #"/" then
                (#authority bc, removeDotSegments (#path rc), #query rc)
              else
                (#authority bc,
                 removeDotSegments (mergeSchemelessPath (#path bc, #path rc)),
                 #query rc)
        val raw =
          String.concat
            ((case tAuth of SOME a => ["//", a] | NONE => [])
             @ [tPath]
             @ (case tQuery of SOME q => ["?", q] | NONE => [])
             @ (case #fragment rc of SOME f => ["#", f] | NONE => []))
      in
        Uri.parse (Uri.Rfc3987, raw)
      end

  fun parseBaseOpt (sOpt : string option) : Uri.t option =
    case sOpt of
      NONE => NONE
    | SOME s => (SOME (Uri.parse (Uri.Rfc3987, s)) handle Uri.InvalidUri _ => NONE)

  fun findXmlBase (attrs : Xml.attribute list) : string option =
    case List.find
           (fn {name, ...} =>
             (#uri name = SOME XmlName.xmlNamespace andalso #localName name = "base")
             orelse (#prefix name = NONE andalso #localName name = "xml:base"))
           attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun stepBaseUri (parentBase : Uri.t option, attrs : Xml.attribute list) : Uri.t option =
    case findXmlBase attrs of
      NONE => parentBase
    | SOME raw =>
        (let val r = Uri.parse (Uri.Rfc3987, raw)
         in
           case parentBase of
             NONE => SOME r
           | SOME b => SOME (resolveUri (b, r))
         end
         handle Uri.InvalidUri _ => parentBase)

  (* ---- XLink attribute parsing ---- *)

  fun findXLinkAttr (attrs : Xml.attribute list, loc : string) : string option =
    case List.find
           (fn {name, ...} =>
             #uri name = SOME xlinkNamespace andalso #localName name = loc)
           attrs of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun allXLinkAttrs (attrs : Xml.attribute list) : (string * string) list =
    List.mapPartial
      (fn {name, value, ...} =>
        if #uri name = SOME xlinkNamespace then SOME (#localName name, value) else NONE)
      attrs

  fun parseLinkTypeStr (s : string) : link_type option =
    case s of
      "simple" => SOME Simple
    | "extended" => SOME Extended
    | "locator" => SOME Locator
    | "arc" => SOME Arc
    | "resource" => SOME Resource
    | "title" => SOME Title
    | "none" => SOME NoLink
    | _ => NONE

  fun parseShowStr (s : string) : show option =
    case s of
      "new" => SOME New
    | "replace" => SOME Replace
    | "embed" => SOME Embed
    | "other" => SOME OtherShow
    | "none" => SOME NoneShow
    | _ => NONE

  fun parseActuateStr (s : string) : actuate option =
    case s of
      "onLoad" => SOME OnLoad
    | "onRequest" => SOME OnRequest
    | "other" => SOME OtherActuate
    | "none" => SOME NoneActuate
    | _ => NONE

  fun checkShowOpt (sOpt : string option, span : XmlPos.span option) : show option =
    case sOpt of
      NONE => NONE
    | SOME s =>
        (case parseShowStr s of
           SOME v => SOME v
         | NONE => fail ("XLINK-INVALID-SHOW", "invalid xlink:show value \"" ^ s ^ "\"", span))

  fun checkActuateOpt (sOpt : string option, span : XmlPos.span option) : actuate option =
    case sOpt of
      NONE => NONE
    | SOME s =>
        (case parseActuateStr s of
           SOME v => SOME v
         | NONE => fail ("XLINK-INVALID-ACTUATE", "invalid xlink:actuate value \"" ^ s ^ "\"", span))

  fun checkNCNameOpt (attrName : string, sOpt : string option, span : XmlPos.span option) : string option =
    case sOpt of
      NONE => NONE
    | SOME s =>
        if XmlName.isNCName s then SOME s
        else fail ("XLINK-INVALID-NCNAME", "xlink:" ^ attrName ^ " must be an NCName, got \"" ^ s ^ "\"", span)

  (* ---- Shared event-driven extractor (guarantees Document/Stream parity) ---- *)

  type ext_builder = {
    slot : link option ref,
    element : XmlName.qname,
    role : string option,
    titleAttr : string option,
    childTitle : string option ref,
    locatorsRev : {label : string option, href : string, role : string option, title : string option} list ref,
    resourcesRev : {label : string option, role : string option, title : string option} list ref,
    arcsRev : arc_traversal list ref,
    baseUri : Uri.t option
  }

  datatype frame_kind =
      PlainFrame
    | ExtendedFrame of ext_builder
    | LocatorFrame of {
        parent : ext_builder,
        label : string option,
        href : string,
        role : string option,
        titleAttr : string option,
        childTitle : string option ref
      }
    | ResourceFrame of {
        parent : ext_builder,
        label : string option,
        role : string option,
        title : string option
      }
    | ArcFrame of {
        parent : ext_builder,
        fromLabel : string option,
        toLabel : string option,
        arcrole : string option,
        titleAttr : string option,
        childTitle : string option ref,
        show : show option,
        actuate : actuate option
      }
    | TitleFrame of {
        targetTitle : string option ref,
        bufRev : string list ref
      }

  type frame = {
    kind : frame_kind,
    baseUri : Uri.t option
  }

  type extractor = {
    slotsRev : link option ref list ref,
    stack : frame list ref,
    titleBufs : string list ref list ref,
    initBase : Uri.t option
  }

  fun newExtractor (initBase : Uri.t option) : extractor = {
    slotsRev = ref [],
    stack = ref [],
    titleBufs = ref [],
    initBase = initBase
  }

  fun resolveEffectiveType (attrs : Xml.attribute list, span : XmlPos.span option) : link_type option =
    case findXLinkAttr (attrs, "type") of
      SOME tStr =>
        (case parseLinkTypeStr tStr of
           SOME t => SOME t
         | NONE => fail ("XLINK-INVALID-TYPE", "invalid xlink:type value \"" ^ tStr ^ "\"", span))
    | NONE =>
        (case findXLinkAttr (attrs, "href") of
           SOME _ => SOME Simple
         | NONE => NONE)

  fun onStart (ex : extractor, name : XmlName.qname, attrs : Xml.attribute list, span : XmlPos.span option) : unit =
    let
      val parentBase =
        case !(#stack ex) of
          [] => #initBase ex
        | top :: _ => #baseUri top
      val curBase = stepBaseUri (parentBase, attrs)
      val parentKind =
        case !(#stack ex) of
          [] => NONE
        | top :: _ => SOME (#kind top)
      val effType = resolveEffectiveType (attrs, span)

      fun pushFrame kind =
        (#stack ex) := {kind = kind, baseUri = curBase} :: !(#stack ex)
    in
      case effType of
        NONE => pushFrame PlainFrame
      | SOME NoLink => pushFrame PlainFrame
      | SOME Simple =>
          let
            val href = findXLinkAttr (attrs, "href")
            val role = findXLinkAttr (attrs, "role")
            val arcrole = findXLinkAttr (attrs, "arcrole")
            val title = findXLinkAttr (attrs, "title")
            val showVal = checkShowOpt (findXLinkAttr (attrs, "show"), span)
            val actuateVal = checkActuateOpt (findXLinkAttr (attrs, "actuate"), span)
            val _ = checkNCNameOpt ("label", findXLinkAttr (attrs, "label"), span)
            val _ = checkNCNameOpt ("from", findXLinkAttr (attrs, "from"), span)
            val _ = checkNCNameOpt ("to", findXLinkAttr (attrs, "to"), span)
            val sl : simple_link = {
              href = href,
              role = role,
              arcrole = arcrole,
              title = title,
              show = showVal,
              actuate = actuateVal,
              baseUri = curBase,
              element = name
            }
            val slot = ref (SOME (SimpleLink sl))
          in
            (#slotsRev ex) := slot :: !(#slotsRev ex);
            pushFrame PlainFrame
          end
      | SOME Extended =>
          let
            val role = findXLinkAttr (attrs, "role")
            val titleAttr = findXLinkAttr (attrs, "title")
            val _ = checkShowOpt (findXLinkAttr (attrs, "show"), span)
            val _ = checkActuateOpt (findXLinkAttr (attrs, "actuate"), span)
            val _ = checkNCNameOpt ("label", findXLinkAttr (attrs, "label"), span)
            val _ = checkNCNameOpt ("from", findXLinkAttr (attrs, "from"), span)
            val _ = checkNCNameOpt ("to", findXLinkAttr (attrs, "to"), span)
            val slot = ref (NONE : link option)
            val eb : ext_builder = {
              slot = slot,
              element = name,
              role = role,
              titleAttr = titleAttr,
              childTitle = ref NONE,
              locatorsRev = ref [],
              resourcesRev = ref [],
              arcsRev = ref [],
              baseUri = curBase
            }
          in
            (#slotsRev ex) := slot :: !(#slotsRev ex);
            pushFrame (ExtendedFrame eb)
          end
      | SOME Locator =>
          let
            val label = checkNCNameOpt ("label", findXLinkAttr (attrs, "label"), span)
            val _ = checkNCNameOpt ("from", findXLinkAttr (attrs, "from"), span)
            val _ = checkNCNameOpt ("to", findXLinkAttr (attrs, "to"), span)
            val _ = checkShowOpt (findXLinkAttr (attrs, "show"), span)
            val _ = checkActuateOpt (findXLinkAttr (attrs, "actuate"), span)
            val role = findXLinkAttr (attrs, "role")
            val titleAttr = findXLinkAttr (attrs, "title")
            val href =
              case findXLinkAttr (attrs, "href") of
                SOME h => h
              | NONE => fail ("XLINK-MISSING-HREF", "xlink:type=\"locator\" requires xlink:href", span)
          in
            case parentKind of
              SOME (ExtendedFrame eb) =>
                pushFrame (LocatorFrame {
                  parent = eb,
                  label = label,
                  href = href,
                  role = role,
                  titleAttr = titleAttr,
                  childTitle = ref NONE
                })
            | _ => pushFrame PlainFrame
          end
      | SOME Resource =>
          let
            val label = checkNCNameOpt ("label", findXLinkAttr (attrs, "label"), span)
            val _ = checkNCNameOpt ("from", findXLinkAttr (attrs, "from"), span)
            val _ = checkNCNameOpt ("to", findXLinkAttr (attrs, "to"), span)
            val _ = checkShowOpt (findXLinkAttr (attrs, "show"), span)
            val _ = checkActuateOpt (findXLinkAttr (attrs, "actuate"), span)
            val role = findXLinkAttr (attrs, "role")
            val title = findXLinkAttr (attrs, "title")
          in
            case parentKind of
              SOME (ExtendedFrame eb) =>
                pushFrame (ResourceFrame {
                  parent = eb,
                  label = label,
                  role = role,
                  title = title
                })
            | _ => pushFrame PlainFrame
          end
      | SOME Arc =>
          let
            val fromLabel = checkNCNameOpt ("from", findXLinkAttr (attrs, "from"), span)
            val toLabel = checkNCNameOpt ("to", findXLinkAttr (attrs, "to"), span)
            val _ = checkNCNameOpt ("label", findXLinkAttr (attrs, "label"), span)
            val arcrole = findXLinkAttr (attrs, "arcrole")
            val titleAttr = findXLinkAttr (attrs, "title")
            val showVal = checkShowOpt (findXLinkAttr (attrs, "show"), span)
            val actuateVal = checkActuateOpt (findXLinkAttr (attrs, "actuate"), span)
          in
            case parentKind of
              SOME (ExtendedFrame eb) =>
                pushFrame (ArcFrame {
                  parent = eb,
                  fromLabel = fromLabel,
                  toLabel = toLabel,
                  arcrole = arcrole,
                  titleAttr = titleAttr,
                  childTitle = ref NONE,
                  show = showVal,
                  actuate = actuateVal
                })
            | _ => pushFrame PlainFrame
          end
      | SOME Title =>
          let
            val _ = checkShowOpt (findXLinkAttr (attrs, "show"), span)
            val _ = checkActuateOpt (findXLinkAttr (attrs, "actuate"), span)
            val _ = checkNCNameOpt ("label", findXLinkAttr (attrs, "label"), span)
            val _ = checkNCNameOpt ("from", findXLinkAttr (attrs, "from"), span)
            val _ = checkNCNameOpt ("to", findXLinkAttr (attrs, "to"), span)
            val targetOpt =
              case parentKind of
                SOME (ExtendedFrame eb) => SOME (#childTitle eb)
              | SOME (LocatorFrame lf) => SOME (#childTitle lf)
              | SOME (ArcFrame af) => SOME (#childTitle af)
              | _ => NONE
          in
            case targetOpt of
              SOME tref =>
                let val buf = ref ([] : string list)
                in
                  (#titleBufs ex) := buf :: !(#titleBufs ex);
                  pushFrame (TitleFrame {targetTitle = tref, bufRev = buf})
                end
            | NONE => pushFrame PlainFrame
          end
    end

  fun onText (ex : extractor, text : string) : unit =
    if size text = 0 then ()
    else
      List.app (fn buf => buf := text :: !buf) (!(#titleBufs ex))

  fun chooseTitle (attrOpt : string option, childOpt : string option) : string option =
    case attrOpt of
      SOME s => SOME s
    | NONE => childOpt

  fun onEnd (ex : extractor) : unit =
    case !(#stack ex) of
      [] => ()
    | f :: rest =>
        ( (#stack ex) := rest;
          case #kind f of
            PlainFrame => ()
          | ExtendedFrame eb =>
              let
                val ext : extended_link = {
                  role = #role eb,
                  title = chooseTitle (#titleAttr eb, !(#childTitle eb)),
                  locators = List.rev (!(#locatorsRev eb)),
                  resources = List.rev (!(#resourcesRev eb)),
                  arcs = List.rev (!(#arcsRev eb)),
                  baseUri = #baseUri eb,
                  element = #element eb
                }
              in
                (#slot eb) := SOME (ExtendedLink ext)
              end
          | LocatorFrame lf =>
              let
                val loc = {
                  label = #label lf,
                  href = #href lf,
                  role = #role lf,
                  title = chooseTitle (#titleAttr lf, !(#childTitle lf))
                }
              in
                (#locatorsRev (#parent lf)) := loc :: !(#locatorsRev (#parent lf))
              end
          | ResourceFrame rf =>
              let
                val res = {
                  label = #label rf,
                  role = #role rf,
                  title = #title rf
                }
              in
                (#resourcesRev (#parent rf)) := res :: !(#resourcesRev (#parent rf))
              end
          | ArcFrame af =>
              let
                val arc : arc_traversal = {
                  fromLabel = #fromLabel af,
                  toLabel = #toLabel af,
                  arcrole = #arcrole af,
                  title = chooseTitle (#titleAttr af, !(#childTitle af)),
                  show = #show af,
                  actuate = #actuate af
                }
              in
                (#arcsRev (#parent af)) := arc :: !(#arcsRev (#parent af))
              end
          | TitleFrame {targetTitle, bufRev} =>
              let
                val () =
                  case !(#titleBufs ex) of
                    _ :: bs => (#titleBufs ex) := bs
                  | [] => ()
                val txt = String.concat (List.rev (!bufRev))
              in
                case !targetTitle of
                  NONE => targetTitle := SOME txt
                | SOME _ => ()
              end )

  fun finishExtractor (ex : extractor) : link list =
    List.mapPartial (fn r => !r) (List.rev (!(#slotsRev ex)))

  fun extractDocument (doc : Xml.document) : link list =
    let
      val ex = newExtractor (parseBaseOpt (#baseUri doc))
      fun walkElem (el : Xml.element) =
        ( onStart (ex, #name el, #attributes el, NONE);
          List.app walkNode (#children el);
          onEnd ex )
      and walkNode n =
        case n of
          Xml.Element el => walkElem el
        | Xml.Text t => onText (ex, t)
        | _ => ()
      val () = walkElem (#root doc)
    in
      finishExtractor ex
    end

  fun extractStream (r : XmlStream.reader) : link list =
    let
      val ex = newExtractor NONE
      fun onEvent (ev, span) =
        case ev of
          XmlStream.StartElement {name, attributes, ...} =>
            onStart (ex, name, attributes, SOME span)
        | XmlStream.Characters {text, ...} =>
            onText (ex, text)
        | XmlStream.EndElement _ =>
            onEnd ex
        | _ => ()
      val () = XmlStream.app onEvent r
    in
      finishExtractor ex
    end

  (* ---- Document validation (collects all XLink 1.1 violations) ---- *)

  fun allowedAttrFor (ty : link_type, attrName : string) : bool =
    case (ty, attrName) of
      (_, "type") => true
    | (Simple, "href") => true
    | (Simple, "role") => true
    | (Simple, "arcrole") => true
    | (Simple, "title") => true
    | (Simple, "show") => true
    | (Simple, "actuate") => true
    | (Extended, "role") => true
    | (Extended, "title") => true
    | (Locator, "href") => true
    | (Locator, "role") => true
    | (Locator, "title") => true
    | (Locator, "label") => true
    | (Arc, "arcrole") => true
    | (Arc, "title") => true
    | (Arc, "show") => true
    | (Arc, "actuate") => true
    | (Arc, "from") => true
    | (Arc, "to") => true
    | (Resource, "role") => true
    | (Resource, "title") => true
    | (Resource, "label") => true
    | (NoLink, _) => true
    | _ => false

  fun isKnownXLinkAttr (name : string) : bool =
    name = "type" orelse name = "href" orelse name = "role"
    orelse name = "arcrole" orelse name = "title" orelse name = "show"
    orelse name = "actuate" orelse name = "label" orelse name = "from"
    orelse name = "to"

  fun linkTypeName (ty : link_type) : string =
    case ty of
      Simple => "simple"
    | Extended => "extended"
    | Locator => "locator"
    | Arc => "arc"
    | Resource => "resource"
    | Title => "title"
    | NoLink => "none"

  fun isAbsoluteIri (s : string) : bool =
    let val u = Uri.parse (Uri.Rfc3987, s)
    in Uri.hasScheme u end
    handle Uri.InvalidUri _ => false

  fun validateDocument (doc : Xml.document) : {code : string, message : string} list =
    let
      val errsRev = ref ([] : {code : string, message : string} list)
      fun emit (code, msg) = errsRev := {code = code, message = msg} :: !errsRev

      fun walk (parentType : link_type option, el : Xml.element) : unit =
        let
          val qn = XmlName.qualifiedName (#name el)
          val attrs = #attributes el
          val xattrs = allXLinkAttrs attrs
          val typeAttrOpt = findXLinkAttr (attrs, "type")
          val hrefAttrOpt = findXLinkAttr (attrs, "href")

          val effTypeOpt : link_type option =
            case typeAttrOpt of
              SOME ts =>
                (case parseLinkTypeStr ts of
                   SOME t => SOME t
                 | NONE =>
                     (emit ("XLINK-INVALID-TYPE",
                            "element <" ^ qn ^ "> has invalid xlink:type \"" ^ ts ^ "\"");
                      NONE))
            | NONE =>
                if isSome hrefAttrOpt then SOME Simple else NONE

          val () =
            case effTypeOpt of
              NONE => ()
            | SOME NoLink => ()
            | SOME ty =>
                let
                  (* Check unknown or disallowed xlink:* attributes *)
                  val () =
                    List.app
                      (fn (an, _) =>
                        if not (isKnownXLinkAttr an) then
                          emit ("XLINK-UNKNOWN-ATTR",
                                "element <" ^ qn ^ "> has unknown attribute xlink:" ^ an)
                        else if not (allowedAttrFor (ty, an)) then
                          emit ("XLINK-DISALLOWED-ATTR",
                                "attribute xlink:" ^ an ^ " is not allowed on xlink:type=\"" ^
                                linkTypeName ty ^ "\" element <" ^ qn ^ ">")
                        else ())
                      xattrs

                  (* Structural parent checks *)
                  val () =
                    case ty of
                      Locator =>
                        if parentType <> SOME Extended then
                          emit ("XLINK-MISPLACED-CHILD",
                                "locator element <" ^ qn ^ "> must be a direct child of an extended link")
                        else ()
                    | Resource =>
                        if parentType <> SOME Extended then
                          emit ("XLINK-MISPLACED-CHILD",
                                "resource element <" ^ qn ^ "> must be a direct child of an extended link")
                        else ()
                    | Arc =>
                        if parentType <> SOME Extended then
                          emit ("XLINK-MISPLACED-CHILD",
                                "arc element <" ^ qn ^ "> must be a direct child of an extended link")
                        else ()
                    | Title =>
                        (case parentType of
                           SOME Extended => ()
                         | SOME Locator => ()
                         | SOME Arc => ()
                         | _ =>
                             emit ("XLINK-MISPLACED-TITLE",
                                   "title element <" ^ qn ^ "> must be a direct child of an extended, locator, or arc element"))
                    | _ => ()

                  (* Required href on locator *)
                  val () =
                    if ty = Locator andalso not (isSome hrefAttrOpt) then
                      emit ("XLINK-MISSING-HREF",
                            "locator element <" ^ qn ^ "> is missing required xlink:href")
                    else ()

                  (* href IRI syntax *)
                  val () =
                    case hrefAttrOpt of
                      SOME h =>
                        if Uri.isValid (Uri.Rfc3987, h) then ()
                        else emit ("XLINK-INVALID-HREF",
                                   "element <" ^ qn ^ "> has invalid xlink:href IRI \"" ^ h ^ "\"")
                    | NONE => ()

                  (* role / arcrole must be absolute IRIs per XLink 1.1 section 5.5 *)
                  val () =
                    case findXLinkAttr (attrs, "role") of
                      SOME r =>
                        if isAbsoluteIri r then ()
                        else emit ("XLINK-INVALID-ROLE",
                                   "element <" ^ qn ^ "> xlink:role must be an absolute IRI, got \"" ^ r ^ "\"")
                    | NONE => ()
                  val () =
                    case findXLinkAttr (attrs, "arcrole") of
                      SOME r =>
                        if isAbsoluteIri r then ()
                        else emit ("XLINK-INVALID-ARCROLE",
                                   "element <" ^ qn ^ "> xlink:arcrole must be an absolute IRI, got \"" ^ r ^ "\"")
                    | NONE => ()

                  (* show / actuate *)
                  val () =
                    case findXLinkAttr (attrs, "show") of
                      SOME s =>
                        if isSome (parseShowStr s) then ()
                        else emit ("XLINK-INVALID-SHOW",
                                   "element <" ^ qn ^ "> has invalid xlink:show \"" ^ s ^ "\"")
                    | NONE => ()
                  val () =
                    case findXLinkAttr (attrs, "actuate") of
                      SOME s =>
                        if isSome (parseActuateStr s) then ()
                        else emit ("XLINK-INVALID-ACTUATE",
                                   "element <" ^ qn ^ "> has invalid xlink:actuate \"" ^ s ^ "\"")
                    | NONE => ()

                  (* NCName checks on label / from / to *)
                  fun checkNc an =
                    case findXLinkAttr (attrs, an) of
                      SOME v =>
                        if XmlName.isNCName v then ()
                        else emit ("XLINK-INVALID-NCNAME",
                                   "element <" ^ qn ^ "> xlink:" ^ an ^ " must be an NCName, got \"" ^ v ^ "\"")
                    | NONE => ()
                  val () = (checkNc "label"; checkNc "from"; checkNc "to")

                  (* Duplicate (from, to) arc pairs within an extended link *)
                  val () =
                    if ty = Extended then
                      let
                        val seenPairs = ref ([] : (string option * string option) list)
                        fun checkChild (Xml.Element ch) =
                              (case findXLinkAttr (#attributes ch, "type") of
                                 SOME "arc" =>
                                   let
                                     val pair = (findXLinkAttr (#attributes ch, "from"),
                                                 findXLinkAttr (#attributes ch, "to"))
                                   in
                                     if List.exists (fn p => p = pair) (!seenPairs) then
                                       emit ("XLINK-DUPLICATE-ARC",
                                             "extended link <" ^ qn ^ "> contains duplicate arc traversal pair")
                                     else
                                       seenPairs := pair :: !seenPairs
                                   end
                               | _ => ())
                          | checkChild _ = ()
                      in
                        List.app checkChild (#children el)
                      end
                    else ()
                in
                  ()
                end
        in
          List.app
            (fn Xml.Element ch => walk (effTypeOpt, ch)
              | _ => ())
            (#children el)
        end

      val () = walk (NONE, #root doc)
    in
      List.rev (!errsRev)
    end
end
