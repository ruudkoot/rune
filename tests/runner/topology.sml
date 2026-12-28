(* The reader of the machine (runtime/topology.h, runtime/sys/sysfs.c,
   tools/topology) and `Runtime.processors`: the machines of tests/topology,
   which are recordings, held to what hwloc makes of the same files and to
   tests/topology/differences.txt; and the machine the tests run on, under
   an affinity mask, a quota and the VM's option. *)
structure Topology =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why
  val folder = "tests/topology"

  (* ---- sets, as the kernel writes one (0-3,8), "-" for none: the ranges in
     order. The tool and the recordings write a set in one way alone, so
     that two are the same where their texts are *)
  fun number s =
    case Int.fromString s of
      SOME n => if Int.toString n = s then n else raise Failed ("not a number: " ^ s)
    | NONE => raise Failed ("not a number: " ^ s)
  fun set "-" = []
    | set s = List.map (fn r => case String.fields (fn c => c = #"-") r of
                                  [a] => (number a, number a)
                                | [a, b] => (number a, number b)
                                | _ => raise Failed ("not a set: " ^ s)) (String.fields (fn c => c = #",") s)
  fun text [] = "-"
    | text rs = String.concatWith "," (List.map (fn (a, b) => if a = b then Int.toString a else Int.toString a ^ "-" ^ Int.toString b) rs)
  fun meet ([], _) = []
    | meet (_, []) = []
    | meet (xs as (a, b) :: xs', ys as (c, d) :: ys') =
        let val rest = if b < d then meet (xs', ys) else meet (xs, ys')
        in if Int.max (a, c) <= Int.min (b, d) then (Int.max (a, c), Int.min (b, d)) :: rest else rest end
  fun inside (a, b) = meet (a, b) = a
  (* numbers in order as a set *)
  fun ofNumbers ns = List.foldr (fn (n, (a, b) :: rs) => if a = n + 1 then (n, b) :: rs else (n, n) :: (a, b) :: rs
                                  | (n, []) => [(n, n)]) [] ns

  (* ---- a machine's sets, of rune-topology --sets or of a reading of hwloc's *)
  type sets = {threads: string, usable: string, kinds: (string * string list) list,
               nodes: (int * {threads: string, near: int option}) list, distances: (int * string list) list}
  fun words l = String.tokens Char.isSpace l
  (* node N: SET ... and distance N: D ... *)
  fun numbered w = number (String.substring (w, 0, size w - 1))
  fun machine lines =
    let
      fun line (l, {threads, usable, kinds, nodes, distances}) =
        case words l of
          (* of the tool's: how many, the set, and perhaps "of" those possible *)
          "threads" :: rest => {threads = (case rest of _ :: s :: _ => s | s => hd s), usable = usable, kinds = kinds, nodes = nodes, distances = distances}
        | "usable" :: rest => {threads = threads, usable = List.last rest, kinds = kinds, nodes = nodes, distances = distances}
        | "node" :: n :: s :: rest =>
            let val near = case rest of [_, "near", m] => SOME (number m) | _ => NONE
            in {threads = threads, usable = usable, kinds = kinds, nodes = (numbered n, {threads = s, near = near}) :: nodes, distances = distances} end
        | "distance" :: n :: ds =>
            {threads = threads, usable = usable, kinds = kinds, nodes = nodes, distances = (numbered n, ds) :: distances}
        | kind :: rest =>
            if List.exists (fn k => k = kind) ["quota", "processors", "levels", "odd", "order", "class"] then
              {threads = threads, usable = usable, kinds = kinds, nodes = nodes, distances = distances}
            else
              (* a cache's size follows its set, the node groups' distance their name *)
              let val rest = if kind = "ngroup" then tl rest else rest
              in {threads = threads, usable = usable, nodes = nodes, distances = distances,
                  kinds = (kind, List.map (hd o String.fields (fn c => c = #"=")) rest) :: kinds} end
        | [] => {threads = threads, usable = usable, kinds = kinds, nodes = nodes, distances = distances}
      val {threads, usable, kinds, nodes, distances} =
        List.foldl line {threads = "", usable = "", kinds = [], nodes = [], distances = []} lines
    in {threads = threads, usable = usable, kinds = kinds, nodes = rev nodes, distances = rev distances} : sets end

  (* What a reading of hwloc's says otherwise than ours, a word for each
     kind; its nodes in one word, and the rows of its distances. hwloc leaves
     out what the process may not use where it is told to: ours is cut to
     the threads the reading has. A cache of instructions and a die are of
     the readings that have one. A group of hwloc's has to be a set of ours,
     whatever ours is called, and the kinds hwloc lacks are not compared. It
     puts a node of memory alone where the threads are that it is local to,
     where it knows: ours has to have found its nearest node there. *)
  fun differences (ours : sets, theirs : sets) =
    let
      val whole = #threads ours = #threads theirs
      val within = set (#threads theirs)
      fun cut s = if whole then s else text (meet (set s, within))
      fun distinct (a :: (rest as b :: _)) = if a = b then distinct rest else a :: distinct rest
        | distinct l = l
      val cutAll = distinct o sort o List.filter (fn s => s <> "-") o List.map cut
      fun of_ (m : sets) kind = List.concat (List.mapPartial (fn (k, s) => if k = kind then SOME s else NONE) (#kinds m))
      fun kind k =
        let val a = cutAll (of_ ours k) and b = sort (of_ theirs k)
        in if a = b orelse null b andalso List.exists (fn o_ => o_ = k) ["l1i", "l2i", "die"] then [] else [k] end
      val all = cutAll (#threads ours :: List.concat (List.map #2 (#kinds ours)) @ List.map (#threads o #2) (#nodes ours))
      val groups = if List.all (fn g => List.exists (fn s => s = g) all) (of_ theirs "group") then [] else ["group"]
      fun find (n, l) = Option.map #2 (List.find (fn (m, _) => m = n) l)
      fun placed (a : {threads: string, near: int option}, b : string) =
        case (#threads a, #near a) of
          ("-", SOME m) => b = "-" orelse
                           (case find (m, #nodes ours) of
                              SOME {threads, ...} => let val t = set (cut threads) in not (null t) andalso inside (t, set b) end
                            | NONE => false)
        | (s, _) => cut s = b
      val odd = List.mapPartial (fn (n, a) => case find (n, #nodes theirs) of
                                                SOME {threads, ...} => if placed (a, threads) then NONE else SOME n
                                              | NONE => SOME n) (#nodes ours)
                @ List.mapPartial (fn (n, _) => if isSome (find (n, #nodes ours)) then NONE else SOME n) (#nodes theirs)
      val names = List.map #1 (#nodes ours)
      fun row (n, ds) =
        let val mine = List.mapPartial (fn (m, d) => if isSome (find (m, #nodes theirs)) then SOME d else NONE)
                                       (ListPair.zip (names, getOpt (find (n, #distances ours), [])))
        in if mine = ds then NONE else SOME n end
      fun word (_, []) = []
        | word (name, ns) = [name ^ ":" ^ text (ofNumbers (sortBy (op <) ns))]
    in (if whole orelse #usable ours = #threads theirs then [] else ["threads"])
       @ List.concat (List.map kind ["core", "l1d", "l1i", "l2", "l2i", "l3", "l4", "die", "package"])
       @ groups @ word ("node", odd) @ word ("distance", List.mapPartial row (#distances theirs)) end

  (* ---- a file of tests/topology: beside the recording, the lines the tool
     has to print of it (#=) and hwloc's readings (#hwloc WHO..., the lines
     #: under it) *)
  fun after prefix l = if String.isPrefix prefix l then SOME (String.extract (l, size prefix, NONE)) else NONE
  fun recording file =
    let
      fun go ([], expected, readings) = (rev expected, List.map (fn (who, ls) => (who, machine (rev ls))) (rev readings))
        | go (l :: ls, expected, readings) =
            case (after "#= " l, after "#hwloc " l, after "#: " l, readings) of
              (SOME e, _, _, _) => go (ls, e :: expected, readings)
            | (_, SOME who, _, _) => go (ls, expected, (words who, []) :: readings)
            | (_, _, SOME s, (who, ss) :: rest) => go (ls, expected, (who, s :: ss) :: rest)
            | _ => go (ls, expected, readings)
    in go (lines (read file), [], []) end

  (* tests/topology/differences.txt: NAME, the readings, what differs, whether
     the two read it otherwise (differs) or one leaves it out by a rule of
     its own (scope), and the reason, with tabs between *)
  type listed = {line: string, name: string, who: string list, what: string list, scope: bool}
  fun listed file =
    List.map (fn l => case String.fields (fn c => c = #"\t") l of
                        [name, who, what, class, reason] =>
                          (need ((class = "differs" orelse class = "scope") andalso reason <> "" andalso what <> "" andalso who <> "",
                                 "differences.txt: " ^ l);
                           {line = l, name = name, who = words who, what = words what, scope = class = "scope"} : listed)
                      | _ => raise Failed ("differences.txt: not five fields: " ^ l))
             (List.filter (not o String.isPrefix "#") (lines (read file)))

  (* what the tool prints, in lines *)
  val made = ref 0
  fun output (envf, cmd) =
    let
      val base = run ^ "/topology-" ^ Int.toString (!made)
      val () = (made := !made + 1; mkdirs run)
      val status = Children.exec Subprocess.unlimited envf
                     {cmd = cmd, dir = NONE, stdin = "", stdout = base ^ ".out", stderr = base ^ ".err", timeout = 0}
    in (status, read (base ^ ".out"), trim (read (base ^ ".err"))) end
  fun printed (envf, cmd) =
    case output (envf, cmd) of
      (0, out, _) => out
    | (status, _, err) => raise Failed (String.concatWith " " cmd ^ ": exit " ^ Int.toString status ^ ": " ^ err)
  val tool = fromRoot "bin/rune-topology"
  fun setsOf args = List.map (String.concatWith " " o words) (lines (printed (fn e => e, tool :: args @ ["--sets"])))

  (* Every recording beneath a directory: what is wrong, a line each, and
     what there was. A line of the list that says nothing any more is wrong
     as an unlisted difference is. *)
  fun recordings (dir, list) =
    let
      val list = listed list
      val used = ref ([] : string list) and wrong = ref ([] : string list)
      fun bad why = wrong := why :: !wrong
      fun same (a, b) = sort a = sort b
      fun check name =
        let
          val (expected, readings) = recording (dir ^ "/" ^ name ^ ".txt")
          val out = setsOf ["--from", dir ^ "/" ^ name ^ ".txt"]
          val () = List.app (fn e => if List.exists (fn l => l = e) out then ()
                                     else bad (name ^ ": the tool does not print \"" ^ e ^ "\"")) expected
          val () = if null expected then bad (name ^ ": no line #=") else ()
          val ours = machine out
          val here = List.filter (fn l => #name l = name) list
          val () = List.app (fn l => List.app (fn w => if List.exists (fn (who, _) => List.exists (fn x => x = w) who) readings then ()
                                                       else bad (name ^ ": differences.txt names a reading there is not: " ^ w)) (#who l)) here
          fun one (theirs, who) =
            let
              val lines = List.filter (fn l => List.exists (fn w => w = who) (#who l)) here
              val differ = differences (ours, theirs)
            in
              used := List.map #line lines @ !used;
              if same (differ, List.concat (List.map #what lines)) then ()
              else bad (name ^ " (" ^ who ^ "): differs in " ^ (if null differ then "nothing" else String.concatWith " " differ) ^ ", and differences.txt says "
                        ^ (if null lines then "nothing" else String.concatWith " " (List.concat (List.map #what lines))));
              if null differ then "agree" else if List.all #scope lines then "scope" else "differs"
            end
        in List.concat (List.map (fn (who, theirs) => List.map (fn w => one (theirs, w)) who) readings) end
      fun files sub = List.map (fn f => sub ^ "/" ^ OS.Path.base (OS.Path.file f)) (glob (dir ^ "/" ^ sub, ".txt"))
      val folders = List.filter (fn n => isDir (dir ^ "/" ^ n)) (sort (entries dir))
      val counts = List.map (fn sub => let val names = files sub in (sub, length names, List.concat (List.map check names)) end) folders
      val () = List.app (fn l => if List.exists (fn u => u = #line l) (!used) then ()
                                 else bad ("differences.txt: no recording has this line: " ^ #line l)) list
      fun say_ (sub, n, results) =
        let fun count w = Int.toString (length (List.filter (fn r => r = w) results))
        in sub ^ ": " ^ Int.toString n ^ " recordings" ^ (if null results then "" else
             ", " ^ Int.toString (length results) ^ " readings of hwloc's, " ^ count "agree" ^ " the same, " ^ count "scope"
             ^ " where one of the two leaves something out, " ^ count "differs" ^ " that differ") end
    in (rev (!wrong), List.map say_ counts) end

  fun checkRecordings () =
    let val (wrong, counts) = recordings (fromRoot folder, fromRoot (folder ^ "/differences.txt"))
    in List.app (fn c => say (c ^ "\n")) counts; List.app (fn w => say ("FAIL " ^ w ^ "\n")) wrong end

  (* The check itself: a recording that agrees, and each way it can fail to. *)
  fun faults () =
    let
      val dir = run ^ "/topology-faults"
      val file = dir ^ "/of/one.txt" and list = dir ^ "/differences.txt"
      val record = ["sys/devices/system/cpu/online\t0-3", "sys/devices/system/cpu/cpu{0-1}/topology/core_cpus_list\t0-1",
                    "sys/devices/system/cpu/cpu{2-3}/topology/core_cpus_list\t2-3", "sys/devices/system/cpu/cpu{0-3}/topology/package_cpus_list\t0-3",
                    "sys/devices/system/node/online\t0-1", "sys/devices/system/node/node0/cpulist\t0-3", "sys/devices/system/node/node1/cpulist\t",
                    "sys/devices/system/node/node0/distance\t10 20", "sys/devices/system/node/node1/distance\t20 10"]
      val good = ["#= levels pu=4 core=2 node+package+machine=1", "#hwloc one two", "#: threads 0-3", "#: core 0-1 2-3", "#: package 0-3",
                  "#: node 0: 0-3", "#: node 1: 0-3"]
      fun judge (head, differences) =
        (mkdirs (dir ^ "/of"); write (file, String.concat (List.map (fn l => l ^ "\n") (head @ record)));
         write (list, String.concat (List.map (fn l => l ^ "\n") differences)); #1 (recordings (dir, list)))
      fun swap (a, b) = List.map (fn l => if l = a then b else l) good
      fun expect (what, head, differences, n) =
        let val wrong = judge (head, differences)
        in need (length wrong = n, what ^ ": " ^ Int.toString (length wrong) ^ " failures and not " ^ Int.toString n ^ ": " ^ String.concatWith "; " wrong) end
      val split = swap ("#: core 0-1 2-3", "#: core 0 1 2 3")
      fun line what = "of/one\tone two\t" ^ what ^ "\tdiffers\ta reason"
    in
      expect ("the same", good, [], 0);
      expect ("a level", swap (hd good, "#= levels pu=4 core=4 node+package+machine=1"), [], 1);
      expect ("no expectation", tl good, [], 1);
      expect ("cores of another shape", split, [], 2);
      expect ("the same, listed", split, [line "core"], 0);
      expect ("listed as another", split, [line "package"], 2);
      expect ("listed and not there", good, [line "core"], 2);
      expect ("another recording's line", good, ["of/two\tone\tcore\tscope\ta reason"], 1);
      expect ("a reading there is not", split, [line "core", "of/one\tthree\tcore\tscope\ta reason"], 2);
      expect ("fewer packages", swap ("#: package 0-3", "#: package 0-1 2-3"), [], 2);
      expect ("a node less", List.filter (fn l => l <> "#: node 1: 0-3") good, [line "node:1"], 0);
      expect ("a node elsewhere", swap ("#: node 0: 0-3", "#: node 0: 0-1"), [line "node:0"], 0);
      expect ("a group", good @ ["#: group 0-1"], [], 0);
      expect ("a group of no set", good @ ["#: group 1-2"], [line "group"], 0);
      expect ("the usable threads alone", List.map (fn "#: threads 0-3" => "#: threads 0-1" | "#: core 0-1 2-3" => "#: core 0-1"
                                                     | "#: package 0-3" => "#: package 0-1" | "#: node 0: 0-3" => "#: node 0: 0-1" | l => l)
                                                   good @ ["affinity\t0-1"], [], 0);
      expect ("other threads", swap ("#: threads 0-3", "#: threads 0-2"), [], 2)
    end

  (* ---- the machine the tests run on *)
  fun value (name, ls) =
    case List.mapPartial (after (name ^ " ")) ls of
      v :: _ => v
    | [] => raise Failed ("rune-topology printed no line " ^ name)
  (* processors N, by cores M *)
  fun answers ls =
    case words (value ("processors", ls)) of
      [n, "by", "cores", m] => (number (String.substring (n, 0, size n - 1)), number m)
    | _ => raise Failed "rune-topology's line of processors"
  fun live () =
    let
      val file = run ^ "/live.txt"
      val () = mkdirs run
      val () = write (file, printed (fn e => e, [tool, "--record"]))
      val now = setsOf [] and again = setsOf ["--from", file]
      val () = need (now = again, "the machine and its recording differ")
      val online = trim (read "/sys/devices/system/cpu/online")
    in if online = "" then () else need (#threads (machine now) = online, "the threads are not those online: " ^ online) end

  (* A program that asks twice, on both VMs, with some environment, options
     and a command in front (taskset): what each prints, or its message. And
     one that asks how many workers it has, on the VM that has several. *)
  val vms = ["bin/runevm", "bin/runevm-stack"]
  fun asking () =
    let
      val base = run ^ "/processors"
      val () = mkdirs run
      val () = write (base ^ ".sml", "val () = print (Int.toString (Runtime.processors ()) ^ \" \" ^ Int.toString (Runtime.processors ()) ^ \"\\n\")\n")
      val () = List.app (fn (target, vm) => ignore (printed (fn e => e, [fromRoot "bin/rune", "--target=" ^ target, base ^ ".sml", "-o", base ^ "-" ^ vm ^ ".rbc"])))
                        [("stack", "runevm-stack"), ("registers", "runevm")]
      val () = write (base ^ "-workers.sml", "val () = print (Int.toString (Fiber.workers ()) ^ \" \" ^ Int.toString (Runtime.processors ()) ^ \"\\n\")\n")
      val () = ignore (printed (fn e => e, [fromRoot "bin/rune", base ^ "-workers.sml", "-o", base ^ "-workers.rbc"]))
      fun command (vm, options) = fromRoot vm :: options @ [base ^ "-" ^ OS.Path.file vm ^ ".rbc"]
      val clean = unsetEnv ["RUNEVM_PROCESSORS", "RUNEVM_OPTIONS"]
      fun says (what, envf, front, options, n) =
        List.app (fn vm => let val out = trim (printed (envf o clean, front @ command (vm, options)))
                           in need (out = Int.toString n ^ " " ^ Int.toString n, what ^ ", " ^ vm ^ ": " ^ out ^ ", not " ^ Int.toString n) end) vms
      fun refuses (what, envf, options, message) =
        List.app (fn vm => let val (status, _, err) = output (envf o clean, command (vm, options))
                           in need (status = 2 andalso String.isSubstring message err, what ^ ", " ^ vm ^ ": exit " ^ Int.toString status ^ ": " ^ err) end) vms
      (* --workers=processors where Runtime.processors says n; a machine whose VM has one worker says so *)
      fun works (what, envf, front, options, n) =
        let
          val (status, out, err) = output (envf o clean, front @ fromRoot "bin/runevm" :: options @ ["--workers=processors", base ^ "-workers.rbc"])
          val said = "exit " ^ Int.toString status ^ ": " ^ trim out ^ err
        in
          if n > 1 andalso String.isSubstring "this VM runs one worker" err then need (status = 2, what ^ ", workers: " ^ said)
          else need (status = 0 andalso trim out = Int.toString (Int.min (n, 256)) ^ " " ^ Int.toString n, what ^ ", workers: " ^ said ^ ", not " ^ Int.toString n)
        end
    in {says = fn a as (what, envf, front, options, n) => (says a; if n <= 1024 then works (what, envf, front, options, n) else ()), refuses = refuses} end
  fun processors () =
    let
      val {says, refuses} = asking ()
      fun same e = e
      fun variable v = setEnv ("RUNEVM_PROCESSORS", v)
      val (threads, cores) = answers (setsOf [])
    in
      says ("this machine", same, [], [], threads);
      says ("its threads", variable "cores", [], ["--processors=threads"], threads);
      says ("its cores", same, [], ["--processors=cores"], cores);
      says ("its cores by the variable", variable "cores", [], [], cores);
      says ("a number", variable "7", [], ["--processors=5"], 5);
      says ("a number by the variable", variable "7", [], [], 7);
      says ("more than there are workers", same, [], ["--processors=300"], 300);
      says ("the largest", same, [], ["--processors=1048576"], 1048576);
      List.app (fn v => (refuses ("--processors=" ^ v, same, ["--processors=" ^ v], "usage:");
                         refuses ("RUNEVM_PROCESSORS=" ^ v, variable v, [], "RUNEVM_PROCESSORS must be a number, threads or cores")))
               ["0", "-1", "", "1048577", "99999999999999999999", "3x", "core"]
    end
  (* the first three of the threads this may run on, by taskset *)
  fun affinity () =
    let
      val {says, ...} = asking ()
      val sets = setsOf []
      val usable = List.concat (List.map (fn (a, b) => List.tabulate (b - a + 1, fn i => a + i)) (set (#usable (machine sets))))
      val few = List.take (usable, Int.min (3, length usable))
      val front = ["taskset", "-c", String.concatWith "," (List.map Int.toString few)]
      val under = List.map (String.concatWith " " o words) (lines (printed (fn e => e, front @ [tool, "--sets"])))
      val (threads, cores) = answers under
      val quota = value ("quota", sets)
    in
      need (#usable (machine under) = text (ofNumbers few), "the threads of a mask of " ^ Int.toString (length few) ^ ": " ^ #usable (machine under));
      need (threads = (if quota = "none" then length few else Int.min (length few, #1 (answers sets))), "a mask of three gives " ^ Int.toString threads);
      says ("a mask", fn e => e, front, [], threads);
      says ("the cores of a mask", fn e => e, front, ["--processors=cores"], cores)
    end
  (* --bind: what each thread of a program of four workers is held to, as the
     kernel says it (tests/topology/bind.sml), against its own lists of the
     threads of each core: with all that this may use and with the first three
     of it *)
  fun bind () =
    let
      val rbc = run ^ "/bind.rbc"
      val () = mkdirs run
      val () = ignore (printed (fn e => e, [fromRoot "bin/rune", fromRoot (folder ^ "/bind.sml"), "-o", rbc]))
      val usable = List.concat (List.map (fn (a, b) => List.tabulate (b - a + 1, fn i => a + i)) (set (#usable (machine (setsOf [])))))
      fun core n = set (trim (read ("/sys/devices/system/cpu/cpu" ^ Int.toString n ^ "/topology/thread_siblings_list")))
      fun distinct l = List.foldr (fn (x, xs) => if List.exists (fn y => y = x) xs then xs else x :: xs) [] l
      fun vm (front, options) = output (unsetEnv ["RUNEVM_OPTIONS"], front @ fromRoot "bin/runevm" :: options)
      fun held (front, threads) =
        let
          val whole = text (ofNumbers threads)
          val cores = distinct (List.map (fn n => text (meet (core n, ofNumbers threads))) threads)
          fun by (kind, n, right) =
            let
              val (status, out, err) = vm (front, ["--workers=4"] @ words ("--bind=" ^ kind) @ [rbc, Int.toString n])
              val said = "--bind=" ^ kind ^ " of " ^ whole ^ ": exit " ^ Int.toString status ^ ": " ^ trim out ^ err
            in
              case words out of
                "before" :: a :: "own" :: b :: "child" :: c :: "program" :: d :: "called" :: e :: "workers" :: sets =>
                  (need (status = 0 andalso List.all (fn s => s = whole) [a, b, c, d, e], "a thread that is no worker's is held: " ^ said);
                   need (length sets = n andalso List.all right sets, "the workers: " ^ said))
              | _ => need (String.isSubstring "this VM runs one worker" err, said)
            end
          fun one s = List.exists (fn n => Int.toString n = s) threads
        in
          by ("core --emulate-fork", Int.min (4, length cores), fn s => List.exists (fn c => c = s) cores);
          by ("core", Int.min (4, length cores), fn s => List.exists (fn c => c = s) cores);
          by ("pu", Int.min (4, length threads), one);
          by ("machine", 1, fn s => s = whole)
        end
      fun refuses (options, message) =
        let val (status, _, err) = vm ([], options @ [rbc, "1"])
        in need (status = 2 andalso (String.isSubstring message err orelse String.isSubstring "this VM runs one worker" err),
                 String.concatWith " " options ^ ": exit " ^ Int.toString status ^ ": " ^ err) end
      val few = List.take (usable, Int.min (3, length usable))
    in
      held ([], usable);
      held (["taskset", "-c", String.concatWith "," (List.map Int.toString few)], few);
      refuses (["--workers=2", "--bind=drawer"], "--bind=drawer: this machine is not divided so");
      refuses (["--workers=2", "--bind=cores"], "usage:");
      refuses (["--bind=core"], "--bind: not with one worker")
    end
  (* a quota of a group of its own, by the user's systemd *)
  fun scope quota = ["systemd-run", "--user", "--scope", "--quiet", "--collect", "-p", "CPUQuota=" ^ quota]
  fun quota () =
    let
      val {says, ...} = asking ()
      val (threads, _) = answers (setsOf [])
    in
      says ("a quota of 250%", fn e => e, scope "250%", [], Int.min (3, threads));
      says ("a quota of 30%", fn e => e, scope "30%", [], 1)
    end

  fun guarded f () = f () handle Failed why => say ("FAIL " ^ why ^ "\n")
  fun command args =
    case args of
      ["topology-recordings"] => SOME (guarded checkRecordings)
    | ["topology-faults"] => SOME (guarded faults)
    | ["topology-live"] => SOME (guarded live)
    | ["topology-processors"] => SOME (guarded processors)
    | ["topology-affinity"] => SOME (guarded affinity)
    | ["topology-bind"] => SOME (guarded bind)
    | ["topology-quota"] => SOME (guarded quota)
    | _ => NONE

  val capabilities =
    [{name = "taskset", probe = "command -v taskset", hint = "install taskset (apt: util-linux)"},
     {name = "cpu-quota", probe = String.concatWith " " (List.map quote (scope "250%")) ^ " sh -c 'cat /sys/fs/cgroup\"$(sed -n s/^0:://p /proc/self/cgroup)\"/cpu.max' | grep -q '^2[0-9]* '",
      hint = "a user session of systemd whose groups have the cpu controller"}]
  val tree =
    let
      fun job tag (name, args, needs) =
        Test.tag tag (Test.needs ("bin/rune-topology" :: needs) (Test.it name
          {program = "/bin/sh", args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " (List.map quote args)],
           env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds 600, cap = 0, cpus = 1, memory = 300,
           pools = [], exclusive = false, after = [], judge = failLines} : Run.command Test.tree))
      val vm = "bin/rune" :: vms
    in Test.describe "topology"
         [job "check" ("recordings", ["topology-recordings"], []),
          job "check" ("faults", ["topology-faults"], []),
          job "check" ("live", ["topology-live"], []),
          job "check" ("processors", ["topology-processors"], vm),
          Test.requires ["taskset"] (job "check" ("affinity", ["topology-affinity"], vm)),
          Test.requires ["taskset"] (job "check" ("bind", ["topology-bind"], vm)),
          Test.requires ["cpu-quota"] (job "nightly" ("quota", ["topology-quota"], vm))] end
end
