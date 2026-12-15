(* Pure-SML W3C XML Conformance Test Suite (xmlts20130923 / xmlconf) harness
   using lib/xml itself to parse xmlconf.xml and run every applicable XML 1.0
   5e, XML 1.1 2e, Namespaces 1.0 3e and Namespaces 1.1 2e case in both
   NonValidating and Validating modes (docs/plans/lib/xml.md, M9). *)
structure XmlConfRunner =
struct
  fun trim s =
    let
      val n = size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun readBytesFile path =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 16384)
        in if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc) else loop (v :: acc) end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      res
    end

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
      val dirRef = ref (case OS.Process.getEnv "RUNE_XMLCONF_DIR" of SOME d => d | NONE => "/tmp/xmlconf/xmlconf")
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      fun parse [] = ()
        | parse ("--dir" :: d :: rest) = (dirRef := d; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (d :: rest) = (dirRef := d; parse rest)
      val () = parse args
      val dir = !dirRef
      val cases0 = collectCases dir
      val cases =
        case !filterRef of
          NONE => cases0
        | SOME f => List.filter (fn tc => String.isSubstring f (#id tc) orelse String.isSubstring f (#uri tc)) cases0

      val passN = ref 0
      val failN = ref 0
      val skipPre5e = ref 0
      val skipErr = ref 0
      val failuresRev = ref ([] : string list)

      val () =
        List.app
          (fn tc =>
            case runOne (dir, tc) of
              ("PASS", _) => passN := !passN + 1
            | ("SKIP-PRE5E", _) => skipPre5e := !skipPre5e + 1
            | ("SKIP-ERROR", _) => skipErr := !skipErr + 1
            | ("FAIL", SOME msg) => (failN := !failN + 1; failuresRev := msg :: !failuresRev)
            | (_, _) => ())
          cases

      val failures = List.rev (!failuresRev)
      val shown = if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef) else failures
      val () = List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown
      val () =
        if List.length failures > !maxPrintRef then
          print ("  ... (" ^ Int.toString (List.length failures - !maxPrintRef) ^ " more failures omitted)\n")
        else ()
      val total = List.length cases
      val status = if !failN = 0 then "PASS" else "FAIL"
    in
      print (status ^ " xmlconf: " ^ Int.toString (!passN) ^ " pass, " ^
             Int.toString (!failN) ^ " fail, " ^
             Int.toString (!skipPre5e) ^ " skipped (pre-5e), " ^
             Int.toString (!skipErr) ^ " skipped (type=error), " ^
             Int.toString total ^ " total\n");
      if !failN = 0 then () else Posix.Process.exit 0w1
    end
end
