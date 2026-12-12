(* Pure-SML W3C QT3 Test Suite (w3c/qt3tests) catalog runner parsing
   catalog.xml and test-set XML files over lib/xml, lib/xdm, lib/xpath,
   lib/xsd, and lib/xquery (docs/plans/lib/xml-part2.md, M8 / D15). *)
structure Qt3ConfRunner =
struct
  fun trim s =
    let
      val n = size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in if a >= b then "" else String.substring (s, a, b - a) end

  fun readBytesFile path =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 16384)
        in if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc) else loop (v :: acc) end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in res end

  fun readTextFile path = Byte.bytesToString (readBytesFile path)

  fun fileExists path =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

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
    in if isAbs then "/" ^ joined else joined end

  fun joinRel (baseFileOrDir : string, rel : string) : string =
    let
      val cleanRel =
        if String.isPrefix "file://" rel then String.extract (rel, 7, NONE)
        else rel
    in
      if size cleanRel > 0 andalso String.sub (cleanRel, 0) = #"/" then normalizePath cleanRel
      else
        let
          val dir =
            if size baseFileOrDir > 0 andalso String.sub (baseFileOrDir, size baseFileOrDir - 1) = #"/" then
              baseFileOrDir
            else OS.Path.dir baseFileOrDir
        in normalizePath (dir ^ "/" ^ cleanRel) end
    end

  fun elemChildren (el : Xml.element) : Xml.element list =
    List.mapPartial (fn Xml.Element ch => SOME ch | _ => NONE) (#children el)

  fun textContent (el : Xml.element) : string =
    let
      fun walk n =
        case n of
          Xml.Text s => s
        | Xml.Element e => String.concat (List.map walk (#children e))
        | _ => ""
    in String.concat (List.map walk (#children el)) end

  fun attrOf (el : Xml.element, name : string) : string option =
    case List.find (fn a => #localName (#name a) = name) (#attributes el) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun findChild (el : Xml.element, loc : string) : Xml.element option =
    List.find (fn ch => #localName (#name ch) = loc) (elemChildren el)

  fun findChildren (el : Xml.element, loc : string) : Xml.element list =
    List.filter (fn ch => #localName (#name ch) = loc) (elemChildren el)

  fun parseXmlFile (path : string) : Xml.document =
    let
      val cfg = XmlConfig.withLimits XmlConfig.unlimited (XmlConfig.withBaseUri (SOME path) XmlConfig.default)
    in Xml.parseFile cfg path end

  type env_spec = {
    name : string,
    baseDir : string,
    sources : {role : string option, file : string, uri : string option} list,
    namespaces : (string * string) list,
    params : {name : string, select : string} list,
    schemas : string list,
    modules : (string * string) list,
    staticBaseUri : string option,
    defaultCollation : string option
  }

  val emptyEnv : env_spec = {
    name = "empty", baseDir = ".", sources = [], namespaces = [], params = [],
    schemas = [], modules = [], staticBaseUri = NONE, defaultCollation = NONE
  }

  fun parseEnv (baseDir : string, el : Xml.element) : env_spec =
    let
      val nm = Option.getOpt (attrOf (el, "name"), "")
      val sources =
        List.mapPartial (fn ch =>
          case attrOf (ch, "file") of
            SOME f => SOME {role = attrOf (ch, "role"), file = joinRel (baseDir ^ "/", f), uri = attrOf (ch, "uri")}
          | NONE => NONE) (findChildren (el, "source"))
      val namespaces =
        List.mapPartial (fn ch =>
          case (attrOf (ch, "prefix"), attrOf (ch, "uri")) of
            (SOME p, SOME u) => SOME (p, u)
          | _ => NONE) (findChildren (el, "namespace"))
      val params =
        List.mapPartial (fn ch =>
          case (attrOf (ch, "name"), attrOf (ch, "select")) of
            (SOME n, SOME sel) => SOME {name = n, select = sel}
          | _ => NONE) (findChildren (el, "param"))
      val schemas =
        List.mapPartial (fn ch =>
          Option.map (fn f => joinRel (baseDir ^ "/", f)) (attrOf (ch, "file"))) (findChildren (el, "schema"))
      val modules =
        List.mapPartial (fn ch =>
          case (attrOf (ch, "uri"), attrOf (ch, "file")) of
            (SOME u, SOME f) => SOME (u, joinRel (baseDir ^ "/", f))
          | _ => NONE) (findChildren (el, "module"))
      val baseU =
        case findChild (el, "static-base-uri") of
          SOME sb => attrOf (sb, "uri")
        | NONE => NONE
      val defCol =
        case List.find (fn ch => attrOf (ch, "default") = SOME "true") (findChildren (el, "collation")) of
          SOME c => attrOf (c, "uri")
        | NONE => NONE
    in
      {name = nm, baseDir = baseDir, sources = sources, namespaces = namespaces,
       params = params, schemas = schemas, modules = modules,
       staticBaseUri = baseU, defaultCollation = defCol}
    end

  fun supportsDeps (deps : Xml.element list) : bool =
    let
      fun depOk el =
        case (attrOf (el, "type"), attrOf (el, "value")) of
          (SOME "spec", SOME v) =>
            let
              val toks = String.tokens Char.isSpace v
              val sat = attrOf (el, "satisfied") <> SOME "false"
              val has31 = List.exists (fn t => t = "XQ31" orelse t = "XQ31+" orelse t = "XQ30+" orelse t = "XQ10+" orelse t = "XP31" orelse t = "XP31+" orelse t = "XP30+" orelse t = "XP20+") toks
            in if sat then has31 else not has31 end
        | (SOME "feature", SOME "higherOrderFunctions") => true
        | (SOME "feature", SOME "schemaImport") => true
        | (SOME "feature", SOME "schemaValidation") => true
        | (SOME "feature", SOME "moduleImport") => true
        | (SOME "feature", SOME "serialization") => true
        | (SOME "feature", SOME "staticTyping") => attrOf (el, "satisfied") = SOME "false"
        | (SOME "feature", SOME "xpath-1.0-compatibility") => attrOf (el, "satisfied") = SOME "false"
        | (SOME "xml-version", SOME "1.1") => attrOf (el, "satisfied") = SOME "false"
        | _ => true
    in
      List.all depOk deps
    end

  datatype run_outcome =
      OutVal of Xdm.seq * XdmSerialize.params
    | OutErr of string

  fun normalizeXmlForCompare (s : string) : string =
    Xml.canonical Xml.JamesClarkXmlTest (Xml.parse ("<wrap>" ^ trim s ^ "</wrap>"))
    handle _ => trim s

  fun checkAssertion (baseDir : string, outcome : run_outcome, assertEl : Xml.element) : bool =
    let
      val loc = #localName (#name assertEl)
    in
      case loc of
        "all-of" => List.all (fn ch => checkAssertion (baseDir, outcome, ch)) (elemChildren assertEl)
      | "any-of" => List.exists (fn ch => checkAssertion (baseDir, outcome, ch)) (elemChildren assertEl)
      | "not" =>
          (case elemChildren assertEl of
             [ch] => not (checkAssertion (baseDir, outcome, ch))
           | _ => false)
      | "error" =>
          (case outcome of
             OutErr got =>
               let val want = Option.getOpt (attrOf (assertEl, "code"), "*")
               in want = "*" orelse want = got end
           | OutVal _ => false)
      | "assert-serialization-error" =>
          (case outcome of
             OutErr _ => true
           | OutVal (s, p) =>
               ((ignore (XdmSerialize.serializeString p s); false)
                handle XdmSerialize.SerializationError _ => true | _ => false))
      | _ =>
          (case outcome of
             OutErr _ => false
           | OutVal (seq, _) =>
               (case loc of
                  "assert-true" =>
                    (case Xdm.toList seq of
                       [Xdm.Atomic a] => (case #value a of XdmAtomic.ABool true => true | _ => false)
                     | _ => false)
                | "assert-false" =>
                    (case Xdm.toList seq of
                       [Xdm.Atomic a] => (case #value a of XdmAtomic.ABool false => true | _ => false)
                     | _ => false)
                | "assert-empty" => Xdm.isEmpty seq
                | "assert-count" =>
                    (case Int.fromString (trim (textContent assertEl)) of
                       SOME n => Xdm.count seq = n
                     | NONE => false)
                | "assert-string-value" =>
                    let
                      val normSpace = attrOf (assertEl, "normalize-space") = SOME "true"
                      val actual = XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) seq
                      val expected = textContent assertEl
                      fun normWS s = String.concatWith " " (String.tokens Char.isSpace s)
                    in
                      if normSpace then normWS actual = normWS expected
                      else actual = expected
                    end
                | "assert-eq" =>
                    let
                      val expectedExpr = textContent assertEl
                      val qExp = XQuery.compile XQuery.defaultConfig expectedExpr
                      val expSeq = #value (XQuery.evaluate XPath.defaultDynamic qExp)
                    in
                      XPathEval.deepEqual String.compare (seq, expSeq)
                      handle _ => false
                    end
                | "assert-deep-eq" =>
                    let
                      val expectedExpr = textContent assertEl
                      val qExp = XQuery.compile XQuery.defaultConfig expectedExpr
                      val expSeq = #value (XQuery.evaluate XPath.defaultDynamic qExp)
                    in
                      XPathEval.deepEqual String.compare (seq, expSeq)
                      handle _ => false
                    end
                | "assert-type" =>
                    ((let
                        val stStr = trim (textContent assertEl)
                        val st = XPathEval.parseSequenceType (fn _ => NONE, stStr)
                      in XPathEval.matchSequenceType (st, seq) end)
                     handle _ => false)
                | "assert-xml" =>
                    let
                      val expectedRaw =
                        case attrOf (assertEl, "file") of
                          SOME f => readTextFile (joinRel (baseDir ^ "/", f))
                        | NONE => textContent assertEl
                      val actualRaw =
                        XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) seq
                    in
                      normalizeXmlForCompare actualRaw = normalizeXmlForCompare expectedRaw
                    end
                | "assert" =>
                    ((let
                        val exprStr = textContent assertEl
                        val qAssert = XQuery.compile XQuery.defaultConfig exprStr
                        val dcA = XPath.withVariable ({uri = NONE, localName = "result", prefix = NONE}, seq) XPath.defaultDynamic
                      in
                        XPathEval.ebv (#value (XQuery.evaluate dcA qAssert))
                      end)
                     handle _ => false)
                | _ => false))
    end

  fun runTestCase (useXqx : bool, testSetDir : string, envs : env_spec list, tcEl : Xml.element) : string * string option =
    let
      val name = Option.getOpt (attrOf (tcEl, "name"), "?")
      val deps = findChildren (tcEl, "dependency")
    in
      if not (supportsDeps deps) then ("SKIP", NONE)
      else
        let
          val env =
            case findChild (tcEl, "environment") of
              NONE => emptyEnv
            | SOME eEl =>
                (case attrOf (eEl, "ref") of
                   SOME r => (case List.find (fn e => #name e = r) envs of SOME found => found | NONE => emptyEnv)
                 | NONE => parseEnv (testSetDir, eEl))

          val testEl =
            case findChild (tcEl, "test") of
              SOME t => t
            | NONE => raise Fail ("Missing <test> in " ^ name)
          val querySrc =
            case attrOf (testEl, "file") of
              SOME f => readTextFile (joinRel (testSetDir ^ "/", f))
            | NONE => textContent testEl

          val tcModules =
            List.mapPartial (fn ch =>
              case (attrOf (ch, "uri"), attrOf (ch, "file")) of
                (SOME u, SOME f) => SOME (u, joinRel (testSetDir ^ "/", f))
              | _ => NONE) (findChildren (tcEl, "module"))
          val allMods = tcModules @ #modules env

          val cfg0 =
            List.foldl (fn ((p, u), c) => XQuery.withNamespace (p, u) c) XQuery.defaultConfig (#namespaces env)
          val cfg1 =
            case #staticBaseUri env of
              SOME u => (XQuery.withBaseUri (Uri.parse (Uri.Rfc3987, u)) cfg0 handle _ => cfg0)
            | NONE => cfg0
          val cfg2 =
            case #defaultCollation env of
              SOME u => XQuery.withDefaultCollation u cfg1
            | NONE => cfg1
          val cfg3 =
            if null allMods then cfg2
            else
              XQuery.withModuleResolver (fn (targetNs, _) =>
                case List.find (fn (u, _) => u = targetNs) allMods of
                  SOME (_, path) => if fileExists path then SOME (readTextFile path) else NONE
                | NONE => NONE) cfg2
          val cfg4 =
            if null (#schemas env) then cfg3
            else
              let
                val docs = List.map parseXmlFile (#schemas env)
                val sch = Xsd.compileDocuments Xsd.defaultConfig docs
              in XQuery.withSchema sch cfg3 end

          val docResolver : XPath.resource_resolver = {
            loadDoc = fn u =>
              let val us = Uri.toString u
              in
                case List.find (fn s => #uri s = SOME us orelse #file s = us) (#sources env) of
                  SOME s => if fileExists (#file s) then SOME (Xdm.fromDocument (parseXmlFile (#file s))) else NONE
                | NONE =>
                    let val p = joinRel (testSetDir ^ "/", us)
                    in if fileExists p then SOME (Xdm.fromDocument (parseXmlFile p)) else NONE end
              end,
            loadText = fn (u, _) =>
              let val p = joinRel (testSetDir ^ "/", Uri.toString u)
              in if fileExists p then SOME (readTextFile p) else NONE end,
            loadCollection = fn _ => NONE
          }
          val dc0 = XPath.withResolver docResolver XPath.defaultDynamic
          val dc1 =
            List.foldl (fn (s, dc) =>
              if not (fileExists (#file s)) then dc
              else
                let val nd = Xdm.fromDocument (parseXmlFile (#file s))
                in
                  case #role s of
                    SOME "." => XPath.withContextItem (Xdm.Node nd) dc
                  | SOME r =>
                      let val vn = if size r > 0 andalso String.sub (r, 0) = #"$" then String.extract (r, 1, NONE) else r
                      in XPath.withVariable ({uri = NONE, localName = vn, prefix = NONE}, Xdm.singleton (Xdm.Node nd)) dc end
                  | NONE => dc
                end) dc0 (#sources env)
          val dc2 =
            List.foldl (fn ({name = pn, select}, dc) =>
              let
                val pq = XQuery.compile cfg4 select
                val pv = #value (XQuery.evaluate dc pq)
              in XPath.withVariable ({uri = NONE, localName = pn, prefix = NONE}, pv) dc end) dc1 (#params env)

          val outcome =
            (let
               val cq0 = XQuery.compile cfg4 querySrc
               val cq = if useXqx then XQuery.compileXQueryX cfg4 (XQuery.toXQueryX cq0) else cq0
               val res = XQuery.evaluate dc2 cq
             in OutVal (#value res, XQuery.serializationParams cq) end)
            handle XQuery.XQueryError {code, ...} => OutErr (#localName code)
                 | XPath.XPathError {code, ...} => OutErr (#localName code)
                 | XdmAtomic.CastError {code, ...} => OutErr code
                 | XdmSerialize.SerializationError {code, ...} => OutErr code

          val ok =
            case findChild (tcEl, "result") of
              NONE => false
            | SOME resEl =>
                (case elemChildren resEl of
                   [a] => checkAssertion (testSetDir, outcome, a)
                 | _ => false)
        in
          if ok then ("PASS", NONE)
          else
            let
              val detail =
                case outcome of
                  OutErr c => "raised " ^ c
                | OutVal (s, _) =>
                    "got [" ^ (XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) s handle _ => "<unserializable>") ^ "]"
            in ("FAIL", SOME (name ^ ": assertion failed (" ^ detail ^ ")")) end
        end
        handle ex => ("FAIL", SOME (name ^ ": unexpected exception " ^ exnMessage ex))
    end

  fun run (args : string list) : unit =
    let
      val dirRef = ref (case OS.Process.getEnv "RUNE_QT3_DIR" of SOME d => d | NONE => "/tmp/qt3tests")
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      val xqxRef = ref false
      fun parse [] = ()
        | parse ("--dir" :: d :: rest) = (dirRef := d; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--xqueryx" :: rest) = (xqxRef := true; parse rest)
        | parse (d :: rest) = (dirRef := d; parse rest)
      val () = parse args
      val dir = !dirRef
      val catPath = joinRel (dir ^ "/", "catalog.xml")
      val catDoc = parseXmlFile catPath
      val root = #root catDoc
      val globalEnvs = List.map (fn e => parseEnv (dir, e)) (findChildren (root, "environment"))
      val testSetEls = findChildren (root, "test-set")

      val passN = ref 0
      val failN = ref 0
      val skipN = ref 0
      val failuresRev = ref ([] : string list)

      val () =
        List.app (fn tsRef =>
          case attrOf (tsRef, "file") of
            NONE => ()
          | SOME relFile =>
              let
                val tsPath = joinRel (dir ^ "/", relFile)
                val tsDir = OS.Path.dir tsPath
                val tsDoc = parseXmlFile tsPath
                val tsRoot = #root tsDoc
                val tsDeps = findChildren (tsRoot, "dependency")
              in
                if not (supportsDeps tsDeps) then ()
                else
                  let
                    val localEnvs = List.map (fn e => parseEnv (tsDir, e)) (findChildren (tsRoot, "environment")) @ globalEnvs
                    val cases = findChildren (tsRoot, "test-case")
                  in
                    List.app (fn tcEl =>
                      let
                        val nm = Option.getOpt (attrOf (tcEl, "name"), "?")
                        val keep =
                          case !filterRef of
                            NONE => true
                          | SOME f => String.isSubstring f nm orelse String.isSubstring f relFile
                      in
                        if not keep then ()
                        else
                          case runTestCase (!xqxRef, tsDir, localEnvs, tcEl) of
                            ("PASS", _) => passN := !passN + 1
                          | ("SKIP", _) => skipN := !skipN + 1
                          | ("FAIL", SOME msg) => (failN := !failN + 1; failuresRev := msg :: !failuresRev)
                          | _ => ()
                      end) cases
                  end
              end) testSetEls

      val failures = List.rev (!failuresRev)
      val shown = if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef) else failures
      val () = List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown
      val total = !passN + !failN + !skipN
      val status = if !failN = 0 then "PASS" else "FAIL"
    in
      print (status ^ " qt3: " ^ Int.toString (!passN) ^ " pass, " ^
             Int.toString (!failN) ^ " fail, " ^
             Int.toString (!skipN) ^ " skipped, " ^
             Int.toString total ^ " total\n");
      if !failN = 0 then () else Posix.Process.exit 0w1
    end
end
