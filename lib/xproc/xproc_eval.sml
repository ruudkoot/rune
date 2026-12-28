(* XProc 3.0 pipeline runtime, multi-content-type port scheduler, compound
   steps (for-each, viewport, choose, if, group, try/catch/finally), and
   user-defined subpipeline execution (docs/plans/lib/xml-part2.md, M12). *)

structure XProcEval =
struct
  open XProcAst
  open XProcUtil

  val maxRecursionDepth = 256
  val maxStepExecutions = 100000

  type rt_env = {
    config : config,
    declaredSteps : (XmlName.qname * step_decl) list,
    ports : ((string * string) * port_doc list) list,
    vars : (XmlName.qname * Xdm.seq) list,
    iterPos : int,
    iterSize : int,
    depth : int,
    stepsRef : int ref
  }

  fun tickStep (env : rt_env) : unit =
    let
      val r = #stepsRef env
      val next = !r + 1
    in
      r := next;
      if next > maxStepExecutions then
        fail ("XD0030", "Maximum pipeline step execution budget (" ^ Int.toString maxStepExecutions ^ ") exceeded")
      else ()
    end

  fun enterDepth (env : rt_env) : rt_env =
    let val nextD = #depth env + 1
    in
      if nextD > maxRecursionDepth then
        fail ("XD0030", "Maximum pipeline recursion depth (" ^ Int.toString maxRecursionDepth ^ ") exceeded")
      else
        {
          config = #config env,
          declaredSteps = #declaredSteps env,
          ports = #ports env,
          vars = #vars env,
          iterPos = #iterPos env,
          iterSize = #iterSize env,
          depth = nextD,
          stepsRef = #stepsRef env
        }
    end

  fun isStepAvailableIn (cfg : config, decls : (XmlName.qname * step_decl) list) (q : XmlName.qname) : bool =
    List.exists (fn (dq, _) => XmlName.equalExpanded (dq, q)) decls orelse
    isSome (lookupBuiltinSig q) orelse
    List.exists (fn (cq, _) => XmlName.equalExpanded (cq, q)) (#customSteps cfg)

  fun lookupPort (env : rt_env, step : string, port : string) : port_doc list =
    case List.find (fn ((s, p), _) => s = step andalso p = port) (#ports env) of
      SOME (_, docs) => docs
    | NONE => []

  fun bindPorts (env : rt_env, step : string, portVals : (string * port_doc list) list) : rt_env =
    let
      val newEntries = List.map (fn (p, ds) => ((step, p), ds)) portVals
    in
      {
        config = #config env,
        declaredSteps = #declaredSteps env,
        ports = newEntries @ #ports env,
        vars = #vars env,
        iterPos = #iterPos env,
        iterSize = #iterSize env,
        depth = #depth env,
        stepsRef = #stepsRef env
      }
    end

  fun bindVar (env : rt_env, q : XmlName.qname, v : Xdm.seq) : rt_env =
    {
      config = #config env,
      declaredSteps = #declaredSteps env,
      ports = #ports env,
      vars = (q, v) :: List.filter (fn (q', _) => not (XmlName.equalExpanded (q', q))) (#vars env),
      iterPos = #iterPos env,
      iterSize = #iterSize env,
      depth = #depth env,
      stepsRef = #stepsRef env
    }

  fun mkDynCtx (env : rt_env, nsCtx : (string * string) list, docOpt : port_doc option) : XPath.dynamic_context =
    buildXProcDynamicContext {
      baseCtx = XPath.defaultDynamic,
      vars = #vars env,
      contextDoc = docOpt,
      iterPos = #iterPos env,
      iterSize = #iterSize env,
      resolver = #resolver (#config env),
      isStepAvailable = isStepAvailableIn (#config env, #declaredSteps env),
      nsCtx = nsCtx
    }

  fun coerceAsType (nsCtx : (string * string) list, asOpt : string option, seq : Xdm.seq) : Xdm.seq =
    case asOpt of
      NONE => seq
    | SOME asStr =>
        let
          val st =
            XPathEval.parseSequenceType (fn p => resolveNsPrefix (nsCtx, p), asStr)
            handle XPath.XPathError {code, message, span} =>
              raise XProcError {code = code, message = "Invalid 'as' type '" ^ asStr ^ "': " ^ message, span = span}
        in
          XPathEval.coerceSequenceType (st, seq)
          handle XPath.XPathError {code, message, span} =>
            raise XProcError {code = errQName "XD0036",
                              message = "Value does not match declared type '" ^ asStr ^ "': " ^ message,
                              span = span}
        end

  fun checkPortDocs (kind : string, portName : string, allowSeq : bool, cts : string list, docs : port_doc list) : unit =
    let
      val () =
        if (not allowSeq) andalso List.length docs <> 1 then
          let val code = if kind = "input" then "XD0006" else "XD0007"
          in fail (code, "Non-sequence " ^ kind ^ " port '" ^ portName ^ "' received " ^
                         Int.toString (List.length docs) ^ " documents") end
        else ()
      val () =
        if null cts then ()
        else
          List.app (fn d =>
            if contentTypeMatches (cts, #contentType d) then ()
            else fail ("XD0038", "Document with content-type '" ^ #contentType d ^
                                 "' not allowed on " ^ kind ^ " port '" ^ portName ^ "'")
          ) docs
    in
      ()
    end

  fun rawInlineText (nodes : Xml.node list) : string =
    let
      fun collect (Xml.Text s) = s
        | collect (Xml.Element el) = Xml.writeFragment Xml.defaultWriteConfig XmlName.V1_0 [Xml.Element el]
        | collect (Xml.Comment s) = "<!--" ^ s ^ "-->"
        | collect (Xml.PI {target, data}) = "<?" ^ target ^ (if data = "" then "" else " " ^ data) ^ "?>"
        | collect (Xml.UnexpandedEntity s) = "&" ^ s ^ ";"
    in
      String.concat (List.map collect nodes)
    end

  fun evalBindings (env : rt_env, bindings : binding list) : port_doc list =
    let
      fun evalOne (b : binding) : port_doc list =
        case b of
          EmptyBinding => []
        | PipeBinding {step = SOME s, port = SOME p} => lookupPort (env, s, p)
        | PipeBinding _ => fail ("XS0022", "Unresolved pipe binding at runtime")
        | DocumentBinding {href, contentType, expandText, nsCtx, baseUri} =>
            let
              val sc = buildStaticContext (nsCtx, baseUri)
              val dc = mkDynCtx (env, nsCtx, NONE)
              val effHref = XProcAvt.evalString (sc, dc, expandText, href)
              val effCtOpt = Option.map (fn ct => XProcAvt.evalString (sc, dc, expandText, ct)) contentType
            in
              [XProcStepsExtra.loadDocumentWithResolver (#config env, baseUri, effHref, effCtOpt)]
            end
        | InlineBinding {contentType, expandText, encoding, excludeInlinePrefixes, nodes, nsCtx, baseUri} =>
            let
              val sc = buildStaticContext (nsCtx, baseUri)
              val dc = mkDynCtx (env, nsCtx, NONE)
              val ct =
                case contentType of
                  NONE => "application/xml"
                | SOME rawCt => XProcAvt.evalString (sc, dc, expandText, rawCt)
              val props = mkDefaultProps (ct, baseUri)
              val buUriOpt =
                case baseUri of
                  SOME s => (SOME (Uri.parse (Uri.Rfc3987, s)) handle _ => NONE)
                | NONE => NONE
            in
              case encoding of
                SOME encStr =>
                  if toLowerAscii (trim encStr) = "base64" then
                    let
                      val raw = rawInlineText nodes
                      val txt = XProcAvt.evalString (sc, dc, expandText, raw)
                      val bv = base64Decode txt
                    in
                      [binaryDocWith (ct, props, bv)]
                    end
                  else fail ("XC0071", "Unsupported <p:inline> encoding '" ^ encStr ^ "'")
              | NONE =>
                  if isXmlLikeContentType ct then
                    let
                      val expanded = XProcAvt.expandInlineNodes (sc, dc, expandText, nsCtx, buUriOpt, excludeInlinePrefixes, nodes)
                      val hasElem = List.exists (fn n => Xdm.nodeKind n = Xdm.ElementNode) expanded
                      val cleaned =
                        if hasElem then
                          List.filter (fn n =>
                            not (Xdm.nodeKind n = Xdm.TextNode andalso isBlank (Xdm.stringValue n))
                          ) expanded
                        else expanded
                      val docNode = Xdm.makeDocument {baseUri = buUriOpt, children = cleaned}
                    in
                      [xmlDocWith (ct, props, docNode)]
                    end
                  else if isJsonContentType ct then
                    let
                      val raw = rawInlineText nodes
                      val txt = XProcAvt.evalString (sc, dc, expandText, raw)
                    in
                      [parseJsonToDoc (ct, props, txt)]
                    end
                  else if isTextContentType ct orelse isHtmlContentType ct then
                    let
                      val raw = rawInlineText nodes
                      val txt = XProcAvt.evalString (sc, dc, expandText, raw)
                    in
                      [textDocWith (ct, props, txt)]
                    end
                  else
                    let
                      val raw = rawInlineText nodes
                      val txt = XProcAvt.evalString (sc, dc, expandText, raw)
                    in
                      [binaryDocWith (ct, props, stringToBytes txt)]
                    end
            end
    in
      List.concat (List.map evalOne bindings)
    end

  fun applySelectToDocs (env : rt_env, nsCtx : (string * string) list, baseUri : string option,
                         selOpt : string option, docs : port_doc list) : port_doc list =
    case selOpt of
      NONE => docs
    | SOME expr =>
        let
          val sc = buildStaticContext (nsCtx, baseUri)
          fun selectOne (d : port_doc) : port_doc list =
            let
              val dc = mkDynCtx (env, nsCtx, SOME d)
              val seq = evalXPath (sc, dc, expr)
            in
              List.map (fn it =>
                case it of
                  Xdm.Node n => xmlDoc (ensureDocNode (Xdm.copySubtree n))
                | Xdm.Map _ => jsonDoc it
                | Xdm.Array _ => jsonDoc it
                | Xdm.Atomic a => textDoc (XdmAtomic.canonicalString a)
                | Xdm.Func _ => fail ("XD0016", "select expression returned a function item")
              ) (Xdm.toList seq)
            end
        in
          List.concat (List.map selectOne docs)
        end

  fun evalWithInput (env : rt_env, wi : with_input) : port_doc list =
    let val docs0 = evalBindings (env, #bindings wi)
    in applySelectToDocs (env, #nsCtx wi, #baseUri wi, #select wi, docs0) end

  fun evalOutputs (env : rt_env, outputs : output_decl list) : (string * port_doc list) list =
    List.map (fn od =>
      let
        val docs = evalBindings (env, #bindings od)
        val () = checkPortDocs ("output", #port od, #sequence od, #contentTypes od, docs)
      in
        (#port od, docs)
      end
    ) outputs

  fun evalWithOption (env : rt_env, wo : with_option) : XmlName.qname * Xdm.seq =
    let
      val ctxDocOpt =
        case #withInput wo of
          NONE => NONE
        | SOME wi =>
            (case evalWithInput (env, wi) of
               d :: _ => SOME d
             | [] => NONE)
      val sc = buildStaticContext (#nsCtx wo, NONE)
      val dc = mkDynCtx (env, #nsCtx wo, ctxDocOpt)
      val seq =
        case (#select wo, #avt wo) of
          (SOME expr, _) => evalXPath (sc, dc, expr)
        | (NONE, SOME rawAvt) =>
            let val s = XProcAvt.evalString (sc, dc, #expandText wo, rawAvt)
            in Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.UntypedAtomic, XdmAtomic.AUntyped s))) end
        | (NONE, NONE) => Xdm.empty
    in
      (#name wo, seq)
    end

  fun catchMatches (codesOpt : XmlName.qname list option, errCode : XmlName.qname) : bool =
    case codesOpt of
      NONE => true
    | SOME qs =>
        List.exists (fn q =>
          XmlName.equalExpanded (q, errCode) orelse
          (#uri q = NONE andalso #localName q = #localName errCode)
        ) qs

  fun outermostNodes (nodes : Xdm.node list) : Xdm.node list =
    let
      val sorted = XPathEval.sortDocumentOrder nodes
      val set = Vector.fromList sorted
      fun keep (n, acc) =
        let val ancs = Xdm.ancestors n
        in
          if List.exists (fn a => inNodeSet (a, set)) ancs then acc
          else n :: acc
        end
    in
      List.rev (List.foldl keep [] sorted)
    end

  (* ---- Mutually recursive subpipeline & step execution ---- *)

  fun execSubpipeline (env : rt_env, sub : subpipeline) : rt_env =
    List.foldl (fn (item, curEnv) =>
      case item of
        SubVar vn =>
          let
            val ctxDocOpt =
              case #withInput vn of
                NONE => NONE
              | SOME wi =>
                  (case evalWithInput (curEnv, wi) of
                     d :: _ => SOME d
                   | [] => NONE)
            val sc = buildStaticContext (#nsCtx vn, NONE)
            val dc = mkDynCtx (curEnv, #nsCtx vn, ctxDocOpt)
            val v0 = evalXPath (sc, dc, #select vn)
            val v = coerceAsType (#nsCtx vn, #asType vn, v0)
          in
            bindVar (curEnv, #name vn, v)
          end
      | SubStep st =>
          let
            val stepOutputs = execStepKind (curEnv, #name st, #kind st)
          in
            bindPorts (curEnv, #name st, stepOutputs)
          end
    ) env (#items sub)

  and execStepKind (env : rt_env, stepName : string, kind : step_kind) : (string * port_doc list) list =
    let val () = tickStep env
    in
    case kind of
      AtomicStep {stepType, withInputs, withOptions, nsCtx, baseUri, ...} =>
        let
          (* Evaluate input ports, merging multiple with-inputs if targeting same port *)
          fun addPort (pName, ds, acc) =
            case List.find (fn (p, _) => p = pName) acc of
              NONE => acc @ [(pName, ds)]
            | SOME _ =>
                List.map (fn (p, old) => if p = pName then (p, old @ ds) else (p, old)) acc

          val inPorts =
            List.foldl (fn (wi, acc) =>
              let
                val pName = Option.getOpt (#port wi, "source")
                val ds = evalWithInput (env, wi)
              in
                addPort (pName, ds, acc)
              end
            ) [] withInputs

          val optVals = List.map (fn wo => evalWithOption (env, wo)) withOptions

          val customOpt =
            List.find (fn (q, _) => XmlName.equalExpanded (q, stepType)) (#customSteps (#config env))
        in
          case customOpt of
            SOME (_, handler) =>
              handler {inputs = inPorts, options = optVals}
          | NONE =>
              (case List.find (fn (q, _) => XmlName.equalExpanded (q, stepType)) (#declaredSteps env) of
                 SOME (_, decl) =>
                   (case #subpipeline decl of
                      SOME _ =>
                        execStepDecl (#config env, #declaredSteps env, decl, inPorts, optVals, #depth env + 1, #stepsRef env)
                    | NONE =>
                        fail ("XS0044", "Declared step '" ^ XmlName.qualifiedName stepType ^
                                        "' has no subpipeline and no custom handler registered"))
               | NONE =>
                   if #uri stepType = SOME pNs then
                     let
                       val stepCtx : XProcStepsXml.step_ctx = {
                         config = #config env,
                         inputs = inPorts,
                         options = optVals,
                         nsCtx = nsCtx,
                         baseUri = baseUri,
                         vars = #vars env,
                         isStepAvailable = isStepAvailableIn (#config env, #declaredSteps env)
                       }
                     in
                       case XProcStepsXml.dispatch (#localName stepType, stepCtx) of
                         SOME out => out
                       | NONE =>
                           (case XProcStepsExtra.dispatch (#localName stepType, stepCtx) of
                              SOME out => out
                            | NONE => fail ("XS0044", "Unimplemented standard step: " ^ XmlName.qualifiedName stepType))
                     end
                   else
                     fail ("XS0044", "Unknown step: " ^ XmlName.qualifiedName stepType))
        end

    | ForEachStep {withInput, outputs, subpipeline, ...} =>
        let
          val subEnvBase = enterDepth env
          val inDocs =
            case withInput of
              SOME wi => evalWithInput (env, wi)
            | NONE => []
          val sz = List.length inDocs
          val initAcc : (string * port_doc list) list =
            List.map (fn od => (#port od, [])) outputs

          (* O(1) amortized prepend in reverse order; reversed once at end *)
          fun mergePortsRev (accRev, iterOut) =
            List.map (fn (p, prevRev) =>
              let
                val added =
                  case List.find (fn (p', _) => p' = p) iterOut of
                    SOME (_, ds) => ds
                  | NONE => []
              in (p, List.revAppend (added, prevRev)) end
            ) accRev

          fun loop ([], _, accRev) =
                List.map (fn (p, revDocs) => (p, List.rev revDocs)) accRev
            | loop (d :: ds, idx, accRev) =
                let
                  val () = tickStep subEnvBase
                  val iterEnv0 = bindPorts (subEnvBase, stepName, [("current", [d])])
                  val iterEnv : rt_env = {
                    config = #config iterEnv0,
                    declaredSteps = #declaredSteps iterEnv0,
                    ports = #ports iterEnv0,
                    vars = #vars iterEnv0,
                    iterPos = idx,
                    iterSize = sz,
                    depth = #depth iterEnv0,
                    stepsRef = #stepsRef iterEnv0
                  }
                  val afterEnv = execSubpipeline (iterEnv, subpipeline)
                  val iterOut =
                    List.map (fn od => (#port od, evalBindings (afterEnv, #bindings od))) outputs
                in
                  loop (ds, idx + 1, mergePortsRev (accRev, iterOut))
                end

          val finalPorts = loop (inDocs, 1, initAcc)
          val () =
            List.app (fn od =>
              let val ds = getPortDocs (finalPorts, #port od)
              in checkPortDocs ("output", #port od, true, #contentTypes od, ds) end
            ) outputs
        in
          finalPorts
        end

    | ViewportStep {match, withInput, outputs, subpipeline, nsCtx} =>
        let
          val subEnvBase = enterDepth env
          val inDocs =
            case withInput of
              SOME wi => evalWithInput (env, wi)
            | NONE => []
          val doc =
            case inDocs of
              [d] => d
            | _ => fail ("XD0006", "p:viewport requires a single input document, got " ^ Int.toString (List.length inDocs))
          val rootN = requireXmlNode ("p:viewport", doc)
          val dc = mkDynCtx (env, nsCtx, SOME doc)
          val allMatched = matchNodes (nsCtx, dc, rootN, match)
          val () =
            List.app (fn n =>
              if Xdm.nodeKind n = Xdm.AttributeNode orelse Xdm.nodeKind n = Xdm.NamespaceNode then
                fail ("XD0010", "p:viewport match pattern cannot match attribute or namespace nodes")
              else ()
            ) allMatched
          val targets = outermostNodes allMatched
          val sz = List.length targets

          val priOutOpt = List.find #primary outputs
          val priPortName = case priOutOpt of SOME od => #port od | NONE => "result"

          fun runTargets ([], _, accRev) = List.rev accRev
            | runTargets (target :: rest, idx, accRev) =
                let
                  val () = tickStep subEnvBase
                  val subNode = ensureDocNode (Xdm.copySubtree target)
                  val subDoc = xmlDoc subNode
                  val iterEnv0 = bindPorts (subEnvBase, stepName, [("current", [subDoc])])
                  val iterEnv : rt_env = {
                    config = #config iterEnv0,
                    declaredSteps = #declaredSteps iterEnv0,
                    ports = #ports iterEnv0,
                    vars = #vars iterEnv0,
                    iterPos = idx,
                    iterSize = sz,
                    depth = #depth iterEnv0,
                    stepsRef = #stepsRef iterEnv0
                  }
                  val afterEnv = execSubpipeline (iterEnv, subpipeline)
                  val repDocs =
                    case priOutOpt of
                      SOME od =>
                        let
                          val ds = evalBindings (afterEnv, #bindings od)
                          val () = checkPortDocs ("output", #port od, #sequence od, #contentTypes od, ds)
                        in ds end
                    | NONE => []
                  val repNodes = List.concat (List.map XProcStepsXml.docChildrenOf repDocs)
                in
                  runTargets (rest, idx + 1, (target, repNodes) :: accRev)
                end

          val repVec = Vector.fromList (runTargets (targets, 1, []))

          fun cmpRep ((t, _), n) = Xdm.compareOrder (t, n)

          fun findReplacement (n : Xdm.node) : Xdm.node list option =
            case BinarySearch.find cmpRep (repVec, n) of
              SOME idx => SOME (List.map Xdm.copySubtree (#2 (Vector.sub (repVec, idx))))
            | NONE => NONE

          fun rebuild (n : Xdm.node) : Xdm.node list =
            case findReplacement n of
              SOME rs =>
                if Xdm.nodeKind n = Xdm.DocumentNode then
                  [Xdm.makeDocument {baseUri = Xdm.baseUri n, children = rs}]
                else rs
            | NONE =>
                (case Xdm.nodeKind n of
                   Xdm.DocumentNode =>
                     [Xdm.makeDocument {
                        baseUri = Xdm.baseUri n,
                        children = List.concat (List.map rebuild (Xdm.children n))
                      }]
                 | Xdm.ElementNode =>
                     [rebuildElement (n, valOf (Xdm.nodeName n), Xdm.attributes n, elemNamespacesNoXml n,
                                      List.concat (List.map rebuild (Xdm.children n)))]
                 | _ => [n])

          val outNode =
            case rebuild rootN of
              [r] => r
            | rs => Xdm.makeDocument {baseUri = Xdm.baseUri rootN, children = rs}
          val outDoc = xmlDocWith (#contentType doc, #properties doc, outNode)
        in
          [(priPortName, [outDoc])]
        end

    | ChooseStep {withInput, branches, otherwise, ...} =>
        let
          val subEnv = enterDepth env
          val chooseDocs =
            case withInput of
              SOME wi => evalWithInput (env, wi)
            | NONE => []
          val chooseCtx = case chooseDocs of d :: _ => SOME d | [] => NONE

          fun tryBranches [] =
                (case otherwise of
                   SOME ow =>
                     let val afterEnv = execSubpipeline (subEnv, #subpipeline ow)
                     in evalOutputs (afterEnv, #outputs ow) end
                 | NONE => fail ("XD0004", "p:choose: no <p:when> branch matched and no <p:otherwise> present"))
            | tryBranches (br :: rest) =
                let
                  val brCtx =
                    case #withInput br of
                      SOME wi =>
                        (case evalWithInput (env, wi) of d :: _ => SOME d | [] => NONE)
                    | NONE => chooseCtx
                  val sc = buildStaticContext (#nsCtx br, NONE)
                  val dc = mkDynCtx (env, #nsCtx br, brCtx)
                  val matched = evalXPathBool (sc, dc, #test br)
                in
                  if matched then
                    let val afterEnv = execSubpipeline (subEnv, #subpipeline br)
                    in evalOutputs (afterEnv, #outputs br) end
                  else tryBranches rest
                end
        in
          tryBranches branches
        end

    | IfStep {test, withInput, outputs, subpipeline, nsCtx} =>
        let
          val subEnv = enterDepth env
          val inDocs =
            case withInput of
              SOME wi => evalWithInput (env, wi)
            | NONE => []
          val ctxDoc = case inDocs of d :: _ => SOME d | [] => NONE
          val sc = buildStaticContext (nsCtx, NONE)
          val dc = mkDynCtx (env, nsCtx, ctxDoc)
          val cond = evalXPathBool (sc, dc, test)
        in
          if cond then
            let val afterEnv = execSubpipeline (subEnv, subpipeline)
            in evalOutputs (afterEnv, outputs) end
          else
            (* Per XProc 3.0 section 4.5, false p:if acts as <p:otherwise><p:identity/></p:otherwise> *)
            List.map (fn od =>
              let
                val ds = if #primary od then inDocs else []
                val () = checkPortDocs ("output", #port od, #sequence od, #contentTypes od, ds)
              in (#port od, ds) end
            ) outputs
        end

    | GroupStep {outputs, subpipeline, ...} =>
        let
          val subEnv = enterDepth env
          val afterEnv = execSubpipeline (subEnv, subpipeline)
        in evalOutputs (afterEnv, outputs) end

    | TryStep {outputs, body, catches, finally, ...} =>
        let
          val subEnv = enterDepth env
          fun runFinally (errDocs : port_doc list) : unit =
            case finally of
              NONE => ()
            | SOME fb =>
                let
                  val fEnv = bindPorts (subEnv, #name fb, [("error", errDocs)])
                  val _ = execSubpipeline (fEnv, #subpipeline fb)
                in () end

          datatype try_outcome =
              TryOk of (string * port_doc list) list
            | TryErr of XmlName.qname * string * XmlPos.span option

          val outcome =
            (let
               val afterBody = execSubpipeline (subEnv, body)
               val res = evalOutputs (afterBody, outputs)
             in TryOk res end)
            handle XProcError {code, message, span} => TryErr (code, message, span)
        in
          case outcome of
            TryOk res =>
              (runFinally []; res)
          | TryErr (code, message, span) =>
              let
                val errDoc = makeErrorsDoc (code, message, NONE)
              in
                case List.find (fn cb => catchMatches (#codes cb, code)) catches of
                  SOME cb =>
                    let
                      val cEnv = bindPorts (subEnv, #name cb, [("error", [errDoc])])
                      val catchRes =
                        (let
                           val afterCatch = execSubpipeline (cEnv, #subpipeline cb)
                         in evalOutputs (afterCatch, #outputs cb) end)
                        handle XProcError {code = c2, message = m2, span = s2} =>
                          (runFinally [makeErrorsDoc (c2, m2, NONE)];
                           raise XProcError {code = c2, message = m2, span = s2})
                             | ex => (runFinally [errDoc]; raise ex)
                      val () = runFinally []
                    in
                      catchRes
                    end
                | NONE =>
                    (runFinally [errDoc];
                     raise XProcError {code = code, message = message, span = span})
              end
        end
    end

  and execStepDecl
      (cfg : config,
       declaredSteps : (XmlName.qname * step_decl) list,
       decl : step_decl,
       suppliedInputs : (string * port_doc list) list,
       suppliedOptions : (XmlName.qname * Xdm.seq) list,
       depth : int,
       stepsRef : int ref) : (string * port_doc list) list =
    let
      val () =
        if depth > maxRecursionDepth then
          fail ("XD0030", "Maximum pipeline recursion depth (" ^ Int.toString maxRecursionDepth ^ ") exceeded")
        else ()

      val baseEnv : rt_env = {
        config = cfg,
        declaredSteps = declaredSteps,
        ports = [],
        vars = [],
        iterPos = 1,
        iterSize = 1,
        depth = depth,
        stepsRef = stepsRef
      }
      val () = tickStep baseEnv

      (* Bind options in declaration order (later option defaults may reference earlier options!) *)
      val envWithOpts =
        List.foldl (fn (od : option_decl, accEnv) =>
          let
            val foundOpt =
              List.find (fn (q, _) => XmlName.equalExpanded (q, #name od)) suppliedOptions
            val rawVal =
              case foundOpt of
                SOME (_, s) => s
              | NONE =>
                  (case #select od of
                     SOME expr =>
                       let
                         val sc = buildStaticContext (#nsCtx od, #baseUri decl)
                         val dc = mkDynCtx (accEnv, #nsCtx od, NONE)
                       in evalXPath (sc, dc, expr) end
                   | NONE =>
                       if #required od then
                         fail ("XS0018", "Required option '" ^ XmlName.qualifiedName (#name od) ^
                                         "' not supplied to step '" ^ #name decl ^ "'")
                       else Xdm.empty)
            val typedVal = coerceAsType (#nsCtx od, #asType od, rawVal)
          in
            bindVar (accEnv, #name od, typedVal)
          end
        ) baseEnv (#options decl)

      (* Bind declared inputs (applying defaults and select where applicable) *)
      val boundInputs =
        List.map (fn (id : input_decl) =>
          let
            val docs0 =
              case List.find (fn (p, _) => p = #port id) suppliedInputs of
                SOME (_, ds) => ds
              | NONE =>
                  if #hasDefault id then evalBindings (envWithOpts, #defaultBindings id)
                  else if #sequence id then []
                  else fail ("XD0006", "No document supplied for input port '" ^ #port id ^ "'")
            val docs = applySelectToDocs (envWithOpts, #nsCtx id, #baseUri decl, #select id, docs0)
            val () = checkPortDocs ("input", #port id, #sequence id, #contentTypes id, docs)
          in
            (#port id, docs)
          end
        ) (#inputs decl)

      val startEnv = bindPorts (envWithOpts, #name decl, boundInputs)
    in
      case #subpipeline decl of
        NONE => []
      | SOME sub =>
          let val afterEnv = execSubpipeline (startEnv, sub)
          in evalOutputs (afterEnv, #outputs decl) end
    end

  fun run (pipe : compiled_pipeline,
           req : {inputs : (string * port_doc list) list,
                  options : (XmlName.qname * Xdm.seq) list}) : (string * port_doc list) list =
    execStepDecl (#config pipe, #declaredSteps pipe, #main pipe, #inputs req, #options req, 0, ref 0)
end
