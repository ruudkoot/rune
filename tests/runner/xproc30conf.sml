(* Pure-SML XProc 3.0 Conformance Test Suite (xproc/3.0-test-suite) harness
   parsing <t:test> documents (http://xproc.org/ns/testsuite/3.0) over
   lib/xml, lib/xdm, lib/xpath, and lib/xproc
   (docs/plans/lib/xml-part2.md, M12). *)

structure XProc30ConfRunner =
struct
  val testNs = "http://xproc.org/ns/testsuite/3.0"
  val schNs = "http://purl.oclc.org/dsdl/schematron"
  val pNs = "http://www.w3.org/ns/xproc"

  fun trim (s : string) : string =
    let
      val n = size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun fileExists path =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isDir path =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun readFileText path =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun readFileBytes path =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 16384)
        in if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc) else loop (v :: acc) end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in res end

  fun normalizePath (p : string) : string =
    let
      val isAbs = size p > 0 andalso String.sub (p, 0) = #"/"
      val segs = String.tokens (fn c => c = #"/") p
      fun step ([], acc) = List.rev acc
        | step ("." :: rest, acc) = step (rest, acc)
        | step (".." :: rest, _ :: acc) = step (rest, acc)
        | step (".." :: rest, []) = step (rest, [])
        | step (s :: rest, acc) = step (rest, s :: acc)
      val joined = String.concatWith "/" (step (segs, []))
    in
      if isAbs then "/" ^ joined else joined
    end

  fun joinRel (baseFileOrDir : string, rel : string) : string =
    let
      val cleanRel =
        if String.isPrefix "file://" rel then String.extract (rel, 7, NONE)
        else rel
    in
      if size cleanRel > 0 andalso String.sub (cleanRel, 0) = #"/" then
        normalizePath cleanRel
      else
        let
          val dir =
            if size baseFileOrDir > 0 andalso String.sub (baseFileOrDir, size baseFileOrDir - 1) = #"/" then
              baseFileOrDir
            else
              OS.Path.dir baseFileOrDir
        in
          normalizePath (dir ^ "/" ^ cleanRel)
        end
    end

  fun pathToFileUri (path : string) : string =
    if String.isPrefix "file://" path then path
    else if size path > 0 andalso String.sub (path, 0) = #"/" then "file://" ^ path
    else "file:///" ^ path

  fun uriToLocalPath (u : Uri.t) : string option =
    let val s = Uri.toString u
    in
      if String.isPrefix "file://" s then SOME (normalizePath (String.extract (s, 7, NONE)))
      else if String.isPrefix "http://" s orelse String.isPrefix "https://" s then NONE
      else SOME (normalizePath s)
    end

  fun parseLocalXml (path : string) : Xml.document =
    let
      val cfg =
        XmlConfig.withLimits XmlConfig.unlimited
          (XmlConfig.withBaseUri (SOME (pathToFileUri path)) XmlConfig.default)
    in
      Xml.parseFile cfg path
    end

  fun childElems (el : Xml.element) : Xml.element list =
    List.mapPartial (fn Xml.Element c => SOME c | _ => NONE) (#children el)

  fun attrOf (el : Xml.element, nm : string) : string option =
    case List.find (fn a => #uri (#name a) = NONE andalso #localName (#name a) = nm) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun isTestElem (el : Xml.element, loc : string) : bool =
    #localName (#name el) = loc andalso (#uri (#name el) = SOME testNs orelse #uri (#name el) = NONE)

  fun isSchElem (el : Xml.element, loc : string) : bool =
    #localName (#name el) = loc andalso (#uri (#name el) = SOME schNs orelse #uri (#name el) = NONE)

  fun elemText (el : Xml.element) : string =
    String.concat (List.map (fn Xml.Text s => s | Xml.Element c => elemText c | _ => "") (#children el))

  fun collectNs (parentNs : (string * string) list, el : Xml.element) : (string * string) list =
    List.foldl (fn (d : XmlStream.ns_decl, acc) =>
      let
        val p = Option.getOpt (#prefix d, "")
        val rest = List.filter (fn (k, _) => k <> p) acc
      in
        if #uri d = "" then rest else (p, #uri d) :: rest
      end
    ) parentNs (#namespaces el)

  fun mergeElemNamespaces (el : Xml.element, nsCtx : (string * string) list) : Xml.element =
    let
      val existing = List.map (fn d => Option.getOpt (#prefix d, "")) (#namespaces el)
      val inherited =
        List.mapPartial (fn (p, u) =>
          if List.exists (fn e => e = p) existing then NONE
          else SOME {prefix = if p = "" then NONE else SOME p, uri = u}
        ) nsCtx
    in
      {
        name = #name el,
        namespaces = inherited @ #namespaces el,
        attributes = #attributes el,
        children = #children el
      }
    end

  fun elemToDoc (el : Xml.element, nsCtx : (string * string) list, baseUri : string option) : Xml.document =
    {
      version = XmlName.V1_0,
      encoding = SOME "UTF-8",
      standalone = NONE,
      baseUri = baseUri,
      prolog = [],
      doctype = NONE,
      root = mergeElemNamespaces (el, nsCtx),
      epilog = []
    }

  fun parseQNameStr (nsCtx : (string * string) list, raw : string) : XmlName.qname =
    let val s = trim raw
    in
      if size s >= 3 andalso String.sub (s, 0) = #"Q" andalso String.sub (s, 1) = #"{" then
        let
          fun findC i = if i >= size s then i else if String.sub (s, i) = #"}" then i else findC (i + 1)
          val ci = findC 2
          val u = trim (String.substring (s, 2, ci - 2))
          val loc = if ci + 1 < size s then String.extract (s, ci + 1, NONE) else ""
        in {uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE} end
      else
        case XmlName.splitQName s of
          SOME (SOME pref, loc) =>
            let
              val uOpt =
                case List.find (fn (p, _) => p = pref) nsCtx of
                  SOME (_, u) => SOME u
                | NONE =>
                    if pref = "err" then SOME "http://www.w3.org/ns/xproc-error"
                    else if pref = "p" then SOME pNs
                    else NONE
            in {uri = uOpt, localName = loc, prefix = SOME pref} end
        | SOME (NONE, loc) => {uri = NONE, localName = loc, prefix = NONE}
        | NONE => {uri = NONE, localName = s, prefix = NONE}
    end

  fun parseDocFromElem (testFilePath : string, nsCtx : (string * string) list, el : Xml.element) : XProc.port_doc =
    let
      val ctOpt = attrOf (el, "content-type")
      val srcOpt = attrOf (el, "src")
      val baseOpt = SOME (pathToFileUri testFilePath)
    in
      case srcOpt of
        SOME rel =>
          let
            val p = joinRel (testFilePath, rel)
            val ct = Option.getOpt (ctOpt,
              if String.isSuffix ".json" p then "application/json"
              else if String.isSuffix ".txt" p then "text/plain"
              else "application/xml")
          in
            if ct = "application/json" then
              let
                val jv = Json.decode (readFileText p)
                fun toXdm Json.Null = Xdm.empty
                  | toXdm (Json.Bool b) = Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Boolean, XdmAtomic.ABool b)))
                  | toXdm (Json.Number ns) = Xdm.singleton (Xdm.Atomic (XdmAtomic.parseLexical (XdmAtomic.Double, ns)))
                  | toXdm (Json.String s) = Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString s)))
                  | toXdm (Json.Array xs) = Xdm.singleton (Xdm.Array (Xdm.arrayFromList (List.map toXdm xs)))
                  | toXdm (Json.Object ms) =
                      Xdm.singleton (Xdm.Map (List.foldl (fn ((k, v), m) =>
                        Xdm.mapPut (m, XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString k), toXdm v)
                      ) Xdm.mapEmpty ms))
              in
                case Xdm.head (toXdm jv) of
                  SOME it => XProc.jsonDoc it
                | NONE => XProc.textDoc "null"
              end
            else if String.isPrefix "text/" ct andalso ct <> "text/xml" then
              XProc.textDoc (readFileText p)
            else if ct = "application/octet-stream" then
              XProc.binaryDoc (readFileBytes p)
            else
              XProc.xmlDoc (Xdm.fromDocument (parseLocalXml p))
          end
      | NONE =>
          let
            val ns1 = collectNs (nsCtx, el)
            val ct = Option.getOpt (ctOpt, "application/xml")
          in
            if ct = "application/json" then
              let
                val txt = trim (elemText el)
                val seq = XPath.evaluate XPath.defaultDynamic
                  (XPath.compile XPath.defaultStatic ("parse-json('" ^ String.translate (fn #"'" => "''" | c => str c) txt ^ "')"))
              in
                case Xdm.head seq of
                  SOME it => XProc.jsonDoc it
                | NONE => XProc.textDoc txt
              end
            else if String.isPrefix "text/" ct andalso ct <> "text/xml" then
              XProc.textDoc (elemText el)
            else
              (case childElems el of
                 c :: _ =>
                   let val d = elemToDoc (c, ns1, baseOpt)
                   in XProc.xmlDoc (Xdm.fromDocument d) end
               | [] => XProc.textDoc (elemText el))
          end
    end

  (* Evaluate embedded Schematron <s:schema> rules against output document *)
  fun checkSchematron (schEl : Xml.element, nsCtx0 : (string * string) list, outDoc : XProc.port_doc) : bool * string =
    let
      val nsCtx1 = collectNs (nsCtx0, schEl)
      val schemaEl =
        case List.find (fn c => isSchElem (c, "schema")) (childElems schEl) of
          SOME s => s
        | NONE => schEl
      val nsCtx2 = collectNs (nsCtx1, schemaEl)

      val extraNs =
        List.mapPartial (fn c =>
          if isSchElem (c, "ns") then
            case (attrOf (c, "prefix"), attrOf (c, "uri")) of
              (SOME p, SOME u) => SOME (p, u)
            | _ => NONE
          else NONE) (childElems schemaEl)

      val sc0 = XPath.defaultStatic
      val sc1 = List.foldl (fn ((p, u), acc) => if p = "" then acc else XPath.withNamespace (p, u) acc) sc0 (nsCtx2 @ extraNs)

      val ctxItem =
        case #payload outDoc of
          XProc.XmlPayload n => Xdm.Node n
        | XProc.JsonPayload it => it
        | XProc.TextPayload s => Xdm.Node (Xdm.makeDocument {baseUri = NONE, children = if s = "" then [] else [Xdm.makeText s]})
        | XProc.BinaryPayload bv => Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.Base64Binary, XdmAtomic.ABase64Binary bv))

      fun evalRule (ruleEl : Xml.element) : (bool * string) =
        let
          val ctxExpr = Option.getOpt (attrOf (ruleEl, "context"), "/")
          val dcRoot = XPath.withContextItem ctxItem XPath.defaultDynamic
          val ctxNodes =
            if ctxExpr = "/" then [ctxItem]
            else
              let
                val expr =
                  if String.isPrefix "/" ctxExpr orelse ctxExpr = "." then ctxExpr
                  else "descendant-or-self::node()/" ^ ctxExpr
                val s = XPath.evaluate dcRoot (XPath.compile sc1 expr)
              in Xdm.toList s end
          val checks = childElems ruleEl

          fun checkOneTarget target =
            let val dc = XPath.withContextItem target XPath.defaultDynamic
            in
              List.foldl (fn (chk, (okSoFar, errMsg)) =>
                if not okSoFar then (false, errMsg)
                else if isSchElem (chk, "assert") then
                  let
                    val testExpr = Option.getOpt (attrOf (chk, "test"), "true()")
                    val ok = XPathEval.ebv (XPath.evaluate dc (XPath.compile sc1 testExpr))
                  in
                    if ok then (true, "")
                    else (false, "schematron assert failed (" ^ testExpr ^ "): " ^ trim (elemText chk))
                  end
                else if isSchElem (chk, "report") then
                  let
                    val testExpr = Option.getOpt (attrOf (chk, "test"), "false()")
                    val fired = XPathEval.ebv (XPath.evaluate dc (XPath.compile sc1 testExpr))
                  in
                    if not fired then (true, "")
                    else (false, "schematron report triggered (" ^ testExpr ^ "): " ^ trim (elemText chk))
                  end
                else (true, "")
              ) (true, "") checks
            end

          fun walkTargets [] = (true, "")
            | walkTargets (t :: ts) =
                let val (ok, msg) = checkOneTarget t
                in if ok then walkTargets ts else (false, msg) end
        in
          if null ctxNodes then
            (false, "schematron rule context '" ^ ctxExpr ^ "' matched 0 nodes")
          else walkTargets ctxNodes
        end

      fun walkPatterns [] = (true, "")
        | walkPatterns (el :: rest) =
            if isSchElem (el, "pattern") then
              let
                val rules = List.filter (fn c => isSchElem (c, "rule")) (childElems el)
                fun walkRules [] = walkPatterns rest
                  | walkRules (r :: rs) =
                      let val (ok, msg) = evalRule r
                      in if ok then walkRules rs else (false, msg) end
              in walkRules rules end
            else if isSchElem (el, "rule") then
              let val (ok, msg) = evalRule el
              in if ok then walkPatterns rest else (false, msg) end
            else walkPatterns rest
    in
      walkPatterns (childElems schemaEl)
      handle ex => (false, "schematron evaluation error: " ^ General.exnMessage ex)
    end

  fun comparePortDoc (actual : XProc.port_doc, expected : XProc.port_doc) : bool * string =
    case (#payload actual, #payload expected) of
      (XProc.XmlPayload na, XProc.XmlPayload ne) =>
        ((let
            val ca = Xml.canonical Xml.JamesClarkXmlTest (Xdm.toXmlDocument na)
            val ce = Xml.canonical Xml.JamesClarkXmlTest (Xdm.toXmlDocument ne)
          in
            if ca = ce then (true, "")
            else (false, "XML mismatch: got [" ^ ca ^ "] expected [" ^ ce ^ "]")
          end)
         handle _ =>
           if XPathEval.deepEqual String.compare (Xdm.singleton (Xdm.Node na), Xdm.singleton (Xdm.Node ne)) then (true, "")
           else (false, "XDM node mismatch"))
    | (XProc.JsonPayload ja, XProc.JsonPayload je) =>
        if XPathEval.deepEqual String.compare (Xdm.singleton ja, Xdm.singleton je) then (true, "")
        else
          let
            val p = XdmSerialize.withMethod XdmSerialize.Json XdmSerialize.default
            val sa = XdmSerialize.serializeString p (Xdm.singleton ja)
            val se = XdmSerialize.serializeString p (Xdm.singleton je)
          in (false, "JSON mismatch: got [" ^ sa ^ "] expected [" ^ se ^ "]") end
    | (XProc.TextPayload sa, XProc.TextPayload se) =>
        if trim sa = trim se then (true, "")
        else (false, "Text mismatch: got [" ^ sa ^ "] expected [" ^ se ^ "]")
    | (XProc.BinaryPayload ba, XProc.BinaryPayload be) =>
        if ba = be then (true, "")
        else (false, "Binary payload mismatch")
    | _ =>
        (false, "Payload kind mismatch (actual " ^ #contentType actual ^ ", expected " ^ #contentType expected ^ ")")

  fun runTestFile (testPath : string, passN : int ref, failN : int ref, skipN : int ref, failuresRev : string list ref) : unit =
    let
      val doc = parseLocalXml testPath
      val root = #root doc
    in
      if not (isTestElem (root, "test")) then
        skipN := !skipN + 1
      else
        let
          val nsCtx = collectNs ([], root)
          val expected = Option.getOpt (attrOf (root, "expected"), "pass")
          val codeAttr = Option.getOpt (attrOf (root, "code"), "")
          val expectedCodes =
            List.map (fn tok => parseQNameStr (nsCtx, tok)) (String.tokens Char.isSpace codeAttr)
          val kids = childElems root

          (* Collect <t:input> *)
          val inputs : (string * XProc.port_doc list) list =
            let
              fun addIn (port, d, acc) =
                case List.find (fn (p, _) => p = port) acc of
                  NONE => acc @ [(port, [d])]
                | SOME _ => List.map (fn (p, ds) => if p = port then (p, ds @ [d]) else (p, ds)) acc
              fun step (c, acc) =
                if isTestElem (c, "input") then
                  let
                    val port = Option.getOpt (attrOf (c, "port"), "source")
                    val docEls = List.filter (fn x => isTestElem (x, "document")) (childElems c)
                  in
                    case docEls of
                      [] => addIn (port, parseDocFromElem (testPath, nsCtx, c), acc)
                    | ds => List.foldl (fn (de, a) => addIn (port, parseDocFromElem (testPath, nsCtx, de), a)) acc ds
                  end
                else acc
            in
              List.foldl step [] kids
            end

          (* Collect <t:option> *)
          val options : (XmlName.qname * Xdm.seq) list =
            List.mapPartial (fn c =>
              if isTestElem (c, "option") then
                case attrOf (c, "name") of
                  NONE => NONE
                | SOME nm =>
                    let
                      val q = parseQNameStr (nsCtx, nm)
                      val v =
                        case attrOf (c, "select") of
                          SOME sel => XPath.evaluate XPath.defaultDynamic (XPath.compile XPath.defaultStatic sel)
                        | NONE =>
                            (case attrOf (c, "value") of
                               SOME raw => Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString raw)))
                             | NONE => Xdm.empty)
                    in SOME (q, v) end
              else NONE) kids

          (* Extract <t:pipeline> *)
          val pipeDocOpt : Xml.document option =
            case List.find (fn c => isTestElem (c, "pipeline")) kids of
              NONE => NONE
            | SOME pel =>
                (case attrOf (pel, "src") of
                   SOME rel => SOME (parseLocalXml (joinRel (testPath, rel)))
                 | NONE =>
                     (case childElems pel of
                        c :: _ => SOME (elemToDoc (c, collectNs (nsCtx, pel), SOME (pathToFileUri testPath)))
                      | [] => NONE))

          val localRes : XPath.resource_resolver = {
            loadDoc = fn u =>
              (case uriToLocalPath u of
                 SOME p => if fileExists p then (SOME (Xdm.fromDocument (parseLocalXml p)) handle _ => NONE) else NONE
               | NONE => NONE),
            loadText = fn (u, _) =>
              (case uriToLocalPath u of
                 SOME p => if fileExists p then (SOME (readFileText p) handle _ => NONE) else NONE
               | NONE => NONE),
            loadCollection = fn _ => NONE
          }

          val impRes = fn u =>
            case uriToLocalPath u of
              SOME p => if fileExists p then (SOME (parseLocalXml p) handle _ => NONE) else NONE
            | NONE => NONE

          val cfg = XProc.withImportResolver impRes (XProc.withResolver localRes XProc.defaultConfig)
        in
          case pipeDocOpt of
            NONE =>
              (failN := !failN + 1; failuresRev := (testPath ^ ": missing <t:pipeline>") :: !failuresRev)
          | SOME pipeDoc =>
              let
                datatype run_res =
                    RunOk of (string * XProc.port_doc list) list
                  | RunErr of XmlName.qname * string

                val outcome =
                  (let
                     val compiled = XProc.compile cfg pipeDoc
                     val outs = XProc.run compiled {inputs = inputs, options = options}
                   in RunOk outs end)
                  handle XProc.XProcError {code, message, ...} => RunErr (code, message)
                       | ex => RunErr ({uri = NONE, localName = "RUNTIME", prefix = NONE}, General.exnMessage ex)

                val (ok, msg) =
                  if expected = "fail" then
                    (case outcome of
                       RunOk _ => (false, "expected failure (" ^ codeAttr ^ "), but pipeline succeeded")
                     | RunErr (gotCode, _) =>
                         if null expectedCodes then (true, "")
                         else if List.exists (fn wc =>
                              XmlName.equalExpanded (wc, gotCode) orelse #localName wc = #localName gotCode
                            ) expectedCodes then (true, "")
                         else (false, "expected error code in [" ^ codeAttr ^ "], got " ^ #localName gotCode))
                  else
                    (case outcome of
                       RunErr (gotCode, m) => (false, "unexpected error " ^ #localName gotCode ^ ": " ^ m)
                     | RunOk outs =>
                         let
                           val schEls = List.filter (fn c => isTestElem (c, "schematron")) kids
                           val expOuts = List.filter (fn c => isTestElem (c, "output")) kids
                           val primaryDocOpt =
                             case List.find (fn (p, _) => p = "result") outs of
                               SOME (_, d :: _) => SOME d
                             | _ =>
                                 (case outs of
                                    (_, d :: _) :: _ => SOME d
                                  | _ => NONE)

                           fun checkAllSch [] = (true, "")
                             | checkAllSch (se :: rest) =
                                 (case primaryDocOpt of
                                    NONE => (false, "no output document for <t:schematron>")
                                  | SOME d =>
                                      let val (ok1, m1) = checkSchematron (se, nsCtx, d)
                                      in if ok1 then checkAllSch rest else (false, m1) end)

                           fun checkAllExp [] = (true, "")
                             | checkAllExp (oe :: rest) =
                                 let
                                   val pName = Option.getOpt (attrOf (oe, "port"), "result")
                                   val expDoc = parseDocFromElem (testPath, nsCtx, oe)
                                   val gotDocs =
                                     case List.find (fn (p, _) => p = pName) outs of
                                       SOME (_, ds) => ds
                                     | NONE => []
                                 in
                                   case gotDocs of
                                     [d] =>
                                       let val (ok1, m1) = comparePortDoc (d, expDoc)
                                       in if ok1 then checkAllExp rest else (false, "port '" ^ pName ^ "': " ^ m1) end
                                   | _ => (false, "port '" ^ pName ^ "' expected 1 doc, got " ^ Int.toString (List.length gotDocs))
                                 end

                           val (okSch, msgSch) = checkAllSch schEls
                         in
                           if not okSch then (false, msgSch)
                           else checkAllExp expOuts
                         end)
              in
                if ok then passN := !passN + 1
                else (failN := !failN + 1; failuresRev := (testPath ^ ": " ^ msg) :: !failuresRev)
              end
        end
    end
    handle ex => (failN := !failN + 1; failuresRev := (testPath ^ ": parse error: " ^ General.exnMessage ex) :: !failuresRev)

  fun collectXmlFiles (dir : string) : string list =
    let
      val accRev = ref ([] : string list)
      fun walk d =
        let
          val ds = OS.FileSys.openDir d
          fun loop () =
            case OS.FileSys.readDir ds of
              NONE => OS.FileSys.closeDir ds
            | SOME entry =>
                if entry = "." orelse entry = ".." then loop ()
                else
                  let val full = normalizePath (d ^ "/" ^ entry)
                  in
                    if isDir full then walk full
                    else if String.isSuffix ".xml" entry then accRev := full :: !accRev
                    else ();
                    loop ()
                  end
        in
          loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
        end
      val () = if isDir dir then walk dir else if fileExists dir then accRev := [dir] else ()
      (* Simple insertion sort for deterministic ordering *)
      fun sort [] = []
        | sort (x :: xs) =
            let
              fun ins (y, []) = [y]
                | ins (y, z :: zs) = if y <= z then y :: z :: zs else z :: ins (y, zs)
            in ins (x, sort xs) end
    in
      sort (!accRev)
    end

  fun run (args : string list) : unit =
    let
      val dirRef = ref (case OS.Process.getEnv "RUNE_XPROC30_DIR" of SOME d => d | NONE => "/tmp/xproc-3.0-test-suite")
      val filterRef = ref (NONE : string option)
      val limitRef = ref (NONE : int option)
      val maxPrintRef = ref 40
      fun parse [] = ()
        | parse ("--dir" :: d :: rest) = (dirRef := d; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--limit" :: l :: rest) = (limitRef := Int.fromString l; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (d :: rest) = (dirRef := d; parse rest)
      val () = parse args

      val dir = !dirRef
      val () =
        if not (isDir dir orelse fileExists dir) then
          (print ("FAIL xproc30conf: missing suite path " ^ dir ^ "\n");
           Posix.Process.exit 0w1)
        else ()

      val files0 = collectXmlFiles dir
      val files1 =
        case !filterRef of
          NONE => files0
        | SOME f => List.filter (fn p => String.isSubstring f p) files0
      val files =
        case !limitRef of
          NONE => files1
        | SOME lim => if List.length files1 > lim then List.take (files1, lim) else files1

      val passN = ref 0
      val failN = ref 0
      val skipN = ref 0
      val failuresRev = ref ([] : string list)

      val () = List.app (fn f => runTestFile (f, passN, failN, skipN, failuresRev)) files

      val failures = List.rev (!failuresRev)
      val shown = if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef) else failures
      val () = List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown
      val total = !passN + !failN + !skipN
      val status = if !failN = 0 then "PASS" else "FAIL"
    in
      print (status ^ " xproc30conf: " ^ Int.toString (!passN) ^ " pass, " ^
             Int.toString (!failN) ^ " fail, " ^
             Int.toString (!skipN) ^ " skipped, " ^
             Int.toString total ^ " total\n");
      if !failN = 0 then () else Posix.Process.exit 0w1
    end
end
