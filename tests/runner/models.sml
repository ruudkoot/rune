(* The protocol models of the concurrent runtime (tests/concurrency/models,
   docs/testing.md, The protocol models) and the litmus tests of what a
   machine's memory allows (tests/concurrency/litmus), each checked against
   the verdict the tree records for it.

   A test runs every configuration of one model (configurations.tsv): TLC
   searches the states of a TLA+ model, Spin those of a Promela one. A search
   that finds nothing must have as many distinct states as the line says, a
   seed must fail and a target must be reached. bin/rune-test
   concurrency-model MODEL NAME... runs some of them by hand.

   The checkers are optional tools: the capabilities tlc, spin and herd7
   (`capabilities`). TLC is the jar that TLA_TOOLS names. *)
structure Models =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why

  (* the rows of a table of tests/concurrency: tabs between the columns, #
     begins a comment, the first line of the rest names the columns *)
  fun rows (file, columns) =
    case List.filter (fn l => not (String.isPrefix "#" l)) (lines (read (fromRoot file))) of
      [] => raise Failed (file ^ " is empty")
    | head :: rest =>
        let
          val fields = String.fields (fn c => c = #"\t")
          fun row l =
            let val fs = fields l
            in need (length fs = length columns, file ^ ": not " ^ Int.toString (length columns) ^ " columns: " ^ l); fs end
        in need (fields head = columns, file ^ ": the columns are not " ^ String.concatWith ", " columns); List.map row rest end

  (* ---- the configurations *)
  type configuration = {model : string, name : string, what : string, constants : (string * string) list, checked : string list,
                        verdict : string, states : string}
  val modelsDir = "tests/concurrency/models/"
  val configurationsFile = modelsDir ^ "configurations.tsv"

  fun split (separator, s) =
    let
      val n = size separator
      fun go (i, from) =
        if i + n > size s then [String.extract (s, from, NONE)]
        else if String.substring (s, i, n) = separator then String.substring (s, from, i - from) :: go (i + n, i + n)
        else go (i + 1, from)
    in go (0, 0) end

  fun configuration [model, name, what, constants, checked, verdict, states, _] : configuration =
        let
          fun binding b = case split (" = ", b) of
                            [x, v] => (x, v)
                          | _ => raise Failed (configurationsFile ^ ": " ^ model ^ " " ^ name ^ ": not a constant: " ^ b)
        in
          {model = model, name = name, what = what,
           constants = if constants = "-" then [] else List.map binding (split ("; ", constants)),
           checked = String.tokens (fn c => c = #" ") checked, verdict = verdict, states = states}
        end
    | configuration _ = raise Failed configurationsFile
  fun configurations () =
    List.map configuration
      (rows (configurationsFile, ["model", "configuration", "what", "constants", "checked", "verdict", "states", "note"]))
  fun isDefaults (c : configuration) = #what c = "defaults"

  (* a configuration as it is run: the constants and the safety properties
     its model's line `defaults` gives, where it says nothing else *)
  fun resolve (all : configuration list) (c : configuration) : configuration =
    let
      val d = case List.filter (fn d => isDefaults d andalso #model d = #model c) all of
                [d] => d
              | _ => raise Failed (configurationsFile ^ ": " ^ #model c ^ " has no line defaults, or two")
      fun known (x, _) = need (List.exists (fn (y, _) => x = y) (#constants d), #model c ^ " " ^ #name c ^ ": no constant " ^ x)
      val () = List.app known (#constants c)
      fun value (x, v) = (x, getOpt (Option.map #2 (List.find (fn (y, _) => x = y) (#constants c)), v))
    in
      {model = #model c, name = #name c, what = #what c, constants = List.map value (#constants d),
       checked = if #checked c = ["safety"] then #checked d else #checked c, verdict = #verdict c, states = #states c}
    end

  (* ---- a checker *)
  (* what a model's file calls a run; the checkers write beside it, so each
     run has a directory with a copy of it *)
  fun file "Suspend" = "Suspend.pml"
    | file model = model ^ ".tla"
  fun checker (c : configuration) = if String.isSuffix ".pml" (file (#model c)) then "spin" else "tlc"

  (* the text of `s` after its last `start` and until `stop` *)
  fun between (start, stop, s) =
    case split (start, s) of
      [_] => NONE
    | pieces => (case split (stop, List.last pieces) of [_] => NONE | x :: _ => SOME x | [] => NONE)
  fun reported (text, holds, states) = if holds then ("holds", getOpt (states, "?")) else (text, "-")

  (* TLC: the configuration as a file of its own. A run that must find
     something has one worker, since the first of several violations TLC
     meets is then always the same one. The option of its statistics keeps
     it from reporting to its makers *)
  fun tlc (dir, c : configuration) =
    let
      val live = case #checked c of "live" :: _ => true | _ => false
      fun has w = List.exists (fn x => x = w) (#checked c)
      val names = List.filter (fn x => not (List.exists (fn y => x = y) ["live", "SYMMETRY", "DEADLOCK"])) (#checked c)
      val () = write (dir ^ "/run.cfg",
                      "SPECIFICATION " ^ (if live then "FairSpec" else "Spec") ^ "\nCONSTANTS\n"
                      ^ String.concat (List.map (fn (x, v) => "  " ^ x ^ " = " ^ v ^ "\n") (#constants c))
                      ^ (if has "SYMMETRY" then "SYMMETRY Sym\n" else "")
                      ^ (if live then "PROPERTIES " else "INVARIANTS ") ^ String.concatWith " " names ^ "\n")
      val out = dir ^ "/out"
      (* TLC unpacks the modules of its library there, each time anew: in one
         directory for all, which is the system's unless it is told, one of two
         at once reads what the other is writing *)
      val modules = dir ^ "/modules"
      val () = mkdirs modules
      val code = exec {cmd = ["java", "-XX:+UseParallelGC", "-Xmx4g", "-Dutil.ExecutionStatisticsCollector.id=NO_STATISTICS",
                              "-Djava.io.tmpdir=" ^ modules,
                              "-cp", env ("TLA_TOOLS", ""), "tlc2.TLC", "-workers", if #verdict c = "holds" then "2" else "1",
                              "-metadir", dir ^ "/states", "-config", "run.cfg"]
                             @ (if has "DEADLOCK" then [] else ["-deadlock"]) @ [file (#model c)],
                       dir = SOME dir, stdin = "", stdout = out, stderr = out, timeout = 1800}
      val () = (rmTree (dir ^ "/states"); rmTree modules)
      val said = read out
      val violated = between ("Error: Invariant ", " is violated", said)
      val holds = code = 0 andalso String.isSubstring "Model checking completed. No error has been found." said
                  andalso String.isSubstring " distinct states found, 0 states left on queue." said
      val text =
        if isSome violated then "violated " ^ valOf violated
        else if String.isSubstring "Error: Deadlock reached." said then "deadlock"
        else if String.isSubstring "Error: Temporal properties were violated." said then "unlive"
        else "no verdict, exit " ^ Int.toString code
    in reported (text, holds, between (" states generated, ", " distinct states found, 0 states left on queue.", said)) end

  (* Spin: it writes the search as a C program, which searches all states *)
  fun spin (dir, c : configuration) =
    let
      val live = #checked c = ["live"]
      val out = dir ^ "/out"
      fun step (name, cmd) =
        let val code = exec {cmd = cmd, dir = SOME dir, stdin = "", stdout = out, stderr = out, timeout = 600}
        in need (code = 0, name ^ " ended with " ^ Int.toString code ^ ": " ^ firstNonEmpty out) end
      val () = step ("spin", [env ("SPIN", "spin")] @ List.map (fn (x, v) => "-D" ^ x ^ "=" ^ v) (#constants c) @ ["-a", file (#model c)])
      val () = step ("the C compiler", [env ("CC", "cc"), "-O2", "-w", if live then "-DNP" else "-DSAFETY", "-o", "pan", "pan.c"])
      val () = step ("the search", [dir ^ "/pan"] @ (if live then ["-l"] else []) @ ["-m1000000"])
      val said = read out
      val holds = String.isSubstring "errors: 0\n" said andalso not (String.isSubstring "Search not completed" said)
                  andalso not (String.isSubstring "max search depth too small" said)
    in
      reported (case between ("assertion violated ", " (at depth", said) of
                  SOME a => "violated " ^ a
                | NONE => "no verdict: " ^ firstNonEmpty out,
                holds, case split (" states, stored", said) of
                         stored :: _ :: _ => SOME (List.last (String.tokens Char.isSpace stored))
                       | _ => NONE)
    end

  (* one configuration: what is wrong with it, if anything *)
  fun check (c : configuration) =
    let
      val dir = run ^ "/concurrency/models/" ^ #model c ^ "/" ^ #name c
      val () = (rmTree dir; mkdirs dir; write (dir ^ "/" ^ file (#model c), read (fromRoot (modelsDir ^ file (#model c)))))
      val (verdict, states) = if checker c = "spin" then spin (dir, c) else tlc (dir, c)
      fun show (v, s) = if s = "-" then v else v ^ ", " ^ s ^ " states"
    in
      if (verdict, states) = (#verdict c, #states c) then NONE
      else SOME (show (verdict, states) ^ ", not " ^ show (#verdict c, #states c) ^ "; see " ^ dir ^ "/out")
    end
    handle Failed why => SOME why

  fun model (name, wanted) =
    let
      val all = configurations ()
      val mine = List.filter (fn c => #model c = name andalso not (isDefaults c)
                                      andalso (null wanted orelse List.exists (fn w => w = #name c) wanted)) all
      val () = need (not (null mine), "no such configuration of " ^ name ^ " in " ^ configurationsFile)
      fun one c =
        case check (resolve all c) of
          NONE => say ("ok " ^ name ^ " " ^ #name c ^ ": " ^ #verdict c ^ "\n")
        | SOME why => say ("FAIL " ^ name ^ " " ^ #name c ^ ": " ^ why ^ "\n")
    in List.app one mine; say (Int.toString (length mine) ^ " configurations of " ^ name ^ "\n") end

  (* ---- the litmus tests *)
  val litmusDir = "tests/concurrency/litmus/"
  val verdictsFile = litmusDir ^ "verdicts.tsv"
  fun verdicts () = rows (verdictsFile, ["test", "verdict", "reached"])

  (* herd7's list of the final states a machine allows, and how many of them
     are the outcome. A test is forbidden for a reason only where the
     writes it is about were seen: `reached`, all of whose parts one state
     of the list must hold *)
  fun litmusTest [test, verdict, reached] =
        let
          val dir = run ^ "/concurrency/models/litmus"
          val out = dir ^ "/" ^ test ^ ".out"
          val code = exec {cmd = [env ("HERD7", "herd7"), fromRoot (litmusDir ^ test ^ ".litmus")], dir = SOME dir, stdin = "",
                           stdout = out, stderr = out, timeout = 120}
          val said = lines (read out)
          val observed = List.mapPartial (fn l => case String.tokens (fn c => c = #" ") l of
                                                    "Observation" :: _ :: how :: _ => SOME how
                                                  | _ => NONE) said
          fun holds state = List.all (fn part => String.isSubstring part state) (String.tokens (fn c => c = #"&") reached)
          val got = case (code, observed) of
                      (0, ["Never"]) => if List.exists holds said then "forbidden" else "forbidden and vacuous, no state with " ^ reached
                    | (0, [_]) => "allowed"
                    | _ => "no verdict, exit " ^ Int.toString code ^ ": " ^ firstNonEmpty out
        in if got = verdict then () else say ("FAIL " ^ test ^ ": " ^ got ^ ", not " ^ verdict ^ "\n") end
    | litmusTest _ = ()
  fun litmus wanted =
    let
      val mine = List.filter (fn r => null wanted orelse List.exists (fn w => w = hd r) wanted) (verdicts ())
      val () = need (not (null mine), "no such test in " ^ verdictsFile)
      val () = mkdirs (run ^ "/concurrency/models/litmus")
    in List.app litmusTest mine; say (Int.toString (length mine) ^ " litmus tests\n") end

  val capabilities =
    [{name = "tlc", probe = "command -v java && test -r \"$TLA_TOOLS\" && java -cp \"$TLA_TOOLS\" tlc2.TLC -h 2>&1 | grep -q 'model checking'",
      hint = "install a Java runtime (apt: default-jre-headless), fetch tla2tools.jar of release v1.7.4 of github.com/tlaplus/tlaplus, "
             ^ "and set TLA_TOOLS to its path"},
     {name = "spin", probe = "command -v \"${SPIN:-spin}\"",
      hint = "install Spin 6.5.2 (apt: spin; or github.com/nimble-code/Spin, built with make), or name it in SPIN"},
     {name = "herd7", probe = "command -v \"${HERD7:-herd7}\"",
      hint = "install herd7 7.58 (opam install herdtools7.7.58), or name it in HERD7"}]

  (* ---- the tables against the files, without a checker *)
  fun distinct (file, names) =
    ignore (List.foldl (fn (n, seen) => (need (not (List.exists (fn m => m = n) seen), file ^ ": " ^ n ^ " twice"); n :: seen)) [] names)
  fun tables () =
    let
      val all = configurations ()
      val () = distinct (configurationsFile, List.map (fn c => #model c ^ " " ^ #name c) all)
      fun line (c : configuration) =
        let
          val _ = resolve all c
          val at = #model c ^ " " ^ #name c
          val fails = #verdict c <> "holds"
        in
          need (exists (fromRoot (modelsDir ^ file (#model c))), at ^ ": no " ^ modelsDir ^ file (#model c));
          need (isDefaults c orelse case #what c of
                                      "holds" => not fails
                                    | "seed" => fails
                                    | "target" => fails
                                    | "other" => true
                                    | _ => false,
                at ^ ": " ^ #verdict c ^ " is no verdict of " ^ #what c);
          need (fails = (#states c = "-"), at ^ ": a number of states goes with holds")
        end
      val () = List.app line all
      val models = List.map (fn c => file (#model c)) (List.filter isDefaults all)
      fun seeded (c : configuration) =
        need (List.exists (fn s => #model s = #model c andalso #what s = "seed") all, #model c ^ " has no seed")
      val () = List.app seeded (List.filter isDefaults all)
      val () = need (sort ("configurations.tsv" :: models) = sort (entries (fromRoot modelsDir)),
                     modelsDir ^ " holds other files than the models of configurations.tsv")
      val tests = List.map hd (verdicts ())
      val () = distinct (verdictsFile, tests)
      fun verdict [test, v, reached] =
            need (v = "allowed" andalso reached = "-" orelse v = "forbidden" andalso reached <> "-", verdictsFile ^ ": " ^ test)
        | verdict _ = ()
      val () = List.app verdict (verdicts ())
      val () = need (sort ("verdicts.tsv" :: List.map (fn t => t ^ ".litmus") tests) = sort (entries (fromRoot litmusDir)),
                     litmusDir ^ " holds other files than the tests of verdicts.tsv")
    in say (Int.toString (length all - length models) ^ " configurations of " ^ Int.toString (length models) ^ " models and "
            ^ Int.toString (length tests) ^ " litmus tests\n") end
end
