(* The checks of a native executable's debug information (rune --native -o
   PROG; docs/plans/performance/ir-and-optimization.md, M17) and of the files
   generated for the native back end, with one command per independently
   rerunnable case. This module does not discover or schedule tests: Native
   owns the tree. *)
structure NativeChecks =
struct
  open Sh
  exception Check of string
  fun require (ok, message) = if ok then () else raise Check message
  val base = if env ("RUNE_TEST_RUN", "") = "" then root ^ "/tests/out/native" else run ^ "/native"
  fun safe s = String.translate (fn #"/" => "_" | c => str c) s
  fun directory name = let val dir = base ^ "/" ^ safe name in mkdirs dir; dir end
  (* What the tools print of the compiler's executable exceeds 64 MiB. Keep
     the file bound separate from the supervisor's small diagnostic output. *)
  val limits = {addressSpace = NONE, cpuTime = SOME 600, fileSize = SOME (1024 * 1024 * 1024), core = SOME 0}
  fun execute envf dir name command input =
    Children.exec limits (envf o unsetEnv ["FORCE_COLOR", "CLICOLOR_FORCE", "DEBUGINFOD_URLS"])
      {cmd = command, dir = SOME root, stdin = input, stdout = dir ^ "/" ^ name ^ ".out",
       stderr = dir ^ "/" ^ name ^ ".err", timeout = 600}
  fun call dir name command = execute (fn e => e) dir name command ""
  fun sameFiles (label, a, b) = require (same (a, b), label ^ ": " ^ difference (a, b))
  fun collapse xs =
    let fun go ([], acc) = List.rev acc
          | go (x :: rest, acc) = case acc of y :: _ => if x = y then go (rest, acc) else go (rest, x :: acc)
                                          | [] => go (rest, [x])
    in go (xs, []) end
  fun tool name =
    List.find (fn path => OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false)
      (List.map (fn dir => OS.Path.concat (if dir = "" then "." else dir, name)) (String.fields (fn c => c = #":") (env ("PATH", ""))))
  fun dwarfTool () =
    case tool "llvm-dwarfdump" of SOME path => SOME path
    | NONE =>
        let val versions = List.mapPartial (fn name => if String.isPrefix "llvm-dwarfdump-" name
                              then Option.map (fn n => (n, "/usr/bin/" ^ name)) (Int.fromString (String.extract (name, 15, NONE))) else NONE)
                                           (entries "/usr/bin")
        in case versions of [] => NONE | first :: rest => SOME (#2 (List.foldl (fn (x, best) => if #1 x > #1 best then x else best) first rest)) end
  fun after marker s = Substring.string (Substring.triml (size marker) (#2 (Substring.position marker (Substring.full s))))
  (* ---- native executables: what they say of their source and of their
     frames, as binutils', LLVM's and the debuggers' tools read it *)

  (* the number at the head of s, in decimal or in hexadecimal *)
  fun numberAt s = case StringCvt.scanString (Int.scan StringCvt.DEC) s of SOME n => n | NONE => raise Check ("no number in " ^ s)
  fun hexAt s = case StringCvt.scanString (IntInf.scan StringCvt.HEX) s of SOME n => n | NONE => raise Check ("no address in " ^ s)
  (* the back end's own account of the code (--dump-after=native): its
     functions, by index, with name, size and place in the code, and its
     landings, the function, the offset in it and the bytecode's pc whose
     line a trace names there *)
  fun nativeDump text =
    let
      fun line (l, (functions, landings)) =
        if String.isPrefix "function " l then
          let
            val id = numberAt (after "function " l)
            (* "function 12 (go): 752 bytes at 15344, ...": the last "): ", a name may have one *)
            fun find k = if k < 0 then raise Check ("a function of the dump not understood: " ^ l)
                         else if String.isPrefix "): " (String.extract (l, k, NONE)) then k else find (k - 1)
            val stop = find (size l - 3)
            val from = size "function " + size (Int.toString id) + 2
            val rest = String.extract (l, stop + 3, NONE)
          in ((id, String.substring (l, from, stop - from), numberAt rest, numberAt (after " bytes at " rest)) :: functions, landings) end
        else if String.isPrefix "  landing +" l then
          (case functions of
             (id, _, _, _) :: _ => (functions, (id, numberAt (after "  landing +" l), numberAt (after ": pc " l)) :: landings)
           | [] => raise Check "a landing of no function")
        else (functions, landings)
      val (functions, landings) = List.foldl line ([], []) (lines text)
    in (List.rev functions, List.rev landings) end
  (* the greatest key not past k of a vector sorted by its keys, and what it has *)
  fun floorOf (v, k : 'k, less : 'k * 'k -> bool) =
    let fun search (low, high) = if low >= high then low
                                 else let val m = (low + high) div 2 in if less (k, #1 (Vector.sub (v, m))) then search (low, m) else search (m + 1, high) end
    in case search (0, Vector.length v) of 0 => NONE | n => SOME (Vector.sub (v, n - 1)) end
  (* what a line has between its first two quotes *)
  fun quoted s =
    let val rest = after "\"" s
    in Substring.string (#1 (Substring.position "\"" (Substring.full rest))) end
  (* the rows of the tables of lines, by address: llvm-dwarfdump's with file, line and column, readelf's with the line *)
  fun dwarfRows text =
    let
      val files = ref ([] : (string * string) list)
      val index = ref ""
      (* a file's name by its number, the last asked for kept: rows of one come in runs *)
      val last = ref ("", "?")
      fun fileOf k =
        if k = #1 (!last) then #2 (!last)
        else let val name = case List.find (fn (n, _) => n = k) (!files) of SOME (_, name) => name | NONE => "?"
             in last := (k, name); name end
      fun line s =
        if String.isPrefix "file_names[" s then
          (index := trim (Substring.string (#1 (Substring.position "]" (Substring.full (after "[" s))))); NONE)
        else if String.isPrefix "name: \"" (trim s) then (files := (!index, quoted s) :: !files; last := ("", "?"); NONE)
        else if String.isPrefix "0x" s then
          (case String.tokens Char.isSpace s of
             address :: line :: col :: file :: _ =>
               if String.isSubstring "end_sequence" s then NONE
               else SOME (hexAt address, (fileOf file, line, col))
           | _ => NONE)
        else NONE
    in List.mapPartial line (lines text) end
  fun decodedRows text =
    List.mapPartial (fn l => case String.tokens Char.isSpace l of
        _ :: number :: address :: _ => if CharVector.all Char.isDigit number andalso String.isPrefix "0x" address
                                       then SOME (hexAt address, number) else NONE
      | _ => NONE) (lines text)

  datatype machine = Here | AArch64   (* the executable's: AArch64's read by its binutils *)
  fun exeDebug (machine, src) =
    let
      val dir = directory ((case machine of Here => "exe-debug-" | AArch64 => "exe-debug-aarch64-") ^ src)
      val (native, binutils) = case machine of Here => ("--native", "") | AArch64 => ("--native=aarch64-linux", "aarch64-linux-gnu-")
      val exe = dir ^ "/program" and rbc = dir ^ "/program.rbc"
      (* the compiler itself, by its build file, or a program *)
      val args = if src = "rune.build" then ["--build", src, "--whole", "--no-cache"] else words (OS.Path.base src ^ ".cargs") @ [src]
      fun tool (name, command) = require (call dir name command = 0, name ^ " failed: " ^ firstNonEmpty (dir ^ "/" ^ name ^ ".err"))
      val () = tool ("native", ["bin/rune", native, "--dump-after=native"] @ args @ ["-o", exe])
      val () = tool ("bytecode", ["bin/rune"] @ args @ ["-o", rbc])
      val () = tool ("disasm", ["bin/runevm", "--disasm", rbc])
      val (functions, landings) = nativeDump (read (dir ^ "/native.out"))
      val () = require (not (null functions), "the dump of the native code has no function")
      (* the bytecode's place of each pc: "\t; FILE:LINE:COLUMN", an inlined function's frames after it *)
      val places = Vector.fromList (List.mapPartial (fn l =>
        if String.isPrefix " " l andalso String.isSubstring "\t; " l then
          Option.map (fn pc => (pc, hd (String.tokens Char.isSpace (after "\t; " l) @ [""]))) (StringCvt.scanString (Int.scan StringCvt.DEC) l)
        else NONE) (lines (read (dir ^ "/disasm.out"))))

      (* .symtab: a symbol for each function, its name and index, at its place and of its size *)
      val () = tool ("nm", [binutils ^ "nm", "--numeric-sort", "--print-size", exe])
      val symbols = Vector.fromList (List.mapPartial (fn l => case String.tokens Char.isSpace l of
          address :: size :: kind :: rest => if kind = "t" then SOME (String.concatWith " " rest, (hexAt address, hexAt size)) else NONE
        | _ => NONE) (lines (read (dir ^ "/nm.out"))))
      val byName = Vector.fromList (sortBy (fn ((a, _), (b, _)) => a < b) (Vector.foldr op:: [] symbols))
      fun symbolName (id, name) = String.translate (fn c => if Char.isSpace c then "_" else str c) name ^ "#" ^ Int.toString id
      fun symbolOf (id, name) =
        let val wanted = symbolName (id, name)
        in case floorOf (byName, wanted, fn (a, b) => a < b) of
             SOME (n, at) => if n = wanted then at else raise Check ("no symbol " ^ wanted)
           | NONE => raise Check ("no symbol " ^ wanted)
        end
      val base = case functions of (id, name, _, start) :: _ => #1 (symbolOf (id, name)) - IntInf.fromInt start | [] => 0
      val () = List.app (fn (id, name, size, start) =>
                           let val (address, n) = symbolOf (id, name)
                           in require (address = base + IntInf.fromInt start andalso n = IntInf.fromInt size,
                                       "the symbol of function " ^ Int.toString id ^ " (" ^ name ^ ") is not at its code") end) functions
      val starts = Vector.fromList (List.map (fn (id, _, size, start) => (id, (start, size))) functions)
      val entries = Vector.fromList (List.mapPartial (fn l =>
        if not (String.isPrefix "function " l) then NONE
        else SOME (numberAt (after "function " l), if String.isSubstring ", register entry +" l then numberAt (after ", register entry +" l) else 0))
        (lines (read (dir ^ "/native.out"))))
      fun entryOf id = case floorOf (entries, id, op <) of SOME (_, k) => k | NONE => 0
      fun addressOf (id, offset) = case floorOf (starts, id, op <) of
                                     SOME (_, (start, _)) => base + IntInf.fromInt (start + offset) | NONE => base
      val stop = List.foldl (fn ((_, _, size, start), m) => IntInf.max (m, base + IntInf.fromInt (start + size))) base functions

      (* the tables of lines: one reading by two tools, of places of the
         bytecode, but the few whose bytecode was folded away *)
      val () = tool ("dwarf", [valOf (dwarfTool ()), "--debug-line", exe])
      val () = tool ("readelf", ["readelf", "--debug-dump=decodedline", exe])
      fun ours rows = List.filter (fn (a, _) => a >= base andalso a < stop) rows
      val rows = ours (dwarfRows (read (dir ^ "/dwarf.out")))
      val () = require (not (null rows), "no line of the program's in .debug_line")
      val () = require (List.map (fn (a, (_, l, _)) => (a, l)) rows = ours (decodedRows (read (dir ^ "/readelf.out"))),
                        "readelf and llvm-dwarfdump read different lines")
      fun placeOf (file, line, col) = String.concatWith ":" [file, line, col]
      val known = Vector.fromList (List.map (fn p => (p, ())) (sort (collapse (Vector.foldr (fn ((_, p), ps) => p :: ps) [] places))))
      fun isKnown p = case floorOf (known, p, op <) of SOME (q, ()) => p = q | NONE => false
      val foreign = List.filter (fn (_, p as (_, l, _)) => l <> "0" andalso not (isKnown (placeOf p))) rows
      val () = require (100 * List.length foreign <= List.length rows,
                        Int.toString (List.length foreign) ^ " of " ^ Int.toString (List.length rows) ^ " lines are none of the bytecode's: "
                        ^ (case foreign of (_, p) :: _ => placeOf p | [] => ""))

      (* each landing, which a frame waits at, has the place its trace names,
         the instruction's before its pc; code of no position has none *)
      val byAddress = Vector.fromList rows
      fun placeAt address = case floorOf (byAddress, address, IntInf.<) of SOME (_, p as (_, l, _)) => if l = "0" then NONE else SOME p | NONE => NONE
      val () = List.app (fn (id, offset, pc) =>
                 case (placeAt (addressOf (id, offset)), floorOf (places, pc - 1, op <)) of
                   (SOME p, SOME (_, want)) =>
                     require (placeOf p = want, "function " ^ Int.toString id ^ " +" ^ Int.toString offset ^ " (pc " ^ Int.toString pc
                                                ^ ") is of " ^ placeOf p ^ ", the bytecode's of " ^ want)
                 | (SOME p, NONE) => raise Check ("a landing of " ^ placeOf p ^ " where the bytecode has no line")
                 | (NONE, _) => ()) landings

      (* addr2line names the function and the line of the place in each
         function that every call passes, where its first line begins, and
         of each landing *)
      val asked = List.map (fn (id, _, _, _) => (id, entryOf id)) functions @ List.map (fn (id, offset, _) => (id, offset)) landings
      val () = write (dir ^ "/addresses", String.concat (List.map (fn a => "0x" ^ IntInf.fmt StringCvt.HEX (addressOf a) ^ "\n") asked))
      val () = require (execute (fn e => e) dir "addr2line" [binutils ^ "addr2line", "-f", "-e", exe] (dir ^ "/addresses") = 0, "addr2line failed")
      fun pairs (a :: b :: rest) = (a, b) :: pairs rest | pairs _ = []
      val answers = pairs (lines (read (dir ^ "/addr2line.out")))
      val names = Vector.fromList (List.map (fn (id, name, _, _) => (id, symbolName (id, name))) functions)
      val () = require (List.length answers = List.length asked, "addr2line returned the wrong number of locations")
      val () = ListPair.app (fn ((id, offset), (name, location)) =>
                 let
                   val location = Substring.string (#1 (Substring.position " (discriminator" (Substring.full location)))
                   val want = case floorOf (names, id, op <) of SOME (_, n) => n | NONE => "?"
                 in
                   require (name = want, "addr2line names " ^ name ^ " where " ^ want ^ " is");
                   case placeAt (addressOf (id, offset)) of
                     SOME (file, line, _) =>
                       require (location = file ^ ":" ^ line orelse location = root ^ "/" ^ file ^ ":" ^ line,
                                "addr2line: expected " ^ file ^ ":" ^ line ^ ", got " ^ location)
                   | NONE => ()
                 end) (asked, answers)

      (* the DWARF is sound, and .eh_frame has the frame of every function,
         whole: an entry from where every call passes, as .debug_info has
         it, and one of what comes before *)
      val () = tool ("verify", [valOf (dwarfTool ()), "--verify", exe])
      val () = require (String.isSubstring "No errors." (read (dir ^ "/verify.out")) andalso read (dir ^ "/verify.err") = "",
                        "llvm-dwarfdump --verify: " ^ firstNonEmpty (dir ^ "/verify.err"))
      val () = tool ("frames", [valOf (dwarfTool ()), "--eh-frame", exe])
      val ranges = Vector.fromList (sortBy (fn ((a, _), (b, _)) => IntInf.< (a, b)) (List.mapPartial (fn l =>
        if String.isSubstring " FDE cie=" l then
          let val r = after "pc=" l in SOME (hexAt r, hexAt (after "..." r)) end
        else NONE) (lines (read (dir ^ "/frames.out")))))
    in
      List.app (fn (id, name, size, _) =>
                  let
                    val from = addressOf (id, entryOf id)
                    val whole = case floorOf (ranges, from, IntInf.<) of SOME (a, b) => a = from andalso b >= addressOf (id, size) | NONE => false
                    val preamble = case floorOf (ranges, addressOf (id, 0), IntInf.<) of SOME (_, b) => b >= from | NONE => false
                  in require (whole andalso preamble, ".eh_frame has no entry of function " ^ Int.toString id ^ " (" ^ name ^ ")") end) functions
    end

  (* gdb and lldb on an executable: they stop at a source line, in the
     function of that line, and in the runtime's C that SML code calls, and
     show the C frames that entered it from both; and gdb finds main from
     every instruction of a function that moves the machine stack's pointer
     (tests/aot/unwind.sml, each of its allocations a collection), and from
     the stub that its syncs call *)
  fun exeDebugger debugger () =
    let
      val dir = directory ("exe-debugger-" ^ debugger)
      fun make (src, exe) = require (call dir "compile" ["bin/rune", "--native", src, "-o", exe] = 0, "cannot compile " ^ src)
      val exe = dir ^ "/nqueens" and stack = dir ^ "/unwind"
      val () = make ("examples/nqueens.sml", exe)
      val path = case tool debugger of SOME path => path | NONE => raise Check (debugger ^ " is unavailable")
      fun inOrder (text, wanted, what) =
        ignore (List.foldl (fn (w, rest) =>
                              let val (_, found) = Substring.position w rest
                              in if Substring.isEmpty found then raise Check (debugger ^ " shows no " ^ w ^ " " ^ what) else found end)
                           (Substring.full text) wanted)
    in
      if debugger = "gdb" then
        let
          val () = require (call dir "gdb" [path, "-nx", "-batch", "-ex", "break nqueens.sml:5", "-ex", "run", "-ex", "info line *$pc",
                                            "-ex", "bt", "-ex", "delete", "-ex", "break p_print", "-ex", "continue", "-ex", "bt", exe] = 0, "gdb failed")
          (* a breakpoint on a function's name, and on its first line, reached by a call from native code *)
          fun named (exe, name) =
            let val () = require (call dir "nm" ["nm", exe] = 0, "nm failed")
            in case List.find (String.isPrefix (name ^ "#")) (List.map (List.last o String.tokens Char.isSpace) (lines (read (dir ^ "/nm.out")))) of
                 SOME s => s
               | NONE => raise Check ("no function " ^ name)
            end
          val () = require (call dir "names" [path, "-nx", "-batch", "-ex", "break " ^ named (exe, "foldl"), "-ex", "run", "-ex", "delete",
                                              "-ex", "break nqueens.sml:4", "-ex", "continue", exe] = 0, "gdb failed on the names")
          val () = inOrder (read (dir ^ "/names.out"), ["Breakpoint 1, foldl#", "Breakpoint 2, go#", " () at examples/nqueens.sml:4"],
                            "at a function's name and first line")
          val out = read (dir ^ "/gdb.out")
          val () = inOrder (out, ["Line 5 of \"examples/nqueens.sml\"", "#0", "go#", " () at examples/nqueens.sml:5", "in jit_run ", "in vm_loop ", "in main "],
                            "where SML code stops")
          val () = inOrder (out, ["Breakpoint 2", "#0", "p_print ", "#1", "in <toplevel>#0 () at examples/nqueens.sml:19", "in jit_run ", "in main "],
                            "where the runtime's C stops")
          (* and from the C that the JIT's region calls, the top level's return *)
          val () = require (call dir "region" [path, "-nx", "-batch", "-ex", "break jit_h_return", "-ex", "run", "-ex", "bt", exe] = 0,
                            "gdb failed on the region")
          val () = inOrder (read (dir ^ "/region.out"), ["Breakpoint 1", "#0", "jit_h_return ", "in jit_run ", "in main "], "from the JIT's region")
          val () = make ("tests/aot/unwind.sml", stack)
          val steps = 600
          val () = write (dir ^ "/steps.gdb", String.concatWith "\n"
            (["set pagination off", "set confirm off", "break " ^ named (stack, "loop"), "run", "delete", "set $n = 0", "while $n < " ^ Int.toString steps, "nexti", "bt -1",
              "set $n = $n + 1", "end", "break rune_native_sync", "continue", "set $n = 0", "while $n < 5", "stepi", "bt", "set $n = $n + 1", "end"]) ^ "\n")
          val () = require (execute (setEnv ("RUNEVM_OPTIONS", "--gc-stress 1")) dir "steps" [path, "-nx", "-batch", "-x", dir ^ "/steps.gdb", stack] "" = 0,
                            "gdb failed on the steps")
          val frames = List.filter (String.isPrefix "#") (lines (read (dir ^ "/steps.out")))
          val outer = List.filter (String.isSubstring " in main ") frames
          val stubs = List.filter (fn l => String.isPrefix "#0" l andalso String.isSubstring "rune_native_sync" l) frames
          val callers = List.filter (fn l => String.isPrefix "#1" l andalso String.isSubstring " in loop#" l) frames
        in
          require (List.length outer = steps + 5, "gdb finds main from " ^ Int.toString (List.length outer) ^ " of " ^ Int.toString (steps + 5) ^ " places");
          require (List.length stubs = 5 andalso List.length callers = 5, "gdb does not find the caller of the stub")
        end
      else
        let
          val () = require (call dir "lldb" [path, "-b", "-o", "breakpoint set -f nqueens.sml -l 5", "-o", "run", "-o", "bt", "-o", "breakpoint delete 1",
                                             "-o", "breakpoint set -n p_print", "-o", "continue", "-o", "bt", exe] = 0, "lldb failed")
          val out = read (dir ^ "/lldb.out")
        in
          inOrder (out, ["stop reason = breakpoint 1", "(lldb) bt", "frame #0", "`go#", " at nqueens.sml:5", "`jit_run", "`vm_loop", "`main"], "where SML code stops");
          inOrder (out, ["stop reason = breakpoint 2", "(lldb) bt", "frame #0", "`p_print", "frame #1", "`<toplevel>#0 at nqueens.sml:19", "`jit_run", "`main"],
                   "where the runtime's C stops")
        end
    end

  fun templates () =
    let val dir = directory "templates"
        (* lib/native's sequences, their signature and its layout (M13 of the ir-and-optimization roadmap) *)
        fun one (name, args, file) =
          (require (call dir name ("bin/runenative-templates" :: args) = 0, "cannot generate " ^ file);
           sameFiles ("native back end's " ^ name, file, dir ^ "/" ^ name ^ ".out"))
    in one ("sequences", [], "lib/native/native_sequences.sml");
       one ("sequences-a64", ["--aarch64"], "lib/native/native_sequences_a64.sml");
       one ("signature", ["--signature"], "lib/native/native_sequences_sig.sml");
       one ("layout", ["--layout"], "lib/native/native_layout.sml")
    end
  fun protect name f () = f () handle Check message => say ("FAIL native " ^ name ^ ": " ^ message ^ "\n")
                                    | BytecodeFixture.Bad message => say ("FAIL native " ^ name ^ ": " ^ message ^ "\n")
  fun command ["native-exe-debug", src] = SOME (protect src (fn () => exeDebug (Here, src)))
    | command ["native-exe-debug", "--aarch64", src] = SOME (protect src (fn () => exeDebug (AArch64, src)))
    | command ["native-exe-debugger", debugger] = SOME (protect debugger (exeDebugger debugger))
    | command ["native-templates"] = SOME (protect "templates" templates)
    | command ["native-assemble", opdefs, primdefs, listing, out] =
        SOME (fn () => write (out, BytecodeFixture.assemble {opdefs = opdefs, primdefs = primdefs, listing = listing}))
    | command _ = NONE
end
