(* The share of suspensions (docs/performance.md, The Haskell base): for each
   Haskell program of the standing gate, how many suspensions a run makes and
   what it does to them, beside its instructions and objects.

     bin/rune-measure suspensions [TREE] [--filter TEXT|=LABEL] [--out DIR]

   The program is TREE's rhc's, at the level rhc has where none is named, and
   runs on this tree's bin/runevm-census (docs/census.md), which counts what
   each instruction executed; what an instruction is, the disassembly says.
   FORCE is a demand for a value, ENTER the run of a suspension that had none,
   BLACKHOLE and UPDATE what such a run does to it first and last. *)
structure MeasureSuspensions =
struct
  open MeasureCommon

  val opcodes = ["FORCE", "ENTER", "BLACKHOLE", "UPDATE"]

  (* what the instructions of each opcode executed, by the census's pcs.bin: a count of eight bytes, the
     least first, for each byte of code *)
  fun executions (listing, counts) =
    let
      fun count pc =
        let fun go (~1, n) = n | go (i, n) = go (i - 1, n * 256.0 + Real.fromInt (Word8.toInt (Word8Vector.sub (counts, 8 * pc + i))))
        in go (7, 0.0) end
      fun line (l, sums) =
        case String.tokens Char.isSpace l of
          pc :: opcode :: _ =>
            (case Int.fromString pc of
               SOME pc => List.map (fn (name, n) => if name = opcode then (name, n + count pc) else (name, n)) sums
             | NONE => sums)
        | _ => sums
    in List.foldl line (List.map (fn name => (name, 0.0)) opcodes) (lines listing) end

  fun bytes file =
    let val s = BinIO.openIn file val v = BinIO.inputAll s in BinIO.closeIn s; v end

  val header = "program\tinstructions\tobjects\tsuspensions\tforces\tentered\tblackholed\tupdated"
  val usage = "suspensions [TREE] [--filter TEXT|=LABEL] [--out DIR] (docs/performance.md, The Haskell base)"

  fun main args =
    let
      val filter = ref "" and out = ref "" and given = ref ([] : string list)
      fun parse [] = ()
        | parse ("--filter" :: v :: rest) = (filter := v; parse rest)
        | parse ("--out" :: v :: rest) = (out := v; parse rest)
        | parse (v :: rest) = if String.isPrefix "-" v then raise Usage usage else (given := !given @ [v]; parse rest)
      val () = parse args
      val tree = case !given of [] => root | [t] => OS.FileSys.fullPath (fromRoot t) | _ => raise Usage usage
      val () = MeasureGate.built tree
      val census = fromRoot "bin/runevm-census"
      val () = need (exists census, "no bin/runevm-census: make vm-census")
      val chosen = List.filter (fn p : MeasureGate.program => #kind p = "haskell" andalso BenchCatalog.matches (!filter) (#label p)) (MeasureGate.programs ())
      val () = need (not (null chosen), "no program matches")
      val out = MeasureGate.fresh ("suspensions", !out)
      val side = {name = "this", tree = tree} : MeasureGate.side
      val sources = MeasureGate.sources out chosen (SOME root, NONE)
      val environment = MeasureGate.environment []
      fun one (p : MeasureGate.program) =
        let
          val how = MeasureGate.describe out sources p
          val dir = MeasureGate.directory (side, sources) (out ^ "/" ^ #label p)
          fun run (name, args, input) =
            successful (child {args = args, directory = dir, input = input, prefix = dir ^ "/" ^ name, timeout = 1200, environment = fn _ => environment})
          val () = List.app (fn (file, name) => copy file (dir ^ "/" ^ name)) (#files how)
          val () = ignore (run ("compile", valOf (#build how) MeasureGate.Tier2, ""))
          val output = run ("census", [census, "--jit=off", "--count", "--census-dir", "census", "--census-every", "0", "--census-summary", "prog.rbc"], #input how)
          val () = case #check how {output = output, dir = dir} of SOME why => raise Failed (#label p ^ ": " ^ why) | NONE => ()
          val listing = run ("listing", ["tree/bin/runevm", "--disasm", "prog.rbc"], "")
          val (instructions, objects) =
            case MeasureGate.countOf (read (dir ^ "/census.stderr")) of
              SOME [i, _, n] => (decimal i, decimal n) | _ => raise Failed (#label p ^ ": no count")
          val made = case find "thunk_make\tPTR\t" (read (dir ^ "/census/census.txt")) of
                       SOME l => decimal (List.nth (tabs l, 2)) | NONE => 0.0
          val executed = List.map #2 (executions (listing, bytes (dir ^ "/census/pcs.bin")))
        in rmTree (dir ^ "/census"); (#label p, instructions, objects, made, executed) end
      val all = List.map (fn p => (say (#label p ^ "\n"); one p)) chosen
      fun percent (a, b) = if b > 0.0 then fixed 1 (100.0 * a / b) else "-"
      (* the instructions that make a suspension or do something to it, over all *)
      fun share (_, instructions, _, made, executed) = 100.0 * (made + List.foldl op+ 0.0 executed) / instructions
      fun row (r as (label, instructions, objects, made, executed)) =
        case executed of
          [forces, entered, _, _] =>
            "| " ^ String.concatWith " | " [label, fixed 0 instructions, fixed 0 made, percent (made, objects), fixed 1 (1000.0 * made / instructions),
                                            fixed 0 forces, fixed 1 (1000.0 * forces / instructions), percent (entered, forces), fixed 1 (share r)] ^ " |"
        | _ => raise Failed "the opcodes"
      fun middle f = case MeasureGate.median (List.map f all) of SOME m => fixed 1 m | NONE => "-"
      val text = String.concat (List.map (fn l => l ^ "\n")
        (["The suspensions of " ^ Int.toString (length all) ^ " Haskell programs, compiled by the rhc of " ^ tree ^ ".", "",
          "| Program | Instructions | Suspensions made | % of objects | a 1000 instructions | Forces | a 1000 instructions | % that enter | % of instructions, in all |",
          "|---|---:|---:|---:|---:|---:|---:|---:|---:|"]
         @ List.map row all
         @ ["", "The medians: " ^ middle (fn (_, _, objects, made, _) => 100.0 * made / objects) ^ "% of the objects, "
                ^ middle (fn (_, i, _, made, _) => 1000.0 * made / i) ^ " suspensions and "
                ^ middle (fn (_, i, _, _, e) => 1000.0 * hd e / i) ^ " forces a 1000 instructions, "
                ^ middle share ^ "% of the instructions in all."]))
    in
      write (out ^ "/suspensions.tsv", header ^ "\n" ^ String.concat (List.map (fn (l, i, n, made, e) =>
               String.concatWith "\t" (l :: List.map (fixed 0) ([i, n, made] @ e)) ^ "\n") all));
      write (out ^ "/report.md", text);
      say text;
      0
    end
end
