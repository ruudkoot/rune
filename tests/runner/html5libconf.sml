(* Pure-SML WHATWG html5lib-tests harness
   executing tree-construction (.dat), tokenizer (.test),
   encoding (.dat), serializer (.test) suites, and differential oracle
   against lib/html (SPEC Section 3 M10, Section 4.3, Milestone T5). *)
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

  fun trimOuterBlankLines (s : string) : string =
    let
      val lines = String.fields (fn c => c = #"\n") s
      fun dropLead [] = []
        | dropLead (l :: ls) = if trim l = "" then dropLead ls else l :: ls
      val leadDropped = dropLead lines
      val revDropped = dropLead (List.rev leadDropped)
    in
      String.concatWith "\n" (List.rev revDropped)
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

  fun listFilesRec (dir : string, ext : string) : string list =
    let
      fun walk (d, acc) =
        let
          val ds = OS.FileSys.openDir d handle OS.SysErr _ => raise Fail ("cannot open dir " ^ d)
          fun loop acc2 =
            case OS.FileSys.readDir ds of
                NONE => acc2
              | SOME "." => loop acc2
              | SOME ".." => loop acc2
              | SOME entry =>
                  let val full = d ^ "/" ^ entry
                  in
                    if isDir full then loop (walk (full, acc2))
                    else if String.isSuffix ext entry then loop (full :: acc2)
                    else loop acc2
                  end
          val res = loop acc handle ex => (OS.FileSys.closeDir ds; raise ex)
          val () = OS.FileSys.closeDir ds
        in
          res
        end
    in
      if isDir dir then walk (dir, []) else []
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

  fun mapi (f : int * 'a -> 'b) (xs : 'a list) : 'b list =
    let
      fun loop (_, []) = []
        | loop (i, y :: ys) = f (i, y) :: loop (i + 1, ys)
    in
      loop (0, xs)
    end

  fun hexVal (c : char) : int option =
    if c >= #"0" andalso c <= #"9" then SOME (Char.ord c - Char.ord #"0")
    else if c >= #"a" andalso c <= #"f" then SOME (Char.ord c - Char.ord #"a" + 10)
    else if c >= #"A" andalso c <= #"F" then SOME (Char.ord c - Char.ord #"A" + 10)
    else NONE

  fun unescapeDoubleEscaped (s : string) : string =
    let
      val n = size s
      fun decodeCp (i : int) : (int * int) option =
        if i + 5 < n andalso String.sub (s, i) = #"\\" andalso String.sub (s, i + 1) = #"u" then
          case (hexVal (String.sub (s, i + 2)), hexVal (String.sub (s, i + 3)),
                hexVal (String.sub (s, i + 4)), hexVal (String.sub (s, i + 5))) of
              (SOME h1, SOME h2, SOME h3, SOME h4) =>
                SOME (h1 * 4096 + h2 * 256 + h3 * 16 + h4, i + 6)
            | _ => NONE
        else NONE

      fun loop (i, accRev) =
        if i >= n then String.concat (List.rev accRev)
        else
          case decodeCp i of
              SOME (cp1, next1) =>
                if cp1 >= 0xD800 andalso cp1 <= 0xDBFF then
                  case decodeCp next1 of
                      SOME (cp2, next2) =>
                        if cp2 >= 0xDC00 andalso cp2 <= 0xDFFF then
                          let
                            val scalar = 0x10000 + (cp1 - 0xD800) * 0x400 + (cp2 - 0xDC00)
                            val enc = (Utf8.encode scalar) handle _ => "\239\191\189"
                          in
                            loop (next2, enc :: accRev)
                          end
                        else
                          loop (next1, "\239\191\189" :: accRev)
                    | NONE =>
                        loop (next1, "\239\191\189" :: accRev)
                else if cp1 >= 0xDC00 andalso cp1 <= 0xDFFF then
                  loop (next1, "\239\191\189" :: accRev)
                else
                  let
                    val enc = (Utf8.encode cp1) handle _ => String.str (String.sub (s, i))
                  in
                    loop (next1, enc :: accRev)
                  end
            | NONE =>
                loop (i + 1, String.str (String.sub (s, i)) :: accRev)
    in
      loop (0, [])
    end

  fun unescJson (doubleEscaped : bool) (v : Json.value) : Json.value =
    if not doubleEscaped then v
    else
      case v of
          Json.String s => Json.String (unescapeDoubleEscaped s)
        | Json.Array arr => Json.Array (List.map (unescJson doubleEscaped) arr)
        | Json.Object kvs => Json.Object (List.map (fn (k, v) => (unescapeDoubleEscaped k, unescJson doubleEscaped v)) kvs)
        | other => other

  (* ---- 1. Tree Construction (.dat files) ---- *)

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
      val actualNorm = trimOuterBlankLines actualTree
      val expectedNorm = trimOuterBlankLines (#expectedTree t)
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

  (* ---- 2. Tokenizer (.test files) ---- *)

  fun compareAttrs (expectedObj : Json.value, actualAttrs : HtmlStream.raw_attr list) : bool =
    case expectedObj of
        Json.Object kvs =>
          let
            val actLen = length actualAttrs
            val expLen = length kvs
          in
            if actLen <> expLen then false
            else
              List.all (fn (k, v) =>
                case v of
                    Json.String vs =>
                      List.exists (fn ({name, value} : HtmlStream.raw_attr) =>
                        name = k andalso value = vs) actualAttrs
                  | _ => false) kvs
          end
      | _ => false

  fun runTokenizerTestFile (filePath : string, checkErrors : bool) : int * int * string list =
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
                val desc = case findField "description" of SOME (Json.String s) => s | _ => "test " ^ Int.toString idx
                val doubleEscaped = case findField "doubleEscaped" of SOME (Json.Bool b) => b | _ => false
                val rawInput = case findField "input" of SOME (Json.String s) => s | _ => ""
                val inputStr = if doubleEscaped then unescapeDoubleEscaped rawInput else rawInput
                val initialStates =
                  case findField "initialStates" of
                      SOME (Json.Array ss) =>
                        List.mapPartial (fn Json.String s => SOME s | _ => NONE) ss
                    | _ => ["Data state"]
                val rawLastStartTag =
                  case findField "lastStartTag" of
                      SOME (Json.String s) => SOME s
                    | _ => NONE
                val lastStartTag =
                  if doubleEscaped then Option.map unescapeDoubleEscaped rawLastStartTag
                  else rawLastStartTag

                val expTokensRaw =
                  case findField "output" of
                      SOME (Json.Array toks) => toks
                    | _ => []
                val expTokens =
                  if doubleEscaped then
                    List.map (unescJson true) expTokensRaw
                  else expTokensRaw

                (* Filter out non-token error strings unless checkErrors *)
                val expTokensFiltered =
                  List.filter (fn Json.Array _ => true | _ => false) expTokens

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
                    val rawEmitted = drain []

                    (* Coalesce adjacent character tokens and drop EOF *)
                    fun coalesce ([], curChars, accRev) =
                          let
                            val accRev' =
                              if null curChars then accRev
                              else HtmlStream.Characters (String.concat (List.rev curChars)) :: accRev
                          in
                            List.rev accRev'
                          end
                      | coalesce (tok :: rest, curChars, accRev) =
                          case tok of
                              HtmlStream.Characters s =>
                                coalesce (rest, s :: curChars, accRev)
                            | HtmlStream.Eof =>
                                coalesce (rest, curChars, accRev)
                            | other =>
                                let
                                  val accRev' =
                                    if null curChars then accRev
                                    else HtmlStream.Characters (String.concat (List.rev curChars)) :: accRev
                                in
                                  coalesce (rest, [], other :: accRev')
                                end
                    val actualTokens = coalesce (rawEmitted, [], [])

                    fun matchOne (actTok : HtmlStream.token, expVal : Json.value) : bool =
                      case (actTok, expVal) of
                          (HtmlStream.Doctype {name, publicId, systemId, forceQuirks},
                           Json.Array (Json.String "DOCTYPE" :: expN :: expP :: expS :: expC :: _)) =>
                            let
                              val nMatch = case (name, expN) of
                                               (SOME s, Json.String es) => s = es
                                             | (NONE, Json.Null) => true
                                             | _ => false
                              val pMatch = case (publicId, expP) of
                                               (SOME s, Json.String es) => s = es
                                             | (NONE, Json.Null) => true
                                             | _ => false
                              val sMatch = case (systemId, expS) of
                                               (SOME s, Json.String es) => s = es
                                             | (NONE, Json.Null) => true
                                             | _ => false
                              val cMatch = case expC of
                                               Json.Bool b => (not forceQuirks) = b
                                             | _ => true
                            in
                              nMatch andalso pMatch andalso sMatch andalso cMatch
                            end
                        | (HtmlStream.StartTag {name, attributes, selfClosing},
                           Json.Array [Json.String "StartTag", Json.String expName, expAttrs]) =>
                            name = expName andalso (not selfClosing) andalso compareAttrs (expAttrs, attributes)
                        | (HtmlStream.StartTag {name, attributes, selfClosing},
                           Json.Array [Json.String "StartTag", Json.String expName, expAttrs, Json.Bool expSc]) =>
                            name = expName andalso (selfClosing = expSc) andalso compareAttrs (expAttrs, attributes)
                        | (HtmlStream.EndTag {name, ...},
                           Json.Array [Json.String "EndTag", Json.String expName]) =>
                            name = expName
                        | (HtmlStream.Comment data,
                           Json.Array [Json.String "Comment", Json.String expData]) =>
                            data = expData
                        | (HtmlStream.ProcessingInstruction {target, data},
                           Json.Array [Json.String "ProcessingInstruction", Json.String expTarget, Json.String expData]) =>
                            target = expTarget andalso data = expData
                        | (HtmlStream.Characters data,
                           Json.Array [Json.String "Character", Json.String expData]) =>
                            data = expData
                        | _ => false

                    fun matchAll ([], []) = true
                      | matchAll (a :: restA, e :: restE) =
                          if matchOne (a, e) then matchAll (restA, restE)
                          else false
                      | matchAll _ = false

                    val ok = matchAll (actualTokens, expTokensFiltered)
                  in
                    if ok then
                      passN := !passN + 1
                    else
                      (failN := !failN + 1;
                       failuresRev := ("tokenizer mismatch in " ^ fileName ^ "#" ^ Int.toString idx ^
                                       " [" ^ stName ^ "] (" ^ desc ^ ")\nInput: " ^ inputStr ^
                                       "\nExpected tokens: " ^ Json.encode (Json.Array expTokensFiltered) ^
                                       "\nActual tokens count: " ^ Int.toString (length actualTokens)) :: !failuresRev)
                  end
                  handle ex =>
                    (failN := !failN + 1;
                     failuresRev := ("tokenizer exception in " ^ fileName ^ "#" ^ Int.toString idx ^ " [" ^ stName ^ "]: " ^ General.exnMessage ex) :: !failuresRev)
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

  (* ---- 3. Encoding (.dat files) ---- *)

  fun parseDataBytes (s : string) : Word8Vector.vector =
    let
      val n = size s
      fun loop (i, accRev) =
        if i >= n then Word8Vector.fromList (List.rev accRev)
        else if i + 3 < n andalso String.sub (s, i) = #"\\" andalso String.sub (s, i + 1) = #"x" then
          case (hexVal (String.sub (s, i + 2)), hexVal (String.sub (s, i + 3))) of
              (SOME h1, SOME h2) =>
                loop (i + 4, Word8.fromInt (h1 * 16 + h2) :: accRev)
            | _ =>
                loop (i + 1, Word8.fromInt (Char.ord (String.sub (s, i))) :: accRev)
        else
          loop (i + 1, Word8.fromInt (Char.ord (String.sub (s, i))) :: accRev)
    in
      loop (0, [])
    end

  type encoding_test = {
    file : string,
    index : int,
    data : Word8Vector.vector,
    expectedEncoding : string
  }

  fun parseEncodingDatFile (filePath : string) : encoding_test list =
    let
      val content = readTextFile filePath
      val allLines = String.fields (fn c => c = #"\n") content
      val fileName = OS.Path.file filePath

      fun collect (lines : string list, idx : int, acc : encoding_test list) : encoding_test list =
        case lines of
            [] => List.rev acc
          | line :: rest =>
              if line = "#data" then
                parseOne (rest, idx, acc)
              else
                collect (rest, idx, acc)

      and parseOne (lines : string list, idx : int, acc : encoding_test list) : encoding_test list =
        let
          fun gatherData ([], dLines) = (List.rev dLines, [], NONE)
            | gatherData (l :: ls, dLines) =
                if String.isPrefix "#" l then (List.rev dLines, ls, SOME l)
                else gatherData (ls, l :: dLines)

          val (dataLines, rest1, nextTagOpt) = gatherData (lines, [])
          val dataBytes = parseDataBytes (String.concatWith "\n" dataLines)

          fun parseSections (ls, tagOpt, expEncOpt) =
            case tagOpt of
                NONE =>
                  let
                    val test : encoding_test = {
                      file = fileName,
                      index = idx,
                      data = dataBytes,
                      expectedEncoding = Option.getOpt (expEncOpt, "utf-8")
                    }
                  in
                    collect (ls, idx + 1, test :: acc)
                  end
              | SOME "#data" =>
                  let
                    val test : encoding_test = {
                      file = fileName,
                      index = idx,
                      data = dataBytes,
                      expectedEncoding = Option.getOpt (expEncOpt, "utf-8")
                    }
                  in
                    parseOne (ls, idx + 1, test :: acc)
                  end
              | SOME "#encoding" =>
                  let
                    val (encVal, rest2, nextT) =
                      case ls of
                          e :: rest =>
                            (trim e, rest,
                             if null rest then NONE else SOME (List.hd rest))
                        | [] => ("", [], NONE)
                  in
                    parseSections (rest2, nextT, SOME encVal)
                  end
              | SOME _ =>
                  let
                    fun skipSec ([], accS) = (List.rev accS, [], NONE)
                      | skipSec (l :: rest, accS) =
                          if String.isPrefix "#" l then (List.rev accS, rest, SOME l)
                          else skipSec (rest, l :: accS)
                    val (_, rest2, nextT) = skipSec (ls, [])
                  in
                    parseSections (rest2, nextT, expEncOpt)
                  end
        in
          parseSections (rest1, nextTagOpt, NONE)
        end
    in
      collect (allLines, 1, [])
    end

  fun runEncodingTest (t : encoding_test, isExternal : bool) : bool * string option =
    let
      (* The encoding tests hold the encoding sniffing algorithm (13.2.3.2),
         so a late <meta> must not re-parse (13.2.3.4) here, in the in-tree
         fixtures, which use Rune's UTF-8 default. The external corpus assumes
         a windows-1252 default ("you may have to set your defaults
         appropriately", encoding/tests1.dat). *)
      val cfg =
        if isExternal then
          (* the corpus's expectations are the encoding after the whole parse,
             including the restart on a late <meta> (13.2.3.4) *)
          HtmlConfig.withFallbackEncoding WhatwgEncoding.Windows1252 HtmlConfig.default
        else HtmlConfig.withAllowMetaEncodingChange false HtmlConfig.default
      val res = Html.parseBytes cfg (#data t)
      val actualEnc = #encoding res
      val actualName = String.map Char.toLower (WhatwgEncoding.name actualEnc)
      val expName = String.map Char.toLower (trim (#expectedEncoding t))
      val matches =
        case WhatwgEncoding.fromLabel expName of
            SOME expEnc => (actualEnc = expEnc)
          | NONE => (actualName = expName)
    in
      if matches then
        (true, NONE)
      else
        (false, SOME ("encoding mismatch in " ^ #file t ^ "#" ^ Int.toString (#index t) ^
                      ": expected " ^ #expectedEncoding t ^ ", actual " ^ WhatwgEncoding.name actualEnc))
    end
    handle ex =>
      (false, SOME ("encoding exception in " ^ #file t ^ "#" ^ Int.toString (#index t) ^ ": " ^ General.exnMessage ex))

  (* ---- 4. Serializer (.test files) ---- *)

  val voidTags = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"]
  fun isVoidTag (tag : string) : bool =
    List.exists (fn v => v = tag) voidTags

  fun jsonAttrsToPairs (Json.Object kvs) =
        List.map (fn (k, Json.String v) => (k, v) | (k, _) => (k, "")) kvs
    | jsonAttrsToPairs _ = []

  fun tokensToEvents (tokens : Json.value list) : HtmlStream.write_event list =
    let
      fun loop ([], inRaw, accRev) = List.rev accRev
        | loop (t :: rest, inRaw, accRev) =
            case t of
                Json.Array (Json.String "Doctype" :: Json.String name :: _) =>
                  loop (rest, inRaw, HtmlStream.WriteDoctype {name = SOME name, publicId = NONE, systemId = NONE} :: accRev)
              | Json.Array (Json.String "Doctype" :: _) =>
                  loop (rest, inRaw, HtmlStream.WriteDoctype {name = SOME "html", publicId = NONE, systemId = NONE} :: accRev)
              | Json.Array (Json.String "StartTag" :: Json.String name :: attrs :: _) =>
                  let
                    val p = jsonAttrsToPairs attrs
                    val isR = (name = "script" orelse name = "style")
                  in
                    if isVoidTag name then
                      loop (rest, inRaw, HtmlStream.WriteVoidTag {name = name, attributes = p} :: accRev)
                    else
                      loop (rest, isR, HtmlStream.WriteStartTag {name = name, attributes = p} :: accRev)
                  end
              | Json.Array (Json.String "EmptyTag" :: Json.String name :: attrs :: _) =>
                  let val p = jsonAttrsToPairs attrs
                  in loop (rest, inRaw, HtmlStream.WriteVoidTag {name = name, attributes = p} :: accRev) end
              | Json.Array [Json.String "EndTag", Json.String name] =>
                  if isVoidTag name then loop (rest, inRaw, accRev)
                  else loop (rest, false, HtmlStream.WriteEndTag name :: accRev)
              | Json.Array [Json.String "Characters", Json.String s] =>
                  if inRaw then loop (rest, inRaw, HtmlStream.WriteRawText s :: accRev)
                  else loop (rest, inRaw, HtmlStream.WriteText s :: accRev)
              | Json.Array [Json.String "Comment", Json.String s] =>
                  loop (rest, inRaw, HtmlStream.WriteComment s :: accRev)
              | Json.Array [Json.String "ProcessingInstruction", Json.String t, Json.String d] =>
                  loop (rest, inRaw, HtmlStream.WriteProcessingInstruction {target = t, data = d} :: accRev)
              | _ => loop (rest, inRaw, accRev)
    in
      loop (tokens, false, [])
    end

  fun serializeEvents (events : HtmlStream.write_event list) : string =
    let
      val buf = ref ([] : string list)
      val w = HtmlStream.writerToSink HtmlStream.defaultWriteOptions (fn s => buf := s :: !buf)
      val () = List.app (fn ev => HtmlStream.writeEvent (w, ev)) events
      val () = HtmlStream.finishWriter w
    in
      String.concat (List.rev (!buf))
    end

  fun runSerializerTestFile (filePath : string) : int * int * string list =
    let
      val content = readTextFile filePath
      val jsonVal = Json.decode content handle _ => Json.Null
      val fileName = OS.Path.file filePath
      val passN = ref 0
      val failN = ref 0
      val failuresRev = ref ([] : string list)

      val () =
        case jsonVal of
            Json.Object kvs =>
              (case List.find (fn (k, _) => k = "tests") kvs of
                   SOME (_, Json.Array tests) =>
                     let
                       fun appTest (idx, testVal) =
                         case testVal of
                             Json.Object tkvs =>
                               let
                                 fun findFld k = case List.find (fn (name, _) => name = k) tkvs of SOME (_, v) => SOME v | NONE => NONE
                                 val desc = case findFld "description" of SOME (Json.String s) => s | _ => "test " ^ Int.toString idx
                                 val inputToks = case findFld "input" of SOME (Json.Array ts) => ts | _ => []
                                 val expectedStrs = case findFld "expected" of
                                                        SOME (Json.Array es) => List.mapPartial (fn Json.String s => SOME s | _ => NONE) es
                                                      | SOME (Json.String s) => [s]
                                                      | _ => []
                                 val evs = tokensToEvents inputToks
                                 val actual = serializeEvents evs handle ex => "SERIALIZER_EXN: " ^ General.exnMessage ex
                                 val matches = List.exists (fn exp => exp = actual) expectedStrs
                               in
                                 if matches then
                                   passN := !passN + 1
                                 else
                                   (failN := !failN + 1;
                                    failuresRev := ("serializer mismatch in " ^ fileName ^ "#" ^ Int.toString idx ^ " (" ^ desc ^ ")" ^
                                                    "\nExpected one of: " ^ String.concatWith " | " expectedStrs ^
                                                    "\nActual: " ^ actual) :: !failuresRev)
                               end
                           | _ => ()
                       fun loop ([], _) = ()
                         | loop (t :: ts, i) = (appTest (i, t); loop (ts, i + 1))
                     in
                       loop (tests, 1)
                     end
                 | _ => ())
          | _ => ()
    in
      (!passN, !failN, List.rev (!failuresRev))
    end

  (* ---- 5. Python Differential Oracle Runner ---- *)

  val oraclePyScript =
    "import sys, json, xml.dom.minidom, html5lib\n" ^
    "import html5lib._tokenizer as tok\n" ^
    "import html5lib._inputstream as inp\n" ^
    "\n" ^
    "def dump_dom_node(node, depth):\n" ^
    "    lines = []\n" ^
    "    indent = \"| \" + \"  \" * depth\n" ^
    "    if node.nodeType == xml.dom.minidom.Node.DOCUMENT_TYPE_NODE:\n" ^
    "        name = node.name or \"\"\n" ^
    "        pub = node.publicId\n" ^
    "        sys = node.systemId\n" ^
    "        if pub is None and sys is None:\n" ^
    "            s = \"<!DOCTYPE \" + name + \">\"\n" ^
    "        elif pub is not None and sys is not None:\n" ^
    "            s = \"<!DOCTYPE \" + name + \" \\\"\" + pub + \"\\\" \\\"\" + sys + \"\\\">\"\n" ^
    "        elif pub is not None:\n" ^
    "            s = \"<!DOCTYPE \" + name + \" \\\"\" + pub + \"\\\" \\\"\\\">\"\n" ^
    "        else:\n" ^
    "            s = \"<!DOCTYPE \" + name + \" \\\"\\\" \\\"\" + sys + \"\\\">\"\n" ^
    "        lines.append(indent + s)\n" ^
    "    elif node.nodeType == xml.dom.minidom.Node.COMMENT_NODE:\n" ^
    "        lines.append(indent + \"<!-- \" + node.data + \" -->\")\n" ^
    "    elif node.nodeType == xml.dom.minidom.Node.TEXT_NODE:\n" ^
    "        lines.append(indent + \"\\\"\" + node.data + \"\\\"\")\n" ^
    "    elif node.nodeType == xml.dom.minidom.Node.ELEMENT_NODE:\n" ^
    "        ns = node.namespaceURI\n" ^
    "        tag = node.tagName\n" ^
    "        if ns == \"http://www.w3.org/2000/svg\":\n" ^
    "            tag_str = \"<svg \" + tag + \">\"\n" ^
    "        elif ns == \"http://www.w3.org/1998/Math/MathML\":\n" ^
    "            tag_str = \"<math \" + tag + \">\"\n" ^
    "        else:\n" ^
    "            tag_str = \"<\" + tag + \">\"\n" ^
    "        lines.append(indent + tag_str)\n" ^
    "        attr_indent = \"| \" + \"  \" * (depth + 1)\n" ^
    "        attrs = []\n" ^
    "        if node.hasAttributes():\n" ^
    "            for i in range(node.attributes.length):\n" ^
    "                attr = node.attributes.item(i)\n" ^
    "                ans = attr.namespaceURI\n" ^
    "                aname = attr.localName or attr.name\n" ^
    "                if ans == \"http://www.w3.org/1999/xlink\":\n" ^
    "                    qname = \"xlink \" + aname\n" ^
    "                elif ans == \"http://www.w3.org/XML/1998/namespace\":\n" ^
    "                    qname = \"xml \" + aname\n" ^
    "                elif ans == \"http://www.w3.org/2000/xmlns/\":\n" ^
    "                    if attr.prefix:\n" ^
    "                        qname = \"xmlns \" + aname\n" ^
    "                    else:\n" ^
    "                        qname = \"xmlns\"\n" ^
    "                else:\n" ^
    "                    qname = attr.name\n" ^
    "                attrs.append(attr_indent + qname + \"=\\\"\" + attr.value + \"\\\"\")\n" ^
    "        attrs.sort()\n" ^
    "        lines.extend(attrs)\n" ^
    "    children = []\n" ^
    "    for c in node.childNodes:\n" ^
    "        if c.nodeType == xml.dom.minidom.Node.TEXT_NODE:\n" ^
    "            if children and children[-1].nodeType == xml.dom.minidom.Node.TEXT_NODE:\n" ^
    "                children[-1].data += c.data\n" ^
    "                continue\n" ^
    "        children.append(c)\n" ^
    "    for c in children:\n" ^
    "        child_depth = depth if node.nodeType == xml.dom.minidom.Node.DOCUMENT_NODE else depth + 1\n" ^
    "        lines.extend(dump_dom_node(c, child_depth))\n" ^
    "    return lines\n" ^
    "\n" ^
    "def format_tree(doc):\n" ^
    "    lines = dump_dom_node(doc, depth=0)\n" ^
    "    return chr(10).join(lines) + (chr(10) if lines else \"\")\n" ^
    "\n" ^
    "def format_frag(frag):\n" ^
    "    lines = []\n" ^
    "    children = []\n" ^
    "    for c in frag.childNodes:\n" ^
    "        if c.nodeType == xml.dom.minidom.Node.TEXT_NODE:\n" ^
    "            if children and children[-1].nodeType == xml.dom.minidom.Node.TEXT_NODE:\n" ^
    "                children[-1].data += c.data\n" ^
    "                continue\n" ^
    "        children.append(c)\n" ^
    "    for c in children:\n" ^
    "        lines.extend(dump_dom_node(c, depth=0))\n" ^
    "    return chr(10).join(lines) + (chr(10) if lines else \"\")\n" ^
    "\n" ^
    "def normalize_tokens(t):\n" ^
    "    norm = []\n" ^
    "    curr_char = []\n" ^
    "    def flush_chars():\n" ^
    "        if curr_char:\n" ^
    "            norm.append([\"Character\", \"\".join(curr_char)])\n" ^
    "            curr_char.clear()\n" ^
    "    for x in t:\n" ^
    "        ttype = x[\"type\"]\n" ^
    "        if ttype in (1, 2):\n" ^
    "            curr_char.append(x[\"data\"])\n" ^
    "        elif ttype == 7:\n" ^
    "            continue\n" ^
    "        else:\n" ^
    "            flush_chars()\n" ^
    "            if ttype == 0:\n" ^
    "                dname = x.get(\"name\") if x.get(\"name\") else None\n" ^
    "                norm.append([\"DOCTYPE\", dname, x.get(\"publicId\"), x.get(\"systemId\"), bool(x.get(\"correct\", True))])\n" ^
    "            elif ttype == 3:\n" ^
    "                raw_attrs = x.get(\"data\", {})\n" ^
    "                if isinstance(raw_attrs, dict):\n" ^
    "                    attrs = sorted([[k, v] for k, v in raw_attrs.items()])\n" ^
    "                elif isinstance(raw_attrs, (list, tuple)):\n" ^
    "                    attrs = sorted([[k, v] for k, v in raw_attrs])\n" ^
    "                else:\n" ^
    "                    attrs = []\n" ^
    "                norm.append([\"StartTag\", x[\"name\"], attrs, bool(x.get(\"selfClosing\", False))])\n" ^
    "            elif ttype == 4:\n" ^
    "                norm.append([\"EndTag\", x[\"name\"]])\n" ^
    "            elif ttype == 6:\n" ^
    "                norm.append([\"Comment\", x[\"data\"]])\n" ^
    "    flush_chars()\n" ^
    "    return norm\n" ^
    "\n" ^
    "def main():\n" ^
    "    if len(sys.argv) < 3:\n" ^
    "        sys.exit(1)\n" ^
    "    manifest = json.load(open(sys.argv[1], \"r\", encoding=\"utf-8\"))\n" ^
    "    parser = html5lib.HTMLParser(tree=html5lib.getTreeBuilder(\"dom\"))\n" ^
    "    results = []\n" ^
    "    for c in manifest.get(\"cases\", []):\n" ^
    "        cid = c[\"id\"]\n" ^
    "        surf = c[\"surface\"]\n" ^
    "        try:\n" ^
    "            if surf == \"tree\":\n" ^
    "                doc = parser.parse(c[\"input\"], scripting=c.get(\"scripting\", False))\n" ^
    "                results.append({\"id\": cid, \"surface\": surf, \"tree\": format_tree(doc), \"quirks\": parser.compatMode})\n" ^
    "            elif surf == \"fragment\":\n" ^
    "                frag = parser.parseFragment(c[\"input\"], container=c.get(\"container\", \"div\"), scripting=c.get(\"scripting\", False))\n" ^
    "                results.append({\"id\": cid, \"surface\": surf, \"tree\": format_frag(frag)})\n" ^
    "            elif surf == \"tokenizer\":\n" ^
    "                t = tok.HTMLTokenizer(c[\"input\"])\n" ^
    "                st_map = {\n" ^
    "                    \"Data state\": t.dataState,\n" ^
    "                    \"RCDATA state\": t.rcdataState,\n" ^
    "                    \"RAWTEXT state\": t.rawtextState,\n" ^
    "                    \"Script data state\": t.scriptDataState,\n" ^
    "                    \"PLAINTEXT state\": t.plaintextState\n" ^
    "                }\n" ^
    "                init_st = c.get(\"initialState\", \"Data state\")\n" ^
    "                if init_st in st_map:\n" ^
    "                    t.state = st_map[init_st]\n" ^
    "                lst = c.get(\"lastStartTag\")\n" ^
    "                if lst:\n" ^
    "                    t.currentToken = {\"type\": 3, \"name\": lst, \"data\": {}}\n" ^
    "                results.append({\"id\": cid, \"surface\": surf, \"tokens\": normalize_tokens(t)})\n" ^
    "            elif surf == \"sniff\":\n" ^
    "                raw_bytes = bytes.fromhex(c[\"bytesHex\"])\n" ^
    "                p2 = html5lib.HTMLParser(tree=html5lib.getTreeBuilder(\"dom\"))\n" ^
    "                p2.parse(raw_bytes, useChardet=False)\n" ^
    "                enc_name = p2.documentEncoding.upper() if p2.documentEncoding else \"UTF-8\"\n" ^
    "                results.append({\"id\": cid, \"surface\": surf, \"encoding\": enc_name})\n" ^
    "        except Exception as ex:\n" ^
    "            results.append({\"id\": cid, \"surface\": surf, \"error\": str(ex)})\n" ^
    "    json.dump({\"results\": results}, open(sys.argv[2], \"w\", encoding=\"utf-8\"))\n" ^
    "\n" ^
    "if __name__ == \"__main__\":\n" ^
    "    main()\n"

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun hasPython3AndHtml5lib () : bool =
    if not (isExec "/usr/bin/python3") then false
    else
      let
        val st = OS.Process.system "/usr/bin/python3 -c 'import html5lib' >/dev/null 2>&1"
      in
        OS.Process.isSuccess st
      end
      handle _ => false

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  datatype test_case =
      CaseTree of { id : string, input : string, scripting : bool }
    | CaseFrag of { id : string, container : string, input : string, scripting : bool }
    | CaseTok of { id : string, initialState : string, lastStartTag : string option, input : string }
    | CaseSniff of { id : string, bytes : Word8Vector.vector }

  fun hexEncodeBytes (bv : Word8Vector.vector) : string =
    let
      val hex = "0123456789abcdef"
      val n = Word8Vector.length bv
      fun loop (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let val b = Word8.toInt (Word8Vector.sub (bv, i))
          in loop (i + 1, String.sub (hex, b mod 16) :: String.sub (hex, b div 16) :: acc) end
    in loop (0, []) end

  fun caseToManifestJson (c : test_case) : Json.value =
    case c of
        CaseTree {id, input, scripting} =>
          Json.Object [
            ("id", Json.String id),
            ("surface", Json.String "tree"),
            ("input", Json.String input),
            ("scripting", Json.Bool scripting)
          ]
      | CaseFrag {id, container, input, scripting} =>
          Json.Object [
            ("id", Json.String id),
            ("surface", Json.String "fragment"),
            ("container", Json.String container),
            ("input", Json.String input),
            ("scripting", Json.Bool scripting)
          ]
      | CaseTok {id, initialState, lastStartTag, input} =>
          Json.Object [
            ("id", Json.String id),
            ("surface", Json.String "tokenizer"),
            ("initialState", Json.String initialState),
            ("lastStartTag", case lastStartTag of SOME s => Json.String s | NONE => Json.Null),
            ("input", Json.String input)
          ]
      | CaseSniff {id, bytes} =>
          Json.Object [
            ("id", Json.String id),
            ("surface", Json.String "sniff"),
            ("bytesHex", Json.String (hexEncodeBytes bytes))
          ]

  (* Fuzzer helper pools *)
  val tagPool = Vector.fromList [
    "p", "div", "span", "b", "i", "u", "s", "small", "strong", "em",
    "h1", "h2", "h3", "ul", "ol", "li", "dl", "dt", "dd", "table",
    "thead", "tbody", "tfoot", "tr", "td", "th", "caption", "colgroup", "col",
    "select", "optgroup", "option", "form", "input", "button", "textarea",
    "pre", "blockquote", "hr", "br", "a", "img",
    (* foreign content (docs/plans/lib/html-tokenizer.md, F7) *)
    "svg", "math", "title", "style", "foreignObject", "annotation-xml", "mi",
    "desc", "clipPath", "font", "path"
  ]

  val containerPool = Vector.fromList [
    "body", "div", "p", "ul", "table", "tbody", "tr", "td",
    "select", "title", "textarea", "style", "noscript", "plaintext"
  ]

  val attrPool = Vector.fromList [
    "class", "id", "title", "data-x", "lang", "dir", "tabindex", "hidden",
    "viewBox", "xlink:href", "definitionURL", "color", "encoding"
  ]

  val valPool = Vector.fromList [
    "a", "test", "main", "bold", "123", "v_1", "item-row", "text/html"
  ]

  val textPool = Vector.fromList [
    "Hello", "world", "foo &amp; bar", "1 < 2", "x &gt; y",
    "text with \"quotes\"", "line 1\nline 2", "  spaces  ",
    "&copy; 2026", "&#x20AC; euro", "<!-- comment -->", "",
    "<![CDATA[x<y]]>"
  ]

  val statePool = Vector.fromList [
    "Data state", "RCDATA state", "RAWTEXT state", "Script data state", "PLAINTEXT state"
  ]

  val encPool = Vector.fromList [
    "utf-8", "windows-1252", "shift_jis", "gbk", "gb18030", "big5",
    "euc-jp", "euc-kr", "iso-8859-2", "iso-8859-7", "koi8-r"
  ]

  fun pick (v : 'a vector, g : Random.gen) : 'a * Random.gen =
    let
      val n = Vector.length v
      val (idx, g') = Random.int (0, n - 1) g
    in
      (Vector.sub (v, idx), g')
    end

  fun genFuzzMarkup (g : Random.gen, depth : int) : string * Random.gen =
    if depth <= 0 then
      pick (textPool, g)
    else
      let
        val (k, g1) = Random.int (0, 3) g
      in
        case k of
            0 => (* Text *)
              pick (textPool, g1)
          | 1 => (* Element with children *)
              let
                val (tag, g2) = pick (tagPool, g1)
                val (attrName, g3) = pick (attrPool, g2)
                val (attrVal, g4) = pick (valPool, g3)
                val (child1, g5) = genFuzzMarkup (g4, depth - 1)
                val (child2, g6) = genFuzzMarkup (g5, depth - 1)
              in
                ("<" ^ tag ^ " " ^ attrName ^ "=\"" ^ attrVal ^ "\">" ^ child1 ^ child2 ^ "</" ^ tag ^ ">", g6)
              end
          | 2 => (* Comment *)
              let
                val (txt, g2) = pick (textPool, g1)
              in
                ("<!-- " ^ txt ^ " -->", g2)
              end
          | _ => (* Void or self-closing or unclosed *)
              let
                val (tag, g2) = pick (tagPool, g1)
                val (txt, g3) = pick (textPool, g2)
              in
                ("<" ^ tag ^ ">" ^ txt, g3)
              end
      end

  fun generateDifferentialCases (fuzzN : int, seedWord : Word.word) : test_case list =
    let
      val g0 = Random.fromSeed (Word64.fromLargeWord (Word.toLargeWord seedWord))

      (* Curated Cases *)
      val treeCuratedInputs = [
        "<!DOCTYPE html><html><head></head><body><p>hello</p></body></html>",
        "<!DOCTYPE html SYSTEM \"about:legacy-compat\"><html><body>test</body></html>",
        "<!DOCTYPE html PUBLIC \"-//W3C//DTD HTML 4.01 Transitional//EN\"><html><body>quirks</body></html>",
        "<b><p>x</b>y</p>",
        "<b><a href=\"#\">foo</b>bar</a>",
        "<a><div><span>foo</a>bar</span></div>",
        "<table>foo<tr><td>bar</td></tr></table>",
        "<table><tr><td>1</td></tr>foo</table>",
        "<table><tbody><tr><td>A</td></tr><tr><td>B</td></tr></tbody></table>",
        "<svg viewBox=\"0 0 10 10\"><path d=\"M0 0\"/></svg>",
        "<svg><foreignObject><div>HTML inside SVG</div></foreignObject></svg>",
        "<math definitionURL=\"http://example.com\"><mi>x</mi></math>",
        "<template><div>template content</div></template>",
        "<head><noscript><meta charset=\"utf-8\"></noscript></head>",
        "<noscript><p>scripting test</p></noscript>",
        "<select><option>1<option>2</select>",
        "<table><select><option>cell</select></table>",
        "<plaintext>hello <world>",
        "<pre>\nleading newline stripped</pre>",
        "<textarea>\nleading newline stripped</textarea>",
        "<html id=\"h1\"><html id=\"h2\" class=\"root\"><body id=\"b1\"><body id=\"b2\">test</body>",
        "<!DOCTYPE html><frameset rows=\"*\" cols=\"*\"><frame src=\"a.html\"><noframes>test</noframes></frameset>",
        "<listing>formatted text</listing>",
        "<xmp>raw text <tags> &amp; entities</xmp>",
        "<table><tr><td>1<td>2<tr><td>3<td>4</table>",
        "<div><span>a<div>b</span>c</div>",
        "<b>1<p>2<b>3<p>4</b>5</p>6</p>7",
        "<p><table><tr><td>foo</table>bar",
        "<p><ul><li>one<li>two</ul>three",
        "<form><p><input><form><input></form></p></form>"
      ]

      val treeCurated =
        List.concat (mapi (fn (i, inp) =>
          [CaseTree {id = "tree_cur_off_" ^ Int.toString i, input = inp, scripting = false},
           CaseTree {id = "tree_cur_on_" ^ Int.toString i, input = inp, scripting = true}]
        ) treeCuratedInputs)

      val fragContainers = [
        "body", "div", "p", "ul", "table", "tbody", "tr", "td",
        "select", "title", "textarea", "style", "noscript", "plaintext"
      ]

      val fragCuratedInputs = [
        "hello world",
        "<div>inner div</div>",
        "<p>paragraph 1</p><p>paragraph 2</p>",
        "<tr><td>cell 1</td><td>cell 2</td></tr>",
        "<td>standalone cell</td>",
        "<option value=\"1\">one</option><option value=\"2\">two</option>",
        "<b>bold <i>italic</i></b>",
        "<!-- fragment comment -->",
        "<script>var x = 1;</script>",
        "plain text with <brackets> & entities;"
      ]

      val fragCurated =
        List.concat (mapi (fn (ci, container) =>
          mapi (fn (ii, inp) =>
            CaseFrag {
              id = "frag_cur_" ^ container ^ "_" ^ Int.toString ii,
              container = container,
              input = inp,
              scripting = false
            }
          ) fragCuratedInputs
        ) fragContainers)

      val tokCuratedInputs = [
        ("Data state", NONE, "<div class=\"main\" id=\"d1\">hello &amp; world<!-- c --></div>"),
        ("Data state", NONE, "<img src=\"foo.png\" alt=\"bar\" />"),
        ("Data state", NONE, "<!DOCTYPE html>"),
        ("Data state", NONE, "<!DOCTYPE html PUBLIC \"-//W3C//DTD HTML 4.01//EN\" \"http://www.w3.org/TR/html4/strict.dtd\">"),
        ("Data state", NONE, "<!DOCTYPE>"),
        ("Data state", NONE, "<!-- simple comment -->"),
        ("Data state", NONE, "<a href='single' title=\"double\" disabled>link</a>"),
        ("Data state", NONE, "&quot; &amp; &lt; &gt; &#65; &#x42;"),
        ("RCDATA state", SOME "title", "hello &amp; <world> &lt; </title>"),
        ("RCDATA state", SOME "textarea", "var x = 1 < 2; </textarea>"),
        ("RAWTEXT state", SOME "style", "body > div { color: red; } </style>"),
        ("RAWTEXT state", SOME "script", "function() { return 1 < 2; } </script>"),
        ("Script data state", SOME "script", "var s = \"</script\"; </script>"),
        ("Script data state", SOME "script", "<!-- var x = 1; --> </script>"),
        ("PLAINTEXT state", NONE, "hello <div class=\"test\">world <!-- not a comment -->")
      ]

      val tokCurated =
        mapi (fn (i, (st, lst, inp)) =>
          CaseTok {
            id = "tok_cur_" ^ Int.toString i,
            initialState = st,
            lastStartTag = lst,
            input = inp
          }
        ) tokCuratedInputs

      val sniffCuratedInputs = [
        Word8Vector.fromList [0wxEF, 0wxBB, 0wxBF, 0wx3C, 0wx68, 0wx74, 0wx6D, 0wx6C, 0wx3E],
        Word8Vector.fromList [0wxFF, 0wxFE, 0wx3C, 0wx00, 0wx68, 0wx00, 0wx74, 0wx00],
        Word8Vector.fromList [0wxFE, 0wxFF, 0wx00, 0wx3C, 0wx00, 0wx68, 0wx00, 0wx74],
        Byte.stringToBytes "<meta charset=\"utf-8\">",
        Byte.stringToBytes "<meta charset='windows-1252'>",
        Byte.stringToBytes "<meta charset=shift_jis>",
        Byte.stringToBytes "<meta charset=\"GBK\">",
        Byte.stringToBytes "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=big5\">",
        Byte.stringToBytes "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=euc-jp\">",
        Byte.stringToBytes "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=iso-2022-jp\">",
        Byte.stringToBytes "<!-- <meta charset=\"utf-8\"> --><meta charset=\"windows-1251\">",
        Byte.stringToBytes "<meta charset=\"utf-16\">",
        Byte.stringToBytes "<meta charset=\"x-user-defined\">",
        Byte.stringToBytes "<meta charset=\"replacement\">",
        (* late <meta>: the parse restarts in the encoding it names (13.2.3.4) *)
        Word8Vector.concat [Byte.stringToBytes "<title>", Word8Vector.fromList [0wxE9],
                            Byte.stringToBytes ("</title>" ^ CharVector.tabulate (1100, fn _ => #" ")
                                                ^ "<meta charset=\"windows-1251\">")],
        Byte.stringToBytes (CharVector.tabulate (1100, fn _ => #" ")
                            ^ "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=koi8-r\">"),
        Byte.stringToBytes (CharVector.tabulate (1100, fn _ => #" ") ^ "<meta charset=\"utf-16\">")
      ]

      val sniffCurated =
        mapi (fn (i, bv) =>
          CaseSniff {
            id = "sniff_cur_" ^ Int.toString i,
            bytes = bv
          }
        ) sniffCuratedInputs

      (* Fuzzed Cases *)
      val treeFuzzBudget = Int.max (10, fuzzN div 2)
      fun genTreeFuzz (0, _, acc) = acc
        | genTreeFuzz (n, g, acc) =
            let
              val (inp, g1) = genFuzzMarkup (g, 3)
              val (sc, g2) = Random.bool g1
              val (hasDoc, g3) = Random.bool g2
              val fullInp = if hasDoc then "<!DOCTYPE html>" ^ inp else inp
              val item = CaseTree {
                id = "tree_fuzz_" ^ Int.toString n,
                input = fullInp,
                scripting = sc
              }
            in
              genTreeFuzz (n - 1, g3, item :: acc)
            end
      val (treeFuzz, gTree) = (genTreeFuzz (treeFuzzBudget, g0, []), g0)

      val fragFuzzBudget = Int.max (10, fuzzN div 4)
      fun genFragFuzz (0, _, acc) = acc
        | genFragFuzz (n, g, acc) =
            let
              val (container, g1) = pick (Vector.fromList fragContainers, g)
              val (inp, g2) = genFuzzMarkup (g1, 2)
              val (sc, g3) = Random.bool g2
              val item = CaseFrag {
                id = "frag_fuzz_" ^ Int.toString n,
                container = container,
                input = inp,
                scripting = sc
              }
            in
              genFragFuzz (n - 1, g3, item :: acc)
            end
      val (fragFuzz, gFrag) = (genFragFuzz (fragFuzzBudget, gTree, []), gTree)

      val tokFuzzBudget = Int.max (10, fuzzN div 4)
      val tokStatesPool = Vector.fromList [
        "Data state", "RCDATA state", "RAWTEXT state", "Script data state", "PLAINTEXT state"
      ]
      fun genTokFuzz (0, _, acc) = acc
        | genTokFuzz (n, g, acc) =
            let
              val (st, g1) = pick (tokStatesPool, g)
              val (inp, g2) = genFuzzMarkup (g1, 2)
              val (lst, g3) =
                if st = "Data state" orelse st = "PLAINTEXT state" then (NONE, g2)
                else
                  let val (t, g4) = pick (tagPool, g2)
                  in (SOME t, g4) end
              val item = CaseTok {
                id = "tok_fuzz_" ^ Int.toString n,
                initialState = st,
                lastStartTag = lst,
                input = inp
              }
            in
              genTokFuzz (n - 1, g3, item :: acc)
            end
      val (tokFuzz, gTok) = (genTokFuzz (tokFuzzBudget, gFrag, []), gFrag)

      val sniffFuzzBudget = Int.max (10, fuzzN div 5)
      val encLabelsPool = Vector.fromList [
        "utf-8", "windows-1252", "shift_jis", "gbk", "gb18030", "big5",
        "euc-jp", "euc-kr", "iso-2022-jp", "windows-1251", "koi8-r"
      ]
      fun genSniffFuzz (0, _, acc) = acc
        | genSniffFuzz (n, g, acc) =
            let
              val (label, g1) = pick (encLabelsPool, g)
              val (padLen, g2) = Random.int (0, 800) g1
              val (kind, g3) = Random.int (0, 2) g2
              val pad = String.implode (List.tabulate (padLen, fn _ => #" "))
              val metaStr =
                case kind of
                    0 => "<meta charset=\"" ^ label ^ "\">"
                  | 1 => "<meta http-equiv=\"Content-Type\" content=\"text/html; charset=" ^ label ^ "\">"
                  | _ => "<meta charset=" ^ label ^ ">"
              val fullStr = pad ^ metaStr
              val item = CaseSniff {
                id = "sniff_fuzz_" ^ Int.toString n,
                bytes = Byte.stringToBytes fullStr
              }
            in
              genSniffFuzz (n - 1, g3, item :: acc)
            end
      val (sniffFuzz, _) = (genSniffFuzz (sniffFuzzBudget, gTok, []), gTok)
    in
      treeCurated @ treeFuzz @ fragCurated @ fragFuzz @ tokCurated @ tokFuzz @ sniffCurated @ sniffFuzz
    end

  (* Verified deltas between Python html5lib 1.1 (2020) and the current WHATWG
     HTML Living Standard, which lib/html follows (docs/plans/lib/html-testing.md,
     "Current state", item 5). Cases matching these are excluded from the
     differential comparison; lib/html's behaviour for them is held by the
     fixture corpus and tests/lib/html/tree.sml instead.
     - <template>: html5lib 1.1's dom tree builder has no template contents
       fragment and places a leading <template> in <body>; WHATWG §13.2.6.4.4
       inserts it in <head> with an inert content fragment.
     - noscript fragment context with scripting disabled: html5lib 1.1 always
       starts in RAWTEXT; WHATWG §13.4 leaves the tokenizer in the data state
       when the scripting flag is disabled.
     - <meta charset="replacement">: html5lib 1.1 ignores the label;
       WHATWG §13.2.3.2 prescan returns the replacement encoding.
      - <meta charset="x-user-defined">: html5lib 1.1 keeps the label; the
        WHATWG prescan (13.2.3.2) and change of encoding (13.2.3.4) turn it
        into windows-1252.
      - a late <meta> naming UTF-16: html5lib 1.1's changeEncoding maps it to
        UTF-8 and then neither restarts nor marks the encoding certain;
        WHATWG 13.2.3.4 changes to UTF-8.
     - nested <table> start tag in a fragment: html5lib 1.1 closes the open
       table but does not reprocess the token in the fragment case; WHATWG
       §13.2.6.4.9 reprocesses it unconditionally.
     - <select>: the current standard removed the "in select" and "in select
       in table" insertion modes and parses select content with the "in body"
       rules (customizable select); html5lib 1.1 implements the old modes.
     - <?target data?>: the standard of 2026 tokenizes a processing
       instruction (13.2.5.72 to 13.2.5.76) and inserts a node for it;
       html5lib 1.1 has the bogus comment of earlier standards.
     - <textarea> while formatting elements are open: html5lib 1.1 keeps the
       "in body" mode and reconstructs the formatting elements inside the
       textarea; WHATWG §13.2.6.4.7 switches to the "text" mode. *)
  fun formattingBefore (needle : string, input : string) : bool =
    let
      val (pre, _) = Substring.position needle (Substring.full input)
      val p = Substring.string pre
    in
      List.exists (fn t => String.isSubstring t p)
        ["<a ", "<a>", "<b ", "<b>", "<big", "<code", "<em", "<font", "<i ", "<i>", "<nobr",
         "<s ", "<s>", "<small", "<strike", "<strong", "<tt", "<u ", "<u>"]
    end

  fun otherDelta (input : string) : string option =
    if String.isSubstring "<?" input then SOME "processing instruction"
    else if String.isSubstring "<select" input then SOME "select (customizable select parsing)"
    else if String.isSubstring "<textarea" input andalso formattingBefore ("<textarea", input) then
      SOME "textarea with open formatting elements"
    else NONE
  fun countSub (needle : string, hay : string) : int =
    let
      val n = size needle
      fun loop (i, acc) =
        if i + n > size hay then acc
        else if String.substring (hay, i, n) = needle then loop (i + n, acc + 1)
        else loop (i + 1, acc)
    in
      if n = 0 then 0 else loop (0, 0)
    end

  fun knownHtml5lib11Delta (c : test_case) : string option =
    case c of
        CaseTree {input, ...} =>
          if String.isSubstring "<template" input then SOME "template contents" else otherDelta input
      | CaseFrag {container, scripting, input, ...} =>
          if container = "noscript" andalso not scripting then SOME "noscript fragment with scripting off"
          else if String.isSubstring "<template" input then SOME "template contents"
          else if countSub ("<table", input) >= 2 then SOME "nested table in fragment"
          else if container = "select" then SOME "select (customizable select parsing)"
          else otherDelta input
      | CaseSniff {bytes, ...} =>
          if String.isSubstring "replacement" (Byte.bytesToString bytes) then SOME "replacement label"
          else if String.isSubstring "x-user-defined" (Byte.bytesToString bytes) then SOME "x-user-defined label"
          else if Word8Vector.length bytes > 1024 andalso String.isSubstring "utf-16" (Byte.bytesToString bytes)
          then SOME "late UTF-16 meta"
          else NONE
      | CaseTok {input, ...} =>
          if String.isSubstring "<?" input then SOME "processing instruction" else NONE

  fun runDifferentialOracle (oracleCheck : bool, noOracle : bool, fuzzN : int, seedWord : Word.word) : int * int * string list =
    if noOracle then
      (print "INFO html5lib: differential oracle disabled (--no-oracle)\n"; (0, 0, []))
    else if not (hasPython3AndHtml5lib ()) then
      if oracleCheck then
        (0, 1, ["python3/html5lib required by --oracle-check but absent on host system"])
      else
        (print "INFO html5lib: python3/html5lib absent (skipping differential oracle)\n"; (0, 0, []))
    else
      let
        val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        val tmpDir = "/tmp/rune-html5lib-diff-" ^ pid
        val () = OS.FileSys.mkDir tmpDir handle _ => ()

        fun rmTree path =
          (if isDir path then
             let
               val ds = OS.FileSys.openDir path
               fun loop () =
                 case OS.FileSys.readDir ds of
                     NONE => ()
                   | SOME "." => loop ()
                   | SOME ".." => loop ()
                   | SOME name => (rmTree (path ^ "/" ^ name); loop ())
               val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
               val () = OS.FileSys.closeDir ds
             in
               OS.FileSys.rmDir path
             end
           else
             OS.FileSys.remove path)
          handle OS.SysErr _ => ()

        val cases = generateDifferentialCases (fuzzN, seedWord)
        val manifestPath = tmpDir ^ "/manifest.json"
        val resultsPath = tmpDir ^ "/results.json"
        val oraclePyPath = tmpDir ^ "/oracle.py"

        val manifestObj =
          Json.Object [
            ("version", Json.Number "1"),
            ("cases", Json.Array (List.map caseToManifestJson cases))
          ]

        fun writeOut (p, s) =
          let val outs = TextIO.openOut p
          in TextIO.output (outs, s); TextIO.closeOut outs end

        val () = writeOut (manifestPath, Json.encode manifestObj)
        val () = writeOut (oraclePyPath, oraclePyScript)

        val cmd = "/usr/bin/python3 " ^ shQuote oraclePyPath ^ " " ^ shQuote manifestPath ^ " " ^ shQuote resultsPath
        val st = OS.Process.system cmd
      in
        if not (OS.Process.isSuccess st) then
          (rmTree tmpDir; (0, 1, ["Python oracle execution failed: " ^ cmd]))
        else
          let
            val resJsonStr = readTextFile resultsPath
            val resVal = Json.decode resJsonStr handle _ => Json.Null
            val () = rmTree tmpDir

            val resultsMap =
              case resVal of
                  Json.Object kvs =>
                    (case List.find (fn (k, _) => k = "results") kvs of
                         SOME (_, Json.Array items) =>
                           List.mapPartial (fn item =>
                             case item of
                                 Json.Object ikvs =>
                                   (case List.find (fn (k, _) => k = "id") ikvs of
                                        SOME (_, Json.String cid) => SOME (cid, item)
                                      | _ => NONE)
                               | _ => NONE) items
                       | _ => [])
                | _ => []

            val passN = ref 0
            val failN = ref 0
            val failuresRev = ref ([] : string list)

            fun findResult cid =
              case List.find (fn (k, _) => k = cid) resultsMap of
                  SOME (_, v) => SOME v
                | NONE => NONE

            fun getJsonString (item : Json.value, key : string) : string option =
              case item of
                  Json.Object kvs =>
                    (case List.find (fn (k, _) => k = key) kvs of
                         SOME (_, Json.String s) => SOME s
                       | _ => NONE)
                | _ => NONE

            fun runOneCase (c : test_case) =
              case c of
                  CaseTree {id, input, scripting} =>
                    (case findResult id of
                         NONE => (failN := !failN + 1; failuresRev := ("missing oracle result: " ^ id) :: !failuresRev)
                       | SOME resItem =>
                           let
                             val expTree = Option.getOpt (getJsonString (resItem, "tree"), "")
                             val expQuirks = Option.getOpt (getJsonString (resItem, "quirks"), "no quirks")
                             val cfg = HtmlConfig.withScripting scripting HtmlConfig.default
                             val doc = Html.parseWith cfg input
                             val actTree = Html.html5libTreeFormat doc
                             val actQuirks = case #quirks doc of
                                                 Html.NoQuirks => "no quirks"
                                               | Html.LimitedQuirks => "limited quirks"
                                               | Html.Quirks => "quirks"
                           in
                             if actTree = expTree andalso actQuirks = expQuirks then
                               passN := !passN + 1
                             else
                               (failN := !failN + 1;
                                failuresRev := ("differential tree mismatch " ^ id ^ " (scripting=" ^ Bool.toString scripting ^ ")" ^ "\n--- Input ---\n" ^ input ^ "\n--- Expected (html5lib, " ^ expQuirks ^ ") ---\n" ^ expTree ^ "--- Actual (Rune, " ^ actQuirks ^ ") ---\n" ^ actTree) :: !failuresRev)
                           end)
                | CaseFrag {id, container, input, scripting} =>
                    (case findResult id of
                         NONE => (failN := !failN + 1; failuresRev := ("missing oracle result: " ^ id) :: !failuresRev)
                       | SOME resItem =>
                           let
                             val expTree = Option.getOpt (getJsonString (resItem, "tree"), "")
                             val cfg = HtmlConfig.withScripting scripting HtmlConfig.default
                             val nodes = Html.parseFragment cfg {contextNs = Html.HtmlNs, contextTag = container} input
                             val actTree = Html.html5libFragmentFormat nodes
                           in
                             if actTree = expTree then
                               passN := !passN + 1
                             else
                               (failN := !failN + 1;
                                failuresRev := ("differential frag mismatch " ^ id ^ " (container=" ^ container ^ ", scripting=" ^ Bool.toString scripting ^ ")" ^ "\n--- Input ---\n" ^ input ^ "\n--- Expected (html5lib) ---\n" ^ expTree ^ "--- Actual (Rune) ---\n" ^ actTree) :: !failuresRev)
                           end)
                | CaseTok {id, initialState, lastStartTag, input} =>
                    (case findResult id of
                         NONE => (failN := !failN + 1; failuresRev := ("missing oracle result: " ^ id) :: !failuresRev)
                       | SOME resItem =>
                           let
                             val expTokens =
                               case resItem of
                                   Json.Object kvs =>
                                     (case List.find (fn (k, _) => k = "tokens") kvs of
                                          SOME (_, Json.Array ts) => ts
                                        | _ => [])
                                 | _ => []

                             fun mapState (s : string) : HtmlStream.initial_state =
                               case s of
                                   "RCDATA state" => HtmlStream.RcdataState
                                 | "RAWTEXT state" => HtmlStream.RawtextState
                                 | "Script data state" => HtmlStream.ScriptDataState
                                 | "PLAINTEXT state" => HtmlStream.PlaintextState
                                 | _ => HtmlStream.DataState

                             val mode = HtmlStream.RawSpec {
                               initialState = mapState initialState,
                               lastStartTag = lastStartTag,
                               allowCdata = false
                             }
                             val reader = HtmlStream.fromStringWith HtmlConfig.default mode input
                             fun drain acc =
                               case HtmlStream.next reader of
                                   SOME (tok, _) => drain (tok :: acc)
                                 | NONE => List.rev acc
                             val rawEmitted = drain []

                             fun coalesce ([], curChars, accRev) =
                                   let
                                     val accRev' =
                                       if null curChars then accRev
                                       else HtmlStream.Characters (String.concat (List.rev curChars)) :: accRev
                                   in
                                     List.rev accRev'
                                   end
                               | coalesce (tok :: rest, curChars, accRev) =
                                   case tok of
                                       HtmlStream.Characters s =>
                                         coalesce (rest, s :: curChars, accRev)
                                     | HtmlStream.Eof =>
                                         coalesce (rest, curChars, accRev)
                                     | other =>
                                         let
                                           val accRev' =
                                             if null curChars then accRev
                                             else HtmlStream.Characters (String.concat (List.rev curChars)) :: accRev
                                         in
                                           coalesce (rest, [], other :: accRev')
                                         end
                             val actualTokens = coalesce (rawEmitted, [], [])

                             fun matchTok (actTok, expVal) =
                               case (actTok, expVal) of
                                   (HtmlStream.Doctype {name, publicId, systemId, forceQuirks},
                                    Json.Array (Json.String "DOCTYPE" :: expN :: expP :: expS :: expC :: _)) =>
                                     let
                                       val nMatch = case (name, expN) of
                                                        (SOME s, Json.String es) => s = es
                                                      | (NONE, Json.Null) => true
                                                      | _ => false
                                       fun optMatch (v, ej) = case (v, ej) of
                                                                (SOME s, Json.String es) => s = es
                                                              | (NONE, Json.Null) => true
                                                              | _ => false
                                       val cMatch = case expC of Json.Bool b => (not forceQuirks) = b | _ => true
                                     in nMatch andalso optMatch (publicId, expP) andalso optMatch (systemId, expS) andalso cMatch end
                                 | (HtmlStream.StartTag {name, attributes, selfClosing},
                                    Json.Array [Json.String "StartTag", Json.String expName, expAttrs, Json.Bool expSc]) =>
                                     let
                                       val expAttrList =
                                         case expAttrs of
                                             Json.Array pairs =>
                                               List.mapPartial (fn Json.Array [Json.String k, Json.String v] => SOME (k, v) | _ => NONE) pairs
                                           | _ => []
                                       val attrMatch =
                                         length attributes = length expAttrList andalso
                                         List.all (fn (k, v) => List.exists (fn ({name, value} : HtmlStream.raw_attr) => name = k andalso value = v) attributes) expAttrList
                                     in
                                       name = expName andalso selfClosing = expSc andalso attrMatch
                                     end
                                 | (HtmlStream.EndTag {name, ...},
                                    Json.Array [Json.String "EndTag", Json.String expName]) =>
                                     name = expName
                                 | (HtmlStream.Comment data,
                                    Json.Array [Json.String "Comment", Json.String expData]) =>
                                     data = expData
                                 | (HtmlStream.ProcessingInstruction {target, data},
                                    Json.Array [Json.String "ProcessingInstruction", Json.String expTarget, Json.String expData]) =>
                                     target = expTarget andalso data = expData
                                 | (HtmlStream.Characters data,
                                    Json.Array [Json.String "Character", Json.String expData]) =>
                                     data = expData
                                 | _ => false

                             fun matchAll ([], []) = true
                               | matchAll (a :: restA, e :: restE) =
                                   if matchTok (a, e) then matchAll (restA, restE) else false
                               | matchAll _ = false

                             val ok = matchAll (actualTokens, expTokens)
                           in
                             if ok then passN := !passN + 1
                             else
                               (failN := !failN + 1;
                                failuresRev := ("differential tokenizer mismatch " ^ id ^ " [" ^ initialState ^ "]") :: !failuresRev)
                           end)
                | CaseSniff {id, bytes} =>
                    (case findResult id of
                         NONE => (failN := !failN + 1; failuresRev := ("missing oracle result: " ^ id) :: !failuresRev)
                       | SOME resItem =>
                           let
                             val expEnc = Option.getOpt (getJsonString (resItem, "encoding"), "UTF-8")
                             val doc = Html.parseBytes (HtmlConfig.withFallbackEncoding WhatwgEncoding.Windows1252 HtmlConfig.default) bytes
                             val actEnc = String.map Char.toUpper (WhatwgEncoding.name (#encoding doc))
                           in
                             if actEnc = expEnc then passN := !passN + 1
                             else
                               (failN := !failN + 1;
                                failuresRev := ("differential sniff mismatch " ^ id ^ ": exp " ^ expEnc ^ ", act " ^ actEnc) :: !failuresRev)
                           end)

            val () = List.app runOneCase (List.filter (fn c => not (Option.isSome (knownHtml5lib11Delta c))) cases)
            val deltas = List.length (List.filter (fn c => Option.isSome (knownHtml5lib11Delta c)) cases)
            val () =
              if deltas > 0 then
                print ("INFO html5lib: " ^ Int.toString deltas ^ " differential cases excluded as verified html5lib 1.1 vs WHATWG deltas\n")
              else ()
          in
            (!passN, !failN, List.rev (!failuresRev))
          end
      end
      handle ex =>
        (0, 1, ["differential oracle exception: " ^ General.exnMessage ex])

  (* ---- Main Execution Driver ---- *)

  fun run (args : string list) : unit =
    let
      val dirRef = ref (case OS.Process.getEnv "RUNE_HTML5LIB_TESTS_DIR" of
                            SOME d => d
                          | NONE => "/tmp/html5lib-tests")
      val repoRoot = case OS.Process.getEnv "RUNE_TEST_ROOT" of
                         SOME r => r
                       | NONE => if isDir "tests/fixtures/html5lib" then "." else ".."
      val fixturesRef = ref (repoRoot ^ "/tests/fixtures/html5lib")
      val filterRef = ref (NONE : string option)
      val maxPrintRef = ref 40
      val oracleCheckRef = ref false
      val noOracleRef = ref false
      val checkErrorsRef = ref false
      val fuzzRef = ref 200
      val seedRef = ref 0w20261211 : Word.word ref

      fun parse [] = ()
        | parse ("--dir" :: d :: rest) = (dirRef := d; parse rest)
        | parse ("--fixtures" :: f :: rest) = (fixturesRef := f; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--oracle-check" :: rest) = (oracleCheckRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (noOracleRef := true; parse rest)
        | parse ("--check-errors" :: rest) = (checkErrorsRef := true; parse rest)
        | parse ("--fuzz" :: nStr :: rest) =
            (case Int.fromString nStr of SOME n => fuzzRef := n | NONE => (); parse rest)
        | parse ("--seed" :: sStr :: rest) =
            (case Word.fromString sStr of SOME w => seedRef := w | NONE => (); parse rest)
        | parse (d :: rest) =
            if String.isPrefix "-" d then parse rest
            else (dirRef := d; parse rest)

      val () = parse args

      val totalPass = ref 0
      val totalFail = ref 0
      val failuresRev = ref ([] : string list)

      fun runTreeDir (treeDir : string, isExternal : bool) =
        if isDir treeDir then
          let
            val datFiles = sortStrings (listFilesRec (treeDir, ".dat"))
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

      fun runTokenizerDir (tokDir : string, isExternal : bool) =
        if isDir tokDir then
          let
            val testFiles = sortStrings (listFilesRec (tokDir, ".test"))
            val filteredFiles =
              case !filterRef of
                  NONE => testFiles
                | SOME flt => List.filter (fn f => String.isSubstring flt f) testFiles
            fun runFile file =
              let
                val (p, f, errs) = runTokenizerTestFile (file, !checkErrorsRef)
              in
                totalPass := !totalPass + p;
                totalFail := !totalFail + f;
                failuresRev := List.revAppend (errs, !failuresRev)
              end
          in
            List.app runFile filteredFiles
          end
        else ()

      fun runEncodingDir (encDir : string, isExternal : bool) =
        if isDir encDir then
          let
            (* encoding/scripted needs script execution (document.write),
               which is out of scope (docs/plans/lib/html-tokenizer.md, E7) *)
            val datFiles =
              List.filter (fn f => not (String.isSubstring "/scripted/" f))
                          (sortStrings (listFilesRec (encDir, ".dat")))
            val filteredFiles =
              case !filterRef of
                  NONE => datFiles
                | SOME flt => List.filter (fn f => String.isSubstring flt f) datFiles
            fun runFile file =
              let
                val tests = parseEncodingDatFile file
                val filteredTests =
                  case !filterRef of
                      NONE => tests
                    | SOME flt => List.filter (fn t => String.isSubstring flt (#file t)) tests
              in
                List.app (fn t =>
                  case runEncodingTest (t, isExternal) of
                      (true, _) => totalPass := !totalPass + 1
                    | (false, SOME msg) =>
                        (totalFail := !totalFail + 1;
                         failuresRev := msg :: !failuresRev)
                    | (false, NONE) =>
                        (totalFail := !totalFail + 1;
                         failuresRev := ("unknown failure in encoding " ^ #file t) :: !failuresRev))
                  filteredTests
              end
          in
            List.app runFile filteredFiles
          end
        else ()

      fun runSerializerDir (serDir : string, isExternal : bool) =
        if isDir serDir andalso isExternal then
          (* The html5lib-tests serializer suite tests html5lib's own
             serializer, which is not the WHATWG 13.3 algorithm: it omits
             optional tags, quotes attribute values only when needed, injects
             a <meta charset> and strips whitespace, as its options say (181 of
             its 230 cases set `omit_optional_tags`). lib/html follows 13.3, so
             the cases do not apply. The in-tree fixtures stay. *)
          print ("INFO html5lib: external serializer suite skipped (tests html5lib's own serializer options, not WHATWG 13.3)\n")
        else if isDir serDir then
          let
            val testFiles = sortStrings (listFilesRec (serDir, ".test"))
            val filteredFiles =
              case !filterRef of
                  NONE => testFiles
                | SOME flt => List.filter (fn f => String.isSubstring flt f) testFiles
            fun runFile file =
              let
                val (p, f, errs) = runSerializerTestFile file
              in
                totalPass := !totalPass + p;
                totalFail := !totalFail + f;
                failuresRev := List.revAppend (errs, !failuresRev)
              end
          in
            List.app runFile filteredFiles
          end
        else ()

      (* 1. Always run in-tree synthetic fixtures *)
      val fixDir = !fixturesRef
      val () =
        if isDir fixDir then
          (runTreeDir (fixDir ^ "/tree-construction", false);
           runTokenizerDir (fixDir ^ "/tokenizer", false);
           runEncodingDir (fixDir ^ "/encoding", false);
           runSerializerDir (fixDir ^ "/serializer", false))
        else
          print ("INFO html5lib: fixtures directory " ^ fixDir ^ " not found\n")

      (* 2. Run Python Differential Oracle *)
      val () =
        let
          val (opass, ofail, oerrs) = runDifferentialOracle (!oracleCheckRef, !noOracleRef, !fuzzRef, !seedRef)
        in
          totalPass := !totalPass + opass;
          totalFail := !totalFail + ofail;
          failuresRev := List.revAppend (oerrs, !failuresRev)
        end

      (* 3. Run external corpus if present *)
      val extDir = !dirRef
      val () =
        if isDir extDir then
          let
            val hasAny = isDir (extDir ^ "/tree-construction") orelse
                         isDir (extDir ^ "/tokenizer") orelse
                         isDir (extDir ^ "/encoding") orelse
                         isDir (extDir ^ "/serializer")
          in
            if hasAny then
              (runTreeDir (extDir ^ "/tree-construction", true);
               runTokenizerDir (extDir ^ "/tokenizer", true);
               runEncodingDir (extDir ^ "/encoding", true);
               runSerializerDir (extDir ^ "/serializer", true))
            else
              print ("INFO html5lib: external tests directory " ^ extDir ^ " has no recognized subdirectories\n")
          end
        else
          print ("INFO html5lib: external tests directory " ^ extDir ^ " not found (skipping external corpus)\n")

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
      if !totalFail = 0 then () else (TextIO.flushOut TextIO.stdOut; Posix.Process.exit 0w1)
    end
end
