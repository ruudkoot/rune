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
      val entries = Vector.fromList (List.mapPartial (fn l =>
        if not (String.isPrefix "function " l) then NONE
        else SOME (numberAt (after "function " l), if String.isSubstring ", register entry +" l then numberAt (after ", register entry +" l) else 0))
        (lines (read (dir ^ "/native.out"))))
      fun entryOf id = case floorOf (entries, id, op <) of SOME (_, k) => k | NONE => 0
      (* the bytecode's place of each pc: "\t; FILE:LINE:COLUMN", an inlined function's frames after it *)
      val places = Vector.fromList (List.mapPartial (fn l =>
        if String.isPrefix " " l andalso String.isSubstring "\t; " l then
          Option.map (fn pc => (pc, hd (String.tokens Char.isSpace (after "\t; " l) @ [""]))) (StringCvt.scanString (Int.scan StringCvt.DEC) l)
        else NONE) (lines (read (dir ^ "/disasm.out"))))
      (* and of each function's first instruction *)
      val firsts =
        let
          fun one (l, (begun, found)) =
            if String.isPrefix "function " l then (SOME (numberAt (after "function " l)), found)
            else
              case begun of
                SOME id => if String.isPrefix " " l then (NONE, (id, if String.isSubstring "\t; " l then hd (String.tokens Char.isSpace (after "\t; " l) @ [""]) else "") :: found)
                           else (begun, found)
              | NONE => (begun, found)
        in Vector.fromList (List.rev (#2 (List.foldl one (NONE, []) (lines (read (dir ^ "/disasm.out")))))) end

      (* .symtab: one symbol for each function, its name and index, from
         where every call of it passes to its end; and one of what comes
         before, NAME.entry, where something does *)
      val () = tool ("nm", [binutils ^ "nm", "--numeric-sort", "--print-size", exe])
      val symbols = Vector.fromList (List.mapPartial (fn l => case String.tokens Char.isSpace l of
          address :: size :: kind :: rest => if kind = "t" then SOME (String.concatWith " " rest, (hexAt address, hexAt size)) else NONE
        | _ => NONE) (lines (read (dir ^ "/nm.out"))))
      val byName = Vector.fromList (sortBy (fn ((a, _), (b, _)) => a < b) (Vector.foldr op:: [] symbols))
      fun symbolName (id, name) = String.translate (fn c => if Char.isSpace c then "_" else str c) name ^ "#" ^ Int.toString id
      fun namedIn (table, wanted) = case floorOf (table, wanted, fn (a : string, b) => a < b) of
                                      SOME (n, at) => if n = wanted then SOME at else NONE
                                    | NONE => NONE
      fun symbolOf name = case namedIn (byName, name) of SOME at => at | NONE => raise Check ("no symbol " ^ name)
      val () = Vector.appi (fn (k, (name, _)) =>
                              require (k = 0 orelse #1 (Vector.sub (byName, k - 1)) <> name orelse not (Char.contains name #"#"),
                                       "two symbols " ^ name)) byName
      val base = case functions of
                   (id, name, _, start) :: _ => #1 (symbolOf (symbolName (id, name))) - IntInf.fromInt (start + entryOf id)
                 | [] => 0
      val () = List.app (fn (id, name, size, start) =>
                 let
                   val name = symbolName (id, name) and entry = entryOf id
                   val at = base + IntInf.fromInt start and size = IntInf.fromInt size and first = IntInf.fromInt entry
                 in
                   require (symbolOf name = (at + first, size - first), "the symbol " ^ name ^ " is not at its code");
                   require (namedIn (byName, name ^ ".entry") = (if entry = 0 then NONE else SOME (at, first)),
                            "the symbol " ^ name ^ ".entry is not of what comes before its code")
                 end) functions

      (* .debug_info has each function where its symbol is, or a debugger
         takes them for two of one name and stops at both, which the lines
         about them decide *)
      val () = tool ("info", [valOf (dwarfTool ()), "--debug-info", exe])
      val told =
        let
          fun quoted l = case String.fields (fn c => c = #"\"") l of _ :: name :: _ => name | _ => ""
          fun one (l, (name, from, found)) =
            if String.isSubstring "DW_AT_name" l then (quoted l, from, found)
            else if String.isSubstring "DW_AT_low_pc" l then (name, hexAt (after "(" l), found)
            else if String.isSubstring "DW_AT_high_pc" l then (name, from, (name, (from, hexAt (after "(" l) - from)) :: found)
            else (name, from, found)
        in Vector.fromList (sortBy (fn ((a, _), (b, _)) => a < b) (#3 (List.foldl one ("", 0, []) (lines (read (dir ^ "/info.out")))))) end
      val () = List.app (fn (id, name, _, _) =>
                           let val name = symbolName (id, name)
                           in require (namedIn (told, name) = SOME (symbolOf name), ".debug_info has " ^ name ^ " where its symbol is not") end) functions
      val starts = Vector.fromList (List.map (fn (id, _, size, start) => (id, (start, size))) functions)
      fun addressOf (id, offset) = case floorOf (starts, id, op <) of
                                     SOME (_, (start, _)) => base + IntInf.fromInt (start + offset) | NONE => base
      val stop = List.foldl (fn ((_, _, size, start), m) => IntInf.max (m, base + IntInf.fromInt (start + size))) base functions

      (* the tables of lines: one reading by two tools, of places of the
         bytecode, but the few whose bytecode was folded away and those
         that functions begin at (below) *)
      val () = tool ("dwarf", [valOf (dwarfTool ()), "--debug-line", exe])
      val () = tool ("readelf", ["readelf", "--debug-dump=decodedline", exe])
      fun ours rows = List.filter (fn (a, _) => a >= base andalso a < stop) rows
      val rows = ours (dwarfRows (read (dir ^ "/dwarf.out")))
      val () = require (not (null rows), "no line of the program's in .debug_line")
      val () = require (List.map (fn (a, (_, l, _)) => (a, l)) rows = ours (decodedRows (read (dir ^ "/readelf.out"))),
                        "readelf and llvm-dwarfdump read different lines")
      fun placeOf (file, line, col) = String.concatWith ":" [file, line, col]
      val byAddress = Vector.fromList rows
      fun placeAt address = case floorOf (byAddress, address, IntInf.<) of SOME (_, p as (_, l, _)) => if l = "0" then NONE else SOME p | NONE => NONE
      (* where a function begins its row says so, but where it has no line *)
      val begins = Vector.fromList (List.mapPartial (fn l => if String.isPrefix "0x" l andalso String.isSubstring " prologue_end" l then SOME (hexAt l, ()) else NONE)
                                                    (lines (read (dir ^ "/dwarf.out"))))
      val () = List.app (fn (id, name, _, _) =>
                           let val at = addressOf (id, entryOf id)
                           in require (not (isSome (placeAt at)) orelse floorOf (begins, at, IntInf.<) = SOME (at, ()),
                                       "no row of a line table says that " ^ symbolName (id, name) ^ " begins there") end) functions
      (* and it begins where it is declared: on a line with its name, or at
         the fn of a function given one. Of the others, `=` is a datatype's
         equality, which a pass makes and no line declares, and fn may be a
         closure that a pass makes of a function with a name. F.con and
         F.decon, which make and take apart a value of a datatype that the
         parameter of the functor F leaves open, begin where F does. *)
      val sources : (string * string vector) list ref = ref []
      fun textAt (file, line, col) =
        let
          val ls = case List.find (fn (f, _) => f = file) (!sources) of
                     SOME (_, ls) => ls
                   | NONE => let val ls = Vector.fromList (String.fields (fn c => c = #"\n") (read file)) in sources := (file, ls) :: !sources; ls end
          val l = Vector.sub (ls, numberAt line - 1)
        in (l, String.extract (l, numberAt col - 1, NONE)) end
      val () = List.app (fn (id, name, _, _) =>
                 let val names = case List.rev (String.tokens (fn c => c = #"." orelse Char.isSpace c) name) of
                                     last :: owner :: _ => if last = "con" orelse last = "decon" then [last, owner] else [last]
                                   | [last] => [last]
                                   | [] => ["?"]
                 in
                   case placeAt (addressOf (id, entryOf id)) of
                     NONE => ()
                   | SOME p =>
                       if name = "=" orelse name = "fn" orelse String.isPrefix "<" name then ()
                       else
                         let val (l, at) = textAt p
                         in require (List.exists (fn n => String.isSubstring n l) names orelse String.isPrefix "fn" at,
                                     symbolName (id, name) ^ " begins at " ^ placeOf p ^ ", which does not declare it") end
                 end) functions
      val begun = List.mapPartial (fn (id, _, _, _) => Option.map placeOf (placeAt (addressOf (id, entryOf id)))) functions
      val known = Vector.fromList (List.map (fn p => (p, ())) (sort (collapse (Vector.foldr (fn ((_, p), ps) => p :: ps) begun places))))
      fun isKnown p = case floorOf (known, p, op <) of SOME (q, ()) => p = q | NONE => false
      val foreign = List.filter (fn (_, p as (_, l, _)) => l <> "0" andalso not (isKnown (placeOf p))) rows
      val () = require (100 * List.length foreign <= List.length rows,
                        Int.toString (List.length foreign) ^ " of " ^ Int.toString (List.length rows) ^ " lines are none of the bytecode's: "
                        ^ (case foreign of (_, p) :: _ => placeOf p | [] => ""))

      (* each landing, which a frame waits at, has the place its trace names,
         the instruction's before its pc; code of no position has none. The
         landing of an entry, which code made for fibers has where it asks
         for room, is of the place where the function begins, as the entry
         is, and its trace names the first instruction, as the bytecode's
         does. *)
      fun entered (id, p, want) =
        Option.map placeOf (placeAt (addressOf (id, entryOf id))) = SOME (placeOf p) andalso
        (case floorOf (firsts, id, op <) of SOME (k, first) => k = id andalso first = want | NONE => false)
      val () = List.app (fn (id, offset, pc) =>
                 case (placeAt (addressOf (id, offset)), floorOf (places, pc - 1, op <)) of
                   (SOME p, SOME (_, want)) =>
                     require (placeOf p = want orelse entered (id, p, want),
                              "function " ^ Int.toString id ^ " +" ^ Int.toString offset ^ " (pc " ^ Int.toString pc
                              ^ ") is of " ^ placeOf p ^ ", the bytecode's of " ^ want)
                 | (SOME p, NONE) => raise Check ("a landing of " ^ placeOf p ^ " where the bytecode has no line")
                 | (NONE, _) => ()) landings

      (* addr2line names the function and the line of the place in each
         function that every call passes, where its first line begins, and
         of each landing, and what comes before that place *)
      val asked = List.map (fn (id, _, _, _) => (id, entryOf id)) functions @ List.map (fn (id, offset, _) => (id, offset)) landings
                  @ List.mapPartial (fn (id, _, _, _) => if entryOf id = 0 then NONE else SOME (id, 0)) functions
      val () = write (dir ^ "/addresses", String.concat (List.map (fn a => "0x" ^ IntInf.fmt StringCvt.HEX (addressOf a) ^ "\n") asked))
      val () = require (execute (fn e => e) dir "addr2line" [binutils ^ "addr2line", "-f", "-e", exe] (dir ^ "/addresses") = 0, "addr2line failed")
      fun pairs (a :: b :: rest) = (a, b) :: pairs rest | pairs _ = []
      val answers = pairs (lines (read (dir ^ "/addr2line.out")))
      val names = Vector.fromList (List.map (fn (id, name, _, _) => (id, symbolName (id, name))) functions)
      val () = require (List.length answers = List.length asked, "addr2line returned the wrong number of locations")
      val () = ListPair.app (fn ((id, offset), (name, location)) =>
                 let
                   val location = Substring.string (#1 (Substring.position " (discriminator" (Substring.full location)))
                   val want = (case floorOf (names, id, op <) of SOME (_, n) => n | NONE => "?") ^ (if offset < entryOf id then ".entry" else "")
                 in
                   require (name = want, "addr2line names " ^ name ^ " where " ^ want ^ " is");
                   case placeAt (addressOf (id, offset)) of
                     SOME (file, line, _) =>
                       require (location = file ^ ":" ^ line orelse location = root ^ "/" ^ file ^ ":" ^ line,
                                "addr2line: expected " ^ file ^ ":" ^ line ^ ", got " ^ location)
                   | NONE => ()
                 end) (asked, answers)

      (* the DWARF is sound, and .eh_frame and .debug_frame have the frame of
         every function, whole: an entry of the place every call passes,
         where .debug_info has it begin, to its end, and one of what comes
         before *)
      val () = tool ("verify", [valOf (dwarfTool ()), "--verify", exe])
      val () = require (String.isSubstring "No errors." (read (dir ^ "/verify.out")) andalso read (dir ^ "/verify.err") = "",
                        "llvm-dwarfdump --verify: " ^ firstNonEmpty (dir ^ "/verify.err"))
      fun covered (section, option) =
        let
          val () = tool ("frames" ^ option, [valOf (dwarfTool ()), option, exe])
          val ranges = Vector.fromList (sortBy (fn ((a, _), (b, _)) => IntInf.< (a, b)) (List.mapPartial (fn l =>
            if String.isSubstring " FDE cie=" l then
              let val r = after "pc=" l in SOME (hexAt r, hexAt (after "..." r)) end
            else NONE) (lines (read (dir ^ "/frames" ^ option ^ ".out")))))
          fun reaches (at, stop) = case floorOf (ranges, at, IntInf.<) of SOME (_, b) => b >= stop | NONE => false
        in
          List.app (fn (id, name, size, _) =>
                      let val from = addressOf (id, entryOf id)
                      in require (reaches (from, addressOf (id, size)) andalso reaches (addressOf (id, 0), from),
                                  section ^ " has no entry of function " ^ Int.toString id ^ " (" ^ name ^ ")") end) functions
        end
    in covered (".eh_frame", "--eh-frame"); covered (".debug_frame", "--debug-frame") end

  (* ---- whole backtraces ---- *)
  (* A program whose frames, where it prints its first number, are of every
     kind: leaf's, in say, which is inlined in it; leaf's again, that called
     itself; middle's; that of a fn, which each calls through a closure; and
     the top level's. Its lines are named below. *)
  val framesProgram =
    ["(* made by NativeChecks (tests/runner/nativechecks.sml) *)",
     "fun say n = (print (Int.toString n); print \"\\n\")",   (* (the first no tail call, which leaves no frame of say's) *)
     "fun leaf (0, x) = (say x; x)",
     "  | leaf (n, x) = leaf (n - 1, x + n) + 1",
     "fun middle (0, x) = leaf (1, x)",
     "  | middle (n, x) = middle (n - 1, x) * 2",
     "fun each ([], _) = 0",
     "  | each (f :: fs, x) = f x + each (fs, x)",
     "val () = say (each ([fn x => middle (1, x) + 1,",
     "                     fn x => leaf (0, x)], 7))"]
  (* The frames that a debugger's backtrace shows, from the innermost: a
     function by its name without its index, with the file and line where it
     has them. gdb: "#1  0x... in leaf#3 () at a/frames.sml:4", where the
     address is left out at a line's beginning; lldb: "frame #1: 0x...
     frames`leaf#3 at frames.sml:4:20", or "... frames`main + 332". *)
  fun framesOf (debugger, text) =
    let
      fun upTo marker s = Substring.string (#1 (Substring.position marker (Substring.full s)))
      fun has marker s = String.isSubstring marker s
      fun plain name = case String.fields (fn c => c = #"#") name of
                         [n, index] => if CharVector.all Char.isDigit index then n else name
                       | _ => name
      (* the file without its directory, and the line without lldb's column *)
      fun place s = case String.fields (fn c => c = #":") (OS.Path.file s) of file :: line :: _ => " " ^ file ^ ":" ^ line | _ => " " ^ s
      fun frame l =
        if debugger = "lldb" then
          let val rest = after "`" l
          in plain (upTo " + " (upTo " at " rest)) ^ (if has " at " rest then place (after " at " rest) else "") end
        else
          let val rest = trim (Substring.string (#2 (Substring.splitl (not o Char.isSpace) (Substring.full l))))
              val rest = if String.isPrefix "0x" rest then after " in " rest else rest
          in plain (upTo " (" rest) ^ (if has ") at " rest then place (after ") at " rest) else "") end
    in
      List.map frame (List.filter (fn l => if debugger = "lldb" then has "frame #" l andalso has "`" l else String.isPrefix "#" l) (lines text))
    end
  val framesThere =
    ["leaf frames.sml:2", "leaf frames.sml:4", "middle frames.sml:6", "fn frames.sml:9", "each frames.sml:8", "<toplevel> frames.sml:10",
     "rune_native_entered"]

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
                                            "-ex", "bt", "-ex", "delete", "-ex", "break p_file_write", "-ex", "continue", "-ex", "bt", exe] = 0, "gdb failed")
          (* a breakpoint on a function's name, one place, and on its first line, reached by a call from native code *)
          fun named (exe, name) =
            let val () = require (call dir "nm" ["nm", exe] = 0, "nm failed")
            in case List.find (fn s => String.isPrefix (name ^ "#") s andalso not (String.isSuffix ".entry" s))
                              (List.map (List.last o String.tokens Char.isSpace) (lines (read (dir ^ "/nm.out")))) of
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
          val () = inOrder (out, ["Breakpoint 2", "#0", "p_file_write ", "#1", "/pervasive.sml:", "#2", "in <toplevel>#0 () at examples/nqueens.sml:19", "in jit_run ", "in main "],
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
                                             "-o", "breakpoint set -n p_file_write", "-o", "continue", "-o", "bt", exe] = 0, "lldb failed")
          val out = read (dir ^ "/lldb.out")
        in
          inOrder (out, ["stop reason = breakpoint 1", "(lldb) bt", "frame #0", "`go#", " at nqueens.sml:5", "`jit_run", "`vm_loop", "`main"], "where SML code stops");
          inOrder (out, ["stop reason = breakpoint 2", "(lldb) bt", "frame #0", "`p_file_write", "frame #1", " at pervasive.sml:", "frame #2", "`<toplevel>#0 at nqueens.sml:19", "`jit_run", "`main"],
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
  (* What a debugger shows of that program where the first number is printed,
     at the line that prints it and in the C that does: every SML frame by
     name and line, then C's to main -- where every function is native, where
     middle is not and the interpreter runs it, and where middle is tier 2's
     code, whose frame has no name but the region's; and where it puts a
     breakpoint on each function's name.

     AArch64's program is run by qemu, which the debugger talks to:
     gdb-multiarch, or lldb, which does not get from qemu what it would need at
     the line (docs/native.md) and is asked in C alone. *)
  fun exeBacktraces (machine, debugger) () =
    let
      val dir = directory ("exe-backtraces-" ^ (case machine of Here => "" | AArch64 => "aarch64-") ^ debugger)
      val () = write (dir ^ "/frames.sml", String.concatWith "\n" framesProgram ^ "\n")
      val (native, binutils) = case machine of Here => ("--native", "") | AArch64 => ("--native=aarch64-linux", "aarch64-linux-gnu-")
      fun make (envf, exe) = require (execute envf dir "compile" ["bin/rune", native, dir ^ "/frames.sml", "-o", dir ^ "/" ^ exe] "" = 0,
                                      "cannot compile the program of the frames: " ^ firstNonEmpty (dir ^ "/compile.err"))
      val () = make (fn e => e, "frames")
      val () = require (call dir "nm" [binutils ^ "nm", dir ^ "/frames"] = 0, "nm failed")
      val middle = case List.find (String.isSubstring " middle#") (lines (read (dir ^ "/nm.out"))) of
                     SOME l => numberAt (after "middle#" l)
                   | NONE => raise Check "no function middle"
      val path = case tool debugger of SOME path => path | NONE => raise Check (debugger ^ " is unavailable")
      val lldb = debugger = "lldb"
      (* a function's name is one place, where its body begins, of its own first line *)
      val names = List.filter (fn name => case String.fields (fn c => c = #"#") name of
                                            [_, index] => CharVector.all Char.isDigit index
                                          | _ => false)
                              (List.map (fn l => List.last ("" :: String.tokens Char.isSpace l)) (lines (read (dir ^ "/nm.out"))))
      val () = require (call dir "places" ([path] @ (if lldb then ["-b"] else ["-nx", "-batch"])
                                           @ List.concat (List.map (fn name => if lldb then ["-o", "breakpoint set -n '" ^ name ^ "'"]
                                                                               else ["-ex", "break '" ^ name ^ "'"]) names)
                                           @ [dir ^ "/frames"]) = 0, debugger ^ " failed on the names")
      val answers = List.filter (String.isPrefix "Breakpoint ") (lines (read (dir ^ "/places.out")))
      val () = require (List.length answers = List.length names andalso List.length names >= 6,
                        debugger ^ " finds " ^ Int.toString (List.length answers) ^ " of " ^ Int.toString (List.length names) ^ " functions")
      val () = ListPair.app (fn (name, l) => require (not (String.isSubstring " locations" l), debugger ^ " has two places of " ^ name ^ ": " ^ l))
                            (names, answers)
      fun begins line l = if lldb then String.isSubstring (" at frames.sml:" ^ Int.toString line ^ ":") l andalso not (String.isSubstring " + " l)
                          else String.isSuffix ("/frames.sml, line " ^ Int.toString line ^ ".") l
      val () = List.app (fn line => require (List.exists (begins line) answers, debugger ^ " has no function begin at line " ^ Int.toString line))
                        [3, 5, 7, 9, 10]
      val () = make (setEnv ("RUNE_NATIVE_ONLY", "~" ^ Int.toString middle), "mixed")
      val atLine = not (lldb andalso machine = AArch64)
      val marker = if lldb then "(lldb) bt" else "a backtrace"
      val backtrace = if lldb then ["bt"] else ["echo a backtrace\\n", "bt"]
      (* the socket qemu waits at, of a short name, as a socket's must be *)
      val socket = "/tmp/rune-frames-" ^ Int.toString (SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())))
      val root' = env ("A64ROOT", "/usr/aarch64-linux-gnu")
      val start =
        case (machine, lldb) of
          (Here, _) => ["run"]
        | (AArch64, true) => ["process connect --plugin gdb-remote unix-connect://" ^ socket, "continue"]
        | (AArch64, false) => ["set sysroot " ^ root', "target remote " ^ socket, "continue"]
      val (line, function, clear) =
        if lldb then ("breakpoint set -f frames.sml -l 2", "breakpoint set -n p_file_write", "breakpoint delete 1")
        else ("break frames.sml:2", "break p_file_write", "delete")
      val steps =
        List.take (start, List.length start - 1)
        @ (if atLine then [line, List.last start] @ backtrace @ [clear, function, "continue"] else [function, List.last start])
        @ backtrace
      (* what the debugger says of an executable, asked so *)
      fun session (name, exe, options, steps) =
        let
          val debug = [path] @ (if lldb then ["-b"] else ["-nx", "-batch"]) @ List.concat (List.map (fn s => [if lldb then "-o" else "-ex", s]) steps)
                      @ [dir ^ "/" ^ exe]
          val command =
            case machine of
              Here => debug
            | AArch64 =>
                ["sh", "-c",
                 "rm -f \"$1\"; qemu-aarch64 -L \"$2\" -g \"$1\" \"$3\" > \"$3.qemu\" 2>&1 & q=$!; socket=$1; "
                 ^ "for i in 1 2 3 4 5 6 7 8 9 10; do [ -S \"$1\" ] || sleep 1; done; shift 3; \"$@\"; s=$?; "
                 ^ "kill $q 2> /dev/null; rm -f \"$socket\"; exit $s",
                 "frames", socket, root', dir ^ "/" ^ exe] @ debug
          val () = require (execute (setEnv ("RUNEVM_OPTIONS", options)) dir name command "" = 0, debugger ^ " failed")
        in read (dir ^ "/" ^ name ^ ".out") end
      fun shown (exe, options) =
        let
          fun parts text = case Substring.position marker text of
                             (said, rest) => Substring.string said :: (if Substring.isEmpty rest then [] else parts (Substring.triml (size marker) rest))
          val said = session (exe ^ (if options = "" then "" else "-jit"), exe, options, steps)
        in List.map (fn part => framesOf (debugger, part)) (tl (parts (Substring.full said))) end
      fun holds (exe, options, middle, how) =
        let
          val sml = List.map (fn f => if String.isPrefix "middle " f then getOpt (middle, f) else f) framesThere
          fun one (frames, (wanted, place)) =
            let
              val n = Int.min (List.length wanted, List.length frames)
              (* (print's own frame, at whatever line of the library) *)
              fun there f = if String.isPrefix "fn pervasive.sml:" f then "fn pervasive.sml" else f
              val (got, rest) = (List.map there (List.take (frames, n)), List.drop (frames, n))
              fun list fs = String.concatWith ", " fs
            in
              require (got = wanted, debugger ^ " shows " ^ list got ^ " " ^ place ^ " " ^ how ^ ", not " ^ list wanted);
              require (List.exists (fn f => f = "jit_run") rest andalso List.exists (fn f => f = "main") rest,
                       debugger ^ " shows no jit_run and main " ^ place ^ " " ^ how ^ ", but " ^ list rest)
            end
          val wanted = (if atLine then [(sml, "at a line")] else []) @ [("p_file_write" :: "fn pervasive.sml" :: sml, "in C")]
          val got = shown (exe, options)
        in
          require (List.length got = List.length wanted, debugger ^ " stopped another number of times " ^ how);
          ListPair.app one (got, wanted)
        end
      (* gdb on AArch64: at the first instruction of the text, before which
         no code of SML's is, whose bytes the walk may read; and the
         registers v8 to v15 of the C that entered the code, which the code
         has for its own: they are given values there and others here. Both
         halves of each are set, the first again, since qemu's stub takes the
         one for the other, and gdb writes none that it has already. *)
      fun entered () =
        let
          fun each f = List.tabulate (8, fn k => f (Int.toString (8 + k)))
          fun set value = List.concat (each (fn k => List.map (fn half => "set $v" ^ k ^ ".d.f[" ^ half ^ "] = " ^ value k) ["0", "1", "0"]))
          val said =
            session ("entered", "frames", "",
                     List.take (start, List.length start - 1) @ ["break jit_run", "continue"] @ set (fn k => k ^ ".5")
                     @ ["delete", "break *'<toplevel>#0.entry'", "continue", "bt"] @ set (fn _ => "1000")
                     @ ["frame function jit_run"] @ each (fn k => "printf \"kept %g\\n\", $d" ^ k ^ ".f"))
          val frames = framesOf (debugger, said)
          val kept = List.filter (String.isPrefix "kept ") (lines said)
        in
          require (List.take (frames, Int.min (3, List.length frames)) = ["<toplevel>#0.entry", "rune_native_entered", "jit_run"],
                   debugger ^ " shows " ^ String.concatWith ", " frames ^ " at the first instruction");
          require (kept = each (fn k => "kept " ^ k ^ ".5"), debugger ^ " has of v8 to v15 of the C below: " ^ String.concatWith ", " kept)
        end
    in
      holds ("frames", "", NONE, "where every function is native");
      holds ("mixed", "", NONE, "where one is interpreted");
      holds ("mixed", "--jit=all --jit-tier=2", SOME "rune_jit", "where one is the JIT's");
      if machine = AArch64 andalso not lldb then entered () else ()
    end

  (* The names of the instructions of the functions of a name in an
     executable, the functions being those of its dump (the compiler may
     make two of one: the function and what calls it with its arguments
     apart). *)
  (* each with its operands *)
  fun instructionsOf (tool, dir, binutils, exe, functions) name =
    let
      fun one (id, _, _, _) =
        (tool (name, [binutils ^ "objdump", "--disassemble=" ^ name ^ "#" ^ Int.toString id, "--no-show-raw-insn", exe]);
         List.mapPartial (fn l => case String.tokens Char.isSpace l of
                                    at :: oper :: operands => if String.isSuffix ":" at then SOME (oper, String.concat operands) else NONE | _ => NONE)
                         (lines (read (dir ^ "/" ^ name ^ ".out"))))
      val code = List.concat (List.map one (List.filter (fn (_, n, _, _) => n = name) functions))
    in require (List.length code > 20, "objdump shows no code of " ^ name); code end
  fun instructions from name = List.map #1 (instructionsOf from name)

  (* ---- switches of ten thousand cases ---- *)
  (* The program: a datatype of 10,000 constructors, and functions of them
     and of ints, by a case for each but one in seven, or in eleven. What
     each gives is worked out again of its argument, and the functions and
     the first argument it is not right for printed. A loop over them all
     follows, for the run with the heap checked. Beside them a function of
     200 constructors of 1,000, five apart (sparse), the match of
     tests/perf/dispatch_sparse.sml, and one of the fewest cases that go
     through a table (least). *)
  val cases = 10000
  val leastTable = 5   (* tableMin of lib/native/backend/select.sml *)
  fun caseValue k = (k * 7919) mod 10007
  fun number k = if k < 0 then "~" ^ Int.toString (~ k) else Int.toString k
  fun switchesProgram () =
    let
      fun separated (sep, f, ks) = String.concatWith sep (List.mapPartial f ks)
      val all = List.tabulate (cases, fn k => k)
      fun broken xs = let fun go ([], _) = [] | go (x :: r, k) = x :: (if k = 11 then "\n" :: go (r, 0) else go (r, k + 1)) in String.concat (go (xs, 0)) end
      val half = cases div 2
    in
      String.concat
        ["(* made by NativeChecks (tests/runner/nativechecks.sml) *)\n",
         "datatype t = C0", broken (List.map (fn k => " | C" ^ Int.toString k) (tl all)), "\n",
         "fun tag x = case x of C1 => ", number (caseValue 1),
         broken (List.mapPartial (fn k => if k = 1 orelse k mod 7 = 3 then NONE else SOME (" | C" ^ Int.toString k ^ " => " ^ number (caseValue k))) all),
         " | _ => ~1\n",
         "fun int x = case x of 0 => ", number (caseValue half),
         broken (List.mapPartial (fn k => if k = half orelse k mod 11 = 5 then NONE else SOME (" | " ^ number (k - half) ^ " => " ^ number (caseValue k))) all),
         " | _ => ~1\n",
         "datatype s = S0", broken (List.tabulate (999, fn k => " | S" ^ Int.toString (k + 1))), "\n",
         "fun sparse x = case x of ",
         broken (List.tabulate (200, fn k => (if k = 0 then "S" else " | S") ^ Int.toString (5 * k) ^ " => " ^ number (caseValue (5 * k)))),
         " | _ => ~1\n",
         "datatype few = ", String.concatWith " | " (List.tabulate (leastTable + 2, fn k => "D" ^ Int.toString k)), "\n",
         "fun least x = case x of ",
         String.concatWith " | " (List.tabulate (leastTable, fn k => "D" ^ Int.toString k ^ " => " ^ number (caseValue k))), " | _ => ~1\n",
         "val ts = Vector.fromList [C0", broken (List.map (fn k => ", C" ^ Int.toString k) (tl all)), "]\n",
         "fun value k = (k * 7919) mod 10007\n",
         "fun right (what, f, n) =\n",
         "  let fun go k = if k = n then print (what ^ \": right\\n\") else if f k then go (k + 1) else print (what ^ \": wrong of \" ^ Int.toString k ^ \"\\n\")\n",
         "  in go 0 end\n",
         "val n = ", Int.toString cases, "\n",
         "val () = right (\"constructors\", fn k => tag (Vector.sub (ts, k)) = (if k mod 7 = 3 then ~1 else value k), n)\n",
         "val ss = Vector.fromList [S0", broken (List.tabulate (999, fn k => ", S" ^ Int.toString (k + 1))), "]\n",
         "val () = right (\"sparse\", fn k => sparse (Vector.sub (ss, k)) = (if k mod 5 = 0 then value k else ~1), 1000)\n",
         "val ds = Vector.fromList [", String.concatWith ", " (List.tabulate (leastTable + 2, fn k => "D" ^ Int.toString k)), "]\n",
         "val () = right (\"least\", fn k => least (Vector.sub (ds, k)) = (if k < ", Int.toString leastTable, " then value k else ~1), Vector.length ds)\n",
         "val () = right (\"ints\", fn k => int (k - n div 2) = (if k mod 11 = 5 then ~1 else value k), n)\n",
         "val () = right (\"ints below\", fn k => int (~ (n div 2) - 1 - k) = ~1, n)\n",
         "val () = right (\"ints above\", fn k => int (n - n div 2 + k) = ~1, n)\n",
         "fun run (k, l, s) = if k = 50000 then s else let val l' = tag (Vector.sub (ts, k * 31 mod n)) :: int (k * 17 mod n - n div 2)\n",
         "    :: sparse (Vector.sub (ss, k * 13 mod 1000)) :: least (Vector.sub (ds, k mod Vector.length ds)) :: l\n",
         "  in run (k + 1, if k mod 100 = 0 then [] else l', if k mod 100 = 0 then (List.foldl op+ s l') mod 1000003 else s) end\n",
         "val () = print (Int.toString (run (0, [], 0)) ^ \"\\n\")\n"]
    end
  (* It prints that they are right, natively as on the VM, and with the heap
     checked at every collection; and its tables are data to who reads the
     executable: a symbol of data of the size the dump says after the code
     of each function that has some, and on AArch64 the names by which its
     ABI tells the code after them from data. sparse and least have tables,
     and no comparisons but the few that every function may have. *)
  fun switches machine () =
    let
      val dir = directory (case machine of Here => "switches" | AArch64 => "switches-aarch64")
      val native = case machine of Here => "--native" | AArch64 => "--native=aarch64-linux"
      val by = case machine of Here => [] | AArch64 => ["qemu-aarch64", "-L", env ("A64ROOT", "/usr/aarch64-linux-gnu")]
      val src = dir ^ "/switches.sml" and exe = dir ^ "/program"
      val () = write (src, switchesProgram ())
      fun tool (name, command) = require (call dir name command = 0, name ^ " failed: " ^ firstNonEmpty (dir ^ "/" ^ name ^ ".err"))
      val () = tool ("native", ["bin/rune", native, "--dump-after=native", src, "-o", exe])
      val () = tool ("bytecode", ["bin/rune", src, "-o", dir ^ "/program.rbc"])
      val () = tool ("vm", ["bin/runevm", dir ^ "/program.rbc"])
      val () = require (List.take (lines (read (dir ^ "/vm.out")), 6)
                        = ["constructors: right", "sparse: right", "least: right", "ints: right", "ints below: right", "ints above: right"],
                        "the VM prints " ^ firstNonEmpty (dir ^ "/vm.out"))
      fun ran (name, options) =
        (require (execute (setEnv ("RUNEVM_OPTIONS", options)) dir name (by @ [exe]) "" = 0, name ^ " failed: " ^ firstNonEmpty (dir ^ "/" ^ name ^ ".err"));
         sameFiles (name ^ " prints differently", dir ^ "/vm.out", dir ^ "/" ^ name ^ ".out"))
      val () = ran ("run", "")
      val () = ran ("checked", "--gc-verify --heap-size 1048576 --nursery 65536")
      val dump = lines (read (dir ^ "/native.out"))
      val tables = List.mapPartial (fn l => if String.isPrefix "function " l andalso String.isSubstring " of tables" l
                                            then SOME (numberAt (after "function " l), numberAt (after " bytes at " l), numberAt (after "): " l),
                                                       numberAt (after ", " (after " bytes at " l)))
                                            else NONE) dump
      val () = require (List.length (List.filter (fn (_, _, _, n) => n > 4 * (cases - cases div 5)) tables) >= 2, "no two functions of large tables in the dump")
      (* a function by a table of so many entries, and by no comparisons beside *)
      val (functions, _) = nativeDump (read (dir ^ "/native.out"))
      fun byTable (name, entries) =
        let
          val ids = List.mapPartial (fn (id, n, _, _) => if n = name then SOME id else NONE) functions
          val size = List.foldl (fn ((id, _, _, n), s) => if List.exists (fn k => k = id) ids then s + n else s) 0 tables
          val compares = List.filter (fn oper => String.isPrefix "cmp" oper orelse oper = "cmn")
                                     (instructions (tool, dir, case machine of Here => "" | AArch64 => "aarch64-linux-gnu-", exe, functions) name)
        in
          (* (with the bytes before it that place it at a multiple of 4) *)
          require (size div 4 = entries, name ^ " has " ^ Int.toString size ^ " bytes of tables, not " ^ Int.toString (4 * entries));
          require (List.length compares <= 8, Int.toString (List.length compares) ^ " comparisons in the code of " ^ name)
        end
      val () = byTable ("sparse", 996)
      val () = byTable ("least", leastTable)
      val () = tool ("symbols", ["readelf", "--symbols", "--wide", exe])
      (* a symbol's place, size, type and name *)
      val symbols = List.mapPartial (fn l => case String.tokens Char.isSpace l of
                                               _ :: at :: size :: what :: _ :: _ :: _ :: name :: _ => SOME (at, size, what, name) | _ => NONE)
                                    (lines (read (dir ^ "/symbols.out")))
      (* (a size of six digits or more in hexadecimal) *)
      fun sizeOf s = if String.isPrefix "0x" s then IntInf.toInt (hexAt s) else numberAt s
      fun symbolOf what suffix = List.find (fn (_, _, w, n) => w = what andalso String.isSuffix suffix n) symbols
    in
      List.app (fn (id, _, codeSize, n) =>
        case (symbolOf "FUNC" ("#" ^ Int.toString id), symbolOf "OBJECT" ("#" ^ Int.toString id ^ ".tables")) of
          (SOME (at, size, _, _), SOME (at', size', _, _)) =>
            (require (sizeOf size + (case symbolOf "FUNC" ("#" ^ Int.toString id ^ ".entry") of SOME (_, size, _, _) => sizeOf size | NONE => 0) = codeSize
                      andalso sizeOf size' = n andalso hexAt at' = hexAt at + IntInf.fromInt (sizeOf size),
                      "the symbols of function " ^ Int.toString id ^ " are not of its code and its tables");
             if machine = Here then ()
             else require (List.exists (fn (a, _, _, name) => name = "$d" andalso hexAt a = hexAt at') symbols,
                           "no $d where the tables of function " ^ Int.toString id ^ " begin"))
        | _ => raise Check ("function " ^ Int.toString id ^ " has no symbol, or its tables have none")) tables
    end

  (* ---- the stack's room for a call's arguments ---- *)
  (* A function of 1,500 arguments, called at 1,000 depths of the stack from
     one of a small frame. Mid's text, since no front end makes a call of so
     many: the arguments are written above the caller's frame before the
     callee asks for its own, so that they are room that the caller asks
     for (NativeEmit.emitFunc), at whatever depth the stack ends. *)
  val roomArgs = 1500
  val roomDepth = 1000
  fun roomProgram () =
    let
      fun v k = "v" ^ Int.toString (100 + k)
      fun each f = String.concatWith " " (List.tabulate (roomArgs, f))
    in
      String.concat
        ["(* made by NativeChecks (tests/runner/nativechecks.sml) *)\n",
         "(funs\n  (fn g1 (", each (fn k => "(" ^ v k ^ " : int)"), ") : int \"many\"\n",
         "    (let (v1 : int) (prim int_mul ", v (roomArgs - 1), " 10 : (int * int) -> int)\n",
         "    (return (prim int_add ", v 0, " v1 : (int * int) -> int)))))\n",
         "(funs\n  (fn g2 ((v2 : int)) : int \"down\"\n",
         "    (let (v3 : bool) (prim int_gt v2 0 : (int * int) -> bool)\n",
         "    (if v3\n",
         "      (let (v4 : int) (app g1 ", each (fn k => if k mod 2 = 0 then "v2" else "3"), ")\n",
         "      (let (v5 : int) (prim int_sub v2 1 : (int * int) -> int)\n",
         "      (let (v6 : int) (app g2 v5)\n",
         "      (return (prim int_add v4 v6 : (int * int) -> int)))))\n",
         "      (return 0)))))\n",
         "(do ()\n  (let (v7 : int) (app g2 ", Int.toString roomDepth, ")\n",
         "  (let (v8 : string) (prim int_to_string v7 : int -> string)\n",
         "  (let (v9 : string) (prim string_concat v8 \"\\n\" : (string * string) -> string)\n",
         "  (return (prim print v9 : string -> unit))))))\n"]
    end
  (* It prints the sum of the depths and 30 of each, made for fibers, where
     the VM keeps less of the stack for a frame that does not ask, and not. *)
  fun room machine () =
    let
      val dir = directory (case machine of Here => "room" | AArch64 => "room-aarch64")
      val native = case machine of Here => "--native" | AArch64 => "--native=aarch64-linux"
      val by = case machine of Here => [] | AArch64 => ["qemu-aarch64", "-L", env ("A64ROOT", "/usr/aarch64-linux-gnu")]
      val src = dir ^ "/room.mid"
      val () = write (src, roomProgram ())
      val expected = Int.toString (roomDepth * (roomDepth + 1) div 2 + 30 * roomDepth) ^ "\n"
      fun one (name, envf) =
        let
          val exe = dir ^ "/" ^ name
          fun ok (step, command) =
            require (execute envf dir (name ^ "." ^ step) command "" = 0,
                     name ^ ": " ^ step ^ " failed: " ^ firstNonEmpty (dir ^ "/" ^ name ^ "." ^ step ^ ".err"))
        in
          ok ("compile", ["bin/rune", native, "-O0", "--read-mid", src, "-o", exe]);
          ok ("run", by @ [exe]);
          require (read (dir ^ "/" ^ name ^ ".run.out") = expected, name ^ " prints " ^ firstNonEmpty (dir ^ "/" ^ name ^ ".run.out"))
        end
    in
      one ("plain", fn e => e);
      one ("fibers", setEnv ("RUNE_NATIVE_FIBERS", "1"))
    end

  (* ---- frames of more slots than a sync's word has room for ---- *)
  (* Functions that keep so many values across a call of themselves: of
     4,092, whose frame ends just below the 4,096 that fit in the word with
     where the stack ends (NATIVE_MACHINE.sync), so that what a call into C
     keeps above it does not, and of 4,300, which is past it, and past the
     part of the stack that is kept clean (CLEAN_AHEAD, runtime/vm.h). Every
     hundredth value is in a list and in a real as well. The fifth frame
     collects and raises, the fourth handles that. *)
  val frameSizes = [4092, 4300]
  val frameDepths = [0, 100, 1000, 3000]
  fun framesProgram () =
    let
      val i = Int.toString
      fun upTo (n, step, f) = String.concat (List.tabulate ((n + step - 1) div step, fn k => f (k * step)))
      fun wide n =
        let
          val name = "wide" ^ i n and last = i ((n - 1) div 100 * 100) and final = "a" ^ i (n - 1)
          fun value k =
            if k = 0 then ""
            else "    val a" ^ i k ^ " = Word.andb (a" ^ i (k - 1) ^ " * 0w3 + 0w" ^ i k ^ ", 0wxFFFFF)"
                 ^ (if k mod 100 = 0 then " val l" ^ i k ^ " = [a" ^ i k ^ "] val r" ^ i k ^ " = real (Word.toInt a" ^ i k ^ ")" else "") ^ "\n"
          fun read k =
            if k >= n then ""
            else " + a" ^ i k ^ (if k > 0 andalso k mod 100 = 0 then " + hd l" ^ i k ^ " + Word.fromInt (round r" ^ i k ^ ")" else "")
        in
          String.concat
            ["fun ", name, " (n : int, a0 : word) : word =\n  let\n", upTo (n, 1, value),
             "    val s =\n      if n = 0 then (Runtime.collect (); raise Bottom ", final, ")\n",
             "      else if n = 1 then (", name, " (0, ", final, ") handle Bottom w => w + a1 + hd l", last, " + Word.fromInt (round r", last, "))\n",
             "      else ", name, " (n - 1, ", final, ")\n",
             upTo (n, 8, fn k => "    val s = Word.andb (s" ^ String.concat (List.tabulate (8, fn j => read (k + j))) ^ ", 0wxFFFFF)\n"),
             "  in s end\n"]
        end
    in
      String.concat
        (["(* made by NativeChecks (tests/runner/nativechecks.sml) *)\n", "exception Bottom of word\n"]
         @ List.map wide frameSizes
         @ ["fun on (d, f) : word = if d = 0 then f (valOf (Int.fromString \"4\"), 0w1) else 0w1 + on (d - 1, f)\n",
            "fun say f = print (Word.toString (List.foldl (fn (d, s) => s + on (d, f)) 0w0 [",
            String.concatWith ", " (List.map i frameDepths), "]) ^ \"\\n\")\n"]
         @ List.map (fn n => "val () = say wide" ^ i n ^ "\n") frameSizes)
    end
  (* what it prints of the function that keeps n values *)
  fun framesResult n =
    let
      fun low w = Word.andb (w, 0wxFFFFF)
      fun frame (d, a0) =
        let
          fun from (k, a) = if k = n then [] else let val a = low (a * 0w3 + Word.fromInt k) in a :: from (k + 1, a) end
          val a = Vector.fromList (a0 :: from (1, a0))
          val final = Vector.sub (a, n - 1)
          fun times k = if k > 0 andalso k mod 100 = 0 then 0w3 else 0w1
        in
          if d = 0 then final
          else
            let val s = frame (d - 1, final)
                val s = if d > 1 then s else s + Vector.sub (a, 1) + 0w2 * Vector.sub (a, (n - 1) div 100 * 100)
            in Vector.foldli (fn (k, x, s) => low (s + times k * x)) s a end
        end
      val one = frame (4, 0w1)
    in Word.toString (List.foldl (fn (d, s) => s + Word.fromInt d + one) 0w0 frameDepths) ^ "\n" end
  (* The heap is checked before each collection: a slot that the claim of
     the frame's room left as it was would show there. *)
  fun frames machine () =
    let
      val dir = directory (case machine of Here => "frames" | AArch64 => "frames-aarch64")
      val native = case machine of Here => "--native" | AArch64 => "--native=aarch64-linux"
      val by = case machine of Here => [] | AArch64 => ["qemu-aarch64", "-L", env ("A64ROOT", "/usr/aarch64-linux-gnu")]
      val src = dir ^ "/frames.sml" and exe = dir ^ "/frames"
      val () = write (src, framesProgram ())
      fun ok (step, envf, command) =
        require (execute envf dir step command "" = 0, step ^ " failed: " ^ firstNonEmpty (dir ^ "/" ^ step ^ ".err"))
    in
      ok ("compile", setEnv ("RUNE_NATIVE_STATS", "2"), ["bin/rune", native, src, "-o", exe]);
      case List.find (String.isPrefix "native: not ") (lines (read (dir ^ "/compile.err"))) of
        SOME l => require (false, "a function without native code: " ^ l)
      | NONE => ();
      ok ("run", setEnv ("RUNEVM_OPTIONS", "--gc-verify"), by @ [exe]);
      require (read (dir ^ "/run.out") = String.concat (List.map framesResult frameSizes),
               "prints " ^ String.concatWith ", " (lines (read (dir ^ "/run.out"))))
    end

  (* ---- a tag past 16 bits ---- *)
  (* A match of a constructor whose tag is past the 16 bits an object's
     header has for one is made native like any other, and tells it from an
     object and from the others. A datatype of two names stands for one of
     more than 65,536, for which Mid's lint would ask. *)
  fun farTag () =
    let
      val dir = directory "far-tag"
      val src = dir ^ "/far-tag.mid" and exe = dir ^ "/far-tag"
      val () =
        write (src, String.concatWith "\n"
          ["(* made by NativeChecks (tests/runner/nativechecks.sml) *)",
           "(datatype big () (0 \"A\" : int) (1 \"B\"))",
           "(funs",
           "  (fn g1 ((v1 : int)) : big",
           "    (case v1",
           "      (0 (let (v2 : big) (con 0 v1 : big) (return v2)))",
           "      (1 (return (con0 65536 : big)))",
           "      (else (return (con0 70000 : big))))))",
           "(funs",
           "  (fn g2 ((v3 : int)) : unit",
           "    (let (v4 : big) (app g1 v3)",
           "    (case v4",
           "      (65536 (return (prim print \"it\\n\" : string -> unit)))",
           "      (else (return (prim print \"another\\n\" : string -> unit)))))))",
           "(do ()",
           "  (let (v5 : unit) (app g2 0)",
           "  (let (v6 : unit) (app g2 1)",
           "  (return (app g2 2)))))", ""])
      fun ok (step, envf, command) =
        require (execute envf dir step command "" = 0, step ^ " failed: " ^ firstNonEmpty (dir ^ "/" ^ step ^ ".err"))
    in
      ok ("compile", setEnv ("RUNE_NATIVE_STATS", "1"), ["bin/rune", "--native", "-O0", "--lint=0", "--read-mid", src, "-o", exe]);
      require (List.exists (String.isPrefix "native: 3 of 3 functions, ") (lines (read (dir ^ "/compile.err"))),
               "not every function is native: " ^ firstNonEmpty (dir ^ "/compile.err"));
      ok ("run", fn e => e, [exe]);
      require (read (dir ^ "/run.out") = "another\nit\nanother\n", "it prints " ^ firstNonEmpty (dir ^ "/run.out"))
    end

  (* ---- what a datatype says at a test ---- *)
  (* Functions that match values of a datatype of objects alone (objects), of
     one constant beside two objects (both), and of six of each by turns
     (mixed), every constructor a case. *)
  fun constructorsProgram () =
    String.concat
      ["(* made by NativeChecks (tests/runner/nativechecks.sml) *)\n",
       "datatype three = A of int | B of int | C of int\n",
       "fun objects v = case v of A a => a | B a => a + 10 | C a => a + 20\n",
       "datatype some = D | E of int | F of int\n",
       "fun both v = case v of D => 0 | E a => a + 10 | F a => a + 20\n",
       "datatype twelve = ", String.concatWith " | " (List.tabulate (12, fn k => "G" ^ Int.toString k ^ (if k mod 2 = 0 then "" else " of int"))), "\n",
       "fun mixed v = case v of ",
       String.concatWith " | " (List.tabulate (12, fn k => "G" ^ Int.toString k ^ (if k mod 2 = 0 then " => " else " a => a + ") ^ Int.toString (10 * k))), "\n",
       (* (each beside another function, for it to be called) *)
       "fun show (fs, vs) = List.app (fn f => print (String.concatWith \" \" (List.map (Int.toString o f) vs) ^ \"\\n\")) fs\n",
       "val () = show ([objects, fn _ => 0], [A 1, B 1, C 1])\n",
       "val () = show ([both, fn _ => 0], [D, E 1, F 1])\n",
       "val () = show ([mixed, fn _ => 0], [", String.concatWith ", " (List.tabulate (12, fn k => "G" ^ Int.toString k ^ (if k mod 2 = 0 then "" else " 1"))), "])\n"]
  (* The same of datatypes declared elsewhere, in two files: the first
     declares two, and a functor whose body matches values of two that its
     parameter has (and names no constructor whose argument is of the
     parameter's own type, since it would call for how that is laid out);
     the second matches values of the first's, and applies the functor to
     structures that declare theirs in other orders. At -O0 a functor is a
     function, and its body one code for every structure it is applied to. *)
  val constructorsElsewhere =
    (String.concat
       ["(* made by NativeChecks (tests/runner/nativechecks.sml) *)\n",
        "structure Kinds =\nstruct\n  datatype three = A of int | B of int | C of int\n  datatype some = D | E of int | F of int\nend\n",
        "signature KINDS =\nsig\n  type t\n  datatype three = A of int | B of int | C of t\n  datatype some = D | E of int | F of t\n",
        "  val threes : three list\n  val somes : some list\nend\n",
        "functor Of (K : KINDS) =\nstruct\n",
        "  fun objects v = case v of K.A a => a | K.B a => a + 10 | _ => 20\n",
        "  fun both v = case v of K.D => 0 | K.E a => a + 10 | _ => 20\n",
        "  val given = List.map objects K.threes @ List.map both K.somes\nend\n"],
     String.concat
       ["(* made by NativeChecks (tests/runner/nativechecks.sml) *)\n",
        "structure P =\nstruct\n  type t = string\n  datatype three = C of t | A of int | B of int\n  datatype some = F of t | E of int | D\n",
        "  val threes = [A 1, B 1, C \"\"]\n  val somes = [D, E 1, F \"\"]\nend\n",
        "structure I =\nstruct\n  type t = int * int\n  datatype three = B of int | C of t | A of int\n  datatype some = E of int | D | F of t\n",
        "  val threes = [A 2, B 2, C (1, 2)]\n  val somes = [D, E 2, F (1, 2)]\nend\n",
        "structure OfP = Of (P)\nstructure OfI = Of (I)\n",
        "fun objects v = case v of Kinds.A a => a | Kinds.B a => a + 10 | Kinds.C a => a + 20\n",
        "fun both v = case v of Kinds.D => 0 | Kinds.E a => a + 10 | Kinds.F a => a + 20\n",
        "fun show ns = print (String.concatWith \" \" (List.map Int.toString ns) ^ \"\\n\")\n",
        "val () = show OfP.given\nval () = show OfI.given\n",
        "val () = show (List.map objects [Kinds.A 1, Kinds.B 1, Kinds.C 1] @ List.map both [Kinds.D, Kinds.E 1, Kinds.F 1])\n"])
  (* They give natively what their cases say; the code tests whether the
     value is an object once where its datatype has both kinds and not at all
     where it has objects alone, whether the datatype is declared there, in
     another file or by a functor's parameter; and mixed goes through a table
     for its constants and one for its objects, each of their least tag to
     their greatest. *)
  fun constructors machine () =
    let
      val dir = directory (case machine of Here => "constructors" | AArch64 => "constructors-aarch64")
      (* (of the lowest bit, which a pointer has not) *)
      val (native, by, binutils, isTest) =
        case machine of
          Here => ("--native", [], "", fn (oper, operands) => String.isPrefix "test" oper andalso String.isPrefix "$0x1," operands)
        | AArch64 => ("--native=aarch64-linux", ["qemu-aarch64", "-L", env ("A64ROOT", "/usr/aarch64-linux-gnu")], "aarch64-linux-gnu-",
                      fn (oper, operands) => (oper = "tbz" orelse oper = "tbnz") andalso String.isSubstring ",#0," operands
                                             orelse oper = "tst" andalso String.isSuffix ",#0x1" operands)
      val src = dir ^ "/constructors.sml" and exe = dir ^ "/program"
      val () = write (src, constructorsProgram ())
      fun tool (name, command) = require (call dir name command = 0, name ^ " failed: " ^ firstNonEmpty (dir ^ "/" ^ name ^ ".err"))
      val () = tool ("native", ["bin/rune", native, "--lint=2", "--dump-after=native", src, "-o", exe])
      val () = tool ("run", by @ [exe])
      fun printed vs = String.concatWith " " (List.map Int.toString vs) ^ "\n" ^ String.concatWith " " (List.map (fn _ => "0") vs) ^ "\n"
      val printed = printed [1, 11, 21] ^ printed [0, 11, 21] ^ printed (List.tabulate (12, fn k => 10 * k + k mod 2))
      val () = require (read (dir ^ "/run.out") = printed, "it prints " ^ firstNonEmpty (dir ^ "/run.out"))
      val dump = read (dir ^ "/native.out")
      val (functions, _) = nativeDump dump
      fun askedOf (exe, functions, how) (name, wanted) =
        let val n = List.length (List.filter isTest (instructionsOf (tool, dir, binutils, exe, functions) name))
        in require (n = wanted, Int.toString n ^ " tests for an object in the code of " ^ name ^ how ^ ", not " ^ Int.toString wanted) end
      val asked = askedOf (exe, functions, "")
      (* and of the two files, as a whole program and as one made of units *)
      val (first, second) = (dir ^ "/first.sml", dir ^ "/second.sml")
      val () = (write (first, #1 constructorsElsewhere); write (second, #2 constructorsElsewhere))
      fun elsewhere (way, flags) =
        let
          val exe = dir ^ "/" ^ way
          val () = tool (way ^ "-native", ["bin/rune", native, "-O0", "--lint=2"] @ flags @ ["--dump-after=native", first, second, "-o", exe])
          val () = tool (way ^ "-run", by @ [exe])
          val out = read (dir ^ "/" ^ way ^ "-run.out")
          val () = require (out = "1 11 20 0 11 20\n2 12 20 0 12 20\n1 11 21 0 11 21\n", way ^ " prints " ^ out)
          val (functions, _) = nativeDump (read (dir ^ "/" ^ way ^ "-native.out"))
          val asked = askedOf (exe, functions, " of the program " ^ way)
        in asked ("Of.objects", 0); asked ("Of.both", 1); asked ("objects", 0); asked ("both", 1) end
      val tables = List.mapPartial (fn l => if String.isPrefix "function " l andalso String.isSubstring "(mixed)" l andalso String.isSubstring " of tables" l
                                            then SOME (numberAt (after ", " (after " bytes at " l))) else NONE) (lines dump)
    in
      asked ("objects", 0);
      asked ("both", 1);
      asked ("mixed", 1);
      (* (the constants' from 0 to 10, the objects' from 0, which costs no subtraction, to 11; and what places them at a multiple of 4) *)
      require (List.map (fn n => n div 4) tables = [23], "mixed has tables of " ^ String.concatWith ", " (List.map Int.toString tables) ^ " bytes, not of 92");
      elsewhere ("whole", []);
      elsewhere ("units", ["--units", "--whole", "--no-cache"])
    end

  (* What the JIT's code of a match has, by the same rule (switch_few,
     runtime/register/jit/emit.c): of tests/lang/exp.case_small_switch.sml's
     matches of one case fewer than leastTable, comparisons and no jump
     through a register, and of leastTable's, such a jump, in the code of
     the SWITCH of functions four and five as --jit-dump gives it. Every
     tier has one emitter, so tier 2 stands for both. *)
  fun jitSwitches machine () =
    let
      val dir = directory (case machine of Here => "switches-jit" | AArch64 => "switches-jit-aarch64")
      val (vm, objdump) =
        case machine of
          Here => ("bin/runevm", ["objdump", "-m", "i386:x86-64"])
        | AArch64 => ("bin/runevm-aarch64", ["aarch64-linux-gnu-objdump", "-m", "aarch64"])
      val src = "tests/lang/exp.case_small_switch" and rbc = dir ^ "/program.rbc" and dump = dir ^ "/dump"
      fun tool (name, command) = require (call dir name command = 0, name ^ " failed: " ^ firstNonEmpty (dir ^ "/" ^ name ^ ".err"))
      val () = (rmTree dump; mkdirs dump)
      val () = tool ("bytecode", ["bin/rune", src ^ ".sml", "-o", rbc])
      val () = tool ("run", [vm, "--jit=all", "--jit-tier=2", "--jit-dump=" ^ dump, rbc])
      val () = sameFiles ("the program prints differently", src ^ ".expected", dir ^ "/run.out")
      fun columns l = String.fields (fn c => c = #"\t") l
      val index = List.map columns (lines (read (dump ^ "/index.tsv")))
      (* the names of the instructions of the first SWITCH of a function, and what each is of *)
      fun switchOf name =
        let
          val file = case List.find (fn row => List.last row = name) index of
                       SOME (n :: _) => dump ^ "/" ^ n | _ => raise Check ("no code of " ^ name ^ " in the JIT's dump")
          (* (a part's line: its offset, the instruction's pc, its role and its text) *)
          fun parts ((at :: pc :: _ :: text :: _) :: rest) =
                if String.isPrefix "SWITCH " text then
                  (numberAt at, Option.map (numberAt o hd) (List.find (fn row => List.nth (row, 1) <> pc) rest))
                else parts rest
            | parts _ = raise Check ("no SWITCH in the code of " ^ name)
          val (from, to) = parts (List.map columns (lines (read (file ^ ".lst"))))
          val range = ("--start-address=" ^ Int.toString from) :: (case to of SOME k => ["--stop-address=" ^ Int.toString k] | NONE => [])
          val () = tool (name, objdump @ ["-D", "-b", "binary", "--no-show-raw-insn"] @ range @ [file ^ ".bin"])
        in
          List.mapPartial (fn l => case String.tokens Char.isSpace l of
                                     at :: oper :: operands => if String.isSuffix ":" at then SOME (oper, String.concat operands) else NONE | _ => NONE)
                          (lines (read (dir ^ "/" ^ name ^ ".out")))
        end
      fun compares code = List.length (List.filter (fn (oper, _) => oper = "cmp") code)
      fun throughTable code = List.exists (fn (oper, to) => oper = "br" orelse oper = "jmp" andalso String.isPrefix "*%" to) code
      val few = switchOf "four" and more = switchOf "five"
    in
      require (not (throughTable few), "the code of " ^ Int.toString (leastTable - 1) ^ " cases jumps through a table");
      require (compares few >= 2, "the code of " ^ Int.toString (leastTable - 1) ^ " cases has " ^ Int.toString (compares few) ^ " comparisons");
      require (throughTable more, "the code of " ^ Int.toString leastTable ^ " cases does not jump through a table")
    end

  (* ---- divisions by a constant ---- *)
  (* The program: each operation of division on ints, words, Int64.ints,
     Word64.words and small IntInf.ints, by constants (constants), by numbers
     that are read (variables), and by 0 and ~1 (edges), each function on a
     few dividends; and the remainder alone by a number that is read, powers
     of two among them (remainder). *)
  fun divisionsProgram () =
    let
      fun all (f, oper) by = String.concatWith ", " (List.map (fn c => f ^ " (" ^ oper c ^ ")") by)
      fun infixed (oper, x) c = x ^ " " ^ oper ^ " " ^ c
      fun applied (oper, x) c = oper ^ " (" ^ x ^ ", " ^ c ^ ")"
      val signed = ["1", "2", "10", "16777213", "2147483648", "4611686018427387903", "~2", "~10", "~1073741824"]
      val unsigned = ["0w1", "0w2", "0w10", "0w641", "0w2147483648", "0w9223372036854775807"]
      fun lines (ints, words, ints64, words64, large) =
        String.concatWith ",\n   "
          (List.map (fn oper => all ("i", oper) ints) [infixed ("div", "a"), infixed ("mod", "a"), applied ("Int.quot", "a"), applied ("Int.rem", "a")]
           @ List.map (fn oper => all ("w", oper) words) [infixed ("div", "b"), infixed ("mod", "b")]
           @ List.map (fn oper => all ("l", oper) ints64) [infixed ("div", "c"), infixed ("mod", "c"), applied ("Int64.quot", "c"), applied ("Int64.rem", "c")]
           @ List.map (fn oper => all ("v", oper) words64) [infixed ("div", "d"), infixed ("mod", "d")]
           @ List.map (fn oper => all ("n", oper) large) [applied ("IntInf.quot", "e"), applied ("IntInf.rem", "e")])
      fun function (name, args) = "fun " ^ name ^ " (a : int, b : word, c : Int64.int, d : Word64.word, e : IntInf.int) =\n  [" ^ lines args ^ "]\n"
    in
      String.concat
        ["(* made by NativeChecks (tests/runner/nativechecks.sml) *)\n",
         "val i = Int.toString val w = Word.toString val l = Int64.toString val v = Word64.toString val n = IntInf.toString\n",
         function ("constants", (signed, unsigned, signed, unsigned @ ["0w18446744073709551613"], ["10", "~7", "4096"])),
         "val r = ref 10 val s = ref 0w10 val t = ref (10 : Int64.int) val u = ref (0w10 : Word64.word) val x = ref (10 : IntInf.int)\n",
         function ("variables", (["!r"], ["!s"], ["!t"], ["!u"], ["!x"])),
         function ("edges", (["~1"], ["0w3"], ["~1"], ["0w3"], ["~1"])),
         "fun remainder (a : int) = a mod !r\n",
         "val ms = [remainder, fn a => a]\n",
         "fun zero (a : int) = (a div 0) handle Div => ~1\n",
         "val fs = [constants, variables, edges]\n",
         "fun small k = (k, Word.fromInt k, Int64.fromInt k, Word64.fromInt k, IntInf.fromInt k)\n",
         "val () = List.app (fn f => List.app (fn k => print (String.concatWith \" \" (f (small k)) ^ \"\\n\"))\n",
         "                    [0, 1, 9, 10, 12345678901, 4611686018427387903, ~1, ~10, ~11, ~12345678901, ~4611686018427387903]) fs\n",
         "val () = print (Int.toString (List.foldl (fn (k, s) => s + zero k) 0 [1, 2, 3]) ^ \"\\n\")\n",
         "val () = List.app (fn c => (r := c; List.app (fn f => print (String.concatWith \" \" (List.map (i o f) [0, 1, c - 1, ~1, ~10, 12345678901]) ^ \"\\n\")) ms))\n",
         "                    [1, 2, 1024, 1073741824, 2147483648, 2305843009213693952, 3, 1000, ~8]\n",
         "val () = print (i (valOf Int.minInt div ~1) handle Overflow => \"Overflow\\n\")\n"]
    end
  (* It prints natively what it prints on the VM, and the code of constants
     has no instruction that divides, where that of variables, and of edges
     for ~1, has; and that of remainder has the mask of a power of two. *)
  fun divisions machine () =
    let
      val dir = directory (case machine of Here => "divisions" | AArch64 => "divisions-aarch64")
      val (native, by, binutils) =
        case machine of
          Here => ("--native", [], "")
        | AArch64 => ("--native=aarch64-linux", ["qemu-aarch64", "-L", env ("A64ROOT", "/usr/aarch64-linux-gnu")], "aarch64-linux-gnu-")
      val src = dir ^ "/divisions.sml" and exe = dir ^ "/program"
      val () = write (src, divisionsProgram ())
      fun tool (name, command) = require (call dir name command = 0, name ^ " failed: " ^ firstNonEmpty (dir ^ "/" ^ name ^ ".err"))
      val () = tool ("native", ["bin/rune", native, "--dump-after=native", src, "-o", exe])
      val () = tool ("bytecode", ["bin/rune", src, "-o", dir ^ "/program.rbc"])
      val () = tool ("vm", ["bin/runevm", dir ^ "/program.rbc"])
      val () = tool ("run", by @ [exe])
      val () = sameFiles ("the program prints differently", dir ^ "/vm.out", dir ^ "/run.out")
      val (functions, _) = nativeDump (read (dir ^ "/native.out"))
      fun count (opers, name) =
        List.length (List.filter (fn oper => List.exists (fn d => d = oper) opers) (instructions (tool, dir, binutils, exe, functions) name))
      val divides = ["idiv", "idivq", "div", "divq", "sdiv", "udiv"]
      fun numbered (n, what) = Int.toString n ^ " divisions in the code of " ^ what
      val constants = count (divides, "constants") val variables = count (divides, "variables") val edges = count (divides, "edges")
    in
      require (constants = 0, numbered (constants, "constants"));
      require (variables >= 8, numbered (variables, "variables"));
      require (edges >= 4, numbered (edges, "edges"));
      require (count (divides, "remainder") > 0, "no division in the code of remainder");
      require (count (["and", "andq"], "remainder") > 0, "no mask in the code of remainder: a power of two is divided by")
    end

  fun protect name f () = f () handle Check message => say ("FAIL native " ^ name ^ ": " ^ message ^ "\n")
                                    | BytecodeFixture.Bad message => say ("FAIL native " ^ name ^ ": " ^ message ^ "\n")
  fun command ["native-exe-debug", src] = SOME (protect src (fn () => exeDebug (Here, src)))
    | command ["native-exe-debug", "--aarch64", src] = SOME (protect src (fn () => exeDebug (AArch64, src)))
    | command ["native-exe-debugger", debugger] = SOME (protect debugger (exeDebugger debugger))
    | command ["native-exe-backtraces", debugger] = SOME (protect debugger (exeBacktraces (Here, debugger)))
    | command ["native-exe-backtraces", "--aarch64", debugger] = SOME (protect debugger (exeBacktraces (AArch64, debugger)))
    | command ["native-switches"] = SOME (protect "switches" (switches Here))
    | command ["native-switches", "--aarch64"] = SOME (protect "switches-aarch64" (switches AArch64))
    | command ["native-room"] = SOME (protect "room" (room Here))
    | command ["native-room", "--aarch64"] = SOME (protect "room-aarch64" (room AArch64))
    | command ["native-frames"] = SOME (protect "frames" (frames Here))
    | command ["native-frames", "--aarch64"] = SOME (protect "frames-aarch64" (frames AArch64))
    | command ["native-far-tag"] = SOME (protect "far-tag" farTag)
    | command ["native-switches-jit"] = SOME (protect "switches-jit" (jitSwitches Here))
    | command ["native-switches-jit", "--aarch64"] = SOME (protect "switches-jit-aarch64" (jitSwitches AArch64))
    | command ["native-divisions"] = SOME (protect "divisions" (divisions Here))
    | command ["native-divisions", "--aarch64"] = SOME (protect "divisions-aarch64" (divisions AArch64))
    | command ["native-constructors"] = SOME (protect "constructors" (constructors Here))
    | command ["native-constructors", "--aarch64"] = SOME (protect "constructors-aarch64" (constructors AArch64))
    | command ["native-templates"] = SOME (protect "templates" templates)
    | command ["native-assemble", opdefs, primdefs, listing, out] =
        SOME (fn () => write (out, BytecodeFixture.assemble {opdefs = opdefs, primdefs = primdefs, listing = listing}))
    | command _ = NONE
end
