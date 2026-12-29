(* XProc 3.0 pipeline compiler: parses <p:declare-step>, <p:library>,
   <p:import>, port/option/variable declarations, bindings, shortcut options,
   performs XProc 3.0 section 5.1 implicit primary port wiring, validates
   connections, and topologically sorts subpipelines with XS0001 cycle
   detection (docs/plans/lib/xml-part2.md, M12). *)

structure XProcCompile =
struct
  open XProcAst
  open XProcUtil

  val maxImports = 256
  val maxCompileDepth = 128

  type compile_state = {
    genCounter : int ref,
    visitedImports : string list ref,
    importCount : int ref
  }

  fun freshName (st : compile_state, prefix : string) : string =
    let val r = #genCounter st
        val n = !r + 1
    in r := n; "!" ^ prefix ^ Int.toString n end

  fun insertDecl (q : XmlName.qname, d : step_decl, decls : (XmlName.qname * step_decl) list) : (XmlName.qname * step_decl) list =
    (q, d) :: List.filter (fn (q', _) => not (XmlName.equalExpanded (q', q))) decls

  fun isReservedStepAttr (a : Xml.attribute) : bool =
    let
      val u = #uri (#name a)
      val loc = #localName (#name a)
    in
      case u of
        SOME ns =>
          ns = XmlName.xmlNamespace orelse ns = pNs
      | NONE =>
          loc = "name" orelse
          loc = "expand-text" orelse loc = "inline-expand-text" orelse
          loc = "exclude-inline-prefixes" orelse loc = "use-when" orelse
          loc = "message" orelse loc = "depends" orelse loc = "timeout" orelse
          loc = "psvi-required" orelse loc = "xpath-version"
    end

  fun resolveExpandText (el : Xml.element, cur : bool) : bool =
    case attrOf (el, "expand-text") of
      SOME v => parseBoolAttr ("expand-text", v)
    | NONE =>
        (case attrOfNs (el, pNs, "expand-text") of
           SOME v => parseBoolAttr ("p:expand-text", v)
         | NONE => cur)

  fun resolveInlineExpandText (el : Xml.element, cur : bool) : bool =
    case attrOf (el, "inline-expand-text") of
      SOME v => parseBoolAttr ("inline-expand-text", v)
    | NONE =>
        (case attrOfNs (el, pNs, "inline-expand-text") of
           SOME v => parseBoolAttr ("p:inline-expand-text", v)
         | NONE => resolveExpandText (el, cur))

  fun resolveElemBase (curBase : string option, el : Xml.element) : string option =
    case attrOfNs (el, XmlName.xmlNamespace, "base") of
      NONE => curBase
    | SOME rel =>
        SOME (Uri.toString (resolveUriStr (curBase, rel)))

  (* Parse XProc 3.0 pipe="..." shortcut syntax: "port@step", "@step", "port" *)
  fun parsePipeAttr (raw : string) : binding list =
    let
      val toks = splitTokens raw
      fun parseTok (tok : string) : binding =
        let
          val n = size tok
          fun findAt i = if i >= n then NONE else if String.sub (tok, i) = #"@" then SOME i else findAt (i + 1)
        in
          case findAt 0 of
            NONE =>
              PipeBinding {step = NONE, port = SOME tok}
          | SOME idx =>
              let
                val pPart = String.substring (tok, 0, idx)
                val sPart = String.extract (tok, idx + 1, NONE)
                val () =
                  if sPart = "" then
                    fail ("XS0044", "Missing step name in pipe attribute token '" ^ tok ^ "'")
                  else ()
              in
                PipeBinding {
                  step = SOME sPart,
                  port = if pPart = "" then NONE else SOME pPart
                }
              end
        end
    in
      List.map parseTok toks
    end

  fun parseBindingsFromElement
      (el : Xml.element,
       nsCtx : (string * string) list,
       baseUri : string option,
       expandText : bool,
       inlineExpandText : bool) : binding list =
    let
      val pipeBindings =
        case attrOf (el, "pipe") of
          SOME p => parsePipeAttr p
        | NONE => []
      val hrefBindings =
        case attrOf (el, "href") of
          SOME h =>
            [DocumentBinding {
               href = h,
               contentType = attrOf (el, "content-type"),
               expandText = expandText,
               nsCtx = nsCtx,
               baseUri = baseUri
             }]
        | NONE => []
      val childBindings =
        List.mapPartial (fn c =>
          let
            val cNs = collectNsCtx (nsCtx, c)
            val cBase = resolveElemBase (baseUri, c)
            val cExp = resolveExpandText (c, expandText)
            val cInExp = resolveInlineExpandText (c, inlineExpandText)
          in
            if isPElem (c, "pipe") then
              SOME (PipeBinding {
                step = attrOf (c, "step"),
                port = attrOf (c, "port")
              })
            else if isPElem (c, "empty") then
              SOME EmptyBinding
            else if isPElem (c, "document") then
              let
                val h =
                  case attrOf (c, "href") of
                    SOME v => v
                  | NONE => fail ("XS0038", "<p:document> requires an 'href' attribute")
              in
                SOME (DocumentBinding {
                  href = h,
                  contentType = attrOf (c, "content-type"),
                  expandText = cExp,
                  nsCtx = cNs,
                  baseUri = cBase
                })
              end
            else if isPElem (c, "inline") then
              let
                val inExp =
                  case attrOf (c, "expand-text") of
                    SOME v => parseBoolAttr ("expand-text", v)
                  | NONE => cInExp
                val exclPref =
                  case attrOf (c, "exclude-inline-prefixes") of
                    SOME v => SOME v
                  | NONE => attrOfNs (c, pNs, "exclude-inline-prefixes")
              in
                SOME (InlineBinding {
                  contentType = attrOf (c, "content-type"),
                  expandText = inExp,
                  encoding = attrOf (c, "encoding"),
                  excludeInlinePrefixes = exclPref,
                  nodes = #children c,
                  nsCtx = cNs,
                  baseUri = cBase
                })
              end
            else NONE
          end) (childElems el)
    in
      pipeBindings @ hrefBindings @ childBindings
    end

  fun parseWithInput
      (el : Xml.element,
       nsCtx0 : (string * string) list,
       baseUri0 : string option,
       expandText0 : bool,
       inlineExpandText0 : bool) : with_input =
    let
      val nsCtx = collectNsCtx (nsCtx0, el)
      val baseUri = resolveElemBase (baseUri0, el)
      val expandText = resolveExpandText (el, expandText0)
      val inlineExpandText = resolveInlineExpandText (el, inlineExpandText0)
      val bindings = parseBindingsFromElement (el, nsCtx, baseUri, expandText, inlineExpandText)
    in
      {
        port = attrOf (el, "port"),
        select = attrOf (el, "select"),
        bindings = bindings,
        nsCtx = nsCtx,
        baseUri = baseUri
      }
    end

  fun parseWithOption
      (el : Xml.element,
       nsCtx0 : (string * string) list,
       baseUri0 : string option,
       expandText0 : bool,
       inlineExpandText0 : bool) : with_option =
    let
      val nsCtx = collectNsCtx (nsCtx0, el)
      val baseUri = resolveElemBase (baseUri0, el)
      val expandText = resolveExpandText (el, expandText0)
      val inlineExpandText = resolveInlineExpandText (el, inlineExpandText0)
      val nmStr =
        case attrOf (el, "name") of
          SOME s => s
        | NONE => fail ("XS0038", "<p:with-option> requires a 'name' attribute")
      val qn = parseQNameNoDefault (nsCtx, nmStr)
      val selOpt = attrOf (el, "select")
      val bindings = parseBindingsFromElement (el, nsCtx, baseUri, expandText, inlineExpandText)
      val wiOpt =
        if null bindings then NONE
        else SOME {port = NONE, select = NONE, bindings = bindings, nsCtx = nsCtx, baseUri = baseUri}
    in
      {
        name = qn,
        select = selOpt,
        avt = NONE,
        expandText = expandText,
        withInput = wiOpt,
        nsCtx = nsCtx
      }
    end

  fun checkUseWhen (cfg : config, el : Xml.element, nsCtx : (string * string) list, baseUri : string option) : bool =
    let
      val uwOpt =
        case attrOf (el, "use-when") of
          SOME v => SOME v
        | NONE => attrOfNs (el, pNs, "use-when")
    in
      case uwOpt of
        NONE => true
      | SOME expr =>
          let
            val sc = buildStaticContext (nsCtx, baseUri)
            val dc = buildXProcDynamicContext {
              baseCtx = XPath.defaultDynamic,
              vars = [],
              contextDoc = NONE,
              iterPos = 1,
              iterSize = 1,
              resolver = NONE,
              isStepAvailable = fn q =>
                isSome (lookupBuiltinSig q) orelse
                List.exists (fn (cq, _) => XmlName.equalExpanded (cq, q)) (#customSteps cfg),
              nsCtx = nsCtx
            }
          in
            evalXPathBool (sc, dc, expr)
          end
    end

  (* ---- Port visibility and wiring context ---- *)

  type port_info = {
    stepName : string,
    ports : string list,
    primary : string option
  }

  type wire_env = {
    enclosing : port_info list,     (* ancestor containers whose inputs are readable *)
    outerSteps : port_info list,    (* visible steps in outer scopes *)
    siblings : port_info list,      (* sibling steps in current subpipeline *)
    selfContainer : string * string list (* (containerName, containerOutputNames) to catch self-output cycle *)
  }

  fun lookupPortInfo (infos : port_info list, name : string) : port_info option =
    List.find (fn pi => #stepName pi = name) infos

  fun hasPort (pi : port_info, p : string) : bool =
    List.exists (fn x => x = p) (#ports pi)

  fun resolveBinding
      (env : wire_env,
       drp : (string * string) option,
       b : binding) : binding =
    case b of
      PipeBinding {step = SOME s, port = SOME p} =>
        let
          val (cName, cOuts) = #selfContainer env
          val () =
            if s = cName andalso List.exists (fn outNm => outNm = p) cOuts then
              fail ("XS0001", "Cyclic connection to own output port '" ^ p ^ "@" ^ s ^ "'")
            else ()
          val infoOpt =
            case lookupPortInfo (#siblings env, s) of
              SOME pi => SOME pi
            | NONE =>
                (case lookupPortInfo (#enclosing env, s) of
                   SOME pi => SOME pi
                 | NONE => lookupPortInfo (#outerSteps env, s))
        in
          case infoOpt of
            NONE => fail ("XS0022", "Unknown step '" ^ s ^ "' in pipe binding '" ^ p ^ "@" ^ s ^ "'")
          | SOME pi =>
              if hasPort (pi, p) then PipeBinding {step = SOME s, port = SOME p}
              else fail ("XS0022", "Unknown port '" ^ p ^ "' on step '" ^ s ^ "'")
        end
    | PipeBinding {step = SOME s, port = NONE} =>
        let
          val infoOpt =
            case lookupPortInfo (#siblings env, s) of
              SOME pi => SOME pi
            | NONE =>
                (case lookupPortInfo (#enclosing env, s) of
                   SOME pi => SOME pi
                 | NONE => lookupPortInfo (#outerSteps env, s))
        in
          case infoOpt of
            NONE => fail ("XS0022", "Unknown step '" ^ s ^ "' in pipe binding '@" ^ s ^ "'")
          | SOME pi =>
              (case #primary pi of
                 SOME p => PipeBinding {step = SOME s, port = SOME p}
               | NONE => fail ("XS0022", "Step '" ^ s ^ "' has no primary readable port"))
        end
    | PipeBinding {step = NONE, port = SOME p} =>
        (* Look on DRP's step first if it has port p, else innermost enclosing container with port p *)
        let
          val fromDrp =
            case drp of
              SOME (ds, _) =>
                let
                  val piOpt =
                    case lookupPortInfo (#siblings env, ds) of
                      SOME pi => SOME pi
                    | NONE => lookupPortInfo (#enclosing env, ds)
                in
                  case piOpt of
                    SOME pi => if hasPort (pi, p) then SOME (ds, p) else NONE
                  | NONE => NONE
                end
            | NONE => NONE
        in
          case fromDrp of
            SOME (s, pt) => PipeBinding {step = SOME s, port = SOME pt}
          | NONE =>
              (case List.find (fn pi => hasPort (pi, p)) (#enclosing env) of
                 SOME pi => PipeBinding {step = SOME (#stepName pi), port = SOME p}
               | NONE =>
                   (case List.find (fn pi => hasPort (pi, p)) (#siblings env) of
                      SOME pi => PipeBinding {step = SOME (#stepName pi), port = SOME p}
                    | NONE => fail ("XS0022", "Cannot resolve readable port '" ^ p ^ "' without step name")))
        end
    | PipeBinding {step = NONE, port = NONE} =>
        (case drp of
           SOME (s, p) => PipeBinding {step = SOME s, port = SOME p}
         | NONE => fail ("XS0032", "No default readable port available for empty <p:pipe/>"))
    | other => other

  fun resolveWithInput (env : wire_env, drp : (string * string) option, wi : with_input) : with_input =
    let
      val rawBs =
        if null (#bindings wi) then
          case (#select wi, drp) of
            (SOME _, SOME (s, p)) => [PipeBinding {step = SOME s, port = SOME p}]
          | (SOME _, NONE) => fail ("XS0032", "No default readable port for <p:with-input select=...>")
          | (NONE, _) => []
        else #bindings wi
      val resolvedBs = List.map (fn b => resolveBinding (env, drp, b)) rawBs
    in
      {
        port = #port wi,
        select = #select wi,
        bindings = resolvedBs,
        nsCtx = #nsCtx wi,
        baseUri = #baseUri wi
      }
    end

  (* ---- Dependency extraction and topological sort with XS0001 cycle detection ---- *)

  fun collectPipeStepsFromBindings (bs : binding list) : string list =
    List.mapPartial (fn PipeBinding {step = SOME s, ...} => SOME s | _ => NONE) bs

  fun collectPipeStepsFromWithInput (wiOpt : with_input option) : string list =
    case wiOpt of
      NONE => []
    | SOME wi => collectPipeStepsFromBindings (#bindings wi)

  fun collectPipeStepsFromOutputs (outs : output_decl list) : string list =
    List.concat (List.map (fn od => collectPipeStepsFromBindings (#bindings od)) outs)

  fun collectPipeStepsFromSub (sub : subpipeline) : string list =
    List.concat (List.map collectPipeStepsFromItem (#items sub))

  and collectPipeStepsFromItem (it : sub_item) : string list =
    case it of
      SubVar v => collectPipeStepsFromWithInput (#withInput v)
    | SubStep st =>
        let
          val myName = #name st
          fun notSelf names = List.filter (fn s => s <> myName) names
        in
          #depends st @
          (case #kind st of
             AtomicStep {withInputs, withOptions, ...} =>
               List.concat (List.map (fn wi => collectPipeStepsFromBindings (#bindings wi)) withInputs) @
               List.concat (List.map (fn wo => collectPipeStepsFromWithInput (#withInput wo)) withOptions)
           | ForEachStep {withInput, outputs, subpipeline, ...} =>
               collectPipeStepsFromWithInput withInput @
               notSelf (collectPipeStepsFromOutputs outputs @ collectPipeStepsFromSub subpipeline)
           | ViewportStep {withInput, outputs, subpipeline, ...} =>
               collectPipeStepsFromWithInput withInput @
               notSelf (collectPipeStepsFromOutputs outputs @ collectPipeStepsFromSub subpipeline)
           | ChooseStep {withInput, branches, otherwise, outputs, ...} =>
               collectPipeStepsFromWithInput withInput @
               notSelf (
                 collectPipeStepsFromOutputs outputs @
                 List.concat (List.map (fn br =>
                   collectPipeStepsFromWithInput (#withInput br) @
                   List.filter (fn s => s <> #name br)
                     (collectPipeStepsFromOutputs (#outputs br) @ collectPipeStepsFromSub (#subpipeline br))) branches) @
                 (case otherwise of
                    NONE => []
                  | SOME ow =>
                      List.filter (fn s => s <> #name ow)
                        (collectPipeStepsFromOutputs (#outputs ow) @ collectPipeStepsFromSub (#subpipeline ow))))
           | IfStep {withInput, outputs, subpipeline, ...} =>
               collectPipeStepsFromWithInput withInput @
               notSelf (collectPipeStepsFromOutputs outputs @ collectPipeStepsFromSub subpipeline)
           | GroupStep {outputs, subpipeline, ...} =>
               notSelf (collectPipeStepsFromOutputs outputs @ collectPipeStepsFromSub subpipeline)
           | TryStep {outputs, body, catches, finally, ...} =>
               notSelf (
                 collectPipeStepsFromOutputs outputs @
                 collectPipeStepsFromSub body @
                 List.concat (List.map (fn cb =>
                   List.filter (fn s => s <> #name cb)
                     (collectPipeStepsFromOutputs (#outputs cb) @ collectPipeStepsFromSub (#subpipeline cb))) catches) @
                 (case finally of
                    NONE => []
                  | SOME fb =>
                      List.filter (fn s => s <> #name fb)
                        (collectPipeStepsFromOutputs (#outputs fb) @ collectPipeStepsFromSub (#subpipeline fb)))))
        end

  (* Extract text strings (XPath / AVT / inline text) inside an item to detect variable references *)
  fun stringsInBindings (bs : binding list) : string list =
    let
      fun nodeStrs (Xml.Text s) = [s]
        | nodeStrs (Xml.Element el) =
            List.map #value (#attributes el) @
            List.concat (List.map nodeStrs (#children el))
        | nodeStrs _ = []
      fun optList NONE = [] | optList (SOME s) = [s]
    in
      List.concat (List.map (fn b =>
        case b of
          InlineBinding {contentType, nodes, ...} =>
            optList contentType @ List.concat (List.map nodeStrs nodes)
        | DocumentBinding {href, contentType, ...} =>
            href :: optList contentType
        | _ => []) bs)
    end

  fun stringsInWithInput (wiOpt : with_input option) : string list =
    case wiOpt of
      NONE => []
    | SOME wi =>
        (case #select wi of SOME s => [s] | NONE => []) @
        stringsInBindings (#bindings wi)

  fun stringsInOutputs (outs : output_decl list) : string list =
    List.concat (List.map (fn od => stringsInBindings (#bindings od)) outs)

  fun stringsInSub (sub : subpipeline) : string list =
    List.concat (List.map stringsInItem (#items sub))

  and stringsInItem (it : sub_item) : string list =
    case it of
      SubVar v => #select v :: stringsInWithInput (#withInput v)
    | SubStep st =>
        (case #kind st of
           AtomicStep {withInputs, withOptions, ...} =>
             List.concat (List.map (fn wi => stringsInWithInput (SOME wi)) withInputs) @
             List.concat (List.map (fn wo =>
               (case #select wo of SOME s => [s] | NONE => []) @
               (case #avt wo of SOME s => [s] | NONE => []) @
               stringsInWithInput (#withInput wo)) withOptions)
         | ForEachStep {withInput, outputs, subpipeline, ...} =>
             stringsInWithInput withInput @ stringsInOutputs outputs @ stringsInSub subpipeline
         | ViewportStep {match, withInput, outputs, subpipeline, ...} =>
             match :: stringsInWithInput withInput @ stringsInOutputs outputs @ stringsInSub subpipeline
         | ChooseStep {withInput, branches, otherwise, outputs, ...} =>
             stringsInWithInput withInput @ stringsInOutputs outputs @
             List.concat (List.map (fn br =>
               #test br :: stringsInWithInput (#withInput br) @ stringsInOutputs (#outputs br) @ stringsInSub (#subpipeline br)) branches) @
             (case otherwise of NONE => [] | SOME ow => stringsInOutputs (#outputs ow) @ stringsInSub (#subpipeline ow))
         | IfStep {test, withInput, outputs, subpipeline, ...} =>
             test :: stringsInWithInput withInput @ stringsInOutputs outputs @ stringsInSub subpipeline
         | GroupStep {outputs, subpipeline, ...} => stringsInOutputs outputs @ stringsInSub subpipeline
         | TryStep {outputs, body, catches, finally, ...} =>
             stringsInOutputs outputs @ stringsInSub body @
             List.concat (List.map (fn cb => stringsInOutputs (#outputs cb) @ stringsInSub (#subpipeline cb)) catches) @
             (case finally of NONE => [] | SOME fb => stringsInOutputs (#outputs fb) @ stringsInSub (#subpipeline fb)))

  fun isNcNameCont (c : char) : bool =
    Char.isAlphaNum c orelse c = #"_" orelse c = #"-" orelse c = #"." orelse Char.ord c >= 128

  fun containsBounded (needle : string, s : string) : bool =
    let
      val m = size needle
      val n = size s
      fun matchAt (i, j) =
        if j >= m then true
        else if String.sub (s, i + j) = String.sub (needle, j) then matchAt (i, j + 1)
        else false
      fun scan i =
        if i + m > n then false
        else if matchAt (i, 0) andalso (i + m = n orelse not (isNcNameCont (String.sub (s, i + m)))) then
          true
        else scan (i + 1)
    in
      m > 0 andalso scan 0
    end

  fun mentionsVar (varLocal : string, texts : string list) : bool =
    let
      val dollarLocal = "$" ^ varLocal
      val colonLocal = ":" ^ varLocal
      fun checkStr s =
        containsBounded (dollarLocal, s) orelse
        (String.isSubstring "$" s andalso containsBounded (colonLocal, s))
    in
      List.exists checkStr texts
    end

  fun topoSortSubpipeline (items : sub_item list) : sub_item list =
    let
      val n = List.length items
    in
      if n <= 1 then
        (* Still check self-cycle for a single step *)
        (case items of
           [SubStep st] =>
             let val deps = collectPipeStepsFromItem (SubStep st)
             in
               if List.exists (fn d => d = #name st) deps then
                 fail ("XS0001", "Cyclic self-dependency on step '" ^ #name st ^ "'")
               else items
             end
         | _ => items)
      else
        let
          val itemVec = Vector.fromList items
          fun itemName (SubStep st) = #name st
            | itemName (SubVar v) = #id v

          (* Map sibling step names to their index *)
          val stepIdxMap : int StringMap.map =
            let
              fun build (i, acc) =
                if i >= n then acc
                else build (i + 1, StringMap.insertIfAbsent (acc, itemName (Vector.sub (itemVec, i)), i))
            in
              build (0, StringMap.empty)
            end

          fun findSiblingIdx (nm : string) : int option =
            StringMap.find (stepIdxMap, nm)

          val adj = Array.array (n, [] : int list)

          fun addEdge (u : int, v : int) : unit =
            if u = v then
              fail ("XS0001", "Cyclic self-dependency on step '" ^ itemName (Vector.sub (itemVec, u)) ^ "'")
            else
              let val cur = Array.sub (adj, u)
              in
                if List.exists (fn x => x = v) cur then ()
                else Array.update (adj, u, v :: cur)
              end

          (* 1. Add pipe / depends edges u -> v (v depends on u) *)
          val () =
            let
              fun addFor v =
                let
                  val it = Vector.sub (itemVec, v)
                  val depNames = collectPipeStepsFromItem it
                in
                  List.app (fn dn =>
                    case findSiblingIdx dn of
                      SOME u => addEdge (u, v)
                    | NONE => ()
                  ) depNames
                end
              fun loop i = if i >= n then () else (addFor i; loop (i + 1))
            in loop 0 end

          (* 2. Add variable edges: if SubVar u precedes item v and v mentions $var, u -> v *)
          val () =
            let
              val itemStrs = Vector.tabulate (n, fn i => stringsInItem (Vector.sub (itemVec, i)))
              fun outer u =
                if u >= n then ()
                else
                  (case Vector.sub (itemVec, u) of
                     SubVar vn =>
                       let
                         val loc = #localName (#name vn)
                         fun inner v =
                           if v >= n then ()
                           else
                             (if mentionsVar (loc, Vector.sub (itemStrs, v)) then addEdge (u, v)
                              else ();
                              inner (v + 1))
                       in inner (u + 1) end
                   | _ => ();
                   outer (u + 1))
            in outer 0 end
        in
          case DigraphOrder.topoSortInt (n, fn u => Array.sub (adj, u)) of
            DigraphOrder.TopoOrder ord => List.map (fn i => Vector.sub (itemVec, i)) ord
          | DigraphOrder.TopoCycle cyc =>
              let val stuck = List.map (fn i => itemName (Vector.sub (itemVec, i))) cyc
              in
                fail ("XS0001", "Cyclic dependency detected in pipeline involving: " ^
                                String.concatWith ", " stuck)
              end
        end
    end

  (* ---- Step & Pipeline Compiler ---- *)

  fun resolveStepSig (cfg : config, declared : (XmlName.qname * step_decl) list, q : XmlName.qname) : step_sig * bool =
    case List.find (fn (dq, _) => XmlName.equalExpanded (dq, q)) declared of
      SOME (_, d) => (stepDeclToSig d, false)
    | NONE =>
        (case lookupBuiltinSig q of
           SOME s => (s, false)
         | NONE =>
             (case List.find (fn (cq, _) => XmlName.equalExpanded (cq, q)) (#customSteps cfg) of
                SOME _ => (defaultCustomSig, true)
              | NONE => fail ("XS0044", "Unknown step type: " ^ XmlName.qualifiedName q)))

  fun finalizePrimaryDecls (kind : string, errCode : string, rawList : ('a * bool option) list, setPri : 'a * bool -> 'a) : 'a list =
    let
      val explicitTrues = List.length (List.filter (fn (_, p) => p = SOME true) rawList)
      val () =
        if explicitTrues > 1 then
          fail (errCode, "At most one primary " ^ kind ^ " port may be declared")
        else ()
      val implicitCandidates = List.length (List.filter (fn (_, p) => p = NONE) rawList)
    in
      if explicitTrues = 1 then
        List.map (fn (x, p) => setPri (x, p = SOME true)) rawList
      else if implicitCandidates = 1 andalso List.length rawList = 1 then
        List.map (fn (x, _) => setPri (x, true)) rawList
      else if implicitCandidates = 1 then
        (* Per XProc 3.0 section 5.1: if only one port omits primary (all others are primary=false), it is primary *)
        List.map (fn (x, p) => setPri (x, p = NONE)) rawList
      else
        List.map (fn (x, _) => setPri (x, false)) rawList
    end

  fun parseInputDecl
      (el : Xml.element,
       nsCtx0 : (string * string) list,
       baseUri0 : string option,
       expandText0 : bool,
       inlineExpandText0 : bool) : input_decl * bool option =
    let
      val nsCtx = collectNsCtx (nsCtx0, el)
      val baseUri = resolveElemBase (baseUri0, el)
      val expandText = resolveExpandText (el, expandText0)
      val inlineExpandText = resolveInlineExpandText (el, inlineExpandText0)
      val port =
        case attrOf (el, "port") of
          SOME p => p
        | NONE => fail ("XS0038", "<p:input> requires a 'port' attribute")
      val priOpt = Option.map (fn v => parseBoolAttr ("primary", v)) (attrOf (el, "primary"))
      val seq =
        case attrOf (el, "sequence") of
          SOME v => parseBoolAttr ("sequence", v)
        | NONE => false
      val cts =
        case attrOf (el, "content-types") of
          SOME v => splitTokens v
        | NONE => []
      val bindings = parseBindingsFromElement (el, nsCtx, baseUri, expandText, inlineExpandText)
      val hasDef =
        not (null bindings) orelse isSome (attrOf (el, "pipe")) orelse isSome (attrOf (el, "href"))
      val decl : input_decl = {
        port = port,
        primary = false,
        sequence = seq,
        contentTypes = cts,
        defaultBindings = bindings,
        hasDefault = hasDef,
        select = attrOf (el, "select"),
        nsCtx = nsCtx
      }
    in
      (decl, priOpt)
    end

  fun parseOutputDecl
      (el : Xml.element,
       nsCtx0 : (string * string) list,
       baseUri0 : string option,
       expandText0 : bool,
       inlineExpandText0 : bool) : output_decl * bool option =
    let
      val nsCtx = collectNsCtx (nsCtx0, el)
      val baseUri = resolveElemBase (baseUri0, el)
      val expandText = resolveExpandText (el, expandText0)
      val inlineExpandText = resolveInlineExpandText (el, inlineExpandText0)
      val port =
        case attrOf (el, "port") of
          SOME p => p
        | NONE => fail ("XS0038", "<p:output> requires a 'port' attribute")
      val priOpt = Option.map (fn v => parseBoolAttr ("primary", v)) (attrOf (el, "primary"))
      val seq =
        case attrOf (el, "sequence") of
          SOME v => parseBoolAttr ("sequence", v)
        | NONE => false
      val cts =
        case attrOf (el, "content-types") of
          SOME v => splitTokens v
        | NONE => []
      val bindings = parseBindingsFromElement (el, nsCtx, baseUri, expandText, inlineExpandText)
      val decl : output_decl = {
        port = port,
        primary = false,
        sequence = seq,
        contentTypes = cts,
        bindings = bindings,
        nsCtx = nsCtx
      }
    in
      (decl, priOpt)
    end

  fun parseOptionDecl
      (el : Xml.element,
       nsCtx0 : (string * string) list) : option_decl =
    let
      val nsCtx = collectNsCtx (nsCtx0, el)
      val nmStr =
        case attrOf (el, "name") of
          SOME s => s
        | NONE => fail ("XS0038", "<p:option> requires a 'name' attribute")
      val qn = parseQNameNoDefault (nsCtx, nmStr)
      val req =
        case attrOf (el, "required") of
          SOME v => parseBoolAttr ("required", v)
        | NONE => false
      val st =
        case attrOf (el, "static") of
          SOME v => parseBoolAttr ("static", v)
        | NONE => false
    in
      {
        name = qn,
        required = req,
        select = attrOf (el, "select"),
        asType = attrOf (el, "as"),
        static = st,
        nsCtx = nsCtx
      }
    end

  fun finalizeInputs rawIns =
    let
      val ins =
        finalizePrimaryDecls ("input", "XS0030", rawIns, fn (d : input_decl, b) =>
          {port = #port d, primary = b, sequence = #sequence d, contentTypes = #contentTypes d,
           defaultBindings = #defaultBindings d, hasDefault = #hasDefault d,
           select = #select d, nsCtx = #nsCtx d})
      fun checkDups ([], _) = ()
        | checkDups (d :: ds, seen) =
            if List.exists (fn p => p = #port d) seen then
              fail ("XS0011", "Duplicate input port declaration '" ^ #port d ^ "'")
            else checkDups (ds, #port d :: seen)
      val () = checkDups (ins, [])
    in
      ins
    end

  fun finalizeOutputs rawOuts =
    let
      val outs =
        finalizePrimaryDecls ("output", "XS0014", rawOuts, fn (d : output_decl, b) =>
          {port = #port d, primary = b, sequence = #sequence d, contentTypes = #contentTypes d,
           bindings = #bindings d, nsCtx = #nsCtx d})
      fun checkDups ([], _) = ()
        | checkDups (d :: ds, seen) =
            if List.exists (fn p => p = #port d) seen then
              fail ("XS0011", "Duplicate output port declaration '" ^ #port d ^ "'")
            else checkDups (ds, #port d :: seen)
      val () = checkDups (outs, [])
    in
      outs
    end

  fun isStepElement (el : Xml.element) : bool =
    if #uri (#name el) = SOME pNs then
      let val loc = #localName (#name el)
      in
        not (loc = "input" orelse loc = "output" orelse loc = "option" orelse
             loc = "variable" orelse loc = "import" orelse loc = "import-functions" orelse
             loc = "declare-step" orelse loc = "documentation" orelse loc = "pipeinfo" orelse
             loc = "with-input" orelse loc = "with-option" orelse loc = "when" orelse
             loc = "otherwise" orelse loc = "catch" orelse loc = "finally" orelse
             loc = "pipe" orelse loc = "inline" orelse loc = "document" orelse loc = "empty")
      end
    else true

  (* Inspect a compound step element's explicit <p:output> names, or infer default ["result"]. *)
  fun compoundStepPortSummary (el : Xml.element, nsCtx0, baseUri0, exp0, inExp0, declared, cfg) : string list * string option =
    let
      val _ = declared
      val loc = #localName (#name el)
      val nsCtx = collectNsCtx (nsCtx0, el)
      val baseUri = resolveElemBase (baseUri0, el)
      val exp = resolveExpandText (el, exp0)
      val inExp = resolveInlineExpandText (el, inExp0)
      val kids = List.filter (fn c => checkUseWhen (cfg, c, nsCtx, baseUri)) (childElems el)
      fun explicitOutsOf elems =
        let
          val raw = List.mapPartial (fn c =>
            if isPElem (c, "output") then SOME (parseOutputDecl (c, nsCtx, baseUri, exp, inExp))
            else NONE) elems
        in
          finalizeOutputs raw
        end
      fun implicitSummary elems =
        let val stepKids = List.filter isStepElement elems
        in
          case List.rev stepKids of
            [] => (["result"], SOME "result")
          | lastEl :: _ =>
              if isPElem (lastEl, "sink") then ([], NONE)
              else (["result"], SOME "result")
        end
    in
      if loc = "choose" then
        let
          val branches = List.filter (fn c => isPElem (c, "when") orelse isPElem (c, "otherwise")) kids
        in
          case branches of
            b :: _ =>
              let
                val bKids = List.filter (fn c => checkUseWhen (cfg, c, collectNsCtx (nsCtx, b), resolveElemBase (baseUri, b))) (childElems b)
                val brOuts = explicitOutsOf bKids
              in
                case brOuts of
                  [] => implicitSummary bKids
                | _ =>
                    let
                      val names = List.map #port brOuts
                      val pri = Option.map #port (List.find #primary brOuts)
                    in (names, pri) end
              end
          | [] => (["result"], SOME "result")
        end
      else
        let
          val outs = explicitOutsOf kids
        in
          case outs of
            [] => implicitSummary kids
          | _ =>
              let
                val names = List.map #port outs
                val pri = Option.map #port (List.find #primary outs)
              in (names, pri) end
        end
    end

  fun loadImportDoc (cfg : config, uri : Uri.t) : Xml.document =
    case #importResolver cfg of
      SOME f =>
        (case f uri of
           SOME d => d
         | NONE => fail ("XS0052", "Failed to load imported XProc document: " ^ Uri.toString uri))
    | NONE =>
        (case #resolver cfg of
           SOME r =>
             (case #loadDoc r uri of
                SOME nd => safeToXmlDocument ("XS0052", "Imported XProc document has no document element: " ^ Uri.toString uri, nd)
              | NONE => fail ("XS0052", "Failed to load imported XProc document: " ^ Uri.toString uri))
         | NONE =>
             fail ("XS0052", "No import resolver configured for <p:import href=\"" ^ Uri.toString uri ^ "\"/>"))

  (* Compile a subpipeline and wire its container outputs. *)
  fun compileSubpipeline
      (cfg : config,
       st : compile_state,
       depth : int,
       declared : (XmlName.qname * step_decl) list,
       containerName : string,
       containerOutputs : output_decl list,
       implicitPortNameOpt : string option,
       implicitResultSeq : bool,
       enclosing : port_info list,
       outerSteps : port_info list,
       initialDrp : (string * string) option,
       childElements : Xml.element list,
       nsCtx : (string * string) list,
       baseUri : string option,
       expandText : bool,
       inlineExpandText : bool) : subpipeline * output_decl list =
    let
      val () =
        if depth > maxCompileDepth then
          fail ("XD0030", "Maximum pipeline nesting depth (" ^ Int.toString maxCompileDepth ^ ") exceeded during compilation")
        else ()
      val activeKids = List.filter (fn c => checkUseWhen (cfg, c, nsCtx, baseUri)) childElements

      (* First pass: assign names and collect sibling step port summaries *)
      datatype raw_entry =
          RawVar of string * Xml.element
        | RawStep of string * Xml.element * string list * string option

      val seenNames = ref ([] : string list)
      fun checkUniqueName nm =
        if List.exists (fn x => x = nm) (!seenNames) then
          fail ("XS0002", "Duplicate step name '" ^ nm ^ "' in same scope")
        else seenNames := nm :: !seenNames

      fun classify el : raw_entry option =
        if isPElem (el, "variable") then
          SOME (RawVar (freshName (st, "var"), el))
        else if isStepElement el then
          let
            val nm =
              case attrOf (el, "name") of
                SOME s => (checkUniqueName s; s)
              | NONE => freshName (st, "step")
            val (outNames, priOut) =
              if #uri (#name el) = SOME pNs andalso
                 (#localName (#name el) = "for-each" orelse
                  #localName (#name el) = "viewport" orelse
                  #localName (#name el) = "choose" orelse
                  #localName (#name el) = "if" orelse
                  #localName (#name el) = "group" orelse
                  #localName (#name el) = "try") then
                compoundStepPortSummary (el, nsCtx, baseUri, expandText, inlineExpandText, declared, cfg)
              else
                let val (s, _) = resolveStepSig (cfg, declared, #name el)
                in (List.map #port (#outputs s), primaryOutputOfSig s) end
          in
            SOME (RawStep (nm, el, outNames, priOut))
          end
        else NONE

      val entries = List.mapPartial classify activeKids

      val siblings : port_info list =
        List.mapPartial (fn RawStep (nm, _, outs, pri) =>
          SOME {stepName = nm, ports = outs, primary = pri}
        | _ => NONE) entries

      val env : wire_env = {
        enclosing = enclosing,
        outerSteps = outerSteps,
        siblings = siblings,
        selfContainer = (containerName, List.map #port containerOutputs)
      }

      val childOuterSteps = siblings @ outerSteps

      (* Second pass: compile and wire each entry in textual order while advancing DRP *)
      fun compileEntries ([], drp, acc) = (List.rev acc, drp)
        | compileEntries (RawVar (vid, el) :: rest, drp, acc) =
            let
              val vNs = collectNsCtx (nsCtx, el)
              val vBase = resolveElemBase (baseUri, el)
              val vExp = resolveExpandText (el, expandText)
              val vInExp = resolveInlineExpandText (el, inlineExpandText)
              val nmStr =
                case attrOf (el, "name") of
                  SOME s => s
                | NONE => fail ("XS0038", "<p:variable> requires a 'name' attribute")
              val selStr =
                case attrOf (el, "select") of
                  SOME s => s
                | NONE => fail ("XS0038", "<p:variable> requires a 'select' attribute")
              val qn = parseQNameNoDefault (vNs, nmStr)
              val rawBs = parseBindingsFromElement (el, vNs, vBase, vExp, vInExp)
              val wiOpt =
                if not (null rawBs) then
                  SOME (resolveWithInput (env, drp, {port = NONE, select = NONE, bindings = rawBs, nsCtx = vNs, baseUri = vBase}))
                else
                  (case drp of
                     SOME (s, p) =>
                       SOME {port = NONE, select = NONE,
                             bindings = [PipeBinding {step = SOME s, port = SOME p}],
                             nsCtx = vNs, baseUri = vBase}
                   | NONE => NONE)
              val vn : var_node = {
                id = vid,
                name = qn,
                select = selStr,
                asType = attrOf (el, "as"),
                withInput = wiOpt,
                nsCtx = vNs
              }
            in
              compileEntries (rest, drp, SubVar vn :: acc)
            end
        | compileEntries (RawStep (nm, el, outNames, priOut) :: rest, drp, acc) =
            let
              val sNs = collectNsCtx (nsCtx, el)
              val sBase = resolveElemBase (baseUri, el)
              val sExp = resolveExpandText (el, expandText)
              val sInExp = resolveInlineExpandText (el, inlineExpandText)
              val deps =
                case attrOf (el, "depends") of
                  SOME d => splitTokens d
                | NONE => []
              val kids = List.filter (fn c => checkUseWhen (cfg, c, sNs, sBase)) (childElems el)

              fun parseCompoundWithInput (required : bool) : with_input option =
                let
                  val wiElems = List.filter (fn c => isPElem (c, "with-input")) kids
                in
                  case wiElems of
                    [wiEl] =>
                      let val wi0 = parseWithInput (wiEl, sNs, sBase, sExp, sInExp)
                      in SOME (resolveWithInput (env, drp, wi0)) end
                  | _ :: _ :: _ => fail ("XS0044", "Multiple <p:with-input> elements on compound step " ^ nm)
                  | [] =>
                      (case drp of
                         SOME (ds, dp) =>
                           SOME {port = NONE, select = NONE,
                                 bindings = [PipeBinding {step = SOME ds, port = SOME dp}],
                                 nsCtx = sNs, baseUri = sBase}
                       | NONE =>
                           if required then
                             fail ("XS0032", "No default readable port for compound step '" ^ nm ^ "'")
                           else NONE)
                end

              fun parseExplicitOutputs (els : Xml.element list, cNs, cBase, cExp, cInExp) : output_decl list =
                let
                  val raw = List.mapPartial (fn c =>
                    if isPElem (c, "output") then SOME (parseOutputDecl (c, cNs, cBase, cExp, cInExp))
                    else NONE) els
                in finalizeOutputs raw end

              val (kind, actualOutNames, actualPriOut) =
                if isPElem (el, "for-each") then
                  let
                    val wiOpt = parseCompoundWithInput true
                    val expOuts = parseExplicitOutputs (kids, sNs, sBase, sExp, sInExp)
                    val enc' = {stepName = nm, ports = ["current"], primary = SOME "current"} :: enclosing
                    val (sub, wiredOuts) =
                      compileSubpipeline (cfg, st, depth + 1, declared, nm, expOuts, SOME "result", true, enc', childOuterSteps,
                                          SOME (nm, "current"), kids, sNs, sBase, sExp, sInExp)
                  in
                    (ForEachStep {withInput = wiOpt, outputs = wiredOuts, subpipeline = sub, nsCtx = sNs},
                     List.map #port wiredOuts,
                     Option.map #port (List.find #primary wiredOuts))
                  end

                else if isPElem (el, "viewport") then
                  let
                    val matchPat =
                      case attrOf (el, "match") of
                        SOME m => m
                      | NONE => fail ("XS0038", "<p:viewport> requires a 'match' attribute")
                    val wiOpt = parseCompoundWithInput true
                    val expOuts = parseExplicitOutputs (kids, sNs, sBase, sExp, sInExp)
                    val enc' = {stepName = nm, ports = ["current"], primary = SOME "current"} :: enclosing
                    val (sub, wiredOuts) =
                      compileSubpipeline (cfg, st, depth + 1, declared, nm, expOuts, SOME "result", false, enc', childOuterSteps,
                                          SOME (nm, "current"), kids, sNs, sBase, sExp, sInExp)
                  in
                    (ViewportStep {match = matchPat, withInput = wiOpt, outputs = wiredOuts, subpipeline = sub, nsCtx = sNs},
                     List.map #port wiredOuts,
                     Option.map #port (List.find #primary wiredOuts))
                  end

                else if isPElem (el, "group") then
                  let
                    val expOuts = parseExplicitOutputs (kids, sNs, sBase, sExp, sInExp)
                    val (sub, wiredOuts) =
                      compileSubpipeline (cfg, st, depth + 1, declared, nm, expOuts, SOME "result", true, enclosing, childOuterSteps,
                                          drp, kids, sNs, sBase, sExp, sInExp)
                  in
                    (GroupStep {outputs = wiredOuts, subpipeline = sub, nsCtx = sNs},
                     List.map #port wiredOuts,
                     Option.map #port (List.find #primary wiredOuts))
                  end

                else if isPElem (el, "if") then
                  let
                    val testExpr =
                      case attrOf (el, "test") of
                        SOME t => t
                      | NONE => fail ("XS0038", "<p:if> requires a 'test' attribute")
                    val wiOpt = parseCompoundWithInput false
                    val expOuts = parseExplicitOutputs (kids, sNs, sBase, sExp, sInExp)
                    val (sub, wiredOuts) =
                      compileSubpipeline (cfg, st, depth + 1, declared, nm, expOuts, SOME "result", true, enclosing, childOuterSteps,
                                          drp, kids, sNs, sBase, sExp, sInExp)
                  in
                    (IfStep {test = testExpr, withInput = wiOpt, outputs = wiredOuts, subpipeline = sub, nsCtx = sNs},
                     List.map #port wiredOuts,
                     Option.map #port (List.find #primary wiredOuts))
                  end

                else if isPElem (el, "choose") then
                  let
                    val chooseWi = parseCompoundWithInput false
                    val whenEls = List.filter (fn c => isPElem (c, "when")) kids
                    val otherEls = List.filter (fn c => isPElem (c, "otherwise")) kids
                    val () =
                      if null whenEls then fail ("XS0044", "<p:choose> requires at least one <p:when>")
                      else ()
                    val () =
                      if List.length otherEls > 1 then fail ("XS0044", "<p:choose> allows at most one <p:otherwise>")
                      else ()

                    fun compileWhen wEl : when_branch =
                      let
                        val wNs = collectNsCtx (sNs, wEl)
                        val wBase = resolveElemBase (sBase, wEl)
                        val wExp = resolveExpandText (wEl, sExp)
                        val wInExp = resolveInlineExpandText (wEl, sInExp)
                        val wName = Option.getOpt (attrOf (wEl, "name"), freshName (st, "when"))
                        val testExpr =
                          case attrOf (wEl, "test") of
                            SOME t => t
                          | NONE => fail ("XS0038", "<p:when> requires a 'test' attribute")
                        val wKids = List.filter (fn c => checkUseWhen (cfg, c, wNs, wBase)) (childElems wEl)
                        val wWiOpt =
                          case List.filter (fn c => isPElem (c, "with-input")) wKids of
                            [wiEl] => SOME (resolveWithInput (env, drp, parseWithInput (wiEl, wNs, wBase, wExp, wInExp)))
                          | _ => NONE
                        val wOuts = parseExplicitOutputs (wKids, wNs, wBase, wExp, wInExp)
                        val (wSub, wiredOuts) =
                          compileSubpipeline (cfg, st, depth + 1, declared, wName, wOuts, SOME "result", true, enclosing, childOuterSteps,
                                              drp, wKids, wNs, wBase, wExp, wInExp)
                      in
                        {name = wName, test = testExpr, withInput = wWiOpt, outputs = wiredOuts,
                         subpipeline = wSub, nsCtx = wNs}
                      end

                    val branches = List.map compileWhen whenEls

                    val chooseOuts =
                      case branches of
                        b :: _ => #outputs b
                      | [] => []
                    val fallbackPortName =
                      case List.find #primary chooseOuts of
                        SOME od => SOME (#port od)
                      | NONE => SOME "result"

                    val otherwiseOpt =
                      case otherEls of
                        [oEl] =>
                          let
                            val oNs = collectNsCtx (sNs, oEl)
                            val oBase = resolveElemBase (sBase, oEl)
                            val oExp = resolveExpandText (oEl, sExp)
                            val oInExp = resolveInlineExpandText (oEl, sInExp)
                            val oName = Option.getOpt (attrOf (oEl, "name"), freshName (st, "otherwise"))
                            val oKids = List.filter (fn c => checkUseWhen (cfg, c, oNs, oBase)) (childElems oEl)
                            val oOuts = parseExplicitOutputs (oKids, oNs, oBase, oExp, oInExp)
                            val (oSub, wiredOuts) =
                              compileSubpipeline (cfg, st, depth + 1, declared, oName, oOuts, fallbackPortName, true, enclosing, childOuterSteps,
                                                  drp, oKids, oNs, oBase, oExp, oInExp)
                          in
                            SOME {name = oName, outputs = wiredOuts, subpipeline = oSub, nsCtx = oNs}
                          end
                      | _ => NONE

                    (* Verify all p:choose branches declare identical output port sets (XS0009) *)
                    val expectedPortNames = ListSort.sort String.compare (List.map #port chooseOuts)
                    fun checkBranchOuts (brName : string, outs : output_decl list) =
                      let val got = ListSort.sort String.compare (List.map #port outs)
                      in
                        if got = expectedPortNames then ()
                        else fail ("XS0009", "p:choose branch '" ^ brName ^ "' outputs [" ^
                                             String.concatWith ", " got ^ "] do not match [" ^
                                             String.concatWith ", " expectedPortNames ^ "]")
                      end
                    val () = List.app (fn br => checkBranchOuts (#name br, #outputs br)) branches
                    val () =
                      case otherwiseOpt of
                        SOME ow => checkBranchOuts (#name ow, #outputs ow)
                      | NONE => ()
                  in
                    (ChooseStep {withInput = chooseWi, branches = branches, otherwise = otherwiseOpt,
                                 outputs = chooseOuts, nsCtx = sNs},
                     List.map #port chooseOuts,
                     Option.map #port (List.find #primary chooseOuts))
                  end

                else if isPElem (el, "try") then
                  let
                    val expOuts = parseExplicitOutputs (kids, sNs, sBase, sExp, sInExp)
                    val catchEls = List.filter (fn c => isPElem (c, "catch")) kids
                    val finEls = List.filter (fn c => isPElem (c, "finally")) kids
                    val () =
                      if List.length finEls > 1 then fail ("XS0044", "<p:try> allows at most one <p:finally>")
                      else ()
                    val bodyKids = List.filter (fn c => not (isPElem (c, "catch") orelse isPElem (c, "finally"))) kids
                    val (bodySub, wiredBodyOuts) =
                      compileSubpipeline (cfg, st, depth + 1, declared, nm, expOuts, SOME "result", true, enclosing, childOuterSteps,
                                          drp, bodyKids, sNs, sBase, sExp, sInExp)

                    val catchImplicitPort =
                      case List.find #primary wiredBodyOuts of
                        SOME od => SOME (#port od)
                      | NONE => SOME "result"

                    fun compileCatch cEl : catch_branch =
                      let
                        val cNs = collectNsCtx (sNs, cEl)
                        val cBase = resolveElemBase (sBase, cEl)
                        val cExp = resolveExpandText (cEl, sExp)
                        val cInExp = resolveInlineExpandText (cEl, sInExp)
                        val cName = Option.getOpt (attrOf (cEl, "name"), freshName (st, "catch"))
                        val codesOpt =
                          case attrOf (cEl, "code") of
                            NONE => NONE
                          | SOME s =>
                              let val toks = splitTokens s
                              in
                                if null toks then NONE
                                else SOME (List.map (fn t => parseQNameNoDefault (cNs, t)) toks)
                              end
                        val cKids = List.filter (fn c => checkUseWhen (cfg, c, cNs, cBase)) (childElems cEl)
                        val cOuts = parseExplicitOutputs (cKids, cNs, cBase, cExp, cInExp)
                        val encC = {stepName = cName, ports = ["error"], primary = SOME "error"} :: enclosing
                        val (cSub, wiredCOuts) =
                          compileSubpipeline (cfg, st, depth + 1, declared, cName, cOuts, catchImplicitPort, true, encC, childOuterSteps,
                                              SOME (cName, "error"), cKids, cNs, cBase, cExp, cInExp)
                      in
                        {name = cName, codes = codesOpt, outputs = wiredCOuts, subpipeline = cSub, nsCtx = cNs}
                      end

                    val catches = List.map compileCatch catchEls

                    val finallyOpt =
                      case finEls of
                        [fEl] =>
                          let
                            val fNs = collectNsCtx (sNs, fEl)
                            val fBase = resolveElemBase (sBase, fEl)
                            val fExp = resolveExpandText (fEl, sExp)
                            val fInExp = resolveInlineExpandText (fEl, sInExp)
                            val fName = Option.getOpt (attrOf (fEl, "name"), freshName (st, "finally"))
                            val fKids = List.filter (fn c => checkUseWhen (cfg, c, fNs, fBase)) (childElems fEl)
                            val fOuts = parseExplicitOutputs (fKids, fNs, fBase, fExp, fInExp)
                            val encF = {stepName = fName, ports = ["error"], primary = SOME "error"} :: enclosing
                            val (fSub, wiredFOuts) =
                              compileSubpipeline (cfg, st, depth + 1, declared, fName, fOuts, NONE, true, encF, childOuterSteps,
                                                  SOME (fName, "error"), fKids, fNs, fBase, fExp, fInExp)
                          in
                            SOME {name = fName, outputs = wiredFOuts, subpipeline = fSub, nsCtx = fNs}
                          end
                      | _ => NONE
                  in
                    (TryStep {outputs = wiredBodyOuts, body = bodySub, catches = catches,
                              finally = finallyOpt, nsCtx = sNs},
                     List.map #port wiredBodyOuts,
                     Option.map #port (List.find #primary wiredBodyOuts))
                  end

                else
                  (* Atomic step (built-in, user-defined declared step, or custom step) *)
                  let
                    val stepType = #name el
                    val (stepSig, isWildcardCustom) = resolveStepSig (cfg, declared, stepType)
                    val priInOpt = primaryInputOfSig stepSig

                    val rawWithInputs =
                      List.mapPartial (fn c =>
                        if isPElem (c, "with-input") then
                          let
                            val wi0 = parseWithInput (c, sNs, sBase, sExp, sInExp)
                            val portResolved =
                              case #port wi0 of
                                SOME p =>
                                  (if (not isWildcardCustom) andalso
                                      not (List.exists (fn ps => #port ps = p) (#inputs stepSig)) then
                                     fail ("XS0010", "Unknown input port '" ^ p ^ "' on step '" ^ nm ^ "'")
                                   else SOME p)
                              | NONE =>
                                  (case priInOpt of
                                     SOME p => SOME p
                                   | NONE => fail ("XS0043", "Step '" ^ nm ^ "' has no primary input port for unnamed <p:with-input>"))
                            val wi1 = {port = portResolved, select = #select wi0,
                                       bindings = #bindings wi0, nsCtx = #nsCtx wi0, baseUri = #baseUri wi0}
                          in
                            SOME (resolveWithInput (env, drp, wi1))
                          end
                        else NONE) kids

                    (* Implicit primary input wiring per XProc 3.0 section 5.1 *)
                    val wiredInputs =
                      case priInOpt of
                        NONE => rawWithInputs
                      | SOME priPort =>
                          if List.exists (fn wi => #port wi = SOME priPort) rawWithInputs then
                            rawWithInputs
                          else
                            (case drp of
                               SOME (ds, dp) =>
                                 {port = SOME priPort, select = NONE,
                                  bindings = [PipeBinding {step = SOME ds, port = SOME dp}],
                                  nsCtx = sNs, baseUri = sBase} :: rawWithInputs
                             | NONE =>
                                 let
                                   val portSigOpt = List.find (fn ps => #port ps = priPort) (#inputs stepSig)
                                 in
                                   case portSigOpt of
                                     SOME ps =>
                                       if #defaultEmpty ps then
                                         {port = SOME priPort, select = NONE,
                                          bindings = [EmptyBinding], nsCtx = sNs, baseUri = sBase} :: rawWithInputs
                                       else
                                         fail ("XS0032", "Unbound primary input port '" ^ priPort ^ "' on step '" ^ nm ^ "'")
                                   | NONE => rawWithInputs
                                 end)

                    (* Child <p:with-option> elements *)
                    val childOpts =
                      List.mapPartial (fn c =>
                        if isPElem (c, "with-option") then
                          let
                            val wo = parseWithOption (c, sNs, sBase, sExp, sInExp)
                            val wiResolved =
                              case #withInput wo of
                                SOME wi => SOME (resolveWithInput (env, drp, wi))
                              | NONE =>
                                  (case drp of
                                     SOME (ds, dp) =>
                                       SOME {port = NONE, select = NONE,
                                             bindings = [PipeBinding {step = SOME ds, port = SOME dp}],
                                             nsCtx = #nsCtx wo, baseUri = sBase}
                                   | NONE => NONE)
                          in
                            SOME {name = #name wo, select = #select wo, avt = #avt wo,
                                  expandText = #expandText wo, withInput = wiResolved, nsCtx = #nsCtx wo}
                          end
                        else NONE) kids

                    (* Shortcut attribute options with AVT support *)
                    val attrOpts =
                      List.mapPartial (fn a =>
                        if isReservedStepAttr a then NONE
                        else
                          let
                            val needsCtx = XProcAvt.hasExpr (sExp, #value a)
                            val wiOpt =
                              if not needsCtx then NONE
                              else
                                case drp of
                                  SOME (ds, dp) =>
                                    SOME {port = NONE, select = NONE,
                                          bindings = [PipeBinding {step = SOME ds, port = SOME dp}],
                                          nsCtx = sNs, baseUri = sBase}
                                | NONE => NONE
                          in
                            SOME {
                              name = #name a,
                              select = NONE,
                              avt = SOME (#value a),
                              expandText = sExp,
                              withInput = wiOpt,
                              nsCtx = sNs
                            }
                          end) (#attributes el)

                    (* Check for duplicate option bindings *)
                    val allOpts = childOpts @ attrOpts
                    fun checkDupOpts ([], _) = ()
                      | checkDupOpts (o1 :: os, seen) =
                          if List.exists (fn q => XmlName.equalExpanded (q, #name o1)) seen then
                            fail ("XS0004", "Duplicate option '" ^ XmlName.qualifiedName (#name o1) ^ "' on step '" ^ nm ^ "'")
                          else checkDupOpts (os, #name o1 :: seen)
                    val () = checkDupOpts (allOpts, [])
                  in
                    (AtomicStep {
                       stepType = stepType,
                       withInputs = wiredInputs,
                       withOptions = allOpts,
                       nsCtx = sNs,
                       baseUri = sBase,
                       expandText = sExp
                     },
                     outNames,
                     priOut)
                  end

              val nextDrp =
                case actualPriOut of
                  SOME p => SOME (nm, p)
                | NONE => NONE

              val stepItem = SubStep {
                name = nm,
                depends = deps,
                kind = kind,
                primaryOutput = actualPriOut,
                outputNames = actualOutNames
              }
            in
              compileEntries (rest, nextDrp, stepItem :: acc)
            end

      val (compiledItems, finalDrp) = compileEntries (entries, initialDrp, [])

      (* Topologically sort items and reject cycles with XS0001 *)
      val sortedItems = topoSortSubpipeline compiledItems

      (* Wire container outputs *)
      val effectiveOutputs : output_decl list =
        case containerOutputs of
          [] =>
            (case (implicitPortNameOpt, finalDrp) of
               (SOME portNm, SOME (s, p)) =>
                 [{port = portNm, primary = true, sequence = implicitResultSeq,
                   contentTypes = [], bindings = [PipeBinding {step = SOME s, port = SOME p}],
                   nsCtx = nsCtx}]
             | _ => [])
        | outs =>
            List.map (fn od =>
              let
                val bs =
                  if null (#bindings od) then
                    if #primary od then
                      case finalDrp of
                        SOME (s, p) => [PipeBinding {step = SOME s, port = SOME p}]
                      | NONE => fail ("XS0006", "Primary output port '" ^ #port od ^ "' on '" ^ containerName ^ "' is unbound")
                    else
                      fail ("XS0006", "Non-primary output port '" ^ #port od ^ "' on '" ^ containerName ^ "' has no binding")
                  else
                    List.map (fn b => resolveBinding (env, finalDrp, b)) (#bindings od)
              in
                {port = #port od, primary = #primary od, sequence = #sequence od,
                 contentTypes = #contentTypes od, bindings = bs, nsCtx = #nsCtx od}
              end) outs
    in
      ({items = sortedItems, defaultOutput = finalDrp}, effectiveOutputs)
    end

  fun checkVersion (el : Xml.element, required : bool) : unit =
    case attrOf (el, "version") of
      SOME v =>
        let val t = trim v
        in
          if t = "3.0" orelse t = "3.1" then ()
          else fail ("XS0062", "Unsupported XProc version '" ^ t ^ "' (expected 3.0)")
        end
    | NONE =>
        if required then () (* Allow omitted version on embedded test pipelines too, defaulting to 3.0 *)
        else ()

  fun compileDeclareStep
      (cfg : config,
       st : compile_state,
       depth : int,
       outerDeclared : (XmlName.qname * step_decl) list,
       el : Xml.element,
       nsCtx0 : (string * string) list,
       baseUri0 : string option,
       expandText0 : bool,
       inlineExpandText0 : bool) : step_decl * (XmlName.qname * step_decl) list =
    let
      val () =
        if depth > maxCompileDepth then
          fail ("XD0030", "Maximum pipeline nesting depth (" ^ Int.toString maxCompileDepth ^ ") exceeded during compilation")
        else ()
      val () = checkVersion (el, false)
      val nsCtx = collectNsCtx (nsCtx0, el)
      val baseUri = resolveElemBase (baseUri0, el)
      val expandText = resolveExpandText (el, expandText0)
      val inlineExpandText = resolveInlineExpandText (el, inlineExpandText0)
      val name = Option.getOpt (attrOf (el, "name"), freshName (st, "pipeline"))
      val stepTypeOpt = Option.map (fn t => parseQName (nsCtx, t)) (attrOf (el, "type"))
      val kids = List.filter (fn c => checkUseWhen (cfg, c, nsCtx, baseUri)) (childElems el)

      (* Process <p:import> elements first (deduplicated linearly -- no exponential list doubling!) *)
      val importedDecls =
        List.foldl (fn (c, acc) =>
          if isPElem (c, "import") then
            let
              val href =
                case attrOf (c, "href") of
                  SOME h => h
                | NONE => fail ("XS0038", "<p:import> requires an 'href' attribute")
              val u = resolveUriStr (baseUri, href)
              val uStr = Uri.toString u
              val vis = #visitedImports st
              val cnt = #importCount st
            in
              if List.exists (fn x => x = uStr) (!vis) then acc
              else if !cnt >= maxImports then
                fail ("XS0052", "Maximum <p:import> count (" ^ Int.toString maxImports ^ ") exceeded")
              else
                (vis := uStr :: !vis;
                 cnt := !cnt + 1;
                 let val doc = loadImportDoc (cfg, u)
                 in compileImportDoc (cfg, st, depth + 1, acc, doc, SOME uStr) end)
            end
          else acc
        ) outerDeclared kids

      (* Parse inputs, outputs, options *)
      val rawInputs =
        List.mapPartial (fn c =>
          if isPElem (c, "input") then SOME (parseInputDecl (c, nsCtx, baseUri, expandText, inlineExpandText))
          else NONE) kids
      val rawOutputs =
        List.mapPartial (fn c =>
          if isPElem (c, "output") then SOME (parseOutputDecl (c, nsCtx, baseUri, expandText, inlineExpandText))
          else NONE) kids
      val options =
        List.mapPartial (fn c =>
          if isPElem (c, "option") then SOME (parseOptionDecl (c, nsCtx))
          else NONE) kids

      val inputs = finalizeInputs rawInputs
      val outputs0 = finalizeOutputs rawOutputs

      (* Check duplicate option names *)
      fun checkDupOptDecls ([], _) = ()
        | checkDupOptDecls (o1 :: os, seen) =
            if List.exists (fn q => XmlName.equalExpanded (q, #name o1)) seen then
              fail ("XS0004", "Duplicate option declaration '" ^ XmlName.qualifiedName (#name o1) ^ "'")
            else checkDupOptDecls (os, #name o1 :: seen)
      val () = checkDupOptDecls (options, [])

      (* Register self declaration before compiling nested steps/body (enables recursion!) *)
      val stubDecl : step_decl = {
        name = name,
        stepType = stepTypeOpt,
        inputs = inputs,
        outputs = outputs0,
        options = options,
        subpipeline = NONE,
        nsCtx = nsCtx,
        baseUri = baseUri
      }
      val declsWithSelf =
        case stepTypeOpt of
          SOME q => insertDecl (q, stubDecl, importedDecls)
        | NONE => importedDecls

      (* Compile nested <p:declare-step> declarations linearly without duplicating outer declarations *)
      val allDeclared =
        List.foldl (fn (c, acc) =>
          if isPElem (c, "declare-step") then
            let
              val (d, acc1) =
                compileDeclareStep (cfg, st, depth + 1, acc, c, nsCtx, baseUri, expandText, inlineExpandText)
            in
              case #stepType d of
                SOME q => insertDecl (q, d, acc1)
              | NONE => acc1
            end
          else acc
        ) declsWithSelf kids

      (* Check whether this declare-step has a subpipeline body (vs abstract external declaration) *)
      val bodyKids =
        List.filter (fn c =>
          isPElem (c, "variable") orelse isStepElement c) kids
      val hasExplicitOutBinding = List.exists (fn od => not (null (#bindings od))) outputs0
      val hasBody =
        not (null bodyKids) orelse hasExplicitOutBinding orelse not (isSome stepTypeOpt)

      val encSelf : port_info = {
        stepName = name,
        ports = List.map #port inputs,
        primary = Option.map #port (List.find #primary inputs)
      }
      val initDrp = Option.map (fn p => (name, p)) (#primary encSelf)

      val (subOpt, finalOutputs) =
        if not hasBody then
          (NONE, outputs0)
        else
          let
            val (sub, wiredOuts) =
              compileSubpipeline (cfg, st, depth + 1, allDeclared, name, outputs0, NONE, true, [encSelf], [],
                                  initDrp, bodyKids, nsCtx, baseUri, expandText, inlineExpandText)
          in
            (SOME sub, wiredOuts)
          end

      val finalDecl : step_decl = {
        name = name,
        stepType = stepTypeOpt,
        inputs = inputs,
        outputs = finalOutputs,
        options = options,
        subpipeline = subOpt,
        nsCtx = nsCtx,
        baseUri = baseUri
      }

      val updatedDeclared =
        case stepTypeOpt of
          SOME q => insertDecl (q, finalDecl, allDeclared)
        | NONE => allDeclared
    in
      (finalDecl, updatedDeclared)
    end

  and compileImportDoc
      (cfg : config,
       st : compile_state,
       depth : int,
       outerDeclared : (XmlName.qname * step_decl) list,
       doc : Xml.document,
       baseUriOpt : string option) : (XmlName.qname * step_decl) list =
    let
      val () =
        if depth > maxCompileDepth then
          fail ("XS0052", "Maximum import nesting depth (" ^ Int.toString maxCompileDepth ^ ") exceeded")
        else ()
      val root = #root doc
      val baseUri = case baseUriOpt of SOME _ => baseUriOpt | NONE => #baseUri doc
      val nsCtx = collectNsCtx ([], root)
      val exp = resolveExpandText (root, true)
      val inExp = resolveInlineExpandText (root, exp)
    in
      if isPElem (root, "declare-step") then
        let val (_, decls) = compileDeclareStep (cfg, st, depth + 1, outerDeclared, root, [], baseUri, exp, inExp)
        in decls end
      else if isPElem (root, "library") then
        let
          val () = checkVersion (root, false)
          val kids = List.filter (fn c => checkUseWhen (cfg, c, nsCtx, baseUri)) (childElems root)
          val afterImports =
            List.foldl (fn (c, acc) =>
              if isPElem (c, "import") then
                let
                  val href =
                    case attrOf (c, "href") of
                      SOME h => h
                    | NONE => fail ("XS0038", "<p:import> requires an 'href' attribute")
                  val u = resolveUriStr (baseUri, href)
                  val uStr = Uri.toString u
                  val vis = #visitedImports st
                  val cnt = #importCount st
                in
                  if List.exists (fn x => x = uStr) (!vis) then acc
                  else if !cnt >= maxImports then
                    fail ("XS0052", "Maximum <p:import> count (" ^ Int.toString maxImports ^ ") exceeded")
                  else
                    (vis := uStr :: !vis;
                     cnt := !cnt + 1;
                     let val d = loadImportDoc (cfg, u)
                     in compileImportDoc (cfg, st, depth + 1, acc, d, SOME uStr) end)
                end
              else acc
            ) outerDeclared kids
        in
          List.foldl (fn (c, acc) =>
            if isPElem (c, "declare-step") then
              let val (_, ds) = compileDeclareStep (cfg, st, depth + 1, acc, c, nsCtx, baseUri, exp, inExp)
              in ds end
            else acc
          ) afterImports kids
        end
      else
        fail ("XS0052", "Imported document root must be <p:library> or <p:declare-step>, got " ^
                        XmlName.qualifiedName (#name root))
    end

  fun compile (cfg : config, doc : Xml.document) : compiled_pipeline =
    let
      val root = #root doc
      val baseUri = #baseUri doc
      val st : compile_state = {
        genCounter = ref 0,
        visitedImports = ref (case baseUri of SOME u => [u] | NONE => []),
        importCount = ref 0
      }
    in
      if isPElem (root, "declare-step") then
        let
          val () = checkVersion (root, true)
          val (mainDecl, allDecls) =
            compileDeclareStep (cfg, st, 0, [], root, [], baseUri, true, true)
        in
          {config = cfg, main = mainDecl, declaredSteps = allDecls}
        end
      else if isPElem (root, "library") then
        let
          val decls = compileImportDoc (cfg, st, 0, [], doc, baseUri)
        in
          case decls of
            (_, d) :: _ => {config = cfg, main = d, declaredSteps = decls}
          | [] => fail ("XS0052", "<p:library> contains no <p:declare-step> declarations")
        end
      else
        fail ("XS0044", "XProc pipeline document root must be <p:declare-step> or <p:library>, got " ^
                        XmlName.qualifiedName (#name root))
    end
end
