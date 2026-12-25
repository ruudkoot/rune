(* The share-nothing ceiling (docs/performance.md, The ceiling): what N copies
   of a program of one thread deliver together, over what one delivers alone.
   No design that shares anything between its threads delivers more, so a
   figure of scaling is divided by it, never by the number of processors.

     bin/rune-measure ceiling [TREE] [OPTIONS]

   The copies are processes. They start together, each held at a FIFO until
   all are there, and each stays on a processor of its own: a thread of every
   core first, then the cores' other threads. Each copy's output is held to
   the expected one. A copy's throughput at N is what one copy alone took, at
   its best, over what this one took, in user cycles, which leave out what
   the system or a hypervisor gave to others, and in seconds; the total is
   the sum over the copies. The machine is looked at before and after each
   round (tools/measure/quiet.sml): a LOADED round is an indication only. *)
structure MeasureCeiling =
struct
  open MeasureCommon

  (* the processors in the order copies are put on them *)
  fun placement () =
    let
      fun ranges text =   (* "0-3,8" *)
        List.concat (List.map (fn part =>
          case List.map integer (fields #"-" part) of
            [n] => [n] | [a, b] => List.tabulate (b - a + 1, fn i => a + i) | _ => raise Failed ("a list of processors: " ^ text))
          (fields #"," (trim text)))
      val allowed = case find "Cpus_allowed_list:" (read "/proc/self/status") of
                      SOME l => ranges (List.last (tabs l)) | NONE => raise Failed "no list of the processors allowed"
      fun nth cpu =   (* which thread of its core it is *)
        let val siblings = ranges (read ("/sys/devices/system/cpu/cpu" ^ Int.toString cpu ^ "/topology/thread_siblings_list"))
        in length (List.filter (fn c => c < cpu) siblings) end
      val keyed = List.map (fn c => (nth c, c)) allowed
    in List.map #2 (sortBy (fn ((a, c), (b, d)) => a < b orelse (a = b andalso c < d)) keyed) end

  type copy = {cycles : real, instructions : real, seconds : real}
  type round = {copies : int, round : int, state : MeasureQuiet.state, runs : copy list}

  (* a run of N copies at once: what each took, or why it is no run *)
  fun together {dir, command, input, env, cpus, check} : copy list =
    let
      val perf = executable (hd (tool "PERF" "perf")) and taskset = executable "taskset"
      val n = length cpus
      val gate = dir ^ "/start"
      val () = Posix.FileSys.mkfifo (gate, Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr])
      (* open both ways, so that neither side waits for the other to open it *)
      val start = Posix.FileSys.openf (gate, Posix.FileSys.O_RDWR, Posix.FileSys.O.flags [])
      fun file (i, what) = dir ^ "/" ^ what ^ "." ^ Int.toString i
      fun spawn (i, cpu) =
        let
          (* a newline is one copy's to read *)
          val script = ": > \"$1\"; read -r _ < \"$2\"; shift 2; out=$1; err=$2; in=$3; shift 3; exec \"$@\" > \"$out\" 2> \"$err\" < \"$in\""
        in
          Subprocess.spawn
            {program = "/bin/sh", search = false, env = SOME env, dir = SOME dir, stdin = NONE, stdout = NONE, stderr = NONE,
             group = false, limits = Subprocess.unlimited,
             args = ["sh", "-c", script, "copy", file (i, "ready"), gate, file (i, "stdout"), file (i, "stderr"), input,
                     perf, "stat", "-x,", "-e", "instructions:u,cycles:u,duration_time", "-o", file (i, "perf"), "--",
                     taskset, "-c", Int.toString cpu, "timeout", "600"] @ command}
        end
      val numbered = ListPair.zip (List.tabulate (n, fn i => i), cpus)
      val children = List.map spawn numbered
      fun ready tries =
        if List.all (fn (i, _) => exists (file (i, "ready"))) numbered then ()
        else if tries = 0 then raise Failed "the copies did not start"
        else (OS.Process.sleep (Time.fromMilliseconds 10); ready (tries - 1))
      val () = ready 6000
      val () = ignore (Posix.IO.writeVec (start, Word8VectorSlice.full (Word8Vector.tabulate (n, fn _ => 0w10))))
      val ends = List.map (fn pid => status (#status (Subprocess.wait (SOME pid)))) children
      val () = Posix.IO.close start
      fun one ((i, _), code) =
        let
          val () = need (code = 0, file (i, "stderr") ^ ": exit " ^ Int.toString code)
          val () = case check {output = read (file (i, "stdout")), dir = dir} of
                     SOME why => raise Failed (file (i, "stdout") ^ ": " ^ why) | NONE => ()
          val values = MeasureLayoutMeasure.counters (read (file (i, "perf")))
          fun value name = decimal (MeasureLayoutMeasure.lookup name values)
        in {cycles = value "cycles", instructions = value "instructions", seconds = value "duration_time" / 1.0e9} end
    in ListPair.map one (numbered, ends) end

  val usage = "ceiling [TREE] [--programs LABEL,...] [--copies LIST] [--rounds N] [--engine interpreter|tier1|tier2] [--vm-options TEXT]"
              ^ " [--cpus LIST] [--wait SECONDS] [--out DIR] (docs/performance.md, The ceiling)"

  fun main args =
    let
      val labels = ref "zebra-500,logic-10,binary-trees-18" and copies = ref "1,2,4,8,16" and rounds = ref 2
      val engine = ref "tier2" and flags = ref "--gc throughput --nursery 1048576 --nursery-max 1048576"
      val cpus = ref "" and wait = ref 0 and out = ref "" and given = ref ([] : string list)
      fun parse [] = ()
        | parse ("--programs" :: v :: rest) = (labels := v; parse rest)
        | parse ("--copies" :: v :: rest) = (copies := v; parse rest)
        | parse ("--rounds" :: v :: rest) = (rounds := integer v; parse rest)
        | parse ("--engine" :: v :: rest) = (engine := v; parse rest)
        | parse ("--vm-options" :: v :: rest) = (flags := v; parse rest)
        | parse ("--cpus" :: v :: rest) = (cpus := v; parse rest)
        | parse ("--wait" :: v :: rest) = (wait := integer v; parse rest)
        | parse ("--out" :: v :: rest) = (out := v; parse rest)
        | parse (v :: rest) = if String.isPrefix "-" v then raise Usage usage else (given := !given @ [v]; parse rest)
      val () = parse args
      val tree = case !given of [] => root | [t] => OS.FileSys.fullPath (fromRoot t) | _ => raise Usage usage
      val () = MeasureGate.built tree
      val engine = MeasureGate.engineOf (!engine)
      val () = need (engine <> MeasureGate.Native, "the copies run bytecode: interpreter, tier1 or tier2")
      val order = if !cpus = "" then placement () else List.map integer (fields #"," (!cpus))
      val wanted = List.map integer (fields #"," (!copies))
      val () = need (List.all (fn n => n >= 1 andalso n <= length order) wanted,
                     "from 1 to " ^ Int.toString (length order) ^ " copies: a processor holds one")
      (* what a total is a ratio to *)
      val wanted = if List.exists (fn n => n = 1) wanted then wanted else 1 :: wanted
      val () = need (!rounds >= 1, "at least one round")
      val programs = MeasureGate.programs ()
      val chosen = List.map (fn l => case List.find (fn p : MeasureGate.program => #label p = l) programs of
                                       SOME p => p | NONE => raise Failed ("no program " ^ l ^ " in " ^ MeasureGate.listFile))
                            (fields #"," (!labels))
      val out = MeasureGate.fresh ("ceiling", !out)
      val side = {name = "this", tree = tree} : MeasureGate.side
      val sources = MeasureGate.sources out chosen (SOME root, NONE)
      val samples = out ^ "/samples.tsv"
      val () = write (samples, "program\tcopies\tround\tcopy\tprocessor\tuser_cycles\tuser_instructions\tseconds\tstate\n")
      val environment = MeasureGate.environment []
      fun one (p : MeasureGate.program) =
        let
          val how = MeasureGate.describe out sources p
          val at = out ^ "/" ^ #label p
          val made = MeasureGate.directory (side, sources) (at ^ "/build")
          val () = case #build how of
                     NONE => raise Failed (#label p ^ " is a compile: a ceiling is a program's")
                   | SOME command =>
                       ignore (successful (child {args = command engine, directory = made, input = "", prefix = at ^ "/compile", timeout = 600,
                                                  environment = fn _ => environment}))
          val (command, _) = #run how engine
          val command = hd command :: CommandWords.split (!flags) @ tl command
          fun run (round, n) =
            let
              val dir = MeasureGate.directory (side, sources) (at ^ "/" ^ Int.toString n ^ "." ^ Int.toString round)
              val () = MeasureGate.link (made ^ "/prog.rbc", dir ^ "/prog.rbc")
              val () = List.app (fn (file, name) => copy file (dir ^ "/" ^ name)) (#files how)
              val () = write (dir ^ "/command", String.concatWith " " (List.map quote command) ^ "\n")
            in (n, together {dir = dir, command = command, input = #input how, env = environment, cpus = List.take (order, n), check = #check how}) end
          fun series (k, first) =
            if k > !rounds then []
            else
              let
                val runs = List.map (fn n => run (k, n)) wanted
                val last = MeasureQuiet.look ()
                val state = MeasureQuiet.both (first, last)
                val () = say (#label p ^ ", round " ^ Int.toString k ^ ": " ^ MeasureQuiet.text (first, last) ^ "\n")
                val () = List.app (fn (n, cs) => ignore (List.foldl (fn (c : copy, i) =>
                           (append (samples, String.concatWith "\t" [#label p, Int.toString n, Int.toString k, Int.toString i,
                              Int.toString (List.nth (order, i)), fixed 0 (#cycles c), fixed 0 (#instructions c), fixed 3 (#seconds c),
                              MeasureQuiet.name state] ^ "\n"); i + 1)) 0 cs)) runs
              in List.map (fn (n, cs) => {copies = n, round = k, state = state, runs = cs} : round) runs @ series (k + 1, last) end
        in (p, series (1, MeasureQuiet.waited (!wait))) end
      val all = List.map one chosen
      fun table (p : MeasureGate.program, rounds : round list) =
        let
          fun least f = List.foldl (fn (r : round, m) => if #copies r = 1 then Real.min (m, f (hd (#runs r))) else m) Real.posInf rounds
          val bestCycles = least #cycles and bestSeconds = least #seconds
          fun totals f n = List.mapPartial (fn r : round => if #copies r = n then SOME (List.foldl op+ 0.0 (List.map f (#runs r))) else NONE) rounds
          fun mean xs = List.foldl op+ 0.0 xs / Real.fromInt (length xs)
          fun span xs = fixed 2 (List.foldl Real.min Real.posInf xs) ^ " to " ^ fixed 2 (List.foldl Real.max 0.0 xs)
          fun row n =
            let
              val byCycles = totals (fn c : copy => bestCycles / #cycles c) n
              val bySeconds = totals (fn c : copy => bestSeconds / #seconds c) n
              val quiet = List.all (fn r : round => #copies r <> n orelse #state r = MeasureQuiet.Quiet) rounds
            in
              "| " ^ String.concatWith " | " [#label p, Int.toString n, fixed 2 (mean byCycles / Real.fromInt n), fixed 2 (mean byCycles), span byCycles,
                                              fixed 2 (mean bySeconds), span bySeconds, MeasureQuiet.name (if quiet then MeasureQuiet.Quiet else MeasureQuiet.Loaded)] ^ " |"
            end
        in List.map row wanted end
      val text = String.concat (List.map (fn l => l ^ "\n")
        (["Copies of one program that share nothing: what they deliver together, one alone being 1.", "",
          "The tree: " ^ tree ^ ", on " ^ MeasureGate.engineName engine ^ ", with " ^ !flags ^ ".",
          "The processors, in the order of the copies: " ^ String.concatWith " " (List.map Int.toString order) ^ ".",
          "By user cycles and by seconds, each against the best run of one copy; the mean of " ^ Int.toString (!rounds) ^ " rounds, and their span.", "",
          "| Program | Copies | One of them | Total, cycles | Span | Total, seconds | Span | The machine |", "|---|---:|---:|---:|---:|---:|---:|---|"]
         @ List.concat (List.map table all)))
    in
      write (out ^ "/report.md", text);
      say text;
      0
    end
end
