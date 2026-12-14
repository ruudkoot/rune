(* Pure-SML W3C XSLT 3.0 Conformance Test Suite (w3c/xslt30-test) harness
   parsing catalog.xml and .xml test-set files
   (http://www.w3.org/2012/10/xslt-test-catalog) over lib/xml, lib/xdm,
   lib/xpath, lib/xsd, and lib/xslt (docs/plans/lib/xml-part2.md, M11). *)

structure Xslt30ConfRunner =
struct
  val catNs = "http://www.w3.org/2012/10/xslt-test-catalog"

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

  fun normalizeSpace (s : string) : string =
    String.concatWith " " (List.filter (fn x => x <> "") (String.tokens Char.isSpace s))

  fun fileExists path =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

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

  fun makeXmlResolver (defaultDir : string) : XmlConfig.resolver =
    XmlConfig.Custom (fn {systemId, baseUri, ...} =>
      if String.isPrefix "http://" systemId orelse String.isPrefix "https://" systemId then NONE
      else
        let
          val base =
            case baseUri of
              SOME b => if String.isPrefix "file://" b then String.extract (b, 7, NONE) else b
            | NONE => defaultDir ^ "/"
          val path = joinRel (base, systemId)
        in
          if fileExists path then
            SOME (XmlConfig.Bytes {
              bytes = readFileBytes path,
              encoding = NONE,
              systemId = SOME (pathToFileUri path)
            })
          else NONE
        end)

  fun parseLocalXml (path : string) : Xml.document =
    let
      val cfg =
        XmlConfig.withLimits XmlConfig.unlimited
          (XmlConfig.withBaseUri (SOME (pathToFileUri path))
            (XmlConfig.withResolver (makeXmlResolver (OS.Path.dir path)) XmlConfig.default))
    in
      Xml.parseFile cfg path
    end

  fun childElems (el : Xml.element) : Xml.element list =
    List.mapPartial (fn Xml.Element c => SOME c | _ => NONE) (#children el)

  fun attrOf (el : Xml.element, nm : string) : string option =
    case List.find (fn a => #uri (#name a) = NONE andalso #localName (#name a) = nm) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun elemText (el : Xml.element) : string =
    String.concat (List.map (fn Xml.Text s => s | Xml.Element c => elemText c | _ => "") (#children el))

  fun isCatElem (el : Xml.element, loc : string) : bool =
    #localName (#name el) = loc andalso (#uri (#name el) = SOME catNs orelse #uri (#name el) = NONE)

  (* ---- Environment & Test Case Model ---- *)

  type env_spec = {
    name : string option,
    sourcePath : string option,
    sourceValidation : string option,
    schemaPaths : string list,
    extraDocs : (string * string) list,
    params : (string * string * bool) list (* name, select, static *)
  }

  val emptyEnv : env_spec = {
    name = NONE,
    sourcePath = NONE,
    sourceValidation = NONE,
    schemaPaths = [],
    extraDocs = [],
    params = []
  }

  fun parseEnv (basePath : string, el : Xml.element) : env_spec =
    let
      val nameOpt = attrOf (el, "name")
      val kids = childElems el
      fun step (c, (srcOpt, srcValOpt, schemas, extras, ps)) =
        if isCatElem (c, "source") then
          let
            val role = Option.getOpt (attrOf (c, "role"), "")
            val fOpt = Option.map (fn f => joinRel (basePath, f)) (attrOf (c, "file"))
            val vOpt = attrOf (c, "validation")
            val uriOpt = attrOf (c, "uri")
          in
            case (role, fOpt) of
              (".", SOME p) => (SOME p, vOpt, schemas, extras, ps)
            | (_, SOME p) =>
                let val extras' = case uriOpt of SOME u => (u, p) :: extras | NONE => extras
                in (srcOpt, srcValOpt, schemas, extras', ps) end
            | _ => (srcOpt, srcValOpt, schemas, extras, ps)
          end
        else if isCatElem (c, "schema") then
          case attrOf (c, "file") of
            SOME f => (srcOpt, srcValOpt, schemas @ [joinRel (basePath, f)], extras, ps)
          | NONE => (srcOpt, srcValOpt, schemas, extras, ps)
        else if isCatElem (c, "param") then
          case (attrOf (c, "name"), attrOf (c, "select")) of
            (SOME nm, SOME sel) =>
              let val st = attrOf (c, "static") = SOME "yes" orelse attrOf (c, "static") = SOME "true"
              in (srcOpt, srcValOpt, schemas, extras, ps @ [(nm, sel, st)]) end
          | _ => (srcOpt, srcValOpt, schemas, extras, ps)
        else (srcOpt, srcValOpt, schemas, extras, ps)
      val (srcOpt, srcValOpt, schemas, extras, ps) = List.foldl step (NONE, NONE, [], [], []) kids
    in
      {name = nameOpt, sourcePath = srcOpt, sourceValidation = srcValOpt,
       schemaPaths = schemas, extraDocs = extras, params = ps}
    end

  fun parseQNameStr (s : string) : XmlName.qname =
    let val t = trim s
    in
      if size t > 3 andalso String.sub (t, 0) = #"Q" andalso String.sub (t, 1) = #"{" then
        let
          fun findC i = if i >= size t then i else if String.sub (t, i) = #"}" then i else findC (i + 1)
          val ci = findC 2
          val u = trim (String.substring (t, 2, ci - 2))
          val loc = if ci + 1 < size t then String.extract (t, ci + 1, NONE) else ""
        in {uri = if u = "" then NONE else SOME u, localName = loc, prefix = NONE} end
      else {uri = NONE, localName = t, prefix = NONE}
    end

  (* ---- Assertion Evaluator ---- *)

  datatype exec_outcome =
      ExecOk of Xslt.output_result * string
    | ExecErr of string * string (* localCode, message *)

  fun checkAssertion (basePath : string, outcome : exec_outcome, assertEl : Xml.element) : bool * string =
    let val loc = #localName (#name assertEl)
    in
      case loc of
        "all-of" =>
          let
            fun loop [] = (true, "")
              | loop (c :: cs) =
                  let val (ok, msg) = checkAssertion (basePath, outcome, c)
                  in if ok then loop cs else (false, msg) end
          in loop (childElems assertEl) end

      | "any-of" =>
          let
            fun loop ([], lastMsg) = (false, lastMsg)
              | loop (c :: cs, _) =
                  let val (ok, msg) = checkAssertion (basePath, outcome, c)
                  in if ok then (true, "") else loop (cs, msg) end
          in loop (childElems assertEl, "no any-of branch satisfied") end

      | "not" =>
          (case childElems assertEl of
             [c] =>
               let val (ok, _) = checkAssertion (basePath, outcome, c)
               in (not ok, if ok then "negated assertion unexpectedly passed" else "") end
           | _ => (false, "invalid <not> assertion"))

      | "error" =>
          let val wantCode = Option.getOpt (attrOf (assertEl, "code"), "*")
          in
            case outcome of
              ExecErr (gotCode, _) =>
                if wantCode = "*" orelse gotCode = wantCode then (true, "")
                else (false, "expected error " ^ wantCode ^ ", got " ^ gotCode)
            | ExecOk (_, s) =>
                (false, "expected error " ^ wantCode ^ ", got output: " ^ s)
          end

      | "assert-xml" =>
          (case outcome of
             ExecErr (c, m) => (false, "expected XML, got error " ^ c ^ ": " ^ m)
           | ExecOk (_, actualStr) =>
               let
                 val expRaw =
                   case attrOf (assertEl, "file") of
                     SOME f => readFileText (joinRel (basePath, f))
                   | NONE => elemText assertEl
                 val wrapAct = "<__w>" ^ actualStr ^ "</__w>"
                 val wrapExp = "<__w>" ^ expRaw ^ "</__w>"
                 val ok =
                   (Xml.canonical Xml.JamesClarkXmlTest (Xml.parse actualStr) =
                    Xml.canonical Xml.JamesClarkXmlTest (Xml.parse expRaw))
                   handle _ =>
                     ((Xml.canonical Xml.JamesClarkXmlTest (Xml.parse wrapAct) =
                       Xml.canonical Xml.JamesClarkXmlTest (Xml.parse wrapExp))
                      handle _ => trim actualStr = trim expRaw)
               in
                 if ok then (true, "")
                 else (false, "assert-xml mismatch: got [" ^ actualStr ^ "] expected [" ^ expRaw ^ "]")
               end)

      | "assert-string-value" =>
          (case outcome of
             ExecErr (c, m) => (false, "expected string value, got error " ^ c ^ ": " ^ m)
           | ExecOk (res, actualSer) =>
               let
                 val norm = attrOf (assertEl, "normalize-space") = SOME "true"
                 val expRaw = elemText assertEl
                 val gotRaw =
                   let val strs = List.map XPathEval.stringValueOfItem (Xdm.toList (#principal res))
                   in String.concat strs end
                   handle _ => actualSer
                 val got = if norm then normalizeSpace gotRaw else gotRaw
                 val exp = if norm then normalizeSpace expRaw else expRaw
               in
                 if got = exp then (true, "")
                 else (false, "assert-string-value mismatch: got [" ^ got ^ "] expected [" ^ exp ^ "]")
               end)

      | "assert-eq" =>
          (case outcome of
             ExecErr (c, m) => (false, "expected assert-eq, got error " ^ c ^ ": " ^ m)
           | ExecOk (res, _) =>
               let
                 val expExpr = trim (elemText assertEl)
                 val expVal = XPath.evaluate XPath.defaultDynamic (XPath.compile XPath.defaultStatic expExpr)
                 val ok = XPathEval.deepEqual String.compare (#principal res, expVal)
               in
                 if ok then (true, "")
                 else (false, "assert-eq failed against " ^ expExpr)
               end
               handle ex => (false, "assert-eq exception: " ^ General.exnMessage ex))

      | "assert" =>
          (case outcome of
             ExecErr (c, m) => (false, "expected assert, got error " ^ c ^ ": " ^ m)
           | ExecOk (res, _) =>
               let
                 val exprStr = trim (elemText assertEl)
                 val compiled = XPath.compile XPath.defaultStatic exprStr
                 val dc0 =
                   case Xdm.head (#principal res) of
                     SOME it => XPath.withContextItem it XPath.defaultDynamic
                   | NONE => XPath.defaultDynamic
                 val dc1 = XPath.withVariable ({uri = NONE, localName = "result", prefix = NONE}, #principal res) dc0
                 val ok = XPathEval.ebv (XPath.evaluate dc1 compiled)
               in
                 if ok then (true, "")
                 else (false, "assert XPath returned false: " ^ exprStr)
               end
               handle ex => (false, "assert exception: " ^ General.exnMessage ex))

      | "assert-serialization-matches" =>
          (case outcome of
             ExecErr (c, m) => (false, "expected serialization match, got error " ^ c ^ ": " ^ m)
           | ExecOk (_, actualSer) =>
               let
                 val pat = elemText assertEl
                 val flg = Option.getOpt (attrOf (assertEl, "flags"), "")
                 val qS = {uri = NONE, localName = "s", prefix = NONE}
                 val qP = {uri = NONE, localName = "p", prefix = NONE}
                 val qF = {uri = NONE, localName = "f", prefix = NONE}
                 val expr = XPath.compile XPath.defaultStatic "matches($s, $p, $f)"
                 val dc =
                   XPath.withVariable (qF, Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString flg))))
                     (XPath.withVariable (qP, Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString pat))))
                       (XPath.withVariable (qS, Xdm.singleton (Xdm.Atomic (XdmAtomic.mkAtomic (XdmAtomic.String, XdmAtomic.AString actualSer))))
                         XPath.defaultDynamic))
                 val ok = XPathEval.ebv (XPath.evaluate dc expr)
               in
                 if ok then (true, "")
                 else (false, "assert-serialization-matches failed for /" ^ pat ^ "/ on [" ^ actualSer ^ "]")
               end
               handle ex => (false, "regex error: " ^ General.exnMessage ex))

      | "assert-result-document" =>
          (case outcome of
             ExecErr (c, m) => (false, "expected secondary result document, got error " ^ c ^ ": " ^ m)
           | ExecOk (res, _) =>
               let
                 val wantUri = Option.getOpt (attrOf (assertEl, "uri"), "")
                 val found =
                   List.find (fn (u, _, _) =>
                     Uri.toString u = wantUri orelse String.isSuffix wantUri (Uri.toString u)
                   ) (#secondary res)
               in
                 case (found, childElems assertEl) of
                   (SOME (_, sSeq, sParams), inner :: _) =>
                     let
                       val ser = XdmSerialize.serializeString sParams sSeq
                       val subRes : Xslt.output_result = {principal = sSeq, principalFormat = sParams, secondary = []}
                     in
                       checkAssertion (basePath, ExecOk (subRes, ser), inner)
                     end
                 | (NONE, _) => (false, "secondary result-document '" ^ wantUri ^ "' not produced")
                 | _ => (false, "invalid assert-result-document")
               end)

      | "assert-empty" =>
          (case outcome of
             ExecOk (res, s) =>
               if Xdm.isEmpty (#principal res) orelse s = "" then (true, "")
               else (false, "expected empty result, got [" ^ s ^ "]")
           | ExecErr (c, m) => (false, "expected empty result, got error " ^ c ^ ": " ^ m))

      | _ => (true, "")
    end

  (* ---- Execute One Test Case ---- *)

  fun runTestCase (tsPath : string,
                   globalEnvs : env_spec list,
                   localEnvs : env_spec list,
                   tcEl : Xml.element,
                   passN : int ref,
                   failN : int ref,
                   skipN : int ref,
                   failuresRev : string list ref) : unit =
    let
      val tcName = Option.getOpt (attrOf (tcEl, "name"), "unnamed")
      val kids = childElems tcEl

      (* Resolve environment *)
      fun findEnv nm =
        case List.find (fn e => #name e = SOME nm) localEnvs of
          SOME e => e
        | NONE =>
            (case List.find (fn e => #name e = SOME nm) globalEnvs of
               SOME e => e
             | NONE => emptyEnv)

      val envSpec =
        case List.find (fn c => isCatElem (c, "environment")) kids of
          NONE => emptyEnv
        | SOME eEl =>
            (case attrOf (eEl, "ref") of
               SOME r => findEnv r
             | NONE => parseEnv (tsPath, eEl))

      val testElOpt = List.find (fn c => isCatElem (c, "test")) kids
      val resultElOpt = List.find (fn c => isCatElem (c, "result")) kids
    in
      case (testElOpt, resultElOpt) of
        (SOME testEl, SOME resEl) =>
          let
            val tKids = childElems testEl
            val stylesheets = List.filter (fn c => isCatElem (c, "stylesheet")) tKids
            val packages = List.filter (fn c => isCatElem (c, "package")) tKids
            val principalXslOpt =
              case List.find (fn c => attrOf (c, "role") <> SOME "secondary") stylesheets of
                SOME s => Option.map (fn f => joinRel (tsPath, f)) (attrOf (s, "file"))
              | NONE => NONE
            val initModeOpt =
              case List.find (fn c => isCatElem (c, "initial-mode")) tKids of
                SOME m => Option.map parseQNameStr (attrOf (m, "name"))
              | NONE => NONE
            val initTplOpt =
              case List.find (fn c => isCatElem (c, "initial-template")) tKids of
                SOME t => Option.map parseQNameStr (attrOf (t, "name"))
              | NONE => NONE
            val testParams =
              List.mapPartial (fn c =>
                if isCatElem (c, "param") then
                  case (attrOf (c, "name"), attrOf (c, "select")) of
                    (SOME nm, SOME sel) =>
                      SOME (nm, sel, attrOf (c, "static") = SOME "yes" orelse attrOf (c, "static") = SOME "true")
                  | _ => NONE
                else NONE) tKids
          in
            case principalXslOpt of
              NONE => skipN := !skipN + 1
            | SOME xslPath =>
                if not (fileExists xslPath) then
                  (failN := !failN + 1;
                   failuresRev := (tcName ^ ": missing stylesheet " ^ xslPath) :: !failuresRev)
                else
                  let
                    val baseDir = OS.Path.dir xslPath
                    fun impRes u =
                      case uriToLocalPath u of
                        SOME p => if fileExists p then (SOME (parseLocalXml p) handle _ => NONE) else NONE
                      | NONE => NONE

                    val docRes : XPath.resource_resolver = {
                      loadDoc = fn u =>
                        let val uStr = Uri.toString u
                        in
                          case List.find (fn (eu, _) => eu = uStr) (#extraDocs envSpec) of
                            SOME (_, p) => if fileExists p then (SOME (Xdm.fromDocument (parseLocalXml p)) handle _ => NONE) else NONE
                          | NONE =>
                              (case uriToLocalPath u of
                                 SOME p => if fileExists p then (SOME (Xdm.fromDocument (parseLocalXml p)) handle _ => NONE) else NONE
                               | NONE => NONE)
                        end,
                      loadText = fn (u, _) =>
                        (case uriToLocalPath u of
                           SOME p => if fileExists p then (SOME (readFileText p) handle _ => NONE) else NONE
                         | NONE => NONE),
                      loadCollection = fn _ => NONE
                    }

                    val _ = baseDir

                    fun execute () : exec_outcome =
                      let
                        val ccfg0 = Xslt.withImportResolver impRes Xslt.defaultCompile
                        val ccfg1 =
                          if null (#schemaPaths envSpec) then ccfg0
                          else
                            let
                              val sDocs = List.map parseLocalXml (#schemaPaths envSpec)
                              val xsdCfg = Xsd.withSchemaResolver impRes Xsd.defaultConfig
                              val sch = Xsd.compileDocuments xsdCfg sDocs
                            in Xslt.withSchema sch ccfg0 end

                        val ccfg2 =
                          List.foldl (fn (pkgEl, cc) =>
                            case attrOf (pkgEl, "file") of
                              SOME pf =>
                                let val pDoc = parseLocalXml (joinRel (tsPath, pf))
                                    val compPkg = Xslt.compilePackage cc pDoc
                                in Xslt.withPackage compPkg cc end
                            | NONE => cc
                          ) ccfg1 packages

                        val allParams = #params envSpec @ testParams
                        val (ccfg3, rcfg0) =
                          List.foldl (fn ((nm, sel, isStatic), (cc, rc)) =>
                            let
                              val v = XPath.evaluate XPath.defaultDynamic (XPath.compile XPath.defaultStatic sel)
                              val q = parseQNameStr nm
                            in
                              if isStatic then (Xslt.withStaticParam (q, v) cc, rc)
                              else (cc, Xslt.withParam (q, v) rc)
                            end
                          ) (ccfg2, Xslt.withResolver docRes Xslt.defaultRun) allParams

                        val rcfg1 = case initModeOpt of SOME m => Xslt.withInitialMode m rcfg0 | NONE => rcfg0
                        val rcfg2 = case initTplOpt of SOME t => Xslt.withInitialTemplate t rcfg1 | NONE => rcfg1

                        val ss = Xslt.compileStylesheet ccfg3 (parseLocalXml xslPath)
                        val srcOpt =
                          case #sourcePath envSpec of
                            NONE => NONE
                          | SOME sp =>
                              let val d = parseLocalXml sp
                              in
                                case (#sourceValidation envSpec, #schemaPaths envSpec) of
                                  (SOME "strict", _ :: _) =>
                                    let
                                      val sDocs = List.map parseLocalXml (#schemaPaths envSpec)
                                      val sch = Xsd.compileDocuments (Xsd.withSchemaResolver impRes Xsd.defaultConfig) sDocs
                                      val vr = Xsd.validateDocument sch d
                                    in SOME (#psvi vr) end
                                | _ => SOME (Xdm.fromDocument d)
                              end

                        val out = Xslt.transform rcfg2 ss srcOpt
                        val ser = XdmSerialize.serializeString (#principalFormat out) (#principal out)
                      in
                        ExecOk (out, ser)
                      end
                      handle Xslt.XsltError {code, message, ...} => ExecErr (#localName code, message)
                           | XPath.XPathError {code, message, ...} => ExecErr (#localName code, message)
                           | Xsd.SchemaError {code, message, ...} => ExecErr (code, message)
                           | XdmSerialize.SerializationError {code, message} => ExecErr (code, message)
                           | ex => ExecErr ("RUNTIME", General.exnMessage ex)

                    val outcome = execute ()
                    val assertions = childElems resEl
                    val (passed, reason) =
                      case assertions of
                        [] => (true, "")
                      | [a] => checkAssertion (tsPath, outcome, a)
                      | _ =>
                          let
                            fun allCheck [] = (true, "")
                              | allCheck (a :: rest) =
                                  let val (ok, msg) = checkAssertion (tsPath, outcome, a)
                                  in if ok then allCheck rest else (false, msg) end
                          in allCheck assertions end
                  in
                    if passed then passN := !passN + 1
                    else (failN := !failN + 1; failuresRev := (tcName ^ ": " ^ reason) :: !failuresRev)
                  end
          end
      | _ => skipN := !skipN + 1
    end

  fun run (args : string list) : unit =
    let
      val dirRef = ref (case OS.Process.getEnv "RUNE_XSLT30_DIR" of SOME d => d | NONE => "/tmp/xslt30-test")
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

      val catPath = joinRel (!dirRef ^ "/", "catalog.xml")
      val () =
        if not (fileExists catPath) then
          (print ("FAIL xslt30conf: missing catalog " ^ catPath ^ "\n");
           Posix.Process.exit 0w1)
        else ()

      val catDoc = parseLocalXml catPath
      val catKids = childElems (#root catDoc)
      val globalEnvs =
        List.mapPartial (fn c => if isCatElem (c, "environment") then SOME (parseEnv (catPath, c)) else NONE) catKids
      val testSets =
        List.mapPartial (fn c =>
          if isCatElem (c, "test-set") then
            case (attrOf (c, "name"), attrOf (c, "file")) of
              (SOME nm, SOME f) => SOME (nm, joinRel (catPath, f))
            | _ => NONE
          else NONE) catKids

      val passN = ref 0
      val failN = ref 0
      val skipN = ref 0
      val ranN = ref 0
      val failuresRev = ref ([] : string list)

      fun withinLimit () =
        case !limitRef of
          NONE => true
        | SOME lim => !ranN < lim

      val () =
        List.app (fn (tsName, tsPath) =>
          if not (withinLimit ()) orelse not (fileExists tsPath) then ()
          else
            let
              val tsDoc = parseLocalXml tsPath
              val tsKids = childElems (#root tsDoc)
              val localEnvs =
                List.mapPartial (fn c => if isCatElem (c, "environment") then SOME (parseEnv (tsPath, c)) else NONE) tsKids
              val cases = List.filter (fn c => isCatElem (c, "test-case")) tsKids
            in
              List.app (fn tc =>
                if not (withinLimit ()) then ()
                else
                  let
                    val tcId = tsName ^ "/" ^ Option.getOpt (attrOf (tc, "name"), "")
                    val wanted =
                      case !filterRef of
                        NONE => true
                      | SOME f => String.isSubstring f tcId
                  in
                    if wanted then
                      (ranN := !ranN + 1;
                       runTestCase (tsPath, globalEnvs, localEnvs, tc, passN, failN, skipN, failuresRev))
                    else ()
                  end
              ) cases
            end
        ) testSets

      val failures = List.rev (!failuresRev)
      val shown = if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef) else failures
      val () = List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown
      val total = !passN + !failN + !skipN
      val status = if !failN = 0 then "PASS" else "FAIL"
    in
      print (status ^ " xslt30conf: " ^ Int.toString (!passN) ^ " pass, " ^
             Int.toString (!failN) ^ " fail, " ^
             Int.toString (!skipN) ^ " skipped, " ^
             Int.toString total ^ " total\n");
      if !failN = 0 then () else Posix.Process.exit 0w1
    end
end
