(* The levels: milestone within campaign within nightly, by rule, and the
   milestone's budget. *)
structure Levels :> LEVELS =
struct
  datatype kind = Always | Small | Check of string | Way of string | Other
  type rules = {kind : string -> kind, host : {tags : string list, requires : string list} -> bool}
  val noRules = {kind = fn _ => Other, host = fn _ => false} : rules

  (* a test the file names, its CPU and why *)
  type named = {path : string, cpu : real, ids : string}
  type suite = {baseTests : int, baseCpu : real, tests : int, cpu : real}
  type record = {budget : real, threshold : real, suites : suite StringMap.map, slow : real StringMap.map,
                 heavy : real StringMap.map, fault : named list, catch : named list, pair : named list,
                 order : (string * real) list, rotate : (string * real) list}

  val empty = {budget = 0.0, threshold = 0.0, suites = StringMap.empty, slow = StringMap.empty, heavy = StringMap.empty, fault = [],
               catch = [], pair = [], order = [], rotate = []} : record

  fun budget (r : record) = #budget r
  fun threshold (r : record) = #threshold r

  fun parse text =
    let
      val budget = ref 0.0 and threshold = ref 0.0 and suites = ref StringMap.empty and slow = ref StringMap.empty
      val heavy = ref StringMap.empty
      val fault = ref [] and catch = ref [] and pair = ref [] and order = ref [] and rotate = ref []
      fun bad (n, why) = raise Fail ("line " ^ Int.toString n ^ ": " ^ why)
      fun num n s =
        case Real.fromString s of
          SOME r => if Real.isFinite r andalso r >= 0.0 then r else bad (n, s ^ " is not a non-negative finite number of seconds")
        | NONE => bad (n, s ^ " is not a number of seconds")
      fun count n s =
        (case Int.fromString s of
           SOME i => if i >= 0 then i else bad (n, s ^ " is not a non-negative number of tests")
         | NONE => bad (n, s ^ " is not a number of tests"))
        handle Overflow => bad (n, s ^ " is not a number of tests")
      fun one (raw, n) =
        let val l = if String.isSuffix "\r" raw then String.substring (raw, 0, size raw - 1) else raw
        in
          (if l = "" orelse String.isPrefix "#" l then ()
           else
             case String.fields (fn c => c = #"\t") l of
               ["budget", c] => budget := num n c
             | ["threshold", c] => threshold := num n c
             | ["suite", s, bt, bc, t, c] =>
                 suites := StringMap.insert (!suites, s, {baseTests = count n bt, baseCpu = num n bc, tests = count n t,
                                                         cpu = num n c})
             | ["slow", p, c] => slow := StringMap.insert (!slow, p, num n c)
             | ["cpu", p, c] => heavy := StringMap.insert (!heavy, p, num n c)
             | ["fault", p, c, ids] => fault := {path = p, cpu = num n c, ids = ids} :: !fault
             | ["catch", p, c, ids] => catch := {path = p, cpu = num n c, ids = ids} :: !catch
             | ["pair", p, c] => pair := {path = p, cpu = num n c, ids = ""} :: !pair
             | ["order", p, c] => order := (p, num n c) :: !order
             | ["rotate", p, c] => rotate := (p, num n c) :: !rotate
             | _ => bad (n, "not a line budget, threshold, suite, slow, cpu, fault, catch, pair, order or rotate with its fields");
           n + 1)
        end
      val _ = List.foldl one 1 (String.fields (fn c => c = #"\n") text)
    in
      {budget = !budget, threshold = !threshold, suites = !suites, slow = !slow, heavy = !heavy, fault = rev (!fault),
       catch = rev (!catch), pair = rev (!pair), order = rev (!order), rotate = rev (!rotate)}
    end

  fun read file =
    let
      val s = TextIO.openIn file handle IO.Io _ => raise Fail ("cannot read " ^ file)
      val text = TextIO.inputAll s handle e => (TextIO.closeIn s handle _ => (); raise e)
      val () = TextIO.closeIn s
    in parse text handle Fail m => raise Fail (file ^ ": " ^ m) end

  fun select "check" = "tag:campaign | tag:check"
    | select "nightly" = "tag:check | tag:nightly"
    | select name = "tag:" ^ name

  fun has (xs, x) = List.exists (fn y => y = x) xs

  fun strict (name, tags) = has (["milestone", "campaign", "check"], name) andalso has (tags, "check")

  fun mean (c, n) = if n > 0 then c / real n else 0.0
  (* the CPU from which a test outside the base's rule has a line of its own *)
  val heavyAt = 10.0
  fun sum xs = List.foldl op+ 0.0 xs
  fun cleanReal r = if Real.isFinite r andalso r >= 0.0 then r else 0.0
  fun fix r = Real.fmt (StringCvt.FIX (SOME 1)) (cleanReal r)

  (* where a test is: in the level campaign, of check there too, and its
     kind *)
  type place = {campaign : bool, check : bool, nightly : bool, host : bool, kind : kind}

  (* the places of tests: a host's test is one the rules call so, or one
     that waits for a host's test, which cannot run without the host;
     computed iteratively via reverse reachability so deep chains and cycles
     are both exact and stack-safe *)
  fun places (rules : rules, after) (tv : {path : string, meta : Test.meta, leaf : 'a} vector) : place vector =
    let
      val n = Vector.length tv
      val index = Vector.foldli (fn (i, {path, ...} : {path : string, meta : Test.meta, leaf : 'a}, m) =>
                                   StringMap.insert (m, path, i))
                                StringMap.empty tv
      val waiters = Array.array (n, [] : int list)
      val isHost = Array.array (n, false)
      val initStack = ref ([] : int list)
      val () = Vector.appi (fn (i, {meta, leaf, ...}) =>
                              (if #host rules {tags = #tags meta, requires = #requires meta} then
                                 (Array.update (isHost, i, true); initStack := i :: !initStack)
                               else ();
                               List.app (fn p =>
                                           case StringMap.find (index, p) of
                                             SOME j => Array.update (waiters, j, i :: Array.sub (waiters, j))
                                           | NONE => ())
                                        (after leaf)))
                           tv
      fun propagate [] = ()
        | propagate (j :: stack) =
            let
              val nextStack =
                List.foldl (fn (i, stk) =>
                              if Array.sub (isHost, i) then stk
                              else (Array.update (isHost, i, true); i :: stk))
                           stack (Array.sub (waiters, j))
            in propagate nextStack end
      val () = propagate (!initStack)
    in
      Vector.mapi (fn (i, {path, meta : Test.meta, ...}) =>
                     let
                       val tags = #tags meta
                       val nightly = has (tags, "check") orelse has (tags, "nightly")
                       val h = Array.sub (isHost, i)
                       val campaign = nightly andalso not (has (tags, "measure")) andalso not h
                     in {campaign = campaign, check = campaign andalso has (tags, "check"), nightly = nightly, host = h,
                         kind = #kind rules path} end)
                  tv
    end

  fun programOf (k : kind) = case k of Check p => SOME p | Way p => SOME p | _ => NONE

  (* the tests of each program of check, by their indices *)
  fun programs (places : place vector) =
    Vector.foldli (fn (i, {check, kind, ...} : place, m) =>
                     case (check, programOf kind) of
                       (true, SOME p) => StringMap.insert (m, p, i :: getOpt (StringMap.find (m, p), []))
                     | _ => m)
                  StringMap.empty places

  (* the milestone's parts and each test's levels *)
  type plan = {campaign : bool vector, milestone : bool vector, nightly : bool vector, host : bool vector,
               predict : int -> real,
               base : int * real, named : int * real, waited : int * real, chosen : string list, orderCpu : real,
               orderAll : int, window : string list, windowCpu : real, ring : int, worst : real, total : real,
               stale : string list, staleSlow : int, outside : (string * string) list}

  (* the places of tests, which of check are in the base and named, and
     the CPU the file predicts of each, by index *)
  fun predictor (rules, r : record, after) (tv : {path : string, meta : Test.meta, leaf : 'a} vector) =
    let
      val places = places (rules, after) tv
      fun pathOf i = #path (Vector.sub (tv, i))
      val namedCpu = List.foldl (fn ({path, cpu, ...} : named, m) => StringMap.insert (m, path, cpu)) StringMap.empty
                                (#fault r @ #catch r @ #pair r)
      fun checkOf i = #check (Vector.sub (places, i))
      fun inBase i =
        checkOf i andalso (case #kind (Vector.sub (places, i)) of
                             Always => true
                           | Small => not (StringMap.member (#slow r, pathOf i))
                           | _ => false)
      fun isNamed i = checkOf i andalso StringMap.member (namedCpu, pathOf i)
      (* the CPU predicted of a test: its line's, or its suite's mean in the
         base or in all, or the mean of all suites *)
      val (bt, bc, at, ac) = StringMap.foldl (fn ({baseTests, baseCpu, tests, cpu}, (bt, bc, at, ac)) =>
                                                 (bt + baseTests, bc + baseCpu, at + tests, ac + cpu))
                                             (0, 0.0, 0, 0.0) (#suites r)
      fun suiteOf i = let val {path, meta, ...} = Vector.sub (tv, i) in Costs.suite {path = path, tags = #tags meta} end
      fun predict i =
        case StringMap.find (namedCpu, pathOf i) of
          SOME c => c
        | NONE =>
            case (case StringMap.find (#slow r, pathOf i) of NONE => StringMap.find (#heavy r, pathOf i) | c => c) of
              SOME c => c
            | NONE =>
                case (inBase i, StringMap.find (#suites r, suiteOf i)) of
                  (true, SOME {baseTests, baseCpu, ...}) => if baseTests > 0 then mean (baseCpu, baseTests) else mean (bc, bt)
                | (true, NONE) => mean (bc, bt)
                | (false, SOME {tests, cpu, ...}) => if tests > 0 then mean (cpu, tests) else mean (ac, at)
                | (false, NONE) => mean (ac, at)
    in {places = places, inBase = inBase, isNamed = isNamed, predict = predict} end

  fun plan {rules, record = r : record, seed, after} (tests : {path : string, meta : Test.meta, leaf : 'a} list) : plan =
    let
      val tv = Vector.fromList tests
      val {places, inBase, isNamed, predict} = predictor (rules, r, after) tv
      fun pathOf i = #path (Vector.sub (tv, i))
      fun checkOf i = #check (Vector.sub (places, i))
      val n = Vector.length tv
      val idx = List.tabulate (n, fn i => i)
      (* the tests a set of tests waits for, and those they wait for *)
      val index = Vector.foldli (fn (i, {path, ...} : {path : string, meta : Test.meta, leaf : 'a}, m) => StringMap.insert (m, path, i))
                                StringMap.empty tv
      fun closure (start, from) =
        let
          val seen = Array.array (n, false)
          val () = List.app (fn i => Array.update (seen, i, true)) start
          fun go ([], acc) = acc
            | go (i :: rest, acc) =
                let val next = List.mapPartial (fn p => case StringMap.find (index, p) of
                                                          SOME j => if Array.sub (seen, j) then NONE
                                                                    else (Array.update (seen, j, true); SOME j)
                                                        | NONE => NONE)
                                               (after (#leaf (Vector.sub (tv, i))))
                in go (next @ rest, next @ acc) end
        in go (from, []) end
      val fixedIdx = List.filter (fn i => inBase i orelse isNamed i) idx
      val (baseIdx, namedIdx) = List.partition inBase fixedIdx
      val baseCpu = sum (List.map predict baseIdx)
      val namedOnly = sum (List.map predict namedIdx)
      (* what the base and the named wait for, outside them *)
      val waitedIdx = closure (fixedIdx, fixedIdx)
      (* the programs, the CPU of each by its line or the mean of the lines;
         what their tests wait for outside the rest (a suite's @setup), once *)
      val progs = programs places
      val progIdx = List.concat (StringMap.values progs)
      val sharedIdx = closure (fixedIdx @ waitedIdx @ progIdx, progIdx)
      val waitedCpu = sum (List.map predict waitedIdx)
      val sharedCpu = sum (List.map predict sharedIdx)
      val fixed = baseCpu + namedOnly + waitedCpu
      val recorded = StringMap.fromList (#order r @ #rotate r)
      val progMean = mean (sum (List.map #2 (#order r @ #rotate r)), length (#order r) + length (#rotate r))
      fun progCpu p = cleanReal (getOpt (StringMap.find (recorded, p), progMean))
      fun fill ([], room, acc) = (rev acc, room)
        | fill (p :: rest, room, acc) =
            let val c = progCpu p
            in if room > 0.0 andalso c <= room then fill (rest, room - c, p :: acc) else fill (rest, room, acc) end
      val orderProgs = List.filter (fn p => StringMap.member (progs, p)) (List.map #1 (#order r))
      (* no program when what they wait for does not fit *)
      val (chosen, room) = fill (orderProgs, #budget r - fixed - sharedCpu, [])
      (* the ring of the programs that rotate: the file's order, then the new
         ones by name *)
      val inOrder = StringSet.fromList (List.map #1 (#order r))
      val inFile = StringSet.union (inOrder, StringSet.fromList (List.map #1 (#rotate r)))
      val ring = Vector.fromList (List.filter (fn p => StringMap.member (progs, p) andalso not (StringSet.member (inOrder, p)))
                                              (List.map #1 (#rotate r))
                                  @ List.filter (fn p => not (StringSet.member (inFile, p))) (StringMap.keys progs))
      val m = Vector.length ring
      val cpus = Vector.map progCpu ring
      (* the most CPU any window of k programs of the ring takes *)
      fun worst k =
        if k <= 0 then 0.0
        else
          let
            val first = sum (List.tabulate (k, fn j => Vector.sub (cpus, j)))
            fun go (i, s, w) = if i >= m then w
                               else let val s' = s - Vector.sub (cpus, i) + Vector.sub (cpus, (i + k) mod m)
                                    in go (i + 1, s', Real.max (w, s')) end
          in go (0, first, first) end
      (* worst k is non-decreasing in k for non-negative costs: binary search in O(m log m) *)
      fun widest () =
        let
          fun bsearch (lo, hi) =
            if lo >= hi then lo
            else
              let val mid = lo + (hi - lo + 1) div 2
              in if worst mid <= room then bsearch (mid, hi) else bsearch (lo, mid - 1) end
          val bestK = bsearch (0, m)
        in (bestK, worst bestK) end
      val (k, most) = if m = 0 orelse room <= 0.0 orelse #budget r - fixed - sharedCpu <= 0.0 then (0, 0.0) else widest ()
      val start =
        if m = 0 then 0
        else
          let
            val mInf = IntInf.fromInt m
            val sInf = IntInf.mod (IntInf.abs (IntInf.fromInt seed), mInf)
          in IntInf.toInt (IntInf.mod (IntInf.* (sInf, IntInf.fromInt k), mInf)) end
      val window = List.tabulate (k, fn j => Vector.sub (ring, (start + j) mod m))
      val picked' = chosen @ window
      val picked = StringSet.fromList picked'
      fun inPrograms i =
        checkOf i andalso (case programOf (#kind (Vector.sub (places, i))) of SOME p => StringSet.member (picked, p) | NONE => false)
      val programIdx = List.filter inPrograms idx
      val milestone = Array.array (n, false)
      val () = List.app (fn i => Array.update (milestone, i, true))
                        (fixedIdx @ waitedIdx @ programIdx @ closure (fixedIdx @ waitedIdx @ programIdx, programIdx))
      val milestone = Array.vector milestone
      (* a test of campaign that waits for one that is not *)
      val campaign = Vector.map #campaign places
      val outside =
        List.concat (List.map (fn i => if not (Vector.sub (campaign, i)) then []
                                       else List.mapPartial (fn p => case StringMap.find (index, p) of
                                                                       SOME j => if Vector.sub (campaign, j) then NONE
                                                                                 else SOME (pathOf i, p)
                                                                     | NONE => NONE)
                                                            (after (#leaf (Vector.sub (tv, i)))))
                              idx)
      (* what the file names that the level does not have *)
      val checked = List.foldl (fn (i, s) => StringSet.add (s, pathOf i)) StringSet.empty
                               (List.filter checkOf (List.tabulate (n, fn i => i)))
      val stale =
        List.concat (List.map (fn (what, lines) =>
                                 List.mapPartial (fn {path, ...} : named =>
                                                    if StringSet.member (checked, path) then NONE
                                                    else SOME (what ^ " " ^ path ^ " is no test of check in the level campaign"))
                                                 lines)
                              [("fault", #fault r), ("catch", #catch r), ("pair", #pair r)])
        @ List.mapPartial (fn (p, _) => if StringMap.member (progs, p) then NONE
                                        else SOME ("order " ^ p ^ " is no program with tests of check in the level campaign"))
                          (#order r)
      val smallChecked = List.foldl (fn (i, s) => StringSet.add (s, pathOf i)) StringSet.empty
                                    (List.filter (fn i => checkOf i andalso #kind (Vector.sub (places, i)) = Small)
                                                 (List.tabulate (n, fn i => i)))
      val staleSlow = StringMap.foldli (fn (p, _, c) => if StringSet.member (smallChecked, p) then c else c + 1) 0 (#slow r)
    in
      {campaign = campaign, milestone = milestone, nightly = Vector.map #nightly places, host = Vector.map #host places,
       predict = predict, base = (length baseIdx, baseCpu), named = (length namedIdx, namedOnly),
       waited = (length waitedIdx + (if null picked' then 0 else length sharedIdx),
                 waitedCpu + (if null picked' then 0.0 else sharedCpu)),
       chosen = chosen, orderCpu = sum (List.map progCpu chosen), orderAll = length orderProgs, window = window,
       windowCpu = sum (List.map progCpu window), ring = m, worst = most,
       total = fixed + (if null picked' then 0.0 else sharedCpu) + sum (List.map progCpu chosen)
               + sum (List.map progCpu window),
       stale = stale, staleSlow = staleSlow, outside = outside}
    end

  fun cost {rules, record, after} (tests : {path : string, meta : Test.meta, leaf : 'a} list) =
    let
      val tv = Vector.fromList tests
      val {predict, ...} = predictor (rules, record, after) tv
      val index = Vector.foldli (fn (i, {path, ...} : {path : string, meta : Test.meta, leaf : 'a}, m) =>
                                   StringMap.insert (m, path, i))
                                StringMap.empty tv
    in fn path => case StringMap.find (index, path) of SOME i => predict i | NONE => 0.0 end

  fun tag (args as {after, ...}) (tests : {path : string, meta : Test.meta, leaf : 'a} list) =
    let
      val p = plan args tests
      fun add (tags, t, yes) = if yes andalso not (has (tags, t)) then tags @ [t] else tags
      (* the level quick: the tests the inventory tags so, and those they
         wait for, which a run of it runs too (lang/test/X's compile) *)
      val tv = Vector.fromList tests
      val index = Vector.foldli (fn (i, {path, ...} : {path : string, meta : Test.meta, leaf : 'a}, m) =>
                                   StringMap.insert (m, path, i))
                                StringMap.empty tv
      val quick = Array.array (Vector.length tv, false)
      val initQuick =
        Vector.foldli (fn (i, {meta : Test.meta, ...}, acc) =>
                         if has (#tags meta, "quick") then (Array.update (quick, i, true); i :: acc)
                         else acc)
                      [] tv
      fun markAll [] = ()
        | markAll (i :: stack) =
            let
              val nextStack =
                List.foldl (fn (q, stk) =>
                              case StringMap.find (index, q) of
                                SOME j => if Array.sub (quick, j) then stk
                                          else (Array.update (quick, j, true); j :: stk)
                              | NONE => stk)
                           stack (after (#leaf (Vector.sub (tv, i))))
            in markAll nextStack end
      val () = markAll initQuick
    in
      List.rev (#2 (List.foldl (fn ({path, meta : Test.meta, leaf}, (i, acc)) =>
                                  let
                                    val tags = add (add (add (add (#tags meta, "campaign", Vector.sub (#campaign p, i)),
                                                              "milestone", Vector.sub (#milestone p, i)),
                                                         "flaky", Vector.sub (#host p, i)),
                                                    "quick", Array.sub (quick, i))
                                  in
                                    (i + 1, {path = path, leaf = leaf,
                                             meta = {tags = tags, timeout = #timeout meta, requires = #requires meta,
                                                     needs = #needs meta, cpus = #cpus meta, memory = #memory meta,
                                                     pending = #pending meta}}
                                            :: acc)
                                  end)
                               (0, []) tests))
    end

  fun right (w, s) = StringCvt.padLeft #" " w s
  fun left (w, s) = StringCvt.padRight #" " w s

  fun report {rules, record = r : record, seed, after, tests : {path : string, meta : Test.meta, leaf : 'a} list} =
    let
      val p = plan {rules = rules, record = r, seed = seed, after = after} tests
      val tv = Vector.fromList tests
      fun tagged (i, t) = has (#tags (#meta (Vector.sub (tv, i))), t)
      val n = Vector.length tv
      val idx = List.tabulate (n, fn i => i)
      fun level (name, inIt) =
        let val is = List.filter inIt idx
        in (name, length is, sum (List.map (#predict p) is)) end
      val levels =
        [level ("quick", fn i => tagged (i, "quick")),
         ("milestone", length (List.filter (fn i => tagged (i, "milestone")) idx), #total p),
         level ("campaign", fn i => tagged (i, "campaign")),
         level ("nightly", fn i => tagged (i, "check") orelse tagged (i, "nightly"))]
      val notCampaign = List.filter (fn i => tagged (i, "milestone") andalso not (tagged (i, "campaign"))) idx
      val notNightly = List.filter (fn i => tagged (i, "campaign") andalso not (tagged (i, "check") orelse tagged (i, "nightly")))
                                   idx
      val fixed = #2 (#base p) + #2 (#named p) + #2 (#waited p)
      val over = #total p > #budget r
      fun pathOf i = #path (Vector.sub (tv, i))
      val fails =
        List.map (fn i => "FAIL milestone: " ^ pathOf i ^ " is in the level milestone and not in campaign") notCampaign
        @ List.map (fn i => "FAIL campaign: " ^ pathOf i ^ " is in the level campaign and not in nightly") notNightly
        @ List.map (fn (a, b) => "FAIL campaign: " ^ a ^ " waits for " ^ b ^ ", which is not in campaign") (#outside p)
        @ List.map (fn s => "FAIL stale: " ^ s) (#stale p)
        @ (if over then ["FAIL budget: the level milestone is predicted at " ^ fix (#total p) ^ " s of CPU, over its budget of "
                         ^ fix (#budget r) ^ " s (its base and named tests and what they wait for alone " ^ fix fixed ^ " s)"]
           else [])
      val table =
        left (11, "level") ^ right (8, "tests") ^ right (12, "CPU s") ^ "\n"
        ^ String.concat (List.map (fn (name, k, c) =>
                                     left (11, name) ^ right (8, Int.toString k) ^ right (12, fix c)
                                     ^ (if name = "milestone" then "  of a budget of " ^ fix (#budget r) ^ " s"
                                                                   ^ (if over then ": over it" else ": within it")
                                        else "")
                                     ^ "\n")
                                  levels)
      val parts =
        "\nThe level milestone, by seed " ^ Int.toString seed ^ ":\n"
        ^ "  " ^ left (40, "base (threshold " ^ fix (#threshold r) ^ " s)") ^ right (8, Int.toString (#1 (#base p)))
        ^ " tests" ^ right (10, fix (#2 (#base p))) ^ " s\n"
        ^ "  " ^ left (40, "named (faults, catchers, pairs)") ^ right (8, Int.toString (#1 (#named p))) ^ " tests"
        ^ right (10, fix (#2 (#named p))) ^ " s\n"
        ^ "  " ^ left (40, "what they wait for") ^ right (8, Int.toString (#1 (#waited p))) ^ " tests"
        ^ right (10, fix (#2 (#waited p))) ^ " s\n"
        ^ "  " ^ left (40, "programs of the order") ^ right (8, Int.toString (length (#chosen p))) ^ " of "
        ^ Int.toString (#orderAll p) ^ right (7, fix (#orderCpu p)) ^ " s\n"
        ^ "  " ^ left (40, "window of the programs that rotate") ^ right (8, Int.toString (length (#window p))) ^ " of "
        ^ Int.toString (#ring p) ^ right (7, fix (#windowCpu p)) ^ " s (any window at most " ^ fix (#worst p) ^ " s)\n"
        ^ (if null (#window p) then "" else "  window: " ^ String.concatWith " " (#window p) ^ "\n")
        ^ (if #staleSlow p = 0 then ""
           else "  " ^ Int.toString (#staleSlow p) ^ " lines slow name no small test of check: bin/rune-test levels --write\n")
    in
      {text = table ^ parts ^ String.concat (List.map (fn l => l ^ "\n") fails)
              ^ "levels: " ^ Int.toString (length fails) ^ " problems\n",
       ok = null fails}
    end

  val head =
    "# The levels of the tests (docs/testing.md, Levels; lib/test/runner/levels_sig.sml): the budget of the level\n\
    \# milestone and its threshold, the tests and programs it names, and the CPU of record from which\n\
    \# bin/rune-test levels predicts each level's CPU. Written by bin/rune-test levels --write; the lines fault,\n\
    \# catch, pair, order and rotate are kept from the file before, their CPU made anew (the catalogued faults,\n\
    \# the mutants' cheapest catchers, E3's pairs and order: docs/plans/testing/testing-time.md, D4 and M4).\n"

  fun write {rules, record = r : record, after, tests : {path : string, meta : Test.meta, leaf : 'a} list, cpu, source} =
    let
      val tv = Vector.fromList tests
      val places = places (rules, after) tv
      val n = Vector.length tv
      val idx = List.tabulate (n, fn i => i)
      fun pathOf i = #path (Vector.sub (tv, i))
      fun cpuOf i = Option.map cleanReal (cpu (pathOf i))
      fun own i = getOpt (cpuOf i, 0.0)
      fun checkOf i = #check (Vector.sub (places, i))
      fun kindOf i = #kind (Vector.sub (places, i))
      (* the tests a test waits for, and those they wait for *)
      val index = Vector.foldli (fn (i, {path, ...} : {path : string, meta : Test.meta, leaf : 'a}, m) =>
                                   StringMap.insert (m, path, i))
                                StringMap.empty tv
      fun waits i =
        let
          fun go ([], seen) = seen
            | go (p :: rest, seen) =
                case StringMap.find (index, p) of
                  SOME j => if IntSet.member (seen, j) then go (rest, seen)
                            else go (after (#leaf (Vector.sub (tv, j))) @ rest, IntSet.add (seen, j))
                | NONE => go (rest, seen)
        in IntSet.toList (go (after (#leaf (Vector.sub (tv, i))), IntSet.empty)) end
      (* the base: a small test is in it when its CPU, and that of what it
         waits for outside the base, is under the threshold; what leaves it
         may take out those that wait for it, until none does *)
      val base = Array.tabulate (n, fn i => checkOf i andalso (case kindOf i of
                                                                 Always => true
                                                               | Small => own i < #threshold r
                                                               | _ => false))
      val smallWaits =
        Vector.tabulate (n, fn i => if Array.sub (base, i) andalso kindOf i = Small then waits i else [])
      fun settle () =
        let
          val out = List.filter (fn i => Array.sub (base, i) andalso kindOf i = Small
                                         andalso own i + sum (List.map own (List.filter (fn j => not (Array.sub (base, j))) (Vector.sub (smallWaits, i))))
                                             >= #threshold r)
                                idx
        in if null out then () else (List.app (fn i => Array.update (base, i, false)) out; settle ()) end
      val () = settle ()
      fun inBase i = Array.sub (base, i)
      fun isSlow i = checkOf i andalso kindOf i = Small andalso not (inBase i)
      val slow = List.filter isSlow idx
      val checked = List.foldl (fn (i, m) => StringMap.insert (m, pathOf i, i)) StringMap.empty (List.filter checkOf idx)
      fun keep (what, lines) =
        List.foldr (fn (l as {path, cpu = old, ids} : named, (kept, dropped)) =>
                      case StringMap.find (checked, path) of
                        SOME i => ({path = path, cpu = getOpt (cpuOf i, old), ids = ids} :: kept, dropped)
                      | NONE => (kept, (what ^ " " ^ path ^ (if ids = "" then "" else " (" ^ ids ^ ")")) :: dropped))
                   ([], []) lines
      val (fault, d1) = keep ("fault", #fault r)
      val (catch, d2) = keep ("catch", #catch r)
      val (pair, d3) = keep ("pair", #pair r)
      (* a test of the level nightly of 10 s or more that no other line
         names has a line of its own, so that what is predicted of it is
         its CPU and not its suite's mean; a suite's mean is of the tests
         with no line *)
      val namedSet = StringSet.fromList (List.map #path (fault @ catch @ pair))
      fun isHeavy i = #nightly (Vector.sub (places, i)) andalso not (isSlow i)
                      andalso not (StringSet.member (namedSet, pathOf i)) andalso own i >= heavyAt
      val heavy = List.filter isHeavy idx
      fun lined i = isSlow i orelse isHeavy i orelse StringSet.member (namedSet, pathOf i)
      fun suiteOf i = let val {path, meta, ...} = Vector.sub (tv, i) in Costs.suite {path = path, tags = #tags meta} end
      val suites =
        List.foldl (fn (i, m) =>
                      case cpuOf i of
                        NONE => m
                      | SOME c =>
                          let
                            val s = suiteOf i
                            val {baseTests, baseCpu, tests, cpu} =
                              getOpt (StringMap.find (m, s), {baseTests = 0, baseCpu = 0.0, tests = 0, cpu = 0.0})
                            val b = inBase i
                            val all = #nightly (Vector.sub (places, i)) andalso not (lined i)
                          in
                            if not b andalso not all then m
                            else StringMap.insert (m, s, {baseTests = baseTests + (if b then 1 else 0),
                                                          baseCpu = baseCpu + (if b then c else 0.0),
                                                          tests = tests + (if all then 1 else 0),
                                                          cpu = cpu + (if all then c else 0.0)})
                          end)
                   StringMap.empty idx
      val progs = programs places
      val old = StringMap.fromList (#order r @ #rotate r)
      fun progCpu p =
        let val is = getOpt (StringMap.find (progs, p), [])
            val known = List.mapPartial cpuOf is
        in if null known then getOpt (StringMap.find (old, p), 0.0) else sum known end
      val (order, d4) = List.foldr (fn ((p, _), (kept, dropped)) =>
                                      if StringMap.member (progs, p) then ((p, progCpu p) :: kept, dropped)
                                      else (kept, ("order " ^ p) :: dropped))
                                   ([], []) (#order r)
      val inOrder = StringSet.fromList (List.map #1 order)
      val (rotateOld, d5) = List.foldr (fn ((p, _), (kept, dropped)) =>
                                          if StringMap.member (progs, p) andalso not (StringSet.member (inOrder, p))
                                          then (p :: kept, dropped)
                                          else if StringMap.member (progs, p) then (kept, dropped)
                                          else (kept, ("rotate " ^ p) :: dropped))
                                       ([], []) (#rotate r)
      val known = StringSet.union (inOrder, StringSet.fromList rotateOld)
      val rotate = List.map (fn p => (p, progCpu p))
                            (rotateOld @ List.filter (fn p => not (StringSet.member (known, p))) (StringMap.keys progs))
      fun line fields = String.concatWith "\t" fields ^ "\n"
      val unmeasured = length (List.filter (fn i => checkOf i andalso kindOf i = Small andalso not (isSome (cpuOf i))) idx)
      val text =
        head ^ "# From: " ^ source ^ "; " ^ Int.toString unmeasured
        ^ " small tests of check no run measured are in the base.\n"
        ^ line ["budget", fix (#budget r)] ^ line ["threshold", fix (#threshold r)]
        ^ "# suite NAME, its tests in the base and their CPU, its tests of the level nightly with no line of their own and\n"
        ^ "# their CPU\n"
        ^ String.concat (List.map (fn (s, {baseTests, baseCpu, tests, cpu}) =>
                                     line ["suite", s, Int.toString baseTests, fix baseCpu, Int.toString tests, fix cpu])
                                  (StringMap.toList suites))
        ^ "# slow PATH CPU: a small test of check out of the base: its CPU, with what it waits for outside the base, is\n"
        ^ "# the threshold or more\n"
        ^ String.concat (List.map (fn i => line ["slow", pathOf i, fix (own i)])
                                  (ListSort.sort (fn (a, b) => String.compare (pathOf a, pathOf b)) slow))
        ^ "# cpu PATH CPU: a test of the level nightly of 10 s or more that no other line names: its CPU\n"
        ^ String.concat (List.map (fn i => line ["cpu", pathOf i, fix (own i)])
                                  (ListSort.sort (fn (a, b) => String.compare (pathOf a, pathOf b)) heavy))
        ^ "# fault PATH CPU IDS: a test of check that failed in the catalogued faults IDS\n"
        ^ String.concat (List.map (fn {path, cpu, ids} => line ["fault", path, fix cpu, ids]) fault)
        ^ "# catch PATH CPU IDS: the cheapest test of check that killed the mutants IDS the rest does not\n"
        ^ String.concat (List.map (fn {path, cpu, ids} => line ["catch", path, fix cpu, ids]) catch)
        ^ "# pair PATH CPU: a program in a way of E3's greedy cover of the runtime, and of what the coverage guard missed since\n"
        ^ String.concat (List.map (fn {path, cpu, ...} => line ["pair", path, fix cpu]) pair)
        ^ "# order PROGRAM CPU: E3's greedy order of the differential checks, first first\n"
        ^ String.concat (List.map (fn (p, c) => line ["order", p, fix c]) order)
        ^ "# rotate PROGRAM CPU: the programs that rotate, a window of them a run\n"
        ^ String.concat (List.map (fn (p, c) => line ["rotate", p, fix c]) rotate)
    in
      {text = text, dropped = d1 @ d2 @ d3 @ d4 @ d5}
    end
end
