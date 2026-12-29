(* XSLT 3.0 Transformation Runtime Engine: template dispatch, modes,
   grouping, iteration, merging, accumulators, keys, try/catch, maps,
   result-documents, serialization parameters, and XSLT context functions
   (docs/plans/lib/xml-part2.md, M10). *)

structure XsltEval =
struct
  open XsltAst

  (* ---- Atomic & Indexing Helpers ---- *)

  fun isNaNAtomic (a : XdmAtomic.atomic) : bool =
    case #value a of
      XdmAtomic.ADouble r => Real.isNan r
    | XdmAtomic.AFloat f => Real32.isNan f
    | _ => false

  fun hasForbiddenXmlChar (s : string) : bool =
    let
      val n = size s
      fun loop i =
        if i >= n then false
        else
          let val c = ord (String.sub (s, i))
          in
            if c < 0x20 andalso c <> 0x09 andalso c <> 0x0A andalso c <> 0x0D then true
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun compareKeyAtom (cmp : string * string -> order, a : XdmAtomic.atomic, b : XdmAtomic.atomic) : order =
    case (#value a, #value b) of
      (XdmAtomic.AUntyped s1, XdmAtomic.AUntyped s2) => cmp (s1, s2)
    | (XdmAtomic.AUntyped s1, XdmAtomic.AString s2) => cmp (s1, s2)
    | (XdmAtomic.AUntyped s1, XdmAtomic.AAnyURI s2) => cmp (s1, s2)
    | (XdmAtomic.AString s1, XdmAtomic.AUntyped s2) => cmp (s1, s2)
    | (XdmAtomic.AString s1, XdmAtomic.AString s2) => cmp (s1, s2)
    | (XdmAtomic.AString s1, XdmAtomic.AAnyURI s2) => cmp (s1, s2)
    | (XdmAtomic.AAnyURI s1, XdmAtomic.AUntyped s2) => cmp (s1, s2)
    | (XdmAtomic.AAnyURI s1, XdmAtomic.AString s2) => cmp (s1, s2)
    | (XdmAtomic.AAnyURI s1, XdmAtomic.AAnyURI s2) => cmp (s1, s2)
    | (XdmAtomic.ADateTime x, XdmAtomic.ADateTime y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.ADate x, XdmAtomic.ADate y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.ATime x, XdmAtomic.ATime y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.AGYearMonth x, XdmAtomic.AGYearMonth y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.AGYear x, XdmAtomic.AGYear y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.AGMonthDay x, XdmAtomic.AGMonthDay y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.AGDay x, XdmAtomic.AGDay y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | (XdmAtomic.AGMonth x, XdmAtomic.AGMonth y) => Option.getOpt (XdmAtomic.compareDates (x, y, SOME 0), EQUAL)
    | _ => XdmAtomic.compareSameKey (a, b)

  structure NodeMap = OrdMapFn (struct
    type ord_key = Xdm.node
    val compare = Xdm.compareOrder
  end)

  structure AtomicTupleMap = OrdMapFn (struct
    type ord_key = (string * string -> order) * XdmAtomic.atomic list
    fun compare ((cmp, xs), (_, ys)) =
      let
        fun go ([], []) = EQUAL
          | go ([], _ :: _) = LESS
          | go (_ :: _, []) = GREATER
          | go (a :: xrest, b :: yrest) =
              (case compareKeyAtom (cmp, a, b) of
                 EQUAL => go (xrest, yrest)
               | ord => ord)
      in
        go (xs, ys)
      end
  end)

  fun mkStringAtomic (s : string) : XdmAtomic.atomic =
    XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString s)

  fun mkStringSeq (s : string) : Xdm.seq =
    Xdm.singleton (Xdm.Atomic (mkStringAtomic s))

  fun mkBoolSeq (b : bool) : Xdm.seq =
    Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Boolean, XdmAtomic.ABool b)))

  fun mkIntSeq (i : int) : Xdm.seq =
    Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger (IntInf.fromInt i))))

  fun mkQNameSeq (q : XmlName.qname) : Xdm.seq =
    Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.QName, XdmAtomic.AQName q)))

  fun wrapXPathExn (ex : exn) : 'a =
    case ex of
      XsltError _ => raise ex
    | XPath.XPathError {code, message, span} =>
        raise XsltError {code = code, message = message, span = span}
    | XdmAtomic.CastError {code, message} =>
        fail (code, message, NONE)
    | XdmSerialize.SerializationError {code, message} =>
        fail (code, message, NONE)
    | Regex.RegexError {code, message, ...} =>
        fail (code, message, NONE)
    | _ => raise ex

  fun evalXPath (dc : XPath.dynamic_context, xp : xp_expr) : Xdm.seq =
    XPath.evaluate dc (#expr xp) handle ex => wrapXPathExn ex

  fun evalEbv (dc : XPath.dynamic_context, xp : xp_expr) : bool =
    XPathEval.ebv (evalXPath (dc, xp)) handle ex => wrapXPathExn ex

  (* ---- Schema-Aware Validation & PSVI Helpers ---- *)

  fun firstValErrMsg (errs : Xsd.validation_error list) : string =
    case errs of
      e :: _ => "[" ^ #code e ^ "] " ^ #message e
    | [] => "schema validation failed"

  fun applyNodeValidation (schemas : Xsd.schema list,
                           defaultVal : validation_mode,
                           vs : val_spec,
                           node : Xdm.node) : Xdm.node =
    case #typeName vs of
      SOME tq =>
        (case Xdm.nodeKind node of
           Xdm.AttributeNode =>
             let
               val lex = Xdm.stringValue node
               fun trySchemas [] =
                     if #uri tq = SOME xsNs then
                       (case XdmAtomic.builtinFromName (#localName tq) of
                          SOME bt =>
                            let
                              val a = XdmAtomic.parseLexical (bt, lex)
                                handle XdmAtomic.CastError {message, ...} =>
                                  fail ("XTTE1540", "Attribute failed type " ^ XmlName.qualifiedName tq ^ ": " ^ message, NONE)
                            in
                              Xdm.withPsvi (fn _ => SOME {typeName = tq, typedValue = [a], nilled = false, isId = bt = XdmAtomic.Id, isIdrefs = false}) node
                            end
                        | NONE => fail ("XTTE1540", "Unknown attribute type " ^ XmlName.qualifiedName tq, NONE))
                     else fail ("XTTE1540", "Type " ^ XmlName.qualifiedName tq ^ " requires an imported schema", NONE)
                 | trySchemas (s :: rest) =
                     if Xsd.hasType (s, tq) then
                       case Xsd.validateSimpleType (s, tq, lex) of
                         Xsd.Ok atomics =>
                           Xdm.withPsvi (fn _ => SOME {typeName = tq, typedValue = atomics, nilled = false, isId = false, isIdrefs = false}) node
                       | Xsd.Err errs =>
                           fail ("XTTE1540", "Attribute failed type " ^ XmlName.qualifiedName tq ^ ": " ^ firstValErrMsg errs, NONE)
                     else trySchemas rest
             in
               trySchemas schemas
             end
         | _ =>
             let
               fun trySchemas [] =
                     if #uri tq = SOME xsNs then
                       (case XdmAtomic.builtinFromName (#localName tq) of
                          SOME bt =>
                            let
                              val a = XdmAtomic.parseLexical (bt, Xdm.stringValue node)
                                handle XdmAtomic.CastError {message, ...} =>
                                  fail ("XTTE1540", "Element failed type " ^ XmlName.qualifiedName tq ^ ": " ^ message, NONE)
                            in
                              Xdm.withPsvi (fn n =>
                                if Xdm.sameNode (n, node) then
                                  SOME {typeName = tq, typedValue = [a], nilled = false, isId = bt = XdmAtomic.Id, isIdrefs = false}
                                else NONE) node
                            end
                        | NONE => fail ("XTTE1540", "Unknown type " ^ XmlName.qualifiedName tq, NONE))
                     else fail ("XTTE1540", "Type " ^ XmlName.qualifiedName tq ^ " requires an imported schema", NONE)
                 | trySchemas (s :: rest) =
                     if Xsd.hasType (s, tq) then
                       let val r = Xsd.validateElementAsType (s, tq, node)
                       in
                         if #valid r then #psvi r
                         else fail ("XTTE1540", "Node failed type " ^ XmlName.qualifiedName tq ^ ": " ^ firstValErrMsg (#errors r), NONE)
                       end
                     else trySchemas rest
             in
               trySchemas schemas
             end)
    | NONE =>
        let
          val effMode = Option.getOpt (#validation vs, defaultVal)
        in
          case effMode of
            ValPreserve => node
          | ValStrip =>
              if Option.isSome (#validation vs) then
                Xdm.withPsvi (fn _ => NONE) node
              else node
          | ValStrict =>
              (case Xdm.nodeKind node of
                 Xdm.AttributeNode =>
                   let
                     val q = valOf (Xdm.nodeName node)
                     fun tryS [] = fail ("XTTE1512", "No global attribute declaration for strict validation of @" ^ XmlName.qualifiedName q, NONE)
                       | tryS (s :: rest) =
                           if Xsd.hasGlobalAttribute (s, q) then
                             let
                               val dummyEl = Xdm.makeElement {
                                 name = {uri = NONE, localName = "__attr_wrap", prefix = NONE},
                                 attributes = [node],
                                 namespaces = [],
                                 children = [],
                                 baseUri = NONE
                               }
                               val r = Xsd.validateNodeWithMode (s, Xsd.Lax, dummyEl)
                             in
                               if #valid r then
                                 case Xdm.attributes (#psvi r) of
                                   a :: _ => a
                                 | [] => node
                               else fail ("XTTE1510", "Strict attribute validation failed: " ^ firstValErrMsg (#errors r), NONE)
                             end
                           else tryS rest
                   in tryS schemas end
               | _ =>
                   let
                     val rootElemQOpt =
                       case Xdm.nodeKind node of
                         Xdm.ElementNode => Xdm.nodeName node
                       | Xdm.DocumentNode =>
                           (case List.find (fn c => Xdm.nodeKind c = Xdm.ElementNode) (Xdm.children node) of
                              SOME el => Xdm.nodeName el
                            | NONE => NONE)
                       | _ => NONE
                     val () =
                       case rootElemQOpt of
                         SOME q =>
                           if not (List.exists (fn s => Xsd.hasGlobalElement (s, q)) schemas) then
                             fail ("XTTE1512", "Strict validation: no global element declaration for " ^ XmlName.qualifiedName q, NONE)
                           else ()
                       | NONE => ()
                     fun tryS [] = fail ("XTTE1512", "Strict validation failed: no schema declaration found", NONE)
                       | tryS (s :: rest) =
                           let val r = Xsd.validateNodeWithMode (s, Xsd.Strict, node)
                           in
                             if #valid r then #psvi r
                             else if #validity r = Xsd.NotKnown then
                               if null rest then fail ("XTTE1512", "Strict validation found no element declaration: " ^ firstValErrMsg (#errors r), NONE)
                               else tryS rest
                             else fail ("XTTE1510", "Strict validation failed: " ^ firstValErrMsg (#errors r), NONE)
                           end
                   in tryS schemas end)
          | ValLax =>
              (case Xdm.nodeKind node of
                 Xdm.AttributeNode => node
               | _ =>
                   let
                     fun tryS [] = node
                       | tryS (s :: rest) =
                           let val r = Xsd.validateNodeWithMode (s, Xsd.Lax, node)
                           in
                             if #valid r then
                               if #validity r = Xsd.NotKnown andalso not (null rest) then tryS rest
                               else #psvi r
                             else fail ("XTTE1515", "Lax validation failed: " ^ firstValErrMsg (#errors r), NONE)
                           end
                   in tryS schemas end)
        end

  fun makeSnapshotNode (n : Xdm.node) : Xdm.node =
    case Xdm.nodeKind n of
      Xdm.AttributeNode =>
        (case Xdm.parent n of
           NONE => Xdm.copySubtree n
         | SOME par =>
             let
               val parCopy = Xdm.makeElement {
                 name = valOf (Xdm.nodeName par),
                 attributes = [Xdm.copySubtree n],
                 namespaces = Xdm.namespaces par,
                 children = [],
                 baseUri = Xdm.baseUri par
               }
               fun wrapAncs ([], cur, depth) = (cur, depth)
                 | wrapAncs (a :: rest, cur, depth) =
                     case Xdm.nodeKind a of
                       Xdm.ElementNode =>
                         wrapAncs (rest, Xdm.makeElement {
                           name = valOf (Xdm.nodeName a),
                           attributes = Xdm.attributes a,
                           namespaces = Xdm.namespaces a,
                           children = [cur],
                           baseUri = Xdm.baseUri a
                         }, depth + 1)
                     | Xdm.DocumentNode =>
                         wrapAncs (rest, Xdm.makeDocument {baseUri = Xdm.baseUri a, children = [cur]}, depth + 1)
                     | _ => (cur, depth)
               val (top, d) = wrapAncs (List.rev (Xdm.ancestors par), parCopy, 0)
               fun descend (cur, 0) = (case Xdm.attributes cur of a :: _ => a | [] => cur)
                 | descend (cur, k) = descend (List.hd (Xdm.children cur), k - 1)
             in descend (top, d) end)
    | _ =>
        let
          val selfCopy = Xdm.copySubtree n
          fun wrapAncs ([], cur, depth) = (cur, depth)
            | wrapAncs (a :: rest, cur, depth) =
                case Xdm.nodeKind a of
                  Xdm.ElementNode =>
                    wrapAncs (rest, Xdm.makeElement {
                      name = valOf (Xdm.nodeName a),
                      attributes = Xdm.attributes a,
                      namespaces = Xdm.namespaces a,
                      children = [cur],
                      baseUri = Xdm.baseUri a
                    }, depth + 1)
                | Xdm.DocumentNode =>
                    wrapAncs (rest, Xdm.makeDocument {baseUri = Xdm.baseUri a, children = [cur]}, depth + 1)
                | _ => (cur, depth)
          val (top, d) = wrapAncs (List.rev (Xdm.ancestors n), selfCopy, 0)
          fun descend (cur, 0) = cur
            | descend (cur, k) = descend (List.hd (Xdm.children cur), k - 1)
        in
          descend (top, d)
        end

  fun evalAvtStr (dc : XPath.dynamic_context, a : avt) : string =
    XsltAvt.evalAvt (dc, a) handle ex => wrapXPathExn ex

  fun coerceIf (asOpt : XPathEval.sequence_type option, seq : Xdm.seq) : Xdm.seq =
    case asOpt of
      NONE => seq
    | SOME st =>
        (XPathEval.coerceSequenceType (st, seq) handle ex => wrapXPathExn ex)

  (* ---- Stable Merge Sort ---- *)

  fun stableSort cmp xs = ListSort.sort cmp xs

  (* ---- Output & Character Maps -> XdmSerialize.params ---- *)

  fun resolveCharMaps (ss : compiled_stylesheet, names : XmlName.qname list) : (int * string) list =
    let
      fun findMap q =
        let
          val matches = List.filter (fn cm => XmlName.equalExpanded (#name cm, q)) (#charMaps ss)
          val sorted = stableSort (fn (a, b) =>
            case Int.compare (#importPrec b, #importPrec a) of
              EQUAL => Int.compare (#declOrder b, #declOrder a)
            | ord => ord) matches
        in
          case sorted of
            m :: _ => m
          | [] => fail ("XTSE1590", "Undefined character-map '" ^ XmlName.qualifiedName q ^ "'", NONE)
        end

      fun expand (visiting : XmlName.qname list, q : XmlName.qname) : (int * string) list =
        if List.exists (fn v => XmlName.equalExpanded (v, q)) visiting then
          fail ("XTSE1600", "Circular reference in character-map '" ^ XmlName.qualifiedName q ^ "'", NONE)
        else
          let
            val cm = findMap q
            val subEntries = List.concat (List.map (fn uq => expand (q :: visiting, uq)) (#useMaps cm))
          in
            subEntries @ #entries cm
          end

      val allRaw = List.concat (List.map (fn q => expand ([], q)) names)
      (* Later entries override earlier entries for the same code point *)
      fun dedup ([], acc) = List.rev acc
        | dedup ((cp, s) :: rest, acc) =
            dedup (rest, (cp, s) :: List.filter (fn (c', _) => c' <> cp) acc)
    in
      dedup (allRaw, [])
    end

  fun parseMethod (s : string) : XdmSerialize.method =
    case XdmSerialize.methodFromString s of
      SOME m => m
    | NONE => fail ("XTSE1570", "Unsupported serialization method '" ^ trim s ^ "'", NONE)

  fun buildSerializeParams (ss : compiled_stylesheet,
                            formatNameOpt : XmlName.qname option,
                            overrideAttrs : (string * string) list,
                            overrideNs : (string * string) list)
                           : XdmSerialize.params * bool * bool * bool =
    let
      val matchingDecls =
        List.filter (fn od =>
          case (formatNameOpt, #name od) of
            (NONE, NONE) => true
          | (SOME q1, SOME q2) => XmlName.equalExpanded (q1, q2)
          | _ => false
        ) (#outputs ss)

      val () =
        case (formatNameOpt, matchingDecls) of
          (SOME q, []) => fail ("XTDE1460", "Unknown xsl:output format '" ^ XmlName.qualifiedName q ^ "'", NONE)
        | _ => ()

      val orderedDecls =
        stableSort (fn (a, b) =>
          case Int.compare (#importPrec a, #importPrec b) of
            EQUAL => Int.compare (#declOrder a, #declOrder b)
          | ord => ord) matchingDecls

      (* Track attributes in increasing precedence order *)
      val allAttrBatches : ((string * string) list * (string * string) list) list =
        List.map (fn od => (#attrs od, #nsContext od)) orderedDecls @
        [(overrideAttrs, overrideNs)]

      val methodExplicit = ref false
      val isJsonOrAdaptive = ref false
      val buildTreeOpt = ref (NONE : bool option)
      val hasItemSep = ref false
      val cdataElems = ref ([] : XmlName.qname list)
      val suppressElems = ref ([] : XmlName.qname list)
      val charMapNames = ref ([] : XmlName.qname list)

      fun applyAttr (nsCtx : (string * string) list) ((k, v), p : XdmSerialize.params) : XdmSerialize.params =
        case k of
          "method" =>
            let val m = parseMethod v
            in
              methodExplicit := true;
              isJsonOrAdaptive := (m = XdmSerialize.Json orelse m = XdmSerialize.Adaptive);
              XdmSerialize.withMethod m p
            end
        | "json-node-output-method" =>
            XdmSerialize.withJsonNodeOutputMethod (parseMethod v) p
        | "cdata-section-elements" =>
            let val qs = List.map (fn tok => XsltCompile.resolveQName (nsCtx, NONE, false, tok, NONE)) (splitWs v)
            in cdataElems := !cdataElems @ qs; p end
        | "suppress-indentation" =>
            let val qs = List.map (fn tok => XsltCompile.resolveQName (nsCtx, NONE, false, tok, NONE)) (splitWs v)
            in suppressElems := !suppressElems @ qs; p end
        | "use-character-maps" =>
            let val qs = List.map (fn tok => XsltCompile.resolveQName (nsCtx, NONE, false, tok, NONE)) (splitWs v)
            in charMapNames := !charMapNames @ qs; p end
        | "item-separator" =>
            (hasItemSep := (v <> "#absent");
             XdmSerialize.applyParam ((k, v), p))
        | "build-tree" =>
            (buildTreeOpt := SOME (parseBoolAttr ("build-tree", v, NONE)); p)
        | _ =>
            (XdmSerialize.applyParam ((k, v), p)
             handle XdmSerialize.SerializationError {code, message} =>
               if code = "SEPM0016" then fail ("XTSE0020", message, NONE)
               else fail (code, message, NONE))

      val p1 =
        List.foldl (fn ((attrs, nsCtx), p) =>
          List.foldl (applyAttr nsCtx) p attrs
        ) XdmSerialize.default allAttrBatches

      val p3 =
        if null (!cdataElems) then p1
        else XdmSerialize.withCdataElements (!cdataElems) p1

      val p4 =
        if null (!suppressElems) then p3
        else XdmSerialize.withSuppressIndentation (!suppressElems) p3

      val p5 =
        if null (!charMapNames) then p4
        else XdmSerialize.withCharacterMap (resolveCharMaps (ss, !charMapNames)) p4

      val buildTree =
        case !buildTreeOpt of
          SOME b => b
        | NONE => not (!isJsonOrAdaptive) andalso not (!hasItemSep)
    in
      (p5, buildTree, !methodExplicit, !hasItemSep)
    end

  (* ---- Whitespace Stripping (<xsl:strip-space> / <xsl:preserve-space>) ---- *)

  fun isAllXmlWs (s : string) : bool =
    List.all (fn c => c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n") (String.explode s)

  fun shouldStripElement (rules : strip_rule list, q : XmlName.qname) : bool =
    let
      val matching = List.filter (fn r => matchNameTest (#test r, q)) rules
      val sorted = stableSort (fn (a, b) =>
        case Int.compare (#importPrec b, #importPrec a) of
          EQUAL =>
            (case Real.compare (#priority b, #priority a) of
               EQUAL => Int.compare (#declOrder b, #declOrder a)
             | ord => ord)
        | ord => ord) matching
    in
      case sorted of
        r :: _ => #isStrip r
      | [] => false
    end

  fun stripWhitespaceDoc (rules : strip_rule list, doc : Xdm.node) : Xdm.node =
    if not (List.exists (fn r => #isStrip r) rules) then doc
    else
      let
        fun xmlSpaceAttr (el : Xdm.node) : bool option =
          case List.find (fn a =>
                 case Xdm.nodeName a of
                   SOME q => #uri q = SOME xmlNs andalso #localName q = "space"
                 | NONE => false) (Xdm.attributes el) of
            SOME a =>
              (case trim (Xdm.stringValue a) of
                 "preserve" => SOME true
               | "default" => SOME false
               | _ => NONE)
          | NONE => NONE

        fun transformNode (preserve : bool, n : Xdm.node) : Xdm.node =
          case Xdm.nodeKind n of
            Xdm.DocumentNode =>
              let
                val kids = List.map (fn c => transformNode (preserve, c)) (Xdm.children n)
              in
                Xdm.makeDocument {baseUri = Xdm.baseUri n, children = kids}
              end
          | Xdm.ElementNode =>
              let
                val preserve' = Option.getOpt (xmlSpaceAttr n, preserve)
                val stripHere =
                  if preserve' then false
                  else
                    case Xdm.nodeName n of
                      SOME q => shouldStripElement (rules, q)
                    | NONE => false
                val keptKids =
                  List.mapPartial (fn c =>
                    if stripHere andalso Xdm.nodeKind c = Xdm.TextNode andalso isAllXmlWs (Xdm.stringValue c) then
                      NONE
                    else SOME (transformNode (preserve', c))
                  ) (Xdm.children n)
                val q = valOf (Xdm.nodeName n)
              in
                Xdm.makeElement {
                  name = q,
                  attributes = Xdm.attributes n,
                  namespaces = Xdm.namespaces n,
                  children = keptKids,
                  baseUri = Xdm.baseUri n
                }
              end
          | _ => n
      in
        transformNode (false, doc)
      end

  (* ---- Complex & Simple Content Construction (sections 5.7.1 / 5.7.2) ---- *)

  fun simpleContent (items : Xdm.item list, sep : string) : string =
    let
      (* XSLT 3.0 section 5.7.2: drop zero-length text nodes, merge adjacent text nodes,
         atomize/stringify items separated by `sep`. *)
      fun collect ([], pendingTxt, parts) =
            let val parts1 = if null pendingTxt then parts else String.concat (List.rev pendingTxt) :: parts
            in String.concatWith sep (List.rev parts1) end
        | collect (it :: rest, pendingTxt, parts) =
            case it of
              Xdm.Node n =>
                if Xdm.nodeKind n = Xdm.TextNode then
                  let val s = Xdm.stringValue n
                  in
                    if s = "" then collect (rest, pendingTxt, parts)
                    else collect (rest, s :: pendingTxt, parts)
                  end
                else
                  let
                    val parts1 = if null pendingTxt then parts else String.concat (List.rev pendingTxt) :: parts
                  in
                    collect (rest, [], Xdm.stringValue n :: parts1)
                  end
            | Xdm.Atomic a =>
                let
                  val parts1 = if null pendingTxt then parts else String.concat (List.rev pendingTxt) :: parts
                in
                  collect (rest, [], XdmAtomic.canonicalString a :: parts1)
                end
            | Xdm.Array arr =>
                let val flat = List.concat (List.map Xdm.toList (Xdm.arrayToList arr))
                in collect (flat @ rest, pendingTxt, parts) end
            | _ => fail ("XTDE0450", "Cannot convert map or function item to simple content", NONE)
    in
      collect (items, [], [])
    end

  fun buildComplexContent (items : Xdm.item list,
                           initialAttrs : Xdm.node list,
                           initialNs : (string option * string) list,
                           allowAttrsAndNs : bool)
                          : Xdm.node list * (string option * string) list * Xdm.node list =
    let
      fun putAttrRev (a : Xdm.node, accRev : Xdm.node list) : Xdm.node list =
        let val q = valOf (Xdm.nodeName a)
        in
          a :: List.filter (fn b => not (XmlName.equalExpanded (valOf (Xdm.nodeName b), q))) accRev
        end

      fun putNsBindingRev (pOpt : string option, u : string, accRev : (string option * string) list) =
        case List.find (fn (p', _) => p' = pOpt) accRev of
          SOME (_, u') =>
            if u' <> u then
              fail ("XTDE0430", "Conflicting namespace bindings for prefix", NONE)
            else accRev
        | NONE => (pOpt, u) :: accRev

      (* Flatten sequence items into attributes, namespaces, and child nodes *)
      fun step ([], attrsRev, nssRev, kidsRev, seenChild, prevWasAtomic) =
            (List.rev attrsRev, List.rev nssRev, List.rev kidsRev)
        | step (it :: rest, attrsRev, nssRev, kidsRev, seenChild, prevWasAtomic) =
            case it of
              Xdm.Node n =>
                (case Xdm.nodeKind n of
                   Xdm.AttributeNode =>
                     if not allowAttrsAndNs then
                       fail ("XTDE0420", "Cannot add attribute node to a document node", NONE)
                     else if seenChild then
                       fail ("XTDE0410", "Attribute node cannot be added after child content", NONE)
                     else
                       step (rest, putAttrRev (n, attrsRev), nssRev, kidsRev, false, false)
                 | Xdm.NamespaceNode =>
                     if not allowAttrsAndNs then
                       fail ("XTDE0420", "Cannot add namespace node to a document node", NONE)
                     else if seenChild then
                       fail ("XTDE0410", "Namespace node cannot be added after child content", NONE)
                     else
                       let val pOpt = Xdm.nsPrefix n
                           val u = Option.getOpt (Xdm.nsUri n, "")
                       in step (rest, attrsRev, putNsBindingRev (pOpt, u, nssRev), kidsRev, false, false) end
                 | Xdm.DocumentNode =>
                     let val dKids = List.map Xdm.Node (Xdm.children n)
                     in step (dKids @ rest, attrsRev, nssRev, kidsRev, seenChild, prevWasAtomic) end
                 | Xdm.TextNode =>
                     let val s = Xdm.stringValue n
                     in
                       if s = "" then step (rest, attrsRev, nssRev, kidsRev, seenChild, false)
                       else step (rest, attrsRev, nssRev, n :: kidsRev, true, false)
                     end
                 | _ =>
                     step (rest, attrsRev, nssRev, n :: kidsRev, true, false))
            | Xdm.Atomic a =>
                let
                  val s = XdmAtomic.canonicalString a
                  val txt = if prevWasAtomic then " " ^ s else s
                in
                  if txt = "" then step (rest, attrsRev, nssRev, kidsRev, true, true)
                  else step (rest, attrsRev, nssRev, Xdm.makeText txt :: kidsRev, true, true)
                end
            | Xdm.Array arr =>
                let val flat = List.concat (List.map Xdm.toList (Xdm.arrayToList arr))
                in step (flat @ rest, attrsRev, nssRev, kidsRev, seenChild, prevWasAtomic) end
            | _ =>
                fail ("XTDE0450", "Cannot add map or function item to element or document content", NONE)
    in
      step (items, List.rev initialAttrs, List.rev initialNs, [], false, false)
    end

  fun fixupElementAttrsAndNs (elemName : XmlName.qname,
                              attrs : Xdm.node list,
                              nss : (string option * string) list) : Xdm.node list * (string option * string) list =
    let
      val elemP = #prefix elemName
      val elemU = Option.getOpt (#uri elemName, "")
      val nss0 =
        case List.find (fn (p, _) => p = elemP) nss of
          SOME (_, u2) =>
            if u2 <> elemU then
              fail ("XTDE0430", "Element name namespace conflicts with namespace binding on element", NONE)
            else nss
        | NONE =>
            if elemU <> "" then (elemP, elemU) :: nss
            else nss

      fun hasPrefix (nsList, p : string) : bool =
        p = "xml" orelse List.exists (fn (SOME p2, _) => p2 = p | _ => false) nsList

      fun findPrefixForUri (nsList, u : string) : string option =
        case List.find (fn (SOME _, u2) => u2 = u | _ => false) nsList of
          SOME (SOME p, _) => SOME p
        | _ => NONE

      fun freshPrefix (nsList, idx : int) : string =
        let val cand = "ns" ^ Int.toString idx
        in if hasPrefix (nsList, cand) then freshPrefix (nsList, idx + 1) else cand end

      fun fixAttrs ([], curNs, accRev) = (List.rev accRev, curNs)
        | fixAttrs (a :: rest, curNs, accRev) =
            (case Xdm.nodeName a of
               NONE => fixAttrs (rest, curNs, a :: accRev)
             | SOME aq =>
                 (case #uri aq of
                    NONE => fixAttrs (rest, curNs, a :: accRev)
                  | SOME u =>
                      if #prefix aq = SOME "xml" andalso u = xmlNs then
                        fixAttrs (rest, curNs, a :: accRev)
                      else
                        (case #prefix aq of
                           SOME p =>
                             (case List.find (fn (SOME p2, _) => p2 = p | _ => false) curNs of
                                SOME (_, u2) =>
                                  if u2 = u then fixAttrs (rest, curNs, a :: accRev)
                                  else
                                    let
                                      val (fp, nextNs) =
                                        case findPrefixForUri (curNs, u) of
                                          SOME ep => (ep, curNs)
                                        | NONE =>
                                            let val np = freshPrefix (curNs, 0)
                                            in (np, (SOME np, u) :: curNs) end
                                      val renamed = Xdm.makeAttribute {
                                        name = {uri = SOME u, localName = #localName aq, prefix = SOME fp},
                                        value = Xdm.stringValue a
                                      }
                                    in fixAttrs (rest, nextNs, renamed :: accRev) end
                              | NONE =>
                                  fixAttrs (rest, (SOME p, u) :: curNs, a :: accRev))
                         | NONE =>
                             let
                               val (fp, nextNs) =
                                 case findPrefixForUri (curNs, u) of
                                   SOME ep => (ep, curNs)
                                 | NONE =>
                                     let val np = freshPrefix (curNs, 0)
                                     in (np, (SOME np, u) :: curNs) end
                               val renamed = Xdm.makeAttribute {
                                 name = {uri = SOME u, localName = #localName aq, prefix = SOME fp},
                                 value = Xdm.stringValue a
                               }
                             in fixAttrs (rest, nextNs, renamed :: accRev) end)))
    in
      fixAttrs (attrs, nss0, [])
    end

  fun buildDocumentFromSeq (baseUri : Uri.t option, seq : Xdm.seq) : Xdm.node =
    let
      val (_, _, kids) = buildComplexContent (Xdm.toList seq, [], [], false)
    in
      Xdm.makeDocument {baseUri = baseUri, children = kids}
    end

  (* ---- Iterate Control-Flow Signal ---- *)

  datatype iter_signal =
      SigNext of (XmlName.qname * Xdm.seq) list
    | SigBreak of Xdm.seq

  exception IterSignal of Xdm.seq * iter_signal

  (* ---- Runtime State & Frame ---- *)

  type key_index = {
    cmp : string * string -> order,
    map : Xdm.node list AtomicTupleMap.map
  }

  type acc_table = {
    beforeVals : Xdm.seq NodeMap.map,
    afterVals : Xdm.seq NodeMap.map
  }

  type runtime_state = {
    ss : compiled_stylesheet,
    runCfg : run_config,
    sourceDoc : Xdm.node option,
    globalsResolved : ((string * XmlName.qname) * Xdm.seq) list ref,
    globalsDone : bool ref,
    pkgBaseDc : (string * bool * XPath.dynamic_context) list ref,
    keyCache : ((int * XmlName.qname) * key_index) list ref,
    accCache : ((int * string * XmlName.qname) * acc_table) list ref,
    secondaryDocs : (Uri.t * Xdm.seq * XdmSerialize.params) list ref,
    callDepth : int ref,
    maxCallDepth : int option,
    steps : int ref,
    maxSteps : int option
  }

  type eval_frame = {
    st : runtime_state,
    contextItem : Xdm.item option,
    contextPos : int,
    contextSize : int,
    currentItem : Xdm.item option,
    localVars : (XmlName.qname * Xdm.seq) list,
    tunnelParams : (XmlName.qname * Xdm.seq) list,
    currentMode : XmlName.qname,
    activePkg : string,
    origTemplate : template_decl option,
    origFunction : function_decl option,
    origGlobal : global_var_decl option,
    nextMatches : template_decl list,
    currentTemplatePrec : int option,
    currentGroup : Xdm.seq option,
    currentGroupingKey : Xdm.seq option,
    currentMergeGroup : (string option * Xdm.seq) list option,
    currentMergeKey : Xdm.seq option,
    regexGroups : (int * string) list option,
    currentOutputUri : Uri.t option,
    hideGlobals : bool
  }

  fun putVar (q : XmlName.qname, v : Xdm.seq, vars : (XmlName.qname * Xdm.seq) list) : (XmlName.qname * Xdm.seq) list =
    (q, v) :: List.filter (fn (q', _) => not (XmlName.equalExpanded (q', q))) vars

  fun mergeVars (updates : (XmlName.qname * Xdm.seq) list, base : (XmlName.qname * Xdm.seq) list) =
    List.foldl (fn ((q, v), acc) => putVar (q, v, acc)) base updates

  fun withFocus (itOpt : Xdm.item option, pos : int, sz : int, setCurrent : bool) (fr : eval_frame) : eval_frame = {
    st = #st fr,
    contextItem = itOpt,
    contextPos = pos,
    contextSize = sz,
    currentItem = if setCurrent then itOpt else #currentItem fr,
    localVars = #localVars fr,
    tunnelParams = #tunnelParams fr,
    currentMode = #currentMode fr,
    activePkg = #activePkg fr,
    origTemplate = #origTemplate fr,
    origFunction = #origFunction fr,
    origGlobal = #origGlobal fr,
    nextMatches = #nextMatches fr,
    currentTemplatePrec = #currentTemplatePrec fr,
    currentGroup = #currentGroup fr,
    currentGroupingKey = #currentGroupingKey fr,
    currentMergeGroup = #currentMergeGroup fr,
    currentMergeKey = #currentMergeKey fr,
    regexGroups = #regexGroups fr,
    currentOutputUri = #currentOutputUri fr,
    hideGlobals = #hideGlobals fr
  }

  fun withLocalVars (vars : (XmlName.qname * Xdm.seq) list) (fr : eval_frame) : eval_frame = {
    st = #st fr,
    contextItem = #contextItem fr,
    contextPos = #contextPos fr,
    contextSize = #contextSize fr,
    currentItem = #currentItem fr,
    localVars = vars,
    tunnelParams = #tunnelParams fr,
    currentMode = #currentMode fr,
    activePkg = #activePkg fr,
    origTemplate = #origTemplate fr,
    origFunction = #origFunction fr,
    origGlobal = #origGlobal fr,
    nextMatches = #nextMatches fr,
    currentTemplatePrec = #currentTemplatePrec fr,
    currentGroup = #currentGroup fr,
    currentGroupingKey = #currentGroupingKey fr,
    currentMergeGroup = #currentMergeGroup fr,
    currentMergeKey = #currentMergeKey fr,
    regexGroups = #regexGroups fr,
    currentOutputUri = #currentOutputUri fr,
    hideGlobals = #hideGlobals fr
  }

  fun withLocalVar (q : XmlName.qname, v : Xdm.seq) (fr : eval_frame) : eval_frame =
    withLocalVars (putVar (q, v, #localVars fr)) fr

  fun tickStep (st : runtime_state) : unit =
    let val s = !(#steps st) + 1
    in
      #steps st := s;
      case #maxSteps st of
        SOME limit =>
          if s > limit then
            fail ("FOER0000", "XSLT evaluation exceeded maxSteps (" ^ Int.toString limit ^ ")", NONE)
          else ()
      | NONE => ()
    end

  fun enterDepth (st : runtime_state) : unit =
    let val d = !(#callDepth st) + 1
    in
      #callDepth st := d;
      case #maxCallDepth st of
        SOME m =>
          if d > m then
            (#callDepth st := d - 1;
             fail ("FOER0000", "XSLT recursion exceeded maxCallDepth (" ^ Int.toString m ^ ")", NONE))
          else ()
      | NONE => ()
    end

  fun leaveDepth (st : runtime_state) : unit =
    #callDepth st := Int.max (0, !(#callDepth st) - 1)

  (* ---- Component Resolution (Package Scoping + Import Precedence) ---- *)

  fun resolveModeDecl (ss : compiled_stylesheet, modeQ : XmlName.qname) : mode_decl =
    let
      val matches = List.filter (fn m => XmlName.equalExpanded (#name m, modeQ)) (#modes ss)
      val sorted = stableSort (fn (a, b) => Int.compare (#importPrec b, #importPrec a)) matches
    in
      case sorted of
        m :: _ => m
      | [] => {
          name = modeQ,
          onNoMatch = TextOnlyCopy,
          onMultipleMatch = UseLast,
          warningOnNoMatch = false,
          streamable = false,
          visibility = VisPublic,
          importPrec = ~1,
          ownerPkg = #pkgId ss
        }
    end

  fun hasOrigOwner (origOpt : 'a option, getOwner : 'a -> string, pkg : string) : bool =
    case origOpt of
      NONE => false
    | SOME x => getOwner x = pkg

  fun resolveNamedTemplate (fr : eval_frame, name : XmlName.qname) : template_decl =
    if XmlName.equalExpanded (name, qOriginal) then
      case #origTemplate fr of
        SOME t => t
      | NONE => fail ("XTSE3075", "xsl:original used outside an overriding template", NONE)
    else
      let
        val ss = #ss (#st fr)
        val pkg = #activePkg fr
        fun tplOwner (TemplateDecl r) = #ownerPkg r
        val matching =
          List.filter (fn TemplateDecl t =>
            (case #name t of SOME q => XmlName.equalExpanded (q, name) | NONE => false) andalso
            (case #visibility t of
               VisPrivate => #ownerPkg t = pkg orelse hasOrigOwner (#original t, tplOwner, pkg)
             | VisHidden => #ownerPkg t = pkg orelse hasOrigOwner (#original t, tplOwner, pkg)
             | _ => true)
          ) (#namedTemplates ss)
        (* Prefer own private match if in same package, else highest importPrec / declOrder *)
        val sorted = stableSort (fn (TemplateDecl a, TemplateDecl b) =>
          let
            val aPriv = (#visibility a = VisPrivate orelse #visibility a = VisHidden) andalso #ownerPkg a = pkg
            val bPriv = (#visibility b = VisPrivate orelse #visibility b = VisHidden) andalso #ownerPkg b = pkg
          in
            if aPriv andalso not bPriv then LESS
            else if bPriv andalso not aPriv then GREATER
            else
              case Int.compare (#importPrec b, #importPrec a) of
                EQUAL => Int.compare (#declOrder b, #declOrder a)
              | ord => ord
          end) matching
      in
        case sorted of
          (t as TemplateDecl tr) :: _ =>
            if #visibility tr = VisAbstract then
              fail ("XTDE3052", "Cannot invoke abstract template '" ^ XmlName.qualifiedName name ^ "'", NONE)
            else t
        | [] => fail ("XTDE0040", "Named template '" ^ XmlName.qualifiedName name ^ "' not found", NONE)
      end

  fun resolveFunctionDecl (ss : compiled_stylesheet, activePkg : string, origFnOpt : function_decl option, name : XmlName.qname, arity : int) : function_decl option =
    if XmlName.equalExpanded (name, qOriginal) then origFnOpt
    else
      let
        fun fnOwner (FunctionDecl r) = #ownerPkg r
        val matching =
          List.filter (fn FunctionDecl f =>
            #arity f = arity andalso XmlName.equalExpanded (#name f, name) andalso
            (case #visibility f of
               VisPrivate => #ownerPkg f = activePkg orelse hasOrigOwner (#original f, fnOwner, activePkg)
             | VisHidden => #ownerPkg f = activePkg orelse hasOrigOwner (#original f, fnOwner, activePkg)
             | _ => true)
          ) (#functions ss)
        val sorted = stableSort (fn (FunctionDecl a, FunctionDecl b) =>
          let
            val aPriv = (#visibility a = VisPrivate orelse #visibility a = VisHidden) andalso #ownerPkg a = activePkg
            val bPriv = (#visibility b = VisPrivate orelse #visibility b = VisHidden) andalso #ownerPkg b = activePkg
          in
            if aPriv andalso not bPriv then LESS
            else if bPriv andalso not aPriv then GREATER
            else
              case Int.compare (#importPrec b, #importPrec a) of
                EQUAL => Int.compare (#declOrder b, #declOrder a)
              | ord => ord
          end) matching
      in
        case sorted of
          f :: _ => SOME f
        | [] => NONE
      end

  fun resolveAttrSetDecls (fr : eval_frame, name : XmlName.qname) : attr_set_decl list =
    let
      val ss = #ss (#st fr)
      val pkg = #activePkg fr
      val matching =
        List.filter (fn AttrSetDecl a =>
          XmlName.equalExpanded (#name a, name) andalso
          (case #visibility a of
             VisPrivate => #ownerPkg a = pkg
           | VisHidden => #ownerPkg a = pkg
           | _ => true)
        ) (#attrSets ss)
    in
      stableSort (fn (AttrSetDecl a, AttrSetDecl b) =>
        case Int.compare (#importPrec a, #importPrec b) of
          EQUAL => Int.compare (#declOrder a, #declOrder b)
        | ord => ord) matching
    end

  (* ---- Key Value Matching & Comparison ---- *)

  fun atomicTupleSameKey (a : XdmAtomic.atomic list, b : XdmAtomic.atomic list) : bool =
    List.length a = List.length b andalso
    ListPair.all (fn (x, y) => XdmAtomic.sameKey (x, y)) (a, b)

  fun atomicTupleEqual (cmp : string * string -> order, a : XdmAtomic.atomic list, b : XdmAtomic.atomic list) : bool =
    List.length a = List.length b andalso
    ListPair.all (fn (x, y) =>
      (XPathEval.valueCompare cmp ("eq", x, y) handle XPath.XPathError _ => false)
      orelse (XdmAtomic.sameKey (x, y))
    ) (a, b)

  fun isDeemedEmptyItem (it : Xdm.item) : bool =
    case it of
      Xdm.Node n =>
        (case Xdm.nodeKind n of
           Xdm.TextNode => Xdm.stringValue n = ""
         | Xdm.CommentNode => Xdm.stringValue n = ""
         | Xdm.PINode => Xdm.stringValue n = ""
         | Xdm.DocumentNode => List.all (fn c => isDeemedEmptyItem (Xdm.Node c)) (Xdm.children n)
         | Xdm.ElementNode => List.all (fn c => isDeemedEmptyItem (Xdm.Node c)) (Xdm.children n)
         | _ => false)
    | Xdm.Map m => Xdm.mapSize m = 0
    | Xdm.Array a => Xdm.arraySize a = 0
    | Xdm.Atomic a =>
        (case #value a of
           XdmAtomic.AString "" => true
         | XdmAtomic.AUntyped "" => true
         | _ => false)
    | Xdm.Func _ => false

  (* ---- Core Mutually Recursive Evaluator ---- *)

  fun buildPkgBaseDc (st : runtime_state, pkg : string, hideGlobals : bool) : XPath.dynamic_context =
    let
      val ss = #ss st
      val rcfg = #runCfg st
      fun qFn loc = {uri = SOME fnNs, localName = loc, prefix = SOME "fn"}

      fun buildFresh () =
        let
          val dc0 = XPath.defaultDynamic
          val dc1 =
            case #resolver rcfg of
              SOME r => XPath.withResolver r dc0
            | NONE => dc0
          val dc2 =
            case #limits rcfg of
              SOME l => XPath.withLimits l dc1
            | NONE => dc1
          val dc3 =
            case #baseUri ss of
              SOME u => XPath.withStaticBaseUri u dc2
            | NONE => dc2

          fun fnSysProp (_, [arg]) =
                let val s = XsltAvt.seqToSimpleString arg
                in mkStringSeq (XsltCompile.evalSystemProperty (#allowEvaluate ss, #nsMap ss @ [("xsl", xslNs), ("xs", xsNs), ("fn", fnNs)], s)) end
            | fnSysProp _ = fail ("XPST0017", "fn:system-property() takes 1 argument", NONE)

          fun fnDocument (d, args) =
                let
                  val (uriSeq, baseOpt) =
                    case args of
                      [us] => (us, #baseUri ss)
                    | [us, bs] =>
                        let val b =
                          case Xdm.toList bs of
                            Xdm.Node n :: _ => Xdm.baseUri n
                          | _ => #baseUri ss
                        in (us, b) end
                    | _ => fail ("XPST0017", "fn:document() expects 1 or 2 arguments", NONE)
                  val resolver = XPath.resolverOf d
                  val atomics = XPathEval.atomize uriSeq
                  val docs =
                    List.mapPartial (fn a =>
                      let
                        val href = XdmAtomic.canonicalString a
                        val u = XsltCompile.resolveUriRelative (baseOpt, href, NONE)
                      in
                        case #loadDoc resolver u of
                          SOME docN => SOME (stripWhitespaceDoc (#stripRules ss, docN))
                        | NONE => fail ("FODC0002", "Document not available: " ^ Uri.toString u, NONE)
                      end) atomics
                in
                  Xdm.fromList (List.map Xdm.Node (XPathEval.sortDocumentOrder docs))
                end

          fun fnFuncAvail1 (_, [arg]) =
                let
                  val s = trim (XsltAvt.seqToSimpleString arg)
                  val q = XsltCompile.resolveQName (#nsMap ss @ [("xsl", xslNs), ("xs", xsNs), ("fn", fnNs)], SOME fnNs, true, s, NONE)
                    handle XsltError _ => {uri = NONE, localName = "", prefix = NONE}
                  val ok =
                    List.exists (fn ar => Option.isSome (XPathEval.lookupBuiltin (q, ar))) [0, 1, 2, 3, 4] orelse
                    List.exists (fn FunctionDecl f => XmlName.equalExpanded (#name f, q)) (#functions ss)
                in mkBoolSeq ok end
            | fnFuncAvail1 _ = mkBoolSeq false

          fun fnElemAvail (_, [arg]) =
                let
                  val s = trim (XsltAvt.seqToSimpleString arg)
                  val q = XsltCompile.resolveQName ([("xsl", xslNs)], NONE, false, s, NONE)
                    handle XsltError _ => {uri = NONE, localName = "", prefix = NONE}
                in mkBoolSeq (#uri q = SOME xslNs andalso List.exists (fn nm => nm = #localName q) XsltCompile.knownXslInstructions) end
            | fnElemAvail _ = mkBoolSeq false

          val dc4 =
            XPath.withCustomFunction (qFn "system-property", 1, fnSysProp)
              (XPath.withCustomFunction (qFn "document", 1, fnDocument)
                (XPath.withCustomFunction (qFn "document", 2, fnDocument)
                  (XPath.withCustomFunction (qFn "function-available", 1, fnFuncAvail1)
                    (XPath.withCustomFunction (qFn "element-available", 1, fnElemAvail) dc3))))

          val dc5 =
            if null (#schemas ss) then dc4
            else
              XPath.withTypeCheckHook (fn (tq, a) =>
                case #typeName a of
                  SOME act => XsltPattern.isSchemaSubtype (#schemas ss, act, tq)
                | NONE =>
                    List.exists (fn s =>
                      Xsd.hasType (s, tq) andalso
                      (case Xsd.validateSimpleType (s, tq, XdmAtomic.canonicalString a) of
                         Xsd.Ok _ => true
                       | Xsd.Err _ => false)
                    ) (#schemas ss)
              ) dc4

          val uniqueFnKeys : (XmlName.qname * int) list =
            List.foldl (fn (FunctionDecl f, acc) =>
              if List.exists (fn (q, a) => a = #arity f andalso XmlName.equalExpanded (q, #name f)) acc then acc
              else (#name f, #arity f) :: acc
            ) [] (#functions ss)

          val dc6 =
            List.foldl (fn ((fq, far), d) =>
              case resolveFunctionDecl (ss, pkg, NONE, fq, far) of
                NONE => d
              | SOME fnDecl =>
                  XPath.withCustomFunction (fq, far, fn (_, callArgs) => evalUserFunction (st, fnDecl, callArgs)) d
            ) dc5 uniqueFnKeys

          val dc7 =
            if hideGlobals then dc6
            else
              List.foldl (fn (((owner, q), v), d) =>
                if owner = "" orelse owner = pkg then XPath.withVariable (q, v) d else d
              ) dc6 (!(#globalsResolved st))
        in
          dc7
        end
    in
      if !(#globalsDone st) then
        case List.find (fn (p, h, _) => p = pkg andalso h = hideGlobals) (!(#pkgBaseDc st)) of
          SOME (_, _, cached) => cached
        | NONE =>
            let val built = buildFresh ()
            in #pkgBaseDc st := (pkg, hideGlobals, built) :: !(#pkgBaseDc st); built end
      else buildFresh ()
    end

  and buildDynamicContext (fr : eval_frame) : XPath.dynamic_context =
    let
      val st = #st fr
      val ss = #ss st
      val pkg = #activePkg fr
      val dcBase = buildPkgBaseDc (st, pkg, #hideGlobals fr)

      val dc4 =
        case #contextItem fr of
          SOME it => XPath.withContextPosition (#contextPos fr, #contextSize fr) (XPath.withContextItem it dcBase)
        | NONE => dcBase
      val dc5 =
        case #currentItem fr of
          SOME it => XPath.withCurrentItem it dc4
        | NONE => dc4
      val dc7 =
        List.foldl (fn ((q, v), d) => XPath.withVariable (q, v) d) dc5 (List.rev (#localVars fr))

      (* Bind frame-dependent XSLT 3.0 context functions *)
      fun fnCurrent (_, []) =
            (case #currentItem fr of
               SOME it => Xdm.singleton it
             | NONE => fail ("XPDY0002", "fn:current() called with absent current item", NONE))
        | fnCurrent _ = fail ("XPST0017", "fn:current() takes 0 arguments", NONE)

      fun fnCurrentGroup (_, []) =
            (case #currentGroup fr of
               SOME s => s
             | NONE => Xdm.empty)
        | fnCurrentGroup _ = fail ("XPST0017", "fn:current-group() takes 0 arguments", NONE)

      fun fnCurrentGroupingKey (_, []) =
            (case #currentGroupingKey fr of
               SOME s => s
             | NONE => Xdm.empty)
        | fnCurrentGroupingKey _ = fail ("XPST0017", "fn:current-grouping-key() takes 0 arguments", NONE)

      fun fnCurrentMergeGroup0 (_, []) =
            (case #currentMergeGroup fr of
               SOME groups => List.foldr (fn ((_, s), acc) => Xdm.append (s, acc)) Xdm.empty groups
             | NONE => fail ("XTDE3480", "fn:current-merge-group() called outside xsl:merge-action", NONE))
        | fnCurrentMergeGroup0 _ = fail ("XPST0017", "fn:current-merge-group() arity mismatch", NONE)

      fun fnCurrentMergeGroup1 (_, [nmSeq]) =
            (case #currentMergeGroup fr of
               SOME groups =>
                 let val nm = trim (XsltAvt.seqToSimpleString nmSeq)
                     val matched = List.filter (fn (snOpt, _) => snOpt = SOME nm) groups
                 in
                   if null matched then
                     fail ("XTDE3490", "No xsl:merge-source named '" ^ nm ^ "' in enclosing xsl:merge", NONE)
                   else
                     List.foldr (fn ((_, s), acc) => Xdm.append (s, acc)) Xdm.empty matched
                 end
             | NONE => fail ("XTDE3480", "fn:current-merge-group() called outside xsl:merge-action", NONE))
        | fnCurrentMergeGroup1 _ = fail ("XPST0017", "fn:current-merge-group() arity mismatch", NONE)

      fun fnCurrentMergeKey (_, []) =
            (case #currentMergeKey fr of
               SOME s => s
             | NONE => fail ("XTDE3510", "fn:current-merge-key() called outside xsl:merge-action", NONE))
        | fnCurrentMergeKey _ = fail ("XPST0017", "fn:current-merge-key() takes 0 arguments", NONE)

      fun fnRegexGroup (_, [idxSeq]) =
            let
              val n =
                case XPathEval.atomize idxSeq of
                  [a] =>
                    (case #value a of
                       XdmAtomic.AInteger iv =>
                         if IntInf.< (iv, IntInf.fromInt 0) orelse IntInf.> (iv, IntInf.fromInt 1000000) then ~1
                         else IntInf.toInt iv
                     | _ => ~1)
                | _ => ~1
            in
              case #regexGroups fr of
                NONE => mkStringSeq ""
              | SOME gs =>
                  (case List.find (fn (i, _) => i = n) gs of
                     SOME (_, s) => mkStringSeq s
                   | NONE => mkStringSeq "")
            end
        | fnRegexGroup _ = fail ("XPST0017", "fn:regex-group() takes 1 argument", NONE)

      fun fnCurrOutUri (_, []) =
            (case #currentOutputUri fr of
               SOME u => Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.AnyURI, XdmAtomic.AAnyURI (Uri.toString u))))
             | NONE => Xdm.empty)
        | fnCurrOutUri _ = fail ("XPST0017", "fn:current-output-uri() takes 0 arguments", NONE)

      fun fnUnparsedEntityUri (d, args) =
            let
              val (nmS, docNode) =
                case args of
                  [ns] =>
                    (case #contextItem fr of
                       SOME (Xdm.Node n) => (ns, Xdm.root n)
                     | _ => fail ("XTDE1370", "fn:unparsed-entity-uri() requires a context node", NONE))
                | [ns, ds] =>
                    (case Xdm.toList ds of
                       [Xdm.Node n] => (ns, Xdm.root n)
                     | _ => fail ("XPTY0004", "Second argument to fn:unparsed-entity-uri() must be a node", NONE))
                | _ => fail ("XPST0017", "fn:unparsed-entity-uri() expects 1 or 2 arguments", NONE)
              val entName = XsltAvt.seqToSimpleString nmS
              val _ = d
            in
              case Xdm.unparsedEntitySystemId (docNode, entName) of
                SOME u => Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.AnyURI, XdmAtomic.AAnyURI u)))
              | NONE => Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.AnyURI, XdmAtomic.AAnyURI "")))
            end

      fun fnUnparsedEntityPubId (d, args) =
            let
              val (nmS, docNode) =
                case args of
                  [ns] =>
                    (case #contextItem fr of
                       SOME (Xdm.Node n) => (ns, Xdm.root n)
                     | _ => fail ("XTDE1380", "fn:unparsed-entity-public-id() requires a context node", NONE))
                | [ns, ds] =>
                    (case Xdm.toList ds of
                       [Xdm.Node n] => (ns, Xdm.root n)
                     | _ => fail ("XPTY0004", "Second argument to fn:unparsed-entity-public-id() must be a node", NONE))
                | _ => fail ("XPST0017", "fn:unparsed-entity-public-id() expects 1 or 2 arguments", NONE)
              val entName = XsltAvt.seqToSimpleString nmS
              val _ = d
            in
              case Xdm.unparsedEntityPublicId (docNode, entName) of
                SOME p => mkStringSeq p
              | NONE => mkStringSeq ""
            end

      fun fnKey (_, args) =
            let
              val (kNameS, kValS, topNode) =
                case args of
                  [kn, kv] =>
                    (case #contextItem fr of
                       SOME (Xdm.Node n) => (kn, kv, Xdm.root n)
                     | _ => fail ("XTDE1270", "fn:key() requires a context node", NONE))
                | [kn, kv, topS] =>
                    (case Xdm.toList topS of
                       [Xdm.Node n] => (kn, kv, n)
                     | _ => fail ("XPTY0004", "Third argument to fn:key() must be a node", NONE))
                | _ => fail ("XPST0017", "fn:key() expects 2 or 3 arguments", NONE)
              val kNameStr = trim (XsltAvt.seqToSimpleString kNameS)
              val kQ = XsltCompile.resolveQName (#nsMap ss, NONE, false, kNameStr, NONE)
            in
              evalKeyLookup (fr, kQ, kValS, topNode)
            end

      fun fnAccBefore (_, [nmSeq]) =
            let
              val nmStr = trim (XsltAvt.seqToSimpleString nmSeq)
              val q = XsltCompile.resolveQName (#nsMap ss, NONE, false, nmStr, NONE)
            in
              evalAccumulatorLookup (fr, q, true)
            end
        | fnAccBefore _ = fail ("XPST0017", "fn:accumulator-before() takes 1 argument", NONE)

      fun fnAccAfter (_, [nmSeq]) =
            let
              val nmStr = trim (XsltAvt.seqToSimpleString nmSeq)
              val q = XsltCompile.resolveQName (#nsMap ss, NONE, false, nmStr, NONE)
            in
              evalAccumulatorLookup (fr, q, false)
            end
        | fnAccAfter _ = fail ("XPST0017", "fn:accumulator-after() takes 1 argument", NONE)

      fun fnFuncAvail2 (_, [arg, arArg]) =
            let
              val s = trim (XsltAvt.seqToSimpleString arg)
              val ar =
                case XPathEval.atomize arArg of
                  [a] =>
                    (case #value a of
                       XdmAtomic.AInteger iv =>
                         if IntInf.< (iv, IntInf.fromInt 0) orelse IntInf.> (iv, IntInf.fromInt 1000000) then ~1
                         else IntInf.toInt iv
                     | _ => ~1)
                | _ => ~1
              val q = XsltCompile.resolveQName (#nsMap ss @ [("xsl", xslNs), ("xs", xsNs), ("fn", fnNs)], SOME fnNs, true, s, NONE)
                handle XsltError _ => {uri = NONE, localName = "", prefix = NONE}
              val ok =
                (ar >= 0 andalso Option.isSome (XPathEval.lookupBuiltin (q, ar))) orelse
                Option.isSome (resolveFunctionDecl (ss, pkg, #origFunction fr, q, ar))
            in mkBoolSeq ok end
        | fnFuncAvail2 _ = mkBoolSeq false

      fun fnCopyOf (_, args) =
            let
              val srcSeq =
                case args of
                  [] =>
                    (case #contextItem fr of
                       SOME it => Xdm.singleton it
                     | NONE => fail ("XPDY0002", "fn:copy-of() requires a context item", NONE))
                | [s] => s
                | _ => fail ("XPST0017", "fn:copy-of() expects 0 or 1 arguments", NONE)
            in
              Xdm.fromList (List.map (fn Xdm.Node n => Xdm.Node (Xdm.copySubtree n) | other => other) (Xdm.toList srcSeq))
            end

      fun fnSnapshot (_, args) =
            let
              val srcSeq =
                case args of
                  [] =>
                    (case #contextItem fr of
                       SOME it => Xdm.singleton it
                     | NONE => fail ("XPDY0002", "fn:snapshot() requires a context item", NONE))
                | [s] => s
                | _ => fail ("XPST0017", "fn:snapshot() expects 0 or 1 arguments", NONE)
            in
              Xdm.fromList (List.map (fn Xdm.Node n => Xdm.Node (makeSnapshotNode n) | other => other) (Xdm.toList srcSeq))
            end

      fun qFn loc = {uri = SOME fnNs, localName = loc, prefix = SOME "fn"}

      val dc8 =
        XPath.withCustomFunction (qFn "copy-of", 0, fnCopyOf)
          (XPath.withCustomFunction (qFn "copy-of", 1, fnCopyOf)
            (XPath.withCustomFunction (qFn "snapshot", 0, fnSnapshot)
              (XPath.withCustomFunction (qFn "snapshot", 1, fnSnapshot)
                (XPath.withCustomFunction (qFn "current", 0, fnCurrent)
                  (XPath.withCustomFunction (qFn "current-group", 0, fnCurrentGroup)
                    (XPath.withCustomFunction (qFn "current-grouping-key", 0, fnCurrentGroupingKey)
                      (XPath.withCustomFunction (qFn "current-merge-group", 0, fnCurrentMergeGroup0)
                        (XPath.withCustomFunction (qFn "current-merge-group", 1, fnCurrentMergeGroup1)
                          (XPath.withCustomFunction (qFn "current-merge-key", 0, fnCurrentMergeKey)
                            (XPath.withCustomFunction (qFn "regex-group", 1, fnRegexGroup)
                              (XPath.withCustomFunction (qFn "current-output-uri", 0, fnCurrOutUri)
                                (XPath.withCustomFunction (qFn "unparsed-entity-uri", 1, fnUnparsedEntityUri)
                                  (XPath.withCustomFunction (qFn "unparsed-entity-uri", 2, fnUnparsedEntityUri)
                                    (XPath.withCustomFunction (qFn "unparsed-entity-public-id", 1, fnUnparsedEntityPubId)
                                      (XPath.withCustomFunction (qFn "unparsed-entity-public-id", 2, fnUnparsedEntityPubId)
                                        (XPath.withCustomFunction (qFn "key", 2, fnKey)
                                          (XPath.withCustomFunction (qFn "key", 3, fnKey)
                                            (XPath.withCustomFunction (qFn "accumulator-before", 1, fnAccBefore)
                                              (XPath.withCustomFunction (qFn "accumulator-after", 1, fnAccAfter)
                                                (XPath.withCustomFunction (qFn "function-available", 2, fnFuncAvail2) dc7))))))))))))))))))))

      val dc10 =
        case #origFunction fr of
          NONE => dc8
        | SOME (origFn as FunctionDecl fRec) =>
            XPath.withCustomFunction (qOriginal, #arity fRec, fn (_, callArgs) => evalUserFunction (st, origFn, callArgs)) dc8
    in
      dc10
    end

  and evalUserFunction (st : runtime_state, FunctionDecl f, args : Xdm.seq list) : Xdm.seq =
    let
      val () =
        if #visibility f = VisAbstract then
          fail ("XTDE3052", "Cannot invoke abstract function '" ^ XmlName.qualifiedName (#name f) ^ "#" ^ Int.toString (#arity f) ^ "'", NONE)
        else ()
      val () = enterDepth st
      val rawRes =
        (let
           fun bindParams ([], [], acc) = acc
             | bindParams (p :: ps, a :: argsRest, acc) =
                 let val v = coerceIf (#asType p, a)
                 in bindParams (ps, argsRest, putVar (#name p, v, acc)) end
             | bindParams _ = fail ("XPTY0004", "Function arity mismatch for " ^ XmlName.qualifiedName (#name f), NONE)
           val fnVars = bindParams (#params f, args, [])
           val fnFrame : eval_frame = {
             st = st,
             contextItem = NONE,
             contextPos = 1,
             contextSize = 1,
             currentItem = NONE,
             localVars = fnVars,
             tunnelParams = [],
             currentMode = #defaultMode (#ss st),
             activePkg = #ownerPkg f,
             origTemplate = NONE,
             origFunction = #original f,
             origGlobal = NONE,
             nextMatches = [],
             currentTemplatePrec = NONE,
             currentGroup = NONE,
             currentGroupingKey = NONE,
             currentMergeGroup = NONE,
             currentMergeKey = NONE,
             regexGroups = NONE,
             currentOutputUri = NONE,
             hideGlobals = false
           }
         in
           evalSeqCtor (fnFrame, #body f)
         end)
        handle ex => (leaveDepth st; raise ex)
      val () = leaveDepth st
    in
      coerceIf (#asType f, rawRes)
    end

  (* ---- Lazy Key Index per (treeId, keyName) ---- *)

  and evalKeyLookup (fr : eval_frame, kQ : XmlName.qname, keyValSeq : Xdm.seq, topNode : Xdm.node) : Xdm.seq =
    let
      val st = #st fr
      val ss = #ss st
      val keyDecls = List.filter (fn k => XmlName.equalExpanded (#name k, kQ)) (#keys ss)
      val () = if null keyDecls then fail ("XTDE1260", "Undefined xsl:key '" ^ XmlName.qualifiedName kQ ^ "'", NONE) else ()
      val firstDecl = List.hd keyDecls
      val isComposite = #composite firstDecl
      val keyCmp =
        case #collation firstDecl of
          NONE => String.compare
        | SOME uri => (XPathEval.compareWithCollation uri handle ex => wrapXPathExn ex)
      val docRoot = Xdm.root topNode
      val tid = Xdm.treeId docRoot

      fun buildIndex () : key_index =
        let
          val allNodes = docRoot :: Xdm.descendants docRoot
          val allAttrs = List.concat (List.map (fn n => if Xdm.nodeKind n = Xdm.ElementNode then Xdm.attributes n else []) allNodes)
          val candidates = allNodes @ allAttrs
          val mapRef = ref (AtomicTupleMap.empty : Xdm.node list AtomicTupleMap.map)

          fun addEntry (keyTuple : XdmAtomic.atomic list, nd : Xdm.node) =
            let
              val k = (keyCmp, keyTuple)
              val prev = Option.getOpt (AtomicTupleMap.find (!mapRef, k), [])
            in
              mapRef := AtomicTupleMap.insert (!mapRef, k, nd :: prev)
            end

          val () =
            List.app (fn kd =>
              List.app (fn n =>
                (tickStep st;
                 if XsltPattern.canMatchItemFast (#matchPat kd, Xdm.Node n) then
                   let
                     val nFrame = withFocus (SOME (Xdm.Node n), 1, 1, true) fr
                     val dcN = buildDynamicContext nFrame
                   in
                     if XsltPattern.matchesWithSchemas (#schemas ss, dcN, #matchPat kd, Xdm.Node n) then
                       let
                         val rawKeySeq =
                           case #useExpr kd of
                             SOME e => evalXPath (dcN, e)
                           | NONE => evalSeqCtor (nFrame, #body kd)
                         val atomics = XPathEval.atomize rawKeySeq handle ex => wrapXPathExn ex
                       in
                         if #composite kd then
                           addEntry (atomics, n)
                         else
                           List.app (fn a => addEntry ([a], n)) atomics
                       end
                     else ()
                   end
                 else ())
              ) candidates
            ) keyDecls

          val built : key_index = {
            cmp = keyCmp,
            map = AtomicTupleMap.map XPathEval.sortDocumentOrder (!mapRef)
          }
        in
          #keyCache st := ((tid, kQ), built) :: !(#keyCache st);
          built
        end

      val idx =
        case List.find (fn ((t, q), _) => t = tid andalso XmlName.equalExpanded (q, kQ)) (!(#keyCache st)) of
          SOME (_, ix) => ix
        | NONE => buildIndex ()

      val lookupAtomics = XPathEval.atomize keyValSeq handle ex => wrapXPathExn ex
      val lookupTuples =
        if isComposite then [lookupAtomics]
        else List.map (fn a => [a]) lookupAtomics

      val matchedNodes =
        List.concat (List.map (fn lt =>
          Option.getOpt (AtomicTupleMap.find (#map idx, (#cmp idx, lt)), [])
        ) lookupTuples)

      (* Restrict to subtree rooted at topNode *)
      fun inSubtree n =
        Xdm.sameNode (n, topNode) orelse
        List.exists (fn a => Xdm.sameNode (a, topNode)) (Xdm.ancestors n)

      val inScope =
        if Xdm.sameNode (topNode, docRoot) then matchedNodes
        else List.filter inSubtree matchedNodes
    in
      Xdm.fromList (List.map Xdm.Node (XPathEval.sortDocumentOrder inScope))
    end

  (* ---- Lazy Accumulator Evaluation per (treeId, ownerPkg, accName) ---- *)

  and evalAccumulatorLookup (fr : eval_frame, accQ : XmlName.qname, isBefore : bool) : Xdm.seq =
    let
      val st = #st fr
      val ss = #ss st
      val pkg = #activePkg fr
      val ctxNode =
        case #contextItem fr of
          SOME (Xdm.Node n) => n
        | _ => fail ("XTDE3350", "Accumulator function requires a context node", NONE)
      val accDecl =
        let
          val matching =
            List.filter (fn a =>
              XmlName.equalExpanded (#name a, accQ) andalso
              (case #visibility a of
                 VisPrivate => #ownerPkg a = pkg
               | VisHidden => #ownerPkg a = pkg
               | _ => true)) (#accumulators ss)
          val sorted = stableSort (fn (a, b) =>
            let
              val aPriv = (#visibility a = VisPrivate orelse #visibility a = VisHidden) andalso #ownerPkg a = pkg
              val bPriv = (#visibility b = VisPrivate orelse #visibility b = VisHidden) andalso #ownerPkg b = pkg
            in
              if aPriv andalso not bPriv then LESS
              else if bPriv andalso not aPriv then GREATER
              else Int.compare (#importPrec b, #importPrec a)
            end) matching
        in
          case sorted of
            a :: _ => a
          | [] => fail ("XTDE3340", "Undefined accumulator '" ^ XmlName.qualifiedName accQ ^ "'", NONE)
        end
      val docRoot = Xdm.root ctxNode
      val tid = Xdm.treeId docRoot
      val qValue : XmlName.qname = {uri = NONE, localName = "value", prefix = NONE}

      fun buildAccTable () : acc_table =
        let
          val baseFrame : eval_frame = {
            st = st,
            contextItem = SOME (Xdm.Node docRoot),
            contextPos = 1,
            contextSize = 1,
            currentItem = SOME (Xdm.Node docRoot),
            localVars = [],
            tunnelParams = [],
            currentMode = #defaultMode ss,
            activePkg = #ownerPkg accDecl,
            origTemplate = NONE,
            origFunction = NONE,
            origGlobal = NONE,
            nextMatches = [],
            currentTemplatePrec = NONE,
            currentGroup = NONE,
            currentGroupingKey = NONE,
            currentMergeGroup = NONE,
            currentMergeKey = NONE,
            regexGroups = NONE,
            currentOutputUri = NONE,
            hideGlobals = false
          }
          val initVal = coerceIf (#asType accDecl, evalXPath (buildDynamicContext baseFrame, #initialValue accDecl))

          val beforeRef = ref (NodeMap.empty : Xdm.seq NodeMap.map)
          val afterRef = ref (NodeMap.empty : Xdm.seq NodeMap.map)

          fun pickRule (phase : acc_phase, n : Xdm.node, curVal : Xdm.seq) : acc_rule option =
            let
              val fastRules =
                List.filter (fn r =>
                  #phase r = phase andalso XsltPattern.canMatchItemFast (#matchPat r, Xdm.Node n)) (#rules accDecl)
            in
              if null fastRules then NONE
              else
                let
                  val rFrame = withLocalVar (qValue, curVal) (withFocus (SOME (Xdm.Node n), 1, 1, true) baseFrame)
                  val dcR = buildDynamicContext rFrame
                  val matched =
                    List.filter (fn r =>
                      XsltPattern.matchesWithSchemas (#schemas ss, dcR, #matchPat r, Xdm.Node n)) fastRules
                  val sorted = stableSort (fn (a, b) =>
                    case Real.compare (XsltPattern.defaultPriority (#matchPat b), XsltPattern.defaultPriority (#matchPat a)) of
                      EQUAL => Int.compare (#declOrder b, #declOrder a)
                    | ord => ord) matched
                in
                  case sorted of
                    r :: _ => SOME r
                  | [] => NONE
                end
            end

          fun runRule (r : acc_rule, n : Xdm.node, curVal : Xdm.seq) : Xdm.seq =
            let
              val rFrame = withLocalVar (qValue, curVal) (withFocus (SOME (Xdm.Node n), 1, 1, true) baseFrame)
              val res =
                case #select r of
                  SOME e => evalXPath (buildDynamicContext rFrame, e)
                | NONE => evalSeqCtor (rFrame, #body r)
            in
              coerceIf (#asType accDecl, res)
            end

          fun walk (n : Xdm.node, curVal : Xdm.seq) : Xdm.seq =
            let
              val () = tickStep st
              val valBefore =
                case pickRule (PhaseStart, n, curVal) of
                  SOME r => runRule (r, n, curVal)
                | NONE => curVal
              val () = beforeRef := NodeMap.insert (!beforeRef, n, valBefore)
              val valAfterKids =
                case Xdm.nodeKind n of
                  Xdm.DocumentNode => List.foldl (fn (c, v) => walk (c, v)) valBefore (Xdm.children n)
                | Xdm.ElementNode => List.foldl (fn (c, v) => walk (c, v)) valBefore (Xdm.children n)
                | _ => valBefore
              val valAfter =
                case pickRule (PhaseEnd, n, valAfterKids) of
                  SOME r => runRule (r, n, valAfterKids)
                | NONE => valAfterKids
              val () = afterRef := NodeMap.insert (!afterRef, n, valAfter)
            in
              valAfter
            end

          val _ = walk (docRoot, initVal)
          val tbl : acc_table = {beforeVals = !beforeRef, afterVals = !afterRef}
        in
          #accCache st := ((tid, #ownerPkg accDecl, accQ), tbl) :: !(#accCache st);
          tbl
        end

      val tbl =
        case List.find (fn ((t, oPkg, q), _) => t = tid andalso oPkg = #ownerPkg accDecl andalso XmlName.equalExpanded (q, accQ)) (!(#accCache st)) of
          SOME (_, t) => t
        | NONE => buildAccTable ()

      val valMap = if isBefore then #beforeVals tbl else #afterVals tbl
    in
      case NodeMap.find (valMap, ctxNode) of
        SOME v => v
      | NONE =>
          (* Attribute or detached node: return parent's accumulator-before *)
          (case Xdm.parent ctxNode of
             SOME p => Option.getOpt (NodeMap.find (#beforeVals tbl, p), Xdm.empty)
           | NONE => Xdm.empty)
    end

  (* ---- Sorting (<xsl:sort>) ---- *)

  and evalSortKeys (fr : eval_frame, sorts : sort_key list, items : Xdm.item list) : Xdm.item list =
    if null sorts orelse List.length items <= 1 then items
    else
      let
        val dcBase = buildDynamicContext fr
        val sz = List.length items

        (* Pre-evaluate sort specifiers (order, data-type, collation, case-order) *)
        val specs =
          List.map (fn sk =>
            let
              val ordStr = case #order sk of SOME a => trim (evalAvtStr (dcBase, a)) | NONE => "ascending"
              val desc =
                case ordStr of
                  "ascending" => false
                | "descending" => true
                | other => fail ("XTDE0030", "Invalid xsl:sort order='" ^ other ^ "'", NONE)
              val dtOpt = Option.map (fn a => trim (evalAvtStr (dcBase, a))) (#dataType sk)
              val isNum = (dtOpt = SOME "number")
              val caseOrdOpt = Option.map (fn a => trim (evalAvtStr (dcBase, a))) (#caseOrder sk)
              val collCmp =
                case #collation sk of
                  NONE => String.compare
                | SOME a =>
                    (XPathEval.compareWithCollation (trim (evalAvtStr (dcBase, a)))
                     handle ex => wrapXPathExn ex)
              fun cmpStr (s1, s2) =
                case caseOrdOpt of
                  NONE => collCmp (s1, s2)
                | SOME co =>
                    let
                      val l1 = Ascii.toLower s1
                      val l2 = Ascii.toLower s2
                    in
                      case String.compare (l1, l2) of
                        EQUAL =>
                          if co = "upper-first" then String.compare (s1, s2)
                          else String.compare (s2, s1)
                      | ord => ord
                    end
            in
              (sk, desc, isNum, dtOpt, cmpStr)
            end) sorts

        fun evalKeyForItem (it : Xdm.item, pos : int, (sk, _, isNum, dtOpt, _)) : XdmAtomic.atomic option =
          let
            val iFr = withFocus (SOME it, pos, sz, true) fr
            val iDc = buildDynamicContext iFr
            val rawSeq =
              case #select sk of
                SOME e => evalXPath (iDc, e)
              | NONE =>
                  if null (#body sk) then Xdm.singleton it
                  else evalSeqCtor (iFr, #body sk)
            val atomics = XPathEval.atomize rawSeq handle ex => wrapXPathExn ex
          in
            case atomics of
              [] => NONE
            | [a] =>
                if isNum then
                  (SOME (XdmAtomic.castBuiltin (a, XdmAtomic.Double))
                   handle XdmAtomic.CastError _ => NONE)
                else if dtOpt = SOME "text" then
                  SOME (mkStringAtomic (XdmAtomic.canonicalString a))
                else SOME a
            | _ =>
                let val joined = String.concatWith " " (List.map XdmAtomic.canonicalString atomics)
                in
                  if isNum then
                    (SOME (XdmAtomic.parseLexical (XdmAtomic.Double, joined))
                     handle XdmAtomic.CastError _ => NONE)
                  else SOME (mkStringAtomic joined)
                end
          end

        fun isNaNAtomic (a : XdmAtomic.atomic) : bool =
          case #value a of
            XdmAtomic.ADouble r => Real.isNan r
          | XdmAtomic.AFloat f => Real32.isNan f
          | _ => false

        fun compareKeyOpt ((_, desc, _, _, cmpStr), k1Opt, k2Opt) : order =
          let
            val rawOrd =
              case (k1Opt, k2Opt) of
                (NONE, NONE) => EQUAL
              | (NONE, SOME _) => LESS
              | (SOME _, NONE) => GREATER
              | (SOME a1, SOME a2) =>
                  if isNaNAtomic a1 andalso isNaNAtomic a2 then EQUAL
                  else if isNaNAtomic a1 then LESS
                  else if isNaNAtomic a2 then GREATER
                  else
                    case XdmAtomic.compareNumericExact (a1, a2) of
                      SOME ord => ord
                    | NONE =>
                        (if XPathEval.valueCompare cmpStr ("lt", a1, a2) then LESS
                         else if XPathEval.valueCompare cmpStr ("gt", a1, a2) then GREATER
                         else EQUAL)
                        handle XPath.XPathError _ =>
                          cmpStr (XdmAtomic.canonicalString a1, XdmAtomic.canonicalString a2)
          in
            if desc then
              (case rawOrd of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
            else rawOrd
          end

        val indexed =
          let
            fun build ([], _, acc) = List.rev acc
              | build (it :: rest, pos, acc) =
                  let val ks = List.map (fn sp => evalKeyForItem (it, pos, sp)) specs
                  in build (rest, pos + 1, (it, ks) :: acc) end
          in
            build (items, 1, [])
          end

        fun cmpPair ((_, ks1), (_, ks2)) =
          let
            fun loop ([], [], []) = EQUAL
              | loop (sp :: sps, a :: as', b :: bs') =
                  (case compareKeyOpt (sp, a, b) of
                     EQUAL => loop (sps, as', bs')
                   | ord => ord)
              | loop _ = EQUAL
          in
            loop (specs, ks1, ks2)
          end
      in
        List.map #1 (stableSort cmpPair indexed)
      end

  (* ---- Parameter Binding for Templates ---- *)

  and evalWithParamVal (fr : eval_frame, wp : with_param) : Xdm.seq =
    let
      val raw =
        case #select wp of
          SOME e => evalXPath (buildDynamicContext fr, e)
        | NONE =>
            if null (#body wp) then mkStringSeq ""
            else
              case #asType wp of
                SOME _ => evalSeqCtor (fr, #body wp)
              | NONE => Xdm.singleton (Xdm.Node (buildDocumentFromSeq (#baseUri (#ss (#st fr)), evalSeqCtor (fr, #body wp))))
    in
      coerceIf (#asType wp, raw)
    end

  and evalWithParams (fr : eval_frame, wps : with_param list)
                     : (XmlName.qname * Xdm.seq) list * (XmlName.qname * Xdm.seq) list =
    List.foldl (fn (wp, (nonTun, tun)) =>
      let val v = evalWithParamVal (fr, wp)
      in
        if #tunnel wp then (nonTun, putVar (#name wp, v, tun))
        else (putVar (#name wp, v, nonTun), tun)
      end
    ) ([], #tunnelParams fr) wps

  and bindTemplateParams (calleeFr : eval_frame,
                          params : param_decl list,
                          nonTunnel : (XmlName.qname * Xdm.seq) list,
                          tunnel : (XmlName.qname * Xdm.seq) list) : eval_frame =
    List.foldl (fn (p, frAcc) =>
      let
        val sourceList = if #tunnel p then tunnel else nonTunnel
        val supplied =
          case List.find (fn (q, _) => XmlName.equalExpanded (q, #name p)) sourceList of
            SOME (_, v) => SOME v
          | NONE => NONE
        val rawVal =
          case supplied of
            SOME v => v
          | NONE =>
              if #required p then
                fail ("XTDE0700", "Missing required template parameter $" ^ XmlName.qualifiedName (#name p), NONE)
              else
                (case #select p of
                   SOME e => evalXPath (buildDynamicContext frAcc, e)
                 | NONE =>
                     if null (#body p) then mkStringSeq ""
                     else
                       case #asType p of
                         SOME _ => evalSeqCtor (frAcc, #body p)
                       | NONE => Xdm.singleton (Xdm.Node (buildDocumentFromSeq (#baseUri (#ss (#st frAcc)), evalSeqCtor (frAcc, #body p)))))
        val coerced = coerceIf (#asType p, rawVal)
      in
        withLocalVar (#name p, coerced) frAcc
      end
    ) calleeFr params

  (* ---- Template Matching & Built-In Rules ---- *)

  and applyTemplatesToItem (fr : eval_frame,
                            item : Xdm.item,
                            pos : int,
                            sz : int,
                            mode : XmlName.qname,
                            nonTunnel : (XmlName.qname * Xdm.seq) list,
                            tunnel : (XmlName.qname * Xdm.seq) list,
                            maxPrecOpt : int option) : Xdm.seq =
    let
      val st = #st fr
      val () = tickStep st
      val ss = #ss st
      val effMode =
        if XmlName.equalExpanded (mode, modeCurrent) then #currentMode fr
        else if XmlName.equalExpanded (mode, modeDefault) then #defaultMode ss
        else mode
      val modeDecl = resolveModeDecl (ss, effMode)

      fun modeMatches (TemplateDecl t) =
        List.exists (fn m =>
          XmlName.equalExpanded (m, effMode) orelse XmlName.equalExpanded (m, modeAll)
        ) (#modes t)

      val fastCandidates =
        List.filter (fn (t as TemplateDecl tr) =>
          modeMatches t andalso
          (case maxPrecOpt of SOME mp => #importPrec tr < mp | NONE => true) andalso
          (case #matchPat tr of
             SOME pat => XsltPattern.canMatchItemFast (pat, item)
           | NONE => false)
        ) (#templates ss)
    in
      if null fastCandidates then
        runBuiltInRule (fr, item, pos, sz, effMode, #onNoMatch modeDecl, tunnel)
      else
        let
          val matchFrame = withFocus (SOME item, pos, sz, true) fr
          val matchDc = buildDynamicContext matchFrame
          val candidates =
            List.filter (fn TemplateDecl tr =>
              case #matchPat tr of
                SOME pat => (XsltPattern.matchesWithSchemas (#schemas ss, matchDc, pat, item) handle ex => wrapXPathExn ex)
              | NONE => false
            ) fastCandidates

          val ranked =
            stableSort (fn (TemplateDecl a, TemplateDecl b) =>
              case Int.compare (#importPrec b, #importPrec a) of
                EQUAL =>
                  (case Real.compare (#priority b, #priority a) of
                     EQUAL => Int.compare (#declOrder b, #declOrder a)
                   | ord => ord)
              | ord => ord) candidates
        in
          case ranked of
            [] => runBuiltInRule (fr, item, pos, sz, effMode, #onNoMatch modeDecl, tunnel)
          | (t1 as TemplateDecl r1) :: rest =>
              let
                val () =
                  case (#onMultipleMatch modeDecl, rest) of
                    (FailOnMultipleMatch, TemplateDecl r2 :: _) =>
                      if #importPrec r1 = #importPrec r2 andalso Real.== (#priority r1, #priority r2) then
                        fail ("XTDE0540", "Ambiguous rule match with on-multiple-match='fail'", NONE)
                      else ()
                  | _ => ()
              in
                invokeMatchedTemplate (st, t1, rest, item, pos, sz, effMode, nonTunnel, tunnel)
              end
        end
    end

  and invokeMatchedTemplate (st : runtime_state,
                             TemplateDecl t,
                             remaining : template_decl list,
                             item : Xdm.item,
                             pos : int,
                             sz : int,
                             effMode : XmlName.qname,
                             nonTunnel : (XmlName.qname * Xdm.seq) list,
                             tunnel : (XmlName.qname * Xdm.seq) list) : Xdm.seq =
    let
      val () = enterDepth st
      val raw =
        (let
           val baseFr : eval_frame = {
             st = st,
             contextItem = SOME item,
             contextPos = pos,
             contextSize = sz,
             currentItem = SOME item,
             localVars = [],
             tunnelParams = tunnel,
             currentMode = effMode,
             activePkg = #ownerPkg t,
             origTemplate = #original t,
             origFunction = NONE,
             origGlobal = NONE,
             nextMatches = remaining,
             currentTemplatePrec = SOME (#importPrec t),
             currentGroup = NONE,
             currentGroupingKey = NONE,
             currentMergeGroup = NONE,
             currentMergeKey = NONE,
             regexGroups = NONE,
             currentOutputUri = NONE,
             hideGlobals = false
           }
           val boundFr = bindTemplateParams (baseFr, #params t, nonTunnel, tunnel)
         in
           evalSeqCtor (boundFr, #body t)
         end)
        handle ex => (leaveDepth st; raise ex)
      val () = leaveDepth st
    in
      coerceIf (#asType t, raw)
    end

  and runBuiltInRule (fr : eval_frame,
                      item : Xdm.item,
                      pos : int,
                      sz : int,
                      effMode : XmlName.qname,
                      policy : on_no_match,
                      tunnel : (XmlName.qname * Xdm.seq) list) : Xdm.seq =
    let
      fun applyChildren (kids : Xdm.node list) : Xdm.seq =
        let
          val nSz = List.length kids
          fun loop ([], _) = Xdm.empty
            | loop (k :: ks, i) =
                Xdm.append (applyTemplatesToItem (fr, Xdm.Node k, i, nSz, effMode, [], tunnel, NONE), loop (ks, i + 1))
        in
          loop (kids, 1)
        end
    in
      case policy of
        FailOnNoMatch =>
          fail ("XTDE0555", "No matching template rule and on-no-match='fail'", NONE)

      | DeepSkip => Xdm.empty

      | ShallowSkip =>
          (case item of
             Xdm.Node n =>
               (case Xdm.nodeKind n of
                  Xdm.DocumentNode => applyChildren (Xdm.children n)
                | Xdm.ElementNode => applyChildren (Xdm.children n)
                | _ => Xdm.empty)
           | _ => Xdm.empty)

      | TextOnlyCopy =>
          (case item of
             Xdm.Node n =>
               (case Xdm.nodeKind n of
                  Xdm.DocumentNode => applyChildren (Xdm.children n)
                | Xdm.ElementNode => applyChildren (Xdm.children n)
                | Xdm.TextNode =>
                    let val s = Xdm.stringValue n
                    in if s = "" then Xdm.empty else Xdm.singleton (Xdm.Node (Xdm.makeText s)) end
                | Xdm.AttributeNode =>
                    let val s = Xdm.stringValue n
                    in if s = "" then Xdm.empty else Xdm.singleton (Xdm.Node (Xdm.makeText s)) end
                | _ => Xdm.empty)
           | Xdm.Atomic a =>
               let val s = XdmAtomic.canonicalString a
               in if s = "" then Xdm.empty else Xdm.singleton (Xdm.Node (Xdm.makeText s)) end
           | _ => Xdm.empty)

      | DeepCopy =>
          (case item of
             Xdm.Node n => Xdm.singleton (Xdm.Node (Xdm.copySubtree n))
           | _ => Xdm.singleton item)

      | ShallowCopy =>
          (case item of
             Xdm.Node n =>
               (case Xdm.nodeKind n of
                  Xdm.DocumentNode =>
                    Xdm.singleton (Xdm.Node (buildDocumentFromSeq (Xdm.baseUri n, applyChildren (Xdm.children n))))
                | Xdm.ElementNode =>
                    let
                      val elQ = valOf (Xdm.nodeName n)
                      val attrItems = Xdm.toList (applyChildren (Xdm.attributes n))
                      val childItems = Xdm.toList (applyChildren (Xdm.children n))
                      val (rawAttrs, rawNss, kids) = buildComplexContent (attrItems @ childItems, [], Xdm.namespaces n, true)
                      val (attrs, nss) = fixupElementAttrsAndNs (elQ, rawAttrs, rawNss)
                    in
                      Xdm.singleton (Xdm.Node (Xdm.makeElement {
                        name = elQ,
                        attributes = attrs,
                        namespaces = nss,
                        children = kids,
                        baseUri = Xdm.baseUri n
                      }))
                    end
                | _ => Xdm.singleton (Xdm.Node (Xdm.copySubtree n)))
           | _ => Xdm.singleton item)
    end

  (* ---- Sequence Constructor Evaluator ---- *)

  and evalSeqCtor (fr : eval_frame, instrs : instr list) : Xdm.seq =
    let
      val hasOnEmptyOrNon =
        List.exists (fn IOnEmpty _ => true | IOnNonEmpty _ => true | _ => false) instrs
    in
      if not hasOnEmptyOrNon then
        evalSeqSimple (fr, instrs)
      else
        evalSeqWithOnEmpty (fr, instrs)
    end

  and evalSeqSimple (fr : eval_frame, instrs : instr list) : Xdm.seq =
    case instrs of
      [] => Xdm.empty
    | IVar {name, select, body, asType, valSpec} :: rest =>
        let
          val v = evalVarBinding (fr, select, body, asType, valSpec)
        in
          evalSeqSimple (withLocalVar (name, v) fr, rest)
        end
    | i :: rest =>
        let
          val v1 = evalInstr (fr, i)
        in
          let
            val v2 = evalSeqSimple (fr, rest)
          in
            Xdm.append (v1, v2)
          end
          handle IterSignal (partial, sigVal) =>
            raise IterSignal (Xdm.append (v1, partial), sigVal)
        end

  and evalSeqWithOnEmpty (fr : eval_frame, instrs : instr list) : Xdm.seq =
    let
      datatype slot =
          SlotVal of Xdm.seq
        | SlotOnEmpty of eval_frame * xp_expr option * instr list
        | SlotOnNonEmpty of eval_frame * xp_expr option * instr list

      fun pass1 (curFr, [], accSlots, anyNonEmpty) = (List.rev accSlots, anyNonEmpty)
        | pass1 (curFr, IVar {name, select, body, asType, valSpec} :: rest, accSlots, anyNonEmpty) =
            let val v = evalVarBinding (curFr, select, body, asType, valSpec)
            in pass1 (withLocalVar (name, v) curFr, rest, accSlots, anyNonEmpty) end
        | pass1 (curFr, IOnEmpty {select, body} :: rest, accSlots, anyNonEmpty) =
            pass1 (curFr, rest, SlotOnEmpty (curFr, select, body) :: accSlots, anyNonEmpty)
        | pass1 (curFr, IOnNonEmpty {select, body} :: rest, accSlots, anyNonEmpty) =
            pass1 (curFr, rest, SlotOnNonEmpty (curFr, select, body) :: accSlots, anyNonEmpty)
        | pass1 (curFr, i :: rest, accSlots, anyNonEmpty) =
            let
              val v = evalInstr (curFr, i)
              val populated = List.exists (fn it => not (isDeemedEmptyItem it)) (Xdm.toList v)
            in
              pass1 (curFr, rest, SlotVal v :: accSlots, anyNonEmpty orelse populated)
            end

      val (slots, anyNonEmpty) = pass1 (fr, instrs, [], false)

      fun renderSlot (SlotVal s) = s
        | renderSlot (SlotOnEmpty (f, selOpt, body)) =
            if anyNonEmpty then Xdm.empty
            else
              (case selOpt of
                 SOME e => evalXPath (buildDynamicContext f, e)
               | NONE => evalSeqCtor (f, body))
        | renderSlot (SlotOnNonEmpty (f, selOpt, body)) =
            if not anyNonEmpty then Xdm.empty
            else
              (case selOpt of
                 SOME e => evalXPath (buildDynamicContext f, e)
               | NONE => evalSeqCtor (f, body))
    in
      List.foldr (fn (sl, acc) => Xdm.append (renderSlot sl, acc)) Xdm.empty slots
    end

  and evalVarBinding (fr : eval_frame,
                      select : xp_expr option,
                      body : instr list,
                      asType : XPathEval.sequence_type option,
                      valSpec : val_spec) : Xdm.seq =
    let
      val ss = #ss (#st fr)
      val raw =
        case select of
          SOME e => evalXPath (buildDynamicContext fr, e)
        | NONE =>
            if null body then
              (case asType of SOME _ => Xdm.empty | NONE => mkStringSeq "")
            else
              case asType of
                SOME _ => evalSeqCtor (fr, body)
              | NONE =>
                  let
                    val docN = buildDocumentFromSeq (#baseUri ss, evalSeqCtor (fr, body))
                    val validated =
                      if Option.isSome (#validation valSpec) orelse Option.isSome (#typeName valSpec) then
                        applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, docN)
                      else docN
                  in
                    Xdm.singleton (Xdm.Node validated)
                  end
    in
      coerceIf (asType, raw)
    end

  and evalAttrSets (fr : eval_frame, names : XmlName.qname list, visited : XmlName.qname list) : Xdm.item list =
    List.concat (List.map (fn nm =>
      if List.exists (fn v => XmlName.equalExpanded (v, nm)) visited then
        fail ("XTSE0720", "Circular xsl:attribute-set '" ^ XmlName.qualifiedName nm ^ "'", NONE)
      else
        let val decls = resolveAttrSetDecls (fr, nm)
        in
          List.concat (List.map (fn AttrSetDecl a =>
            evalAttrSets (fr, #useSets a, nm :: visited) @ Xdm.toList (evalSeqCtor (fr, #body a))
          ) decls)
        end
    ) names)

  and resolveDynamicQName (nameStr : string,
                           nsOpt : string option,
                           nsCtx : (string * string) list,
                           defaultNs : string option,
                           isAttr : bool) : XmlName.qname =
    let
      val trimmed = trim nameStr
      val badNameCode = if isAttr then "XTDE0850" else "XTDE0820"
      val badNsCode = if isAttr then "XTDE0865" else "XTDE0835"
      val unboundCode = if isAttr then "XTDE0860" else "XTDE0830"
      val q =
        case XmlName.splitQName trimmed of
          NONE => fail (badNameCode, "Invalid dynamic QName '" ^ trimmed ^ "'", NONE)
        | SOME (NONE, loc) =>
            let
              val uriOpt =
                case nsOpt of
                  SOME "" => NONE
                | SOME u => SOME u
                | NONE => if isAttr then NONE else defaultNs
            in
              {uri = uriOpt, localName = loc, prefix = NONE}
            end
        | SOME (SOME p, loc) =>
            let
              val () =
                if p = "xmlns" then
                  fail (if isAttr then "XTDE0855" else "XTDE0820",
                    "Invalid dynamic QName '" ^ trimmed ^ "' (xmlns prefix is reserved)", NONE)
                else ()
              val uriOpt =
                case nsOpt of
                  SOME "" => fail (badNsCode, "Prefixed QName '" ^ trimmed ^ "' cannot have empty namespace", NONE)
                | SOME u => SOME u
                | NONE =>
                    (case XsltCompile.resolvePrefix (nsCtx, p) of
                       SOME u => SOME u
                     | NONE => fail (unboundCode, "Undeclared prefix '" ^ p ^ "' in dynamic QName", NONE))
            in
              {uri = uriOpt, localName = loc, prefix = SOME p}
            end
      val () =
        if isAttr then
          if (#prefix q = NONE andalso #localName q = "xmlns") orelse
             #prefix q = SOME "xmlns" orelse
             #uri q = SOME XmlName.xmlnsNamespace then
            fail ("XTDE0855", "Invalid attribute name '" ^ trimmed ^ "' (xmlns is reserved)", NONE)
          else if (#prefix q = SOME "xml") <> (#uri q = SOME xmlNs) then
            fail ("XTDE0865", "Inconsistent 'xml' prefix/namespace binding on attribute '" ^ trimmed ^ "'", NONE)
          else ()
        else
          if #prefix q = SOME "xmlns" orelse #uri q = SOME XmlName.xmlnsNamespace then
            fail ("XTDE0820", "Invalid element name '" ^ trimmed ^ "' (xmlns is reserved)", NONE)
          else if (#prefix q = SOME "xml") <> (#uri q = SOME xmlNs) then
            fail ("XTDE0835", "Inconsistent 'xml' prefix/namespace binding on element '" ^ trimmed ^ "'", NONE)
          else ()
    in
      q
    end

  and evalInstr (fr : eval_frame, instr : instr) : Xdm.seq =
    let
      val () = tickStep (#st fr)
    in
    case instr of
      ISpanned (inner, _) => evalInstr (fr, inner)

    | IText {text, ...} =>
        if text = "" then Xdm.empty
        else Xdm.singleton (Xdm.Node (Xdm.makeText text))

    | ITvt avt =>
        (XsltAvt.evalTvt (buildDynamicContext fr, avt) handle ex => wrapXPathExn ex)

    | IValueOf {select, body, separator, ...} =>
        let
          val dc = buildDynamicContext fr
          val (items, defaultSep) =
            case select of
              SOME e => (Xdm.toList (evalXPath (dc, e)), " ")
            | NONE => (Xdm.toList (evalSeqCtor (fr, body)), "")
          val sep =
            case separator of
              SOME a => evalAvtStr (dc, a)
            | NONE => defaultSep
          val txt = simpleContent (items, sep)
        in
          if txt = "" then Xdm.empty
          else Xdm.singleton (Xdm.Node (Xdm.makeText txt))
        end

    | ISequence {select, body} =>
        (case select of
           SOME e => evalXPath (buildDynamicContext fr, e)
         | NONE => evalSeqCtor (fr, body))

    | ILiteralElem {name, namespaces, attrs, useAttrSets, valSpec, body} =>
        let
          val ss = #ss (#st fr)
          val dc = buildDynamicContext fr
          val setItems = evalAttrSets (fr, useAttrSets, [])
          val evaledAttrs =
            List.map (fn (aq, avt) =>
              Xdm.Node (Xdm.makeAttribute {name = aq, value = evalAvtStr (dc, avt)})
            ) attrs
          val bodyItems = Xdm.toList (evalSeqCtor (fr, body))
          val (rawAttrs, rawNs, kids) =
            buildComplexContent (setItems @ evaledAttrs @ bodyItems, [], namespaces, true)
          val (finalAttrs, finalNs) = fixupElementAttrsAndNs (name, rawAttrs, rawNs)
          val elNode = Xdm.makeElement {
            name = name,
            attributes = finalAttrs,
            namespaces = finalNs,
            children = kids,
            baseUri = #baseUri ss
          }
          val validated = applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, elNode)
        in
          Xdm.singleton (Xdm.Node validated)
        end

    | IElement {name, namespace, useAttrSets, valSpec, body, nsContext, defaultNs} =>
        let
          val ss = #ss (#st fr)
          val dc = buildDynamicContext fr
          val nmStr = evalAvtStr (dc, name)
          val nsOpt = Option.map (fn a => evalAvtStr (dc, a)) namespace
          val q = resolveDynamicQName (nmStr, nsOpt, nsContext, defaultNs, false)
          val setItems = evalAttrSets (fr, useAttrSets, [])
          val bodyItems = Xdm.toList (evalSeqCtor (fr, body))
          val (rawAttrs, rawNs, kids) = buildComplexContent (setItems @ bodyItems, [], [], true)
          val (finalAttrs, finalNs) = fixupElementAttrsAndNs (q, rawAttrs, rawNs)
          val elNode = Xdm.makeElement {
            name = q,
            attributes = finalAttrs,
            namespaces = finalNs,
            children = kids,
            baseUri = #baseUri ss
          }
          val validated = applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, elNode)
        in
          Xdm.singleton (Xdm.Node validated)
        end

    | IAttribute {name, namespace, select, body, separator, valSpec, nsContext} =>
        let
          val ss = #ss (#st fr)
          val dc = buildDynamicContext fr
          val nmStr = evalAvtStr (dc, name)
          val nsOpt = Option.map (fn a => evalAvtStr (dc, a)) namespace
          val q = resolveDynamicQName (nmStr, nsOpt, nsContext, NONE, true)
          val (items, defSep) =
            case select of
              SOME e => (Xdm.toList (evalXPath (dc, e)), " ")
            | NONE => (Xdm.toList (evalSeqCtor (fr, body)), "")
          val sep = case separator of SOME a => evalAvtStr (dc, a) | NONE => defSep
          val v = simpleContent (items, sep)
          val attrNode = Xdm.makeAttribute {name = q, value = v}
          val validated = applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, attrNode)
        in
          Xdm.singleton (Xdm.Node validated)
        end

    | INamespace {name, select, body} =>
        let
          val dc = buildDynamicContext fr
          val pref = trim (evalAvtStr (dc, name))
          val items =
            case select of
              SOME e => Xdm.toList (evalXPath (dc, e))
            | NONE => Xdm.toList (evalSeqCtor (fr, body))
          val uri = trim (simpleContent (items, ""))
          val () =
            if pref = "xmlns" orelse (pref <> "" andalso not (XmlName.isNCName pref)) then
              fail ("XTDE0920", "Invalid xsl:namespace prefix '" ^ pref ^ "'", NONE)
            else if uri = "" then
              fail ("XTDE0930", "xsl:namespace URI cannot be empty", NONE)
            else if uri = XmlName.xmlnsNamespace then
              fail ("XTDE0905", "xsl:namespace URI cannot be the xmlns namespace", NONE)
            else if (pref = "xml") <> (uri = xmlNs) then
              fail ("XTDE0925", "Inconsistent 'xml' prefix/URI in xsl:namespace", NONE)
            else ()
          val pOpt = if pref = "" then NONE else SOME pref
        in
          Xdm.singleton (Xdm.Node (Xdm.makeNamespace {prefix = pOpt, uri = uri}))
        end

    | IComment {select, body} =>
        let
          val dc = buildDynamicContext fr
          val items =
            case select of
              SOME e => Xdm.toList (evalXPath (dc, e))
            | NONE => Xdm.toList (evalSeqCtor (fr, body))
          val txt = simpleContent (items, case select of SOME _ => " " | NONE => "")
          val () =
            if String.isSubstring "--" txt orelse
               (size txt > 0 andalso String.sub (txt, size txt - 1) = #"-") orelse
               hasForbiddenXmlChar txt then
              fail ("XTDE0950", "Invalid XML comment content (contains '--', ends with '-', or invalid XML char)", NONE)
            else ()
        in
          Xdm.singleton (Xdm.Node (Xdm.makeComment txt))
        end

    | IPI {name, select, body} =>
        let
          val dc = buildDynamicContext fr
          val target = trim (evalAvtStr (dc, name))
          val () =
            if not (XmlName.isNCName target) orelse Ascii.eqIgnoreCase (target, "xml") then
              fail ("XTDE0890", "Invalid processing instruction target '" ^ target ^ "'", NONE)
            else ()
          val items =
            case select of
              SOME e => Xdm.toList (evalXPath (dc, e))
            | NONE => Xdm.toList (evalSeqCtor (fr, body))
          val raw = simpleContent (items, case select of SOME _ => " " | NONE => "")
          val data = Ascii.trimLeft raw
          val () =
            if String.isSubstring "?>" data orelse hasForbiddenXmlChar data then
              fail ("XTDE0960", "Invalid processing instruction content (contains '?>' or invalid XML char)", NONE)
            else ()
        in
          Xdm.singleton (Xdm.Node (Xdm.makePI {target = target, data = data}))
        end

    | IDocument {valSpec, body} =>
        let
          val ss = #ss (#st fr)
          val docN = buildDocumentFromSeq (#baseUri ss, evalSeqCtor (fr, body))
        in
          Xdm.singleton (Xdm.Node (applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, docN)))
        end

    | ICopy {select, copyNamespaces, useAttrSets, valSpec, body} =>
        let
          val ss = #ss (#st fr)
          val dc = buildDynamicContext fr
          val targetOpt =
            case select of
              SOME e =>
                (case Xdm.toList (evalXPath (dc, e)) of
                   [] => NONE
                 | [it] => SOME it
                 | _ => fail ("XTTE3180", "xsl:copy select must evaluate to at most one item", NONE))
            | NONE => #contextItem fr
        in
          case targetOpt of
            NONE => Xdm.empty
          | SOME (Xdm.Node n) =>
              (case Xdm.nodeKind n of
                 Xdm.DocumentNode =>
                   let val d = buildDocumentFromSeq (Xdm.baseUri n, evalSeqCtor (fr, body))
                   in Xdm.singleton (Xdm.Node (applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, d))) end
               | Xdm.ElementNode =>
                   let
                     val elQ = valOf (Xdm.nodeName n)
                     val initNs = if copyNamespaces then Xdm.namespaces n else []
                     val setItems = evalAttrSets (fr, useAttrSets, [])
                     val bodyItems = Xdm.toList (evalSeqCtor (fr, body))
                     val (rawAttrs, rawNss, kids) = buildComplexContent (setItems @ bodyItems, [], initNs, true)
                     val (attrs, nss) = fixupElementAttrsAndNs (elQ, rawAttrs, rawNss)
                     val elN = Xdm.makeElement {
                       name = elQ,
                       attributes = attrs,
                       namespaces = nss,
                       children = kids,
                       baseUri = Xdm.baseUri n
                     }
                   in
                     Xdm.singleton (Xdm.Node (applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, elN)))
                   end
               | _ => Xdm.singleton (Xdm.Node (applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, Xdm.copySubtree n))))
          | SOME other => Xdm.singleton other
        end

    | ICopyOf {select, valSpec, ...} =>
        let
          val ss = #ss (#st fr)
          val items = Xdm.toList (evalXPath (buildDynamicContext fr, select))
          val copied =
            List.map (fn Xdm.Node n =>
              let val cp = Xdm.copySubtree n
              in
                if Option.isSome (#validation valSpec) orelse Option.isSome (#typeName valSpec) then
                  Xdm.Node (applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, cp))
                else Xdm.Node cp
              end
            | other => other) items
        in
          Xdm.fromList copied
        end

    | IMap body =>
        let
          val items = Xdm.toList (evalSeqCtor (fr, body))
          fun mergeMap (it, accMap) =
            case it of
              Xdm.Map m =>
                List.foldl (fn ((k, v), acc) =>
                  if Xdm.mapContains (acc, k) then
                    fail ("XTDE3365", "Duplicate key in xsl:map: '" ^ XdmAtomic.canonicalString k ^ "'", NONE)
                  else Xdm.mapPut (acc, k, v)
                ) accMap (Xdm.mapEntries m)
            | _ => fail ("XTTE3375", "xsl:map body must produce only map items", NONE)
        in
          Xdm.singleton (Xdm.Map (List.foldl mergeMap Xdm.mapEmpty items))
        end

    | IMapEntry {key, select, body} =>
        let
          val dc = buildDynamicContext fr
          val k =
            case (XPathEval.atomize (evalXPath (dc, key)) handle ex => wrapXPathExn ex) of
              [a] => a
            | _ => fail ("XPTY0004", "xsl:map-entry key must evaluate to a single atomic value", NONE)
          val v =
            case select of
              SOME e => evalXPath (dc, e)
            | NONE => evalSeqCtor (fr, body)
        in
          Xdm.singleton (Xdm.Map (Xdm.mapPut (Xdm.mapEmpty, k, v)))
        end

    | IApplyTemplates {select, mode, sorts, params} =>
        let
          val dc = buildDynamicContext fr
          val rawItems =
            case select of
              SOME e => Xdm.toList (evalXPath (dc, e))
            | NONE =>
                (case #contextItem fr of
                   SOME (Xdm.Node n) => List.map Xdm.Node (Xdm.children n)
                 | _ => fail ("XTTE0520", "xsl:apply-templates without select requires a context node", NONE))
          val orderedItems = evalSortKeys (fr, sorts, rawItems)
          val (nonTun, tun) = evalWithParams (fr, params)
          val targetMode = Option.getOpt (mode, #defaultMode (#ss (#st fr)))
          val sz = List.length orderedItems
          fun loop ([], _) = Xdm.empty
            | loop (it :: rest, pos) =
                Xdm.append (applyTemplatesToItem (fr, it, pos, sz, targetMode, nonTun, tun, NONE),
                            loop (rest, pos + 1))
        in
          loop (orderedItems, 1)
        end

    | ICallTemplate {name, params} =>
        let
          val st = #st fr
          val TemplateDecl t = resolveNamedTemplate (fr, name)
          val (nonTun, tun) = evalWithParams (fr, params)
          val () = enterDepth st
          val raw =
            (let
               val calleeBase : eval_frame = {
                 st = st,
                 contextItem = #contextItem fr,
                 contextPos = #contextPos fr,
                 contextSize = #contextSize fr,
                 currentItem = #currentItem fr,
                 localVars = [],
                 tunnelParams = tun,
                 currentMode = #currentMode fr,
                 activePkg = #ownerPkg t,
                 origTemplate = #original t,
                 origFunction = NONE,
                 origGlobal = NONE,
                 nextMatches = #nextMatches fr,
                 currentTemplatePrec = #currentTemplatePrec fr,
                 currentGroup = #currentGroup fr,
                 currentGroupingKey = #currentGroupingKey fr,
                 currentMergeGroup = #currentMergeGroup fr,
                 currentMergeKey = #currentMergeKey fr,
                 regexGroups = #regexGroups fr,
                 currentOutputUri = #currentOutputUri fr,
                 hideGlobals = false
               }
               val boundFr = bindTemplateParams (calleeBase, #params t, nonTun, tun)
             in
               evalSeqCtor (boundFr, #body t)
             end)
            handle ex => (leaveDepth st; raise ex)
          val () = leaveDepth st
        in
          coerceIf (#asType t, raw)
        end

    | INextMatch {params} =>
        let
          val (nonTun, tun) = evalWithParams (fr, params)
          val it =
            case #contextItem fr of
              SOME x => x
            | NONE => fail ("XTDE0560", "xsl:next-match requires a current template rule", NONE)
        in
          case #nextMatches fr of
            t :: rest =>
              invokeMatchedTemplate (#st fr, t, rest, it, #contextPos fr, #contextSize fr, #currentMode fr, nonTun, tun)
          | [] =>
              let val md = resolveModeDecl (#ss (#st fr), #currentMode fr)
              in runBuiltInRule (fr, it, #contextPos fr, #contextSize fr, #currentMode fr, #onNoMatch md, tun) end
        end

    | IApplyImports {params} =>
        let
          val (nonTun, tun) = evalWithParams (fr, params)
          val it =
            case #contextItem fr of
              SOME x => x
            | NONE => fail ("XTDE0560", "xsl:apply-imports requires a current template rule", NONE)
          val curPrec =
            case #currentTemplatePrec fr of
              SOME p => p
            | NONE => fail ("XTDE0560", "xsl:apply-imports requires an active template", NONE)
        in
          applyTemplatesToItem (fr, it, #contextPos fr, #contextSize fr, #currentMode fr, nonTun, tun, SOME curPrec)
        end

    | IForEach {select, sorts, body} =>
        let
          val rawItems = Xdm.toList (evalXPath (buildDynamicContext fr, select))
          val ordered = evalSortKeys (fr, sorts, rawItems)
          val sz = List.length ordered
          fun loop ([], _) = Xdm.empty
            | loop (it :: rest, pos) =
                let
                  val () = tickStep (#st fr)
                  val iFr = withFocus (SOME it, pos, sz, true) fr
                in Xdm.append (evalSeqCtor (iFr, body), loop (rest, pos + 1)) end
        in
          loop (ordered, 1)
        end

    | IForEachGroup {select, kind, sorts, body} =>
        evalForEachGroup (fr, select, kind, sorts, body)

    | IIterate {select, params, body, onCompletion} =>
        evalIterate (fr, select, params, body, onCompletion)

    | INextIteration {params} =>
        let
          val updates = List.map (fn wp => (#name wp, evalWithParamVal (fr, wp))) params
        in
          raise IterSignal (Xdm.empty, SigNext updates)
        end

    | IBreak {select, body} =>
        let
          val brkVal =
            case select of
              SOME e => evalXPath (buildDynamicContext fr, e)
            | NONE => evalSeqCtor (fr, body)
        in
          raise IterSignal (Xdm.empty, SigBreak brkVal)
        end

    | IMerge {sources, action} =>
        evalMerge (fr, sources, action)

    | IIf {test, body} =>
        if evalEbv (buildDynamicContext fr, test) then evalSeqCtor (fr, body)
        else Xdm.empty

    | IChoose {whens, otherwise} =>
        let
          fun pick [] =
                (case otherwise of SOME b => evalSeqCtor (fr, b) | NONE => Xdm.empty)
            | pick ((t, b) :: rest) =
                if evalEbv (buildDynamicContext fr, t) then evalSeqCtor (fr, b)
                else pick rest
        in
          pick whens
        end

    | IWherePopulated body =>
        let
          val items = Xdm.toList (evalSeqCtor (fr, body))
          val kept = List.filter (fn it => not (isDeemedEmptyItem it)) items
        in
          Xdm.fromList kept
        end

    | IOnEmpty _ => Xdm.empty
    | IOnNonEmpty _ => Xdm.empty

    | ITry {select, body, catches, rollbackOutput} =>
        let
          val savedSecondary = !(#secondaryDocs (#st fr))
          fun tryRun () =
            case select of
              SOME e => evalXPath (buildDynamicContext fr, e)
            | NONE => evalSeqCtor (fr, body)
          fun handleErr (errCode : XmlName.qname, errMsg : string, errVal : Xdm.seq) =
            let
              val () = if rollbackOutput then #secondaryDocs (#st fr) := savedSecondary else ()
              fun findCatch [] = NONE
                | findCatch ((c : catch_clause) :: rest) =
                    if List.exists (fn nt => matchNameTest (nt, errCode)) (#errors c) then SOME c
                    else findCatch rest
            in
              case findCatch catches of
                NONE => raise XsltError {code = errCode, message = errMsg, span = NONE}
              | SOME c =>
                  let
                    val qCode = {uri = SOME errNs, localName = "code", prefix = SOME "err"}
                    val qDesc = {uri = SOME errNs, localName = "description", prefix = SOME "err"}
                    val qVal = {uri = SOME errNs, localName = "value", prefix = SOME "err"}
                    val cFr =
                      withLocalVar (qVal, errVal)
                        (withLocalVar (qDesc, mkStringSeq errMsg)
                          (withLocalVar (qCode, mkQNameSeq errCode) fr))
                  in
                    case #select c of
                      SOME e => evalXPath (buildDynamicContext cFr, e)
                    | NONE => evalSeqCtor (cFr, #body c)
                  end
            end
        in
          tryRun ()
          handle XsltError {code, message, ...} => handleErr (code, message, Xdm.empty)
               | XPath.XPathError {code, message, ...} => handleErr (code, message, Xdm.empty)
               | XdmAtomic.CastError {code, message} => handleErr (XPath.errorQName code, message, Xdm.empty)
               | Regex.RegexError {code, message, ...} => handleErr (XPath.errorQName code, message, Xdm.empty)
        end

    | IVar _ => Xdm.empty (* handled in evalSeqSimple/evalSeqWithOnEmpty *)

    | INumber {value, select, level, count, from, format, groupingSep, groupingSize, ...} =>
        let
          val dc = buildDynamicContext fr
          val nums =
            case value of
              SOME ve =>
                let
                  val atomics = XPathEval.atomize (evalXPath (dc, ve)) handle ex => wrapXPathExn ex
                  fun realToNonNegIntInf (r : real) : IntInf.int =
                    if not (Real.isFinite r) then
                      fail ("XTDE0980", "xsl:number value cannot be NaN or infinite", NONE)
                    else
                      case XdmDecimal.fromReal r of
                        NONE => fail ("XTDE0980", "xsl:number value is not a finite number", NONE)
                      | SOME d =>
                          let val iv = XdmDecimal.toIntInfTrunc (XdmDecimal.round (d, 0))
                          in
                            if IntInf.< (iv, IntInf.fromInt 0) then
                              fail ("XTDE0980", "xsl:number value cannot be negative", NONE)
                            else iv
                          end
                  fun toIntInf a =
                    case #value a of
                      XdmAtomic.AInteger iv =>
                        if IntInf.< (iv, IntInf.fromInt 0) then
                          fail ("XTDE0980", "xsl:number value cannot be negative", NONE)
                        else iv
                    | XdmAtomic.ADecimal d =>
                        let val iv = XdmDecimal.toIntInfTrunc (XdmDecimal.round (d, 0))
                        in
                          if IntInf.< (iv, IntInf.fromInt 0) then
                            fail ("XTDE0980", "xsl:number value cannot be negative", NONE)
                          else iv
                        end
                    | XdmAtomic.ADouble r => realToNonNegIntInf r
                    | XdmAtomic.AFloat f => realToNonNegIntInf (Real32.toLarge f)
                    | _ =>
                        (case #value (XdmAtomic.castBuiltin (a, XdmAtomic.Double)) of
                           XdmAtomic.ADouble r => realToNonNegIntInf r
                         | _ => fail ("XTDE0980", "xsl:number value must be numeric", NONE))
                        handle XdmAtomic.CastError {message, ...} => fail ("XTDE0980", message, NONE)
                in
                  List.map toIntInf atomics
                end
            | NONE =>
                let
                  val targetNode =
                    case select of
                      SOME se =>
                        (case Xdm.toList (evalXPath (dc, se)) of
                           [Xdm.Node n] => n
                         | _ => fail ("XTTE0990", "xsl:number select must evaluate to a single node", NONE))
                    | NONE =>
                        (case #contextItem fr of
                           SOME (Xdm.Node n) => n
                         | _ => fail ("XTTE0990", "xsl:number requires a context node", NONE))
                in
                  XsltNumber.computeNumbers (#schemas (#ss (#st fr)), dc, targetNode, level, count, from)
                end
          val fmtOpt = Option.map (fn a => evalAvtStr (dc, a)) format
          val sepOpt = Option.map (fn a => evalAvtStr (dc, a)) groupingSep
          val sizeOpt =
            Option.mapPartial (fn a => Int.fromString (trim (evalAvtStr (dc, a)))) groupingSize
          val txt = XsltNumber.formatNumbers (nums, fmtOpt, sepOpt, sizeOpt)
        in
          Xdm.singleton (Xdm.Node (Xdm.makeText txt))
        end

    | IAnalyzeString {select, regex, flags, matching, nonMatching} =>
        let
          val dc = buildDynamicContext fr
          val input = XsltAvt.seqToSimpleString (evalXPath (dc, select))
          val patStr = evalAvtStr (dc, regex)
          val flagStr = case flags of SOME a => trim (evalAvtStr (dc, a)) | NONE => ""
          fun parseFlags s =
            List.foldl (fn (c, fl : Regex.flags) =>
              case c of
                #"s" => {dotAll = true, multiLine = #multiLine fl, caseInsensitive = #caseInsensitive fl, ignoreWhitespace = #ignoreWhitespace fl, literal = #literal fl}
              | #"m" => {dotAll = #dotAll fl, multiLine = true, caseInsensitive = #caseInsensitive fl, ignoreWhitespace = #ignoreWhitespace fl, literal = #literal fl}
              | #"i" => {dotAll = #dotAll fl, multiLine = #multiLine fl, caseInsensitive = true, ignoreWhitespace = #ignoreWhitespace fl, literal = #literal fl}
              | #"x" => {dotAll = #dotAll fl, multiLine = #multiLine fl, caseInsensitive = #caseInsensitive fl, ignoreWhitespace = true, literal = #literal fl}
              | #"q" => {dotAll = #dotAll fl, multiLine = #multiLine fl, caseInsensitive = #caseInsensitive fl, ignoreWhitespace = #ignoreWhitespace fl, literal = true}
              | _ => fail ("XTDE1145", "Invalid xsl:analyze-string regex flag '" ^ str c ^ "'", NONE)
            ) Regex.defaultFlags (String.explode s)
          val re =
            Regex.compile {dialect = Regex.XPath3_1, flags = parseFlags flagStr, maxSteps = #maxRegexSteps (XPath.limitsOf dc)} patStr
            handle Regex.RegexError {code, message, ...} => fail (code, message, NONE)
          val parts =
            Regex.analyze (re, input)
            handle Regex.RegexError {code, message, ...} =>
              fail (if code = "FORX0003" then "XTDE1150" else code, message, NONE)
          val sz = List.length parts
          fun runPart (part, pos) =
            case part of
              Regex.Match {text, groups} =>
                (case matching of
                   NONE => Xdm.empty
                 | SOME b =>
                     let
                       val gFr : eval_frame = {
                         st = #st fr,
                         contextItem = SOME (Xdm.Atomic (mkStringAtomic text)),
                         contextPos = pos,
                         contextSize = sz,
                         currentItem = SOME (Xdm.Atomic (mkStringAtomic text)),
                         localVars = #localVars fr,
                         tunnelParams = #tunnelParams fr,
                         currentMode = #currentMode fr,
                         activePkg = #activePkg fr,
                         origTemplate = #origTemplate fr,
                         origFunction = #origFunction fr,
                         origGlobal = #origGlobal fr,
                         nextMatches = #nextMatches fr,
                         currentTemplatePrec = #currentTemplatePrec fr,
                         currentGroup = #currentGroup fr,
                         currentGroupingKey = #currentGroupingKey fr,
                         currentMergeGroup = #currentMergeGroup fr,
                         currentMergeKey = #currentMergeKey fr,
                         regexGroups = SOME ((0, text) :: groups),
                         currentOutputUri = #currentOutputUri fr,
                         hideGlobals = #hideGlobals fr
                       }
                     in evalSeqCtor (gFr, b) end)
            | Regex.NonMatch text =>
                (case nonMatching of
                   NONE => Xdm.empty
                 | SOME b =>
                     let
                       val gFr : eval_frame = {
                         st = #st fr,
                         contextItem = SOME (Xdm.Atomic (mkStringAtomic text)),
                         contextPos = pos,
                         contextSize = sz,
                         currentItem = SOME (Xdm.Atomic (mkStringAtomic text)),
                         localVars = #localVars fr,
                         tunnelParams = #tunnelParams fr,
                         currentMode = #currentMode fr,
                         activePkg = #activePkg fr,
                         origTemplate = #origTemplate fr,
                         origFunction = #origFunction fr,
                         origGlobal = #origGlobal fr,
                         nextMatches = #nextMatches fr,
                         currentTemplatePrec = #currentTemplatePrec fr,
                         currentGroup = #currentGroup fr,
                         currentGroupingKey = #currentGroupingKey fr,
                         currentMergeGroup = #currentMergeGroup fr,
                         currentMergeKey = #currentMergeKey fr,
                         regexGroups = NONE,
                         currentOutputUri = #currentOutputUri fr,
                         hideGlobals = #hideGlobals fr
                       }
                     in evalSeqCtor (gFr, b) end)
          fun loop ([], _) = Xdm.empty
            | loop (p :: ps, pos) = Xdm.append (runPart (p, pos), loop (ps, pos + 1))
        in
          loop (parts, 1)
        end

    | IEvaluate {xpath, contextItem, baseUri, namespaceContext, withParams, params, asType, fallbackNs, defaultElemNs} =>
        let
          val ss = #ss (#st fr)
          val () =
            if not (#allowEvaluate ss) then
              fail ("XTDE3160", "xsl:evaluate is disabled by security policy (enable with withAllowEvaluate true)", NONE)
            else ()
          val dc = buildDynamicContext fr
          val exprSrc = XsltAvt.seqToSimpleString (evalXPath (dc, xpath))
          val nsMap =
            case namespaceContext of
              SOME ne =>
                (case Xdm.toList (evalXPath (dc, ne)) of
                   [Xdm.Node n] =>
                     List.mapPartial (fn (SOME p, u) => SOME (p, u) | (NONE, _) => NONE) (Xdm.namespaces n)
                 | _ => fail ("XTTE3170", "xsl:evaluate namespace-context must be a single node", NONE))
            | NONE => fallbackNs
          val baseOpt =
            case baseUri of
              SOME be =>
                let val uStr = trim (XsltAvt.seqToSimpleString (evalXPath (dc, be)))
                in SOME (XsltCompile.resolveUriRelative (#baseUri ss, uStr, NONE)) end
            | NONE => #baseUri ss
          val evalSc = XsltCompile.buildStaticContext (nsMap, defaultElemNs, "http://www.w3.org/2005/xpath-functions/collation/codepoint", baseOpt)
          val compiled = XsltCompile.compileXPath (evalSc, exprSrc, NONE)

          val ctxItOpt =
            case contextItem of
              SOME ce =>
                (case Xdm.toList (evalXPath (dc, ce)) of
                   [] => NONE
                 | [it] => SOME it
                 | _ => fail ("XTTE3210", "xsl:evaluate context-item must evaluate to at most one item", NONE))
            | NONE => NONE

          (* Build dynamic context for evaluated expression with ONLY supplied params (XSLT 3.0 section 10.4) *)
          val paramBindings0 : (XmlName.qname * Xdm.seq) list =
            case withParams of
              NONE => []
            | SOME wpe =>
                (case Xdm.toList (evalXPath (dc, wpe)) of
                   [Xdm.Map m] =>
                     List.map (fn (k, v) =>
                       case #value k of
                         XdmAtomic.AQName q => (q, v)
                       | XdmAtomic.AString s => (XsltCompile.resolveQName (nsMap, NONE, false, s, NONE), v)
                       | _ => fail ("XTTE3165", "xsl:evaluate with-params map keys must be xs:QName", NONE)
                     ) (Xdm.mapEntries m)
                 | _ => fail ("XTTE3165", "xsl:evaluate with-params must evaluate to a map", NONE))

          val paramBindings1 =
            List.foldl (fn (wp, acc) => putVar (#name wp, evalWithParamVal (fr, wp), acc)) paramBindings0 params

          val evalFr : eval_frame = {
            st = #st fr,
            contextItem = ctxItOpt,
            contextPos = 1,
            contextSize = 1,
            currentItem = ctxItOpt,
            localVars = paramBindings1,
            tunnelParams = [],
            currentMode = #currentMode fr,
            activePkg = #activePkg fr,
            origTemplate = NONE,
            origFunction = NONE,
            origGlobal = NONE,
            nextMatches = [],
            currentTemplatePrec = NONE,
            currentGroup = NONE,
            currentGroupingKey = NONE,
            currentMergeGroup = NONE,
            currentMergeKey = NONE,
            regexGroups = NONE,
            currentOutputUri = #currentOutputUri fr,
            hideGlobals = true
          }
          val res = evalXPath (buildDynamicContext evalFr, compiled)
        in
          coerceIf (asType, res)
        end

    | IResultDocument {href, format, outputAttrs, valSpec, body, nsContext} =>
        let
          val st = #st fr
          val ss = #ss st
          val dc = buildDynamicContext fr
          val hrefStr = case href of SOME a => trim (evalAvtStr (dc, a)) | NONE => ""
          val fmtNameOpt =
            case format of
              NONE => NONE
            | SOME a =>
                let val s = trim (evalAvtStr (dc, a))
                in if s = "" then NONE else SOME (XsltCompile.resolveQName (nsContext, NONE, false, s, NONE)) end
          val evaledOutAttrs = List.map (fn (k, a) => (k, evalAvtStr (dc, a))) outputAttrs
          val (serParams, buildTree, _, _) = buildSerializeParams (ss, fmtNameOpt, evaledOutAttrs, nsContext)
        in
          if hrefStr = "" then
            evalSeqCtor (fr, body)
          else
            let
              val outUri = XsltCompile.resolveUriRelative (#baseUri ss, hrefStr, NONE)
              val () =
                if List.exists (fn (u, _, _) => u = outUri) (!(#secondaryDocs st)) then
                  fail ("XTDE1490", "Duplicate xsl:result-document href '" ^ Uri.toString outUri ^ "'", NONE)
                else ()
              val docFr : eval_frame = {
                st = st,
                contextItem = #contextItem fr,
                contextPos = #contextPos fr,
                contextSize = #contextSize fr,
                currentItem = #currentItem fr,
                localVars = #localVars fr,
                tunnelParams = #tunnelParams fr,
                currentMode = #currentMode fr,
                activePkg = #activePkg fr,
                origTemplate = #origTemplate fr,
                origFunction = #origFunction fr,
                origGlobal = #origGlobal fr,
                nextMatches = #nextMatches fr,
                currentTemplatePrec = #currentTemplatePrec fr,
                currentGroup = #currentGroup fr,
                currentGroupingKey = #currentGroupingKey fr,
                currentMergeGroup = #currentMergeGroup fr,
                currentMergeKey = #currentMergeKey fr,
                regexGroups = #regexGroups fr,
                currentOutputUri = SOME outUri,
                hideGlobals = #hideGlobals fr
              }
              val rawSeq = evalSeqCtor (docFr, body)
              val hasNonNodeNonAtomic =
                List.exists (fn Xdm.Map _ => true | Xdm.Array _ => true | Xdm.Func _ => true | _ => false) (Xdm.toList rawSeq)
              val finalSeq =
                if buildTree andalso not hasNonNodeNonAtomic then
                  let val d = buildDocumentFromSeq (SOME outUri, rawSeq)
                  in Xdm.singleton (Xdm.Node (applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, d))) end
                else rawSeq
            in
              #secondaryDocs st := (outUri, finalSeq, serParams) :: !(#secondaryDocs st);
              Xdm.empty
            end
        end

    | IMessage {select, body, terminate, errorCode} =>
        let
          val dc = buildDynamicContext fr
          val msgSeq =
            case select of
              SOME e => evalXPath (dc, e)
            | NONE => evalSeqCtor (fr, body)
          val term =
            case terminate of
              SOME a => parseBoolAttr ("terminate", evalAvtStr (dc, a), NONE)
            | NONE => false
        in
          if term then
            let
              val codeQ =
                case errorCode of
                  SOME a => XsltCompile.resolveQName ([("err", errNs)], SOME errNs, true, evalAvtStr (dc, a), NONE)
                | NONE => XPath.errorQName "XTMM9000"
              val msgStr = simpleContent (Xdm.toList msgSeq, " ")
            in
              failQ (codeQ, msgStr, NONE)
            end
          else Xdm.empty
        end

    | IPerformSort {select, sorts, body} =>
        let
          val rawItems =
            case select of
              SOME e => Xdm.toList (evalXPath (buildDynamicContext fr, e))
            | NONE => Xdm.toList (evalSeqCtor (fr, body))
        in
          Xdm.fromList (evalSortKeys (fr, sorts, rawItems))
        end

    | IAssert {test, select, body, errorCode} =>
        let
          val dc = buildDynamicContext fr
        in
          if evalEbv (dc, test) then Xdm.empty
          else
            let
              val msgSeq =
                case select of
                  SOME e => evalXPath (dc, e)
                | NONE => evalSeqCtor (fr, body)
              val codeQ =
                case errorCode of
                  SOME a => XsltCompile.resolveQName ([("err", errNs)], SOME errNs, true, evalAvtStr (dc, a), NONE)
                | NONE => XPath.errorQName "XTMM9001"
            in
              failQ (codeQ, "Assertion failed: " ^ simpleContent (Xdm.toList msgSeq, " "), NONE)
            end
        end

    | IFork branches =>
        List.foldr (fn (b, acc) => Xdm.append (evalSeqCtor (fr, b), acc)) Xdm.empty branches

    | ISourceDocument {href, valSpec, body, ...} =>
        let
          val ss = #ss (#st fr)
          val dc = buildDynamicContext fr
          val hrefStr = trim (evalAvtStr (dc, href))
          val u = XsltCompile.resolveUriRelative (#baseUri ss, hrefStr, NONE)
          val docN0 =
            case #loadDoc (XPath.resolverOf dc) u of
              SOME d => stripWhitespaceDoc (#stripRules ss, d)
            | NONE => fail ("FODC0002", "xsl:source-document not available: " ^ Uri.toString u, NONE)
          val docN =
            if Option.isSome (#validation valSpec) orelse Option.isSome (#typeName valSpec) then
              applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, docN0)
            else docN0
          val docFr = withFocus (SOME (Xdm.Node docN), 1, 1, true) fr
        in
          evalSeqCtor (docFr, body)
        end
    end

  (* ---- <xsl:for-each-group> ---- *)

  and evalForEachGroup (fr : eval_frame,
                        select : xp_expr,
                        kind : group_kind,
                        sorts : sort_key list,
                        body : instr list) : Xdm.seq =
    let
      val st = #st fr
      val dcBase = buildDynamicContext fr
      val pop = Xdm.toList (evalXPath (dcBase, select))
      val popSz = List.length pop

      fun resolveCollOpt (collAvtOpt : avt option) : string * string -> order =
        case collAvtOpt of
          NONE => String.compare
        | SOME a =>
            (XPathEval.compareWithCollation (trim (evalAvtStr (dcBase, a)))
             handle ex => wrapXPathExn ex)

      (* Each group is (groupingKeyOpt : Xdm.seq option, members : Xdm.item list) *)
      val groups : (Xdm.seq option * Xdm.item list) list =
        case kind of
          GroupBy {expr, composite, collation} =>
            let
              val cmp = resolveCollOpt collation
              val groupsRev : (XdmAtomic.atomic list * Xdm.item list ref) list ref = ref []
              val groupMap : Xdm.item list ref AtomicTupleMap.map ref = ref AtomicTupleMap.empty

              fun addToGroup (kt : XdmAtomic.atomic list, it : Xdm.item) =
                let val mapKey = (cmp, kt)
                in
                  case AtomicTupleMap.find (!groupMap, mapKey) of
                    SOME r => r := it :: !r
                  | NONE =>
                      let val r = ref [it]
                      in
                        groupMap := AtomicTupleMap.insert (!groupMap, mapKey, r);
                        groupsRev := (kt, r) :: !groupsRev
                      end
                end

              fun step ([], _) = ()
                | step (it :: rest, pos) =
                    let
                      val () = tickStep st
                      val iFr = withFocus (SOME it, pos, popSz, true) fr
                      val atomics = XPathEval.atomize (evalXPath (buildDynamicContext iFr, expr)) handle ex => wrapXPathExn ex
                      val () =
                        if composite then
                          addToGroup (atomics, it)
                        else
                          let
                            (* Deduplicate keys within one item so an item enters each group at most once *)
                            fun dedup ([], _, revAcc) = List.rev revAcc
                              | dedup (k :: ks, seenMap, revAcc) =
                                  if AtomicTupleMap.member (seenMap, (cmp, [k])) then
                                    dedup (ks, seenMap, revAcc)
                                  else
                                    dedup (ks, AtomicTupleMap.insert (seenMap, (cmp, [k]), ()), k :: revAcc)
                          in
                            List.app (fn k => addToGroup ([k], it)) (dedup (atomics, AtomicTupleMap.empty, []))
                          end
                    in
                      step (rest, pos + 1)
                    end
              val () = step (pop, 1)
            in
              List.map (fn (kt, r) => (SOME (Xdm.fromList (List.map Xdm.Atomic kt)), List.rev (!r))) (List.rev (!groupsRev))
            end

        | GroupAdjacent {expr, composite, collation} =>
            let
              val cmp = resolveCollOpt collation
              fun step ([], _, curOpt, revGroups) =
                    let
                      val finalRev =
                        case curOpt of
                          NONE => revGroups
                        | SOME (kt, rItems) => (SOME (Xdm.fromList (List.map Xdm.Atomic kt)), List.rev rItems) :: revGroups
                    in
                      List.rev finalRev
                    end
                | step (it :: rest, pos, curOpt, revGroups) =
                    let
                      val () = tickStep st
                      val iFr = withFocus (SOME it, pos, popSz, true) fr
                      val atomics = XPathEval.atomize (evalXPath (buildDynamicContext iFr, expr)) handle ex => wrapXPathExn ex
                      val kt =
                        if composite then atomics
                        else
                          case atomics of
                            [a] => [a]
                          | _ => fail ("XTTE1100", "group-adjacent key must evaluate to a single atomic value", NONE)
                    in
                      case curOpt of
                        NONE => step (rest, pos + 1, SOME (kt, [it]), revGroups)
                      | SOME (prevKt, rItems) =>
                          if atomicTupleEqual (cmp, prevKt, kt) then
                            step (rest, pos + 1, SOME (prevKt, it :: rItems), revGroups)
                          else
                            step (rest, pos + 1, SOME (kt, [it]),
                              (SOME (Xdm.fromList (List.map Xdm.Atomic prevKt)), List.rev rItems) :: revGroups)
                    end
            in
              step (pop, 1, NONE, [])
            end

        | GroupStartingWith pat =>
            let
              fun step ([], _, curRev, revGroups) =
                    let val finalRev = if null curRev then revGroups else (NONE, List.rev curRev) :: revGroups
                    in List.rev finalRev end
                | step (it :: rest, pos, curRev, revGroups) =
                    let
                      val () = tickStep st
                      val iFr = withFocus (SOME it, pos, popSz, true) fr
                      val starts = XsltPattern.matchesWithSchemas (#schemas (#ss st), buildDynamicContext iFr, pat, it) handle ex => wrapXPathExn ex
                    in
                      if starts andalso not (null curRev) then
                        step (rest, pos + 1, [it], (NONE, List.rev curRev) :: revGroups)
                      else
                        step (rest, pos + 1, it :: curRev, revGroups)
                    end
            in
              step (pop, 1, [], [])
            end

        | GroupEndingWith pat =>
            let
              fun step ([], _, curRev, revGroups) =
                    let val finalRev = if null curRev then revGroups else (NONE, List.rev curRev) :: revGroups
                    in List.rev finalRev end
                | step (it :: rest, pos, curRev, revGroups) =
                    let
                      val () = tickStep st
                      val iFr = withFocus (SOME it, pos, popSz, true) fr
                      val ends = XsltPattern.matchesWithSchemas (#schemas (#ss st), buildDynamicContext iFr, pat, it) handle ex => wrapXPathExn ex
                      val curRev1 = it :: curRev
                    in
                      if ends then
                        step (rest, pos + 1, [], (NONE, List.rev curRev1) :: revGroups)
                      else
                        step (rest, pos + 1, curRev1, revGroups)
                    end
            in
              step (pop, 1, [], [])
            end

      fun makeGroupFrame (gKeyOpt, members, pos, total) : eval_frame = {
        st = st,
        contextItem = SOME (List.hd members),
        contextPos = pos,
        contextSize = total,
        currentItem = SOME (List.hd members),
        localVars = #localVars fr,
        tunnelParams = #tunnelParams fr,
        currentMode = #currentMode fr,
        activePkg = #activePkg fr,
        origTemplate = #origTemplate fr,
        origFunction = #origFunction fr,
        origGlobal = #origGlobal fr,
        nextMatches = #nextMatches fr,
        currentTemplatePrec = #currentTemplatePrec fr,
        currentGroup = SOME (Xdm.fromList members),
        currentGroupingKey = gKeyOpt,
        currentMergeGroup = #currentMergeGroup fr,
        currentMergeKey = #currentMergeKey fr,
        regexGroups = #regexGroups fr,
        currentOutputUri = #currentOutputUri fr,
        hideGlobals = #hideGlobals fr
      }

      (* Sort groups if <xsl:sort> is present *)
      val sortedGroups =
        if null sorts orelse List.length groups <= 1 then groups
        else
          let
            val nGroups = List.length groups
            val sortSpecs =
              List.map (fn sk =>
                let
                  val ordStr = case #order sk of SOME a => trim (evalAvtStr (dcBase, a)) | NONE => "ascending"
                  val desc =
                    case ordStr of
                      "ascending" => false
                    | "descending" => true
                    | other => fail ("XTDE0030", "Invalid xsl:sort order='" ^ other ^ "'", NONE)
                  val dtOpt = Option.map (fn a => trim (evalAvtStr (dcBase, a))) (#dataType sk)
                  val isNum = (dtOpt = SOME "number")
                  val caseOrdOpt = Option.map (fn a => trim (evalAvtStr (dcBase, a))) (#caseOrder sk)
                  val collCmp =
                    case #collation sk of
                      NONE => String.compare
                    | SOME a => (XPathEval.compareWithCollation (trim (evalAvtStr (dcBase, a))) handle ex => wrapXPathExn ex)
                  fun cmpStr (s1, s2) =
                    case caseOrdOpt of
                      NONE => collCmp (s1, s2)
                    | SOME co =>
                        let
                          val l1 = Ascii.toLower s1
                          val l2 = Ascii.toLower s2
                        in
                          case String.compare (l1, l2) of
                            EQUAL =>
                              if co = "upper-first" then String.compare (s1, s2)
                              else String.compare (s2, s1)
                          | ord => ord
                        end
                in
                  (sk, desc, isNum, dtOpt, cmpStr)
                end) sorts

            fun buildGroupKeys ([], _, acc) = List.rev acc
              | buildGroupKeys ((gKeyOpt, members) :: rest, pos, acc) =
                  let
                    val () = tickStep st
                    val gFr = makeGroupFrame (gKeyOpt, members, pos, nGroups)
                    val gDc = buildDynamicContext gFr
                    val ks =
                      List.map (fn (sk, _, isNum, dtOpt, _) =>
                        let
                          val raw =
                            case #select sk of
                              SOME e => evalXPath (gDc, e)
                            | NONE =>
                                if null (#body sk) then Xdm.singleton (List.hd members)
                                else evalSeqCtor (gFr, #body sk)
                          val atomics = XPathEval.atomize raw handle ex => wrapXPathExn ex
                        in
                          case atomics of
                            [] => NONE
                          | [a] =>
                              if isNum then
                                (SOME (XdmAtomic.castBuiltin (a, XdmAtomic.Double)) handle XdmAtomic.CastError _ => NONE)
                              else if dtOpt = SOME "text" then
                                SOME (mkStringAtomic (XdmAtomic.canonicalString a))
                              else SOME a
                          | _ =>
                              let val joined = String.concatWith " " (List.map XdmAtomic.canonicalString atomics)
                              in
                                if isNum then
                                  (SOME (XdmAtomic.parseLexical (XdmAtomic.Double, joined)) handle XdmAtomic.CastError _ => NONE)
                                else SOME (mkStringAtomic joined)
                              end
                        end
                      ) sortSpecs
                  in
                    buildGroupKeys (rest, pos + 1, ((gKeyOpt, members), ks) :: acc)
                  end

            val firstSortKeys = buildGroupKeys (groups, 1, [])

            fun cmpG ((_, ks1), (_, ks2)) =
              let
                fun loop ([], [], []) = EQUAL
                  | loop ((_, desc, _, _, cmpStr) :: sps, aOpt :: r1, bOpt :: r2) =
                      let
                        val o1 =
                          case (aOpt, bOpt) of
                            (NONE, NONE) => EQUAL
                          | (NONE, SOME _) => LESS
                          | (SOME _, NONE) => GREATER
                          | (SOME a, SOME b) =>
                              if isNaNAtomic a andalso isNaNAtomic b then EQUAL
                              else if isNaNAtomic a then LESS
                              else if isNaNAtomic b then GREATER
                              else
                                (case XdmAtomic.compareNumericExact (a, b) of
                                   SOME ord => ord
                                 | NONE =>
                                     (if XPathEval.valueCompare cmpStr ("lt", a, b) then LESS
                                      else if XPathEval.valueCompare cmpStr ("gt", a, b) then GREATER
                                      else EQUAL)
                                     handle XPath.XPathError _ =>
                                       cmpStr (XdmAtomic.canonicalString a, XdmAtomic.canonicalString b))
                        val o2 = if desc then (case o1 of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL) else o1
                      in
                        case o2 of EQUAL => loop (sps, r1, r2) | ord => ord
                      end
                  | loop _ = EQUAL
              in loop (sortSpecs, ks1, ks2) end
          in
            List.map #1 (stableSort cmpG firstSortKeys)
          end

      val totalGroups = List.length sortedGroups
      fun evalGroups ([], _) = Xdm.empty
        | evalGroups ((gKeyOpt, members) :: rest, pos) =
            let
              val () = tickStep st
              val gFr = makeGroupFrame (gKeyOpt, members, pos, totalGroups)
            in Xdm.append (evalSeqCtor (gFr, body), evalGroups (rest, pos + 1)) end
    in
      evalGroups (sortedGroups, 1)
    end

  (* ---- <xsl:iterate> ---- *)

  and evalIterate (fr : eval_frame,
                   select : xp_expr,
                   params : param_decl list,
                   body : instr list,
                   onCompletion : (xp_expr option * instr list) option) : Xdm.seq =
    let
      val st = #st fr
      val items = Xdm.toList (evalXPath (buildDynamicContext fr, select))
      val sz = List.length items

      (* Initialize iterate params sequentially in outer context *)
      val initParamVals : (XmlName.qname * Xdm.seq * XPathEval.sequence_type option) list =
        let
          fun initLoop ([], _, acc) = List.rev acc
            | initLoop (p :: ps, curFr, acc) =
                let
                  val raw =
                    case #select p of
                      SOME e => evalXPath (buildDynamicContext curFr, e)
                    | NONE =>
                        if null (#body p) then mkStringSeq ""
                        else
                          case #asType p of
                            SOME _ => evalSeqCtor (curFr, #body p)
                          | NONE => Xdm.singleton (Xdm.Node (buildDocumentFromSeq (#baseUri (#ss (#st curFr)), evalSeqCtor (curFr, #body p))))
                  val v = coerceIf (#asType p, raw)
                in
                  initLoop (ps, withLocalVar (#name p, v) curFr, (#name p, v, #asType p) :: acc)
                end
        in
          initLoop (params, fr, [])
        end

      fun bindIterVars (paramVals, baseFr) =
        List.foldl (fn ((q, v, _), f) => withLocalVar (q, v) f) baseFr paramVals

      fun updateIterVars (paramVals, updates) =
        List.map (fn (q, oldV, asTy) =>
          case List.find (fn (uq, _) => XmlName.equalExpanded (uq, q)) updates of
            SOME (_, newV) => (q, coerceIf (asTy, newV), asTy)
          | NONE => (q, oldV, asTy)
        ) paramVals

      fun loop ([], _, paramVals, revOut) =
            let
              val compSeq =
                case onCompletion of
                  NONE => Xdm.empty
                | SOME (selOpt, ocBody) =>
                    let
                      val ocFr = bindIterVars (paramVals, withFocus (NONE, 1, 1, true) fr)
                    in
                      case selOpt of
                        SOME e => evalXPath (buildDynamicContext ocFr, e)
                      | NONE => evalSeqCtor (ocFr, ocBody)
                    end
            in
              List.foldr Xdm.append compSeq (List.rev revOut)
            end
        | loop (it :: rest, pos, paramVals, revOut) =
            let
              val () = tickStep st
              val iterFr = bindIterVars (paramVals, withFocus (SOME it, pos, sz, true) fr)
              datatype step_res =
                  Normal of Xdm.seq
                | NextIter of Xdm.seq * (XmlName.qname * Xdm.seq) list
                | BreakIter of Xdm.seq * Xdm.seq
              val outcome =
                Normal (evalSeqCtor (iterFr, body))
                handle IterSignal (emitted, SigNext updates) => NextIter (emitted, updates)
                     | IterSignal (emitted, SigBreak brkVal) => BreakIter (emitted, brkVal)
            in
              case outcome of
                Normal out => loop (rest, pos + 1, paramVals, out :: revOut)
              | NextIter (out, updates) =>
                  loop (rest, pos + 1, updateIterVars (paramVals, updates), out :: revOut)
              | BreakIter (out, brkVal) =>
                  List.foldr Xdm.append (Xdm.append (out, brkVal)) (List.rev revOut)
            end
    in
      loop (items, 1, initParamVals, [])
    end

  (* ---- <xsl:merge> ---- *)

  and evalMerge (fr : eval_frame, sources : merge_source_spec list, action : instr list) : Xdm.seq =
    let
      val st = #st fr
      val dcBase = buildDynamicContext fr

      (* Pre-compute key order/type/collation specs from first source *)
      val keySpecs =
        case sources of
          [] => []
        | MergeSource s0 :: _ =>
            List.map (fn MergeKey mk =>
              let
                val desc =
                  case #order mk of
                    SOME a => trim (evalAvtStr (dcBase, a)) = "descending"
                  | NONE => false
                val isNum =
                  case #dataType mk of
                    SOME a => trim (evalAvtStr (dcBase, a)) = "number"
                  | NONE => false
                val cmp =
                  case #collation mk of
                    NONE => String.compare
                  | SOME a => (XPathEval.compareWithCollation (trim (evalAvtStr (dcBase, a))) handle ex => wrapXPathExn ex)
              in (desc, isNum, cmp) end
            ) (#keys s0)

      fun cmpKeyTuples (ks1 : XdmAtomic.atomic option list, ks2 : XdmAtomic.atomic option list) : order =
        let
          fun loop ([], [], []) = EQUAL
            | loop ((desc, _, cmp) :: sps, aOpt :: r1, bOpt :: r2) =
                let
                  val o1 =
                    case (aOpt, bOpt) of
                      (NONE, NONE) => EQUAL
                    | (NONE, SOME _) => LESS
                    | (SOME _, NONE) => GREATER
                    | (SOME a, SOME b) =>
                        if isNaNAtomic a andalso isNaNAtomic b then EQUAL
                        else if isNaNAtomic a then LESS
                        else if isNaNAtomic b then GREATER
                        else
                          (case XdmAtomic.compareNumericExact (a, b) of
                             SOME ord => ord
                           | NONE =>
                               (if XPathEval.valueCompare cmp ("lt", a, b) then LESS
                                else if XPathEval.valueCompare cmp ("gt", a, b) then GREATER
                                else EQUAL)
                               handle XPath.XPathError _ =>
                                 cmp (XdmAtomic.canonicalString a, XdmAtomic.canonicalString b))
                  val o2 = if desc then (case o1 of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL) else o1
                in
                  case o2 of EQUAL => loop (sps, r1, r2) | ord => ord
                end
            | loop _ = EQUAL
        in
          loop (keySpecs, ks1, ks2)
        end

      (* Evaluate each merge source into a sorted stream of (keyTuple, item) *)
      fun evalSource (MergeSource src) : string option * (XdmAtomic.atomic option list * Xdm.item) list =
        let
          val anchorItems : Xdm.item option list =
            case (#forEachItem src, #forEachSource src) of
              (SOME fei, _) => List.map SOME (Xdm.toList (evalXPath (dcBase, fei)))
            | (_, SOME fes) =>
                let
                  val uris = XPathEval.atomize (evalXPath (dcBase, fes)) handle ex => wrapXPathExn ex
                  val resolver = XPath.resolverOf dcBase
                  val ss = #ss st
                in
                  List.map (fn a =>
                    let val u = XsltCompile.resolveUriRelative (#baseUri ss, XdmAtomic.canonicalString a, NONE)
                    in
                      case #loadDoc resolver u of
                        SOME d => SOME (Xdm.Node (stripWhitespaceDoc (#stripRules ss, d)))
                      | NONE => fail ("FODC0002", "Merge source document not available: " ^ Uri.toString u, NONE)
                    end) uris
                end
            | (NONE, NONE) => [#contextItem fr]

          val rawItems =
            List.concat (List.map (fn ancOpt =>
              let val aFr = withFocus (ancOpt, 1, 1, true) fr
              in Xdm.toList (evalXPath (buildDynamicContext aFr, #select src)) end
            ) anchorItems)

          val sz = List.length rawItems
          val keyed =
            let
              fun build ([], _, acc) = List.rev acc
                | build (it :: rest, pos, acc) =
                    let
                      val () = tickStep st
                      val iFr = withFocus (SOME it, pos, sz, true) fr
                      val iDc = buildDynamicContext iFr
                      val ks =
                        ListPair.map (fn (MergeKey mk, (_, isNum, _)) =>
                          let val ats = XPathEval.atomize (evalXPath (iDc, #select mk)) handle ex => wrapXPathExn ex
                          in
                            case ats of
                              [] => NONE
                            | [a] =>
                                if isNum then (SOME (XdmAtomic.castBuiltin (a, XdmAtomic.Double)) handle XdmAtomic.CastError _ => NONE)
                                else SOME a
                            | _ => fail ("XTTE1020", "xsl:merge-key must evaluate to at most one atomic value", NONE)
                          end
                        ) (#keys src, keySpecs)
                    in
                      build (rest, pos + 1, (ks, it) :: acc)
                    end
            in
              build (rawItems, 1, [])
            end

          val finalStream =
            if #sortBeforeMerge src then
              stableSort (fn ((k1, _), (k2, _)) => cmpKeyTuples (k1, k2)) keyed
            else keyed
        in
          (#name src, finalStream)
        end

      val streams = List.map evalSource sources

      (* K-way sorted merge collecting groups with equal merge key tuples *)
      fun kWayMerge (curStreams : (string option * (XdmAtomic.atomic option list * Xdm.item) list) list,
                     revGroups : (XdmAtomic.atomic option list * (string option * Xdm.seq) list) list) =
        let
          val () = tickStep st
          val heads = List.mapPartial (fn (_, []) => NONE | (_, (k, _) :: _) => SOME k) curStreams
        in
          case heads of
            [] => List.rev revGroups
          | k0 :: ksRest =>
              let
                val minKey =
                  List.foldl (fn (k, best) =>
                    case cmpKeyTuples (k, best) of LESS => k | _ => best
                  ) k0 ksRest

                fun takeMatching (snOpt, strm) =
                  let
                    fun take ([], acc) = ((snOpt, Xdm.fromList (List.rev acc)), (snOpt, []))
                      | take ((k, it) :: rest, acc) =
                          if cmpKeyTuples (k, minKey) = EQUAL then take (rest, it :: acc)
                          else ((snOpt, Xdm.fromList (List.rev acc)), (snOpt, (k, it) :: rest))
                  in
                    take (strm, [])
                  end

                val stepped = List.map takeMatching curStreams
                val groupParts = List.map #1 stepped
                val nextStreams = List.map #2 stepped
              in
                kWayMerge (nextStreams, (minKey, groupParts) :: revGroups)
              end
        end

      val mergedGroups = kWayMerge (streams, [])
      val totalG = List.length mergedGroups

      fun runGroups ([], _) = Xdm.empty
        | runGroups ((kTuple, gParts) :: rest, pos) =
            let
              val () = tickStep st
              val keySeq = Xdm.fromList (List.mapPartial (fn SOME a => SOME (Xdm.Atomic a) | NONE => NONE) kTuple)
              val allItems = List.concat (List.map (fn (_, s) => Xdm.toList s) gParts)
              val ctxOpt = case allItems of x :: _ => SOME x | [] => NONE
              val mFr : eval_frame = {
                st = st,
                contextItem = ctxOpt,
                contextPos = pos,
                contextSize = totalG,
                currentItem = ctxOpt,
                localVars = #localVars fr,
                tunnelParams = #tunnelParams fr,
                currentMode = #currentMode fr,
                activePkg = #activePkg fr,
                origTemplate = #origTemplate fr,
                origFunction = #origFunction fr,
                origGlobal = #origGlobal fr,
                nextMatches = #nextMatches fr,
                currentTemplatePrec = #currentTemplatePrec fr,
                currentGroup = #currentGroup fr,
                currentGroupingKey = #currentGroupingKey fr,
                currentMergeGroup = SOME gParts,
                currentMergeKey = SOME keySeq,
                regexGroups = #regexGroups fr,
                currentOutputUri = #currentOutputUri fr,
                hideGlobals = #hideGlobals fr
              }
            in
              Xdm.append (evalSeqCtor (mFr, action), runGroups (rest, pos + 1))
            end
    in
      runGroups (mergedGroups, 1)
    end

  (* ---- Global Variables & Parameters Resolution ---- *)

  and resolveAllGlobals (st : runtime_state) : unit =
    let
      val ss = #ss st
      val rcfg = #runCfg st
      val docItemOpt = Option.map Xdm.Node (#sourceDoc st)

      (* Deduplicate globals by (ownerPkg for private, "" for exposed) + expanded name, picking highest importPrec/declOrder *)
      val grouped : ((string * XmlName.qname) * global_var_decl) list =
        List.foldl (fn (g as GlobalVarDecl gr, acc) =>
          let
            val scopeKey =
              case #visibility gr of
                VisPrivate => #ownerPkg gr
              | VisHidden => #ownerPkg gr
              | _ => ""
            val key = (scopeKey, #name gr)
          in
            case List.find (fn ((sk, q), _) => sk = scopeKey andalso XmlName.equalExpanded (q, #name gr)) acc of
              NONE => (key, g) :: acc
            | SOME (_, GlobalVarDecl prev) =>
                if #importPrec gr > #importPrec prev orelse
                   (#importPrec gr = #importPrec prev andalso #declOrder gr > #declOrder prev) then
                  (key, g) :: List.filter (fn ((sk, q), _) => not (sk = scopeKey andalso XmlName.equalExpanded (q, #name gr))) acc
                else acc
          end
        ) [] (#globals ss)

      fun evalOneGlobal (scopeKey : string, GlobalVarDecl g) : Xdm.seq =
        if #visibility g = VisAbstract then
          fail ("XTDE3052", "Cannot evaluate abstract global variable $" ^ XmlName.qualifiedName (#name g), NONE)
        else
          case #staticValue g of
            SOME v => v
          | NONE =>
              let
                val supplied =
                  if #isParam g andalso scopeKey = "" then
                    case List.find (fn (q, _) => XmlName.equalExpanded (q, #name g)) (#params rcfg) of
                      SOME (_, v) => SOME v
                    | NONE => NONE
                  else NONE
                val raw =
                  case supplied of
                    SOME v => v
                  | NONE =>
                      if #required g then
                        fail ("XTDE0050", "Missing required stylesheet parameter $" ^ XmlName.qualifiedName (#name g), NONE)
                      else
                        let
                          val origVars =
                            case #original g of
                              NONE => []
                            | SOME og => [(qOriginal, evalOneGlobal (scopeKey, og))]
                          val gFr : eval_frame = {
                            st = st,
                            contextItem = docItemOpt,
                            contextPos = 1,
                            contextSize = 1,
                            currentItem = docItemOpt,
                            localVars = origVars,
                            tunnelParams = [],
                            currentMode = #defaultMode ss,
                            activePkg = #ownerPkg g,
                            origTemplate = NONE,
                            origFunction = NONE,
                            origGlobal = #original g,
                            nextMatches = [],
                            currentTemplatePrec = NONE,
                            currentGroup = NONE,
                            currentGroupingKey = NONE,
                            currentMergeGroup = NONE,
                            currentMergeKey = NONE,
                            regexGroups = NONE,
                            currentOutputUri = NONE,
                            hideGlobals = false
                          }
                        in
                          evalVarBinding (gFr, #select g, #body g, #asType g, #valSpec g)
                        end
              in
                coerceIf (#asType g, raw)
              end

      fun resolveRounds (pending : ((string * XmlName.qname) * global_var_decl) list) : unit =
        if null pending then ()
        else
          let
            val (deferred, progressed) =
              List.foldl (fn (entry as ((sk, q), g), (defAcc, prog)) =>
                let
                  val resOpt =
                    SOME (evalOneGlobal (sk, g))
                    handle XsltError {code, message, span} =>
                      if #localName code = "XPST0008" then NONE
                      else raise XsltError {code = code, message = message, span = span}
                in
                  case resOpt of
                    SOME v =>
                      (#globalsResolved st := ((sk, q), v) :: !(#globalsResolved st);
                       (defAcc, true))
                  | NONE => (entry :: defAcc, prog)
                end
              ) ([], false) pending
          in
            if null deferred then ()
            else if progressed then resolveRounds (List.rev deferred)
            else
              let
                val ((_, q0), _) = List.hd deferred
              in
                fail ("XTDE0640", "Circular or unresolvable dependency in global variable $" ^ XmlName.qualifiedName q0, NONE)
              end
          end
    in
      resolveRounds (List.rev grouped);
      #globalsDone st := true
    end

  (* ---- Public Transformation Entry Point ---- *)

  and transform (rcfg : run_config, ss : compiled_stylesheet, docOpt : Xdm.node option) : output_result =
    let
      val strippedDocOpt =
        Option.map (fn d => stripWhitespaceDoc (#stripRules ss, d)) docOpt

      val maxDepth =
        case #limits rcfg of
          SOME l => #maxCallDepth l
        | NONE => SOME 256

      val maxSteps =
        case #limits rcfg of
          SOME l => #maxSteps l
        | NONE => SOME 10000000

      val st : runtime_state = {
        ss = ss,
        runCfg = rcfg,
        sourceDoc = strippedDocOpt,
        globalsResolved = ref [],
        globalsDone = ref false,
        pkgBaseDc = ref [],
        keyCache = ref [],
        accCache = ref [],
        secondaryDocs = ref [],
        callDepth = ref 0,
        maxCallDepth = maxDepth,
        steps = ref 0,
        maxSteps = maxSteps
      }

      val () = resolveAllGlobals st

      val initMode = Option.getOpt (#initialMode rcfg, #defaultMode ss)

      val rootFrame : eval_frame = {
        st = st,
        contextItem = Option.map Xdm.Node strippedDocOpt,
        contextPos = 1,
        contextSize = 1,
        currentItem = Option.map Xdm.Node strippedDocOpt,
        localVars = [],
        tunnelParams = [],
        currentMode = initMode,
        activePkg = #pkgId ss,
        origTemplate = NONE,
        origFunction = NONE,
        origGlobal = NONE,
        nextMatches = [],
        currentTemplatePrec = NONE,
        currentGroup = NONE,
        currentGroupingKey = NONE,
        currentMergeGroup = NONE,
        currentMergeKey = NONE,
        regexGroups = NONE,
        currentOutputUri = NONE,
        hideGlobals = false
      }

      val rawPrincipal =
        case #initialTemplate rcfg of
          SOME tplQ =>
            evalInstr (rootFrame, ICallTemplate {name = tplQ, params = []})
        | NONE =>
            (case strippedDocOpt of
               SOME docN =>
                 applyTemplatesToItem (rootFrame, Xdm.Node docN, 1, 1, initMode, [], [], NONE)
             | NONE =>
                 (* Try xsl:initial-template per XSLT 3.0 section 2.3.2 *)
                 evalInstr (rootFrame, ICallTemplate {name = qInitialTemplate, params = []}))

      val (serParams0, buildTree, methodExplicit, _) = buildSerializeParams (ss, NONE, [], [])

      val items = Xdm.toList rawPrincipal
      val hasNonNodeNonAtomic =
        List.exists (fn Xdm.Map _ => true | Xdm.Array _ => true | Xdm.Func _ => true | _ => false) items

      val finalPrincipal =
        if buildTree andalso not hasNonNodeNonAtomic then
          Xdm.singleton (Xdm.Node (buildDocumentFromSeq (#baseUri ss, rawPrincipal)))
        else rawPrincipal

      (* Auto-detect HTML output method when method was omitted and root element is <html> in no namespace *)
      val serParams =
        if methodExplicit then serParams0
        else
          case Xdm.toList finalPrincipal of
            [Xdm.Node d] =>
              let
                val firstEl =
                  List.find (fn c => Xdm.nodeKind c = Xdm.ElementNode)
                    (if Xdm.nodeKind d = Xdm.DocumentNode then Xdm.children d else [d])
              in
                case firstEl of
                  SOME el =>
                    (case Xdm.nodeName el of
                       SOME q =>
                         if #uri q = NONE andalso Ascii.eqIgnoreCase (#localName q, "html") then
                           XdmSerialize.withMethod XdmSerialize.Html serParams0
                         else serParams0
                     | NONE => serParams0)
                | NONE => serParams0
              end
          | _ => serParams0
    in
      {
        principal = finalPrincipal,
        principalFormat = serParams,
        secondary = List.rev (!(#secondaryDocs st))
      }
    end
end
