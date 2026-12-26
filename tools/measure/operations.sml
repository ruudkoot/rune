(* What an operation costs (docs/performance.md, An operation's cost): each
   program of tests/perf/operations/operations.tsv runs twice, on a small and
   on a large argument, and the difference of the two is divided by the
   operations between them, so that what a run costs whatever it does drops
   out. The bytecode instructions, bytes and objects are `runevm --count`'s,
   and the machine instructions `perf`'s, in user mode.

     bin/rune-measure operations [TREE [TREE]] [OPTIONS]

   The programs are this tree's, and each TREE's own compiler, library and VM
   run them: this tree's where none is named, two trees beside each other. The
   compiles and the runs are the standing gate's. *)
structure MeasureOperations =
struct
  open MeasureCommon

  val listFile = "tests/perf/operations/operations.tsv"

  type operation = {name : string, source : string, small : string, large : string, count : real, unit : string,
                    most : real option list}   (* instructions, bytes, objects *)
  fun operations () : operation list =
    List.map (fn line =>
      case tabs line of
        [name, source, small, large, count, unit, instructions, bytes, objects] =>
          {name = name, source = source, small = small, large = large, count = decimal count, unit = unit,
           most = List.map (fn "-" => NONE | s => SOME (decimal s)) [instructions, bytes, objects]}
      | _ => raise Failed (listFile ^ ": a malformed line: " ^ line)) (MeasureGate.rowsOf (fromRoot listFile))

  fun program (o' : operation) (size, args) : MeasureGate.program =
    {label = #name o' ^ "-" ^ size, quick = true, group = "strict", kind = "source", what = #source o', args = args, expected = ""}

  (* what one operation costs on an engine: the three counts, and the machine instructions *)
  fun cost (rows : MeasureGate.row list) (o' : operation, engine) =
    let
      fun row size =
        List.find (fn r : MeasureGate.row => #program r = #name o' ^ "-" ^ size andalso #engine r = engine) rows
      fun each (a, b) = (b - a) / #count o'
    in
      case (row "small", row "large") of
        (SOME s, SOME l) =>
          SOME (ListPair.map (fn (a, b) => each (decimal a, decimal b)) (#count s, #count l),
                case (#user s, #user l) of (SOME a, SOME b) => SOME (each (a, b)) | _ => NONE)
      | _ => NONE
    end

  val usage = "operations [TREE [TREE]] [--filter TEXT|=NAME] [--engines LIST] [--runs N] [--jobs N] [--cpus LIST] [--out DIR]"
              ^ " (docs/performance.md, An operation's cost)"

  fun main args =
    let
      val filter = ref "" and names = ref "interpreter,tier1,tier2,native" and runs = ref 3 and jobs = ref 3
      val cpus = ref "2,4,6,8,10,12" and out = ref "" and given = ref ([] : string list)
      fun parse [] = ()
        | parse ("--filter" :: v :: rest) = (filter := v; parse rest)
        | parse ("--engines" :: v :: rest) = (names := v; parse rest)
        | parse ("--runs" :: v :: rest) = (runs := integer v; parse rest)
        | parse ("--jobs" :: v :: rest) = (jobs := integer v; parse rest)
        | parse ("--cpus" :: v :: rest) = (cpus := v; parse rest)
        | parse ("--out" :: v :: rest) = (out := v; parse rest)
        | parse (v :: rest) = if String.isPrefix "-" v then raise Usage usage else (given := !given @ [v]; parse rest)
      val () = parse args
      val () = need (!runs >= 0 andalso !jobs >= 1, "a number of runs or jobs out of range")
      val trees = case !given of [] => [root] | ts => List.map (OS.FileSys.fullPath o fromRoot) ts
      val sides = case trees of
                    [t] => [{name = "this", tree = t}]
                  | [b, t] => [{name = "base", tree = b}, {name = "this", tree = t}]
                  | _ => raise Usage usage
      val () = List.app MeasureGate.built trees
      val chosen = List.filter (fn o' : operation => BenchCatalog.matches (!filter) (#name o')) (operations ())
      val () = need (not (null chosen), "no operation matches")
      val engines = List.map MeasureGate.engineOf (fields #"," (!names))
      val out = MeasureGate.fresh ("operations", !out)
      val programs = List.concat (List.map (fn o' => [program o' ("small", #small o'), program o' ("large", #large o')]) chosen)
      val (measured, failures) =
        MeasureGate.measure {programs = programs, engines = engines, runs = !runs, jobs = !jobs,
                             cpus = List.map integer (fields #"," (!cpus)), out = out, costs = NONE}
                            (sides, MeasureGate.sources out programs (SOME root, NONE))
      val rows = List.map (fn (side : MeasureGate.side, rows) => (#name side, rows)) measured
      fun figures (SOME ([i, b, n], user), native) =
            [if native then "-" else fixed 2 i, fixed 2 b, fixed 3 n, case user of SOME u => fixed 1 u | NONE => "-"]
        | figures _ = ["-", "-", "-", "-"]
      fun line (o' : operation, e) =
        let
          val engine = MeasureGate.engineName e
          val costs = List.map (fn (_, rows) => cost rows (o', engine)) rows
        in
          "| " ^ String.concatWith " | " ([#name o', engine] @ List.concat (List.map (fn c => figures (c, e = MeasureGate.Native)) costs)) ^ " |"
        end
      (* an operation over what it may cost, on either side that is not the base *)
      fun over (o' : operation, e) =
        case cost (#2 (List.last rows)) (o', MeasureGate.engineName e) of
          NONE => []
        | SOME (counts, _) =>
            List.mapPartial (fn (what, c, SOME most) =>
                                  if c > most + 0.005 then SOME (#name o' ^ " on " ^ MeasureGate.engineName e ^ ": " ^ fixed 3 c ^ " " ^ what
                                                         ^ " an operation, and at most " ^ general most ^ " allowed") else NONE
                              | _ => NONE)
              (ListPair.map (fn (w, (c, m)) => (w, c, m)) (["instructions", "bytes", "objects"], ListPair.zip (counts, #most o')))
      val pairs = List.filter (fn (o', e) => MeasureGate.runsOn (program o' ("small", #small o'), e))
                    (List.concat (List.map (fn o' => List.map (fn e => (o', e)) engines) chosen))
      val reasons = failures @ List.concat (List.map over pairs)
      val four = ["Instructions", "Bytes", "Objects", "Machine instructions"]
      val heads = case rows of [_] => four | _ => List.map (fn h => h ^ ", base") four @ List.map (fn h => h ^ ", change") four
      val text = String.concat (List.map (fn l => l ^ "\n")
        (List.map (fn {name, tree} => name ^ ": " ^ tree) sides
         @ ["", "| Operation | Engine | " ^ String.concatWith " | " heads ^ " |", "|---|---|" ^ String.concat (List.map (fn _ => "---:|") heads)]
         @ List.map line pairs @ [""]
         @ List.map (fn o' : operation => "* " ^ #name o' ^ ": " ^ #unit o' ^ ", " ^ fixed 0 (#count o') ^ " between " ^ #small o' ^ " and " ^ #large o') chosen
         @ (if null reasons then [] else "" :: "FAIL:" :: "" :: List.map (fn r => "* " ^ r) reasons)))
    in
      write (out ^ "/report.md", text);
      say text;
      if null reasons then 0 else 1
    end
end
