(* Pure-SML W3C XML Conformance Test Suite (xmlts20130923 / xmlconf) harness
   using lib/xml itself to parse xmlconf.xml and run every applicable XML 1.0
   5e, XML 1.1 2e, Namespaces 1.0 3e and Namespaces 1.1 2e case in both
   NonValidating and Validating modes (docs/plans/lib/xml.md, M9). *)
structure XmlConfRunner =
struct
  val trim = Sh.trim
  val readBytesFile = FileIo.readBytes
  val readTextFile = FileIo.readText
  val fileExists = Sh.exists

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

  fun makeLocalResolver (defaultDir : string) : XmlConfig.resolver =
    XmlConfig.Custom (fn {systemId, baseUri, ...} =>
      if String.isPrefix "http://" systemId orelse String.isPrefix "https://" systemId then NONE
      else
        let
          val base = case baseUri of SOME b => b | NONE => defaultDir ^ "/"
          val path = joinRel (base, systemId)
        in
          if fileExists path then
            SOME (XmlConfig.Bytes {
              bytes = readBytesFile path,
              encoding = NONE,
              systemId = SOME path
            })
          else NONE
        end)

  fun attrOf (elem : Xml.element, name : string) : string option =
    case List.find (fn a => #localName (#name a) = name andalso #uri (#name a) = NONE) (#attributes elem) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun xmlBaseOf (elem : Xml.element) : string option =
    case List.find (fn a => #localName (#name a) = "base" andalso #uri (#name a) = SOME XmlName.xmlNamespace) (#attributes elem) of
      SOME a => SOME (#value a)
    | NONE => NONE

  type test_case = {
    id : string,
    profile : string,
    testType : string,
    uri : string,
    output : string option,
    version : string option,
    edition : string option,
    namespace : string option,
    entities : string option,
    recommendation : string option,
    baseDir : string
  }

  fun collectCases (xmlconfDir : string) : test_case list =
    let
      val catalogPath = joinRel (xmlconfDir ^ "/", "xmlconf.xml")
      val cfg =
        XmlConfig.withLimits XmlConfig.unlimited
          (XmlConfig.withResolver (makeLocalResolver xmlconfDir)
            (XmlConfig.withBaseUri (SOME catalogPath) XmlConfig.default))
      val doc = Xml.parseFile cfg catalogPath
      val accRev = ref ([] : test_case list)

      fun walk (baseDir : string, profile : string, elem : Xml.element) =
        let
          val loc = #localName (#name elem)
          val baseDir' =
            case xmlBaseOf elem of
              SOME b => joinRel (baseDir ^ "/", b)
            | NONE => baseDir
          val profile' =
            case attrOf (elem, "PROFILE") of
              SOME p => p
            | NONE => profile
        in
          if loc = "TEST" then
            let
              val id = case attrOf (elem, "ID") of SOME s => s | NONE => "?"
              val ty = case attrOf (elem, "TYPE") of SOME s => s | NONE => ""
              val uri = case attrOf (elem, "URI") of SOME s => s | NONE => ""
              val outOpt = attrOf (elem, "OUTPUT")
              val tc : test_case = {
                id = id, profile = profile', testType = ty, uri = uri, output = outOpt,
                version = attrOf (elem, "VERSION"),
                edition = attrOf (elem, "EDITION"),
                namespace = attrOf (elem, "NAMESPACE"),
                entities = attrOf (elem, "ENTITIES"),
                recommendation = attrOf (elem, "RECOMMENDATION"),
                baseDir = baseDir'
              }
            in
              accRev := tc :: !accRev
            end
          else
            List.app
              (fn Xml.Element ch => walk (baseDir', profile', ch)
                | _ => ())
              (#children elem)
        end

      val () = walk (xmlconfDir, "", #root doc)
    in
      List.rev (!accRev)
    end

  fun resolveCasePath (xmlconfDir : string, baseDir : string, rel : string) : string =
    let
      val p = joinRel (baseDir ^ "/", rel)
    in
      if fileExists p then p
      else
        (* Official W3C xmlts20130923 xmlconf.xml has typo xml:base="eduni/namespaces/misc/"
           for eduni/misc/ht-bh.xml; fall back cleanly to eduni/misc/. *)
        let val alt = joinRel (xmlconfDir ^ "/eduni/misc/", rel)
        in if fileExists alt then alt else p end
    end

  fun hasEdition5 (edStr : string) : bool =
    List.exists (fn tok => tok = "5") (String.tokens Char.isSpace edStr)

  fun runOne (xmlconfDir : string, tc : test_case) : string * string option =
    let
      (* Skip pre-5e Appendix B name tests that explicitly exclude Edition 5 *)
      val pre5e =
        case #edition tc of
          SOME ed => not (hasEdition5 ed)
        | NONE => false
    in
      if pre5e then ("SKIP-PRE5E", NONE)
      else if #testType tc = "error" then ("SKIP-ERROR", NONE)
      else
        let
          val path = resolveCasePath (xmlconfDir, #baseDir tc, #uri tc)
        in
          if not (fileExists path) then
            ("FAIL", SOME (#id tc ^ ": missing test file " ^ path))
          else
            let
              val useNs =
                case #namespace tc of
                  SOME "no" => false
                | _ => true
              val recStr = case #recommendation tc of SOME r => r | NONE => ""
              val vmode =
                if #version tc = SOME "1.1" orelse String.isPrefix "XML1.1" recStr orelse String.isPrefix "NS1.1" recStr then
                  XmlConfig.Auto
                else if recStr = "XML1.0-errata4e" orelse (#edition tc = SOME "5") then
                  XmlConfig.Strict1_0_5e
                else
                  XmlConfig.Auto
              val baseCfg =
                XmlConfig.withLimits XmlConfig.unlimited
                  (XmlConfig.withXmlId false
                    (XmlConfig.withNamespaces useNs
                      (XmlConfig.withVersionMode vmode
                        (XmlConfig.withBaseUri (SOME path)
                          (XmlConfig.withResolver (makeLocalResolver (OS.Path.dir path))
                            XmlConfig.default)))))
              val nvCfg = XmlConfig.withValidation XmlConfig.NonValidating baseCfg
              val valCfg = XmlConfig.withValidation XmlConfig.Validating baseCfg
            in
              case #testType tc of
                "valid" =>
                  (let
                     val _ = Xml.parseFile nvCfg path
                     val vdoc = Xml.parseFile valCfg path
                   in
                     case #output tc of
                       NONE => ("PASS", NONE)
                     | SOME outRel =>
                         let
                           val outPath = resolveCasePath (xmlconfDir, #baseDir tc, outRel)
                           val expected = readTextFile outPath
                           val actual = Xml.canonical Xml.JamesClarkXmlTest vdoc
                         in
                           if actual = expected then ("PASS", NONE)
                           else
                             ("FAIL", SOME (#id tc ^ " (" ^ #uri tc ^ "): canonical OUTPUT mismatch\n  expected: " ^
                               String.toString (if size expected > 160 then String.substring (expected, 0, 160) else expected) ^
                               "\n  actual:   " ^
                               String.toString (if size actual > 160 then String.substring (actual, 0, 160) else actual)))
                         end
                   end
                   handle XmlPos.XmlError e =>
                     ("FAIL", SOME (#id tc ^ " (" ^ #uri tc ^ "): valid doc rejected: " ^ XmlPos.formatError e)))
              | "invalid" =>
                  (let
                     val nvOk =
                       (ignore (Xml.parseFile nvCfg path); NONE)
                       handle XmlPos.XmlError e =>
                         SOME (#id tc ^ " (" ^ #uri tc ^ "): invalid doc rejected in NonValidating mode: " ^ XmlPos.formatError e)
                   in
                     case nvOk of
                       SOME msg => ("FAIL", SOME msg)
                     | NONE =>
                         (ignore (Xml.parseFile valCfg path);
                          ("FAIL", SOME (#id tc ^ " (" ^ #uri tc ^ "): invalid doc accepted in Validating mode")))
                         handle XmlPos.XmlError e =>
                           if #category e = XmlPos.Validity then ("PASS", NONE)
                           else ("FAIL", SOME (#id tc ^ " (" ^ #uri tc ^ "): invalid doc raised non-Validity error: " ^ XmlPos.formatError e))
                   end)
              | "not-wf" =>
                  let
                    val nvRes =
                      (ignore (Xml.parseFile nvCfg path); SOME "accepted in NonValidating")
                      handle XmlPos.XmlError _ => NONE
                    val vRes =
                      (ignore (Xml.parseFile valCfg path); SOME "accepted in Validating")
                      handle XmlPos.XmlError _ => NONE
                  in
                    case (nvRes, vRes) of
                      (NONE, NONE) => ("PASS", NONE)
                    | (SOME m, _) => ("FAIL", SOME (#id tc ^ " (" ^ #uri tc ^ "): not-wf " ^ m))
                    | (_, SOME m) => ("FAIL", SOME (#id tc ^ " (" ^ #uri tc ^ "): not-wf " ^ m))
                  end
              | other => ("SKIP-OTHER", SOME (#id tc ^ ": unknown type " ^ other))
            end
        end
    end

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val dirRef = ref (case OS.Process.getEnv "RUNE_XMLCONF_DIR" of SOME d => d | NONE => "/tmp/xmlconf/xmlconf")
      val maxPrintRef = ref (#maxPrint opts)
      fun parse [] = ()
        | parse ("--dir" :: d :: rest) = (dirRef := d; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (d :: rest) = (dirRef := d; parse rest)
      val () = parse (#rest opts)
      val dir = !dirRef
      val cases0 = collectCases dir
      val cases = List.filter (fn tc => ConfHarness.matchesFilter (opts, #id tc) orelse ConfHarness.matchesFilter (opts, #uri tc)) cases0
      val tally = ConfHarness.newTally {suite = "xmlconf", maxPrint = !maxPrintRef}

      val () =
        List.app
          (fn tc =>
            case runOne (dir, tc) of
              ("PASS", _) => ConfHarness.recordPass (tally, #id tc)
            | ("SKIP-PRE5E", _) => ConfHarness.recordSkip (tally, #id tc, "pre-5e")
            | ("SKIP-ERROR", _) => ConfHarness.recordSkip (tally, #id tc, "type=error")
            | ("FAIL", SOME msg) => ConfHarness.recordFail (tally, #id tc, msg)
            | (_, _) => ())
          cases
    in
      if OS.Process.isSuccess (ConfHarness.finish tally) then ()
      else Posix.Process.exit 0w1
    end
end
