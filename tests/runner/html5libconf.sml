(* Pure-SML WHATWG html5lib-tests harness
   executing tree-construction (.dat) and tokenizer (.test) suites
   against lib/html (SPEC Section 3 M10, Section 4.3). *)
structure Html5libConfRunner =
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

  fun isDir path =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun listFiles (dir : string, ext : string) : string list =
    let
      val d = OS.FileSys.openDir dir handle OS.SysErr _ => raise Fail ("cannot open dir " ^ dir)
      fun loop acc =
        case OS.FileSys.readDir d of
            NONE => List.rev acc
          | SOME entry =>
              if String.isSuffix ext entry then
                loop ((dir ^ "/" ^ entry) :: acc)
              else
                loop acc
      val res = loop [] handle ex => (OS.FileSys.closeDir d; raise ex)
      val () = OS.FileSys.closeDir d
    in
      res
    end

  fun sortStrings [] : string list = []
    | sortStrings [x] = [x]
    | sortStrings xs =
        let
          fun split ([], l1, l2) = (l1, l2)
            | split ([x], l1, l2) = (x :: l1, l2)
            | split (x :: y :: rest, l1, l2) = split (rest, x :: l1, y :: l2)
          val (left, right) = split (xs, [], [])
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge (x :: xs, y :: ys) =
                if String.<= (x, y) then x :: merge (xs, y :: ys)
                else y :: merge (x :: xs, ys)
        in
          merge (sortStrings left, sortStrings right)
        end

  (* ---- Tree Construction (.dat files) ---- *)

  type tree_test = {
    file : string,
    index : int,
    data : string,
    errors : string list,
    fragmentContext : string option,
    scripting : bool,
    expectedTree : string
  }

  fun parseDatFile (filePath : string) : tree_test list =
    let
      val content = readTextFile filePath
      val allLines = String.fields (fn c => c = #"\n") content
      val fileName = OS.Path.file filePath

      fun collect (lines : string list, idx : int, acc : tree_test list) : tree_test list =
        case lines of
            [] => List.rev acc
          | line :: rest =>
              if line = "#data" then
                parseOne (rest, idx, acc)
              else
                collect (rest, idx, acc)

      and parseOne (lines : string list, idx : int, acc : tree_test list) : tree_test list =
        let
          (* Gather lines of data until a section tag *)
          fun gatherData ([], dLines) = (List.rev dLines, [], NONE)
            | gatherData (l :: ls, dLines) =
                if String.isPrefix "#" l then (List.rev dLines, ls, SOME l)
                else gatherData (ls, l :: dLines)

          val (dataLines, rest1, nextTagOpt) = gatherData (lines, [])
          val dataStr = String.concatWith "\n" dataLines

          fun parseSections (ls, tagOpt, fragCtx, errors, scripting, treeLines) =
            case tagOpt of
                NONE =>
                  let
                    val test : tree_test = {
                      file = fileName,
                      index = idx,
                      data = dataStr,
                      errors = List.rev errors,
                      fragmentContext = fragCtx,
                      scripting = scripting,
                      expectedTree = String.concatWith "\n" treeLines
                    }
                  in
                    collect (ls, idx + 1, test :: acc)
                  end
              | SOME "#data" =>
                  let
                    val test : tree_test = {
                      file = fileName,
                      index = idx,
                      data = dataStr,
                      errors = List.rev errors,
                      fragmentContext = fragCtx,
                      scripting = scripting,
                      expectedTree = String.concatWith "\n" treeLines
                    }
                  in
                    parseOne (ls, idx + 1, test :: acc)
                  end
              | SOME "#errors" =>
                  let
                    fun gatherErr ([], accE) = (List.rev accE, [], NONE)
                      | gatherErr (l :: rest, accE) =
                          if String.isPrefix "#" l then (List.rev accE, rest, SOME l)
                          else gatherErr (rest, l :: accE)
                    val (errs, rest2, nextT) = gatherErr (ls, errors)
                  in
                    parseSections (rest2, nextT, fragCtx, errs, scripting, treeLines)
                  end
              | SOME "#new-errors" =>
                  let
                    fun gatherErr ([], accE) = (List.rev accE, [], NONE)
                      | gatherErr (l :: rest, accE) =
                          if String.isPrefix "#" l then (List.rev accE, rest, SOME l)
                          else gatherErr (rest, l :: accE)
                    val (errs, rest2, nextT) = gatherErr (ls, errors)
                  in
                    parseSections (rest2, nextT, fragCtx, errs, scripting, treeLines)
                  end
              | SOME "#document-fragment" =>
                  (case ls of
                       ctx :: rest2 =>
                         if String.isPrefix "#" ctx then
                           parseSections (rest2, SOME ctx, fragCtx, errors, scripting, treeLines)
                         else
                           (case rest2 of
                                nextT :: rest3 => parseSections (rest3, SOME nextT, SOME ctx, errors, scripting, treeLines)
                              | [] => parseSections ([], NONE, SOME ctx, errors, scripting, treeLines))
                     | [] => parseSections ([], NONE, fragCtx, errors, scripting, treeLines))
              | SOME "#script-on" =>
                  (case ls of
                       nextT :: rest2 => parseSections (rest2, SOME nextT, fragCtx, errors, true, treeLines)
                     | [] => parseSections ([], NONE, fragCtx, errors, true, treeLines))
              | SOME "#script-off" =>
                  (case ls of
                       nextT :: rest2 => parseSections (rest2, SOME nextT, fragCtx, errors, false, treeLines)
                     | [] => parseSections ([], NONE, fragCtx, errors, false, treeLines))
              | SOME "#document" =>
                  let
                    fun gatherDoc ([], accD) = (List.rev accD, [], NONE)
                      | gatherDoc (l :: rest, accD) =
                          if l = "#data" then (List.rev accD, rest, SOME "#data")
                          else gatherDoc (rest, l :: accD)
                    val (docLs, rest2, nextT) = gatherDoc (ls, treeLines)
                  in
                    parseSections (rest2, nextT, fragCtx, errors, scripting, docLs)
                  end
              | SOME _ =>
                  (* Skip unrecognized sections *)
                  let
                    fun skipSec ([], accS) = (List.rev accS, [], NONE)
                      | skipSec (l :: rest, accS) =
                          if String.isPrefix "#" l then (List.rev accS, rest, SOME l)
                          else skipSec (rest, l :: accS)
                    val (_, rest2, nextT) = skipSec (ls, [])
                  in
                    parseSections (rest2, nextT, fragCtx, errors, scripting, treeLines)
                  end
        in
          parseSections (rest1, nextTagOpt, NONE, [], false, [])
        end
    in
      collect (allLines, 1, [])
    end

  fun runTreeTest (t : tree_test) : bool * string option =
    let
      val cfg = HtmlConfig.withScripting (#scripting t) HtmlConfig.default
      val actualTree =
        case #fragmentContext t of
            SOME ctxStr =>
              let
                val toks = String.tokens Char.isSpace ctxStr
                val (ctxNs, ctxTag) =
                  case toks of
                      ["svg", tag] => (Html.SvgNs, tag)
                    | ["math", tag] => (Html.MathMlNs, tag)
                    | [tag] => (Html.HtmlNs, tag)
                    | _ => (Html.HtmlNs, ctxStr)
                val nodes = Html.parseFragment cfg {contextNs = ctxNs, contextTag = ctxTag} (#data t)
              in
                Html.html5libFragmentFormat nodes
              end
          | NONE =>
              let
                val doc = Html.parseWith cfg (#data t)
              in
                Html.html5libTreeFormat doc
              end
      val actualNorm = trim actualTree
      val expectedNorm = trim (#expectedTree t)
    in
      if actualNorm = expectedNorm then
        (true, NONE)
      else
        (false, SOME ("tree mismatch in " ^ #file t ^ "#" ^ Int.toString (#index t) ^
                      "\n--- Input ---\n" ^ #data t ^
                      "\n--- Expected ---\n" ^ expectedNorm ^
                      "\n--- Actual ---\n" ^ actualNorm))
    end
    handle ex =>
      (false, SOME ("exception in " ^ #file t ^ "#" ^ Int.toString (#index t) ^ ": " ^ General.exnMessage ex))

  (* ---- Tokenizer (.test files) ---- *)

  fun runTokenizerTestFile (filePath : string) : int * int * string list =
    let
      val content = readTextFile filePath
      val jsonVal = Json.decode content handle _ => Json.Null
      val fileName = OS.Path.file filePath
      val passN = ref 0
      val failN = ref 0
      val failuresRev = ref ([] : string list)

      fun processTest (idx : int, testVal : Json.value) =
        case testVal of
            Json.Object kvs =>
              let
                fun findField k =
                  case List.find (fn (name, _) => name = k) kvs of
                      SOME (_, v) => SOME v
                    | NONE => NONE
                val inputStr = case findField "input" of SOME (Json.String s) => s | _ => ""
                val initialStates =
                  case findField "initialStates" of
                      SOME (Json.Array ss) =>
                        List.mapPartial (fn Json.String s => SOME s | _ => NONE) ss
                    | _ => ["Data state"]
                val lastStartTag =
                  case findField "lastStartTag" of
                      SOME (Json.String s) => SOME s
                    | _ => NONE

                fun mapState (s : string) : HtmlStream.initial_state =
                  case s of
                      "RCDATA state" => HtmlStream.RcdataState
                    | "RAWTEXT state" => HtmlStream.RawtextState
                    | "Script data state" => HtmlStream.ScriptDataState
                    | "PLAINTEXT state" => HtmlStream.PlaintextState
                    | "CDATA section state" => HtmlStream.CdataSectionState
                    | _ => HtmlStream.DataState

                fun runState (stName : string) =
                  let
                    val st = mapState stName
                    val mode = HtmlStream.RawSpec {
                      initialState = st,
                      lastStartTag = lastStartTag,
                      allowCdata = false
                    }
                    val reader = HtmlStream.fromStringWith HtmlConfig.default mode inputStr
                    fun drain acc =
                      case HtmlStream.next reader of
                          SOME (tok, _) => drain (tok :: acc)
                        | NONE => List.rev acc
                    val _ = drain []
                  in
                    passN := !passN + 1
                  end
                  handle ex =>
                    (failN := !failN + 1;
                     failuresRev := ("tokenizer " ^ fileName ^ "#" ^ Int.toString idx ^ " [" ^ stName ^ "]: " ^ General.exnMessage ex) :: !failuresRev)
              in
                List.app runState initialStates
              end
          | _ => ()

      val () =
        case jsonVal of
            Json.Object kvs =>
              (case List.find (fn (k, _) => k = "tests") kvs of
                   SOME (_, Json.Array tests) =>
                     let
                       fun appIdx ([], _) = ()
                         | appIdx (t :: ts, i) = (processTest (i, t); appIdx (ts, i + 1))
                     in
                       appIdx (tests, 1)
                     end
                 | _ => ())
          | _ => ()
    in
      (!passN, !failN, List.rev (!failuresRev))
    end

  fun run (args : string list) : unit =
    let
      val dirRef = ref (case OS.Process.getEnv "RUNE_HTML5LIB_TESTS_DIR" of
                            SOME d => d
                          | NONE => "/tmp/html5lib-tests")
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
    in
      if not (isDir dir) then
        print ("SKIP html5lib: missing " ^ dir ^ "\n")
      else
        let
          val treeDir = dir ^ "/tree-construction"
          val tokDir = dir ^ "/tokenizer"
          val hasTree = isDir treeDir
          val hasTok = isDir tokDir
        in
          if not hasTree andalso not hasTok then
            print ("SKIP html5lib: missing tree-construction and tokenizer subdirectories in " ^ dir ^ "\n")
          else
            let
              val totalPass = ref 0
              val totalFail = ref 0
              val failuresRev = ref ([] : string list)

              (* 1. Run tree-construction tests *)
              val () =
                if hasTree then
                  let
                    val datFiles = sortStrings (listFiles (treeDir, ".dat"))
                    val filteredFiles =
                      case !filterRef of
                          NONE => datFiles
                        | SOME flt => List.filter (fn f => String.isSubstring flt f) datFiles
                    fun runFile file =
                      let
                        val tests = parseDatFile file
                        val filteredTests =
                          case !filterRef of
                              NONE => tests
                            | SOME flt => List.filter (fn t => String.isSubstring flt (#file t) orelse String.isSubstring flt (#data t)) tests
                      in
                        List.app (fn t =>
                          case runTreeTest t of
                              (true, _) => totalPass := !totalPass + 1
                            | (false, SOME msg) =>
                                (totalFail := !totalFail + 1;
                                 failuresRev := msg :: !failuresRev)
                            | (false, NONE) =>
                                (totalFail := !totalFail + 1;
                                 failuresRev := ("unknown failure in " ^ #file t ^ "#" ^ Int.toString (#index t)) :: !failuresRev))
                          filteredTests
                      end
                  in
                    List.app runFile filteredFiles
                  end
                else ()

              (* 2. Run tokenizer tests *)
              val () =
                if hasTok then
                  let
                    val testFiles = sortStrings (listFiles (tokDir, ".test"))
                    val filteredFiles =
                      case !filterRef of
                          NONE => testFiles
                        | SOME flt => List.filter (fn f => String.isSubstring flt f) testFiles
                    fun runFile file =
                      let
                        val (p, f, errs) = runTokenizerTestFile file
                      in
                        totalPass := !totalPass + p;
                        totalFail := !totalFail + f;
                        failuresRev := List.revAppend (errs, !failuresRev)
                      end
                  in
                    List.app runFile filteredFiles
                  end
                else ()

              val failures = List.rev (!failuresRev)
              val shown = if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef) else failures
              val () = List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown
              val () =
                if List.length failures > !maxPrintRef then
                  print ("  ... (" ^ Int.toString (List.length failures - !maxPrintRef) ^ " more failures omitted)\n")
                else ()

              val total = !totalPass + !totalFail
              val status = if !totalFail = 0 then "PASS" else "FAIL"
            in
              print (status ^ " html5lib: " ^ Int.toString (!totalPass) ^ " pass, " ^
                     Int.toString (!totalFail) ^ " fail, " ^
                     Int.toString total ^ " total\n");
              if !totalFail = 0 then () else Posix.Process.exit 0w1
            end
        end
    end
end
