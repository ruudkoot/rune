(* rhc's driver (the haskell98 roadmap, M8): it reads its command line and
   runs what it asks for. As yet that is Core: read from text, checked by
   CoreLint and run on the Core interpreter, each stage through Pass.stage
   so that --dump-after prints it and --lint=3 reads its text back.

   A fault of the input is a line on standard error and status 1; a bug of
   rhc's, Error.Bug, says so. A run that ends in a bottom -- an exception no
   handler took, a stack too deep, the steps run out -- says which on
   standard error, after what the program printed, and ends with status 1;
   `exit` gives its own status. *)
structure RhcMain =
struct
  fun eprint s = TextIO.output (TextIO.stdErr, s)

  (* a refusal of the command line's, the options' or the library's
     (RhcLibrary.Usage): said, with where to read what rhc takes, status 1 *)
  fun usage msg = (eprint ("rhc: " ^ msg ^ "\n" ^ "rhc --help says what rhc takes\n"); 1)

  (* a fault of the input, said already *)
  exception Failed

  (* the stages there are, for --dump-after: rhc's, then those from Mid on *)
  val stages = ["read", "desugar"] @ RhcSimplify.names () @ ["coretomid"] @ MidPipeline.stageNames MidPipeline.standardPasses
               @ ["native"]

  fun version () = print ("rhc " ^ Config.version ^ " (identity " ^ Config.identity ^ ")\n")

  fun readFile path = FileIo.readText path

  (* `canonical p`: what main reaches of p (CoreUnits.reach), its types and
     newtypes, then its imports, then its values, each by name: the Core of
     one program in one form however it was made, whole or a unit at a time
     against the snapshot (--canonical-core, for hs/snapshot's comparison):
     neither the order of the declarations nor one main does not reach,
     which a whole desugaring may keep (a constructor's function of the
     constructor's name where only the constructor is made), changes it *)
  fun canonical (p : Core.program) : Core.program =
    let
      val reached = CoreUnits.reach (p, ["main"]) handle CoreUnits.Error _ => p
      fun key d =
        case d of
          Core.Data (t, _, _) => (0, t)
        | Core.Newtype (t, _, _, _) => (0, t)
        | Core.Import (x, _) => (1, x)
        | Core.Val (x, _, _) => (2, x)
      fun cmp (a, b) =
        let val (i, x) = key a val (j, y) = key b
        in case Int.compare (i, j) of EQUAL => String.compare (x, y) | r => r end
    in
      ListSort.sort cmp reached
    end

  (* Core's text read back, at level 3: print, read, print is the identity *)
  val roundTrip = RhcSimplify.roundTrip

  (* the program of the files, read in order, each a unit, after what it
     reaches of rhc's runtime (CoreRuntime): the units joined, an import
     given its definition and a type declared once (CoreUnits), and every
     import defined where the program is run or compiled (whole); a unit
     checked alone (--typecheck-only) may import what it does not define *)
  fun readCore (strings, files : string list, whole : bool) : Core.program =
    let
      fun one file =
        CoreText.parse (readFile file)
        handle CoreText.Error (line, msg) => (eprint (file ^ ":" ^ Int.toString line ^ ": error: " ^ msg ^ "\n"); raise Failed)
      fun runtime p =
        CoreRuntime.link strings p
        handle CoreText.Error (line, msg) => raise Error.Bug ("rhc's runtime does not read, at line " ^ Int.toString line ^ ": " ^ msg)
      fun failed msg = (eprint (String.concatWith ", " files ^ ": error: " ^ msg ^ "\n"); raise Failed)
      fun defined p =
        case (whole, CoreUnits.unresolved p) of
          (false, _) => p
        | (true, []) => p
        | (true, xs) => failed ("imported and defined by no unit: " ^ String.concatWith ", " xs)
      val read = fn () => defined (CoreUnits.join [runtime (List.concat (List.map one files))])
                          handle CoreUnits.Error msg => failed msg
    in
      Pass.stage {name = "read", showIn = NONE, show = CoreText.show,
                  check = Pass.checkAt ("read", 3) roundTrip, size = List.length} read ()
    end

  (* CoreLint on what was read, a check of the input's, unless --lint=off:
     a check of its own, `corelint`, which --pass-stats counts *)
  fun lint (files : string list, p : Core.program) =
    Pass.checkAt ("corelint", 0)
      (fn p => CoreLint.check p
               handle CoreLint.Error msg => (eprint (String.concatWith ", " files ^ ": error: " ^ msg ^ "\n"); raise Failed))
      p

  (* `-- ARG...`: what follows is the program's own, its arguments where rhc
     interprets it (getArgs: command_arg_count and command_arg), as runevm
     takes a program's after its file *)
  val programArgs : string list ref = ref []

  fun splitArgs args =
    let
      fun go (pre, "--" :: rest) = (List.rev pre, rest)
        | go (pre, a :: rest) = go (a :: pre, rest)
        | go (pre, []) = (List.rev pre, [])
    in
      go ([], args)
    end

  fun flush () = (TextIO.flushOut TextIO.stdOut; TextIO.flushOut TextIO.stdErr)

  (* the status of a run of p *)
  fun interpret (opts : RhcOptions.options, p : Core.program) : int =
    let
      val out = fn s => TextIO.output (TextIO.stdOut, s)
      val err = fn s => (TextIO.flushOut TextIO.stdOut; TextIO.output (TextIO.stdErr, s))
      (* the program's name, command_name's: the file read last (ruling 33) *)
      val () = case #readCore opts of [] => () | files => CorePrimSys.program := {name = List.last files, args = !programArgs}
      (* the foreign calls' door to C (src/rhc/address.sml, D29) *)
      val () = CorePrimFfi.openDoor RhcAddress.door
      val {outcome, ...} =
        Pass.stage {name = "interpret", showIn = NONE, show = fn _ => "", check = fn _ => (), size = fn _ => 0}
                   CoreInterp.run {program = p, steps = #steps opts, depth = #depth opts, out = out, err = err}
      fun bottom why = (flush (); eprint ("rhc: bottom: " ^ why ^ "\n"); 1)
    in
      case outcome of
        CoreInterp.Exit n => (flush (); n)
      | CoreInterp.Raised (kind, msg) => bottom (kind ^ ": " ^ msg)
      | CoreInterp.TooDeep => bottom ("the stack went deeper than " ^ Int.toString (#depth opts))
      | CoreInterp.OutOfSteps => bottom ("the steps ran out, " ^ Int.toString (getOpt (#steps opts, 0)) ^ " of them")
    end
    handle CoreInterp.Stuck msg => (flush (); eprint ("rhc: the Core interpreter is stuck: " ^ msg ^ "\n"); 1)

  (* no native code to be made of the program, or no executable (--native) *)
  exception NoNative of string

  (* the bytecode of p, written to out: Core to Mid's Mid, the passes any
     front end may run (MidPipeline.standardPasses: Rune's, with no
     expand, which is SML's), Lower and the target *)
  fun compile (opts : RhcOptions.options, files : string list, p : Core.program, out : string) : int =
    let
      val () = CoreToMid.checking := Pass.linting' 2
      val mid =
        MidPipeline.midStage NONE (fn p => p)
          (Pass.stage {name = "coretomid", showIn = NONE, show = MidText.show, check = fn _ => (), size = Mid.size}
                      (fn p => CoreToMid.program ({fault = #fault opts}, p)) p)
      val low = MidPipeline.lowOfMid MidPipeline.standardPasses mid
      (* the register machine's names in a dump of its code, as rune's
         driver sets them; the stack machine's are Code's own *)
      val () = if !CompilerSettings.target = "registers" then Code.opcodeNames := RegCodes.names else ()
      val code = MidPipeline.targetStage low
    in
      Emit.writeFileAs (MidPipeline.fingerprint (), out, code);
      MidNative.write (out, NoNative);
      0
    end
    handle NoNative msg => (eprint ("rhc: error: " ^ msg ^ "\n"); 1)
         | CoreToMid.Unsupported msg =>
             (eprint (String.concatWith ", " files ^ ": error: rhc cannot compile this yet: " ^ msg ^ "\n"); 1)
         | CoreToMid.Breach msg => (eprint ("rhc: lint after coretomid: internal compiler error: " ^ msg ^ "\n"); 1)

  (* Each file a unit, after rhc's runtime's, each checked and compiled
     apart against the units before it, which it imports from, and the
     units linked (the haskell98 roadmap's M21c). A unit takes what it
     names and does not declare from the latest unit before it that
     declares it, the runtime's last, as that unit's interface gives it: a
     value an import, a type a copy (CoreUnits.interface). With --store, a
     unit is kept in the store, keyed by its name and its text, and taken
     from it where each name it took gives now what it gave its compile:
     the same unit, at the same fingerprint and making (RhcStore). *)
  fun compileUnits (opts : RhcOptions.options, out : string) : int =
    let
      val () = CoreToMid.checking := Pass.linting' 2
      val strings = #strings opts
      fun parsed (file, text) =
        CoreText.parse text
        handle CoreText.Error (line, msg) => (eprint (file ^ ":" ^ Int.toString line ^ ": error: " ^ msg ^ "\n"); raise Failed)
      fun declared d =
        case d of
          Core.Data (t, _, cons) => t :: List.map #1 cons
        | Core.Newtype (t, _, c, _) => [t, c]
        | Core.Val (x, _, _) => [x]
        | Core.Import (x, _) => [x]
      fun member (x, xs) = List.exists (fn y => y = x) xs
      fun distinct xs = List.rev (List.foldl (fn (x, acc) => if member (x, acc) then acc else x :: acc) [] xs)
      (* what p names of the top level and does not declare, each a value
         ("v") or a type ("t"), a constructor by its type: a name may be a
         constructor of p's and a value of another's, as `:` is *)
      fun needed (earlier : RhcUnits.compiled list, p : Core.program) : (string * string) list =
        let
          val ownValues = List.mapPartial (fn Core.Val (x, _, _) => SOME x | Core.Import (x, _) => SOME x | _ => NONE) p
          val ownTypes = List.mapPartial (fn Core.Data (t, _, _) => SOME t | Core.Newtype (t, _, _, _) => SOME t | _ => NONE) p
          val ownCons = List.concat (List.map (fn Core.Data (_, _, cs) => List.map #1 cs | Core.Newtype (_, _, c, _) => [c]
                                                | _ => []) p)
          val ifaces = List.concat (List.map #iface earlier)
          fun typeOfCon c =
            case List.find (fn Core.Data (_, _, cs) => List.exists (fn (k, _) => k = c) cs
                             | Core.Newtype (_, _, k, _) => k = c | _ => false) ifaces of
              SOME (Core.Data (t, _, _)) => SOME t
            | SOME (Core.Newtype (t, _, _, _)) => SOME t
            | _ => NONE
          val us = List.map CoreUnits.uses p
          val vs = List.filter (fn x => not (member (x, ownValues))) (List.concat (List.map #values us))
          val ts = List.filter (fn t => not (member (t, ownTypes)))
                     (List.concat (List.map #types us)
                      @ List.mapPartial (fn c => if member (c, ownCons) then NONE else typeOfCon c)
                                        (List.concat (List.map #cons us)))
        in List.map (fn x => ("v", x)) (distinct vs) @ List.map (fn t => ("t", t)) (distinct ts) end
      fun isKind ("v", Core.Val (x, _, _), n) = x = n
        | isKind ("v", Core.Import (x, _), n) = x = n
        | isKind ("t", Core.Data (t, _, _), n) = t = n
        | isKind ("t", Core.Newtype (t, _, _, _), n) = t = n
        | isKind _ = false
      (* the unit a name is taken from, the latest that declares it, and
         the declaration *)
      fun resolve (earlier : RhcUnits.compiled list, (k, n) : string * string) : (RhcUnits.compiled * Core.decl) option =
        let
          fun go [] = NONE
            | go ((u : RhcUnits.compiled) :: us) =
                case List.find (fn d => isKind (k, d, n)) (#iface u) of
                  SOME d => SOME (u, d)
                | NONE => go us
        in go (List.rev earlier) end
      (* what a name taken gives: its unit, its fingerprint there and its
         making; "-" where no unit declares it (H1) *)
      val prints : (string * (string * string) list) list ref = ref []
      fun printsOf (u : RhcUnits.compiled) =
        case List.find (fn (n, _) => n = #name u) (!prints) of
          SOME (_, fps) => fps
        | NONE => let val fps = CoreUnits.fingerprints Pickle.hash (#iface u)
                  in prints := (#name u, fps) :: !prints; fps end
      fun gives (earlier, kn as (_, n)) =
        case resolve (earlier, kn) of
          NONE => "-"
        | SOME (u, _) =>
            #name u ^ " " ^ (case List.find (fn (x, _) => x = n) (printsOf u) of SOME (_, f) => f | NONE => "?")
            ^ (case List.find (fn (x, _) => x = n) (#abi u) of SOME (_, a) => " " ^ RhcUnits.abiName a | NONE => "")
            ^ (case List.find (fn (t, _) => t = n) (#newtypes u) of SOME (_, l) => " " ^ RhcUnits.layoutName l | NONE => "")
      (* what p takes of the units before it, the latest first *)
      fun taken (earlier : RhcUnits.compiled list, p : Core.program) : Core.program =
        let
          fun firsts ([], _, acc) = List.rev acc
            | firsts (d :: ds, seen, acc) =
                let val k = (case d of Core.Val _ => "v" | Core.Import _ => "v" | _ => "t") ^ " " ^ hd (declared d)
                in if member (k, seen) then firsts (ds, seen, acc) else firsts (ds, k :: seen, d :: acc) end
          val ifaces = firsts (List.concat (List.map #iface (List.rev earlier)), [], [])
          (* a type an import reaches that p declares itself is p's *)
          val ownTypes = List.mapPartial (fn Core.Data (t, _, _) => SOME t | Core.Newtype (t, _, _, _) => SOME t | _ => NONE) p
          fun mine d = case d of Core.Data (t, _, _) => member (t, ownTypes) | Core.Newtype (t, _, _, _) => member (t, ownTypes)
                               | _ => false
        in List.filter (not o mine) (CoreUnits.interface (ifaces, List.map #2 (needed (earlier, p)))) end
      fun check (name, p) =
        if not (Pass.linting' 0) then ()
        else CoreLint.check p handle CoreLint.Error msg => (eprint (name ^ ": error: " ^ msg ^ "\n"); raise Failed)
      val extra = [("strings", case strings of CoreRuntime.Lazy => "lazy" | CoreRuntime.Whole => "whole")]
      val config = RhcStoreConfig.configuration extra
      fun say (name, what) = if #showUnits opts then eprint ("rhc: unit " ^ name ^ ": " ^ what ^ "\n") else ()
      (* the unit name of text, read as its program where it is compiled,
         against the units before it: a unit taken is not read *)
      val whole = #linkWhole opts
      fun lookup key holds =
        if not (isSome (#store opts)) andalso null (#layers opts) then NONE
        else SOME (RhcStore.lookupIn {storeDir = #store opts, readLayers = #layers opts, config = config, key = key, holds = holds})
      fun keep (key, usages, lvl, sections : RhcStore.sections) =
        case #store opts of
          SOME dir =>
            ignore (RhcStore.store {dir = dir, settings = RhcStoreConfig.settings extra, config = config, key = key,
                                    entry = {head = {usages = usages, exports = Pickle.hash (#iface sections),
                                                     level = lvl, prior = ""},
                                             sections = sections}})
        | NONE => ()
      (* the unit name of text, read as its program where it is compiled,
         against the units before it: a unit taken is not read. With
         --link=whole it is checked and its Core kept, joined with the
         others' at the link; else it is compiled to its unit file *)
      fun build ((name, text, program), (done, cores)) =
        let
          val key = RhcStore.key ((if whole then "core:" else "") ^ name, [(name, Pickle.hash text)])
          fun current k =
            if String.isPrefix "v " k orelse String.isPrefix "t " k then gives (done, (String.substring (k, 0, 1), String.extract (k, 2, NONE)))
            else "?"
          val unitLevel = if whole then RhcStoreConfig.level () else RhcStoreConfig.codeLevel ()
          val holds = RhcStore.holds {level = unitLevel, current = current}
          (* the runtime's unit, rhc's own, is made anew: it is never kept *)
          val found = if whole andalso name = "rhc-runtime" then NONE else lookup key holds
          fun compile why =
            let
              val p = program ()
              val usages = List.map (fn (k, n) => (k ^ " " ^ n, gives (done, (k, n)))) (needed (done, p))
              val p' = taken (done, p) @ p
              val () = check (name, p')
            in
              if whole then
                let val c = RhcUnits.checked (name, p')
                in
                  if name = "rhc-runtime" then ()
                  else keep (key, usages, unitLevel, {iface = RhcUnits.ifaceText c, parts = fn _ => CoreText.show p', count = 1});
                  say (name, "checked" ^ why); (c, p')
                end
              else
                let val c = RhcUnits.compile {name = name, earlier = done, fault = #fault opts} p'
                in keep (key, usages, unitLevel, {iface = RhcUnits.ifaceText c, parts = fn _ => RhcUnits.codeBytes c, count = 1}); say (name, "compiled" ^ why); (c, p') end
            end
          fun taken' (sections : RhcStore.sections) =
            (say (name, "taken");
             if whole then
               let val p' = CoreText.parse (#parts sections 0)
                            handle CoreText.Error (_, msg) => raise RhcUnits.Error ("the entry of " ^ name ^ ": " ^ msg)
               in ({name = name, code = NONE, abi = [], exports = List.mapPartial (fn Core.Val (x, _, _) => SOME x | _ => NONE) p',
                    newtypes = [], iface = RhcUnits.ifaceOf (name, #iface sections)}, p')
               end
             else (RhcUnits.fromEntry (name, sections), []))
          val (c, p') =
            case found of
              SOME (UnitStore.Found ({sections, ...}, _)) => taken' sections
            | SOME (UnitStore.FoundBehind ({sections, ...}, _)) => taken' sections
            | SOME (UnitStore.Missed why) => compile (" (" ^ why ^ ")")
            | NONE => compile ""
        in (done @ [c], cores @ [p']) end
      (* the runtime's unit: rhc's own, so its key is rhc's identity, which
         the configuration holds, and the strings' form *)
      val units = ("rhc-runtime", "rhc's runtime", fn () => CoreRuntime.program strings)
                  :: List.map (fn f => let val text = readFile f in (OS.Path.base (OS.Path.file f), text, fn () => parsed (f, text)) end)
                              (#readCore opts)
      val (built, cores) = List.foldl build ([], []) units
      (* M21's C: the units' Core joined, what main reaches compiled whole
         as a whole compile compiles it, the Core simplifier's passes of the
         level and all (RhcSimplify.run), its bytecode kept by the hash of
         that Core and the simplifier's options that the configuration does
         not hold (the link memo), which covers all the link reads *)
      fun linkWhole () =
        let
          val reached = CoreUnits.reach (CoreUnits.join cores, ["main"])
          val () = case CoreUnits.unresolved reached of
                     [] => ()
                   | xs => raise RhcUnits.Error ("imported and defined by no unit: " ^ String.concatWith ", " xs)
          val () = check ("the program", reached)
          val simplifier = String.concatWith ","
                             [case !RhcOptions.eta of CoreSimplify.Pedantic => "pedantic" | CoreSimplify.Ghc => "ghc",
                              if !RhcOptions.cheap then "cheap" else "no-cheap",
                              if !CoreStrict.enabled then "strictness" else "no-strictness"]
          val key = RhcStore.key ("link", [("core", Pickle.hash (CoreText.show reached)), ("simplifier", simplifier)])
          fun bytesOf f = Byte.bytesToString (FileIo.readBytes f)
          fun write (f, b) = FileIo.writeBytes (f, Byte.stringToBytes b)
          fun said what = if #showUnits opts then eprint ("rhc: link: " ^ what ^ "\n") else ()
          (* with --native the program is compiled, for its native code, and
             what is in out may be its executable *)
          val memo = not (!CompilerSettings.native)
        in
          case if memo then lookup key (RhcStore.holds {level = RhcStoreConfig.codeLevel (), current = fn _ => "?"}) else NONE of
            SOME (UnitStore.Found ({sections, ...}, _)) => (said "taken"; write (out, #parts sections 0); 0)
          | _ =>
              let val status = compile (opts, #readCore opts, RhcSimplify.run (#readCore opts, true, reached), out)
              in
                if status = 0 then (if memo then keep (key, [], RhcStoreConfig.codeLevel (), {iface = "", parts = fn _ => bytesOf out, count = 1}) else ();
                                     said "compiled") else ();
                status
              end
        end
    in if whole then linkWhole () else (RhcUnits.link (built, out); 0) end
    handle RhcUnits.Error msg => (eprint ("rhc: error: " ^ msg ^ "\n"); 1)
         | CoreToMid.Breach msg => (eprint ("rhc: lint after coretomid: internal compiler error: " ^ msg ^ "\n"); 1)
         | CoreToMid.Unsupported msg =>
             (eprint (String.concatWith ", " (#readCore opts) ^ ": error: rhc cannot compile this yet: " ^ msg ^ "\n"); 1)

  (* --match=report|sestoft: the order of a match (D34), and the options
     without it; where none is given, the level's, which `byLevel` sets once
     the options have set the level: Sestoft's trees at -O2 and above, the
     Report's order at -O0 and -O1 (the owner's decision of 2026-11-15).
     --guards=tree|opaque: whether the trees test a clause's pattern guards
     (the haskell2010 roadmap's D14, C), the last given *)
  fun matchOptions (args : string list) : string list * (unit -> unit) =
    let
      val (orders, rest) = List.partition (String.isPrefix "--match=") args
      val () = List.app (fn "--match=report" => HsMatch.order := HsMatch.Report
                          | "--match=sestoft" => HsMatch.order := HsMatch.Sestoft
                          | a => raise RhcOptions.Usage ("--match takes report or sestoft: " ^ a)) orders
      val (guards, rest) = List.partition (String.isPrefix "--guards=") rest
      val () = List.app (fn "--guards=tree" => HsMatch.guardTests := true
                          | "--guards=opaque" => HsMatch.guardTests := false
                          | a => raise RhcOptions.Usage ("--guards takes tree or opaque: " ^ a)) guards
      fun byLevel () =
        if null orders then HsMatch.order := (if !Pass.level >= 2 then HsMatch.Sestoft else HsMatch.Report) else ()
    in (rest, byLevel) end

  (* a program of Haskell, checked (RhcSyntax), desugared to Core (M15)
     with what it reaches of rhc's runtime, checked by CoreLint, and run on
     the Core interpreter or, with -o, compiled; `args` are the options of
     the command line that are not the syntax's *)
  fun bytesOf f = Byte.bytesToString (FileIo.readBytes f)
  fun writeBytes (f, b) = FileIo.writeBytes (f, Byte.stringToBytes b)

  (* whether a compile's bytecode is the link's memo's to keep or give
     (RhcDriver.front, D58): not where a stage is dumped, measured or
     stopped at, nor where an option the memo's configuration does not
     hold shapes the passes (RhcStoreConfig.settings) *)
  fun memoFits (args : string list) : bool =
    StoreCli.memoFits {whole = false}
    andalso not (List.exists (fn a => List.exists (fn b => a = b) ["--desugar-only", "--desugar-units", "--canonical-core",
                                                                    "--pass-stats", "--pass-stats=count", "--simplify-stats",
                                                                    "--no-cheap-eagerness"]
                                      orelse List.exists (fn p => String.isPrefix p a) ["--eta=", "--fuel=", "--fault=", "--strictness="])
                   args)

  fun haskell (file : string) (args : string list, desugar : CoreRuntime.strings -> Core.program,
                               memo : RhcDriver.memo option) : int =
    let
      val (args, byLevel) = matchOptions args
      (* --desugar-only: as far as Core and CoreLint, and run nothing *)
      val (only, args) = List.partition (fn a => a = "--desugar-only") args
      (* --desugar-units: the program desugared a unit at a time, each group
         of modules after the interfaces of those before, and the units
         joined (M21f) *)
      val (byUnits, args) = List.partition (fn a => a = "--desugar-units") args
      val () = RhcDesugar.byUnits := not (null byUnits)
      (* --canonical-core: the desugar stage's dump in its canonical form *)
      val (canonicalCore, args) = List.partition (fn a => a = "--canonical-core") args
      val showCore = if null canonicalCore then CoreText.show else CoreText.show o canonical
      val opts = RhcOptions.parse args
      val () = byLevel ()
      val () = List.app (fn s => if s = "all" orelse List.exists (fn t => t = s) stages then ()
                                 else raise RhcOptions.Usage ("--dump-after: no stage " ^ s ^ " (the stages: "
                                                              ^ String.concatWith ", " stages ^ ")"))
                        (!Pass.dumpAfter)
      val () = Pass.startup ()
      (* -o where the store holds the link of the same units at the same
         configuration: its bytecode, and no stage run *)
      val memo = case #output opts of SOME _ => if memoFits args then memo else NONE | NONE => NONE
      (* the program's bytecode kept by the link's memo; with
         --verify-store held to what the memo has, where it has it *)
      fun kept (m : RhcDriver.memo, bytes) =
        if not (!RhcDriver.verify) then (#keep m bytes; 0)
        else
          case #find m () of
            SOME b => if b = bytes then 0
                      else (eprint "rhc: error: --verify-store: the store's link of the program is not what compiling it gives\n"; 1)
          | NONE => (#keep m bytes; 0)
    in
      case (#output opts, if !RhcDriver.verify then NONE else Option.mapPartial (fn m => #find m ()) memo) of
        (SOME out, SOME bytes) => (writeBytes (out, bytes); Pass.finish (); 0)
      | _ =>
    let
      val p =
        Pass.stage {name = "desugar", showIn = NONE, show = showCore,
                    check = Pass.checkAt ("desugar", 3) roundTrip, size = List.length} desugar (#strings opts)
        handle Fail msg => raise Error.Bug ("rhc's desugaring fails, a bug of rhc's: " ^ msg)
      val () = lint ([file], p)
      (* HsLint's target check at level 2: the Core at the translation of
         its source types (RhcLint.target, D54) *)
      val () = RhcLint.target p
      (* at -O2, the Core simplifier (M23) *)
      val p = RhcSimplify.run ([file], true, p)
      val status =
        if not (null only) then 0
        else
          case #output opts of
            SOME out =>
              let val status = compile (opts, [file], p, out)
              in
                case memo of SOME m => if status = 0 then kept (m, bytesOf out) else status | NONE => status
              end
          | NONE =>
              (* the program's name, command_name's: the .hs file (ruling 33),
                 as the VM's is its bytecode's *)
              (CorePrimSys.program := {name = file, args = !programArgs}; interpret (opts, p))
    in
      Pass.finish (); status
    end
    end
    handle RhcOptions.Usage msg => usage msg
         | RhcLibrary.Usage msg => usage msg
         | Failed => 1

  (* the snapshot (D45's A, rulings 66 and 67): the store of the library
     compiled once, which the wrapper bin/rhc names, a layer of every check
     and compile, after those --layer names in units *)
  val snapshot : string option ref = ref NONE

  (* --share DIR, where rhc's libraries are, --snapshot DIR and --runtime
     DIR, what --native links an executable with, which the wrapper bin/rhc
     gives; and --language=EDITION, which selects the
     library DIR/EDITION (the haskell2010 roadmap's D1), the last one given,
     and which RhcSyntax reads as the edition every module starts from *)
  fun share args =
    case args of
      "--share" :: d :: rest => (RhcLibrary.share := SOME d; share rest)
    | "--snapshot" :: d :: rest => (snapshot := SOME d; share rest)
    | "--runtime" :: d :: rest => (CompilerSettings.runtimeDir := SOME d; share rest)
    | ["--share"] => raise RhcOptions.Usage "--share takes a directory"
    | "--language=haskell98" :: rest => (RhcLibrary.select HsLanguage.Haskell98; "--language=haskell98" :: share rest)
    | "--language=haskell2010" :: rest => (RhcLibrary.select HsLanguage.Haskell2010; "--language=haskell2010" :: share rest)
    | a :: rest => a :: share rest
    | [] => []

  (* --whole, a program read and checked whole, the library's modules
     too, not against the snapshot *)
  fun whole args =
    case args of
      "--whole" :: rest => (RhcSyntax.whole := true; whole rest)
    | a :: rest => a :: whole rest
    | [] => []

  (* --foreign-library NAME, a library a static or `&` foreign import's
     symbol is looked for in after the program's own namespace, by the name
     the system opens it by; given again, in order (the haskell2010
     roadmap's D27, G02). A unit's Core names them, so its configuration
     in the store does (RhcDriver.extraOf) *)
  fun foreignLibraries args =
    case args of
      "--foreign-library" :: l :: rest => (HsDsForeign.libraries := !HsDsForeign.libraries @ [l]; foreignLibraries rest)
    | ["--foreign-library"] => raise RhcOptions.Usage "--foreign-library takes a library's name"
    | a :: rest => a :: foreignLibraries rest
    | [] => []

  (* --ffi-profile=P, the C ABI of 2010's Foreign.C.Types and of
     Foreign.Storable's pointers (the haskell2010 roadmap's M16b): native,
     the host's, or one of Rune's targets; the last one given. No unit's
     configuration names it: the text of the profile's ForeignProfile
     keys the units that read it, and those alone (RhcLibrary.sources) *)
  fun ffiProfile args =
    case args of
      a :: rest =>
        if String.isPrefix "--ffi-profile=" a then
          let val p = String.extract (a, size "--ffi-profile=", NONE)
          in
            if List.exists (fn n => n = p) RhcLibrary.profileNames then (RhcLibrary.profile := p; ffiProfile rest)
            else raise RhcOptions.Usage ("--ffi-profile takes " ^ String.concatWith ", " RhcLibrary.profileNames ^ ": " ^ p)
          end
        else a :: ffiProfile rest
    | [] => []

  (* RHC_LANGUAGE, the edition of a command line that names none, as
     RHC_STORE gives the store of one that names none
     (RhcStoreConfig.storeFor; the haskell2010 roadmap's D3): `haskell98`
     or `haskell2010` selects the library and the edition every module
     starts from as --language= does, which wins over it; unset or empty,
     rhc's own default, haskell2010 since G3 (M28). bin/rune-test's wrapper,
     and those of the runner's other entries, set it to haskell98, so that
     a job that names no language stays 98's under 2010's default *)
  fun languageOfEnvironment () =
    case OS.Process.getEnv "RHC_LANGUAGE" of
      NONE => ()
    | SOME "" => ()
    | SOME "haskell98" => (RhcLibrary.select HsLanguage.Haskell98; RhcSyntax.edition := HsLanguage.Haskell98)
    | SOME "haskell2010" => (RhcLibrary.select HsLanguage.Haskell2010; RhcSyntax.edition := HsLanguage.Haskell2010)
    | SOME v => raise RhcOptions.Usage ("RHC_LANGUAGE takes haskell98 or haskell2010: " ^ v)

  fun run (args : string list) : int =
    let
      val () = languageOfEnvironment ()
      val (args, ownArgs) = splitArgs args
      val () = programArgs := ownArgs
      val args = ffiProfile (foreignLibraries (whole (share args)))
      val () = RhcSyntax.layers := (case !snapshot of SOME d => [d] | NONE => [])
    in
    (* the modules a program may import of the library --language selects,
       which make's snapshot imports *)
    if List.filter (fn a => not (String.isPrefix "--language=" a)) args = ["--library-modules"] then
      (List.app (fn m => print (m ^ "\n")) (RhcLibrary.modules ()); 0)
    else
    case args of
      ["--identity"] => (print (Config.identity ^ "\n"); 0)
      (* the store DIR with the configurations of rhc's own identity alone:
         make's for bin/rhc.layer, after a build of rhc *)
    | ["--prune-store", dir] => StoreCli.runPruneStore {tool = "rhc", dir = dir, identity = Config.identity}
    | _ =>
    case RhcSyntax.command args of
      SOME syntax =>
        let
          (* the status of a program run, which a status of success or
             failure would lose *)
          val code = ref NONE
          val file = getOpt (List.find RhcSyntax.isSource args, "")
          val () = RhcSyntax.compile := (fn x => let val n = haskell file x
                                                 in code := SOME n; if n = 0 then OS.Process.success else OS.Process.failure end)
          val ok = OS.Process.isSuccess (syntax ())
        in
          case !code of SOME n => n | NONE => if ok then 0 else 1
        end
    | NONE =>
    let
      val opts = RhcOptions.parse args
      val () = List.app (fn s => if s = "all" orelse List.exists (fn t => t = s) stages then ()
                                 else raise RhcOptions.Usage ("--dump-after: no stage " ^ s ^ " (the stages: "
                                                              ^ String.concatWith ", " stages ^ ")"))
                        (!Pass.dumpAfter)
    in
      if #help opts then (print RhcOptions.usage; 0)
      else if #version opts then (version (); 0)
      else if #lintRules opts then (List.app (fn (r, _) => print (r ^ "\n")) CoreLint.rules; 0)
      else
        case #generate opts of
          SOME seed => (print (CoreText.show (CoreGen.program seed)); 0)
        | NONE =>
            if null (#readCore opts) then raise RhcOptions.Usage "nothing to do: give --read-core FILE"
            else
              if #units opts then
                case #output opts of
                  SOME out => (Pass.startup (); compileUnits (opts, out) before Pass.finish ())
                | NONE => raise RhcOptions.Usage "--units compiles: give -o FILE"
              else
              let
                val () = Pass.startup ()
                val p = readCore (#strings opts, #readCore opts, not (#typecheckOnly opts))
                val () = lint (#readCore opts, p)
                (* at -O2, the Core simplifier (M23), on a program to run or
                   compile *)
                val p = if #typecheckOnly opts then p else RhcSimplify.run (#readCore opts, true, p)
                val () =
                  if #typecheckOnly opts orelse isSome (#output opts)
                     orelse List.exists (fn Core.Val ("main", _, _) => true | _ => false) p then ()
                  else (eprint (String.concatWith ", " (#readCore opts)
                                ^ ": error: the program has no main to run (--typecheck-only checks one that has none)\n");
                        raise Failed)
                val status =
                  if #typecheckOnly opts then 0
                  else case #output opts of SOME out => compile (opts, #readCore opts, p, out) | NONE => interpret (opts, p)
              in Pass.finish (); status end
    end
    end

  (* With RHC_INSTRUCTIONS set, the bytecode instructions a command took
     (Pass.instructions), on standard error *)
  and counted (args : string list) : int =
    let
      val i0 = !Pass.instructions ()
      val status = run args
    in
      (case OS.Process.getEnv "RHC_INSTRUCTIONS" of
         SOME _ => eprint ("rhc: " ^ Int.toString (!Pass.instructions () - i0) ^ " instructions\n")
       | NONE => ());
      status
    end

  fun main (_ : string, args : string list) : int =
    counted args
    handle RhcOptions.Usage msg => usage msg
         | RhcLibrary.Usage msg => usage msg
         | Failed => 1
         | Error.Bug msg => (eprint ("rhc: " ^ msg ^ "\n"); 1)
         | RhcStore.Damaged dir => (eprint ("rhc: error: the store " ^ dir ^ " holds a damaged entry, which rhc does not write: "
                                            ^ "make it again\n"); 1)
         | IO.Io {name, function, cause} =>
             (eprint ("rhc: " ^ name ^ ": " ^ function ^ ": "
                      ^ (case cause of OS.SysErr (msg, _) => msg | _ => exnMessage cause) ^ "\n"); 1)
end
