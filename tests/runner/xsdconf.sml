(* Pure-SML W3C XML Schema 1.1 Conformance Test Suite (w3c/xsdtests) harness
   parsing suite.xml and .testSet catalogs (ts:testSet, ts:testGroup,
   ts:schemaTest, ts:instanceTest, ts:expected) over lib/xml and lib/xsd
   (docs/plans/lib/xml-part2.md, M7). *)
structure XsdConfRunner =
struct
  val xlinkNs = "http://www.w3.org/1999/xlink"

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

  fun isDir path =
    OS.FileSys.isDir path handle OS.SysErr _ => false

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

  fun uriStrToLocalPath (s : string) : string option =
    if String.isPrefix "file://" s then SOME (normalizePath (String.extract (s, 7, NONE)))
    else if String.isPrefix "http://" s orelse String.isPrefix "https://" s then NONE
    else SOME (normalizePath s)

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

  fun parseLocalXml (path : string) : Xml.document =
    let
      val cfg =
        XmlConfig.withLimits XmlConfig.unlimited
          (XmlConfig.withBaseUri (SOME (pathToFileUri path))
            (XmlConfig.withResolver (makeXmlResolver (OS.Path.dir path)) XmlConfig.default))
    in
      Xml.parseFile cfg path
    end

  fun makeSchemaResolver () : string -> Xml.document option =
    fn uriStr =>
      case uriStrToLocalPath uriStr of
        NONE => NONE
      | SOME path =>
          if fileExists path then (SOME (parseLocalXml path) handle _ => NONE)
          else NONE

  fun attrOf (elem : Xml.element, name : string) : string option =
    case List.find (fn a => #localName (#name a) = name andalso #uri (#name a) = NONE) (#attributes elem) of
      SOME a => SOME (trim (#value a))
    | NONE => NONE

  fun hrefOf (elem : Xml.element) : string option =
    case List.find (fn a =>
           #localName (#name a) = "href" andalso
           (#uri (#name a) = SOME xlinkNs orelse #uri (#name a) = NONE)) (#attributes elem) of
      SOME a => SOME (trim (#value a))
    | NONE => NONE

  fun childElems (elem : Xml.element) : Xml.element list =
    List.mapPartial (fn Xml.Element ch => SOME ch | _ => NONE) (#children elem)

  fun hasLocal (elem : Xml.element, loc : string) : bool =
    #localName (#name elem) = loc

  fun versionMatches (xsd1_0 : bool, verOpt : string option) : bool =
    case verOpt of
      NONE => true
    | SOME raw =>
        let
          val toks = String.tokens Char.isSpace raw
          val want = if xsd1_0 then "1.0" else "1.1"
        in
          null toks orelse
          List.exists (fn t => t = want orelse String.isPrefix want t) toks
        end

  fun isAcceptedStatus (elem : Xml.element) : bool =
    case List.find (fn ch => hasLocal (ch, "current")) (childElems elem) of
      NONE => true
    | SOME cur =>
        (case attrOf (cur, "status") of
           NONE => true
         | SOME "accepted" => true
         | SOME "stable" => true
         | SOME _ => false)

  fun selectExpected (xsd1_0 : bool, elem : Xml.element) : string option =
    let
      val exps = List.filter (fn ch => hasLocal (ch, "expected")) (childElems elem)
      val matched =
        case List.find (fn e =>
               isSome (attrOf (e, "version")) andalso versionMatches (xsd1_0, attrOf (e, "version"))) exps of
          SOME e => SOME e
        | NONE => List.find (fn e => versionMatches (xsd1_0, attrOf (e, "version"))) exps
    in
      case matched of
        SOME e => attrOf (e, "validity")
      | NONE => NONE
    end

  type instance_case = {
    name : string,
    docPath : string,
    expected : string
  }

  type group_case = {
    id : string,
    schemaDocs : string list,
    schemaExpected : string option,
    instances : instance_case list
  }

  fun collectTestSet (xsd1_0 : bool, setPath : string, accRev : group_case list ref) : unit =
    let
      val doc = parseLocalXml setPath
      val root = #root doc
      val setDir = OS.Path.dir setPath
      val setName = Option.getOpt (attrOf (root, "name"), OS.Path.file setPath)
      val setVer = attrOf (root, "version")
    in
      if not (versionMatches (xsd1_0, setVer)) then ()
      else
        List.app (fn grp =>
          if not (hasLocal (grp, "testGroup")) then ()
          else if not (versionMatches (xsd1_0, attrOf (grp, "version"))) then ()
          else
            let
              val grpName = Option.getOpt (attrOf (grp, "name"), "group")
              val kids = childElems grp
              val schemaTestOpt = List.find (fn k => hasLocal (k, "schemaTest")) kids
              val (schemaDocs, schemaExp, schemaActive) =
                case schemaTestOpt of
                  NONE => ([], NONE, true)
                | SOME st =>
                    if not (versionMatches (xsd1_0, attrOf (st, "version"))) orelse
                       not (isAcceptedStatus st)
                    then ([], NONE, false)
                    else
                      let
                        val sDocs =
                          List.mapPartial (fn k =>
                            if hasLocal (k, "schemaDocument") then
                              Option.map (fn h => joinRel (setDir ^ "/", h)) (hrefOf k)
                            else NONE) (childElems st)
                      in
                        (sDocs, selectExpected (xsd1_0, st), true)
                      end
              val insts =
                if not schemaActive then []
                else
                  List.mapPartial (fn k =>
                    if not (hasLocal (k, "instanceTest")) then NONE
                    else if not (versionMatches (xsd1_0, attrOf (k, "version"))) then NONE
                    else if not (isAcceptedStatus k) then NONE
                    else
                      let
                        val iName = Option.getOpt (attrOf (k, "name"), "instance")
                        val iDocOpt =
                          case List.find (fn c => hasLocal (c, "instanceDocument")) (childElems k) of
                            SOME idEl => Option.map (fn h => joinRel (setDir ^ "/", h)) (hrefOf idEl)
                          | NONE => NONE
                      in
                        case (iDocOpt, selectExpected (xsd1_0, k)) of
                          (SOME p, SOME exp) => SOME {name = iName, docPath = p, expected = exp}
                        | _ => NONE
                      end) kids
            in
              if schemaActive andalso (isSome schemaExp orelse not (null insts)) then
                accRev := {
                  id = setName ^ "/" ^ grpName,
                  schemaDocs = schemaDocs,
                  schemaExpected = schemaExp,
                  instances = insts
                } :: !accRev
              else ()
            end) (childElems root)
    end

  fun collectSuite (xsd1_0 : bool, path : string) : group_case list =
    let
      val accRev = ref ([] : group_case list)
      val entryPath =
        if isDir path then
          let val s = joinRel (path ^ "/", "suite.xml")
          in if fileExists s then s else path end
        else path
      val doc = parseLocalXml entryPath
      val root = #root doc
      val baseDir = OS.Path.dir entryPath
    in
      if hasLocal (root, "testSet") then
        collectTestSet (xsd1_0, entryPath, accRev)
      else
        List.app (fn ch =>
          if hasLocal (ch, "testSetRef") then
            case hrefOf ch of
              SOME h =>
                let val tsPath = joinRel (baseDir ^ "/", h)
                in if fileExists tsPath then collectTestSet (xsd1_0, tsPath, accRev) else () end
            | NONE => ()
          else if hasLocal (ch, "testSet") then
            collectTestSet (xsd1_0, entryPath, accRev)
          else ()) (childElems root);
      List.rev (!accRev)
    end

  fun runGroup (xsd1_0 : bool, grp : group_case,
                passN : int ref, failN : int ref, skipN : int ref,
                failuresRev : string list ref) : unit =
    let
      val cfg =
        Xsd.withXsdVersion1_0 xsd1_0
          (Xsd.withUriStringResolver (makeSchemaResolver ()) Xsd.defaultConfig)
      val compiledRes =
        (let
           val docs = List.map parseLocalXml (#schemaDocs grp)
         in
           Xsd.Ok (Xsd.compileDocuments cfg docs)
         end)
        handle Xsd.SchemaError {code, message, ...} => Xsd.Err ("[" ^ code ^ "] " ^ message)
             | XmlPos.XmlError e => Xsd.Err (XmlPos.formatError e)
             | ex => Xsd.Err (exnMessage ex)

      val () =
        case #schemaExpected grp of
          NONE => ()
        | SOME exp =>
            if exp = "indeterminate" orelse exp = "notKnown" then
              skipN := !skipN + 1
            else if exp = "valid" then
              (case compiledRes of
                 Xsd.Ok _ => passN := !passN + 1
               | Xsd.Err msg =>
                   (failN := !failN + 1;
                    failuresRev := (#id grp ^ " [schema]: expected valid, got error: " ^ msg) :: !failuresRev))
            else if exp = "invalid" orelse exp = "runtime-schema-error" then
              (case compiledRes of
                 Xsd.Err _ => passN := !passN + 1
               | Xsd.Ok _ =>
                   (failN := !failN + 1;
                    failuresRev := (#id grp ^ " [schema]: expected invalid, but compiled cleanly") :: !failuresRev))
            else skipN := !skipN + 1
    in
      case compiledRes of
        Xsd.Err _ => ()
      | Xsd.Ok schema =>
          List.app (fn inst =>
            let val tid = #id grp ^ "/" ^ #name inst
            in
              if #expected inst = "indeterminate" then skipN := !skipN + 1
              else if not (fileExists (#docPath inst)) then
                (failN := !failN + 1;
                 failuresRev := (tid ^ ": missing instance file " ^ #docPath inst) :: !failuresRev)
              else
                let
                  val resOpt =
                    SOME (Xsd.validateDocument schema (parseLocalXml (#docPath inst)))
                    handle XmlPos.XmlError _ => NONE
                in
                  case (#expected inst, resOpt) of
                    ("valid", SOME r) =>
                      if #valid r then passN := !passN + 1
                      else
                        let
                          val firstErr =
                            case #errors r of
                              e :: _ => "[" ^ #code e ^ "] " ^ #message e
                            | [] => "invalid"
                        in
                          failN := !failN + 1;
                          failuresRev := (tid ^ ": expected valid, got invalid: " ^ firstErr) :: !failuresRev
                        end
                  | ("valid", NONE) =>
                      (failN := !failN + 1;
                       failuresRev := (tid ^ ": expected valid, XML parse failed") :: !failuresRev)
                  | ("invalid", SOME r) =>
                      if not (#valid r) then passN := !passN + 1
                      else
                        (failN := !failN + 1;
                         failuresRev := (tid ^ ": expected invalid, got valid") :: !failuresRev)
                  | ("invalid", NONE) => passN := !passN + 1
                  | ("notKnown", SOME r) =>
                      if #validity r = Xsd.NotKnown orelse #valid r then passN := !passN + 1
                      else (failN := !failN + 1;
                            failuresRev := (tid ^ ": expected notKnown, got invalid") :: !failuresRev)
                  | _ => skipN := !skipN + 1
                end
            end) (#instances grp)
    end

  fun run (args : string list) : unit =
    let
      val dirRef = ref (case OS.Process.getEnv "RUNE_XSDTESTS_DIR" of SOME d => d | NONE => "/tmp/xsdtests")
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      val xsd10Ref = ref false
      fun parse [] = ()
        | parse ("--dir" :: d :: rest) = (dirRef := d; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--xsd10" :: rest) = (xsd10Ref := true; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (d :: rest) = (dirRef := d; parse rest)
      val () = parse args
      val groups0 = collectSuite (!xsd10Ref, !dirRef)
      val groups =
        case !filterRef of
          NONE => groups0
        | SOME f => List.filter (fn g => String.isSubstring f (#id g)) groups0
      val passN = ref 0
      val failN = ref 0
      val skipN = ref 0
      val failuresRev = ref ([] : string list)
      val () = List.app (fn g => runGroup (!xsd10Ref, g, passN, failN, skipN, failuresRev)) groups
      val failures = List.rev (!failuresRev)
      val shown = if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef) else failures
      val () = List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown
      val () =
        if List.length failures > !maxPrintRef then
          print ("  ... (" ^ Int.toString (List.length failures - !maxPrintRef) ^ " more failures omitted)\n")
        else ()
      val total = !passN + !failN + !skipN
      val status = if !failN = 0 then "PASS" else "FAIL"
    in
      print (status ^ " xsdconf: " ^ Int.toString (!passN) ^ " pass, " ^
             Int.toString (!failN) ^ " fail, " ^
             Int.toString (!skipN) ^ " skipped, " ^
             Int.toString total ^ " total\n");
      if !failN = 0 then () else Posix.Process.exit 0w1
    end
end
