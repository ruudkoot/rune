(* Pure-SML W3C XInclude 1.0 / 1.1 Conformance Test Suite (testdescr.xml)
   harness using lib/xml and lib/xinclude (docs/plans/lib/xml-part2.md, M3). *)
structure XIncludeConfRunner =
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

  fun pathToFileUri (path : string) : string =
    if String.isPrefix "file://" path then path
    else if size path > 0 andalso String.sub (path, 0) = #"/" then "file://" ^ path
    else "file:///" ^ path

  fun uriToLocalPath (u : Uri.t) : string option =
    let val c = Uri.components u
    in
      case #scheme c of
        NONE => SOME (normalizePath (#path c))
      | SOME "file" => SOME (normalizePath (#path c))
      | SOME _ => NONE
    end

  fun makeXmlResolver (defaultDir : string) : XmlConfig.resolver =
    XmlConfig.Custom (fn {systemId, baseUri, ...} =>
      if String.isPrefix "http://" systemId orelse String.isPrefix "https://" systemId then NONE
      else
        let
          val base =
            case baseUri of
              SOME b =>
                if String.isPrefix "file://" b then String.extract (b, 7, NONE)
                else b
            | NONE => defaultDir ^ "/"
          val path = joinRel (base, systemId)
        in
          if fileExists path then
            SOME (XmlConfig.Bytes {
              bytes = readBytesFile path,
              encoding = NONE,
              systemId = SOME (pathToFileUri path)
            })
          else NONE
        end)

  fun makeXIncludeResolver () : XInclude.resource_request -> XInclude.resource_content option =
    fn req =>
      case uriToLocalPath (#uri req) of
        NONE => NONE
      | SOME path =>
          if fileExists path then
            SOME (XInclude.XmlBytes {
              bytes = readBytesFile path,
              encoding = NONE,
              baseUri = SOME (Uri.parse (Uri.Rfc3987, pathToFileUri path))
            })
          else NONE

  fun attrOf (elem : Xml.element, name : string) : string option =
    case List.find (fn a => #localName (#name a) = name andalso #uri (#name a) = NONE) (#attributes elem) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun xmlBaseOf (elem : Xml.element) : string option =
    case List.find (fn a => #localName (#name a) = "base" andalso #uri (#name a) = SOME XmlName.xmlNamespace) (#attributes elem) of
      SOME a => SOME (#value a)
    | NONE => NONE

  fun elemText (elem : Xml.element) : string =
    let
      fun collect (Xml.Text t, acc) = t :: acc
        | collect (Xml.Element ch, acc) = List.foldl collect acc (#children ch)
        | collect (_, acc) = acc
    in
      trim (String.concat (List.rev (List.foldl collect [] (#children elem))))
    end

  fun childTextOf (elem : Xml.element, localName : string) : string option =
    case List.find (fn Xml.Element ch => #localName (#name ch) = localName | _ => false) (#children elem) of
      SOME (Xml.Element ch) =>
        let val t = elemText ch
        in if size t > 0 then SOME t else NONE end
    | _ => NONE

  type test_case = {
    id : string,
    href : string,
    testType : string,
    output : string option,
    features : string list,
    baseDir : string
  }

  fun collectCases (suiteDir : string) : test_case list =
    let
      val catalogPath = joinRel (suiteDir ^ "/", "testdescr.xml")
      val xmlCfg =
        XmlConfig.withLimits XmlConfig.unlimited
          (XmlConfig.withResolver (makeXmlResolver suiteDir)
            (XmlConfig.withBaseUri (SOME (pathToFileUri catalogPath)) XmlConfig.default))
      val rawDoc = Xml.parseFile xmlCfg catalogPath
      val xiCfg =
        XInclude.withXmlConfig xmlCfg
          (XInclude.withResolver (makeXIncludeResolver ()) XInclude.default)
      val doc = XInclude.process xiCfg rawDoc
      val accRev = ref ([] : test_case list)

      fun walk (curDir : string, elem : Xml.element) =
        let
          val loc = #localName (#name elem)
          val curDir1 =
            case xmlBaseOf elem of
              SOME b => joinRel (curDir ^ "/", b)
            | NONE => curDir
          val curDir2 =
            case attrOf (elem, "basedir") of
              SOME b => joinRel (curDir1 ^ "/", b)
            | NONE => curDir1
        in
          if loc = "testcase" then
            let
              val id = case attrOf (elem, "id") of SOME s => s | NONE => "?"
              val href = case attrOf (elem, "href") of SOME s => s | NONE => ""
              val ty = case attrOf (elem, "type") of SOME s => s | NONE => ""
              val outOpt =
                case childTextOf (elem, "output") of
                  SOME oStr => SOME oStr
                | NONE => attrOf (elem, "output")
              val feats =
                case attrOf (elem, "features") of
                  NONE => []
                | SOME f => String.tokens Char.isSpace f
              val tc : test_case = {
                id = id,
                href = href,
                testType = ty,
                output = outOpt,
                features = feats,
                baseDir = curDir2
              }
            in
              accRev := tc :: !accRev
            end
          else
            List.app
              (fn Xml.Element ch => walk (curDir2, ch)
                | _ => ())
              (#children elem)
        end

      val () = walk (suiteDir, #root doc)
    in
      List.rev (!accRev)
    end

  fun hasUnsupportedFeature (feats : string list) : bool =
    List.exists
      (fn f =>
        f = "xpointer-scheme"
        orelse f = "unexpanded-entities"
        orelse f = "unparsed-entities")
      feats

  fun snippet (s : string) : string =
    String.toString (if size s > 160 then String.substring (s, 0, 160) else s)

  fun runOne (tc : test_case) : string * string option =
    if #testType tc = "optional" then ("SKIP-OPTIONAL", NONE)
    else if hasUnsupportedFeature (#features tc) then ("SKIP-FEATURE", NONE)
    else
      let
        val inPath = joinRel (#baseDir tc ^ "/", #href tc)
      in
        if not (fileExists inPath) then
          ("FAIL", SOME (#id tc ^ ": missing test file " ^ inPath))
        else
          let
            val xmlCfg =
              XmlConfig.withLimits XmlConfig.unlimited
                (XmlConfig.withBaseUri (SOME (pathToFileUri inPath))
                  (XmlConfig.withResolver (makeXmlResolver (OS.Path.dir inPath))
                    XmlConfig.default))
            val xiCfg =
              XInclude.withXmlConfig xmlCfg
                (XInclude.withResolver (makeXIncludeResolver ()) XInclude.default)
            val c14n = Xml.canonical (Xml.W3cC14n1_0 {withComments = true})
          in
            case #testType tc of
              "success" =>
                (let
                   val doc = Xml.parseFile xmlCfg inPath
                   val resultDoc = XInclude.process xiCfg doc
                 in
                   case #output tc of
                     NONE => ("PASS", NONE)
                   | SOME outRel =>
                       let
                         val outPath = joinRel (#baseDir tc ^ "/", outRel)
                       in
                         if not (fileExists outPath) then
                           ("FAIL", SOME (#id tc ^ ": missing expected output " ^ outPath))
                         else
                           let
                             val expCfg =
                               XmlConfig.withLimits XmlConfig.unlimited
                                 (XmlConfig.withResolver (makeXmlResolver (OS.Path.dir outPath))
                                   XmlConfig.default)
                             val expDoc = Xml.parseFile expCfg outPath
                             val expected = c14n expDoc
                             val actual = c14n resultDoc
                           in
                             if actual = expected then ("PASS", NONE)
                             else
                               ("FAIL",
                                SOME (#id tc ^ " (" ^ #href tc ^ "): C14N output mismatch\n  expected: " ^
                                      snippet expected ^ "\n  actual:   " ^ snippet actual))
                           end
                       end
                 end
                 handle XInclude.XIncludeError {code, message, ...} =>
                          ("FAIL", SOME (#id tc ^ " (" ^ #href tc ^ "): unexpected XIncludeError [" ^ code ^ "] " ^ message))
                      | XmlPos.XmlError e =>
                          ("FAIL", SOME (#id tc ^ " (" ^ #href tc ^ "): unexpected XmlError: " ^ XmlPos.formatError e)))
            | "error" =>
                ((let
                    val doc = Xml.parseFile xmlCfg inPath
                    val _ = XInclude.process xiCfg doc
                  in
                    ("FAIL", SOME (#id tc ^ " (" ^ #href tc ^ "): expected XInclude error, but succeeded"))
                  end)
                 handle XInclude.XIncludeError _ => ("PASS", NONE)
                      | XmlPos.XmlError _ => ("PASS", NONE))
            | other => ("SKIP-OTHER", SOME (#id tc ^ ": unknown testcase type \"" ^ other ^ "\""))
          end
      end

  fun run (args : string list) : unit =
    let
      val dirRef = ref (case OS.Process.getEnv "RUNE_XINCLUDE_DIR" of SOME d => d | NONE => "/tmp/xinclude-test-suite")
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
        | SOME f => List.filter (fn tc => String.isSubstring f (#id tc) orelse String.isSubstring f (#href tc)) cases0

      val passN = ref 0
      val failN = ref 0
      val skipOptN = ref 0
      val skipFeatN = ref 0
      val failuresRev = ref ([] : string list)

      val () =
        List.app
          (fn tc =>
            case runOne tc of
              ("PASS", _) => passN := !passN + 1
            | ("SKIP-OPTIONAL", _) => skipOptN := !skipOptN + 1
            | ("SKIP-FEATURE", _) => skipFeatN := !skipFeatN + 1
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
      print (status ^ " xincludeconf: " ^ Int.toString (!passN) ^ " pass, " ^
             Int.toString (!failN) ^ " fail, " ^
             Int.toString (!skipOptN) ^ " skipped (optional), " ^
             Int.toString (!skipFeatN) ^ " skipped (unsupported feature), " ^
             Int.toString total ^ " total\n");
      if !failN = 0 then () else Posix.Process.exit 0w1
    end
end
