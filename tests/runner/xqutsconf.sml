(* Pure-SML W3C XQuery Update Facility 3.0 Conformance Test Suite (XQUTS)
   catalog runner parsing XQUTSCatalog.xml and multi-state update test cases
   over lib/xml, lib/xdm, lib/xpath, lib/xsd, and lib/xquery
   (docs/plans/lib/xml-part2.md, M9 / D15). *)
structure XqutsConfRunner =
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

  fun joinRel (baseDir : string, rel : string) : string =
    if size rel > 0 andalso String.sub (rel, 0) = #"/" then normalizePath rel
    else normalizePath (baseDir ^ "/" ^ rel)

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
    Xml.parseFile (XmlConfig.withLimits XmlConfig.unlimited (XmlConfig.withBaseUri (SOME path) XmlConfig.default)) path

  fun normalizeXml (s : string) : string =
    Xml.canonical Xml.JamesClarkXmlTest (Xml.parse ("<wrap>" ^ trim s ^ "</wrap>"))
    handle _ => trim s

  fun resolveQueryPath (rootDir : string, queryBase : string, filePath : string, qName : string) : string =
    let
      val c1 = joinRel (rootDir, queryBase ^ "/" ^ filePath ^ "/" ^ qName ^ ".xq")
      val c2 = joinRel (rootDir, filePath ^ "/" ^ qName ^ ".xq")
      val c3 = joinRel (rootDir, queryBase ^ "/" ^ filePath ^ "/" ^ qName)
    in
      if fileExists c1 then c1
      else if fileExists c2 then c2
      else c3
    end

  fun resolveExpectedPath (rootDir : string, outBase : string, filePath : string, outName : string) : string =
    let
      val c1 = joinRel (rootDir, outBase ^ "/" ^ filePath ^ "/" ^ outName)
      val c2 = joinRel (rootDir, filePath ^ "/" ^ outName)
    in
      if fileExists c1 then c1 else c2
    end

  fun runTestCase (rootDir : string, queryBase : string, outBase : string, sources : (string * string) list, tcEl : Xml.element) : string * string option =
    let
      val name = Option.getOpt (attrOf (tcEl, "name"), "?")
      val filePath = Option.getOpt (attrOf (tcEl, "FilePath"), "")
      val states = findChildren (tcEl, "state")
      val cfg = XQuery.withUpdate true XQuery.defaultConfig
      val docStore = ref ([] : (string * Xdm.node) list)

      fun loadSource (srcId : string) : Xdm.node =
        case List.find (fn (k, _) => k = srcId) (!docStore) of
          SOME (_, nd) => nd
        | NONE =>
            (case List.find (fn (k, _) => k = srcId) sources of
               SOME (_, fPath) =>
                 let val nd = Xdm.fromDocument (parseXmlFile (joinRel (rootDir, fPath)))
                 in docStore := (srcId, nd) :: !docStore; nd end
             | NONE => raise Fail ("Unknown XQUTS source ID '" ^ srcId ^ "'"))

      fun runState (stEl : Xml.element) : bool * string =
        let
          val qEl = Option.valOf (findChild (stEl, "query"))
          val qName = Option.getOpt (attrOf (qEl, "name"), "")
          val qPath = resolveQueryPath (rootDir, queryBase, filePath, qName)
          val qSrc = readTextFile qPath
          val inputs = findChildren (stEl, "input-file")
          val expErrs = List.map (fn e => trim (textContent e)) (findChildren (stEl, "expected-error"))
          val outFiles = findChildren (stEl, "output-file")

          val dc =
            List.foldl (fn (inEl, curDc) =>
              let
                val srcId = trim (textContent inEl)
                val nd = loadSource srcId
                val varOpt = attrOf (inEl, "variable")
              in
                case varOpt of
                  SOME v => XPath.withVariable ({uri = NONE, localName = v, prefix = NONE}, Xdm.singleton (Xdm.Node nd)) curDc
                | NONE => XPath.withContextItem (Xdm.Node nd) curDc
              end) XPath.defaultDynamic inputs

          val outcome =
            (let
               val cq = XQuery.compile cfg qSrc
               val res = XQuery.evaluate dc cq
               val () =
                 case #updates res of
                   NONE => ()
                 | SOME pul =>
                     docStore := List.map (fn (k, nd) => (k, XQuery.applyUpdates NONE pul nd)) (!docStore)
             in SOME (#value res) end)
            handle XQuery.XQueryError {code, ...} =>
                     if List.exists (fn e => e = "*" orelse e = #localName code) expErrs then NONE
                     else raise Fail ("unexpected error " ^ #localName code)
                 | XPath.XPathError {code, ...} =>
                     if List.exists (fn e => e = "*" orelse e = #localName code) expErrs then NONE
                     else raise Fail ("unexpected error " ^ #localName code)
        in
          case outcome of
            NONE => (true, "matched expected error")
          | SOME seq =>
              if not (null expErrs) andalso null outFiles then
                (false, "expected error [" ^ String.concatWith "," expErrs ^ "] but succeeded")
              else if null outFiles then (true, "ok")
              else
                let
                  val matched =
                    List.exists (fn ofEl =>
                      let
                        val cmp = Option.getOpt (attrOf (ofEl, "compare"), "XML")
                        val expPath = resolveExpectedPath (rootDir, outBase, filePath, trim (textContent ofEl))
                        val expStr = if fileExists expPath then readTextFile expPath else ""
                        val actStr =
                          if cmp = "Text" then
                            XdmSerialize.serializeString (XdmSerialize.withMethod XdmSerialize.Text XdmSerialize.default) seq
                          else
                            XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) seq
                      in
                        if cmp = "Inspect" then true
                        else if cmp = "Text" then trim actStr = trim expStr
                        else normalizeXml actStr = normalizeXml expStr
                      end) outFiles
                in
                  if matched then (true, "ok")
                  else
                    let
                      val actDbg = XdmSerialize.serializeString (XdmSerialize.withOmitXmlDecl true XdmSerialize.default) seq
                    in (false, "output mismatch in state query " ^ qName ^ " (got: " ^ actDbg ^ ")") end
                end
        end

      fun runAll [] = ("PASS", NONE)
        | runAll (st :: rest) =
            let val (ok, msg) = runState st
            in if ok then runAll rest else ("FAIL", SOME (name ^ ": " ^ msg)) end
    in
      runAll states
      handle ex => ("FAIL", SOME (name ^ ": " ^ exnMessage ex))
    end

  fun run (args : string list) : unit =
    let
      val dirRef = ref (case OS.Process.getEnv "RUNE_XQUTS_DIR" of SOME d => d | NONE => "/tmp/xquts")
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
      val catPath = joinRel (dir, "XQUTSCatalog.xml")
      val catDoc = parseXmlFile catPath
      val root = #root catDoc
      val queryBase = Option.getOpt (attrOf (root, "XQueryQueryOffsetPath"), "Queries/XQuery")
      val outBase = Option.getOpt (attrOf (root, "ResultOffsetPath"), "ExpectedTestResults")
      val sources =
        case findChild (root, "sources") of
          NONE => []
        | SOME sEl =>
            List.mapPartial (fn ch =>
              case (attrOf (ch, "ID"), attrOf (ch, "FileName")) of
                (SOME id, SOME f) => SOME (id, f)
              | _ => NONE) (findChildren (sEl, "source"))

      val passN = ref 0
      val failN = ref 0
      val skipN = ref 0
      val failuresRev = ref ([] : string list)

      fun walk (el : Xml.element) =
        let val loc = #localName (#name el)
        in
          if loc = "test-case" then
            let
              val nm = Option.getOpt (attrOf (el, "name"), "?")
              val keep =
                case !filterRef of
                  NONE => true
                | SOME f => String.isSubstring f nm
            in
              if not keep then ()
              else
                case runTestCase (dir, queryBase, outBase, sources, el) of
                  ("PASS", _) => passN := !passN + 1
                | ("SKIP", _) => skipN := !skipN + 1
                | ("FAIL", SOME msg) => (failN := !failN + 1; failuresRev := msg :: !failuresRev)
                | _ => ()
            end
          else List.app walk (elemChildren el)
        end

      val () = walk root
      val failures = List.rev (!failuresRev)
      val shown = if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef) else failures
      val () = List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown
      val total = !passN + !failN + !skipN
      val status = if !failN = 0 then "PASS" else "FAIL"
    in
      print (status ^ " xquts: " ^ Int.toString (!passN) ^ " pass, " ^
             Int.toString (!failN) ^ " fail, " ^
             Int.toString (!skipN) ^ " skipped, " ^
             Int.toString total ^ " total\n");
      if !failN = 0 then () else Posix.Process.exit 0w1
    end
end
