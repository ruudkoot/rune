(* Random programs of Standard ML (RandomSml) as a test of the native back
   end (docs/testing.md, Random programs). A seed is a program and a way to
   make and run it. The reference is the program's bytecode at -O0,
   interpreted, which no pass that optimises has touched, and no machine
   code. The program is then made with native code at the seed's level, under
   the lints, and run natively: it has to print the same and exit the same,
   without a function that the back end left, an instruction interpreted or a
   function that the JIT compiled; and the bytecode of that compile has to
   print the same, interpreted and at tier 2, and to allocate the same, which
   says also on which side of Low a fault is. One that fails is made smaller
   (RandomCut) and kept. *)
structure RandomRun =
struct
  open Sh

  type config = {rune : string, vm : string, out : string, cuts : int, size : int option}
  (* a seed's way: the level, the collector's options and what else the
     compile is told *)
  type way = {level : int, gc : string list, fibers : bool, prims : bool}
  type seed = {way : way, program : RandomSml.options}

  (* Seeds 1 to 20 have every level with and without an interrupt that waits,
     each collector, and one top level of some thousand bindings. *)
  fun seeded (n : int, size : int option) : seed =
    let
      val bindings = if n mod 20 = 7 then 2000 + n mod 7 * 300 else if n mod 10 = 3 then 200 + n mod 11 * 50 else 0
    in
      {way = {level = n mod 4, fibers = n mod 7 = 2, prims = false,
              gc = case n mod 5 of 1 => ["--nursery", "4096", "--gc-stress", "101"]
                                 | 3 => ["--gc", "low-pause", "--nursery", "4096", "--gc-stress", "101", "--gc-stress-cycles"]
                                 | _ => []},
       program = {seed = n, size = case size of SOME k => k | NONE => if bindings > 1000 then 4 else 24,
                  interrupted = n div 4 mod 4 = 1, bindings = bindings, inside = bindings < 1000, suspensions = false, callbacks = false}}
    end
  fun describe ({level, gc, fibers, prims} : way) =
    String.concatWith " " (["--level", Int.toString level] @ (if fibers then ["--fibers"] else []) @ (if prims then ["--allow-prim"] else [])
                           @ (if null gc then [] else ["--gc=" ^ String.concatWith "," gc]))

  (* what a question whether a program fails still has to ask: everything; or
     what native code does, where the bytecode of the same compile did what
     -O0's does, and may stand for it; or whether it compiles *)
  datatype asked = Everything | TheNative | TheCompile
  datatype verdict = Right
                   | Wrong of {class : string, why : string, enough : asked}
                   | NoProgram of string   (* the generator's fault: it is not typed, or does not end *)

  fun judge (c : config, dir, text, {level, gc, fibers, prims} : way, asked) : verdict =
    let
      val () = (rmTree dir; mkdirs dir)
      fun f name = dir ^ "/" ^ name
      val () = write (f "program.sml", text)
      fun compile (options, rbc, err) =
        execEnv ((if fibers then setEnv ("RUNE_NATIVE_FIBERS", "1") else fn e => e) o setEnv ("RUNE_NATIVE_STATS", "2"))
                {cmd = [#rune c, "--no-warnings"] @ (if prims then ["--allow-prim"] else []) @ options @ [f "program.sml", "-o", f rbc],
                 dir = NONE, stdin = "", stdout = f err, stderr = f err, timeout = 300}
      (* in seconds: a program ends in a few hundredths of one, and one that is
         made smaller for not ending waits for it again and again *)
      val limit = if asked = Everything then 60 else 10
      fun run (name, options, rbc) =
        exec {cmd = [#vm c] @ options @ ["--count", "--jit-stats", f rbc], dir = NONE, stdin = "", stdout = f (name ^ ".out"), stderr = f (name ^ ".err"), timeout = limit}
      (* what the compiler says, but for the numbers that were asked for *)
      fun said err = case List.filter (not o String.isPrefix "native: ") (lines (read (f err))) of l :: _ => l | [] => ""
      fun allocated name =
        case NativeLeft.numbers ("runevm: count: # instructions # bytes # objects", read (f (name ^ ".err"))) of SOME (_ :: ns) => String.concatWith " " (List.map IntInf.toString ns) | _ => ""
      fun wrong (class, why) = {class = class, why = why}
      fun made lint = compile (["-O" ^ Int.toString level, "--native", "--lint=" ^ lint], "program.rbc", "program.cerr") = 0
      (* the reference, which has to end, and well; then what is asked of it *)
      fun reference (compiled, rbc, next) =
        if not compiled then NoProgram ("it does not compile at -O0: " ^ firstNonEmpty (f "reference.cerr"))
        else case run ("reference", ["--jit=off"], rbc) of
               0 => next ()
             | 124 => NoProgram "it does not end"
             | code => NoProgram ("it exits with " ^ Int.toString code ^ ": " ^ firstNonEmpty (f "reference.err"))
      fun atO0 () = compile (["-O0"], "reference.rbc", "reference.cerr") = 0
      (* a run against the reference: what it prints and how it ends *)
      fun differs (name, what, options, rbc) =
        let val code = run (name, options, rbc)
        in
          if code = 124 then SOME (wrong (what ^ " does not end", "after " ^ Int.toString limit ^ " s"))
          else if code <> 0 then SOME (wrong (what ^ " ends otherwise", "exit " ^ Int.toString code ^ " for 0: " ^ firstNonEmpty (f (name ^ ".err"))))
          else if not (same (f "reference.out", f (name ^ ".out"))) then SOME (wrong (what ^ " prints otherwise", difference (f "reference.out", f (name ^ ".out"))))
          else NONE
        end
      fun native () =
        case differs ("native", "native code", "--native" :: gc, "program.rbc") of
          SOME w => SOME w
        | NONE =>
            let
              val {refused, interpreted, compiled} = NativeLeft.numbersOf {compile = read (f "program.cerr"), run = SOME (read (f "native.err"))}
              fun nought n = n = SOME (IntInf.fromInt 0)
            in
              if not (nought refused) then SOME (wrong ("a function without native code", String.concatWith "; " (NativeLeft.why (read (f "program.cerr")))))
              else if not (nought interpreted andalso nought compiled) then SOME (wrong ("a native run that is not all native", String.concatWith "; " (List.filter (String.isPrefix "runevm: ") (lines (read (f "native.err"))))))
              else NONE
            end
      fun allocates than =
        if allocated than = allocated "native" then NONE
        else SOME (wrong ("native code allocates otherwise", allocated "native" ^ " bytes and objects, and its bytecode " ^ allocated than))
      fun bytecode () =
        case differs ("bytecode", "the same compile's bytecode", ["--jit=off"], "program.rbc") of
          SOME w => SOME w
        | NONE => differs ("tier2", "tier 2", ["--jit=all", "--jit-tier=2"], "program.rbc")
      fun failed ({class, why}, enough) = Wrong {class = class, why = why, enough = enough}
      fun uncompiled () = failed (wrong ("no compile", said "program.cerr"), TheCompile)
      fun native' than = case native () of SOME w => SOME w | NONE => allocates than
    in
      case asked of
        Everything =>
          reference (atO0 (), "reference.rbc", fn () =>
            if not (made "2") then uncompiled ()
            else
              case (bytecode (), native' "bytecode") of
                (NONE, NONE) => Right
              | (NONE, SOME w) => failed (w, TheNative)
              | (SOME w, NONE) => failed (w, Everything)
              (* both: the fault is before the two part *)
              | (SOME {class = other, ...}, SOME {class, why}) =>
                  failed (if String.isSubstring "prints" other andalso String.isSubstring "prints" class then wrong ("native code and its bytecode print otherwise", why) else wrong (class, why), Everything))
      | TheNative =>
          if made "0" then reference (true, "program.rbc", fn () => case native' "reference" of NONE => Right | SOME w => failed (w, TheNative))
          else NoProgram ("it does not compile: " ^ said "program.cerr")
      | TheCompile => if made "2" then Right else reference (atO0 (), "reference.rbc", uncompiled)
    end

  (* the function whose line differs, of a verdict that tells one *)
  fun hint why =
    case String.fields (fn c => c = #":") why of
      _ :: rest => (case String.tokens Char.isSpace (String.concat rest) of w :: _ => if String.isPrefix "f" w then SOME w else NONE | [] => NONE)
    | [] => NONE

  (* a seed's program judged; one that fails kept in DIR/seedN, as it was
     (program.sml) and as small as it was made (cut.sml), each with its way
     in its first line, for the command run *)
  fun check (c : config) (n : int, {way, program} : seed) : bool =
    let
      val dir = #out c ^ "/seed" ^ Int.toString n
      val p = RandomSml.program program
      fun labelled (way, p) = "(* random: " ^ describe way ^ " *)\n" ^ RandomSml.show p
      fun failed (what, more) = (say ("FAIL random " ^ Int.toString n ^ " (" ^ describe way ^ (if #interrupted program then ", interrupted" else "") ^ "): " ^ what ^ "\n" ^ more); false)
      fun kept (way, p) = (rmTree dir; mkdirs dir; write (dir ^ "/program.sml", labelled (way, p)))
    in
      case judge (c, dir, RandomSml.show p, way, Everything) of
        Right => (rmTree dir; true)
      | NoProgram why => (kept (way, p); failed ("the program is none: " ^ why, "  kept in " ^ dir ^ "/program.sml\n"))
      | Wrong {class, why, enough} =>
          let
            val () = kept (way, p)
            fun fails way q = case judge (c, dir ^ "/cut", RandomSml.show q, way, enough) of Wrong w => #class w = class | _ => false
            (* without the collector's stress, and not as for fibers, where that will do *)
            val way = List.foldl (fn (simpler, way) => if simpler way <> way andalso fails (simpler way) p then simpler way else way) way
                                 [fn {level, fibers, prims, ...} => {level = level, gc = [], fibers = fibers, prims = prims},
                                  fn {level, gc, prims, ...} => {level = level, gc = gc, fibers = false, prims = prims}]
            val (q, asked) = RandomCut.cut {fails = fails way, most = #cuts c, hint = hint why} p
            val small = labelled (way, q)
          in
            write (dir ^ "/cut.sml", small);
            rmTree (dir ^ "/cut");
            failed (class ^ ": " ^ why, "  made smaller in " ^ Int.toString asked ^ " compiles, from " ^ Int.toString (size (RandomSml.show p)) ^ " bytes to " ^ Int.toString (size small)
                                        ^ ": bin/rune-random run " ^ dir ^ "/cut.sml\n")
          end
    end

  (* The harness held to a fault it is to find: a VM that has another name for
     Overflow where it runs native code. A seed's program that prints the
     name has to fail, to be made one function that prints it, and to fail
     so for as long as the fault is there. What is wrong, if anything is. *)
  fun planted (c : config) (n, {way, program} : seed) : string option =
    let
      val dir = #out c
      val () = mkdirs dir
      val () = write (dir ^ "/vm", String.concat
                 ["#!/bin/sh\ncase \" $* \" in\n*' --native '*) ", quote (#vm c), " \"$@\" > \"$0.out\"; code=$?; sed s/Overflow/Overfull/ \"$0.out\"; exit $code;;\n",
                  "*) exec ", quote (#vm c), " \"$@\";;\nesac\n"])
      val () = Posix.FileSys.chmod (dir ^ "/vm", Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr, Posix.FileSys.S.ixusr])
      val false' = {rune = #rune c, vm = dir ^ "/vm", out = dir, cuts = #cuts c, size = #size c}
      val seen = not (check false' (n, {way = way, program = program}))
      val cut = dir ^ "/seed" ^ Int.toString n ^ "/cut.sml"
      val text = if seen then read cut else ""
      fun again c = judge (c, dir ^ "/again", text, way, Everything)
      fun functions text = List.length (List.filter (String.isPrefix "fun f") (lines text))
    in
      if not seen then SOME "it is not seen"
      else if functions text <> 1 then SOME (Int.toString (functions text) ^ " functions are left in " ^ cut)
      else if size text > 1500 then SOME (Int.toString (size text) ^ " bytes are left in " ^ cut)
      else case (again false', again c) of
             (Wrong {class = "native code prints otherwise", ...}, Right) => NONE
           | (Wrong {class, why, ...}, Right) => SOME ("what is left fails otherwise: " ^ class ^ ": " ^ why)
           | (_, Right) => SOME "what is left does not fail"
           | _ => SOME "what is left fails without the fault"
    end
end
