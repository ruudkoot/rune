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

  datatype endpoint =
      RemoteEndpoint of {label : string option, href : string, role : string option, title : string option}
    | LocalEndpoint of {label : string option, role : string option, title : string option}

  type traversal = {
    arc : arc_traversal,
    from : endpoint,
    to : endpoint
  }

  datatype link =
      SimpleLink of simple_link
    | ExtendedLink of extended_link

  exception XLinkError of {code : string, message : string, span : XmlPos.span option}

  fun fail (code : string, message : string, span : XmlPos.span option) =
    raise XLinkError {code = code, message = message, span = span}

  (* ---- Self-contained O(log n) AVL map/set for arc and label indexing ---- *)

  datatype ('k, 'v) avl =
      AvlEmpty
    | AvlNode of int * ('k, 'v) avl * 'k * 'v * ('k, 'v) avl

  fun avlHeight AvlEmpty = 0
    | avlHeight (AvlNode (h, _, _, _, _)) = h

  fun avlMake (l, k, v, r) =
    AvlNode (1 + Int.max (avlHeight l, avlHeight r), l, k, v, r)

  fun avlBalance (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      if hl > hr + 1 then
        case l of
          AvlNode (_, ll, lk, lv, lr) =>
            if avlHeight ll >= avlHeight lr then
              avlMake (ll, lk, lv, avlMake (lr, k, v, r))
            else
              (case lr of
                 AvlNode (_, lrl, lrk, lrv, lrr) =>
                   avlMake (avlMake (ll, lk, lv, lrl), lrk, lrv, avlMake (lrr, k, v, r))
               | AvlEmpty => avlMake (l, k, v, r))
        | AvlEmpty => avlMake (l, k, v, r)
      else if hr > hl + 1 then
        case r of
          AvlNode (_, rl, rk, rv, rr) =>
            if avlHeight rr >= avlHeight rl then
              avlMake (avlMake (l, k, v, rl), rk, rv, rr)
            else
              (case rl of
                 AvlNode (_, rll, rlk, rlv, rlr) =>
                   avlMake (avlMake (l, k, v, rll), rlk, rlv, avlMake (rlr, rk, rv, rr))
               | AvlEmpty => avlMake (l, k, v, r))
        | AvlEmpty => avlMake (l, k, v, r)
      else
        avlMake (l, k, v, r)
    end

  fun avlFind (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, k : 'k) : 'v option =
    case t of
      AvlEmpty => NONE
    | AvlNode (_, l, tk, tv, r) =>
        (case cmp (k, tk) of
           LESS => avlFind cmp (l, k)
         | GREATER => avlFind cmp (r, k)
         | EQUAL => SOME tv)

  fun avlInsert (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, k : 'k, v : 'v) : ('k, 'v) avl =
    case t of
      AvlEmpty => AvlNode (1, AvlEmpty, k, v, AvlEmpty)
    | AvlNode (_, l, tk, tv, r) =>
        (case cmp (k, tk) of
           LESS => avlBalance (avlInsert cmp (l, k, v), tk, tv, r)
         | GREATER => avlBalance (l, tk, tv, avlInsert cmp (r, k, v))
         | EQUAL => avlMake (l, k, v, r))

  fun cmpStrOpt (NONE, NONE) = EQUAL
    | cmpStrOpt (NONE, SOME _) = LESS
    | cmpStrOpt (SOME _, NONE) = GREATER
    | cmpStrOpt (SOME a, SOME b) = String.compare (a, b)

  fun cmpArcPair ((f1, t1), (f2, t2)) =
    case cmpStrOpt (f1, f2) of
      EQUAL => cmpStrOpt (t1, t2)
    | ord => ord

  fun strSetMem (s, k) = isSome (avlFind String.compare (s, k))
  fun strSetAdd (s, k) = avlInsert String.compare (s, k, ())
  fun pairSetMem (s, k) = isSome (avlFind cmpArcPair (s, k))
  fun pairSetAdd (s, k) = avlInsert cmpArcPair (s, k, ())

  (* Detect duplicate (from, to) arc traversal pairs per XLink 1.1 section 5.1.3
     in O((A + E) log (A + E)), including wildcard collisions when from/to is omitted. *)
  fun findDuplicateArcs (hasAnyEndpoint : bool,
                         lblSet : (string, unit) avl,
                         arcs : (string option * string option * 'a) list) : 'a list =
    let
      fun step ([], _, _, _, _, _, _, _, _, _, dupsRev) = List.rev dupsRev
        | step ((fOpt, tOpt, payload) :: rest,
                seenExact, seenWildFromByTo, seenWildToByFrom, seenWildBoth,
                seenExpFromForTo, seenExpToForFrom, seenAnyExpValidPair,
                seenWildFromValidTo, seenWildToValidFrom, dupsRev) =
            let
              val isDup =
                if pairSetMem (seenExact, (fOpt, tOpt)) then true
                else
                  case (fOpt, tOpt) of
                    (SOME f, SOME t) =>
                      let
                        val fValid = strSetMem (lblSet, f)
                        val tValid = strSetMem (lblSet, t)
                      in
                        (fValid andalso strSetMem (seenWildFromByTo, t))
                        orelse (tValid andalso strSetMem (seenWildToByFrom, f))
                        orelse (fValid andalso tValid andalso seenWildBoth)
                      end
                  | (NONE, SOME t) =>
                      let val tValid = strSetMem (lblSet, t)
                      in
                        strSetMem (seenExpFromForTo, t)
                        orelse (tValid andalso (seenWildToValidFrom orelse (seenWildBoth andalso hasAnyEndpoint)))
                      end
                  | (SOME f, NONE) =>
                      let val fValid = strSetMem (lblSet, f)
                      in
                        strSetMem (seenExpToForFrom, f)
                        orelse (fValid andalso (seenWildFromValidTo orelse (seenWildBoth andalso hasAnyEndpoint)))
                      end
                  | (NONE, NONE) =>
                      seenAnyExpValidPair
                      orelse (hasAnyEndpoint andalso (seenWildFromValidTo orelse seenWildToValidFrom))
              val seenExact' = pairSetAdd (seenExact, (fOpt, tOpt))
              val (seenWildFromByTo', seenWildToByFrom', seenWildBoth',
                   seenExpFromForTo', seenExpToForFrom', seenAnyExpValidPair',
                   seenWildFromValidTo', seenWildToValidFrom') =
                case (fOpt, tOpt) of
                  (SOME f, SOME t) =>
                    let
                      val fValid = strSetMem (lblSet, f)
                      val tValid = strSetMem (lblSet, t)
                    in
                      (seenWildFromByTo,
                       seenWildToByFrom,
                       seenWildBoth,
                       if fValid then strSetAdd (seenExpFromForTo, t) else seenExpFromForTo,
                       if tValid then strSetAdd (seenExpToForFrom, f) else seenExpToForFrom,
                       seenAnyExpValidPair orelse (fValid andalso tValid),
                       seenWildFromValidTo,
                       seenWildToValidFrom)
                    end
                | (NONE, SOME t) =>
                    (strSetAdd (seenWildFromByTo, t),
                     seenWildToByFrom,
                     seenWildBoth,
                     seenExpFromForTo,
                     seenExpToForFrom,
                     seenAnyExpValidPair,
                     seenWildFromValidTo orelse strSetMem (lblSet, t),
                     seenWildToValidFrom)
                | (SOME f, NONE) =>
                    (seenWildFromByTo,
                     strSetAdd (seenWildToByFrom, f),
                     seenWildBoth,
                     seenExpFromForTo,
                     seenExpToForFrom,
                     seenAnyExpValidPair,
                     seenWildFromValidTo,
                     seenWildToValidFrom orelse strSetMem (lblSet, f))
                | (NONE, NONE) =>
                    (seenWildFromByTo,
                     seenWildToByFrom,
                     true,
                     seenExpFromForTo,
                     seenExpToForFrom,
                     seenAnyExpValidPair,
                     seenWildFromValidTo,
                     seenWildToValidFrom)
              val dupsRev' = if isDup then payload :: dupsRev else dupsRev
            in
              step (rest,
                    seenExact', seenWildFromByTo', seenWildToByFrom', seenWildBoth',
                    seenExpFromForTo', seenExpToForFrom', seenAnyExpValidPair',
                    seenWildFromValidTo', seenWildToValidFrom', dupsRev')
            end
    in
      step (arcs, AvlEmpty, AvlEmpty, AvlEmpty, false, AvlEmpty, AvlEmpty, false, false, false, [])
    end

  (* ---- URI / xml:base resolution helpers ---- *)

  fun resolveUri (base : Uri.t, refUri : Uri.t) : Uri.t =
    Uri.resolveSchemeless {base = base, reference = refUri}

  fun stripFragment (u : Uri.t) : Uri.t =
    let val c = Uri.components u
    in
      case #fragment c of
        NONE => u
      | SOME _ =>
          let
            val raw =
              String.concat
                ((case #scheme c of SOME s => [s, ":"] | NONE => [])
                 @ (case #authority c of SOME a => ["//", a] | NONE => [])
                 @ [#path c]
                 @ (case #query c of SOME q => ["?", q] | NONE => []))
          in
            Uri.parse (Uri.Rfc3987, raw)
          end
    end

  fun parseBaseOpt (sOpt : string option) : Uri.t option =
    case sOpt of
      NONE => NONE
    | SOME s => (SOME (stripFragment (Uri.parse (Uri.Rfc3987, s))) handle Uri.InvalidUri _ => NONE)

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
             NONE => SOME (stripFragment r)
           | SOME b => SOME (stripFragment (resolveUri (b, r)))
         end
         handle Uri.InvalidUri _ => parentBase)

  fun resolveHref (baseUri : Uri.t option, href : string) : Uri.t option =
    (let val r = Uri.parse (Uri.Rfc3987, href)
     in
       case baseUri of
         NONE => SOME r
       | SOME b => SOME (resolveUri (b, r))
     end)
    handle Uri.InvalidUri _ => NONE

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
    arcsRev : (arc_traversal * XmlPos.span option) list ref,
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
        actuate : actuate option,
        span : XmlPos.span option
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
                  actuate = actuateVal,
                  span = span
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
                val locators = List.rev (!(#locatorsRev eb))
                val resources = List.rev (!(#resourcesRev eb))
                val arcPairs = List.rev (!(#arcsRev eb))
                val hasAnyEp = (not (null locators)) orelse (not (null resources))
                val lblSet =
                  List.foldl
                    (fn ({label = SOME l, ...}, acc) => strSetAdd (acc, l) | (_, acc) => acc)
                    (List.foldl
                       (fn ({label = SOME l, ...}, acc) => strSetAdd (acc, l) | (_, acc) => acc)
                       AvlEmpty locators)
                    resources
                val dupSpans =
                  findDuplicateArcs
                    (hasAnyEp, lblSet,
                     List.map (fn (a, sp) => (#fromLabel a, #toLabel a, sp)) arcPairs)
                val () =
                  case dupSpans of
                    sp :: _ =>
                      fail ("XLINK-DUPLICATE-ARC",
                            "extended link <" ^ XmlName.qualifiedName (#element eb) ^
                            "> contains duplicate arc traversal pair",
                            sp)
                  | [] => ()
                val ext : extended_link = {
                  role = #role eb,
                  title = chooseTitle (#titleAttr eb, !(#childTitle eb)),
                  locators = locators,
                  resources = resources,
                  arcs = List.map #1 arcPairs,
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
                (#arcsRev (#parent af)) := (arc, #span af) :: !(#arcsRev (#parent af))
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

  datatype doc_walk_step =
      WalkElem of Xml.element
    | WalkText of string
    | WalkLeave

  fun extractDocument (doc : Xml.document) : link list =
    let
      val ex = newExtractor (parseBaseOpt (#baseUri doc))
      fun pushChildren (children : Xml.node list, work : doc_walk_step list) : doc_walk_step list =
        List.foldl
          (fn (Xml.Element el, acc) => WalkElem el :: acc
            | (Xml.Text t, acc) => WalkText t :: acc
            | (_, acc) => acc)
          work (List.rev children)
      fun loop [] = ()
        | loop (WalkElem el :: rest) =
            (onStart (ex, #name el, #attributes el, NONE);
             loop (pushChildren (#children el, WalkLeave :: rest)))
        | loop (WalkText t :: rest) =
            (onText (ex, t); loop rest)
        | loop (WalkLeave :: rest) =
            (onEnd ex; loop rest)
      val () = loop [WalkElem (#root doc)]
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

      fun checkElem (parentType : link_type option, el : Xml.element) : link_type option =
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

                  (* Duplicate (from, to) arc pairs within an extended link in O((A+E) log (A+E)) *)
                  val () =
                    if ty = Extended then
                      let
                        val hasEpRef = ref false
                        val lblSetRef = ref (AvlEmpty : (string, unit) avl)
                        val arcsRev = ref ([] : (string option * string option * unit) list)
                        fun scanChild (Xml.Element ch) =
                              (case findXLinkAttr (#attributes ch, "type") of
                                 SOME "arc" =>
                                   arcsRev := (findXLinkAttr (#attributes ch, "from"),
                                               findXLinkAttr (#attributes ch, "to"),
                                               ()) :: !arcsRev
                               | SOME "locator" =>
                                   (hasEpRef := true;
                                    case findXLinkAttr (#attributes ch, "label") of
                                      SOME l => lblSetRef := strSetAdd (!lblSetRef, l)
                                    | NONE => ())
                               | SOME "resource" =>
                                   (hasEpRef := true;
                                    case findXLinkAttr (#attributes ch, "label") of
                                      SOME l => lblSetRef := strSetAdd (!lblSetRef, l)
                                    | NONE => ())
                               | _ => ())
                          | scanChild _ = ()
                        val () = List.app scanChild (#children el)
                        val dups = findDuplicateArcs (!hasEpRef, !lblSetRef, List.rev (!arcsRev))
                      in
                        List.app
                          (fn () =>
                            emit ("XLINK-DUPLICATE-ARC",
                                  "extended link <" ^ qn ^ "> contains duplicate arc traversal pair"))
                          dups
                      end
                    else ()
                in
                  ()
                end
        in
          effTypeOpt
        end

      fun pushChildElems (parentType : link_type option, children : Xml.node list,
                          work : (link_type option * Xml.element) list) =
        List.foldl
          (fn (Xml.Element ch, acc) => (parentType, ch) :: acc
            | (_, acc) => acc)
          work (List.rev children)

      fun loop [] = ()
        | loop ((parentType, el) :: rest) =
            let val effTypeOpt = checkElem (parentType, el)
            in loop (pushChildElems (effTypeOpt, #children el, rest)) end

      val () = loop [(NONE, #root doc)]
    in
      List.rev (!errsRev)
    end

  fun resolveArcs (ext : extended_link) : traversal list =
    let
      val remoteEps = List.map RemoteEndpoint (#locators ext)
      val localEps = List.map LocalEndpoint (#resources ext)
      val allEps = remoteEps @ localEps
      fun labelOf (RemoteEndpoint r) = #label r
        | labelOf (LocalEndpoint r) = #label r
      (* Index endpoints by label in O(E log E), preserving document order *)
      val byLabel =
        List.foldl
          (fn (ep, acc) =>
            case labelOf ep of
              NONE => acc
            | SOME l =>
                let val prev = Option.getOpt (avlFind String.compare (acc, l), [])
                in avlInsert String.compare (acc, l, ep :: prev) end)
          AvlEmpty (List.rev allEps)
      fun lookupLabel (lblOpt : string option) : endpoint list =
        case lblOpt of
          NONE => allEps
        | SOME l => Option.getOpt (avlFind String.compare (byLabel, l), [])
      fun expandArc (arc : arc_traversal, accRev : traversal list) : traversal list =
        let
          val starts = lookupLabel (#fromLabel arc)
          val ends = lookupLabel (#toLabel arc)
        in
          List.foldl
            (fn (s, a1) =>
              List.foldl
                (fn (e, a2) => {arc = arc, from = s, to = e} :: a2)
                a1 ends)
            accRev starts
        end
    in
      List.rev (List.foldl expandArc [] (#arcs ext))
    end
end
