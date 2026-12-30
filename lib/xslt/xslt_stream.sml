(* True bounded-memory single-pass XSLT 3.0 section 19 streaming execution
   engine over XmlStream.reader -> XmlStream.writer
   (docs/plans/lib/xml-part2.md, M11, D12).

   When the initial mode has streamable="yes", executes in a single forward
   pass maintaining only:
   - O(depth) ancestor stack (names, attributes, namespaces, accBefore),
   - O(1) active state per streamable accumulator,
   - O(1) state for streaming aggregates (count/sum/avg/min/max) and
     <xsl:iterate>,
   - Concurrent fan-out for <xsl:fork> (streaming branch 1 directly to
     XmlStream.writer and buffering secondary branch outputs),
   - Single-subtree capture only when a template explicitly grounds a matched
     element via copy-of(.) / snapshot(.) / value-of(.), freeing each record
     immediately after emitting it.

   Falls back to grounded XsltEval.transform when the initial mode is not
   declared streamable="yes". *)

structure XsltStream =
struct
  open XsltAst

  type event_sink = XmlStream.event -> unit

  (* ---- Emit Grounded XDM Node/Sequence to Event Sink ---- *)

  fun emitNodeToSink (sink : event_sink, n : Xdm.node) : unit =
    case Xdm.nodeKind n of
      Xdm.DocumentNode =>
        List.app (fn c => emitNodeToSink (sink, c)) (Xdm.children n)
    | Xdm.ElementNode =>
        let
          val q = valOf (Xdm.nodeName n)
          val nss =
            List.mapPartial (fn (pOpt, u) =>
              if pOpt = SOME "xml" andalso u = XmlName.xmlNamespace then NONE
              else SOME {prefix = pOpt, uri = u}
            ) (Xdm.namespaces n)
          val attrs =
            List.map (fn a => {
              name = valOf (Xdm.nodeName a),
              value = Xdm.stringValue a,
              attrType = XmlDtd.CData,
              specified = true
            }) (Xdm.attributes n)
          val kids = Xdm.children n
          val isEmpty = null kids
        in
          sink (XmlStream.StartElement {
            name = q,
            namespaces = nss,
            attributes = attrs,
            empty = isEmpty
          });
          List.app (fn c => emitNodeToSink (sink, c)) kids;
          sink (XmlStream.EndElement q)
        end
    | Xdm.TextNode =>
        let val s = Xdm.stringValue n
        in
          if s <> "" then
            sink (XmlStream.Characters {text = s, ignorable = false, cdata = false})
          else ()
        end
    | Xdm.CommentNode =>
        sink (XmlStream.Comment (Xdm.stringValue n))
    | Xdm.PINode =>
        sink (XmlStream.PI {
          target = Option.getOpt (Xdm.piTarget n, ""),
          data = Xdm.stringValue n
        })
    | _ => ()

  fun emitSeqToSink (sink : event_sink, seq : Xdm.seq) : unit =
    let
      fun loop ([], _) = ()
        | loop (it :: rest, prevWasAtomic) =
            case it of
              Xdm.Node n => (emitNodeToSink (sink, n); loop (rest, false))
            | Xdm.Atomic a =>
                let
                  val s = XdmAtomic.canonicalString a
                  val txt = if prevWasAtomic then " " ^ s else s
                in
                  if txt <> "" then
                    sink (XmlStream.Characters {text = txt, ignorable = false, cdata = false})
                  else ();
                  loop (rest, true)
                end
            | Xdm.Array arr =>
                let val flat = List.concat (List.map Xdm.toList (Xdm.arrayToList arr))
                in loop (flat @ rest, prevWasAtomic) end
            | _ => loop (rest, false)
    in
      loop (Xdm.toList seq, false)
    end

  (* ---- O(depth) Ancestor Stack & Lightweight Stub Builder ---- *)

  type anc_entry = {
    name : XmlName.qname,
    attrs : XmlStream.raw_attr list,
    namespaces : (string option * string) list,
    accBefore : (XmlName.qname * Xdm.seq) list
  }

  fun rawAttrsToXdm (attrs : XmlStream.raw_attr list) : Xdm.node list =
    List.map (fn a => Xdm.makeAttribute {name = #name a, value = #value a}) attrs

  fun nsDeclsToPairs (decls : XmlStream.ns_decl list) : (string option * string) list =
    List.map (fn {prefix, uri} => (prefix, uri)) decls

  fun mergeNsScope (parentNs : (string option * string) list, decls : XmlStream.ns_decl list) : (string option * string) list =
    List.foldl (fn ({prefix, uri}, acc) =>
      let val rest = List.filter (fn (p, _) => p <> prefix) acc
      in if uri = "" then rest else (prefix, uri) :: rest end
    ) parentNs decls

  (* Build an O(depth) TinyTree containing only the ancestor chain down to a
     leaf node (or the top element on ancStack), returning the target node. *)
  fun wrapWithAncestors (ancs : anc_entry list, leafNode : Xdm.node) : Xdm.node =
    let
      fun wrap ([], cur, depth) = (Xdm.makeDocument {baseUri = NONE, children = [cur]}, depth + 1)
        | wrap (a :: rest, cur, depth) =
            let
              val el = Xdm.makeElement {
                name = #name a,
                attributes = rawAttrsToXdm (#attrs a),
                namespaces = #namespaces a,
                children = [cur],
                baseUri = NONE
              }
            in
              wrap (rest, el, depth + 1)
            end
      val (doc, d) = wrap (ancs, leafNode, 0)
      fun descend (n, 0) = n
        | descend (n, k) = descend (List.hd (Xdm.children n), k - 1)
    in
      descend (doc, d)
    end

  fun buildCurrentElemStub (ancStack : anc_entry list) : Xdm.node =
    case ancStack of
      [] => Xdm.makeDocument {baseUri = NONE, children = []}
    | top :: rest =>
        let
          val el = Xdm.makeElement {
            name = #name top,
            attributes = rawAttrsToXdm (#attrs top),
            namespaces = #namespaces top,
            children = [],
            baseUri = NONE
          }
        in
          wrapWithAncestors (rest, el)
        end

  (* ---- Fast-Path Pattern Screening (Zero Allocation for Simple Patterns) ---- *)

  fun patCanMatchKind (pat : pattern, k : Xdm.node_kind, qOpt : XmlName.qname option) : bool =
    case pat of
      PatUnion ps => List.exists (fn p => patCanMatchKind (p, k, qOpt)) ps
    | PatIntersect (a, b) => patCanMatchKind (a, k, qOpt) andalso patCanMatchKind (b, k, qOpt)
    | PatExcept (a, _) => patCanMatchKind (a, k, qOpt)
    | PatGroup {inner, ...} => patCanMatchKind (inner, k, qOpt)
    | PatPredicate _ => true
    | PatPath {root, steps} =>
        (case List.rev steps of
           [] =>
             (case root of
                PatRootDoc => k = Xdm.DocumentNode
              | PatRootDesc => true
              | PatSubRoot sub => patCanMatchKind (sub, k, qOpt)
              | _ => true)
         | (_, PatStep {axis, test, ...}) :: _ =>
             let
               val axOk =
                 case axis of
                   PatChild => k = Xdm.ElementNode orelse k = Xdm.TextNode orelse k = Xdm.CommentNode orelse k = Xdm.PINode
                 | PatAttribute => k = Xdm.AttributeNode
                 | PatNamespace => k = Xdm.NamespaceNode
                 | _ => true
             in
               if not axOk then false
               else
                 case test of
                   PatNameTest nt =>
                     (case (axis, k, qOpt) of
                        (PatAttribute, Xdm.AttributeNode, SOME q) => matchNameTest (nt, q)
                      | (PatAttribute, Xdm.AttributeNode, NONE) => true
                      | (_, Xdm.ElementNode, SOME q) => matchNameTest (nt, q)
                      | (_, Xdm.ElementNode, NONE) => true
                      | _ => false)
                 | PatKindTest kt =>
                     (case kt of
                        XPathEval.AnyKind => true
                      | XPathEval.TextKind => k = Xdm.TextNode
                      | XPathEval.CommentKind => k = Xdm.CommentNode
                      | XPathEval.PIKind _ => k = Xdm.PINode
                      | XPathEval.DocumentKind _ => k = Xdm.DocumentNode
                      | XPathEval.NamespaceKind => k = Xdm.NamespaceNode
                      | XPathEval.ElementKind {name, ...} =>
                          k = Xdm.ElementNode andalso
                          (case (name, qOpt) of (SOME nq, SOME q) => XmlName.equalExpanded (nq, q) | (NONE, _) => true | _ => false)
                      | XPathEval.AttributeKind {name, ...} =>
                          k = Xdm.AttributeNode andalso
                          (case (name, qOpt) of (SOME nq, SOME q) => XmlName.equalExpanded (nq, q) | (NONE, _) => true | _ => false)
                      | XPathEval.SchemaElementKind _ => k = Xdm.ElementNode
                      | XPathEval.SchemaAttributeKind _ => k = Xdm.AttributeNode)
             end)

  (* Fast exact match for simple single-step name/kind patterns without building a TinyTree! *)
  fun fastSimplePatMatch (pat : pattern, k : Xdm.node_kind, qOpt : XmlName.qname option) : bool option =
    case pat of
      PatPath {root = PatRootDoc, steps = []} => SOME (k = Xdm.DocumentNode)
    | PatPath {root = PatRelative, steps = [(false, PatStep {axis, test, preds = []})]} =>
        (case (axis, test) of
           (PatChild, PatNameTest nt) =>
             if k <> Xdm.ElementNode then SOME false
             else (case qOpt of SOME q => SOME (matchNameTest (nt, q)) | NONE => SOME false)
         | (PatChild, PatKindTest XPathEval.TextKind) => SOME (k = Xdm.TextNode)
         | (PatChild, PatKindTest XPathEval.CommentKind) => SOME (k = Xdm.CommentNode)
         | (PatChild, PatKindTest (XPathEval.PIKind NONE)) => SOME (k = Xdm.PINode)
         | (PatChild, PatKindTest XPathEval.AnyKind) =>
             SOME (k = Xdm.ElementNode orelse k = Xdm.TextNode orelse k = Xdm.CommentNode orelse k = Xdm.PINode)
         | (PatAttribute, PatNameTest nt) =>
             if k <> Xdm.AttributeNode then SOME false
             else (case qOpt of SOME q => SOME (matchNameTest (nt, q)) | NONE => SOME false)
         | _ => NONE)
    | _ => NONE

  (* ---- Expression Helpers for Streaming Aggregates & accumulator-after ---- *)

  fun exprMentionsAccAfter (src : string) : bool =
    String.isSubstring "accumulator-after" src

  fun avtMentionsAccAfter (a : avt) : bool =
    List.exists (fn AvtExpr xp => exprMentionsAccAfter (#src xp) | AvtLit _ => false) a

  fun instrMentionsAccAfter (instr : instr) : bool =
    case instr of
      ISpanned (i, _) => instrMentionsAccAfter i
    | IText _ => false
    | ITvt a => avtMentionsAccAfter a
    | IValueOf {select, body, separator, ...} =>
        (case select of SOME xp => exprMentionsAccAfter (#src xp) | NONE => false) orelse
        (case separator of SOME a => avtMentionsAccAfter a | NONE => false) orelse
        List.exists instrMentionsAccAfter body
    | ISequence {select, body} =>
        (case select of SOME xp => exprMentionsAccAfter (#src xp) | NONE => false) orelse
        List.exists instrMentionsAccAfter body
    | ILiteralElem {attrs, body, ...} =>
        List.exists (fn (_, a) => avtMentionsAccAfter a) attrs orelse
        List.exists instrMentionsAccAfter body
    | IElement {name, namespace, body, ...} =>
        avtMentionsAccAfter name orelse
        (case namespace of SOME a => avtMentionsAccAfter a | NONE => false) orelse
        List.exists instrMentionsAccAfter body
    | IAttribute {name, select, body, ...} =>
        avtMentionsAccAfter name orelse
        (case select of SOME xp => exprMentionsAccAfter (#src xp) | NONE => false) orelse
        List.exists instrMentionsAccAfter body
    | IVar {select, body, ...} =>
        (case select of SOME xp => exprMentionsAccAfter (#src xp) | NONE => false) orelse
        List.exists instrMentionsAccAfter body
    | IIf {test, body} =>
        exprMentionsAccAfter (#src test) orelse List.exists instrMentionsAccAfter body
    | IChoose {whens, otherwise} =>
        List.exists (fn (t, b) => exprMentionsAccAfter (#src t) orelse List.exists instrMentionsAccAfter b) whens orelse
        (case otherwise of SOME b => List.exists instrMentionsAccAfter b | NONE => false)
    | ICopy {body, ...} => List.exists instrMentionsAccAfter body
    | IDocument {body, ...} => List.exists instrMentionsAccAfter body
    | IComment {select, body} =>
        (case select of SOME xp => exprMentionsAccAfter (#src xp) | NONE => false) orelse
        List.exists instrMentionsAccAfter body
    | _ => false

  (* Recognize O(1) streaming path selects like `record`, `child::record`, `*`,
     `stream/record`, `/stream/record`, `//record`, `record[@category='A']`,
     `copy-of(record)`, `record/copy-of(.)`. *)
  datatype simple_step = SimpleStep of {
    descendant : bool,
    pathLocals : string option list, (* e.g. [SOME "stream", SOME "record"] or [NONE] for '*' *)
    predExpr : XPath.compiled_expr option,
    wrapCopyOf : bool
  }

  fun parseSimpleSelectStep (sc : XPath.static_context, srcRaw : string) : simple_step option =
    let
      val s0 = trim srcRaw
      val (s1, isCopyOf) =
        if String.isPrefix "copy-of(" s0 andalso String.isSuffix ")" s0 then
          (trim (String.substring (s0, 8, size s0 - 9)), true)
        else if String.isSuffix "/copy-of(.)" s0 then
          (trim (String.substring (s0, 0, size s0 - 11)), true)
        else if String.isSuffix "/snapshot(.)" s0 then
          (trim (String.substring (s0, 0, size s0 - 12)), true)
        else (s0, false)
      val (s2, isDesc) =
        if String.isPrefix "//" s1 then (trim (String.extract (s1, 2, NONE)), true)
        else if String.isPrefix "descendant::" s1 then (trim (String.extract (s1, 12, NONE)), true)
        else if String.isPrefix "/" s1 then (trim (String.extract (s1, 1, NONE)), false)
        else if String.isPrefix "child::" s1 then (trim (String.extract (s1, 7, NONE)), false)
        else (s1, false)

      val n = size s2
      fun findBrack i =
        if i >= n then NONE
        else if String.sub (s2, i) = #"[" then SOME i
        else findBrack (i + 1)

      fun parsePathSegs (pathStr : string) : string option list option =
        let
          val segs = String.fields (fn c => c = #"/") pathStr
          fun one seg =
            let
              val t0 = trim seg
              val t = if String.isPrefix "child::" t0 then trim (String.extract (t0, 7, NONE)) else t0
            in
              if t = "*" then SOME NONE
              else if XmlName.isNCName t then SOME (SOME t)
              else NONE
            end
          fun all [] = SOME []
            | all (x :: xs) =
                (case (one x, all xs) of
                   (SOME a, SOME b) => SOME (a :: b)
                 | _ => NONE)
        in
          if null segs then NONE else all segs
        end
    in
      if n = 0 then NONE
      else
        case findBrack 0 of
          NONE =>
            (case parsePathSegs s2 of
               SOME ps => SOME (SimpleStep {descendant = isDesc, pathLocals = ps, predExpr = NONE, wrapCopyOf = isCopyOf})
             | NONE => NONE)
        | SOME bi =>
            if String.sub (s2, n - 1) <> #"]" then NONE
            else
              let
                val headPath = trim (String.substring (s2, 0, bi))
                val predSrc = trim (String.substring (s2, bi + 1, n - bi - 2))
              in
                case parsePathSegs headPath of
                  NONE => NONE
                | SOME ps =>
                    let val pe = SOME (XPath.compile sc predSrc) handle _ => NONE
                    in
                      case pe of
                        SOME c => SOME (SimpleStep {descendant = isDesc, pathLocals = ps, predExpr = SOME c, wrapCopyOf = isCopyOf})
                      | NONE => NONE
                    end
              end
    end

  fun matchStepAgainstAncStack (SimpleStep {descendant, pathLocals, ...}, ownerDepth : int, curDepth : int, stack : anc_entry list) : bool =
    let
      val k = List.length pathLocals
      val depthOk = if descendant then curDepth >= ownerDepth + k else curDepth = ownerDepth + k
      fun checkChain ([], _) = true
        | checkChain (optLoc :: restLocs, entry :: restAncs) =
            (case optLoc of NONE => true | SOME loc => #localName (#name entry) = loc) andalso
            checkChain (restLocs, restAncs)
        | checkChain (_ :: _, []) = false
    in
      depthOk andalso checkChain (List.rev pathLocals, stack)
    end

  (* Recognize O(1) streaming aggregates: count(step), sum(step/@attr),
     sum(step), avg(step/@attr), min(step/@attr), max(step/@attr) *)
  datatype agg_op = AggCount | AggSum | AggAvg | AggMin | AggMax

  type agg_spec = {
    opKind : agg_op,
    step : simple_step,
    attrLocal : string option
  }

  fun parseStreamingAggregate (sc : XPath.static_context, srcRaw : string) : agg_spec option =
    let
      val s = trim srcRaw
      val fnPrefixOpt =
        if String.isPrefix "count(" s andalso String.isSuffix ")" s then SOME (AggCount, 6)
        else if String.isPrefix "fn:count(" s andalso String.isSuffix ")" s then SOME (AggCount, 9)
        else if String.isPrefix "sum(" s andalso String.isSuffix ")" s then SOME (AggSum, 4)
        else if String.isPrefix "fn:sum(" s andalso String.isSuffix ")" s then SOME (AggSum, 7)
        else if String.isPrefix "avg(" s andalso String.isSuffix ")" s then SOME (AggAvg, 4)
        else if String.isPrefix "fn:avg(" s andalso String.isSuffix ")" s then SOME (AggAvg, 7)
        else if String.isPrefix "min(" s andalso String.isSuffix ")" s then SOME (AggMin, 4)
        else if String.isPrefix "fn:min(" s andalso String.isSuffix ")" s then SOME (AggMin, 7)
        else if String.isPrefix "max(" s andalso String.isSuffix ")" s then SOME (AggMax, 4)
        else if String.isPrefix "fn:max(" s andalso String.isSuffix ")" s then SOME (AggMax, 7)
        else NONE
    in
      case fnPrefixOpt of
        NONE => NONE
      | SOME (opKind, prefLen) =>
          let
            val inner = trim (String.substring (s, prefLen, size s - prefLen - 1))
            (* Check trailing /@attr *)
            val lenI = size inner
            fun findAttrTail i =
              if i + 1 >= lenI then NONE
              else if String.sub (inner, i) = #"/" andalso String.sub (inner, i + 1) = #"@" then SOME i
              else findAttrTail (i + 1)
            val (stepStr, attrOpt) =
              case findAttrTail 0 of
                SOME ai =>
                  let val aNm = trim (String.extract (inner, ai + 2, NONE))
                  in
                    if XmlName.isNCName aNm then (String.substring (inner, 0, ai), SOME aNm)
                    else (inner, NONE)
                  end
              | NONE => (inner, NONE)
          in
            case parseSimpleSelectStep (sc, stepStr) of
              SOME st => SOME {opKind = opKind, step = st, attrLocal = attrOpt}
            | NONE => NONE
          end
    end

  (* ---- Streaming Execution Engine ---- *)

  datatype consumer = Consumer of {
    onEvent : XmlStream.event * int -> unit,
    onEnd : unit -> unit
  }

  val skipConsumer : consumer = Consumer {onEvent = fn _ => (), onEnd = fn () => ()}

  fun verbatimConsumer (sink : event_sink) : consumer =
    Consumer {
      onEvent = fn (ev, _) => sink ev,
      onEnd = fn () => ()
    }

  (* Single-Pass Streaming Runtime *)
  fun runStreamable (rcfg : run_config,
                     ss : compiled_stylesheet,
                     initMode : XmlName.qname,
                     reader : XmlStream.reader,
                     writer : XmlStream.writer) : unit =
    let
      val maxDepth =
        case #limits rcfg of
          SOME l => #maxCallDepth l
        | NONE => SOME 256

      val maxSteps =
        case #limits rcfg of
          SOME l => #maxSteps l
        | NONE => SOME 10000000

      (* Initialize a lightweight XsltEval runtime_state for globals, functions, and small subtree evaluations *)
      val evalState : XsltEval.runtime_state = {
        ss = ss,
        runCfg = rcfg,
        sourceDoc = NONE,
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
      val () = XsltEval.resolveAllGlobals evalState

      val baseSc = XsltCompile.buildStaticContext (#nsMap ss, NONE, "http://www.w3.org/2005/xpath-functions/collation/codepoint", #baseUri ss)

      (* Ancestor stack: head = innermost open element *)
      val ancStack = ref ([] : anc_entry list)

      (* Live accumulator states: O(1) per accumulator *)
      type live_acc = {
        decl : accumulator_decl,
        value : Xdm.seq ref,
        hasStartElem : bool,
        hasEndElem : bool,
        hasLeafRule : bool
      }

      val qValue : XmlName.qname = {uri = NONE, localName = "value", prefix = NONE}

      fun makeBaseFrame (ctxOpt : Xdm.item option,
                         localVars : (XmlName.qname * Xdm.seq) list,
                         tunnel : (XmlName.qname * Xdm.seq) list,
                         mode : XmlName.qname,
                         pkg : string) : XsltEval.eval_frame = {
        st = evalState,
        contextItem = ctxOpt,
        contextPos = 1,
        contextSize = 1,
        currentItem = ctxOpt,
        localVars = localVars,
        tunnelParams = tunnel,
        currentMode = mode,
        activePkg = pkg,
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

      (* Forward-declared ref for live accumulator lookup inside XPath *)
      val liveAccsRef = ref ([] : live_acc list)

      fun lookupAccBefore (q : XmlName.qname) : Xdm.seq =
        let
          fun fromList pairs =
            case List.find (fn (aq, _) => XmlName.equalExpanded (aq, q)) pairs of
              SOME (_, v) => SOME v
            | NONE => NONE
        in
          case !ancStack of
            top :: _ =>
              (case fromList (#accBefore top) of
                 SOME v => v
               | NONE =>
                   case List.find (fn a => XmlName.equalExpanded (#name (#decl a), q)) (!liveAccsRef) of
                     SOME a => !(#value a)
                   | NONE => fail ("XTDE3340", "Undefined accumulator '" ^ XmlName.qualifiedName q ^ "'", NONE))
          | [] =>
              (case List.find (fn a => XmlName.equalExpanded (#name (#decl a), q)) (!liveAccsRef) of
                 SOME a => !(#value a)
               | NONE => fail ("XTDE3340", "Undefined accumulator '" ^ XmlName.qualifiedName q ^ "'", NONE))
        end

      fun lookupAccAfter (q : XmlName.qname) : Xdm.seq =
        case List.find (fn a => XmlName.equalExpanded (#name (#decl a), q)) (!liveAccsRef) of
          SOME a => !(#value a)
        | NONE => fail ("XTDE3340", "Undefined accumulator '" ^ XmlName.qualifiedName q ^ "'", NONE)

      (* Pre-built base XPath dynamic_context for single-pass streaming (avoids
         re-registering 30+ custom functions per record). Frame-dependent
         zero-arg functions read activeFrRef, updated on each buildStreamDc. *)
      val qFnBefore = {uri = SOME fnNs, localName = "accumulator-before", prefix = SOME "fn"}
      val qFnAfter = {uri = SOME fnNs, localName = "accumulator-after", prefix = SOME "fn"}
      val qFnCurrent = {uri = SOME fnNs, localName = "current", prefix = SOME "fn"}
      val qFnCopyOf = {uri = SOME fnNs, localName = "copy-of", prefix = SOME "fn"}
      val qFnSnapshot = {uri = SOME fnNs, localName = "snapshot", prefix = SOME "fn"}

      fun fnAccB (_, [nmSeq]) =
            let val q = XsltCompile.resolveQName (#nsMap ss, NONE, false, trim (XsltAvt.seqToSimpleString nmSeq), NONE)
            in lookupAccBefore q end
        | fnAccB _ = fail ("XPST0017", "accumulator-before expects 1 argument", NONE)

      fun fnAccA (_, [nmSeq]) =
            let val q = XsltCompile.resolveQName (#nsMap ss, NONE, false, trim (XsltAvt.seqToSimpleString nmSeq), NONE)
            in lookupAccAfter q end
        | fnAccA _ = fail ("XPST0017", "accumulator-after expects 1 argument", NONE)

      val activeFrRef = ref (makeBaseFrame (NONE, [], [], initMode, #pkgId ss))

      val cachedStreamBaseDc : XPath.dynamic_context =
        let
          val dc0 = XsltEval.buildDynamicContext (!activeFrRef)
          fun fnCur (_, []) =
                (case #currentItem (!activeFrRef) of
                   SOME it => Xdm.singleton it
                 | NONE => fail ("XTDE1360", "fn:current() called with no context item", NONE))
            | fnCur _ = fail ("XPST0017", "fn:current() takes 0 arguments", NONE)
          fun fnCp0 (_, []) =
                (case #contextItem (!activeFrRef) of
                   SOME (Xdm.Node n) => Xdm.singleton (Xdm.Node (Xdm.copySubtree n))
                 | SOME other => Xdm.singleton other
                 | NONE => fail ("XPDY0002", "fn:copy-of() requires a context item", NONE))
            | fnCp0 _ = fail ("XPST0017", "fn:copy-of() expects 0 or 1 arguments", NONE)
          fun fnSn0 (_, []) =
                (case #contextItem (!activeFrRef) of
                   SOME (Xdm.Node n) => Xdm.singleton (Xdm.Node (XsltEval.makeSnapshotNode n))
                 | SOME other => Xdm.singleton other
                 | NONE => fail ("XPDY0002", "fn:snapshot() requires a context item", NONE))
            | fnSn0 _ = fail ("XPST0017", "fn:snapshot() expects 0 or 1 arguments", NONE)
        in
          XPath.withCustomFunction (qFnAfter, 1, fnAccA)
            (XPath.withCustomFunction (qFnBefore, 1, fnAccB)
              (XPath.withCustomFunction (qFnCurrent, 0, fnCur)
                (XPath.withCustomFunction (qFnCopyOf, 0, fnCp0)
                  (XPath.withCustomFunction (qFnSnapshot, 0, fnSn0) dc0))))
        end

      (* Build XPath dynamic_context with streaming accumulator-before / accumulator-after hooks *)
      fun buildStreamDc (fr : XsltEval.eval_frame) : XPath.dynamic_context =
        if #activePkg fr = #pkgId ss
           andalso not (Option.isSome (#origFunction fr))
           andalso not (Option.isSome (#currentGroup fr))
           andalso not (Option.isSome (#currentMergeGroup fr))
           andalso not (Option.isSome (#regexGroups fr)) then
          let
            val () = activeFrRef := fr
            val d1 =
              case #contextItem fr of
                SOME it => XPath.withContextItem it cachedStreamBaseDc
              | NONE => cachedStreamBaseDc
            val d2 =
              case #currentItem fr of
                SOME it => XPath.withCurrentItem it d1
              | NONE => d1
            val d3 =
              if #contextPos fr = 1 andalso #contextSize fr = 1 then d2
              else XPath.withContextPosition (#contextPos fr, #contextSize fr) d2
          in
            List.foldl (fn ((q, v), d) => XPath.withVariable (q, v) d) d3 (#localVars fr)
          end
        else
          let val dc0 = XsltEval.buildDynamicContext fr
          in
            XPath.withCustomFunction (qFnAfter, 1, fnAccA)
              (XPath.withCustomFunction (qFnBefore, 1, fnAccB) dc0)
          end

      (* Pre-compute which templates are purely motionless (no consuming ops,
         no accumulator-after) so hot-path streaming records skip runtime
         streamability re-analysis. *)
      val tplMotionlessFlags : (int * bool) list =
        List.map (fn (TemplateDecl t) =>
          let
            val ve0 = List.map (fn p => (#localName (#name p), XsltStreamability.Grounded)) (#params t)
            val (_, sw) = XsltStreamability.analyzeSeqCtor (XsltStreamability.Striding, ve0, #body t)
            val isMot = sw = XsltStreamability.Motionless andalso not (List.exists instrMentionsAccAfter (#body t))
          in
            (#declOrder t, isMot)
          end
        ) (#templates ss)

      fun isTplMotionless (declOrd : int) : bool =
        case List.find (fn (ord, _) => ord = declOrd) tplMotionlessFlags of
          SOME (_, b) => b
        | NONE => false

      fun evalStreamXPath (fr : XsltEval.eval_frame, xp : xp_expr) : Xdm.seq =
        XsltEval.evalXPath (buildStreamDc fr, xp)

      fun evalStreamEbv (fr : XsltEval.eval_frame, xp : xp_expr) : bool =
        XPathEval.ebv (evalStreamXPath (fr, xp)) handle ex => XsltEval.wrapXPathExn ex

      fun evalStreamAvt (fr : XsltEval.eval_frame, a : avt) : string =
        XsltAvt.evalAvt (buildStreamDc fr, a) handle ex => XsltEval.wrapXPathExn ex

      (* Evaluate a motionless or grounded sequence constructor using streaming accumulator hooks *)
      fun evalGroundedInstrs (fr : XsltEval.eval_frame, instrs : instr list) : Xdm.seq =
        let
          (* Evaluate each instruction with streaming accumulator overrides active when possible *)
          fun runSeq (curFr, []) = Xdm.empty
            | runSeq (curFr, IVar {name, select, body, asType, ...} :: rest) =
                let
                  val raw =
                    case select of
                      SOME xp => evalStreamXPath (curFr, xp)
                    | NONE =>
                        if null body then
                          (case asType of SOME _ => Xdm.empty | NONE => XsltEval.mkStringSeq "")
                        else
                          case asType of
                            SOME _ => evalGroundedInstrs (curFr, body)
                          | NONE => Xdm.singleton (Xdm.Node (XsltEval.buildDocumentFromSeq (#baseUri ss, evalGroundedInstrs (curFr, body))))
                  val v = XsltEval.coerceIf (asType, raw)
                in
                  runSeq (XsltEval.withLocalVar (name, v) curFr, rest)
                end
            | runSeq (curFr, i :: rest) =
                let
                  val v1 =
                    case i of
                      ISpanned (inner, _) => evalGroundedInstrs (curFr, [inner])
                    | IText {text, ...} =>
                        if text = "" then Xdm.empty else Xdm.singleton (Xdm.Node (Xdm.makeText text))
                    | ITvt a =>
                        (XsltAvt.evalTvt (buildStreamDc curFr, a) handle ex => XsltEval.wrapXPathExn ex)
                    | IValueOf {select, body, separator, ...} =>
                        let
                          val (items, defSep) =
                            case select of
                              SOME xp => (Xdm.toList (evalStreamXPath (curFr, xp)), " ")
                            | NONE => (Xdm.toList (evalGroundedInstrs (curFr, body)), "")
                          val sep = case separator of SOME a => evalStreamAvt (curFr, a) | NONE => defSep
                          val txt = XsltEval.simpleContent (items, sep)
                        in
                          if txt = "" then Xdm.empty else Xdm.singleton (Xdm.Node (Xdm.makeText txt))
                        end
                    | ISequence {select, body} =>
                        (case select of
                           SOME xp => evalStreamXPath (curFr, xp)
                         | NONE => evalGroundedInstrs (curFr, body))
                    | ILiteralElem {name, namespaces, attrs, useAttrSets, valSpec, body} =>
                        let
                          val setItems = XsltEval.evalAttrSets (curFr, useAttrSets, [])
                          val evaledAttrs =
                            List.map (fn (aq, a) => Xdm.Node (Xdm.makeAttribute {name = aq, value = evalStreamAvt (curFr, a)})) attrs
                          val bodyItems = Xdm.toList (evalGroundedInstrs (curFr, body))
                          val (rawAttrs, rawNs, kids) = XsltEval.buildComplexContent (setItems @ evaledAttrs @ bodyItems, [], namespaces, true)
                          val (finalAttrs, finalNs) = XsltEval.fixupElementAttrsAndNs (name, rawAttrs, rawNs)
                          val el = Xdm.makeElement {name = name, attributes = finalAttrs, namespaces = finalNs, children = kids, baseUri = #baseUri ss}
                        in
                          Xdm.singleton (Xdm.Node (XsltEval.applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, el)))
                        end
                    | IElement {name, namespace, useAttrSets, valSpec, body, nsContext, defaultNs} =>
                        let
                          val nmStr = evalStreamAvt (curFr, name)
                          val nsOpt = Option.map (fn a => evalStreamAvt (curFr, a)) namespace
                          val q = XsltEval.resolveDynamicQName (nmStr, nsOpt, nsContext, defaultNs, false)
                          val setItems = XsltEval.evalAttrSets (curFr, useAttrSets, [])
                          val bodyItems = Xdm.toList (evalGroundedInstrs (curFr, body))
                          val (rawAttrs, rawNs, kids) = XsltEval.buildComplexContent (setItems @ bodyItems, [], [], true)
                          val (finalAttrs, finalNs) = XsltEval.fixupElementAttrsAndNs (q, rawAttrs, rawNs)
                          val el = Xdm.makeElement {name = q, attributes = finalAttrs, namespaces = finalNs, children = kids, baseUri = #baseUri ss}
                        in
                          Xdm.singleton (Xdm.Node (XsltEval.applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, el)))
                        end
                    | IAttribute {name, namespace, select, body, separator, valSpec, nsContext} =>
                        let
                          val nmStr = evalStreamAvt (curFr, name)
                          val nsOpt = Option.map (fn a => evalStreamAvt (curFr, a)) namespace
                          val q = XsltEval.resolveDynamicQName (nmStr, nsOpt, nsContext, NONE, true)
                          val (items, defSep) =
                            case select of
                              SOME xp => (Xdm.toList (evalStreamXPath (curFr, xp)), " ")
                            | NONE => (Xdm.toList (evalGroundedInstrs (curFr, body)), "")
                          val sep = case separator of SOME a => evalStreamAvt (curFr, a) | NONE => defSep
                          val attrN = Xdm.makeAttribute {name = q, value = XsltEval.simpleContent (items, sep)}
                        in
                          Xdm.singleton (Xdm.Node (XsltEval.applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, attrN)))
                        end
                    | IIf {test, body} =>
                        if evalStreamEbv (curFr, test) then evalGroundedInstrs (curFr, body) else Xdm.empty
                    | IChoose {whens, otherwise} =>
                        let
                          fun pick [] = (case otherwise of SOME b => evalGroundedInstrs (curFr, b) | NONE => Xdm.empty)
                            | pick ((t, b) :: ws) = if evalStreamEbv (curFr, t) then evalGroundedInstrs (curFr, b) else pick ws
                        in pick whens end
                    | ICopyOf {select, valSpec, ...} =>
                        let
                          val seq = evalStreamXPath (curFr, select)
                          fun cpItem (Xdm.Node n) =
                                let val cp = Xdm.copySubtree n
                                in
                                  if Option.isSome (#validation valSpec) orelse Option.isSome (#typeName valSpec) then
                                    Xdm.Node (XsltEval.applyNodeValidation (#schemas ss, #defaultValidation ss, valSpec, cp))
                                  else Xdm.Node cp
                                end
                            | cpItem it = it
                        in
                          Xdm.fromList (List.map cpItem (Xdm.toList seq))
                        end
                    | INextIteration {params} =>
                        let
                          fun evalWp wp =
                            let
                              val raw =
                                case #select wp of
                                  SOME xp => evalStreamXPath (curFr, xp)
                                | NONE =>
                                    if null (#body wp) then XsltEval.mkStringSeq ""
                                    else
                                      case #asType wp of
                                        SOME _ => evalGroundedInstrs (curFr, #body wp)
                                      | NONE => Xdm.singleton (Xdm.Node (XsltEval.buildDocumentFromSeq (#baseUri ss, evalGroundedInstrs (curFr, #body wp))))
                            in XsltEval.coerceIf (#asType wp, raw) end
                          val updates = List.map (fn wp => (#name wp, evalWp wp)) params
                        in
                          raise XsltEval.IterSignal (Xdm.empty, XsltEval.SigNext updates)
                        end
                    | IBreak {select, body} =>
                        let
                          val brkVal =
                            case select of
                              SOME xp => evalStreamXPath (curFr, xp)
                            | NONE => evalGroundedInstrs (curFr, body)
                        in
                          raise XsltEval.IterSignal (Xdm.empty, XsltEval.SigBreak brkVal)
                        end
                    | _ => XsltEval.evalInstr (curFr, i)
                in
                  (let val v2 = runSeq (curFr, rest)
                   in Xdm.append (v1, v2) end)
                  handle XsltEval.IterSignal (partial, sigVal) =>
                    raise XsltEval.IterSignal (Xdm.append (v1, partial), sigVal)
                end
        in
          runSeq (fr, instrs)
        end

      (* Initialize streamable accumulators *)
      val () =
        let
          val initFr = makeBaseFrame (NONE, [], [], initMode, #pkgId ss)
          val accs =
            List.map (fn ad =>
              let
                val v0 = XsltEval.coerceIf (#asType ad, evalStreamXPath (initFr, #initialValue ad))
                val hasSE = List.exists (fn r => #phase r = PhaseStart andalso patCanMatchKind (#matchPat r, Xdm.ElementNode, NONE)) (#rules ad)
                val hasEE = List.exists (fn r => #phase r = PhaseEnd andalso patCanMatchKind (#matchPat r, Xdm.ElementNode, NONE)) (#rules ad)
                val hasL = List.exists (fn r => patCanMatchKind (#matchPat r, Xdm.TextNode, NONE) orelse
                                                patCanMatchKind (#matchPat r, Xdm.CommentNode, NONE) orelse
                                                patCanMatchKind (#matchPat r, Xdm.PINode, NONE)) (#rules ad)
              in
                {decl = ad, value = ref v0, hasStartElem = hasSE, hasEndElem = hasEE, hasLeafRule = hasL}
              end) (#accumulators ss)
        in
          liveAccsRef := accs
        end

      val allAccs = !liveAccsRef
      val startElemAccs = List.filter #hasStartElem allAccs
      val endElemAccs = List.filter #hasEndElem allAccs
      val leafAccs = List.filter #hasLeafRule allAccs

      fun runAccPhase (accs : live_acc list, phase : acc_phase, k : Xdm.node_kind, qOpt : XmlName.qname option, getStub : unit -> Xdm.node) : unit =
        if null accs then ()
        else
          let
            val stubRef = ref (NONE : Xdm.node option)
            fun getNode () =
              case !stubRef of
                SOME n => n
              | NONE => let val n = getStub () in stubRef := SOME n; n end
          in
            List.app (fn a =>
              let
                val ad = #decl a
                val candRules =
                  List.filter (fn r =>
                    #phase r = phase andalso patCanMatchKind (#matchPat r, k, qOpt)
                  ) (#rules ad)
              in
                if null candRules then ()
                else
                  let
                    val curVal = !(#value a)
                    fun ruleMatches r =
                      case fastSimplePatMatch (#matchPat r, k, qOpt) of
                        SOME b => b
                      | NONE =>
                          let
                            val n = getNode ()
                            val rFr = XsltEval.withLocalVar (qValue, curVal) (makeBaseFrame (SOME (Xdm.Node n), [], [], initMode, #ownerPkg ad))
                          in
                            XsltPattern.matchesWithSchemas (#schemas ss, buildStreamDc rFr, #matchPat r, Xdm.Node n)
                          end
                    val matched = List.filter ruleMatches candRules
                  in
                    case matched of
                      [] => ()
                    | _ =>
                        let
                          val sorted = XsltEval.stableSort (fn (r1, r2) =>
                            case Real.compare (XsltPattern.defaultPriority (#matchPat r2), XsltPattern.defaultPriority (#matchPat r1)) of
                              EQUAL => Int.compare (#declOrder r2, #declOrder r1)
                            | ord => ord) matched
                          val best = List.hd sorted
                          val n = getNode ()
                          val rFr = XsltEval.withLocalVar (qValue, curVal) (makeBaseFrame (SOME (Xdm.Node n), [], [], initMode, #ownerPkg ad))
                          val nextV =
                            case #select best of
                              SOME xp => evalStreamXPath (rFr, xp)
                            | NONE => evalGroundedInstrs (rFr, #body best)
                        in
                          #value a := XsltEval.coerceIf (#asType ad, nextV)
                        end
                  end
              end
            ) accs
          end

      fun snapshotAccValues () : (XmlName.qname * Xdm.seq) list =
        List.map (fn a => (#name (#decl a), !(#value a))) allAccs

      (* ---- Template Matching on Streamed Node ---- *)

      fun findMatchingTemplate (mode : XmlName.qname,
                                k : Xdm.node_kind,
                                qOpt : XmlName.qname option,
                                getStub : unit -> Xdm.node,
                                tunnel : (XmlName.qname * Xdm.seq) list) : template_decl option =
        let
          val effMode =
            if XmlName.equalExpanded (mode, modeDefault) then #defaultMode ss else mode
          val modeDecl = XsltEval.resolveModeDecl (ss, effMode)
          val stubRef = ref (NONE : Xdm.node option)
          fun getNode () =
            case !stubRef of
              SOME n => n
            | NONE => let val n = getStub () in stubRef := SOME n; n end

          fun modeMatches (TemplateDecl t) =
            List.exists (fn m => XmlName.equalExpanded (m, effMode) orelse XmlName.equalExpanded (m, modeAll)) (#modes t)

          val candidates =
            List.filter (fn (t as TemplateDecl tr) =>
              modeMatches t andalso
              (case #matchPat tr of
                 NONE => false
               | SOME pat =>
                   if not (patCanMatchKind (pat, k, qOpt)) then false
                   else
                     case fastSimplePatMatch (pat, k, qOpt) of
                       SOME b => b
                     | NONE =>
                         let
                           val n = getNode ()
                           val fr = makeBaseFrame (SOME (Xdm.Node n), [], tunnel, effMode, #ownerPkg tr)
                         in
                           XsltPattern.matchesWithSchemas (#schemas ss, buildStreamDc fr, pat, Xdm.Node n)
                         end)
            ) (#templates ss)

          val ranked =
            XsltEval.stableSort (fn (TemplateDecl a, TemplateDecl b) =>
              case Int.compare (#importPrec b, #importPrec a) of
                EQUAL =>
                  (case Real.compare (#priority b, #priority a) of
                     EQUAL => Int.compare (#declOrder b, #declOrder a)
                   | ord => ord)
              | ord => ord) candidates
        in
          case ranked of
            [] => NONE
          | (t1 as TemplateDecl r1) :: rest =>
              (case (#onMultipleMatch modeDecl, rest) of
                 (FailOnMultipleMatch, TemplateDecl r2 :: _) =>
                   if #importPrec r1 = #importPrec r2 andalso Real.== (#priority r1, #priority r2) then
                     fail ("XTDE0540", "Ambiguous rule match with on-multiple-match='fail'", NONE)
                   else SOME t1
               | _ => SOME t1)
        end

      (* ---- Subtree Capture Consumer (Single Record Only!) ---- *)

      fun makeSubtreeCaptureConsumer (ownerDepth : int,
                                      isDocRoot : bool,
                                      rootEntryOpt : anc_entry option,
                                      parentAncs : anc_entry list,
                                      onTreeReady : Xdm.node -> unit) : consumer =
        let
          (* Local stack of (name, attrs, namespaces, revChildren) *)
          type open_el = {
            name : XmlName.qname,
            attrs : Xdm.node list,
            namespaces : (string option * string) list,
            kidsRev : Xdm.node list ref
          }
          val rootKids = ref ([] : Xdm.node list)
          val elStack = ref ([] : open_el list)

          fun addChild (nd : Xdm.node) =
            case !elStack of
              top :: _ => #kidsRev top := nd :: !(#kidsRev top)
            | [] => rootKids := nd :: !rootKids

          fun onEv (ev : XmlStream.event, _ : int) =
            case ev of
              XmlStream.StartElement {name, namespaces, attributes, ...} =>
                let
                  val parentNs =
                    case !elStack of
                      top :: _ => #namespaces top
                    | [] => (case rootEntryOpt of SOME re => #namespaces re | NONE => [])
                  val mergedNs = mergeNsScope (parentNs, namespaces)
                  val xAttrs = rawAttrsToXdm attributes
                in
                  elStack := {name = name, attrs = xAttrs, namespaces = mergedNs, kidsRev = ref []} :: !elStack
                end
            | XmlStream.EndElement _ =>
                (case !elStack of
                   top :: rest =>
                     let
                       val finished = Xdm.makeElement {
                         name = #name top,
                         attributes = #attrs top,
                         namespaces = #namespaces top,
                         children = List.rev (!(#kidsRev top)),
                         baseUri = NONE
                       }
                     in
                       elStack := rest;
                       addChild finished
                     end
                 | [] => ())
            | XmlStream.Characters {text, ...} =>
                if text <> "" then addChild (Xdm.makeText text) else ()
            | XmlStream.Comment s => addChild (Xdm.makeComment s)
            | XmlStream.PI {target, data} => addChild (Xdm.makePI {target = target, data = data})
            | _ => ()

          fun onEnd () =
            let
              val kids = List.rev (!rootKids)
              val built =
                if isDocRoot then
                  Xdm.makeDocument {baseUri = #baseUri ss, children = kids}
                else
                  case rootEntryOpt of
                    SOME re =>
                      let
                        val el = Xdm.makeElement {
                          name = #name re,
                          attributes = rawAttrsToXdm (#attrs re),
                          namespaces = #namespaces re,
                          children = kids,
                          baseUri = NONE
                        }
                      in
                        wrapWithAncestors (parentAncs, el)
                      end
                  | NONE => Xdm.makeDocument {baseUri = NONE, children = kids}
              val _ = ownerDepth
            in
              onTreeReady built
            end
        in
          Consumer {onEvent = onEv, onEnd = onEnd}
        end

      (* ---- Streaming Aggregate Consumer (O(1) Memory) ---- *)

      fun makeAggregateConsumer (spec : agg_spec,
                                 ownerDepth : int,
                                 fr : XsltEval.eval_frame,
                                 onResult : Xdm.seq -> unit) : consumer =
        let
          val step as SimpleStep {predExpr, ...} = #step spec
          val cnt = ref (IntInf.fromInt 0)
          val sumDec = ref XdmDecimal.zero
          val minDec = ref (NONE : XdmDecimal.decimal option)
          val maxDec = ref (NONE : XdmDecimal.decimal option)
          val useDouble = ref false
          val hasNaN = ref false
          val sumDbl = ref 0.0
          val minDbl = ref (NONE : real option)
          val maxDbl = ref (NONE : real option)
          val collectingTextDepth = ref (NONE : int option)
          val textBuf = ref ([] : string list)

          fun switchToDouble () =
            if !useDouble then ()
            else
              (useDouble := true;
               sumDbl := XdmDecimal.toReal (!sumDec);
               minDbl := Option.map XdmDecimal.toReal (!minDec);
               maxDbl := Option.map XdmDecimal.toReal (!maxDec))

          fun addDoubleVal (rv : real) =
            (cnt := !cnt + IntInf.fromInt 1;
             if Real.isNan rv then hasNaN := true
             else
               (switchToDouble ();
                sumDbl := !sumDbl + rv;
                if Real.isNan (!sumDbl) then hasNaN := true else ();
                (case !minDbl of
                   NONE => minDbl := SOME rv
                 | SOME m => if Real.< (rv, m) then minDbl := SOME rv else ());
                (case !maxDbl of
                   NONE => maxDbl := SOME rv
                 | SOME m => if Real.> (rv, m) then maxDbl := SOME rv else ())))

          fun addDecimalVal (d : XdmDecimal.decimal) =
            if !useDouble then addDoubleVal (XdmDecimal.toReal d)
            else
              (cnt := !cnt + IntInf.fromInt 1;
               sumDec := XdmDecimal.add (!sumDec, d);
               (case !minDec of
                  NONE => minDec := SOME d
                | SOME m => if XdmDecimal.compare (d, m) = LESS then minDec := SOME d else ());
               (case !maxDec of
                  NONE => maxDec := SOME d
                | SOME m => if XdmDecimal.compare (d, m) = GREATER then maxDec := SOME d else ()))

          fun addNumericStr (s : string) =
            let val tr = trim s
            in
              case XdmDecimal.fromString tr of
                SOME dv => addDecimalVal dv
              | NONE =>
                  let
                    val rv =
                      case #value (XdmAtomic.parseLexical (XdmAtomic.Double, tr)) of
                        XdmAtomic.ADouble r => r
                      | _ => fail ("FORG0001", "Non-numeric value '" ^ s ^ "' in streaming aggregate", NONE)
                      handle XdmAtomic.CastError _ =>
                        fail ("FORG0001", "Non-numeric value '" ^ s ^ "' in streaming aggregate", NONE)
                  in
                    if Real.isNan rv orelse not (Real.isFinite rv) then addDoubleVal rv
                    else
                      case XdmDecimal.fromReal rv of
                        SOME dv => addDecimalVal dv
                      | NONE => addDoubleVal rv
                  end
            end

          fun elemMatches (d : int) : bool =
            if not (matchStepAgainstAncStack (step, ownerDepth, d, !ancStack)) then false
            else
              case predExpr of
                NONE => true
              | SOME pe =>
                  let
                    val stub = buildCurrentElemStub (!ancStack)
                    val pFr = XsltEval.withFocus (SOME (Xdm.Node stub), 1, 1, true) fr
                  in
                    XPathEval.ebv (XPath.evaluate (buildStreamDc pFr) pe)
                      handle ex => XsltEval.wrapXPathExn ex
                  end

          fun onEv (ev : XmlStream.event, d : int) =
            case ev of
              XmlStream.StartElement {attributes, ...} =>
                if elemMatches d then
                  (case #attrLocal spec of
                     SOME aLoc =>
                       (case List.find (fn a => #localName (#name a) = aLoc) attributes of
                          SOME a =>
                            if #opKind spec = AggCount then cnt := !cnt + IntInf.fromInt 1
                            else addNumericStr (#value a)
                        | NONE => ())
                   | NONE =>
                       if #opKind spec = AggCount then cnt := !cnt + IntInf.fromInt 1
                       else (collectingTextDepth := SOME d; textBuf := []))
                else ()
            | XmlStream.Characters {text, ...} =>
                (case !collectingTextDepth of
                   SOME _ => textBuf := text :: !textBuf
                 | NONE => ())
            | XmlStream.EndElement _ =>
                (case !collectingTextDepth of
                   SOME cd =>
                     if d = cd then
                       (addNumericStr (String.concat (List.rev (!textBuf)));
                        collectingTextDepth := NONE;
                        textBuf := [])
                     else ()
                 | NONE => ())
            | _ => ()

          fun onEnd () =
            let
              val nanSeq =
                Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Double, XdmAtomic.ADouble (0.0 / 0.0))))
              val seq =
                case #opKind spec of
                  AggCount =>
                    Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger (!cnt))))
                | AggSum =>
                    if !cnt = IntInf.fromInt 0 then
                      Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Integer, XdmAtomic.AInteger (IntInf.fromInt 0))))
                    else if !hasNaN then nanSeq
                    else if !useDouble then
                      Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Double, XdmAtomic.ADouble (!sumDbl))))
                    else
                      Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Decimal, XdmAtomic.ADecimal (!sumDec))))
                | AggAvg =>
                    if !cnt = IntInf.fromInt 0 then Xdm.empty
                    else if !hasNaN then nanSeq
                    else if !useDouble then
                      Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Double, XdmAtomic.ADouble (!sumDbl / Real.fromLargeInt (!cnt)))))
                    else
                      let val q = XdmDecimal.divWithPrecision 18 (!sumDec, XdmDecimal.fromIntInf (!cnt))
                      in Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Decimal, XdmAtomic.ADecimal q))) end
                | AggMin =>
                    if !cnt = IntInf.fromInt 0 then Xdm.empty
                    else if !hasNaN then nanSeq
                    else if !useDouble then
                      (case !minDbl of
                         NONE => Xdm.empty
                       | SOME r => Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Double, XdmAtomic.ADouble r))))
                    else
                      (case !minDec of
                         NONE => Xdm.empty
                       | SOME d => Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Decimal, XdmAtomic.ADecimal d))))
                | AggMax =>
                    if !cnt = IntInf.fromInt 0 then Xdm.empty
                    else if !hasNaN then nanSeq
                    else if !useDouble then
                      (case !maxDbl of
                         NONE => Xdm.empty
                       | SOME r => Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Double, XdmAtomic.ADouble r))))
                    else
                      (case !maxDec of
                         NONE => Xdm.empty
                       | SOME d => Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Decimal, XdmAtomic.ADecimal d))))
            in
              onResult seq
            end
        in
          Consumer {onEvent = onEv, onEnd = onEnd}
        end

      (* ---- Streaming Instruction Split & Recursive Composable Execution ---- *)

      fun startSeqCtor (fr : XsltEval.eval_frame,
                        ve : XsltStreamability.var_env,
                        instrs : instr list,
                        ownerDepth : int,
                        isDocRoot : bool,
                        sink : event_sink,
                        onDone : unit -> unit) : consumer =
        let
          (* Split leading motionless instructions (without accumulator-after)
             from the single consuming instruction (if any) and trailing
             post-descent instructions! *)
          fun split ([], curFr, curVe) = (curFr, curVe, NONE, [])
            | split (IVar {name, select, body, asType, valSpec} :: rest, curFr, curVe) =
                let
                  val isCons =
                    case select of
                      SOME xp =>
                        let val (_, sw) = XsltStreamability.analyzeXPath (XsltStreamability.Striding, curVe, #src xp)
                        in sw <> XsltStreamability.Motionless orelse exprMentionsAccAfter (#src xp) end
                    | NONE =>
                        let val (_, sw) = XsltStreamability.analyzeSeqCtor (XsltStreamability.Striding, curVe, body)
                        in sw <> XsltStreamability.Motionless orelse List.exists instrMentionsAccAfter body end
                in
                  if isCons then
                    (curFr, curVe, SOME (IVar {name = name, select = select, body = body, asType = asType, valSpec = valSpec}), rest)
                  else
                    let
                      val raw =
                        case select of
                          SOME xp => evalStreamXPath (curFr, xp)
                        | NONE =>
                            if null body then (case asType of SOME _ => Xdm.empty | NONE => XsltEval.mkStringSeq "")
                            else
                              case asType of
                                SOME _ => evalGroundedInstrs (curFr, body)
                              | NONE => Xdm.singleton (Xdm.Node (XsltEval.buildDocumentFromSeq (#baseUri ss, evalGroundedInstrs (curFr, body))))
                      val v = XsltEval.coerceIf (asType, raw)
                    in
                      split (rest, XsltEval.withLocalVar (name, v) curFr, (#localName name, XsltStreamability.Grounded) :: curVe)
                    end
                end
            | split (i :: rest, curFr, curVe) =
                let
                  val (_, sw) = XsltStreamability.analyzeInstr (XsltStreamability.Striding, curVe, i)
                in
                  if sw = XsltStreamability.Motionless andalso not (instrMentionsAccAfter i) then
                    (emitSeqToSink (sink, evalGroundedInstrs (curFr, [i]));
                     split (rest, curFr, curVe))
                  else if sw = XsltStreamability.Motionless then
                    (* Motionless but uses accumulator-after: defer entire tail to post-descent! *)
                    (curFr, curVe, NONE, i :: rest)
                  else
                    (curFr, curVe, SOME i, rest)
                end

          val (midFr, midVe, consOpt, postInstrs) = split (instrs, fr, ve)

          fun runPost () =
            (if not (null postInstrs) then
               emitSeqToSink (sink, evalGroundedInstrs (midFr, postInstrs))
             else ();
             onDone ())

          fun startSubtreeFallback (allInstrs : instr list) : consumer =
            let
              val (reOpt, parAncs) =
                case !ancStack of
                  top :: rest => (SOME top, rest)
                | [] => (NONE, [])
            in
              makeSubtreeCaptureConsumer (ownerDepth, isDocRoot, reOpt, parAncs, fn capturedNode =>
                let
                  val gFr = XsltEval.withFocus (SOME (Xdm.Node capturedNode), 1, 1, true) midFr
                  val res = evalGroundedInstrs (gFr, allInstrs)
                in
                  emitSeqToSink (sink, res);
                  onDone ()
                end)
            end
        in
          case consOpt of
            NONE =>
              Consumer {onEvent = fn _ => (), onEnd = runPost}

          | SOME (ISpanned (inner, _)) =>
              startSeqCtor (midFr, midVe, inner :: postInstrs, ownerDepth, isDocRoot, sink, onDone)

          | SOME (IIf {test, body}) =>
              if evalStreamEbv (midFr, test) then
                startSeqCtor (midFr, midVe, body @ postInstrs, ownerDepth, isDocRoot, sink, onDone)
              else
                Consumer {onEvent = fn _ => (), onEnd = runPost}

          | SOME (IChoose {whens, otherwise}) =>
              let
                fun pick [] = Option.getOpt (otherwise, [])
                  | pick ((t, b) :: ws) = if evalStreamEbv (midFr, t) then b else pick ws
                val chosen = pick whens
              in
                startSeqCtor (midFr, midVe, chosen @ postInstrs, ownerDepth, isDocRoot, sink, onDone)
              end

          | SOME (ILiteralElem {name, namespaces, attrs, useAttrSets, valSpec, body}) =>
              if Option.isSome (#validation valSpec) orelse Option.isSome (#typeName valSpec) orelse #defaultValidation ss <> ValStrip then
                startSubtreeFallback (ILiteralElem {name = name, namespaces = namespaces, attrs = attrs, useAttrSets = useAttrSets, valSpec = valSpec, body = body} :: postInstrs)
              else
                let
                  val setAttrs =
                    List.mapPartial (fn Xdm.Node n =>
                      if Xdm.nodeKind n = Xdm.AttributeNode then
                        SOME {name = valOf (Xdm.nodeName n), value = Xdm.stringValue n, attrType = XmlDtd.CData, specified = true}
                      else NONE | _ => NONE) (XsltEval.evalAttrSets (midFr, useAttrSets, []))
                  val lreAttrs =
                    List.map (fn (aq, a) => {name = aq, value = evalStreamAvt (midFr, a), attrType = XmlDtd.CData, specified = true}) attrs
                  (* Also consume any leading motionless xsl:attribute instructions *)
                  fun pullLeadingAttrs (IAttribute a :: rest, acc) =
                        let val (_, sw) = XsltStreamability.analyzeInstr (XsltStreamability.Striding, midVe, IAttribute a)
                        in
                          if sw = XsltStreamability.Motionless andalso not (instrMentionsAccAfter (IAttribute a)) then
                            let val aSeq = evalGroundedInstrs (midFr, [IAttribute a])
                                val rawA =
                                  List.mapPartial (fn Xdm.Node n =>
                                    if Xdm.nodeKind n = Xdm.AttributeNode then
                                      SOME {name = valOf (Xdm.nodeName n), value = Xdm.stringValue n, attrType = XmlDtd.CData, specified = true}
                                    else NONE | _ => NONE) (Xdm.toList aSeq)
                            in pullLeadingAttrs (rest, acc @ rawA) end
                          else (acc, IAttribute a :: rest)
                        end
                    | pullLeadingAttrs (rest, acc) = (acc, rest)
                  val (extraAttrs, remBody) = pullLeadingAttrs (body, [])
                  val allAttrs =
                    List.foldl (fn (a, acc) =>
                      List.filter (fn b => not (XmlName.equalExpanded (#name b, #name a))) acc @ [a]
                    ) [] (setAttrs @ lreAttrs @ extraAttrs)
                  val nss =
                    List.mapPartial (fn (pOpt, u) =>
                      if pOpt = SOME "xml" andalso u = XmlName.xmlNamespace then NONE
                      else SOME {prefix = pOpt, uri = u}
                    ) namespaces
                in
                  sink (XmlStream.StartElement {name = name, namespaces = nss, attributes = allAttrs, empty = false});
                  startSeqCtor (midFr, midVe, remBody, ownerDepth, isDocRoot, sink, fn () =>
                    (sink (XmlStream.EndElement name); runPost ()))
                end

          | SOME (IElement {name, namespace, useAttrSets, valSpec, body, nsContext, defaultNs}) =>
              if Option.isSome (#validation valSpec) orelse Option.isSome (#typeName valSpec) orelse #defaultValidation ss <> ValStrip then
                startSubtreeFallback (IElement {name = name, namespace = namespace, useAttrSets = useAttrSets, valSpec = valSpec, body = body, nsContext = nsContext, defaultNs = defaultNs} :: postInstrs)
              else
                let
                  val nmStr = evalStreamAvt (midFr, name)
                  val nsOpt = Option.map (fn a => evalStreamAvt (midFr, a)) namespace
                  val q = XsltEval.resolveDynamicQName (nmStr, nsOpt, nsContext, defaultNs, false)
                  val setAttrs =
                    List.mapPartial (fn Xdm.Node n =>
                      if Xdm.nodeKind n = Xdm.AttributeNode then
                        SOME {name = valOf (Xdm.nodeName n), value = Xdm.stringValue n, attrType = XmlDtd.CData, specified = true}
                      else NONE | _ => NONE) (XsltEval.evalAttrSets (midFr, useAttrSets, []))
                  fun pullLeadingAttrs (IAttribute a :: rest, acc) =
                        let val (_, sw) = XsltStreamability.analyzeInstr (XsltStreamability.Striding, midVe, IAttribute a)
                        in
                          if sw = XsltStreamability.Motionless andalso not (instrMentionsAccAfter (IAttribute a)) then
                            let val aSeq = evalGroundedInstrs (midFr, [IAttribute a])
                                val rawA =
                                  List.mapPartial (fn Xdm.Node n =>
                                    if Xdm.nodeKind n = Xdm.AttributeNode then
                                      SOME {name = valOf (Xdm.nodeName n), value = Xdm.stringValue n, attrType = XmlDtd.CData, specified = true}
                                    else NONE | _ => NONE) (Xdm.toList aSeq)
                            in pullLeadingAttrs (rest, acc @ rawA) end
                          else (acc, IAttribute a :: rest)
                        end
                    | pullLeadingAttrs (rest, acc) = (acc, rest)
                  val (extraAttrs, remBody) = pullLeadingAttrs (body, [])
                  val allAttrsRaw =
                    List.foldl (fn (a, acc) =>
                      List.filter (fn b => not (XmlName.equalExpanded (#name b, #name a))) acc @ [a]
                    ) [] (setAttrs @ extraAttrs)
                  val (fixedAttrNodes, elemNsPairs) =
                    XsltEval.fixupElementAttrsAndNs (q,
                      List.map (fn a => Xdm.makeAttribute {name = #name a, value = #value a}) allAttrsRaw, [])
                  val allAttrs =
                    List.map (fn n => {
                      name = valOf (Xdm.nodeName n),
                      value = Xdm.stringValue n,
                      attrType = XmlDtd.CData,
                      specified = true
                    }) fixedAttrNodes
                  val elemNss =
                    List.mapPartial (fn (pOpt, u) =>
                      if pOpt = SOME "xml" andalso u = XmlName.xmlNamespace then NONE
                      else SOME {prefix = pOpt, uri = u}
                    ) elemNsPairs
                in
                  sink (XmlStream.StartElement {name = q, namespaces = elemNss, attributes = allAttrs, empty = false});
                  startSeqCtor (midFr, midVe, remBody, ownerDepth, isDocRoot, sink, fn () =>
                    (sink (XmlStream.EndElement q); runPost ()))
                end

          | SOME (ICopy {select = NONE, copyNamespaces, useAttrSets, valSpec, body}) =>
              if isDocRoot then
                startSeqCtor (midFr, midVe, body, ownerDepth, isDocRoot, sink, runPost)
              else if Option.isSome (#validation valSpec) orelse Option.isSome (#typeName valSpec) orelse #defaultValidation ss <> ValStrip then
                startSubtreeFallback (ICopy {select = NONE, copyNamespaces = copyNamespaces, useAttrSets = useAttrSets, valSpec = valSpec, body = body} :: postInstrs)
              else
                (case !ancStack of
                   top :: _ =>
                     let
                       val q = #name top
                       val nss =
                         if copyNamespaces then
                           List.mapPartial (fn (pOpt, u) =>
                             if pOpt = SOME "xml" andalso u = XmlName.xmlNamespace then NONE
                             else SOME {prefix = pOpt, uri = u}
                           ) (#namespaces top)
                         else []
                       val setAttrs =
                         List.mapPartial (fn Xdm.Node n =>
                           if Xdm.nodeKind n = Xdm.AttributeNode then
                             SOME {name = valOf (Xdm.nodeName n), value = Xdm.stringValue n, attrType = XmlDtd.CData, specified = true}
                           else NONE | _ => NONE) (XsltEval.evalAttrSets (midFr, useAttrSets, []))
                       fun pullCopyAttrs ((orig as IApplyTemplates {select = SOME xp, mode, ...}) :: rest, acc) =
                             if trim (#src xp) = "@*" orelse trim (#src xp) = "attribute::*" then
                               let
                                 val m = Option.getOpt (mode, #currentMode midFr)
                                 val effM = if XmlName.equalExpanded (m, modeCurrent) then #currentMode midFr else m
                                 val mDecl = XsltEval.resolveModeDecl (ss, effM)
                                 val copiedA =
                                   case #onNoMatch mDecl of
                                     ShallowCopy => #attrs top
                                   | DeepCopy => #attrs top
                                   | _ => []
                               in pullCopyAttrs (rest, acc @ copiedA) end
                             else (acc, orig :: rest)
                         | pullCopyAttrs (IAttribute a :: rest, acc) =
                             let val (_, sw) = XsltStreamability.analyzeInstr (XsltStreamability.Striding, midVe, IAttribute a)
                             in
                               if sw = XsltStreamability.Motionless andalso not (instrMentionsAccAfter (IAttribute a)) then
                                 let val aSeq = evalGroundedInstrs (midFr, [IAttribute a])
                                     val rawA =
                                       List.mapPartial (fn Xdm.Node n =>
                                         if Xdm.nodeKind n = Xdm.AttributeNode then
                                           SOME {name = valOf (Xdm.nodeName n), value = Xdm.stringValue n, attrType = XmlDtd.CData, specified = true}
                                         else NONE | _ => NONE) (Xdm.toList aSeq)
                                 in pullCopyAttrs (rest, acc @ rawA) end
                               else (acc, IAttribute a :: rest)
                             end
                         | pullCopyAttrs (rest, acc) = (acc, rest)
                       val (extraAttrs, remBody) = pullCopyAttrs (body, [])
                       val allAttrs =
                         List.foldl (fn (a, acc) =>
                           List.filter (fn b => not (XmlName.equalExpanded (#name b, #name a))) acc @ [a]
                         ) [] (setAttrs @ extraAttrs)
                     in
                       sink (XmlStream.StartElement {name = q, namespaces = nss, attributes = allAttrs, empty = false});
                       startSeqCtor (midFr, midVe, remBody, ownerDepth, isDocRoot, sink, fn () =>
                         (sink (XmlStream.EndElement q); runPost ()))
                     end
                 | [] => startSeqCtor (midFr, midVe, body, ownerDepth, isDocRoot, sink, runPost))

          | SOME (ICopyOf {select, valSpec, ...}) =>
              if trim (#src select) = "." andalso not (Option.isSome (#validation valSpec)) andalso not (Option.isSome (#typeName valSpec)) andalso #defaultValidation ss = ValStrip then
                if isDocRoot then
                  Consumer {onEvent = fn (ev, _) => sink ev, onEnd = runPost}
                else
                  (case !ancStack of
                     top :: _ =>
                       let
                         val nss =
                           List.mapPartial (fn (pOpt, u) =>
                             if pOpt = SOME "xml" andalso u = XmlName.xmlNamespace then NONE
                             else SOME {prefix = pOpt, uri = u}
                           ) (#namespaces top)
                       in
                         sink (XmlStream.StartElement {name = #name top, namespaces = nss, attributes = #attrs top, empty = false});
                         Consumer {
                           onEvent = fn (ev, _) => sink ev,
                           onEnd = fn () => (sink (XmlStream.EndElement (#name top)); runPost ())
                         }
                       end
                   | [] => Consumer {onEvent = fn (ev, _) => sink ev, onEnd = runPost})
              else
                startSubtreeFallback (ICopyOf {select = select, copyNamespaces = true, valSpec = valSpec} :: postInstrs)

          | SOME (IApplyTemplates {select, mode, params, ...}) =>
              let
                val (nonTun, tun) = XsltEval.evalWithParams (midFr, params)
                val targetMode =
                  case mode of
                    NONE => #defaultMode ss
                  | SOME m =>
                      if XmlName.equalExpanded (m, modeCurrent) then #currentMode midFr
                      else if XmlName.equalExpanded (m, modeDefault) then #defaultMode ss
                      else m
                val filterOpt =
                  case select of
                    NONE => SOME NONE
                  | SOME xp =>
                      let val tr = trim (#src xp)
                      in
                        if tr = "node()" orelse tr = "child::node()" then SOME NONE
                        else
                          case parseSimpleSelectStep (baseSc, tr) of
                            SOME st => SOME (SOME st)
                          | NONE => NONE
                      end
              in
                case filterOpt of
                  SOME stepOpt =>
                    makeChildDispatchConsumer (ownerDepth, targetMode, stepOpt, nonTun, tun, midFr, sink, runPost)
                | NONE =>
                    startSubtreeFallback (IApplyTemplates {select = select, mode = mode, sorts = [], params = params} :: postInstrs)
              end

          | SOME (IFork branches) =>
              let
                (* Branch 1 writes directly to sink; branches 2..k write to small local buffers *)
                fun startBranch (bInstrs : instr list, isFirst : bool) : consumer * (XmlStream.event list ref option) =
                  if isFirst then
                    (startSeqCtor (midFr, midVe, bInstrs, ownerDepth, isDocRoot, sink, fn () => ()), NONE)
                  else
                    let
                      val buf = ref ([] : XmlStream.event list)
                      val bSink = fn ev => buf := ev :: !buf
                      val c = startSeqCtor (midFr, midVe, bInstrs, ownerDepth, isDocRoot, bSink, fn () => ())
                    in
                      (c, SOME buf)
                    end
                val started =
                  case branches of
                    [] => []
                  | b1 :: rest =>
                      startBranch (b1, true) :: List.map (fn b => startBranch (b, false)) rest
              in
                Consumer {
                  onEvent = fn (ev, d) =>
                    List.app (fn (Consumer c, _) => #onEvent c (ev, d)) started,
                  onEnd = fn () =>
                    (List.app (fn (Consumer c, bufOpt) =>
                       (#onEnd c ();
                        case bufOpt of
                          NONE => ()
                        | SOME buf => List.app sink (List.rev (!buf)))
                     ) started;
                     runPost ())
                }
              end

          | SOME (ITvt parts) =>
              let
                fun findSingleAgg ([], pre, SOME sp, post) = SOME (pre, sp, post)
                  | findSingleAgg ([], _, NONE, _) = NONE
                  | findSingleAgg (AvtLit s :: rest, pre, aggOpt, post) =
                      (case aggOpt of
                         NONE => findSingleAgg (rest, s :: pre, NONE, post)
                       | SOME _ => findSingleAgg (rest, pre, aggOpt, s :: post))
                  | findSingleAgg (AvtExpr xp :: rest, pre, NONE, post) =
                      (case parseStreamingAggregate (baseSc, #src xp) of
                         SOME sp => findSingleAgg (rest, pre, SOME sp, post)
                       | NONE => NONE)
                  | findSingleAgg (AvtExpr _ :: _, _, SOME _, _) = NONE
              in
                case findSingleAgg (parts, [], NONE, []) of
                  SOME (preLits, aggSpec, postLits) =>
                    let
                      val preStr = String.concat (List.rev preLits)
                      val postStr = String.concat (List.rev postLits)
                    in
                      if preStr <> "" then sink (XmlStream.Characters {text = preStr, ignorable = false, cdata = false}) else ();
                      makeAggregateConsumer (aggSpec, ownerDepth, midFr, fn resSeq =>
                        let val txt = XsltEval.simpleContent (Xdm.toList resSeq, " ")
                        in
                          if txt <> "" then sink (XmlStream.Characters {text = txt, ignorable = false, cdata = false}) else ();
                          if postStr <> "" then sink (XmlStream.Characters {text = postStr, ignorable = false, cdata = false}) else ();
                          runPost ()
                        end)
                    end
                | NONE => startSubtreeFallback (ITvt parts :: postInstrs)
              end

          | SOME (IValueOf {select = SOME xp, separator, ...}) =>
              (case parseStreamingAggregate (baseSc, #src xp) of
                 SOME aggSpec =>
                   makeAggregateConsumer (aggSpec, ownerDepth, midFr, fn resSeq =>
                     let
                       val sep = case separator of SOME a => evalStreamAvt (midFr, a) | NONE => " "
                       val txt = XsltEval.simpleContent (Xdm.toList resSeq, sep)
                     in
                       if txt <> "" then sink (XmlStream.Characters {text = txt, ignorable = false, cdata = false}) else ();
                       runPost ()
                     end)
               | NONE => startSubtreeFallback (IValueOf {select = SOME xp, body = [], separator = separator, disableOutputEscaping = false} :: postInstrs))

          | SOME (IIterate {select, params, body, onCompletion}) =>
              (case parseSimpleSelectStep (baseSc, #src select) of
                 SOME step =>
                   makeIterateConsumer (ownerDepth, step, params, body, onCompletion, midFr, midVe, sink, runPost)
               | NONE =>
                   startSubtreeFallback (IIterate {select = select, params = params, body = body, onCompletion = onCompletion} :: postInstrs))

          | SOME (IForEach {select, sorts = [], body}) =>
              (case parseSimpleSelectStep (baseSc, #src select) of
                 SOME step =>
                   makeForEachConsumer (ownerDepth, step, body, midFr, midVe, sink, runPost)
               | NONE =>
                   startSubtreeFallback (IForEach {select = select, sorts = [], body = body} :: postInstrs))

          | SOME otherCons =>
              startSubtreeFallback (otherCons :: postInstrs)
        end

      (* ---- Child Dispatch Consumer (<xsl:apply-templates>) ---- *)

      and makeChildDispatchConsumer (ownerDepth : int,
                                     mode : XmlName.qname,
                                     stepOpt : simple_step option,
                                     nonTun : (XmlName.qname * Xdm.seq) list,
                                     tun : (XmlName.qname * Xdm.seq) list,
                                     parentFr : XsltEval.eval_frame,
                                     sink : event_sink,
                                     onDone : unit -> unit) : consumer =
        let
          val childDepth = ownerDepth + 1
          val modeDecl = XsltEval.resolveModeDecl (ss, mode)
          val activeChild = ref (NONE : (int * consumer) option)

          fun matchesFilter (d : int) : bool =
            case stepOpt of
              NONE => d = childDepth
            | SOME (step as SimpleStep {predExpr, ...}) =>
                if not (matchStepAgainstAncStack (step, ownerDepth, d, !ancStack)) then false
                else
                  case predExpr of
                    NONE => true
                  | SOME pe =>
                      let
                        val stub = buildCurrentElemStub (!ancStack)
                        val pFr = XsltEval.withFocus (SOME (Xdm.Node stub), 1, 1, true) parentFr
                      in
                        XPathEval.ebv (XPath.evaluate (buildStreamDc pFr) pe)
                          handle ex => XsltEval.wrapXPathExn ex
                      end

          fun dispatchElemStart (name : XmlName.qname,
                                 namespaces : XmlStream.ns_decl list,
                                 attributes : XmlStream.raw_attr list,
                                 empty : bool,
                                 d : int) : unit =
            let
              fun getStub () = buildCurrentElemStub (!ancStack)
              val tplOpt = findMatchingTemplate (mode, Xdm.ElementNode, SOME name, getStub, tun)
              val childCons =
                case tplOpt of
                  SOME (TemplateDecl t) =>
                    let
                      val stub = getStub ()
                      val baseFr = makeBaseFrame (SOME (Xdm.Node stub), [], tun, mode, #ownerPkg t)
                      val boundFr = XsltEval.bindTemplateParams (baseFr, #params t, nonTun, tun)
                    in
                      if isTplMotionless (#declOrder t) then
                        (emitSeqToSink (sink, evalGroundedInstrs (boundFr, #body t));
                         skipConsumer)
                      else
                        let val ve0 = List.map (fn p => (#localName (#name p), XsltStreamability.Grounded)) (#params t)
                        in startSeqCtor (boundFr, ve0, #body t, d, false, sink, fn () => ()) end
                    end
                | NONE =>
                    (case #onNoMatch modeDecl of
                       FailOnNoMatch => fail ("XTDE0555", "No matching template rule and on-no-match='fail'", NONE)
                     | DeepSkip => skipConsumer
                     | DeepCopy =>
                         (sink (XmlStream.StartElement {name = name, namespaces = namespaces, attributes = attributes, empty = empty});
                          Consumer {
                            onEvent = fn (ev, _) => sink ev,
                            onEnd = fn () => sink (XmlStream.EndElement name)
                          })
                     | ShallowCopy =>
                         (sink (XmlStream.StartElement {name = name, namespaces = namespaces, attributes = attributes, empty = empty});
                          makeChildDispatchConsumer (d, mode, NONE, [], tun, parentFr, sink, fn () => sink (XmlStream.EndElement name)))
                     | TextOnlyCopy =>
                         makeChildDispatchConsumer (d, mode, NONE, [], tun, parentFr, sink, fn () => ())
                     | ShallowSkip =>
                         makeChildDispatchConsumer (d, mode, NONE, [], tun, parentFr, sink, fn () => ()))
            in
              activeChild := SOME (d, childCons)
            end

          fun dispatchLeaf (k : Xdm.node_kind, makeNode : unit -> Xdm.node, emitBuiltIn : unit -> unit) : unit =
            case stepOpt of
              SOME _ => () (* Element-filtered apply-templates skips text/comment/PI *)
            | NONE =>
                let
                  fun getStub () = wrapWithAncestors (!ancStack, makeNode ())
                  val tplOpt = findMatchingTemplate (mode, k, NONE, getStub, tun)
                in
                  case tplOpt of
                    SOME (TemplateDecl t) =>
                      let
                        val nd = getStub ()
                        val baseFr = makeBaseFrame (SOME (Xdm.Node nd), [], tun, mode, #ownerPkg t)
                        val boundFr = XsltEval.bindTemplateParams (baseFr, #params t, nonTun, tun)
                      in
                        emitSeqToSink (sink, evalGroundedInstrs (boundFr, #body t))
                      end
                  | NONE =>
                      (case #onNoMatch modeDecl of
                         FailOnNoMatch => fail ("XTDE0555", "No matching template rule and on-no-match='fail'", NONE)
                       | DeepSkip => ()
                       | ShallowSkip => ()
                       | TextOnlyCopy => if k = Xdm.TextNode then emitBuiltIn () else ()
                       | ShallowCopy => emitBuiltIn ()
                       | DeepCopy => emitBuiltIn ())
                end

          fun onEv (ev : XmlStream.event, d : int) =
            case !activeChild of
              SOME (cd, Consumer c) =>
                (case ev of
                   XmlStream.EndElement _ =>
                     if d = cd then
                       (#onEnd c (); activeChild := NONE)
                     else
                       #onEvent c (ev, d)
                 | _ => #onEvent c (ev, d))
            | NONE =>
                (case ev of
                   XmlStream.StartElement {name, namespaces, attributes, empty} =>
                     if matchesFilter d then
                       dispatchElemStart (name, namespaces, attributes, empty, d)
                     else ()
                 | XmlStream.Characters {text, ...} =>
                     if d = ownerDepth andalso text <> "" then
                       dispatchLeaf (Xdm.TextNode, fn () => Xdm.makeText text,
                         fn () => sink (XmlStream.Characters {text = text, ignorable = false, cdata = false}))
                     else ()
                 | XmlStream.Comment s =>
                     if d = ownerDepth then
                       dispatchLeaf (Xdm.CommentNode, fn () => Xdm.makeComment s, fn () => sink (XmlStream.Comment s))
                     else ()
                 | XmlStream.PI {target, data} =>
                     if d = ownerDepth then
                       dispatchLeaf (Xdm.PINode, fn () => Xdm.makePI {target = target, data = data},
                         fn () => sink (XmlStream.PI {target = target, data = data}))
                     else ()
                 | _ => ())
        in
          Consumer {onEvent = onEv, onEnd = onDone}
        end

      (* ---- Streaming <xsl:iterate> Consumer (O(1) Memory) ---- *)

      and makeIterateConsumer (ownerDepth : int,
                               step as SimpleStep {predExpr, ...},
                               params : param_decl list,
                               body : instr list,
                               onCompletion : (xp_expr option * instr list) option,
                               outerFr : XsltEval.eval_frame,
                               outerVe : XsltStreamability.var_env,
                               sink : event_sink,
                               onDone : unit -> unit) : consumer =
        let
          (* Initialize loop parameters once *)
          val initParams =
            let
              fun initL ([], _, acc) = List.rev acc
                | initL (p :: ps, curFr, acc) =
                    let
                      val raw =
                        case #select p of
                          SOME xp => evalStreamXPath (curFr, xp)
                        | NONE =>
                            if null (#body p) then XsltEval.mkStringSeq ""
                            else evalGroundedInstrs (curFr, #body p)
                      val v = XsltEval.coerceIf (#asType p, raw)
                    in
                      initL (ps, XsltEval.withLocalVar (#name p, v) curFr, (#name p, v, #asType p) :: acc)
                    end
            in initL (params, outerFr, []) end

          val paramState = ref initParams
          val broken = ref false
          val iterVe = List.foldl (fn (p, acc) => (#localName (#name p), XsltStreamability.Grounded) :: acc) outerVe params
          val (_, bodySweep) = XsltStreamability.analyzeSeqCtor (XsltStreamability.Striding, iterVe, body)
          val bodyIsMotionless = (bodySweep = XsltStreamability.Motionless)
          val activeCapture = ref (NONE : (int * consumer) option)

          fun bindParams (baseFr : XsltEval.eval_frame) =
            List.foldl (fn ((q, v, _), f) => XsltEval.withLocalVar (q, v) f) baseFr (!paramState)

          fun applyUpdates updates =
            paramState := List.map (fn (q, oldV, asTy) =>
              case List.find (fn (uq, _) => XmlName.equalExpanded (uq, q)) updates of
                SOME (_, newV) => (q, XsltEval.coerceIf (asTy, newV), asTy)
              | NONE => (q, oldV, asTy)
            ) (!paramState)

          fun runOneItem (itemNode : Xdm.node) : unit =
            if !broken then ()
            else
              let
                val iFr = bindParams (XsltEval.withFocus (SOME (Xdm.Node itemNode), 1, 1, true) outerFr)
              in
                (emitSeqToSink (sink, evalGroundedInstrs (iFr, body)))
                handle XsltEval.IterSignal (emitted, XsltEval.SigNext updates) =>
                         (emitSeqToSink (sink, emitted); applyUpdates updates)
                     | XsltEval.IterSignal (emitted, XsltEval.SigBreak brkVal) =>
                         (emitSeqToSink (sink, emitted); emitSeqToSink (sink, brkVal); broken := true)
              end

          fun matchesItem (d : int) : bool =
            if not (matchStepAgainstAncStack (step, ownerDepth, d, !ancStack)) then false
            else
              case predExpr of
                NONE => true
              | SOME pe =>
                  let
                    val stub = buildCurrentElemStub (!ancStack)
                    val pFr = bindParams (XsltEval.withFocus (SOME (Xdm.Node stub), 1, 1, true) outerFr)
                  in
                    XPathEval.ebv (XPath.evaluate (buildStreamDc pFr) pe)
                      handle ex => XsltEval.wrapXPathExn ex
                  end

          fun onEv (ev : XmlStream.event, d : int) =
            if !broken then ()
            else
              case !activeCapture of
                SOME (cd, Consumer c) =>
                  (case ev of
                     XmlStream.EndElement _ =>
                       if d = cd then (#onEnd c (); activeCapture := NONE)
                       else #onEvent c (ev, d)
                   | _ => #onEvent c (ev, d))
              | NONE =>
                  (case ev of
                     XmlStream.StartElement _ =>
                       if matchesItem d then
                         if bodyIsMotionless then
                           runOneItem (buildCurrentElemStub (!ancStack))
                         else
                           let
                             val (reOpt, parAncs) = case !ancStack of top :: rest => (SOME top, rest) | [] => (NONE, [])
                             val cap = makeSubtreeCaptureConsumer (d, false, reOpt, parAncs, runOneItem)
                           in
                             activeCapture := SOME (d, cap)
                           end
                       else ()
                   | _ => ())

          fun onEnd () =
            (if not (!broken) then
               case onCompletion of
                 NONE => ()
               | SOME (selOpt, ocBody) =>
                   let
                     val ocFr = bindParams (XsltEval.withFocus (NONE, 1, 1, true) outerFr)
                     val out =
                       case selOpt of
                         SOME xp => evalStreamXPath (ocFr, xp)
                       | NONE => evalGroundedInstrs (ocFr, ocBody)
                   in
                     emitSeqToSink (sink, out)
                   end
             else ();
             onDone ())
        in
          Consumer {onEvent = onEv, onEnd = onEnd}
        end

      (* ---- Streaming <xsl:for-each> Consumer (O(1) Memory) ---- *)

      and makeForEachConsumer (ownerDepth : int,
                               step as SimpleStep {predExpr, ...},
                               body : instr list,
                               outerFr : XsltEval.eval_frame,
                               outerVe : XsltStreamability.var_env,
                               sink : event_sink,
                               onDone : unit -> unit) : consumer =
        let
          val (_, bodySweep) = XsltStreamability.analyzeSeqCtor (XsltStreamability.Striding, outerVe, body)
          val bodyIsMotionless = (bodySweep = XsltStreamability.Motionless)
          val activeItem = ref (NONE : (int * consumer) option)

          fun matchesItem (d : int) : bool =
            if not (matchStepAgainstAncStack (step, ownerDepth, d, !ancStack)) then false
            else
              case predExpr of
                NONE => true
              | SOME pe =>
                  let
                    val stub = buildCurrentElemStub (!ancStack)
                    val pFr = XsltEval.withFocus (SOME (Xdm.Node stub), 1, 1, true) outerFr
                  in
                    XPathEval.ebv (XPath.evaluate (buildStreamDc pFr) pe)
                      handle ex => XsltEval.wrapXPathExn ex
                  end

          fun onEv (ev : XmlStream.event, d : int) =
            case !activeItem of
              SOME (cd, Consumer c) =>
                (case ev of
                   XmlStream.EndElement _ =>
                     if d = cd then (#onEnd c (); activeItem := NONE)
                     else #onEvent c (ev, d)
                 | _ => #onEvent c (ev, d))
            | NONE =>
                (case ev of
                   XmlStream.StartElement _ =>
                     if matchesItem d then
                       if bodyIsMotionless then
                         let
                           val stub = buildCurrentElemStub (!ancStack)
                           val iFr = XsltEval.withFocus (SOME (Xdm.Node stub), 1, 1, true) outerFr
                         in
                           emitSeqToSink (sink, evalGroundedInstrs (iFr, body))
                         end
                       else
                         let
                           val (reOpt, parAncs) = case !ancStack of top :: rest => (SOME top, rest) | [] => (NONE, [])
                           val cap = makeSubtreeCaptureConsumer (d, false, reOpt, parAncs, fn nd =>
                             let val iFr = XsltEval.withFocus (SOME (Xdm.Node nd), 1, 1, true) outerFr
                             in emitSeqToSink (sink, evalGroundedInstrs (iFr, body)) end)
                         in
                           activeItem := SOME (d, cap)
                         end
                     else ()
                 | _ => ())
        in
          Consumer {onEvent = onEv, onEnd = onDone}
        end

      (* ---- Document Root Kickoff & Single-Pass Pull Loop ---- *)

      val rootSink : event_sink = fn ev => XmlStream.writeEvent (writer, ev)
      val rootModeDecl = XsltEval.resolveModeDecl (ss, initMode)
      val () = runAccPhase (allAccs, PhaseStart, Xdm.DocumentNode, NONE, fn () => Xdm.makeDocument {baseUri = #baseUri ss, children = []})

      val rootConsumer : consumer =
        let
          fun getDocStub () = Xdm.makeDocument {baseUri = #baseUri ss, children = []}
          val rootTplOpt = findMatchingTemplate (initMode, Xdm.DocumentNode, NONE, getDocStub, [])
        in
          case rootTplOpt of
            SOME (TemplateDecl t) =>
              let
                val baseFr = makeBaseFrame (SOME (Xdm.Node (getDocStub ())), [], [], initMode, #ownerPkg t)
                val boundFr = XsltEval.bindTemplateParams (baseFr, #params t, [], [])
                val ve0 = List.map (fn p => (#localName (#name p), XsltStreamability.Grounded)) (#params t)
              in
                startSeqCtor (boundFr, ve0, #body t, 0, true, rootSink, fn () => ())
              end
          | NONE =>
              (case #onNoMatch rootModeDecl of
                 FailOnNoMatch => fail ("XTDE0555", "No matching template rule for document node and on-no-match='fail'", NONE)
               | DeepSkip => skipConsumer
               | DeepCopy => verbatimConsumer rootSink
               | _ =>
                   let val baseFr = makeBaseFrame (SOME (Xdm.Node (getDocStub ())), [], [], initMode, #pkgId ss)
                   in makeChildDispatchConsumer (0, initMode, NONE, [], [], baseFr, rootSink, fn () => ()) end)
        end

      val Consumer rootC = rootConsumer

      fun eventLoop (depth : int) : unit =
        case XmlStream.next reader of
          NONE =>
            (runAccPhase (allAccs, PhaseEnd, Xdm.DocumentNode, NONE, fn () => Xdm.makeDocument {baseUri = #baseUri ss, children = []});
             #onEnd rootC ())
        | SOME (ev, _) =>
            (XsltEval.tickStep evalState;
             case ev of
               XmlStream.StartElement {name, namespaces, attributes, ...} =>
                 let
                   val nextDepth = depth + 1
                   val parentNs = case !ancStack of top :: _ => #namespaces top | [] => []
                   val mergedNs = mergeNsScope (parentNs, namespaces)
                   val entry0 : anc_entry = {
                     name = name,
                     attrs = attributes,
                     namespaces = mergedNs,
                     accBefore = []
                   }
                   val () = ancStack := entry0 :: !ancStack
                   val () =
                     if not (null startElemAccs) then
                       runAccPhase (startElemAccs, PhaseStart, Xdm.ElementNode, SOME name, fn () => buildCurrentElemStub (!ancStack))
                     else ()
                   val accSnap = if null allAccs then [] else snapshotAccValues ()
                   val entry1 : anc_entry = {
                     name = name,
                     attrs = attributes,
                     namespaces = mergedNs,
                     accBefore = accSnap
                   }
                   val () =
                     case !ancStack of
                       _ :: rest => ancStack := entry1 :: rest
                     | [] => ancStack := [entry1]
                   val () = #onEvent rootC (ev, nextDepth)
                 in
                   eventLoop nextDepth
                 end
             | XmlStream.EndElement name =>
                 let
                   val () =
                     if not (null endElemAccs) then
                       runAccPhase (endElemAccs, PhaseEnd, Xdm.ElementNode, SOME name, fn () => buildCurrentElemStub (!ancStack))
                     else ()
                   val () = #onEvent rootC (ev, depth)
                   val () = case !ancStack of _ :: rest => ancStack := rest | [] => ()
                 in
                   eventLoop (Int.max (0, depth - 1))
                 end
             | XmlStream.Characters {text, ...} =>
                 let
                   val () =
                     if not (null leafAccs) andalso text <> "" then
                       (runAccPhase (leafAccs, PhaseStart, Xdm.TextNode, NONE, fn () => wrapWithAncestors (!ancStack, Xdm.makeText text));
                        runAccPhase (leafAccs, PhaseEnd, Xdm.TextNode, NONE, fn () => wrapWithAncestors (!ancStack, Xdm.makeText text)))
                     else ()
                   val () = #onEvent rootC (ev, depth)
                 in
                   eventLoop depth
                 end
             | XmlStream.Comment s =>
                 let
                   val () =
                     if not (null leafAccs) then
                       (runAccPhase (leafAccs, PhaseStart, Xdm.CommentNode, NONE, fn () => wrapWithAncestors (!ancStack, Xdm.makeComment s));
                        runAccPhase (leafAccs, PhaseEnd, Xdm.CommentNode, NONE, fn () => wrapWithAncestors (!ancStack, Xdm.makeComment s)))
                     else ()
                   val () = #onEvent rootC (ev, depth)
                 in
                   eventLoop depth
                 end
             | XmlStream.PI {target, data} =>
                 let
                   val () =
                     if not (null leafAccs) then
                       (runAccPhase (leafAccs, PhaseStart, Xdm.PINode, NONE, fn () => wrapWithAncestors (!ancStack, Xdm.makePI {target = target, data = data}));
                        runAccPhase (leafAccs, PhaseEnd, Xdm.PINode, NONE, fn () => wrapWithAncestors (!ancStack, Xdm.makePI {target = target, data = data})))
                     else ()
                   val () = #onEvent rootC (ev, depth)
                 in
                   eventLoop depth
                 end
             | _ => eventLoop depth)
    in
      eventLoop 0;
      XmlStream.finishWriter writer
    end

  fun transformStream (rcfg : run_config,
                       ss : compiled_stylesheet,
                       reader : XmlStream.reader,
                       writer : XmlStream.writer) : unit =
    let
      val initMode = Option.getOpt (#initialMode rcfg, #defaultMode ss)
      val modeDecl = XsltEval.resolveModeDecl (ss, initMode)
    in
      if #streamable modeDecl andalso not (Option.isSome (#initialTemplate rcfg)) then
        runStreamable (rcfg, ss, initMode, reader, writer)
      else
        let
          val doc = Xdm.fromStream {keepSpans = false, baseUri = Option.map Uri.toString (#baseUri ss)} reader
          val res = XsltEval.transform (rcfg, ss, SOME doc)
        in
          emitSeqToSink (fn ev => XmlStream.writeEvent (writer, ev), #principal res);
          XmlStream.finishWriter writer
        end
    end
end
