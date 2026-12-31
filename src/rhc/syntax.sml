(* rhc on files of Haskell 98 (the haskell98 roadmap's M11, M12): it reads
   a file through the syntax of lib/language/haskell and prints it or a
   view of it, which the round trips of tests/runner/hsroundtrip.sml drive;
   or it reads a program, the file and the modules it imports, through
   names and fixity (RhcGraph, RhcNames), and goes no further yet.

     rhc --parse-only FILE.hs          read the file, and stop
     rhc --print FILE.hs               every block in braces (HsPrint.explicit)
     rhc --print-layout FILE.hs        every block by layout (HsPrint.implicit)
     rhc --print-exact FILE.hs         the file again, byte for byte (HsPrint.exact)
     rhc --dump-tokens FILE.hs         the tokens of the Report's L, one a line
     rhc --dump-ast [--no-spans] FILE.hs  the tree as text (HsDump)
     rhc --dump-names FILE.hs...       the program's exports, fixities, instances
                                       and errors of names (RhcNames)
     rhc --dump-types FILE.hs          the types of the program's top-level values
     rhc --dump-evidence FILE.hs       the checker's evidence records (HsEvidence)
     rhc --dump-derived FILE.hs        the derived instances' methods (HsDerive)
     rhc --dump-binders FILE.hs        each local name of the program's own
                                       modules: its binding sites and uses
     rhc --dump-hslint FILE.hs         the types HsLint's second inference gives
                                       the program's bindings (RhcLint); with
                                       =library, the library's unsigned ones too
     rhc --dump-iface FILE.hs          the interfaces of the program's modules,
                                       their items and fingerprints (RhcIface)
     rhc --dump-usages FILE.hs         what each unit reads of its imports

   `rhc --typecheck-only FILE.hs` checks the program as far as rhc goes,
   its names, fixity, kinds, types and classes (M13); `rhc FILE.hs` checks
   as much, desugars it to Core (RhcDesugar, M15) and hands that to
   `compile`, which RhcMain sets: it runs it on Core's interpreter, or with
   `-o OUT` compiles it. Both take the library's units from bin/rhc's
   snapshot (`--snapshot DIR`, RhcDriver.front: D45's A, ruling 67) and
   read, check and desugar the program's own modules a unit at a time,
   kept in the program's store, .rhc beside FILE.hs, and taken from there
   the next time (D58: `--store DIR`, `--no-store`, RHC_STORE);
   `--whole` reads the library too, as do the options that shape its
   reading, and the views read whole. An error of the program's is a
   diagnostic, `FILE:LINE:COL: error: MESSAGE`, on standard error, each in
   the order of the source, and status 1. The options of the language
   (the haskell2010 roadmap's D5, D8): `--language=haskell98` or
   `haskell2010`, the edition every module starts from (and the library,
   which RhcMain selects); `-XNAME` and `-XNoNAME`, a feature on or off in
   every module of the program, `-XHaskell2010` an edition; and rhc's own,
   each a feature too: `--cycle-default=module` or `scc` (D30),
   `--dotted-names` (D35). A module's LANGUAGE pragmas apply after them
   (RhcGraph). At `--lint=2` (or `RUNE_LINT=2`) a program whose names
   resolve is checked by HsLint too (RhcLint, M16), held to a record's
   claims with `--hslint-claims=FILE`; `rhc --hslint-rules` names the rules
   of that comparison. *)
structure RhcSyntax =
struct
  (* many lines, so into the block of stdOut: print would write each *)
  fun print s = TextIO.output (TextIO.stdOut, s)

  fun eprint s = TextIO.output (TextIO.stdErr, s)

  datatype mode =
      ParseOnly | Print | PrintLayout | PrintExact | DumpTokens | DumpAst | DumpNames | DumpTypes | DumpEvidence
    | DumpDerived | DumpBinders | DumpHsLint of bool | DumpIface | DumpUsages | DumpLanguage | Check | Compile

  fun isSource a = String.isSuffix ".hs" a orelse String.isSuffix ".lhs" a

  fun modeOf a =
    case a of
      "--parse-only" => SOME ParseOnly
    | "--print" => SOME Print
    | "--print-layout" => SOME PrintLayout
    | "--print-exact" => SOME PrintExact
    | "--dump-tokens" => SOME DumpTokens
    | "--dump-ast" => SOME DumpAst
    | "--dump-names" => SOME DumpNames
    | "--dump-types" => SOME DumpTypes
    | "--dump-evidence" => SOME DumpEvidence
    | "--dump-derived" => SOME DumpDerived
    | "--dump-binders" => SOME DumpBinders
    | "--dump-iface" => SOME DumpIface
    | "--dump-usages" => SOME DumpUsages
    | "--dump-language" => SOME DumpLanguage
    | "--dump-hslint" => SOME (DumpHsLint false)
    | "--dump-hslint=library" => SOME (DumpHsLint true)
    | _ => NONE

  (* the program's setting as the command line gives it (HsLanguage): the
     last edition it names and its steps in order *)
  val edition = ref HsLanguage.Haskell2010
  val steps : HsLanguage.step list ref = ref []
  (* the mode of Safe Haskell -X gave, a marker, which two unlike refuse *)
  val marker : string option ref = ref NONE
  fun setting () : HsLanguage.setting = {edition = !edition, steps = !steps}

  (* `languageOption a` reads the option `a` of the language into the
     setting, and is whether it is one *)
  fun languageOption a =
    let
      fun step s = (steps := !steps @ [s]; true)
    in
      case a of
        "--cycle-default=module" => step (HsLanguage.Off HsLanguage.CycleDefaultScc)
      | "--cycle-default=scc" => step (HsLanguage.On HsLanguage.CycleDefaultScc)
      | "--dotted-names" => step (HsLanguage.On HsLanguage.HierarchicalModules)
      | "--language=haskell98" => (edition := HsLanguage.Haskell98; true)
      | "--language=haskell2010" => (edition := HsLanguage.Haskell2010; true)
      | _ =>
          if String.isPrefix "--language=" a then
            raise RhcOptions.Usage ("--language takes haskell98 or haskell2010: " ^ String.extract (a, size "--language=", NONE))
          else if String.isPrefix "-X" a then
            let
              val name = String.extract (a, 2, NONE)
              val () = case HsLanguage.deprecation name of
                         SOME w => eprint ("rhc: warning: -X" ^ name ^ ": " ^ w ^ "\n")
                       | NONE => ()
            in
              case HsLanguage.read name of
                HsLanguage.Edition e => (edition := e; true)
              | HsLanguage.Steps ss => (steps := !steps @ ss; true)
              | HsLanguage.Marker m =>
                  (case !marker of
                     NONE => (marker := SOME m; true)
                   | SOME m' =>
                       if m' = m then true
                       else raise RhcOptions.Usage ("-X" ^ name ^ ": Safe Haskell's `" ^ m ^ "` after `" ^ m' ^ "`, two " ^
                                                    "modes that exclude each other: a combination rhc cannot support (12.3)"))
              | _ => raise RhcOptions.Usage ("-X" ^ name ^ ": " ^ valOf (HsLanguage.refusal (name, "-X")))
            end
          else false
    end

  (* `languageOf (file, text)` is the language of the file of program text
     `text` (a literate file's, unlit) under the command line's setting, its
     header's pragmas after it.

     Raises: `HsSource.Error` at a name of its header rhc does not know. *)
  fun languageOf (file, text) =
    #language (HsLanguage.ofHeader (setting (), HsHeader.languages text))
    handle HsLanguage.Refused (at, msg) => raise HsSource.Error ({file = file, start = at, stop = at}, msg)


  (* bin/rhc's snapshot, the layers a check or a compile takes the
     library's units from (RhcMain sets it from --snapshot); --whole, a
     program read and checked whole, the library's modules too, the
     reference the snapshot is held to; and the strings' form, which a
     snapshot's units are made of (--strings=) *)
  val layers : string list ref = ref []
  val whole = ref false
  val strings = ref CoreRuntime.Lazy

  (* the store a check or a compile keeps its units in and takes them from
     first (D58; RhcStoreConfig.storeFor): --store DIR, and --no-store,
     which keeps none; the stores --layer names, read only, before the
     snapshot; and --show-units, which says of each unit and of the link
     whether it was compiled or taken. --units is what every such compile
     is, and says nothing more *)
  val storeGiven : string option ref = ref NONE
  val noStore = ref false
  val ownLayers : string list ref = ref []

  fun storeArgs (args : string list) : string list =
    case args of
      "--store" :: d :: rest => (storeGiven := SOME d; storeArgs rest)
    | ["--store"] => raise RhcOptions.Usage "--store takes a directory"
    | "--layer" :: d :: rest => (ownLayers := !ownLayers @ [d]; storeArgs rest)
    | ["--layer"] => raise RhcOptions.Usage "--layer takes a directory"
    | "--no-store" :: rest => (noStore := true; storeArgs rest)
    | "--verify-store" :: rest => (RhcDriver.verify := true; storeArgs rest)
    | "--units" :: rest => storeArgs rest
    | a :: rest =>
        (case BackendCli.after ("--store=", a) of
           SOME d => (storeGiven := SOME d; storeArgs rest)
         | NONE =>
             case BackendCli.after ("--layer=", a) of
               SOME d => (ownLayers := !ownLayers @ [d]; storeArgs rest)
             | NONE => a :: storeArgs rest)
    | [] => []

  (* what a program that checks becomes, given the options of the command
     line that are not this structure's and its desugaring at a way of
     making string literals: RhcMain's, which runs or compiles it *)
  val compile : (string list * (CoreRuntime.strings -> Core.program) * RhcDriver.memo option -> OS.Process.status) ref =
    ref (fn _ => OS.Process.failure)

  fun readBytes path = Byte.bytesToString (FileIo.readBytes path)

  (* a token a line: layout's as the braces and semicolon it stands for, a
     line end in a string's gap as \n *)
  fun tokenLine t =
    String.translate (fn #"\n" => "\\n" | #"\r" => "\\r" | c => str c) (HsToken.show (HsToken.plain t)) ^ "\n"

  fun message (file, span : HsSource.span, msg) =
    case RhcGraph.textOf (#file span) of
      SOME t => HsSource.message (t, span, msg)
    | NONE => (if #file span = "" then file else #file span) ^ ": error: " ^ msg

  (* a warning of a module's header, `FILE:LINE:COLUMN: warning: MESSAGE` *)
  fun warningLine ({span = {file, start, ...}, msg} : {span : HsSource.span, msg : string}) =
    case RhcGraph.textOf file of
      SOME t => let val {line, column} = HsSource.position (t, start)
                in file ^ ":" ^ Int.toString line ^ ":" ^ Int.toString column ^ ": warning: " ^ msg end
    | NONE => file ^ ": warning: " ^ msg

  (* the warnings of the modules read, once each, then the checker's *)
  fun warn () =
    (List.app (fn w => eprint (warningLine w ^ "\n")) (!RhcGraph.warnings); RhcGraph.warnings := [];
     List.app (fn (span, msg) => eprint (warningLine {span = span, msg = msg} ^ "\n")) (!HsInfer.warnings);
     HsInfer.warnings := [])

  (* --dump-language: each module of the program, its edition and its
     names, a line each, in the order of its groups *)
  fun dumpLanguage files =
    let
      val g = RhcGraph.load {roots = files, setting = setting ()}
      fun line (n : RhcGraph.node) =
        if #library n then ()
        else print (#name n ^ "\t" ^ HsLanguage.editionName (HsLanguage.edition (#language n)) ^ "\t" ^
                    String.concatWith "," (HsLanguage.names (#language n)) ^ "\n")
    in
      warn ();
      List.app (fn {span, msg, library} => if library then () else eprint (message (hd files, span, msg) ^ "\n")) (#diags g);
      List.app line (List.concat (#groups g));
      if List.exists (fn d => not (#library d)) (#diags g) then OS.Process.failure else OS.Process.success
    end
    handle HsSource.Error (span, msg) => (eprint (message (hd files, span, msg) ^ "\n"); OS.Process.failure)

  (* A program: its diagnostics, the library's aside, in the order of
     its groups and, in a file, of the source; a check or a compile stops
     at the library's (RhcDriver.libraryErrors). *)
  fun program (mode, files, rest) =
    let
      (* the checker runs but for the views of names and of HsLint, which
         stand without it (D54) *)
      val check =
        case mode of
          DumpNames => false
        | DumpBinders => false
        | DumpHsLint _ => false
        | _ => true
      (* a check or a compile against bin/rhc's snapshot, each group a unit
         from the interfaces of those before, the library's units taken
         from the snapshot (RhcDriver.front, D45's A, ruling 67), but with
         --whole; the library is read under its own language, which no
         option of the command line reaches (the haskell2010 roadmap's D8),
         so none of them goes whole; with --by-interface each group from the
         interfaces before it, the
         library read (RhcIface, M21); the views, whole. Such a check or
         compile keeps its units in the store (D58), where one is (`store`),
         and takes them from there first, then from --layer's and the
         snapshot *)
      val units =
        (mode = Check andalso not (!RhcIface.byInterface) orelse mode = Compile) andalso not (!whole)
      val store = if units then RhcStoreConfig.storeFor {given = !storeGiven, none = !noStore, root = hd files} else NONE
      val front =
        if units
        then SOME (RhcDriver.front {roots = files, setting = setting (), check = check, store = store,
                                    layers = !ownLayers @ !layers, strings = !strings,
                                    show = List.exists (fn a => a = "--show-units") rest})
        else NONE
      val (g, r) =
        case front of
          SOME f => (#graph f, {modules = [], exports = #exports f, diags = #diags f, types = NONE,
                                evidence = HsEvidence.empty (), derived = []})
        | NONE =>
            if mode = Check andalso !RhcIface.byInterface then
              let val g = RhcGraph.load {roots = files, setting = setting ()}
              in (g, RhcIface.program (g, check)) end
            else
              let val g = RhcGraph.load {roots = files, setting = setting ()}
              in (g, RhcNames.run (g, check)) end
      (* the warnings of the modules' headers, before anything else *)
      val () = warn ()
      val fileOrder =
        #2 (List.foldl (fn ({file, ...} : RhcGraph.node, (k, m)) => (k + 1, StringMap.insert (m, file, k)))
              (0, StringMap.empty) (List.concat (#groups g)))
      fun rank ({span, ...} : RhcGraph.diag) = (getOpt (StringMap.find (fileOrder, #file span), ~1), #start span)
      val diags =
        ListSort.sort
          (fn (a, b) =>
             let val ((f1, s1), (f2, s2)) = (rank a, rank b)
             in case Int.compare (f1, f2) of EQUAL => Int.compare (s1, s2) | r => r end)
          (List.filter (fn d => not (#library d)) (#diags g @ #diags r))
      val root = hd files
      fun report () = List.app (fn {span, msg, ...} => eprint (message (root, span, msg) ^ "\n")) diags
      (* A program's module is Main, and exports main (5): what a compile
         asks, and a check of a module Main. The Report ties no file name to
         Main, so a check takes a file as the module it holds, whatever the
         file is called (the roadmap's D53). *)
      val main = hd (#roots g)
      val exportsMain =
        List.exists (fn {space = HsModules.Value, name = "main", ...} => true | _ => false)
          (getOpt (StringMap.find (#exports r, main), []))
      val mainError =
        if main <> "Main" then
          if mode = Compile then
            SOME (root ^ ": error: a program's module is `Main`, and " ^ root ^ " holds the module `" ^ main ^ "`")
          else NONE
        else if not exportsMain then SOME (root ^ ": error: the module `Main` does not export `main`, which a program runs (5)")
        else NONE
      (* the store trimmed once the compile is done (RhcDriver.front) *)
      fun finish () = case front of SOME f => #finish f () | NONE => ()
    in
      case mode of
        DumpNames => (RhcNames.dump (g, r); OS.Process.success)
      | DumpTypes => (report (); RhcNames.dumpTypes (g, r); OS.Process.success)
      | DumpEvidence => (report (); RhcNames.dumpEvidence (g, r); OS.Process.success)
      | DumpDerived => (report (); RhcNames.dumpDerived (g, r); OS.Process.success)
      | DumpBinders => (RhcNames.dumpBinders (g, r); OS.Process.success)
      | DumpIface => (report (); RhcIface.dumpIface (g, check); OS.Process.success)
      | DumpUsages => (report (); RhcIface.dumpUsages (g, check); OS.Process.success)
      | _ =>
          (* a library that does not compile stops a check or a compile whole
             or by interface too, as a unit's (RhcDriver.libraryErrors, M12c) *)
          (RhcDriver.libraryErrors (List.map (fn (n : RhcGraph.node) => (#file n, #id n)) (List.concat (#groups g)),
                                    #diags g @ #diags r);
          if not (null diags) then (report (); OS.Process.failure)
          else if (case mode of DumpHsLint _ => true | _ => false) then
            RhcLint.dump (g, r, mode = DumpHsLint true)
          else
            case mainError of
              SOME m => (eprint (m ^ "\n"); OS.Process.failure)
            | NONE =>
                (* HsLint's second inference, at --lint=2, on what the
                   checker accepted: a unit at a time against the snapshot,
                   whole otherwise (RhcLint; its records are #evidence r) *)
                ((case front of SOME f => #lint f () | NONE => RhcLint.check (g, r));
                 if mode = Check then
                   (* a check keeps its units too, desugared, where there
                      is a store *)
                   ((case (front, store) of
                       (SOME f, SOME _) =>
                         (#keep f () handle Fail msg => raise Error.Bug ("rhc's desugaring fails, a bug of rhc's: " ^ msg))
                     | _ => ());
                    finish ();
                    OS.Process.success)
                 else (!compile) (rest, fn strings' =>
                                   case front of
                                     (* what main reaches of the units, the program's
                                        Core (its strings' form the snapshot's) *)
                                     SOME f => if strings' = !strings then #link f () handle RhcDriver.Failed msg => raise Error.Bug msg
                                               else raise Error.Bug "rhc's strings' form is not the one its units are of"
                                   | NONE => RhcDesugar.program (g, r, strings'),
                                  case front of SOME f => #memo f | NONE => NONE)
                      before finish ()))
    end
    handle HsSource.Error (span, msg) => (eprint (message (hd files, span, msg) ^ "\n"); OS.Process.failure)
         | RhcDriver.Failed msg => (eprint ("rhc: error: " ^ msg ^ "\n"); OS.Process.failure)
         | RhcStore.Damaged dir =>
             (eprint ("rhc: error: the store " ^ dir ^ " holds a damaged entry, which this compile took and rhc does not "
                      ^ "write: make it again (bin/rhc's snapshot by make bin/rhc.layer)\n");
              OS.Process.failure)

  fun go (mode, spans, file, rest) =
    let
      val bytes = readBytes file
      val text = HsSource.text {file = file, bytes = bytes}
      (* the program text, unlit where the file is literate, and the
         file's language, under the handler below: a file that does not
         unlit, or whose header asks for a language rhc does not have, is
         an error where it says *)
      fun unlit () = if HsLiterate.isLiterate file then HsLiterate.unlit (file, bytes) else bytes
      (* CPP's text where the language of the header's first read has Cpp,
         a literate file's of GHC's unlit too, the header then read again
         from it (HsCpp.program, RhcGraph) *)
      val cpp : HsSource.text option option ref = ref NONE
      (* one that names CPP with a name refused asks, the refusal said
         after CPP, as RhcGraph has it *)
      fun asks text =
        HsLanguage.has (languageOf (file, text ()), HsLanguage.Cpp)
        handle HsSource.Error _ =>
          (List.exists (fn {name, ...} => name = "CPP") (HsHeader.languages (text ())) handle HsSource.Error _ => false)
      fun preprocessed () =
        case !cpp of
          SOME c => c
        | NONE =>
            let
              val c = if not (asks unlit orelse HsLiterate.isLiterate file
                                                andalso asks (fn () => HsLiterate.unlitWith HsLiterate.Kept (file, bytes)))
                      then NONE
                      else SOME (#text (HsCpp.program {file = file, bytes = bytes,
                                                       root = case OS.Path.dir file of "" => "." | d => d}))
            in cpp := SOME c; c end
      fun source () = case preprocessed () of SOME t => HsSource.bytes t | NONE => unlit ()
      fun lexer () = {language = languageOf (file, source ())}
      fun opts () : HsParser.options = {lexer = lexer (), annotations = HsParser.Full}
      fun tokensOf () = HsLexer.tokens (lexer (), file, source ())
      fun parsed () = HsParser.parse (opts (), file, tokensOf ())
      (* the header's LANGUAGE and OPTIONS pragmas as written, which the
         explicit and implicit prints print before the module, so that a
         module printed keeps its language (the haskell2010 roadmap's D6) *)
      fun pragmas () = String.concat (List.map (fn p => p ^ "\n") (HsHeader.texts (source ())))
      (* the tree's dump, after the module's language where it is not
         Haskell 98's own, which a print that dropped a pragma would change
         (the round trip's tree test) *)
      fun dumped (ast : HsAst.module) =
        let val language = #language (lexer ())
        in
          (if HsLanguage.key language = "" then ""
           else "language " ^ HsLanguage.editionName (HsLanguage.edition language) ^ " " ^
                String.concatWith "," (HsLanguage.names language) ^ "\n")
          ^ HsDump.module {spans = spans} ast
        end
    in
      (case mode of
         ParseOnly => (ignore (parsed ()); OS.Process.success)
       | Print => (print (pragmas () ^ HsPrint.explicit (parsed ())); OS.Process.success)
       | PrintLayout => (print (pragmas () ^ HsPrint.implicit (parsed ())); OS.Process.success)
       | PrintExact =>
           (print (HsPrint.exact (case preprocessed () of SOME t => HsSource.bytes t | NONE => bytes, parsed ()));
            OS.Process.success)
       | DumpTokens =>
           let val (_, trace) = HsParser.parseTraced (opts (), file, tokensOf ())
           in
             List.app (fn HsToken.EOF => () | t => print (tokenLine t)) trace;
             OS.Process.success
           end
       | DumpAst => (print (dumped (parsed ())); OS.Process.success)
       | _ => program (mode, [file], rest))
      handle HsSource.Error (span, msg) =>
        (eprint (HsSource.message (case !cpp of SOME (SOME t) => t | _ => text, span, msg) ^ "\n"); OS.Process.failure)
    end

  (* `command args` is what rhc does with a command line that names a file
     of Haskell, or asks for one of the commands above; NONE for any other.
     `--lint[=N]` sets the level of the checks, as for Core (HsLint runs
     at 2). The compiler's own options that a compile of a file may have,
     `-o` and its file, `--target=`, `-O`, `--thunks=`, `--dump-after=`,
     `--pass-stats[=count]`, `--strings=`, `--steps=`, `--depth=`, `--match=`, `--guards=`,
     `--desugar-only`, `--desugar-units` and `--canonical-core`, are taken
     and given to `compile`. *)
  fun command (args : string list) : (unit -> OS.Process.status) option =
    let
      val modes = List.mapPartial modeOf args
      val files = List.filter isSource args
    in
      if args = ["--hslint-rules"] then SOME RhcLint.rules
      else if null modes andalso null files then NONE
      else
        SOME (fn () =>
          let
            val args = storeArgs args
            val spans = not (List.exists (fn a => a = "--no-spans") args)
            fun option a =
              languageOption a orelse
              (case a of
                "--by-interface" => (RhcIface.byInterface := true; true)
              | "--lint" => (Pass.lintGiven := SOME 2; true)
              | _ =>
                  if String.isPrefix "--hslint-claims=" a then
                    (RhcLint.claims := SOME (String.extract (a, size "--hslint-claims=", NONE)); true)
                  else
                  if String.isPrefix "--cycle-default=" a then
                    raise RhcOptions.Usage ("--cycle-default takes module or scc: " ^ a)
                  else if String.isPrefix "--lint=" a then
                    let val l = String.extract (a, size "--lint=", NONE)
                    in
                      case Pass.levelOf l of
                        SOME n => if l = "off" orelse CharVector.all Char.isDigit l andalso n >= 0 andalso n <= 3
                                  then (Pass.lintGiven := SOME n; true)
                                  else raise RhcOptions.Usage ("--lint takes off or 0 to 3: " ^ l)
                      | NONE => raise RhcOptions.Usage "--lint= takes a level"
                    end
                  else false)
            (* a setting of Mid's optional optimisations (MidOptions), set
               here, before the units and the link's store key are taken, as
               the compile's own options set it again *)
            fun midOption a =
              case MidOptions.option a of
                MidOptions.Set => true
              | MidOptions.Refused why => raise RhcOptions.Usage why
              | MidOptions.Other => false
            fun known a =
              isSource a orelse isSome (modeOf a) orelse a = "--no-spans" orelse a = "--typecheck-only"
              orelse String.isPrefix "--target=" a orelse String.isPrefix "-O" a
              orelse String.isPrefix "--thunks=" a orelse String.isPrefix "--dump-after=" a orelse a = "--pass-stats"
              orelse a = "--pass-stats=count"
              orelse a = "--native" orelse String.isPrefix "--native=" a
              orelse String.isPrefix "--strings=" a orelse String.isPrefix "--steps=" a orelse String.isPrefix "--depth=" a
              orelse a = "--selectors=generalised" orelse a = "--selectors=monomorphic"
              orelse a = "--selector-shapes=on" orelse a = "--selector-shapes=off"
              orelse String.isPrefix "--match=" a orelse a = "--guards=tree" orelse a = "--guards=opaque"
              orelse a = "--desugar-only" orelse a = "--desugar-units"
              orelse a = "--canonical-core"
              orelse String.isPrefix "--eta=" a orelse String.isPrefix "--strictness=" a orelse a = "--simplify-stats"
              orelse a = "--no-cheap-eagerness" orelse String.isPrefix "--fuel=" a orelse a = "--show-units"
              orelse String.isPrefix "--passes=" a orelse String.isPrefix "--with-passes=" a
              orelse a = "--unfoldings"
              orelse midOption a
              orelse option a
            fun check [] = ()
              | check ("-o" :: _ :: rest) = check rest
              | check (a :: rest) = if known a then check rest else raise RhcOptions.Usage ("unknown option or argument: " ^ a)
            val () = check args
            (* what a snapshot's units are made of, known before they are
               taken: the strings' form and the match's order, which the
               compile's own options set again; the order the last --match
               gives, or the level's where none does, Sestoft's trees at -O2
               and above (D34, RhcMain.matchOptions) *)
            val () = if List.exists (fn a => a = "--strings=whole") args then strings := CoreRuntime.Whole else ()
            (* and the desugaring of a generalised binding, the last --selectors's *)
            val () = HsDesugar.generalisedSelectors :=
                       List.foldl (fn ("--selectors=generalised", _) => true | ("--selectors=monomorphic", _) => false
                                    | (_, g) => g) (!HsDesugar.generalisedSelectors) args
            val lastMatch = List.foldl (fn (a, m) => if String.isPrefix "--match=" a then SOME a else m) NONE args
            val level = List.foldl (fn ("-O0", _) => 0 | ("-O1", _) => 1 | ("-O2", _) => 2 | ("-O3", _) => 3 | ("-O4", _) => 4
                                     | (_, l) => l) (!Pass.level) args
            val () = HsMatch.order := (case lastMatch of
                                         SOME "--match=sestoft" => HsMatch.Sestoft
                                       | SOME _ => HsMatch.Report
                                       | NONE => if level >= 2 then HsMatch.Sestoft else HsMatch.Report)
            (* and whether the trees test pattern guards, the last --guards's *)
            val () = HsMatch.guardTests :=
                       List.foldl (fn ("--guards=tree", _) => true | ("--guards=opaque", _) => false | (_, g) => g) true args
            (* --unfoldings at -O2, which the unit's configuration holds;
               not where --passes or --with-passes, which the configuration
               does not hold, chooses the passes that make them *)
            val () = RhcOptions.unfoldings := (List.exists (fn a => a = "--unfoldings") args andalso level >= 2
                                               andalso not (List.exists (fn a => String.isPrefix "--passes=" a
                                                                                 orelse String.isPrefix "--with-passes=" a) args))
            (* what is the compile's: the options not of the syntax, names
               and the language *)
            fun own a =
              isSource a orelse isSome (modeOf a) orelse a = "--no-spans" orelse a = "--typecheck-only"
              orelse a = "--dotted-names" orelse a = "--by-interface"
              orelse String.isPrefix "--cycle-default=" a orelse String.isPrefix "--language=" a orelse String.isPrefix "-X" a
              orelse String.isPrefix "--hslint-claims=" a
            val rest = List.filter (not o own) args
            val mode =
              case modes of
                [] => if List.exists (fn a => a = "--typecheck-only") args then Check else Compile
              | [m] => m
              | _ => raise RhcOptions.Usage
                       ("one of --parse-only, --print, --print-layout, --print-exact, --dump-tokens, --dump-ast, " ^
                        "--dump-names, --dump-types, --dump-evidence, --dump-derived, --dump-binders, --dump-hslint, " ^
                        "--dump-iface, --dump-usages and --dump-language")
          in
            case (mode, files) of
              (_, []) => raise RhcOptions.Usage "no file of Haskell to read: give FILE.hs"
            | (DumpNames, _) => program (DumpNames, files, rest)
            | (DumpTypes, _) => program (DumpTypes, files, rest)
            | (DumpEvidence, _) => program (DumpEvidence, files, rest)
            | (DumpDerived, _) => program (DumpDerived, files, rest)
            | (DumpBinders, [file]) => program (DumpBinders, [file], rest)
            | (DumpIface, _) => program (DumpIface, files, rest)
            | (DumpUsages, _) => program (DumpUsages, files, rest)
            | (DumpLanguage, _) => dumpLanguage files
            | (_, [file]) => go (mode, spans, file, rest)
            | _ => raise RhcOptions.Usage "one file of Haskell at a time, the program's Main, but for --dump-names"
          end)
    end
end
