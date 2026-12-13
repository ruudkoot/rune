(* Basis matrix recovery and verdicts. Section decisions preserve source line
   numbers and are cached separately from a producer's success/failure status. *)
structure MatrixSuite =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why
  fun member (x, xs) = List.exists (fn y => y = x) xs
  fun unique xs = MatrixProbe.unique xs
  fun trim text = Hosts.trim text
  fun header word text = List.concat (List.map (fn line =>
       let val prefix = "(* " ^ word ^ ": "
       in if String.isPrefix prefix line andalso String.isSuffix " *)" line then
            String.tokens Char.isSpace (String.substring (line, size prefix, size line - size prefix - 3)) else [] end) (lines text))
  fun marker prefix line =
    let val text = trim line
    in if String.isPrefix prefix text then case String.tokens Char.isSpace text of
           [_, name, "*)"] => SOME name | _ => raise Failed "malformed matrix section marker" else NONE end
  fun sections text =
    let fun loop ([], NONE, found) = List.rev found
          | loop ([], SOME name, _) = raise Failed ("unterminated matrix section " ^ name)
          | loop (line :: rest, current, found) =
            case (marker "(*<< " line, marker "(*>> " line, current) of
              (SOME name, _, NONE) => (need (not (member (name, found)), "duplicate matrix section " ^ name); loop (rest, SOME name, name :: found))
            | (SOME _, _, SOME _) => raise Failed "nested matrix section"
            | (_, SOME name, SOME openName) => (need (name = openName, "mismatched matrix section " ^ name); loop (rest, NONE, found))
            | (_, SOME _, NONE) => raise Failed "matrix section ends without an opening marker"
            | _ => loop (rest, current, found)
    in loop (lines text, NONE, []) end
  fun variant text keep =
    let val _ = sections text
        fun loop ([], _) = []
          | loop (line :: rest, blank) = case (marker "(*<< " line, marker "(*>> " line) of
              (SOME name, _) => "" :: loop (rest, not (member (name, keep)))
            | (_, SOME _) => "" :: loop (rest, false)
            | _ => (if blank then "" else line) :: loop (rest, blank)
    in String.concatWith "\n" (loop (String.fields (fn c => c = #"\n") text, false)) end
  (* the text of each section, by name: its lines between the markers *)
  fun sectionTexts text =
    let val _ = sections text
        fun loop ([], _, _, acc) = List.rev acc
          | loop (line :: rest, current, held, acc) =
            case (marker "(*<< " line, marker "(*>> " line, current) of
              (SOME name, _, NONE) => loop (rest, SOME name, [], acc)
            | (_, SOME _, SOME name) => loop (rest, NONE, [], (name, String.concatWith "\n" (List.rev held)) :: acc)
            | (_, _, SOME _) => loop (rest, current, line :: held, acc)
            | _ => loop (rest, current, held, acc)
    in loop (String.fields (fn c => c = #"\n") text, NONE, [], []) end
  (* the labels of the checks a text holds, once each: a string a check is
     given first, ("Structure.member/case", ...) *)
  fun labelsIn text =
    let fun label l = l <> "" andalso Char.isAlpha (String.sub (l, 0)) andalso CharVector.exists (fn c => c = #"/") l
                      andalso not (CharVector.exists Char.isSpace l)
        fun go (s, found) =
          let val (_, rest) = Substring.position "(\"" s
          in if Substring.isEmpty rest then List.rev found
             else let val (l, after) = Substring.splitl (fn c => c <> #"\"") (Substring.triml 2 rest)
                      val l = Substring.string l
                  in go (after, if label l andalso not (member (l, found)) then l :: found else found) end
          end
    in go (Substring.full text, []) end
  (* the known hangs of a configuration: its lines HOST-HANG, as stale takes
     a configuration's lines (an xc2 one's its own), each naming checks of a
     host's run that never end, for a bug of the host's. The sections that
     hold such a check are not run there, and their checks are SKIP lines,
     where each would wait for its child's time or the test's; a host of
     another version runs them again, and RUNE_HOST_HANGS=run does always,
     where the line explains their failures, a check that still hangs runs
     the test out of its time (@load/TEST), and the line is stale if they
     pass. *)
  fun hangs deviations id =
    if env ("RUNE_HOST_HANGS", "") = "run" then []
    else List.filter (fn r : Expectations.line => #category r = "HOST-HANG" andalso Expectations.glob (#way r, id)
                        andalso (not (String.isPrefix "xc2:" id) orelse String.isPrefix "xc2" (#way r))) deviations
  fun checks text = List.filter (fn line => List.exists (fn prefix => String.isPrefix prefix line) ["PASS ", "FAIL ", "SKIP "]) (lines text)
  fun label line = case String.tokens Char.isSpace line of _ :: label :: _ => label | _ => ""
  fun validated test output =
    let val results = checks output
        val summaries = List.filter (String.isPrefix "SUMMARY ") (lines output)
        val claimed = case summaries of [line] => (case String.tokens Char.isSpace line of "SUMMARY" :: count :: _ => Int.fromString count | _ => NONE)
                                    | _ => NONE
        val labels = List.map label results
        val duplicates = List.filter (fn name => length (List.filter (fn x => x = name) labels) > 1) (unique labels)
    in results
       @ (if claimed = SOME (length results) then [] else ["FAIL @load/" ^ test ^ " -- SUMMARY count does not match printed checks"])
       @ (if null duplicates then [] else ["FAIL @load/" ^ test ^ " -- duplicate check labels: " ^ String.concatWith " " duplicates]) end
  fun path config = String.translate (fn c => if c = #":" orelse c = #"@" orelse c = #"/" then "-" else str c) config
  (* every `from` in `s` replaced by `to` *)
  fun replace (s, from, to) =
    let fun go (rest, acc) =
          let val (front, found) = Substring.position from rest
          in if Substring.isEmpty found then String.concat (List.rev (Substring.string rest :: acc))
             else go (Substring.triml (size from) found, to :: Substring.string front :: acc) end
    in if from = "" then s else go (Substring.full s, []) end
  (* The base of the keys of a host configuration's records (HostOutputs;
     the testing-time roadmap's M5): the configuration and its host, what
     runs the host, tests/basis's shared files (all but its programs, which
     a key of a test names for itself, the deviations, which judge and do
     not run, and the laws' and xc2's files) and, for xc1, Rune's Basis as
     the host loads it: the files of its prelude and of those it took, in
     their order, and the tables the prepare made of them. The prepare
     writes it each run, and removes it first, so that a collect never
     finds one that another run left; none where outputs are not kept *)
  fun outputBase (config : MatrixModel.config) dir =
    let val file = dir ^ "/host-outputs.base"
        val () = MatrixLoad.remove file
        fun shared p =
          let val name = String.extract (p, size (fromRoot "tests/basis/"), NONE)
          in not (CharVector.exists (fn c => c = #"/") name andalso
                  (String.isPrefix "xc2/" name orelse String.isPrefix "host/" name))
             andalso (CharVector.exists (fn c => c = #"/") name orelse not (String.isSuffix ".sml" name))
             andalso not (member (name, ["deviations.txt", "README.md", "annotations.txt", "run-matrix.sh",
                                         "law-deviations.txt", "law-skips.txt"])) end
    in case #compiler config of
         MatrixModel.Rune _ => ()
       | MatrixModel.Host h =>
         if not (HostOutputs.enabled ()) then () else
         let val xc1 = MatrixLoad.kind config = "xc1"
             val rel = HostOutputs.relative [(dir, "$CONFIG")]
             val prefix = if xc1 then words (dir ^ "/basis/prelude") @ words (dir ^ "/basis.loaded") else []
             val tables = if xc1 then [dir ^ "/basis/files", dir ^ "/basis.provides", dir ^ "/basis.dropped"] else []
             val words = ["matrix base", "id " ^ #id config, "command " ^ #command config, "vm " ^ #vm config,
                          "extra " ^ #extra config, "image " ^ env ("RUNE_MATRIX_NO_IMAGE", "0"),
                          "subset " ^ env ("RUNE_MATRIX_NO_SUBSET", "0"), "hangs " ^ env ("RUNE_HOST_HANGS", "")]
                         @ HostOutputs.hostWords (h, #version config)
                         @ List.map (fn t => "table " ^ OS.Path.file t ^ " " ^ replace (read t, dir, "$CONFIG")) tables
         in case HostOutputs.harness {files = [], variables = ["MATRIX_DEPS"]} of
              NONE => say "host outputs: the Makefile lists no MATRIX_DEPS: nothing kept\n"
            | SOME harness =>
                MatrixPrepare.atomic (file, HostOutputs.key {words = words, files = List.map (fn p => (rel p, p))
                  (harness @ List.filter shared (HostOutputs.tree (fromRoot "tests/basis")) @ prefix)} (file ^ ".text") ^ "\n")
         end
    end
  (* What a collect did with the hosts' outputs kept (HostOutputs): it took
     the record of the host's run kept under a key, or ran the host, with
     the key its record may be kept under (where outputs are kept and the
     prepare wrote a base) or none *)
  datatype collected = Reused of string | Ran of string option
  fun collectWith {find, keyed} (config : MatrixModel.config) dir test =
    let val () = mkdirs dir
        val source = fromRoot ("tests/basis/" ^ test ^ ".sml")
        val text = read source
        val () = need (exists source, "missing matrix test " ^ source)
        val uses = header "uses" text
        val required = header "requires" text
        val () = List.app (fn file => need (MatrixLoad.dataPath file andalso exists (fromRoot ("tests/basis/" ^ file)), "invalid uses source " ^ file)) uses
        val start = Runtime.clock ()
        val (prefix, image) = MatrixPrepare.ready config dir
        val ctx = MatrixPrepare.context config dir prefix image
        val selectedPrefix = ref prefix
        val work = dir ^ "/" ^ test ^ ".dir"
        val first = ref NONE : Time.time option ref
        fun ownSources file = [fromRoot "tests/basis/harness.sml"] @ List.map (fn file => fromRoot ("tests/basis/" ^ file)) uses
                            @ [file, fromRoot "tests/basis/finish.sml"]
        fun sources file = !selectedPrefix @ ownSources file
        val () = if MatrixLoad.kind config <> "xc1" orelse MatrixLoad.host config <> "mlton"
                       orelse env ("RUNE_MATRIX_NO_SUBSET", "0") <> "0" then () else
          let val deps = dir ^ "/" ^ test ^ ".deps"
              val compiler = MatrixModel.find (env ("RUNE", fromRoot "bin/rune-stack"))
              val status = Children.exec {addressSpace = NONE, cpuTime = SOME (#timeout ctx),
                                          fileSize = SOME (1024 * 1024), core = SOME 0} (fn e => e)
                {cmd = [compiler, "--basis-deps"] @ ownSources source, dir = SOME root, stdin = "",
                 stdout = deps, stderr = deps ^ ".err", timeout = #timeout ctx}
              val wanted = if status = 0 then words deps else []
              val needed = List.filter (fn path => member (OS.Path.file path, wanted)) (words (dir ^ "/basis.loaded"))
          in if null needed then () else selectedPrefix := words (dir ^ "/basis/prelude") @ needed end
        fun load mode file = MatrixLoad.load ctx work mode (sources file)
        fun record results =
          (MatrixPrepare.atomic (dir ^ "/" ^ test ^ ".result", String.concat (List.map (fn line => line ^ "\n") results));
           MatrixPrepare.atomic (dir ^ "/" ^ test ^ ".time", Time.fmt 3 (Time.- (Runtime.clock (), start)) ^ " "
                    ^ Time.fmt 3 (Time.- (getOpt (!first, Runtime.clock ()), start)) ^ " 0\n"))
        fun provided () =
          let val loaded = words (dir ^ "/basis.provides")
              val all = List.concat (List.map (fn line => case String.fields (fn c => c = #"\t") line of [_, names] => String.tokens Char.isSpace names
                                                       | _ => raise Failed "malformed basis provider table") (lines (read (dir ^ "/basis/files"))))
          in List.mapPartial (fn name => if member (name, loaded) then NONE else SOME ((if member (name, all) then "NA " else "ABSENT ") ^ name)) required end
        val notProvided = if MatrixLoad.kind config = "xc1" then provided () else []
        fun firstError result = MatrixPrepare.firstError (#messages result ^ #output result)
        fun absent name =
          let val () = need (name <> "" andalso CharVector.all (fn c => Char.isAlphaNum c orelse Char.contains "_.'" c) name,
                             "invalid required structure " ^ name)
              val file = dir ^ "/" ^ test ^ ".probe.sml"
              val () = write (file, "structure MigrationStructureProbe__ = " ^ name ^ "\n")
              val result = MatrixLoad.load ctx (dir ^ "/" ^ test ^ ".probe.dir") MatrixLoad.Run
                    (prefix @ [fromRoot "tests/basis/harness.sml", file, fromRoot "tests/basis/finish.sml"])
          in not (#loaded result) end
        (* the sections of a known hang, left out, and their checks skipped *)
        val known = hangs (Expectations.read (fromRoot "tests/basis/deviations.txt")) (#id config)
        fun hangOf label = List.find (fn r : Expectations.line => Expectations.glob (#path r, label)) known
        fun place (r : Expectations.line) = "tests/basis/deviations.txt:" ^ Int.toString (#number r)
        val texts = if null known then [] else sectionTexts text
        val dropped = List.filter (fn (_, t) => List.exists (isSome o hangOf) (labelsIn t)) texts
        val droppedNames = List.map #1 dropped
        val allowed = List.filter (fn name => not (member (name, droppedNames))) (sections text)
        val inSections = List.concat (List.map (labelsIn o #2) texts)
        val skips =
          List.concat (List.map (fn (name, t) => List.map (fn l =>
              case hangOf l of
                SOME r => "SKIP " ^ l ^ " -- known hang (" ^ place r ^ "): " ^ #reason r
              | NONE => "SKIP " ^ l ^ " -- in the section " ^ name ^ " of a known hang, not run") (labelsIn t)) dropped)
          @ List.mapPartial (fn l => case hangOf l of
                SOME r => if member (l, inSections) then NONE
                          else SOME ("FAIL @hang/" ^ test ^ " -- " ^ place r ^ " names " ^ l ^ ", which no section holds: "
                                     ^ "a known hang is left out a section at a time, (*<< NAME *) to (*>> NAME *)")
              | NONE => NONE) (if null known then [] else labelsIn text)
        val cache = dir ^ "/" ^ test ^ ".sections"
        val key = MatrixLoad.hash (source :: List.map (fn file => fromRoot ("tests/basis/" ^ file)) uses)
                      ^ ":" ^ read (dir ^ "/basis.key") ^ ":" ^ #id config ^ ":" ^ #command config ^ ":" ^ Int.toString (#timeout ctx)
                      ^ ":" ^ String.concatWith "," droppedNames
        val cached = String.fields (fn c => c = #"\000") (read cache)
        fun materialize suffix keep = let val file = dir ^ "/" ^ test ^ suffix ^ ".sml"
                                     in write (file, variant text keep); file end
        fun publish keep failures = MatrixPrepare.atomic (cache, key ^ "\000" ^ String.concatWith " " keep ^ "\000"
                                                  ^ String.concat (List.map (fn line => line ^ "\n") failures))
        fun split xs = let val half = length xs div 2 in [List.take (xs, half), List.drop (xs, half)] end
        fun recover (original : MatrixLoad.result) =
          let val missing = List.filter absent required
          in if not (null missing) then List.map (fn name => "ABSENT " ^ name) missing else
             let val names = allowed
                 val base = if null (sections text) then NONE else SOME (load MatrixLoad.Check (materialize ".base" []))
             in case base of SOME result => if #loaded result then
                 let fun loop ([], keep, failures) = (keep, failures)
                       | loop (group :: rest, keep, failures) =
                         let val result = load MatrixLoad.Check (materialize ".try" group)
                         in if #loaded result then loop (rest, keep @ group, failures)
                            else if length group = 1 then loop (rest, keep, failures @ ["FAIL @section/" ^ test ^ "/" ^ hd group ^ " -- " ^ firstError result])
                            else loop (split group @ rest, keep, failures) end
                     val (keep, failures) = loop (if length names = 1 then [names] else split names, [], [])
                     val () = publish keep failures
                     val result = load MatrixLoad.Run (materialize ".final" keep)
                 in if #loaded result then failures @ validated test (#output result)
                    else failures @ checks (#output result) @ ["FAIL @load/" ^ test ^ " -- " ^ firstError result] end
                 else checks (#output result) @ ["FAIL @load/" ^ test ^ " -- " ^ firstError result]
               | NONE => checks (#output original) @ ["FAIL @load/" ^ test ^ " -- " ^ firstError original] end
          end
        fun fresh () =
          let val whole = if null droppedNames then source else materialize ".final" allowed
              val firstTry = load MatrixLoad.Run whole
              val result = if #loaded firstTry orelse !selectedPrefix = prefix then firstTry else
                              (selectedPrefix := prefix; load MatrixLoad.Run whole)
              val () = first := SOME (Runtime.clock ())
          in if #loaded result then (publish (if null droppedNames then ["@all"] else allowed) []; validated test (#output result))
             else if #timedOut result then checks (#output result) @ ["FAIL @load/" ^ test ^ " -- timed out after " ^ Int.toString (#timeout ctx) ^ " s"]
             else recover result end
        (* the key of what the host's run of the test records (outcome),
           where the prepare wrote a base: the base, the test's own
           sources, the files of the prefix it takes (xc1's subset), the
           sections of a known hang it leaves out and its limits. The
           skips and what xc1's library does not provide are no host's
           output: they are made again each time *)
        val outputBase = dir ^ "/host-outputs.base"
        val outputKey =
          if not keyed orelse not (exists outputBase) then NONE
          else SOME (HostOutputs.key
                 {words = ["matrix collect", "base " ^ trim (read outputBase), "test " ^ test,
                           "prefix " ^ String.concatWith " " (List.map (HostOutputs.relative [(dir, "$CONFIG")]) (!selectedPrefix)),
                           "dropped " ^ String.concatWith " " droppedNames,
                           "timeout " ^ Int.toString (#timeout ctx), "memory " ^ Int.toString (#memoryKiB ctx),
                           "image " ^ (case image of MatrixLoad.NoImage => "none" | MatrixLoad.NJImage _ => "smlnj"
                                                   | MatrixLoad.PolyImage _ => "polyml")],
                  files = List.map (fn p => (HostOutputs.relative [] p, p)) (ownSources source)}
                 (dir ^ "/" ^ test ^ ".output-key"))
        val kept = if not find then NONE else
                     case outputKey of NONE => NONE | SOME k => Option.map (fn e => (k, e)) (HostOutputs.find k)
        fun execute () = if not (null notProvided) then notProvided else skips @ produced ()
        and produced () =
          case kept of
            SOME (_, e) => lines (read (e ^ "/outcome"))
          | NONE => let val results = outcome ()
                    in MatrixPrepare.atomic (dir ^ "/" ^ test ^ ".outcome", String.concat (List.map (fn line => line ^ "\n") results));
                       results end
        and outcome () =
          case cached of [previous, keep, failures] =>
            if previous = key andalso env ("RUNE_MATRIX_REFRESH", "0") = "0" then
              let val keep = String.tokens Char.isSpace keep
                  val file = if keep = ["@all"] then source else materialize ".final" keep
                  val result = load MatrixLoad.Run file
                  val () = first := SOME (Runtime.clock ())
              in if #loaded result then lines failures @ validated test (#output result) else fresh () end
            else fresh ()
          | _ => fresh ()
        val () = MatrixLoad.remove (dir ^ "/" ^ test ^ ".outcome")
        val () = record (execute ())
    in case kept of
         SOME (k, e) => (HostOutputs.copy (e ^ "/time", dir ^ "/" ^ test ^ ".time"); Reused k)
       | NONE => Ran (if null notProvided then outputKey else NONE)
    end
  fun collect config dir test = ignore (collectWith {find = false, keyed = false} config dir test)
  fun explain deviations (id, label) =
    let fun matches (r : Expectations.line) = Expectations.glob (#path r, label) andalso
          (Expectations.glob (#way r, id)
           orelse ((String.isPrefix "xc1:" id orelse String.isPrefix "rune:" id) andalso #way r = "rune"
                     andalso member (#category r, ["RUNE-DEV", "SPEC-AMBIGUOUS"]))
           orelse (String.isPrefix "xc2:" id andalso Expectations.glob (#way r, "native:" ^ String.extract (id, 4, NONE))))
    in Option.map (fn r => (r, Expectations.glob (#way r, id) andalso
                         (not (String.isPrefix "xc2:" id) orelse String.isPrefix "xc2" (#way r)))) (List.find matches deviations) end
  fun failures id test results =
    List.filter (String.isPrefix "FAIL ") results @
      (if String.isPrefix "rune" id andalso List.exists (String.isPrefix "ABSENT ") results then
          ["FAIL @absent/" ^ test ^ " -- " ^ String.concatWith ", " (List.filter (String.isPrefix "ABSENT ") results)] else [])
  fun compare deviations id test file =
    let val () = need (exists file, "missing matrix result " ^ file)
        val results = lines (read file)
        val failures = failures id test results
    in List.filter (fn line => not (isSome (explain deviations (id, label line)))) failures end
  fun stale deviations configs tests directory filtered =
    if filtered then [] else
    let val hasRune = List.exists (fn c : MatrixModel.config => #id c = "rune") configs
        fun one (c : MatrixModel.config) =
          let val id = #id c
              fun result test = lines (read (directory c ^ "/" ^ test ^ ".result"))
              val all = List.concat (List.map (fn test => failures id test (result test)) tests)
              val used = List.mapPartial (fn line => case explain deviations (id, label line) of SOME (r, true) => SOME (#number r) | _ => NONE) all
              fun unrun test =
                let val theirs = result test
                    val present = List.map label (checks (String.concatWith "\n" theirs))
                    val rune = if not hasRune orelse id = "rune" then [] else List.map label
                       (checks (read (directory (valOf (List.find (fn c : MatrixModel.config => #id c = "rune") configs)) ^ "/" ^ test ^ ".result")))
                in List.map label (List.filter (String.isPrefix "SKIP ") theirs)
                   @ List.filter (fn label => not (member (label, present))) rune end
              val notRun = List.concat (List.map unrun tests)
          in List.map (fn r : Expectations.line => id ^ " " ^ Expectations.describe r)
             (List.filter (fn r : Expectations.line => Expectations.glob (#way r, id) andalso #category r <> "HOST-FLAKY"
                    andalso (not (String.isPrefix "xc2:" id) orelse String.isPrefix "xc2" (#way r))
                    andalso not (member (#number r, used)) andalso not (List.exists (fn label => Expectations.glob (#path r, label)) notRun)) deviations) end
    in List.concat (List.map one configs) end
end
