(* Separate-compilation unit loader, cache manager, WAM-lite linker, and
   bytecode emitter for rprolog (docs/plans/language/prolog.md, M10 and M15).

   Compiles standard ISO libraries (`share/rprolog/iso/boot.pl`,
   `iso_modules.pl`), enabled or imported extension libraries
   (`share/rprolog/ext/*.pl`), and user modules into individually cached
   WAM-lite units in `RprologStore` (supporting read-only `bin/rprolog.layer`
   snapshots, `--layer`, `--store`, `--whole`, `--verify-store`, and
   `--show-units`), links all reachable units deterministically into a single
   `WamLint`-valid `Wam.program` (resolving cross-module ISO/extension
   trampolines, `PlBuiltins` primitives, dynamic LUV delegation, unified
   meta-call dispatch, and optional `-g GOAL` query drivers), and lowers to
   `.rbc` bytecode via `WamToMid` + `SupportAbi` with content-hashed link
   memoization. *)
structure RprologUnits =
struct
  structure O = RprologOptions
  structure I = RprologIface
  structure St = RprologStore
  structure M = PlModule
  structure C = PlCompile
  structure W = Wam
  structure WT = WamText
  structure WL = WamLint

  exception Error of string

  (* ---- Small deterministic utilities ---- *)

  fun eprint (s : string) : unit = TextIO.output (TextIO.stdErr, s)

  val readFile = FileIo.readText

  fun tryReadFile (path : string) : string option =
    SOME (FileIo.readText path) handle IO.Io _ => NONE

  fun fileExists (path : string) : bool =
    (OS.FileSys.access (path, [OS.FileSys.A_READ])) handle OS.SysErr _ => false

  fun dirExists (path : string) : bool =
    (OS.FileSys.isDir path) handle OS.SysErr _ => false

  val bytesOf = StoreCli.readBytes

  val writeBytes = StoreCli.writeBytes

  fun pathJoin (a : string, b : string) : string =
    if a = "" then b else OS.Path.concat (a, b)

  fun strMember (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun piMember (p : W.pi, ps : W.pi list) : bool =
    List.exists (fn q => W.piEq (p, q)) ps

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    ListSort.sort cmp xs

  fun piKey (pi : W.pi) : string =
    #module pi ^ "\000" ^ #name pi ^ "\000" ^ Int.toString (#arity pi)

  fun findShareDir (opts : O.options, progName : string) : string =
    case #shareDir opts of
      SOME d => d
    | NONE =>
        let
          val baseDir = OS.Path.dir progName
          val candidates =
            ["share/rprolog",
             pathJoin (baseDir, "../share/rprolog"),
             pathJoin (baseDir, "share/rprolog")]
        in
          case List.find (fn d => fileExists (pathJoin (d, "iso/boot.pl"))) candidates of
            SOME d => d
          | NONE => "share/rprolog"
        end

  fun findSupportDir (opts : O.options, progName : string) : string =
    case #supportDir opts of
      SOME d => d
    | NONE =>
        let
          val baseDir = OS.Path.dir progName
          val candidates =
            ["bin/rprolog.support.layer",
             pathJoin (baseDir, "rprolog.support.layer"),
             pathJoin (baseDir, "../lib/rprolog/support.layer")]
        in
          case List.find (fn d => fileExists (pathJoin (d, "registers/units"))
                                  orelse fileExists (pathJoin (d, "stack/units"))) candidates of
            SOME d => d
          | NONE => "bin/rprolog.support.layer"
        end

  (* ---- Unit representation & cache status ---- *)

  type built_unit = {
    name : string,
    moduleName : string,
    iface : M.iface,
    usages : St.usage list,
    wam : W.program,
    definedPis : W.pi list,
    sum : string,   (* a hash of its key in the store, which has its sources, and of its WAM; "" where no link is kept *)
    cached : bool
  }

  type build_result = {
    units : built_unit list,
    entryModule : string,
    entryOps : PlOp.table,
    entryImports : M.import_spec list,
    allIfaces : M.iface list,
    program : W.program,
    queryVars : string list,
    storeDir : string option,
    readLayers : string list
  }

  (* ---- Detecting compiler-generated helpers and undefined stubs ---- *)

  fun hasDigitAfter (prefix : string, s : string) : bool =
    String.isPrefix prefix s
    andalso String.size s > String.size prefix
    andalso Char.isDigit (String.sub (s, String.size prefix))

  fun isPrivateHelperName (nm : string) : bool =
    hasDigitAfter ("$ite_", nm)
    orelse hasDigitAfter ("$cond_", nm)
    orelse hasDigitAfter ("$catch_", nm)
    orelse hasDigitAfter ("$call_", nm)
    orelse hasDigitAfter ("$init_meta_", nm)
    orelse hasDigitAfter ("$init_dyn_", nm)
    orelse hasDigitAfter ("$init_tbl_", nm)
    orelse hasDigitAfter ("$init_", nm)
    orelse nm = "$query"
    orelse hasDigitAfter ("$query_", nm)

  fun isSystemMetaPi (pi : W.pi) : bool =
    #module pi = "system"
    andalso (#name pi = "$meta_call" orelse #name pi = "$meta_call_opaque"
             orelse #name pi = "$meta_call_cut"
             orelse #name pi = "$meta_call_exp_opaque"
             orelse #name pi = "$meta_call_exp_cut")

  val repeatPi : W.pi = {module = "system", name = "$repeat", arity = 0}
  val metaCall1Pi : W.pi = {module = "system", name = "$meta_call", arity = 1}
  val metaCallOpaque2Pi : W.pi = {module = "system", name = "$meta_call_opaque", arity = 2}
  val metaCallCut3Pi : W.pi = {module = "system", name = "$meta_call_cut", arity = 3}
  val metaCallExpOpaque2Pi : W.pi = {module = "system", name = "$meta_call_exp_opaque", arity = 2}
  val metaCallExpCut3Pi : W.pi = {module = "system", name = "$meta_call_exp_cut", arity = 3}
  val callCompiled2Pi : W.pi = {module = "user", name = "$call_compiled", arity = 2}
  val callDynamic2Pi : W.pi = {module = "user", name = "$call_dynamic", arity = 2}
  val queryDriverPi : W.pi = {module = "user", name = "$rprolog_query_driver", arity = 0}

  (* Identify a synthesized undefined-predicate stub emitted by `PlCompile` in
     `UnknownError` mode (a single span-free block that constructs
     `existence_error` and ends in `Wam.Throw`). *)
  fun isSynthesizedUndefinedStub (atoms : string vector, functors : (int * int) vector,
                                  localPis : W.pi list, p : W.proc) : bool =
    if #dynamic p then false
    else if piMember (#pi p, localPis) then false
    else if isPrivateHelperName (#name (#pi p)) then false
    else if isSystemMetaPi (#pi p) orelse W.piEq (#pi p, repeatPi) then false
    else
      case #blocks p of
        [blk] =>
          let
            val instrs = #instrs blk
            fun hasSpan () = List.exists (fn W.Span _ => true | _ => false) instrs
            fun hasHeadGet () =
              List.exists (fn W.GetVar _ => true | W.GetVal _ => true | W.GetAtom _ => true
                            | W.GetInt _ => true | W.GetFloat _ => true | W.GetString _ => true
                            | W.GetRat _ => true | W.GetList _ => true | W.GetStr _ => true
                            | _ => false) instrs
            fun endsInThrow () =
              case List.rev instrs of
                W.Throw _ :: _ => true
              | _ => false
            fun mentionsExistErr () =
              List.exists
                (fn W.PutStr (_, fid, _) =>
                      fid >= 0 andalso fid < Vector.length functors
                      andalso let val (aid, _) = Vector.sub (functors, fid) in
                                aid >= 0 andalso aid < Vector.length atoms
                                andalso Vector.sub (atoms, aid) = "existence_error"
                              end
                  | W.PutAtom (_, aid) =>
                      aid >= 0 andalso aid < Vector.length atoms
                      andalso Vector.sub (atoms, aid) = "existence_error"
                  | _ => false) instrs
          in
            not (hasSpan ()) andalso not (hasHeadGet ()) andalso endsInThrow () andalso mentionsExistErr ()
          end
      | _ => false

  fun localDefinedPisOfModule (rm : M.resolved_module) : W.pi list =
    List.mapPartial
      (fn (pd : M.pred_def) =>
        if not (null (#clauses pd)) orelse #isDynamic pd then
          SOME {module = #module (#qualified pd), name = #name (#qualified pd), arity = #arity (#qualified pd)}
        else NONE)
      (#preds rm)

  (* ---- Merging multiple user resolved programs ---- *)

  fun mergeResolvedModules (a : M.resolved_module, b : M.resolved_module) : M.resolved_module =
    let
      fun mergePreds ([], ys) = ys
        | mergePreds (x :: xs, ys) =
            let
              fun ins [] = [x]
                | ins ((y : M.pred_def) :: rest) =
                    if #name (#pi x) = #name (#pi y) andalso #arity (#pi x) = #arity (#pi y) then
                      {pi = #pi y,
                       qualified = #qualified y,
                       exported = #exported x orelse #exported y,
                       importedFrom = case #importedFrom y of SOME v => SOME v | NONE => #importedFrom x,
                       isDynamic = #isDynamic x orelse #isDynamic y,
                       isMultifile = #isMultifile x orelse #isMultifile y,
                       isDiscontiguous = #isDiscontiguous x orelse #isDiscontiguous y,
                       isTransparent = #isTransparent x orelse #isTransparent y,
                       meta = case #meta y of SOME v => SOME v | NONE => #meta x,
                       clauses = #clauses x @ #clauses y} :: rest
                    else y :: ins rest
            in
              mergePreds (xs, ins ys)
            end
      fun mergeExportPreds (ps1, ps2) =
        let
          fun add (e as (p : M.pi, _), accRev) =
            if List.exists (fn (q : M.pi, _) => #name q = #name p andalso #arity q = #arity p) accRev
            then accRev
            else e :: accRev
        in
          List.rev (List.foldl add (List.rev ps1) ps2)
        end
      fun dedupStr xs =
        let
          fun step (s, (seen, accRev)) =
            if StringSet.member (seen, s) then (seen, accRev)
            else (StringSet.add (seen, s), s :: accRev)
        in
          List.rev (#2 (List.foldl step (StringSet.empty, []) xs))
        end
      fun sameImport (x : M.import_spec, y : M.import_spec) : bool =
        case (x, y) of
          (M.ImportPred a, M.ImportPred b) =>
            #fromModule a = #fromModule b andalso #localName a = #localName b
            andalso #origName a = #origName b andalso #arity a = #arity b
        | (M.ImportOp a, M.ImportOp b) =>
            #fromModule a = #fromModule b andalso #priority a = #priority b
            andalso #fixity a = #fixity b andalso #name a = #name b
        | _ => false
      fun mergeImports (xs, ys) =
        List.rev (List.foldl (fn (imp, accRev) =>
          if List.exists (fn existing => sameImport (existing, imp)) accRev then accRev
          else imp :: accRev) (List.rev xs) ys)
      fun sameExport (x : M.export_spec, y : M.export_spec) : bool =
        case (x, y) of
          (M.ExportPred a, M.ExportPred b) =>
            #name a = #name b andalso #arity a = #arity b
        | (M.ExportOp a, M.ExportOp b) =>
            #priority a = #priority b andalso #fixity a = #fixity b andalso #name a = #name b
        | _ => false
      fun mergeExports (xs, ys) =
        List.rev (List.foldl (fn (e, accRev) =>
          if List.exists (fn existing => sameExport (existing, e)) accRev then accRev
          else e :: accRev) (List.rev xs) ys)
      val ops = PlOp.merge (#ops a, #ops b)
      val expOps =
        PlOp.all (List.foldl (fn ({priority, fixity, name}, t) => PlOp.defineUnchecked (t, priority, fixity, name))
                             PlOp.empty (#exportedOps a @ #exportedOps b))
      val deps = dedupStr (#dependencies (#iface a) @ #dependencies (#iface b))
      val expPreds = mergeExportPreds (#exportedPreds (#iface a), #exportedPreds (#iface b))
      val expMeta = #exportedMeta (#iface a) @ #exportedMeta (#iface b)
      val iface : M.iface = {
        name = #name a,
        mode = #mode (#iface a),
        exportedPreds = expPreds,
        exportedOps = expOps,
        exportedMeta = expMeta,
        dependencies = deps
      }
    in
      {name = #name a,
       file = #file a,
       exports = mergeExports (#exports a, #exports b),
       imports = mergeImports (#imports a, #imports b),
       ops = ops,
       exportedOps = expOps,
       metaPreds = #metaPreds a @ #metaPreds b,
       directives = #directives a @ #directives b,
       preds = mergePreds (#preds a, #preds b),
       clauses = #clauses a @ #clauses b,
       iface = iface}
    end

  fun canonFilePath (path : string) : string =
    if path = "" then ""
    else (OS.FileSys.fullPath path handle OS.SysErr _ => OS.Path.mkCanonical path)

  fun mergeResolvedPrograms (progs : M.resolved_program list) : M.resolved_program =
    case progs of
      [] => raise Error "no Prolog input programs to merge"
    | [p] => p
    | first :: rest =>
        let
          (* Deduplicate library/helper modules loaded from the same canonical file
             across multiple CLI input files so their clauses are never duplicated. *)
          val seenModFiles : (string * string) list ref =
            ref (List.map (fn (m : M.resolved_module) => (#name m, canonFilePath (#file m))) (#modules first))

          fun alreadyLoaded (modName : string, cpath : string) : bool =
            cpath <> "" andalso
            List.exists (fn (mn, cp) => mn = modName andalso cp = cpath) (!seenModFiles)

          fun addProg (p : M.resolved_program, (accModsRev, accInits)) =
            let
              val skippedMods : string list ref = ref []
              fun addMod (rm : M.resolved_module, modsRev : M.resolved_module list) : M.resolved_module list =
                let val cp = canonFilePath (#file rm) in
                  case List.find (fn (m : M.resolved_module) => #name m = #name rm) modsRev of
                    NONE =>
                      (seenModFiles := (#name rm, cp) :: !seenModFiles;
                       rm :: modsRev)
                  | SOME _ =>
                      if alreadyLoaded (#name rm, cp) then
                        (skippedMods := #name rm :: !skippedMods;
                         modsRev)
                      else
                        (if cp <> "" then seenModFiles := (#name rm, cp) :: !seenModFiles else ();
                         List.map (fn m => if #name m = #name rm then mergeResolvedModules (m, rm) else m) modsRev)
                end
              val modsRev' = List.foldl addMod accModsRev (#modules p)
              val keptInits =
                List.filter (fn (m, _, _) => not (strMember (m, !skippedMods))) (#initGoals p)
            in
              (modsRev', accInits @ keptInits)
            end

          val (allModsRev, initGoals) =
            List.foldl addProg (List.rev (#modules first), #initGoals first) rest
          val allMods = List.rev allModsRev
          val allClauses = List.concat (List.map #clauses allMods)
        in
          {mode = #mode first,
           entryModule = #entryModule first,
           modules = allMods,
           allClauses = allClauses,
           initGoals = initGoals}
        end

  (* Deterministic topological order over resolved modules (dependencies first). *)
  fun topoSortModules (mods : M.resolved_module list) : M.resolved_module list =
    let
      val modMap =
        List.foldl (fn (m : M.resolved_module, t) => StringMap.insert (t, #name m, m))
                   StringMap.empty mods
      fun cmp (a : M.resolved_module, b : M.resolved_module) =
        String.compare (#name a, #name b)
      fun depsOf (m : M.resolved_module) =
        List.mapPartial (fn dep => StringMap.find (modMap, dep)) (#dependencies (#iface m))
    in
      List.concat (DigraphOrder.sccs cmp (mods, depsOf))
    end

  (* ---- Single-unit compilation (without cross-unit DirectCall) ---- *)

  fun userCompileExtFlags (opts : O.options, regMeta : bool) : C.ext_flags = {
    delimited = O.hasExt (opts, "delimited"),
    attvar = O.needsAttvar opts,
    tabling = O.hasExt (opts, "tabling"),
    chr = O.hasExt (opts, "chr"),
    swiStrings = O.hasExt (opts, "swi-strings"),
    swiDicts = O.hasExt (opts, "swi-dicts"),
    rationals = O.hasExt (opts, "rationals"),
    registerRuntimeMeta = regMeta
  }

  fun extLibCompileExtFlags (opts : O.options) : C.ext_flags = {
    delimited = true,
    attvar = true,
    tabling = true,
    chr = true,
    swiStrings = true,
    swiDicts = true,
    rationals = true,
    registerRuntimeMeta = not (#standalone opts)
  }

  fun compileOneModule (opts : O.options, modCfg : M.config, rm : M.resolved_module,
                        isIsoBoot : bool, isExtLib : bool) : W.program * W.pi list =
    let
      val initGoals =
        List.mapPartial (fn M.DirInit (g, sp) => SOME (#name rm, g, sp) | _ => NONE) (#directives rm)
      val singleResolved : M.resolved_program = {
        mode = #mode modCfg,
        entryModule = #name rm,
        modules = [rm],
        allClauses = #clauses rm,
        initGoals = initGoals
      }
      val compCfg : C.config = {
        moduleConfig = modCfg,
        enableIndexing = true,
        enableDirectCalls = false,
        enableSpans = true,
        expandDcg = true,
        expandTable = isExtLib orelse O.hasExt (opts, "tabling"),
        expandChr = isExtLib orelse O.hasExt (opts, "chr"),
        unknown = C.UnknownError
      }
      val extFlags =
        if isIsoBoot then C.strictIsoExtFlags
        else if isExtLib then extLibCompileExtFlags opts
        else userCompileExtFlags (opts, not (#standalone opts))
      val prog = C.compileWithExt (compCfg, extFlags, singleResolved)
      val () = if Pass.linting' 0 then WL.check prog else ()
      val localPis = localDefinedPisOfModule rm
      val definedPis =
        List.mapPartial
          (fn (p : W.proc) =>
            if isSynthesizedUndefinedStub (#atoms prog, #functors prog, localPis, p) then NONE
            else SOME (#pi p))
          (#procs prog)
    in
      (prog, definedPis)
    end

  (* ---- Building & caching units via RprologStore ---- *)

  fun buildUnitsWithPreload
      (opts : O.options, progName : string, files : string list,
       preloadedOpt : (string * string * M.iface * bool) list option)
      : {units : built_unit list,
         entryModule : string,
         entryOps : PlOp.table,
         entryImports : M.import_spec list,
         modImports : (string * M.import_spec list) list,
         storeDir : string option,
         readLayers : string list} =
    let
      val shareDir = findShareDir (opts, progName)
      val rootFile = case files of f :: _ => f | [] => "."
      val {storeDir = storeDirOpt, readLayers} =
        StoreCli.resolvePaths {
          storeFor = St.storeFor,
          store = #store opts,
          noStore = #noStore opts,
          layers = #layers opts,
          snapshot = #snapshot opts,
          whole = #whole opts,
          root = rootFile
        }
      val unitConfig = St.unitConfiguration opts
      val unitSettings = St.unitSettings opts
      val statMemo = Option.map (fn d => UnitStore.memoAt (d, unitConfig)) storeDirOpt
      val showUnits = #showUnits opts
      val verify = #verifyStore opts

      fun say (unitName : string, status : string) : unit =
        if showUnits then eprint ("rprolog: unit " ^ unitName ^ ": " ^ status ^ "\n") else ()

      val fileHashes : string StringMap.map ref = ref StringMap.empty

      fun hashOfFile (path : string) : string =
        case StringMap.find (!fileHashes, path) of
          SOME h => h
        | NONE =>
            let
              val h =
                case statMemo of
                  SOME m => UnitStore.hashBy m (path, "rprolog", fn () => readFile path, Pickle.hash)
                | NONE => Pickle.hash (readFile path)
            in
              fileHashes := StringMap.insert (!fileHashes, path, h);
              h
            end

      fun loadAndRecord (path : string) : string option =
        case tryReadFile path of
          NONE => NONE
        | SOME content =>
            (fileHashes := StringMap.insert (!fileHashes, path, Pickle.hash content);
             SOME content)

      fun lookupInStore (k : string, holdsFn : St.head -> UnitStore.verdict)
          : (St.head, St.sections) UnitStore.found option =
        if #whole opts then NONE
        else
          case storeDirOpt of
            SOME dir => SOME (St.find {overlay = dir, layers = readLayers, config = unitConfig, key = k, holds = holdsFn})
          | NONE =>
              if null readLayers then NONE
              else SOME (St.findIn {layers = readLayers, config = unitConfig, key = k, holds = holdsFn})

      fun keepInStore (k : string, usages : St.usage list, priorStr : string,
                       ifaceBytes : string, wamBytes : string, metaBytes : string) : string =
        let
          val sections : St.sections = {
            iface = ifaceBytes,
            parts = fn 0 => wamBytes | 1 => metaBytes | _ => "",
            count = 2
          }
        in
          case storeDirOpt of
            SOME dir =>
              St.store {
                dir = dir,
                settings = unitSettings,
                config = unitConfig,
                key = k,
                entry = {
                  head = {usages = usages, exports = Pickle.hash ifaceBytes, level = St.lintLevel (), prior = priorStr},
                  sections = sections
                }
              }
          | NONE =>
              Pickle.hash (String.concatWith "\000" [ifaceBytes, wamBytes, metaBytes])
        end

      val priorSetting =
        String.concatWith " " [O.moduleModeString (#moduleMode opts), O.canonicalExtString opts,
                               if #strictIso opts then "iso" else "ext"]
      val priorRef : string option ref = ref (SOME (St.priorStart priorSetting))
      val depFps : string StringMap.map ref = ref StringMap.empty
      val builtRev : built_unit list ref = ref []

      fun currentUsageVal (k : string) : string =
        if String.isPrefix "dep " k then
          let val depMod = String.extract (k, 4, NONE) in
            case StringMap.find (!depFps, depMod) of
              SOME fp => fp
            | NONE => "-"
          end
        else "?"

      fun buildOrLoadUnit {unitName : string, modName : string, sourceHashes : (string * string) list,
                           deps : string list, compileFn : unit -> M.iface * W.program * W.pi list} : built_unit =
        let
          val k = St.key (unitName, sourceHashes)
          val sortedDeps = sortBy String.compare deps
          val usagesNow : St.usage list =
            List.map (fn d => ("dep " ^ d, currentUsageVal ("dep " ^ d))) sortedDeps
          val priorBefore = !priorRef
          val holdsFn =
            St.holdsBy {
              level = St.lintLevel (),
              prior = fn () => priorBefore,
              judge = St.differing (fn (uk, _) => currentUsageVal uk)
            }
          val foundOpt = lookupInStore (k, holdsFn)

          fun takeCached (e : St.entry, sum : string) : built_unit =
            let
              val secs = #sections e
              val iface = I.decode (#iface secs)
              val wamBytes = #parts secs St.wamPart
              val wam = I.decodeWam wamBytes
                        handle I.Bad msg => raise Error ("corrupt WAM in store entry for " ^ unitName ^ ": " ^ msg)
              val defPis = I.decodePiList (#parts secs St.metaPart)
              val () = if Pass.linting' 2 then WL.check wam else ()
            in
              depFps := StringMap.insert (!depFps, modName, I.fingerprint iface);
              priorRef := Option.map (fn p => St.priorNext (p, (unitName, k, sum))) priorBefore;
              say (unitName, "cached");
              {name = unitName, moduleName = modName, iface = iface, usages = #usages (#head e),
               wam = wam, definedPis = defPis, sum = Pickle.hash (k ^ wamBytes), cached = true}
            end

          fun compileFresh (storedOpt : (St.entry * string) option, why : string) : built_unit =
            let
              val (iface, wam, defPis) = compileFn ()
              val realDeps = sortBy String.compare (#dependencies iface)
              val usages = List.map (fn d => ("dep " ^ d, currentUsageVal ("dep " ^ d))) realDeps
              val ifaceBytes = I.encode iface
              val wamBytes = I.encodeWam wam
              val metaBytes = I.encodePiList defPis
              val () =
                case (verify, storedOpt) of
                  (true, SOME (e, _)) =>
                    let
                      val secs = #sections e
                      val oldWam = #parts secs St.wamPart
                      val oldMeta = #parts secs St.metaPart
                    in
                      if #usages (#head e) <> usages then
                        raise Error ("--verify-store: unit " ^ unitName ^ " differs in usages")
                      else if #iface secs <> ifaceBytes then
                        raise Error ("--verify-store: unit " ^ unitName ^ " differs in interface")
                      else if oldWam <> wamBytes then
                        raise Error ("--verify-store: unit " ^ unitName ^ " differs in WAM IR")
                      else if oldMeta <> metaBytes then
                        raise Error ("--verify-store: unit " ^ unitName ^ " differs in metadata")
                      else ()
                    end
                | _ => ()
              val sum = keepInStore (k, usages, getOpt (priorBefore, ""), ifaceBytes, wamBytes, metaBytes)
            in
              depFps := StringMap.insert (!depFps, modName, I.fingerprint iface);
              priorRef := Option.map (fn p => St.priorNext (p, (unitName, k, sum))) priorBefore;
              say (unitName, "compiled" ^ why);
              {name = unitName, moduleName = modName, iface = iface, usages = usages,
               wam = wam, definedPis = defPis, sum = Pickle.hash (k ^ wamBytes), cached = false}
            end

          val u =
            case foundOpt of
              SOME (UnitStore.Found (e, sum)) =>
                if verify then compileFresh (SOME (e, sum), " (verified)")
                else takeCached (e, sum)
            | SOME (UnitStore.FoundBehind (e, sum)) =>
                if verify then compileFresh (SOME (e, sum), " (verified)")
                else takeCached (e, sum)
            | SOME (UnitStore.Missed _) => compileFresh (NONE, "")
            | NONE => compileFresh (NONE, "")
        in
          builtRev := u :: !builtRev;
          u
        end

      val loadedExtModNames : string list ref = ref []

      (* 1. Preload standard ISO libraries & enabled extension runtime libraries *)
      val () =
        if #standalone opts then ()
        else
          case preloadedOpt of
            SOME preList =>
              List.app (fn (uName, modName, iface, isExt) =>
                (depFps := StringMap.insert (!depFps, modName, I.fingerprint iface);
                 priorRef := NONE;
                 say (uName, "stdlib");
                 if isExt then loadedExtModNames := modName :: !loadedExtModNames else ()))
                preList
          | NONE =>
          let
            val isoModCfg : M.config = {
              mode = M.Iso13211_2,
              parserState = PlParser.strictIsoState,
              libraryPaths = [pathJoin (shareDir, "iso")],
              loadFile = loadAndRecord
            }
            val extModCfg : M.config = {
              mode = M.Quintus,
              parserState = PlParser.swiState,
              libraryPaths = [pathJoin (shareDir, "ext"), pathJoin (shareDir, "iso")],
              loadFile = loadAndRecord
            }

            fun preloadFile (unitName : string, modName : string, relPath : string,
                             cfg : M.config, isExt : bool) : unit =
              let val fullPath = pathJoin (shareDir, relPath) in
                if not (fileExists fullPath) then ()
                else
                  let
                    val h = hashOfFile fullPath
                    val _ =
                      buildOrLoadUnit {
                        unitName = unitName,
                        modName = modName,
                        sourceHashes = [(unitName, h)],
                        deps = [],
                        compileFn = fn () =>
                          let
                            val src = readFile fullPath
                            val mExt = if isExt then M.allExtFlags else M.strictIsoExtFlags
                            val res = M.resolveSourceWith (cfg, mExt, fullPath, src)
                            val rm =
                              case M.findModule (res, modName) of
                                SOME m => m
                              | NONE =>
                                  case #modules res of
                                    m :: _ => m
                                  | [] => raise Error ("library file " ^ fullPath ^ " produced no module")
                            val (wam, defPis) = compileOneModule (opts, cfg, rm, not isExt, isExt)
                          in
                            (#iface rm, wam, defPis)
                          end
                      }
                  in
                    if isExt then loadedExtModNames := modName :: !loadedExtModNames else ()
                  end
              end

            val () = preloadFile ("iso/boot", "user", "iso/boot.pl", isoModCfg, false)
            val () = preloadFile ("iso/iso_modules", "user", "iso/iso_modules.pl", isoModCfg, false)
            val () =
              if O.needsAttvar opts then
                (preloadFile ("ext/attvar", "attvar", "ext/attvar.pl", extModCfg, true);
                 preloadFile ("ext/coroutining", "coroutining", "ext/coroutining.pl", extModCfg, true))
              else ()
            val () =
              if O.hasExt (opts, "tabling") then
                preloadFile ("ext/tabling", "tabling", "ext/tabling.pl", extModCfg, true)
              else ()
            val () =
              if O.hasExt (opts, "chr") then
                preloadFile ("ext/chr", "chr", "ext/chr.pl", extModCfg, true)
              else ()
            val () =
              if O.hasExt (opts, "swi-strings") orelse O.hasExt (opts, "swi-dicts")
                 orelse O.hasExt (opts, "rationals") then
                preloadFile ("ext/swi", "swi", "ext/swi.pl", extModCfg, true)
              else ()
          in
            ()
          end

      (* 2. Resolve user input file(s) and compile each resolved module as a unit *)
      val userLibPaths =
        if #moduleMode opts = M.Quintus orelse not (#strictIso opts) then
          [pathJoin (shareDir, "ext"), pathJoin (shareDir, "iso")]
        else [pathJoin (shareDir, "iso")]

      val userModCfg : M.config = {
        mode = #moduleMode opts,
        parserState = O.parserState opts,
        libraryPaths = userLibPaths,
        loadFile = loadAndRecord
      }

      val userModExtFlags : M.ext_flags = {
        allowTabling = O.hasExt (opts, "tabling"),
        allowChr = O.hasExt (opts, "chr")
      }

      val resolvedList =
        List.map (fn f =>
          let
            val src = readFile f
            val () = fileHashes := StringMap.insert (!fileHashes, f, Pickle.hash src)
          in
            M.resolveSourceWith (userModCfg, userModExtFlags, f, src)
          end) files

      val userResolved =
        case resolvedList of
          [] =>
            {mode = #moduleMode opts,
             entryModule = "user",
             modules = [],
             allClauses = [],
             initGoals = []}
        | _ => mergeResolvedPrograms resolvedList

      val entryModule = #entryModule userResolved
      val (entryOps, entryImports) =
        case M.findModule (userResolved, entryModule) of
          SOME rm => (#ops rm, #imports rm)
        | NONE => (#ops (O.parserState opts), [])
      val modImports : (string * M.import_spec list) list =
        List.map (fn (rm : M.resolved_module) => (#name rm, #imports rm)) (#modules userResolved)

      val extPrefix = pathJoin (shareDir, "ext")
      val isoPrefix = pathJoin (shareDir, "iso")

      fun unitNameForModule (rm : M.resolved_module) : string * bool =
        let val f = #file rm in
          if String.isPrefix extPrefix f then ("ext/" ^ #name rm, true)
          else if String.isPrefix isoPrefix f then ("iso/" ^ #name rm, false)
          else ("mod:" ^ #name rm, false)
        end

      fun ofLibrary (p : string) : bool = String.isPrefix extPrefix p orelse String.isPrefix isoPrefix p

      (* What the program's files read that is no module's own file: a file
         that one includes or loads, or a second one of the same module. Which
         module took it in is not known here, so it is in the key of each. *)
      val takenIn : (string * string) list =
        List.mapPartial
          (fn (p, h) =>
            if ofLibrary p orelse List.exists (fn (rm : M.resolved_module) => #file rm = p) (#modules userResolved)
            then NONE
            else SOME (OS.Path.file p, h))
          (StringMap.toList (!fileHashes))

      fun sourceHashesForModule (rm : M.resolved_module) : (string * string) list =
        let
          val f = #file rm
          fun all () = List.map (fn p => (OS.Path.file p, hashOfFile p)) files
        in
          (if f = "" then all ()
           else
             case StringMap.find (!fileHashes, f) of
               SOME h => [(#name rm, h)]
             | NONE => if fileExists f then [(#name rm, hashOfFile f)] else all ())
          @ (if ofLibrary f then [] else takenIn)
        end

      val sortedUserMods = topoSortModules (#modules userResolved)

      val () =
        List.app
          (fn (rm : M.resolved_module) =>
            if #name rm <> "user" andalso strMember (#name rm, !loadedExtModNames) then
              ()
            else
              let
                val (uName, isExtLib) = unitNameForModule rm
                val sHashes = sourceHashesForModule rm
                val _ =
                  buildOrLoadUnit {
                    unitName = uName,
                    modName = #name rm,
                    sourceHashes = sHashes,
                    deps = #dependencies (#iface rm),
                    compileFn = fn () =>
                      let val (wam, defPis) = compileOneModule (opts, userModCfg, rm, false, isExtLib) in
                        (#iface rm, wam, defPis)
                      end
                  }
              in
                ()
              end)
          sortedUserMods
    in
      {units = List.rev (!builtRev),
       entryModule = entryModule,
       entryOps = entryOps,
       entryImports = entryImports,
       modImports = modImports,
       storeDir = storeDirOpt,
       readLayers = readLayers}
    end

  fun buildUnits (opts : O.options, progName : string, files : string list) =
    buildUnitsWithPreload (opts, progName, files, NONE)

  (* ---- WAM remapping, linking, meta-call synthesis, and query driver ---- *)

  fun remapInstr (atomMap : int vector, funMap : int vector,
                  renamePi : W.pi -> W.pi, ins : W.instr) : W.instr =
    let
      fun a id = Vector.sub (atomMap, id)
      fun f id = Vector.sub (funMap, id)
    in
      case ins of
        W.GetAtom (aid, r) => W.GetAtom (a aid, r)
      | W.GetStr (fid, ar, r, rs) => W.GetStr (f fid, ar, r, rs)
      | W.PutAtom (r, aid) => W.PutAtom (r, a aid)
      | W.PutStr (r, fid, rs) => W.PutStr (r, f fid, rs)
      | W.PutDict (dst, tg, kvs) => W.PutDict (dst, tg, List.map (fn (k, r) => (a k, r)) kvs)
      | W.SwitchOnConst {arg, atoms, ints, default} =>
          W.SwitchOnConst {
            arg = arg,
            atoms = List.map (fn (aid, l) => (a aid, l)) atoms,
            ints = ints,
            default = default
          }
      | W.SwitchOnStruct {arg, table, default} =>
          W.SwitchOnStruct {
            arg = arg,
            table = List.map (fn (fid, l) => (f fid, l)) table,
            default = default
          }
      | W.Call (pi, rs, l) => W.Call (renamePi pi, rs, l)
      | W.Execute (pi, rs) => W.Execute (renamePi pi, rs)
      | W.DirectCall (pi, rs, dst) => W.DirectCall (renamePi pi, rs, dst)
      | other => other
    end

  fun remapProc (atomMap : int vector, funMap : int vector,
                 renamePi : W.pi -> W.pi, p : W.proc) : W.proc =
    {pi = renamePi (#pi p),
     det = #det p,
     shift_free = #shift_free p,
     dynamic = #dynamic p,
     arity = #arity p,
     nregs = #nregs p,
     entry = #entry p,
     blocks = List.map (fn b => {label = #label b,
                                 instrs = List.map (fn ins => remapInstr (atomMap, funMap, renamePi, ins)) (#instrs b)})
                       (#blocks p)}

  (* Build a fresh-register/block helper for constructing WAM procedures. *)
  type proc_build = {
    pi : W.pi,
    arity : int,
    nextReg : int ref,
    nextLbl : int ref,
    blocksRev : W.block list ref
  }

  fun newBuild (pi : W.pi) : proc_build =
    {pi = pi, arity = #arity pi, nextReg = ref (#arity pi), nextLbl = ref 0, blocksRev = ref []}

  fun bReg (pb : proc_build) : int =
    let val r = !(#nextReg pb) in #nextReg pb := r + 1; r end

  fun bLbl (pb : proc_build) : int =
    let val l = !(#nextLbl pb) in #nextLbl pb := l + 1; l end

  fun bAddBlock (pb : proc_build, lbl : int, instrs : W.instr list) : unit =
    #blocksRev pb := {label = lbl, instrs = instrs} :: !(#blocksRev pb)

  fun bFinish (pb : proc_build, entry : int, det : W.det, shiftFree : bool, dyn : bool) : W.proc =
    {pi = #pi pb,
     det = det,
     shift_free = shiftFree,
     dynamic = dyn,
     arity = #arity pb,
     nregs = !(#nextReg pb),
     entry = entry,
     blocks = List.rev (!(#blocksRev pb))}

  (* Combine two procedures sharing the same PI (e.g., multifile predicates) via Try/Trust. *)
  fun combineDuplicateProcs (p1 : W.proc, p2 : W.proc) : W.proc =
    let
      val maxLabel1 =
        List.foldl (fn (b : W.block, m) => if #label b > m then #label b else m) 0 (#blocks p1)
      val off = maxLabel1 + 1
      fun shiftLbl l = l + off
      fun shiftInstr ins =
        case ins of
          W.SwitchOnTerm {arg, l_var, l_atom, l_int, l_float, l_list, l_str, l_other} =>
            W.SwitchOnTerm {
              arg = arg,
              l_var = Option.map shiftLbl l_var,
              l_atom = Option.map shiftLbl l_atom,
              l_int = Option.map shiftLbl l_int,
              l_float = Option.map shiftLbl l_float,
              l_list = Option.map shiftLbl l_list,
              l_str = Option.map shiftLbl l_str,
              l_other = Option.map shiftLbl l_other
            }
        | W.SwitchOnConst {arg, atoms, ints, default} =>
            W.SwitchOnConst {
              arg = arg,
              atoms = List.map (fn (k, l) => (k, shiftLbl l)) atoms,
              ints = List.map (fn (k, l) => (k, shiftLbl l)) ints,
              default = Option.map shiftLbl default
            }
        | W.SwitchOnStruct {arg, table, default} =>
            W.SwitchOnStruct {
              arg = arg,
              table = List.map (fn (k, l) => (k, shiftLbl l)) table,
              default = Option.map shiftLbl default
            }
        | W.Try (a, b) => W.Try (shiftLbl a, shiftLbl b)
        | W.Retry (a, b) => W.Retry (shiftLbl a, shiftLbl b)
        | W.Trust a => W.Trust (shiftLbl a)
        | W.Jump a => W.Jump (shiftLbl a)
        | W.Call (pi, rs, l) => W.Call (pi, rs, shiftLbl l)
        | W.Catch (b, r, h) => W.Catch (shiftLbl b, r, shiftLbl h)
        | W.Reset (b, r1, r2, a) => W.Reset (shiftLbl b, r1, r2, shiftLbl a)
        | W.BranchBool (r, lt, lf) => W.BranchBool (r, shiftLbl lt, shiftLbl lf)
        | other => other
      val blocks2 =
        List.map (fn b : W.block => {label = shiftLbl (#label b), instrs = List.map shiftInstr (#instrs b)})
                 (#blocks p2)
      val maxLabel2 =
        List.foldl (fn (b : W.block, m) => if #label b > m then #label b else m) off blocks2
      val lEntry = maxLabel2 + 1
      val lTrust = maxLabel2 + 2
      val entryBlk : W.block = {label = lEntry, instrs = [W.Try (#entry p1, lTrust)]}
      val trustBlk : W.block = {label = lTrust, instrs = [W.Trust (shiftLbl (#entry p2))]}
    in
      {pi = #pi p1,
       det = W.Nondet,
       shift_free = #shift_free p1 andalso #shift_free p2,
       dynamic = #dynamic p1 orelse #dynamic p2,
       arity = #arity p1,
       nregs = Int.max (#nregs p1, #nregs p2),
       entry = lEntry,
       blocks = entryBlk :: trustBlk :: (#blocks p1 @ blocks2)}
    end

  fun makeRepeatProc () : W.proc =
    let val pb = newBuild repeatPi in
      bAddBlock (pb, 0, [W.Try (1, 2)]);
      bAddBlock (pb, 1, [W.Proceed]);
      bAddBlock (pb, 2, [W.Execute (repeatPi, [])]);
      bFinish (pb, 0, W.Multi, true, false)
    end

  (* Extension-module predicate allowlist (gates individual sub-extensions
     bundled inside `share/rprolog/ext/swi.pl` and other `autoExtMods`). *)
  val autoExtMods : string list = ["attvar", "coroutining", "tabling", "chr", "swi", "dcg"]

  fun swiExportAllowed (opts : O.options, nm : string, ar : int) : bool =
    case (nm, ar) of
      ("string_concat", 3) => O.hasExt (opts, "swi-strings")
    | ("sub_string", 5) => O.hasExt (opts, "swi-strings")
    | ("term_string", 2) => O.hasExt (opts, "swi-strings")
    | ("atomics_to_string", 2) => O.hasExt (opts, "swi-strings")
    | ("atomics_to_string", 3) => O.hasExt (opts, "swi-strings")
    | ("text_to_string", 2) => O.hasExt (opts, "swi-strings")
    | ("is_dict", 1) => O.hasExt (opts, "swi-dicts")
    | ("get_dict", 3) => O.hasExt (opts, "swi-dicts")
    | ("select_dict", 2) => O.hasExt (opts, "swi-dicts")
    | ("dict_keys", 2) => O.hasExt (opts, "swi-dicts")
    | (">:<", 2) => O.hasExt (opts, "swi-dicts")
    | (":<", 2) => O.hasExt (opts, "swi-dicts")
    | ("$dict_eval", 3) => O.hasExt (opts, "swi-dicts")
    | ("rational", 3) => O.hasExt (opts, "rationals")
    | ("divmod", 4) => O.hasExt (opts, "rationals")
    | _ =>
        O.hasExt (opts, "swi-strings")
        orelse O.hasExt (opts, "swi-dicts")
        orelse O.hasExt (opts, "rationals")

  fun extModAllowed (opts : O.options, modName : string, nm : string, ar : int) : bool =
    if #strictIso opts then false
    else if modName = "swi" then swiExportAllowed (opts, nm, ar)
    else if modName = "attvar" orelse modName = "coroutining" then O.needsAttvar opts
    else if modName = "tabling" then O.hasExt (opts, "tabling")
    else if modName = "chr" then O.hasExt (opts, "chr")
    else if modName = "dcg" then true
    else false

  (* Synthesize unified `system:$meta_call/1`, `system:$meta_call_opaque/2`,
     `system:$meta_call_cut/3`, optional ISO 13211-2 exported-only
     `system:$meta_call_exp_opaque/2` & `system:$meta_call_exp_cut/3`, and
     `user:$call_compiled/2` covering ALL real procedures, imports, re-exports,
     boot ISO libraries, enabled extensions, and enabled direct builtins. *)
  fun synthesizeUnifiedMetaCall
      (opts : O.options,
       atoms : PlTerm.atom_table, functors : PlTerm.functor_table,
       entryModule : string,
       units : built_unit list,
       modImports : (string * M.import_spec list) list,
       realProcs : W.proc list,
       hasBootCallDynamic : bool,
       includeCallCompiled : bool) : W.proc list =
    let
      fun iAtom s = PlTerm.internAtom (atoms, s)
      fun iFun (nm, ar) = PlTerm.internFunctor (functors, iAtom nm, ar)

      val allowDelimited = O.hasExt (opts, "delimited")
      val allowAttvar = O.needsAttvar opts
      val allowSwiStrings = O.hasExt (opts, "swi-strings")
      val allowSwiDicts = O.hasExt (opts, "swi-dicts")
      val allowRationals = O.hasExt (opts, "rationals")
      val strictIso = #strictIso opts
      val isIsoMod = (#moduleMode opts = M.Iso13211_2)
      val unknown = #unknown opts
      val standalone = #standalone opts

      val realPiSet : unit StringMap.map =
        List.foldl (fn (p : W.proc, m) => StringMap.insert (m, piKey (#pi p), ()))
                   StringMap.empty realProcs
      fun hasReal (pi : W.pi) : bool = Option.isSome (StringMap.find (realPiSet, piKey pi))

      fun isCallable (p : W.proc) : bool =
        let val nm = #name (#pi p) in
          not (String.isPrefix "$u" nm)
          andalso not (String.isPrefix "$rprolog_" nm)
          andalso not (isPrivateHelperName nm)
          andalso not (isSystemMetaPi (#pi p))
          andalso not (W.piEq (#pi p, repeatPi))
          andalso not (W.piEq (#pi p, callCompiled2Pi))
        end

      val callable = List.filter isCallable realProcs

      val modules =
        let
          fun addMod (m, acc) = if strMember (m, acc) then acc else m :: acc
          val ms0 = ["user"]
          val ms1 = List.foldl (fn (p : W.proc, acc) => addMod (#module (#pi p), acc)) ms0 callable
          val ms2 = List.foldl (fn (u : built_unit, acc) => addMod (#moduleName u, acc)) ms1 units
          val ms3 = List.foldl (fn ((m, _), acc) => addMod (m, acc)) ms2 modImports
        in
          sortBy String.compare ms3
        end

      (* ISO stdlib predicates from `iso/boot` and `iso/iso_modules` visible in all modules *)
      val bootIsoEntries : (string * int * W.pi) list =
        let
          val acc : (string * int * W.pi) list ref = ref []
          fun addIf (pi : W.pi) =
            let val nm = #name pi val ar = #arity pi in
              if #module pi = "user"
                 andalso not (String.isPrefix "$" nm)
                 andalso hasReal pi
                 andalso not ((nm = "call" andalso ar = 1)
                              orelse (nm = "once" andalso ar = 1)
                              orelse (nm = "\\+" andalso ar = 1)
                              orelse (nm = "repeat" andalso ar = 0)
                              orelse (nm = "false" andalso ar = 0))
                 andalso not (List.exists (fn (n0, a0, _) => n0 = nm andalso a0 = ar) (!acc))
              then acc := (nm, ar, pi) :: !acc
              else ()
            end
        in
          List.app (fn (u : built_unit) =>
            if #name u = "iso/boot" orelse #name u = "iso/iso_modules" then
              List.app addIf (#definedPis u)
            else ()) units;
          List.rev (!acc)
        end

      (* Auto-exposed extension predicates from preloaded `autoExtMods` *)
      val extAutoEntries : (string * int * W.pi) list =
        if strictIso then []
        else
          let
            val acc : (string * int * W.pi) list ref = ref []
            fun addIf (nm, ar, targetPi : W.pi) =
              if hasReal targetPi
                 andalso not (List.exists (fn (n0, a0, _) => n0 = nm andalso a0 = ar) (!acc))
              then acc := (nm, ar, targetPi) :: !acc
              else ()
          in
            List.app (fn (u : built_unit) =>
              if strMember (#moduleName u, autoExtMods) then
                List.app (fn (p : M.pi, orig : M.qual_pi) =>
                  let
                    val isModuleHook =
                      (#name p = "attribute_goals" andalso #arity p = 3)
                      orelse (#name p = "project_attributes" andalso #arity p = 2)
                      orelse (#name p = "attr_unify_hook" andalso #arity p = 2)
                  in
                    if not isModuleHook andalso extModAllowed (opts, #moduleName u, #name p, #arity p) then
                      addIf (#name p, #arity p,
                             {module = #module orig, name = #name orig, arity = #arity orig})
                    else ()
                  end) (#exportedPreds (#iface u))
              else ()) units;
            List.rev (!acc)
          end

      fun exportsOfMod (m : string) : (string * int * W.pi) list =
        let
          val acc : (string * int * W.pi) list ref = ref []
          fun addIf (nm, ar, targetPi : W.pi) =
            if hasReal targetPi
               andalso not (List.exists (fn (n0, a0, _) => n0 = nm andalso a0 = ar) (!acc))
            then acc := (nm, ar, targetPi) :: !acc
            else ()
        in
          List.app (fn (u : built_unit) =>
            if #moduleName u = m then
              List.app (fn (p : M.pi, orig : M.qual_pi) =>
                addIf (#name p, #arity p,
                       {module = #module orig, name = #name orig, arity = #arity orig}))
                (#exportedPreds (#iface u))
            else ()) units;
          List.rev (!acc)
        end

      fun importsOfMod (m : string) : (string * int * W.pi) list =
        let
          val acc : (string * int * W.pi) list ref = ref []
          fun addIf (nm, ar, targetPi : W.pi) =
            if hasReal targetPi
               andalso not (List.exists (fn (n0, a0, _) => n0 = nm andalso a0 = ar) (!acc))
            then acc := (nm, ar, targetPi) :: !acc
            else ()
        in
          List.app (fn (m0, imps) =>
            if m0 = m then
              List.app (fn M.ImportPred ip =>
                             let val orig = #origin ip in
                               addIf (#localName ip, #arity ip,
                                      {module = #module orig, name = #name orig, arity = #arity orig})
                             end
                         | M.ImportOp _ => ()) imps
            else ()) modImports;
          List.rev (!acc)
        end

      (* Build a 3-arg cut-aware meta-call dispatcher (`$meta_call_cut/3` or
         ISO 13211-2 exported-only `$meta_call_exp_cut/3`). *)
      fun buildCutDispatcher (selfPi : W.pi, opaquePi : W.pi, isExportedOnly : bool) : W.proc =
        let
          val pb = newBuild selfPi
          val lModEntry = bLbl pb

          val lVarErr = bLbl pb
          val lTypeErr = bLbl pb
          val lOther = bLbl pb
          val lDefault = bLbl pb
          val lPermErr = bLbl pb

          (* Shared error & continuation blocks *)
          val () =
            let
              val rInst = bReg pb
              val rCtx = bReg pb
              val rErr = bReg pb
            in
              bAddBlock (pb, lVarErr, [
                W.PutAtom (rInst, iAtom "instantiation_error"),
                W.PutAtom (rCtx, iAtom "call"),
                W.PutStr (rErr, iFun ("error", 2), [rInst, rCtx]),
                W.Throw rErr
              ])
            end

          val () =
            let
              val rCal = bReg pb
              val rInner = bReg pb
              val rCtx = bReg pb
              val rErr = bReg pb
            in
              bAddBlock (pb, lTypeErr, [
                W.PutAtom (rCal, iAtom "callable"),
                W.PutStr (rInner, iFun ("type_error", 2), [rCal, 1]),
                W.PutAtom (rCtx, iAtom "call"),
                W.PutStr (rErr, iFun ("error", 2), [rInner, rCtx]),
                W.Throw rErr
              ])
            end

          val () =
            if allowDelimited then
              bAddBlock (pb, lOther, [
                W.Builtin ("call_continuation", [1], NONE),
                W.Proceed
              ])
            else
              bAddBlock (pb, lOther, [W.Jump lTypeErr])

          val () =
            if standalone then
              let
                val rPQual = bReg pb
                val rPAcc = bReg pb
                val rPPriv = bReg pb
                val rPInner = bReg pb
                val rPCtx = bReg pb
                val rPErr = bReg pb
              in
                bAddBlock (pb, lPermErr, [
                  W.PutStr (rPQual, iFun (":", 2), [0, 1]),
                  W.PutAtom (rPAcc, iAtom "access"),
                  W.PutAtom (rPPriv, iAtom "private_procedure"),
                  W.PutStr (rPInner, iFun ("permission_error", 3), [rPAcc, rPPriv, rPQual]),
                  W.PutAtom (rPCtx, iAtom "call"),
                  W.PutStr (rPErr, iFun ("error", 2), [rPInner, rPCtx]),
                  W.Throw rPErr
                ])
              end
            else
              let
                val rPName = bReg pb
                val rPAr = bReg pb
                val rPSlash = bReg pb
                val rPQual = bReg pb
                val rPAcc = bReg pb
                val rPPriv = bReg pb
                val rPInner = bReg pb
                val rPCtx = bReg pb
                val rPErr = bReg pb
              in
                bAddBlock (pb, lPermErr, [
                  W.PutVar rPName,
                  W.PutVar rPAr,
                  W.Builtin ("functor", [1, rPName, rPAr], NONE),
                  W.PutStr (rPSlash, iFun ("/", 2), [rPName, rPAr]),
                  W.PutStr (rPQual, iFun (":", 2), [0, rPSlash]),
                  W.PutAtom (rPAcc, iAtom "access"),
                  W.PutAtom (rPPriv, iAtom "private_procedure"),
                  W.PutStr (rPInner, iFun ("permission_error", 3), [rPAcc, rPPriv, rPQual]),
                  W.PutAtom (rPCtx, iAtom "call"),
                  W.PutStr (rPErr, iFun ("error", 2), [rPInner, rPCtx]),
                  W.Throw rPErr
                ])
              end

          (* Default undefined/dynamic-at-runtime dispatch *)
          val () =
            if standalone then
              case unknown of
                C.UnknownFail => bAddBlock (pb, lDefault, [W.Fail])
              | C.UnknownError =>
                  let
                    val rProc = bReg pb
                    val rInner = bReg pb
                    val rCtx = bReg pb
                    val rErr = bReg pb
                  in
                    bAddBlock (pb, lDefault, [
                      W.PutAtom (rProc, iAtom "procedure"),
                      W.PutStr (rInner, iFun ("existence_error", 2), [rProc, 1]),
                      W.PutAtom (rCtx, iAtom "call"),
                      W.PutStr (rErr, iFun ("error", 2), [rInner, rCtx]),
                      W.Throw rErr
                    ])
                  end
            else
              let
                val rName = bReg pb
                val rArity = bReg pb
                val rSlash = bReg pb
                val rQualPi = bReg pb
                val lCheckUnk = bLbl pb

                val () =
                  if hasBootCallDynamic andalso not isExportedOnly then
                    let
                      val rProps = bReg pb
                      val rCur = bReg pb
                      val rHd = bReg pb
                      val rTl = bReg pb
                      val lDynLoop = bLbl pb
                      val lDynCons = bLbl pb
                      val lDynNext = bLbl pb
                      val lRunDyn = bLbl pb
                    in
                      bAddBlock (pb, lDefault, [
                        W.PutVar rName,
                        W.PutVar rArity,
                        W.Builtin ("functor", [1, rName, rArity], NONE),
                        W.PutStr (rSlash, iFun ("/", 2), [rName, rArity]),
                        W.PutStr (rQualPi, iFun (":", 2), [0, rSlash]),
                        W.PutVar rProps,
                        W.Builtin ("$db_predicate_properties", [rQualPi, rProps], NONE),
                        W.GetVar (rCur, rProps),
                        W.Jump lDynLoop
                      ]);
                      bAddBlock (pb, lDynLoop, [
                        W.SwitchOnTerm {
                          arg = rCur,
                          l_var = SOME lCheckUnk,
                          l_atom = SOME lCheckUnk,
                          l_int = SOME lCheckUnk,
                          l_float = SOME lCheckUnk,
                          l_list = SOME lDynCons,
                          l_str = SOME lCheckUnk,
                          l_other = SOME lCheckUnk
                        }
                      ]);
                      bAddBlock (pb, lDynCons, [
                        W.GetList (rCur, rHd, rTl),
                        W.SwitchOnConst {
                          arg = rHd,
                          atoms = [(iAtom "dynamic", lRunDyn)],
                          ints = [],
                          default = SOME lDynNext
                        }
                      ]);
                      bAddBlock (pb, lDynNext, [
                        W.GetVar (rCur, rTl),
                        W.Jump lDynLoop
                      ]);
                      bAddBlock (pb, lRunDyn, [
                        W.Execute (callDynamic2Pi, [0, 1])
                      ])
                    end
                  else
                    bAddBlock (pb, lDefault, [
                      W.PutVar rName,
                      W.PutVar rArity,
                      W.Builtin ("functor", [1, rName, rArity], NONE),
                      W.PutStr (rSlash, iFun ("/", 2), [rName, rArity]),
                      W.PutStr (rQualPi, iFun (":", 2), [0, rSlash]),
                      W.Jump lCheckUnk
                    ])
              in
                case unknown of
                  C.UnknownFail => bAddBlock (pb, lCheckUnk, [W.Fail])
                | C.UnknownError =>
                    let
                      val rFlagNm = bReg pb
                      val rFlagVal = bReg pb
                      val lUnkFail = bLbl pb
                      val lUnkErr = bLbl pb
                      val lThrowUser = bLbl pb
                      val lThrowQual = bLbl pb
                      val rProc1 = bReg pb
                      val rIn1 = bReg pb
                      val rCtx1 = bReg pb
                      val rErr1 = bReg pb
                      val rProc2 = bReg pb
                      val rIn2 = bReg pb
                      val rCtx2 = bReg pb
                      val rErr2 = bReg pb
                    in
                      bAddBlock (pb, lCheckUnk, [
                        W.PutAtom (rFlagNm, iAtom "unknown"),
                        W.PutVar rFlagVal,
                        W.Builtin ("current_prolog_flag", [rFlagNm, rFlagVal], NONE),
                        W.SwitchOnConst {
                          arg = rFlagVal,
                          atoms = [(iAtom "fail", lUnkFail),
                                   (iAtom "warning", lUnkFail)],
                          ints = [],
                          default = SOME lUnkErr
                        }
                      ]);
                      bAddBlock (pb, lUnkFail, [W.Fail]);
                      bAddBlock (pb, lUnkErr, [
                        W.SwitchOnConst {
                          arg = 0,
                          atoms = [(iAtom "user", lThrowUser)],
                          ints = [],
                          default = SOME lThrowQual
                        }
                      ]);
                      bAddBlock (pb, lThrowUser, [
                        W.PutAtom (rProc1, iAtom "procedure"),
                        W.PutStr (rIn1, iFun ("existence_error", 2), [rProc1, rSlash]),
                        W.PutAtom (rCtx1, iAtom "call"),
                        W.PutStr (rErr1, iFun ("error", 2), [rIn1, rCtx1]),
                        W.Throw rErr1
                      ]);
                      bAddBlock (pb, lThrowQual, [
                        W.PutAtom (rProc2, iAtom "procedure"),
                        W.PutStr (rIn2, iFun ("existence_error", 2), [rProc2, rQualPi]),
                        W.PutAtom (rCtx2, iAtom "call"),
                        W.PutStr (rErr2, iFun ("error", 2), [rIn2, rCtx2]),
                        W.Throw rErr2
                      ])
                    end
              end

          (* Shared 0-arity control-construct arms *)
          val lTrue = bLbl pb
          val lCut = bLbl pb
          val lFail = bLbl pb
          val lRep = bLbl pb
          val () =
            (bAddBlock (pb, lTrue, [W.Proceed]);
             bAddBlock (pb, lCut, [W.Cut 2, W.Proceed]);
             bAddBlock (pb, lFail, [W.Fail]);
             bAddBlock (pb, lRep, [W.Execute (repeatPi, [])]))

          (* Shared 0-arity direct ISO builtin arms *)
          val sharedZeroBuiltins : (int * int) list =
            let
              val zeroNames =
                if standalone then ["nl"]
                else ["halt", "nl", "flush_output", "at_end_of_stream"]
            in
              List.map (fn nm =>
                let val l = bLbl pb in
                  bAddBlock (pb, l, [W.Builtin (nm, [], NONE), W.Proceed]);
                  (iAtom nm, l)
                end) zeroNames
            end

          (* Shared compound control-construct arms (highest precedence) *)
          val controlStrArms : (int * int) list =
            let
              val acc : (int * int) list ref = ref []
              fun add (nm, ar, lbl) = acc := (iFun (nm, ar), lbl) :: !acc

              (* ,/2 *)
              val lConj = bLbl pb
              val lConj2 = bLbl pb
              val rA = bReg pb
              val rB = bReg pb
              val () =
                (bAddBlock (pb, lConj, [W.GetStr (iFun (",", 2), 2, 1, [rA, rB]),
                                        W.Call (selfPi, [0, rA, 2], lConj2)]);
                 bAddBlock (pb, lConj2, [W.Execute (selfPi, [0, rB, 2])]);
                 add (",", 2, lConj))

              (* ;/2 *)
              val lDisj = bLbl pb
              val lTryIte = bLbl pb
              val lIteTry = bLbl pb
              val lIteC = bLbl pb
              val lIteCommit = bLbl pb
              val lIteE = bLbl pb
              val lPlainOr = bLbl pb
              val lOrA = bLbl pb
              val lOrB = bLbl pb
              val rDA = bReg pb
              val rDB = bReg pb
              val rIC = bReg pb
              val rIT = bReg pb
              val () =
                (bAddBlock (pb, lDisj, [W.GetStr (iFun (";", 2), 2, 1, [rDA, rDB]), W.Try (lTryIte, lPlainOr)]);
                 bAddBlock (pb, lTryIte, [W.GetStr (iFun ("->", 2), 2, rDA, [rIC, rIT]), W.NeckCut, W.Jump lIteTry]);
                 bAddBlock (pb, lIteTry, [W.Try (lIteC, lIteE)]);
                 bAddBlock (pb, lIteC, [W.Call (opaquePi, [0, rIC], lIteCommit)]);
                 bAddBlock (pb, lIteCommit, [W.NeckCut, W.Execute (selfPi, [0, rIT, 2])]);
                 bAddBlock (pb, lIteE, [W.Execute (selfPi, [0, rDB, 2])]);
                 bAddBlock (pb, lPlainOr, [W.Try (lOrA, lOrB)]);
                 bAddBlock (pb, lOrA, [W.Execute (selfPi, [0, rDA, 2])]);
                 bAddBlock (pb, lOrB, [W.Execute (selfPi, [0, rDB, 2])]);
                 add (";", 2, lDisj))

              (* ->/2 *)
              val lArr = bLbl pb
              val lArrC = bLbl pb
              val lArrCommit = bLbl pb
              val lArrFail = bLbl pb
              val rAC = bReg pb
              val rAT = bReg pb
              val () =
                (bAddBlock (pb, lArr, [W.GetStr (iFun ("->", 2), 2, 1, [rAC, rAT]), W.Try (lArrC, lArrFail)]);
                 bAddBlock (pb, lArrC, [W.Call (opaquePi, [0, rAC], lArrCommit)]);
                 bAddBlock (pb, lArrCommit, [W.NeckCut, W.Execute (selfPi, [0, rAT, 2])]);
                 bAddBlock (pb, lArrFail, [W.Fail]);
                 add ("->", 2, lArr))

              (* \+/1 *)
              val lNot = bLbl pb
              val lNotG = bLbl pb
              val lNotCutFail = bLbl pb
              val lNotTrue = bLbl pb
              val rNG = bReg pb
              val () =
                (bAddBlock (pb, lNot, [W.GetStr (iFun ("\\+", 1), 1, 1, [rNG]), W.Try (lNotG, lNotTrue)]);
                 bAddBlock (pb, lNotG, [W.Call (opaquePi, [0, rNG], lNotCutFail)]);
                 bAddBlock (pb, lNotCutFail, [W.NeckCut, W.Fail]);
                 bAddBlock (pb, lNotTrue, [W.Proceed]);
                 add ("\\+", 1, lNot))

              (* once/1 *)
              val lOnce = bLbl pb
              val lOnceG = bLbl pb
              val lOnceCommit = bLbl pb
              val lOnceFail = bLbl pb
              val rOG = bReg pb
              val () =
                (bAddBlock (pb, lOnce, [W.GetStr (iFun ("once", 1), 1, 1, [rOG]), W.Try (lOnceG, lOnceFail)]);
                 bAddBlock (pb, lOnceG, [W.Call (opaquePi, [0, rOG], lOnceCommit)]);
                 bAddBlock (pb, lOnceCommit, [W.NeckCut, W.Proceed]);
                 bAddBlock (pb, lOnceFail, [W.Fail]);
                 add ("once", 1, lOnce))

              (* call/1 *)
              val lCall1 = bLbl pb
              val rCG = bReg pb
              val () =
                (bAddBlock (pb, lCall1, [W.GetStr (iFun ("call", 1), 1, 1, [rCG]),
                                         W.Execute (opaquePi, [0, rCG])]);
                 add ("call", 1, lCall1))

              (* =/2, \=/2 *)
              val lEq = bLbl pb
              val rE1 = bReg pb
              val rE2 = bReg pb
              val () =
                (bAddBlock (pb, lEq, [W.GetStr (iFun ("=", 2), 2, 1, [rE1, rE2]), W.GetVal (rE1, rE2), W.Proceed]);
                 add ("=", 2, lEq))

              val lNeq = bLbl pb
              val rN1 = bReg pb
              val rN2 = bReg pb
              val () =
                (bAddBlock (pb, lNeq, [W.GetStr (iFun ("\\=", 2), 2, 1, [rN1, rN2]),
                                       W.Builtin ("not_unify", [rN1, rN2], NONE), W.Proceed]);
                 add ("\\=", 2, lNeq))

              (* :/2 -- validates atom module and enforces ISO 13211-2 cross-module encapsulation *)
              val lCol = bLbl pb
              val lColAtom = bLbl pb
              val lColBadMod = bLbl pb
              val rM = bReg pb
              val rInner = bReg pb
              val rAtomTy = bReg pb
              val rBadIn = bReg pb
              val rBadCtx = bReg pb
              val rBadErr = bReg pb
              val () =
                (bAddBlock (pb, lCol, [
                   W.GetStr (iFun (":", 2), 2, 1, [rM, rInner]),
                   W.SwitchOnTerm {
                     arg = rM,
                     l_var = SOME lVarErr,
                     l_atom = SOME lColAtom,
                     l_int = SOME lColBadMod,
                     l_float = SOME lColBadMod,
                     l_list = SOME lColBadMod,
                     l_str = SOME lColBadMod,
                     l_other = SOME lColBadMod
                   }
                 ]);
                 bAddBlock (pb, lColBadMod, [
                   W.PutAtom (rAtomTy, iAtom "atom"),
                   W.PutStr (rBadIn, iFun ("type_error", 2), [rAtomTy, rM]),
                   W.PutAtom (rBadCtx, iAtom "call"),
                   W.PutStr (rBadErr, iFun ("error", 2), [rBadIn, rBadCtx]),
                   W.Throw rBadErr
                 ]);
                 if not isIsoMod then
                   bAddBlock (pb, lColAtom, [W.Execute (metaCallCut3Pi, [rM, rInner, 2])])
                 else if isExportedOnly then
                   bAddBlock (pb, lColAtom, [W.Execute (metaCallExpCut3Pi, [rM, rInner, 2])])
                 else
                   let
                     val rSav = bReg pb
                     val lColSame = bLbl pb
                     val lColDiff = bLbl pb
                   in
                     bAddBlock (pb, lColAtom, [W.GetLevel rSav, W.Try (lColSame, lColDiff)]);
                     bAddBlock (pb, lColSame, [
                       W.Builtin ("term_eq", [0, rM], NONE),
                       W.Cut rSav,
                       W.Execute (metaCallCut3Pi, [rM, rInner, 2])
                     ]);
                     bAddBlock (pb, lColDiff, [
                       W.Execute (metaCallExpCut3Pi, [rM, rInner, 2])
                     ])
                   end;
                 add (":", 2, lCol))

              (* throw/1, catch/3 *)
              val lThr = bLbl pb
              val rTB = bReg pb
              val () =
                (bAddBlock (pb, lThr, [W.GetStr (iFun ("throw", 1), 1, 1, [rTB]), W.Throw rTB]);
                 add ("throw", 1, lThr))

              val lCatch = bLbl pb
              val lCatchBody = bLbl pb
              val lCatchHand = bLbl pb
              val lCatchMatch = bLbl pb
              val lCatchRethrow = bLbl pb
              val rCG0 = bReg pb
              val rCBallPat = bReg pb
              val rCRec = bReg pb
              val rCBall = bReg pb
              val () =
                (bAddBlock (pb, lCatch, [W.GetStr (iFun ("catch", 3), 3, 1, [rCG0, rCBallPat, rCRec]),
                                         W.Catch (lCatchBody, rCBall, lCatchHand)]);
                 bAddBlock (pb, lCatchBody, [W.Execute (opaquePi, [0, rCG0])]);
                 bAddBlock (pb, lCatchHand, [W.Try (lCatchMatch, lCatchRethrow)]);
                 bAddBlock (pb, lCatchMatch, [W.GetVal (rCBall, rCBallPat), W.NeckCut,
                                              W.Execute (opaquePi, [0, rCRec])]);
                 bAddBlock (pb, lCatchRethrow, [W.Throw rCBall]);
                 add ("catch", 3, lCatch))

              (* Delimited control (gated on `--ext=delimited`) *)
              val () =
                if not allowDelimited then ()
                else
                  let
                    val lReset = bLbl pb
                    val lResetBody = bLbl pb
                    val lResetAfter = bLbl pb
                    val rRG0 = bReg pb
                    val rRBallPat = bReg pb
                    val rRContPat = bReg pb
                    val rRBallOut = bReg pb
                    val rRContOut = bReg pb
                    val lSh = bLbl pb
                    val rSB = bReg pb
                    val lCC = bLbl pb
                    val rCC = bReg pb
                  in
                    bAddBlock (pb, lReset, [W.GetStr (iFun ("reset", 3), 3, 1, [rRG0, rRBallPat, rRContPat]),
                                            W.Reset (lResetBody, rRBallOut, rRContOut, lResetAfter)]);
                    bAddBlock (pb, lResetBody, [W.Execute (opaquePi, [0, rRG0])]);
                    bAddBlock (pb, lResetAfter, [W.GetVal (rRBallOut, rRBallPat),
                                                 W.GetVal (rRContOut, rRContPat),
                                                 W.Proceed]);
                    add ("reset", 3, lReset);
                    bAddBlock (pb, lSh, [W.GetStr (iFun ("shift", 1), 1, 1, [rSB]), W.Shift rSB, W.Proceed]);
                    add ("shift", 1, lSh);
                    bAddBlock (pb, lCC, [W.GetStr (iFun ("call_continuation", 1), 1, 1, [rCC]),
                                         W.Builtin ("call_continuation", [rCC], NONE), W.Proceed]);
                    add ("call_continuation", 1, lCC)
                  end
            in
              List.rev (!acc)
            end

          (* Shared direct WAM builtin arms (lower precedence than module/boot/ext procs) *)
          val builtinStrArms : (int * int) list =
            let
              val acc : (int * int) list ref = ref []
              fun add (nm, ar, lbl) = acc := (iFun (nm, ar), lbl) :: !acc

              fun addDirect (plName : string, wName : string, ar : int) =
                let
                  val l = bLbl pb
                  val rs = List.tabulate (ar, fn _ => bReg pb)
                in
                  bAddBlock (pb, l, [
                    W.GetStr (iFun (plName, ar), ar, 1, rs),
                    W.Builtin (wName, rs, NONE),
                    W.Proceed
                  ]);
                  add (plName, ar, l)
                end

              fun addResultLast (plName : string, wName : string, ar : int) =
                let
                  val l = bLbl pb
                  val rs = List.tabulate (ar, fn _ => bReg pb)
                  val initArgs = List.take (rs, ar - 1)
                  val lastArg = List.nth (rs, ar - 1)
                  val rTmp = bReg pb
                in
                  bAddBlock (pb, l, [
                    W.GetStr (iFun (plName, ar), ar, 1, rs),
                    W.Builtin (wName, initArgs, SOME rTmp),
                    W.GetVal (rTmp, lastArg),
                    W.Proceed
                  ]);
                  add (plName, ar, l)
                end

              fun addModClause (plName : string, wName : string) =
                let
                  val l = bLbl pb
                  val rCl = bReg pb
                in
                  bAddBlock (pb, l, [
                    W.GetStr (iFun (plName, 1), 1, 1, [rCl]),
                    W.Builtin (wName, [0, rCl], NONE),
                    W.Proceed
                  ]);
                  add (plName, 1, l)
                end

              val () =
                (List.app addDirect [
                   ("==", "term_eq", 2), ("\\==", "term_neq", 2),
                   ("@<", "term_lt", 2), ("@=<", "term_le", 2), ("@>", "term_gt", 2), ("@>=", "term_ge", 2),
                   ("var", "var", 1), ("nonvar", "nonvar", 1), ("atom", "atom", 1),
                   ("integer", "integer", 1), ("float", "float", 1), ("number", "number", 1),
                   ("atomic", "atomic", 1), ("compound", "compound", 1),
                   ("ground", "ground", 1), ("acyclic_term", "acyclic_term", 1),
                   ("unify_with_occurs_check", "unify_with_occurs_check", 2)
                 ];
                 addResultLast ("copy_term", "copy_term", 2);
                 if allowAttvar then
                   (List.app addDirect [("put_attr", "put_attr", 3), ("del_attr", "del_attr", 2)];
                    addResultLast ("get_attr", "get_attr", 3))
                 else ();
                 if standalone then ()
                 else
                   (List.app addDirect [
                      ("is", "is", 2), ("=:=", "arith_eq", 2), ("=\\=", "arith_neq", 2),
                      ("<", "arith_lt", 2), ("=<", "arith_le", 2), (">", "arith_gt", 2), (">=", "arith_ge", 2),
                      ("callable", "callable", 1),
                      ("functor", "functor", 3), ("arg", "arg", 3), ("=..", "univ", 2),
                      ("compare", "compare", 3), ("sort", "sort", 2), ("keysort", "keysort", 2),
                      ("subsumes_term", "subsumes_term", 2), ("term_variables", "term_variables", 2),
                      ("atom_length", "atom_length", 2), ("atom_concat", "atom_concat", 3),
                      ("sub_atom", "sub_atom", 5), ("atom_chars", "atom_chars", 2),
                      ("atom_codes", "atom_codes", 2), ("char_code", "char_code", 2),
                      ("number_chars", "number_chars", 2), ("number_codes", "number_codes", 2),
                      ("set_prolog_flag", "set_prolog_flag", 2), ("current_prolog_flag", "current_prolog_flag", 2),
                      ("op", "op", 3), ("current_op", "current_op", 3),
                      ("char_conversion", "char_conversion", 2), ("current_char_conversion", "current_char_conversion", 2),
                      ("halt", "halt", 1),
                      ("current_input", "current_input", 1), ("current_output", "current_output", 1),
                      ("set_input", "set_input", 1), ("set_output", "set_output", 1),
                      ("open", "open", 3), ("open", "open", 4),
                      ("close", "close", 1), ("close", "close", 2),
                      ("flush_output", "flush_output", 1), ("at_end_of_stream", "at_end_of_stream", 1),
                      ("set_stream_position", "set_stream_position", 2), ("stream_property", "stream_property", 2),
                      ("get_char", "get_char", 1), ("get_char", "get_char", 2),
                      ("get_code", "get_code", 1), ("get_code", "get_code", 2),
                      ("peek_char", "peek_char", 1), ("peek_char", "peek_char", 2),
                      ("peek_code", "peek_code", 1), ("peek_code", "peek_code", 2),
                      ("put_char", "put_char", 1), ("put_char", "put_char", 2),
                      ("put_code", "put_code", 1), ("put_code", "put_code", 2),
                      ("nl", "nl", 1),
                      ("get_byte", "get_byte", 1), ("get_byte", "get_byte", 2),
                      ("peek_byte", "peek_byte", 1), ("peek_byte", "peek_byte", 2),
                      ("put_byte", "put_byte", 1), ("put_byte", "put_byte", 2),
                      ("read", "read", 1), ("read", "read", 2),
                      ("read_term", "read_term", 2), ("read_term", "read_term", 3),
                      ("write", "write", 1), ("write", "write", 2),
                      ("writeq", "writeq", 1), ("writeq", "writeq", 2),
                      ("write_canonical", "write_canonical", 1), ("write_canonical", "write_canonical", 2),
                      ("write_term", "write_term", 2), ("write_term", "write_term", 3),
                      ("retract", "retract", 1), ("retractall", "retractall", 1), ("abolish", "abolish", 1)
                    ];
                    addModClause ("asserta", "asserta");
                    addModClause ("assertz", "assertz");
                    if not strictIso then
                      List.app addDirect [("=@=", "variant", 2), ("\\=@=", "not_variant", 2)]
                    else ();
                    if allowAttvar then
                      List.app addDirect [
                        ("attvar", "attvar", 1),
                        ("get_attrs", "get_attrs", 2), ("put_attrs", "put_attrs", 2), ("del_attrs", "del_attrs", 1),
                        ("copy_term_3", "copy_term_3", 3)
                      ]
                    else ();
                    if allowRationals then addDirect ("rational", "rational", 1) else ();
                    if allowSwiStrings then
                      List.app addDirect [
                        ("string", "string", 1), ("string_length", "string_length", 2),
                        ("string_codes", "string_codes", 2), ("string_chars", "string_chars", 2),
                        ("split_string", "split_string", 4), ("atom_string", "atom_string", 2),
                        ("number_string", "number_string", 2),
                        ("term_string", "term_string", 2), ("term_string", "term_string", 3),
                        ("string_lower", "string_lower", 2), ("string_upper", "string_upper", 2)
                      ]
                    else ();
                    if allowSwiDicts then
                      List.app addDirect [
                        ("is_dict", "is_dict", 1), ("is_dict", "is_dict", 2),
                        ("dict_create", "dict_create", 3), ("dict_pairs", "dict_pairs", 3),
                        ("get_dict", "get_dict", 5), ("put_dict", "put_dict", 3), ("put_dict", "put_dict", 4),
                        ("del_dict", "del_dict", 4), ("select_dict", "select_dict", 3),
                        (">:<", "dict_unify_partial", 2), (":<", "dict_subsumes", 2),
                        ("dict_unify_partial", "dict_unify_partial", 2), ("dict_subsumes", "dict_subsumes", 2),
                        ("b_set_dict", "b_set_dict", 3), ("nb_set_dict", "nb_set_dict", 3),
                        ("nb_link_dict", "nb_link_dict", 3)
                      ]
                    else ()))
            in
              List.rev (!acc)
            end

          (* Emit shared core control dispatch once at entry, falling through to `lModEntry` *)
          val lCtrlEntry = bLbl pb
          val lCtrlAtomSw = bLbl pb
          val lCtrlStrSw = bLbl pb
          val () =
            (bAddBlock (pb, lCtrlAtomSw, [
               W.SwitchOnConst {
                 arg = 1,
                 atoms = [(iAtom "true", lTrue), (iAtom "!", lCut), (iAtom "fail", lFail),
                          (iAtom "false", lFail), (iAtom "repeat", lRep)],
                 ints = [],
                 default = SOME lModEntry
               }
             ]);
             bAddBlock (pb, lCtrlStrSw, [
               W.SwitchOnStruct {
                 arg = 1,
                 table = controlStrArms,
                 default = SOME lModEntry
               }
             ]);
             bAddBlock (pb, lCtrlEntry, [
               W.SwitchOnTerm {
                 arg = 1,
                 l_var = SOME lVarErr,
                 l_atom = SOME lCtrlAtomSw,
                 l_int = SOME lTypeErr,
                 l_float = SOME lTypeErr,
                 l_list = SOME lModEntry,
                 l_str = SOME lCtrlStrSw,
                 l_other = SOME (if allowDelimited then lOther else lTypeErr)
               }
             ]))

          (* Build a compact per-table dispatcher over atoms/structs/lists with
             explicit fallback label, emitting zero blocks when empty. *)
          fun buildTableDispatch
              (atomPairs : (int * int) list,
               strPairs : (int * int) list,
               dotTargetOpt : int option,
               fallbackLbl : int) : int =
            if null atomPairs andalso null strPairs andalso not (Option.isSome dotTargetOpt) then
              fallbackLbl
            else
              let
                val lTop = bLbl pb
                val lAtomTarget =
                  if null atomPairs then fallbackLbl
                  else
                    let val lAtomSw = bLbl pb in
                      bAddBlock (pb, lAtomSw, [
                        W.SwitchOnConst {
                          arg = 1,
                          atoms = atomPairs,
                          ints = [],
                          default = SOME fallbackLbl
                        }
                      ]);
                      lAtomSw
                    end
                val lStrTarget =
                  if null strPairs then fallbackLbl
                  else
                    let val lStrSw = bLbl pb in
                      bAddBlock (pb, lStrSw, [
                        W.SwitchOnStruct {
                          arg = 1,
                          table = strPairs,
                          default = SOME fallbackLbl
                        }
                      ]);
                      lStrSw
                    end
                val lListTarget = getOpt (dotTargetOpt, fallbackLbl)
              in
                bAddBlock (pb, lTop, [
                  W.SwitchOnTerm {
                    arg = 1,
                    l_var = SOME lVarErr,
                    l_atom = SOME lAtomTarget,
                    l_int = SOME lTypeErr,
                    l_float = SOME lTypeErr,
                    l_list = SOME lListTarget,
                    l_str = SOME lStrTarget,
                    l_other = SOME (if allowDelimited then lOther else lTypeErr)
                  }
                ]);
                lTop
              end

          (* Emit shared fallback once for ISO boot, auto-extension procs, and builtins *)
          fun emitSharedBootDispatch (includeAutoExt : bool) : int =
            let
              val atomTable : (int * int) list ref = ref []
              fun addAtom (aid, lbl) =
                if List.exists (fn (k, _) => k = aid) (!atomTable) then ()
                else atomTable := (aid, lbl) :: !atomTable
              val strTable : (int * int) list ref = ref []
              fun addStr (fid, lbl) =
                if List.exists (fn (k, _) => k = fid) (!strTable) then ()
                else strTable := (fid, lbl) :: !strTable
              val dotTarget : int option ref = ref NONE
              fun addEntry (nm : string, ar : int, targetPi : W.pi) =
                if not (hasReal targetPi) then ()
                else if ar = 0 then
                  let val aid = iAtom nm in
                    if List.exists (fn (k, _) => k = aid) (!atomTable) then ()
                    else
                      let val l = bLbl pb in
                        bAddBlock (pb, l, [W.Execute (targetPi, [])]);
                        addAtom (aid, l)
                      end
                  end
                else if nm = "." andalso ar = 2 then
                  (case !dotTarget of
                     SOME _ => ()
                   | NONE =>
                       let val l = bLbl pb val rH = bReg pb val rT = bReg pb in
                         bAddBlock (pb, l, [W.GetList (1, rH, rT), W.Execute (targetPi, [rH, rT])]);
                         dotTarget := SOME l
                       end)
                else
                  let val fid = iFun (nm, ar) in
                    if List.exists (fn (k, _) => k = fid) (!strTable) then ()
                    else
                      let val argRegs = List.tabulate (ar, fn _ => bReg pb) val l = bLbl pb in
                        bAddBlock (pb, l, [W.GetStr (fid, ar, 1, argRegs), W.Execute (targetPi, argRegs)]);
                        addStr (fid, l)
                      end
                  end
              val () = List.app addEntry bootIsoEntries
              val () = if includeAutoExt then List.app addEntry extAutoEntries else ()
              val () = List.app addAtom sharedZeroBuiltins
              val () = List.app addStr builtinStrArms
            in
              buildTableDispatch (List.rev (!atomTable), List.rev (!strTable), !dotTarget, lDefault)
            end

          (* Emit dispatch tree for one module's local/exported/imported/denied
             predicates, chaining missing keys to `fallbackLbl`. *)
          fun emitModDispatch
              (callableEntries : (string * int * W.pi) list,
               deniedEntries : (string * int) list,
               fallbackLbl : int) : int =
            let
              val atomTable : (int * int) list ref = ref []
              fun addAtom (aid, lbl) =
                if List.exists (fn (k, _) => k = aid) (!atomTable) then ()
                else atomTable := (aid, lbl) :: !atomTable

              val strTable : (int * int) list ref = ref []
              fun addStr (fid, lbl) =
                if List.exists (fn (k, _) => k = fid) (!strTable) then ()
                else strTable := (fid, lbl) :: !strTable

              val dotTarget : int option ref = ref NONE

              fun addEntry (nm : string, ar : int, targetPi : W.pi) =
                if not (hasReal targetPi) then ()
                else if ar = 0 then
                  let val aid = iAtom nm in
                    if List.exists (fn (k, _) => k = aid) (!atomTable) then ()
                    else
                      let val l = bLbl pb in
                        bAddBlock (pb, l, [W.Execute (targetPi, [])]);
                        addAtom (aid, l)
                      end
                  end
                else if nm = "." andalso ar = 2 then
                  (case !dotTarget of
                     SOME _ => ()
                   | NONE =>
                       let
                         val l = bLbl pb
                         val rH = bReg pb
                         val rT = bReg pb
                       in
                         bAddBlock (pb, l, [W.GetList (1, rH, rT), W.Execute (targetPi, [rH, rT])]);
                         dotTarget := SOME l
                       end)
                else
                  let val fid = iFun (nm, ar) in
                    if List.exists (fn (k, _) => k = fid) (!strTable) then ()
                    else
                      let
                        val argRegs = List.tabulate (ar, fn _ => bReg pb)
                        val l = bLbl pb
                      in
                        bAddBlock (pb, l, [W.GetStr (fid, ar, 1, argRegs), W.Execute (targetPi, argRegs)]);
                        addStr (fid, l)
                      end
                  end

              fun addDenied (nm : string, ar : int) =
                if ar = 0 then addAtom (iAtom nm, lPermErr)
                else if nm = "." andalso ar = 2 then
                  (case !dotTarget of SOME _ => () | NONE => dotTarget := SOME lPermErr)
                else addStr (iFun (nm, ar), lPermErr)

              val () = List.app addEntry callableEntries
              val () = List.app addDenied deniedEntries
            in
              buildTableDispatch (List.rev (!atomTable), List.rev (!strTable), !dotTarget, fallbackLbl)
            end

          fun localEntriesOfMod (m : string) : (string * int * W.pi) list =
            List.mapPartial (fn (p : W.proc) =>
              if #module (#pi p) = m then SOME (#name (#pi p), #arity p, #pi p) else NONE) callable

          val (modAtomPairs, modDefaultLbl) =
            if isExportedOnly then
              let
                val lSharedBootIso = emitSharedBootDispatch false
                val lUserRedirect = bLbl pb
                val () = bAddBlock (pb, lUserRedirect, [W.Execute (metaCallCut3Pi, [0, 1, 2])])
                val pairs =
                  List.mapPartial
                    (fn m =>
                       if m = "user" then SOME (iAtom "user", lUserRedirect)
                       else
                         let
                           val expEntries = exportsOfMod m
                           fun isExported (nm, ar) =
                             List.exists (fn (n0, a0, _) => n0 = nm andalso a0 = ar) expEntries
                           val privEntries =
                             List.mapPartial (fn (nm, ar, _) =>
                               if String.isPrefix "$" nm orelse isExported (nm, ar) then NONE
                               else SOME (nm, ar)) (localEntriesOfMod m)
                           val mDisp = emitModDispatch (expEntries, privEntries, lSharedBootIso)
                         in
                           if mDisp = lSharedBootIso then NONE else SOME (iAtom m, mDisp)
                         end)
                    modules
              in
                (pairs, lSharedBootIso)
              end
            else
              let
                val lSharedBootSwi = emitSharedBootDispatch true
                val userEntries =
                  localEntriesOfMod "user" @ exportsOfMod "user" @ importsOfMod "user"
                val lUserDispatch = emitModDispatch (userEntries, [], lSharedBootSwi)
                val fb = if isIsoMod then lSharedBootSwi else lUserDispatch
                val pairs =
                  List.mapPartial
                    (fn m =>
                       if m = "user" then
                         if lUserDispatch = fb then NONE else SOME (iAtom "user", lUserDispatch)
                       else
                         let
                           val mEntries =
                             localEntriesOfMod m @ exportsOfMod m @ importsOfMod m
                           val mDisp = emitModDispatch (mEntries, [], fb)
                         in
                           if mDisp = fb then NONE else SOME (iAtom m, mDisp)
                         end)
                    modules
              in
                (pairs, fb)
              end

          val () =
            bAddBlock (pb, lModEntry, [
              W.SwitchOnConst {
                arg = 0,
                atoms = modAtomPairs,
                ints = [],
                default = SOME modDefaultLbl
              }
            ])
        in
          bFinish (pb, lCtrlEntry, W.Nondet, false, false)
        end

      val proc3 = buildCutDispatcher (metaCallCut3Pi, metaCallOpaque2Pi, false)

      (* `system:$meta_call_opaque/2(Mod, Goal)` *)
      val pb2 = newBuild metaCallOpaque2Pi
      val rCut2 = bReg pb2
      val () = bAddBlock (pb2, 0, [W.GetLevel rCut2, W.Execute (metaCallCut3Pi, [0, 1, rCut2])])
      val proc2 = bFinish (pb2, 0, W.Nondet, false, false)

      (* Optional ISO 13211-2 exported-only pair:
         `system:$meta_call_exp_opaque/2` & `system:$meta_call_exp_cut/3` *)
      val expProcs =
        if not isIsoMod then []
        else
          let
            val procExp3 = buildCutDispatcher (metaCallExpCut3Pi, metaCallExpOpaque2Pi, true)
            val pbe2 = newBuild metaCallExpOpaque2Pi
            val rCutE2 = bReg pbe2
            val () = bAddBlock (pbe2, 0, [W.GetLevel rCutE2, W.Execute (metaCallExpCut3Pi, [0, 1, rCutE2])])
            val procExp2 = bFinish (pbe2, 0, W.Nondet, false, false)
          in
            [procExp2, procExp3]
          end

      (* `system:$meta_call/1(Goal)`: unwraps at most one outer compiler-inserted
         `Mod:Inner` context tag (preserving unbound vars and validating `Mod`)
         and enters `system:$meta_call_opaque/2`. *)
      val pb1 = newBuild metaCall1Pi
      val lEntry1 = bLbl pb1
      val lCheckCol1 = bLbl pb1
      val lUnwrap1 = bLbl pb1
      val lGoUnwrap1 = bLbl pb1
      val lDefMod1 = bLbl pb1
      val lVarErr1 = bLbl pb1
      val lBadMod1 = bLbl pb1
      val rM1 = bReg pb1
      val rInner1 = bReg pb1
      val rDefMod1 = bReg pb1
      val rInst1 = bReg pb1
      val rCtxV1 = bReg pb1
      val rErrV1 = bReg pb1
      val rAtomT1 = bReg pb1
      val rBadIn1 = bReg pb1
      val rCtxB1 = bReg pb1
      val rErrB1 = bReg pb1
      val defaultMod1 = if isIsoMod then "user" else entryModule
      val () =
        (bAddBlock (pb1, lEntry1, [
           W.SwitchOnTerm {
             arg = 0,
             l_var = SOME lDefMod1,
             l_atom = SOME lDefMod1,
             l_int = SOME lDefMod1,
             l_float = SOME lDefMod1,
             l_list = SOME lDefMod1,
             l_str = SOME lCheckCol1,
             l_other = SOME lDefMod1
           }
         ]);
         bAddBlock (pb1, lCheckCol1, [
           W.SwitchOnStruct {
             arg = 0,
             table = [(iFun (":", 2), lUnwrap1)],
             default = SOME lDefMod1
           }
         ]);
         bAddBlock (pb1, lUnwrap1, [
           W.GetStr (iFun (":", 2), 2, 0, [rM1, rInner1]),
           W.SwitchOnTerm {
             arg = rM1,
             l_var = SOME lVarErr1,
             l_atom = SOME lGoUnwrap1,
             l_int = SOME lBadMod1,
             l_float = SOME lBadMod1,
             l_list = SOME lBadMod1,
             l_str = SOME lBadMod1,
             l_other = SOME lBadMod1
           }
         ]);
         bAddBlock (pb1, lGoUnwrap1, [W.Execute (metaCallOpaque2Pi, [rM1, rInner1])]);
         bAddBlock (pb1, lDefMod1, [W.PutAtom (rDefMod1, iAtom defaultMod1),
                                    W.Execute (metaCallOpaque2Pi, [rDefMod1, 0])]);
         bAddBlock (pb1, lVarErr1, [
           W.PutAtom (rInst1, iAtom "instantiation_error"),
           W.PutAtom (rCtxV1, iAtom "call"),
           W.PutStr (rErrV1, iFun ("error", 2), [rInst1, rCtxV1]),
           W.Throw rErrV1
         ]);
         bAddBlock (pb1, lBadMod1, [
           W.PutAtom (rAtomT1, iAtom "atom"),
           W.PutStr (rBadIn1, iFun ("type_error", 2), [rAtomT1, rM1]),
           W.PutAtom (rCtxB1, iAtom "call"),
           W.PutStr (rErrB1, iFun ("error", 2), [rBadIn1, rCtxB1]),
           W.Throw rErrB1
         ]))
      val proc1 = bFinish (pb1, lEntry1, W.Nondet, false, false)

      val callCompiledProcs =
        if not includeCallCompiled then []
        else
          let val pbc = newBuild callCompiled2Pi in
            bAddBlock (pbc, 0, [W.Execute (metaCallOpaque2Pi, [0, 1])]);
            [bFinish (pbc, 0, W.Nondet, false, false)]
          end
    in
      [proc1, proc2, proc3] @ expProcs @ callCompiledProcs
    end

  (* Synthesize `user:$rprolog_query_driver/0` so BOTH `WamInterp` and compiled
     `.rbc` execute identical solution formatting (`X = 1, Y = 2.` / `true.` /
     `X = 1 ;` / `false.`) and uncaught-exception reporting. *)
  fun makeQueryDriverProc
      (atoms : PlTerm.atom_table, standalone : bool, allSolutions : bool,
       queryPi : W.pi, vars : string list) : W.proc =
    let
      fun iAtom s = PlTerm.internAtom (atoms, s)
      val pb = newBuild queryDriverPi
      val k = List.length vars
      val varRegs = List.tabulate (k, fn _ => bReg pb)
      val rTmp = bReg pb
      val rBall = bReg pb
      val rErrStream = bReg pb

      val lEntry = bLbl pb
      val lTry = bLbl pb
      val lRun = bLbl pb
      val lPrint = bLbl pb
      val lFail = bLbl pb
      val lUncaught = bLbl pb

      fun emitStr (s : string) : W.instr list =
        [W.PutString (rTmp, s), W.Builtin ("print_string", [rTmp], NONE)]

      fun emitVal (r : int) : W.instr list =
        if standalone then [W.Builtin ("print_term", [r], NONE)]
        else [W.Builtin ("writeq", [r], NONE)]

      val flushInstrs =
        if standalone then []
        else [W.Builtin ("flush_output", [], NONE)]

      val runInstrs =
        List.map W.PutVar varRegs @ [W.Call (queryPi, varRegs, lPrint)]

      val bindingInstrs =
        if k = 0 then
          emitStr (if allSolutions then "true ;\n" else "true.\n")
        else
          let
            fun go ([], _, acc) = List.rev acc
              | go ((nm, r) :: rest, first, acc) =
                  let
                    val sep = if first then [] else emitStr ", "
                    val piece = sep @ emitStr (nm ^ " = ") @ emitVal r
                  in
                    go (rest, false, List.revAppend (piece, acc))
                  end
          in
            go (ListPair.zip (vars, varRegs), true, [])
            @ emitStr (if allSolutions then " ;\n" else ".\n")
          end

      val printInstrs =
        (if allSolutions then [] else [W.NeckCut])
        @ bindingInstrs
        @ flushInstrs
        @ [if allSolutions then W.Fail else W.Proceed]

      val failInstrs =
        emitStr "false.\n" @ flushInstrs @ [W.Proceed]

      val uncaughtInstrs =
        if standalone then
          emitStr "rprolog: uncaught exception: "
          @ [W.Builtin ("print_term", [rBall], NONE),
             W.Builtin ("nl", [], NONE),
             W.Throw rBall]
        else
          [W.PutAtom (rErrStream, iAtom "user_error"),
           W.PutAtom (rTmp, iAtom "rprolog: uncaught exception: "),
           W.Builtin ("write", [rErrStream, rTmp], NONE),
           W.Builtin ("writeq", [rErrStream, rBall], NONE),
           W.Builtin ("nl", [rErrStream], NONE),
           W.Builtin ("flush_output", [rErrStream], NONE),
           W.PutInt (rTmp, IntInf.fromInt 1),
           W.Builtin ("halt", [rTmp], NONE),
           W.Proceed]
    in
      bAddBlock (pb, lEntry, [W.Catch (lTry, rBall, lUncaught)]);
      bAddBlock (pb, lTry, [W.Try (lRun, lFail)]);
      bAddBlock (pb, lRun, runInstrs);
      bAddBlock (pb, lPrint, printInstrs);
      bAddBlock (pb, lFail, failInstrs);
      bAddBlock (pb, lUncaught, uncaughtInstrs);
      bFinish (pb, lEntry, W.Nondet, false, false)
    end

  (* ---- Global shift-freedom, determinism fixpoints & DirectCall specialization ---- *)

  fun reachableOutsideReset (p : W.proc) : W.block list =
    let
      fun dfs ([], _, acc) = List.rev acc
        | dfs (lbl :: stack, visited, acc) =
            if List.exists (fn x => x = lbl) visited then dfs (stack, visited, acc)
            else
              case W.findBlock (p, lbl) of
                NONE => dfs (stack, lbl :: visited, acc)
              | SOME b =>
                  let
                    val nexts =
                      List.foldl (fn (ins, ns) =>
                                    case ins of
                                      W.Reset (_, _, _, after) => after :: ns
                                    | _ => W.targetLabels ins @ ns)
                                 [] (#instrs b)
                  in
                    dfs (nexts @ stack, lbl :: visited, b :: acc)
                  end
    in
      dfs ([#entry p], [], [])
    end

  type det_sum = {canFail : bool, canMulti : bool}

  fun detToSum (d : W.det) : det_sum =
    case d of
      W.Det => {canFail = false, canMulti = false}
    | W.Semidet => {canFail = true, canMulti = false}
    | W.Multi => {canFail = false, canMulti = true}
    | W.Nondet => {canFail = true, canMulti = true}

  fun sumToDet ({canFail, canMulti} : det_sum) : W.det =
    case (canFail, canMulti) of
      (false, false) => W.Det
    | (true, false) => W.Semidet
    | (false, true) => W.Multi
    | (true, true) => W.Nondet

  fun joinSum (a : det_sum, b : det_sum) : det_sum =
    {canFail = #canFail a orelse #canFail b,
     canMulti = #canMulti a orelse #canMulti b}

  fun sumEq (a : det_sum, b : det_sum) : bool =
    #canFail a = #canFail b andalso #canMulti a = #canMulti b

  fun finalizeAnnotations (enableDirectCalls : bool, prog : W.program) : W.program =
    let
      val procs0 = #procs prog

      (* Step 1: Global shift-free fixpoint *)
      fun initSf (p : W.proc) : bool =
        if #dynamic p then false
        else if isSystemMetaPi (#pi p) orelse W.piEq (#pi p, callCompiled2Pi)
                orelse W.piEq (#pi p, callDynamic2Pi) orelse W.piEq (#pi p, queryDriverPi) then false
        else if not (#shift_free p) then false
        else
          let
            val blks = reachableOutsideReset p
            fun instrOk ins =
              case ins of
                W.Shift _ => false
              | W.Builtin ("call_continuation", _, _) => false
              | W.Builtin ("$call_dynamic", _, _) => false
              | _ => true
          in
            List.all (fn b => List.all instrOk (#instrs b)) blks
          end

      val initSfMap =
        List.foldl (fn (p : W.proc, m) => StringMap.insert (m, piKey (#pi p), initSf p))
                   StringMap.empty procs0

      fun sfLoop (m : bool StringMap.map) : bool StringMap.map =
        let
          val changed = ref false
          fun calleeSf pi =
            case StringMap.find (m, piKey pi) of SOME b => b | NONE => false
          fun checkProc (p : W.proc, acc) =
            let val k = piKey (#pi p) in
              case StringMap.find (m, k) of
                SOME false => acc
              | _ =>
                  let
                    val blks = reachableOutsideReset p
                    fun okIns ins =
                      case ins of
                        W.Call (q, _, _) => calleeSf q
                      | W.Execute (q, _) => calleeSf q
                      | W.DirectCall (q, _, _) => calleeSf q
                      | _ => true
                  in
                    if List.all (fn b => List.all okIns (#instrs b)) blks then acc
                    else (changed := true; StringMap.insert (acc, k, false))
                  end
            end
          val m' = List.foldl checkProc m procs0
        in
          if !changed then sfLoop m' else m'
        end

      val sfMap = sfLoop initSfMap
      fun isSf pi = case StringMap.find (sfMap, piKey pi) of SOME b => b | NONE => false

      (* Step 2: Global determinism fixpoint across all merged units *)
      val topSum : det_sum = {canFail = true, canMulti = true}
      val semiSum : det_sum = {canFail = true, canMulti = false}
      val detSum : det_sum = {canFail = false, canMulti = false}

      fun initDet (p : W.proc) : det_sum =
        if #dynamic p then topSum
        else if isSystemMetaPi (#pi p) orelse W.piEq (#pi p, callCompiled2Pi)
                orelse W.piEq (#pi p, callDynamic2Pi) orelse W.piEq (#pi p, queryDriverPi) then topSum
        else detToSum (#det p)

      val initDetMap =
        List.foldl (fn (p : W.proc, m) => StringMap.insert (m, piKey (#pi p), initDet p))
                   StringMap.empty procs0

      fun detLoop (m : det_sum StringMap.map) : det_sum StringMap.map =
        let
          val changed = ref false
          fun calleeDet pi =
            case StringMap.find (m, piKey pi) of SOME s => s | NONE => topSum
          fun evalProc (p : W.proc) : det_sum =
            if #dynamic p orelse isSystemMetaPi (#pi p) orelse W.piEq (#pi p, callCompiled2Pi)
               orelse W.piEq (#pi p, callDynamic2Pi) orelse W.piEq (#pi p, queryDriverPi) then topSum
            else
              let
                fun evalInstr (ins, acc) =
                  case ins of
                    W.Try _ => joinSum (acc, topSum)
                  | W.Retry _ => joinSum (acc, topSum)
                  | W.Fail => joinSum (acc, semiSum)
                  | W.GetVal _ => joinSum (acc, semiSum)
                  | W.GetAtom _ => joinSum (acc, semiSum)
                  | W.GetInt _ => joinSum (acc, semiSum)
                  | W.GetFloat _ => joinSum (acc, semiSum)
                  | W.GetString _ => joinSum (acc, semiSum)
                  | W.GetRat _ => joinSum (acc, semiSum)
                  | W.GetList _ => joinSum (acc, semiSum)
                  | W.GetStr _ => joinSum (acc, semiSum)
                  | W.SwitchOnTerm {l_var, l_atom, l_int, l_float, l_list, l_str, l_other, ...} =>
                      if Option.isSome l_var andalso Option.isSome l_atom andalso Option.isSome l_int
                         andalso Option.isSome l_float andalso Option.isSome l_list
                         andalso Option.isSome l_str andalso Option.isSome l_other then acc
                      else joinSum (acc, semiSum)
                  | W.SwitchOnConst {default, ...} =>
                      if Option.isSome default then acc else joinSum (acc, semiSum)
                  | W.SwitchOnStruct {default, ...} =>
                      if Option.isSome default then acc else joinSum (acc, semiSum)
                  | W.Call (q, _, _) => joinSum (acc, calleeDet q)
                  | W.Execute (q, _) => joinSum (acc, calleeDet q)
                  | W.DirectCall (q, _, NONE) => joinSum (acc, calleeDet q)
                  | W.DirectCall (q, _, SOME _) =>
                      let val cs = calleeDet q in
                        joinSum (acc, {canFail = false, canMulti = #canMulti cs})
                      end
                  | W.Reset _ => joinSum (acc, topSum)
                  | W.Shift _ => joinSum (acc, topSum)
                  | W.Builtin ("call_continuation", _, _) => joinSum (acc, topSum)
                  | W.Builtin ("$call_dynamic", _, _) => joinSum (acc, topSum)
                  | W.Builtin _ => joinSum (acc, semiSum)
                  | _ => acc
              in
                List.foldl (fn (b : W.block, acc) => List.foldl evalInstr acc (#instrs b))
                           (detToSum (#det p)) (#blocks p)
              end
          fun stepProc (p : W.proc, acc) =
            let
              val k = piKey (#pi p)
              val old = case StringMap.find (m, k) of SOME s => s | NONE => topSum
              val next = joinSum (old, evalProc p)
            in
              if sumEq (old, next) then acc
              else (changed := true; StringMap.insert (acc, k, next))
            end
          val m' = List.foldl stepProc m procs0
        in
          if !changed then detLoop m' else m'
        end

      val detMap = detLoop initDetMap
      fun detOf pi =
        case StringMap.find (detMap, piKey pi) of SOME s => sumToDet s | NONE => W.Nondet

      val procsAnn =
        List.map (fn (p : W.proc) =>
          {pi = #pi p,
           det = detOf (#pi p),
           shift_free = isSf (#pi p),
           dynamic = #dynamic p,
           arity = #arity p,
           nregs = #nregs p,
           entry = #entry p,
           blocks = #blocks p}) procs0

      (* Step 3: Eligible direct-call targets *)
      fun isDirectTarget (p : W.proc) : bool =
        #shift_free p andalso not (#dynamic p)
        andalso (#det p = W.Det orelse #det p = W.Semidet)
        andalso
          List.all (fn b : W.block =>
            List.all (fn ins =>
              case ins of
                W.Try _ => false
              | W.Retry _ => false
              | W.GetLevel _ => false
              | W.Cut _ => false
              | W.Catch _ => false
              | W.Reset _ => false
              | W.Shift _ => false
              | W.Builtin ("call_continuation", _, _) => false
              | W.Builtin ("$call_dynamic", _, _) => false
              | _ => true) (#instrs b)) (#blocks p)

      val directSet =
        List.foldl (fn (p : W.proc, m) =>
                     if isDirectTarget p then StringMap.insert (m, piKey (#pi p), ()) else m)
                   StringMap.empty procsAnn

      fun canDirect pi = Option.isSome (StringMap.find (directSet, piKey pi))

      (* Step 4: Specialize or demote DirectCall instructions consistently *)
      fun rewriteInstrs [] = []
        | rewriteInstrs [W.Call (callee, args, contLbl)] =
            if enableDirectCalls andalso canDirect callee then
              [W.DirectCall (callee, args, NONE), W.Jump contLbl]
            else [W.Call (callee, args, contLbl)]
        | rewriteInstrs (W.DirectCall (callee, args, NONE) :: W.Jump contLbl :: rest) =
            if enableDirectCalls andalso canDirect callee then
              W.DirectCall (callee, args, NONE) :: W.Jump contLbl :: rewriteInstrs rest
            else
              W.Call (callee, args, contLbl) :: rewriteInstrs rest
        | rewriteInstrs (ins :: rest) = ins :: rewriteInstrs rest

      val procsFinal =
        List.map (fn (p : W.proc) =>
          {pi = #pi p,
           det = #det p,
           shift_free = #shift_free p,
           dynamic = #dynamic p,
           arity = #arity p,
           nregs = #nregs p,
           entry = #entry p,
           blocks = List.map (fn b => {label = #label b, instrs = rewriteInstrs (#instrs b)}) (#blocks p)})
          procsAnn
    in
      {atoms = #atoms prog,
       functors = #functors prog,
       procs = procsFinal,
       init = #init prog}
    end

  (* ---- Join all built units (+ optional `-g GOAL`) into one linked Wam.program ---- *)

  fun joinWamPrograms
      (opts : O.options, units : built_unit list, entryModule : string,
       entryOps : PlOp.table, entryImports : M.import_spec list,
       modImports : (string * M.import_spec list) list) : W.program * string list =
    let
      val atoms = PlTerm.newAtomTable ()
      val functors = PlTerm.newFunctorTable ()

      fun iAtom s = PlTerm.internAtom (atoms, s)
      fun iFun (nm, ar) = PlTerm.internFunctor (functors, iAtom nm, ar)

      (* Auto-import exported predicates of preloaded extension modules into entryModule for -g GOAL *)
      val autoExtImports : M.import_spec list =
        if #strictIso opts then []
        else
          List.concat
            (List.mapPartial
               (fn (u : built_unit) =>
                 if strMember (#moduleName u, autoExtMods) then
                   SOME (List.mapPartial
                           (fn (p : M.pi, orig : M.qual_pi) =>
                             if extModAllowed (opts, #moduleName u, #name p, #arity p) then
                               SOME (M.ImportPred {
                                 fromModule = #moduleName u,
                                 origName = #name p,
                                 localName = #name p,
                                 arity = #arity p,
                                 origin = orig,
                                 span = PlSource.noSpan
                               })
                             else NONE)
                           (#exportedPreds (#iface u)))
                 else NONE)
               units)

      (* Compile optional `-g GOAL` into an extra unit.
         In strict ISO 13211-2 mode, top-level queries execute in module `user`
         so `M:Goal` enforces strict encapsulation against private predicates
         of `M`. *)
      val queryContextMod =
        case #moduleMode opts of
          M.Iso13211_2 => "user"
        | M.Quintus => entryModule

      val (queryUnitOpt, queryRawPiOpt, queryVars) =
        case #goal opts of
          NONE => (NONE, NONE, [])
        | SOME goalSrc =>
            let
              val mergedImports =
                let
                  fun hasLocal (nm, ar, imps) =
                    List.exists (fn M.ImportPred ip => #localName ip = nm andalso #arity ip = ar
                                  | M.ImportOp _ => false) imps
                in
                  entryImports
                  @ List.filter (fn M.ImportPred ip => not (hasLocal (#localName ip, #arity ip, entryImports))
                                  | M.ImportOp _ => false) autoExtImports
                end
              fun stubModOfIface (iface : M.iface) : M.resolved_module =
                {name = #name iface,
                 file = "",
                 exports = List.map (fn (p, _) => M.ExportPred {name = #name p, arity = #arity p, isDcg = false, span = PlSource.noSpan})
                                    (#exportedPreds iface),
                 imports = if #name iface = queryContextMod then mergedImports else [],
                 ops = if #name iface = queryContextMod then entryOps else #ops (O.parserState opts),
                 exportedOps = #exportedOps iface,
                 metaPreds = #exportedMeta iface,
                 directives = [],
                 preds =
                   if #name iface = queryContextMod then
                     List.mapPartial
                       (fn M.ImportPred ip =>
                             SOME {pi = {name = #localName ip, arity = #arity ip},
                                   qualified = #origin ip,
                                   exported = false,
                                   importedFrom = SOME (#origin ip),
                                   isDynamic = false,
                                   isMultifile = false,
                                   isDiscontiguous = false,
                                   isTransparent = false,
                                   meta = NONE,
                                   clauses = []}
                         | M.ImportOp _ => NONE) mergedImports
                   else [],
                 clauses = [],
                 iface = iface}
              val ifaceMods =
                let
                  val seen : string list ref = ref []
                  val acc : M.resolved_module list ref = ref []
                  fun addIf (iface : M.iface) =
                    if strMember (#name iface, !seen) then ()
                    else (seen := #name iface :: !seen; acc := stubModOfIface iface :: !acc)
                in
                  List.app (fn (u : built_unit) => addIf (#iface u)) units;
                  if not (strMember (queryContextMod, !seen)) then
                    addIf {name = queryContextMod, mode = #moduleMode opts, exportedPreds = [],
                           exportedOps = [], exportedMeta = [], dependencies = []}
                  else ();
                  List.rev (!acc)
                end
              val qResolved : M.resolved_program = {
                mode = #moduleMode opts,
                entryModule = queryContextMod,
                modules = ifaceMods,
                allClauses = [],
                initGoals = []
              }
              val qCfg : C.config = {
                moduleConfig = {
                  mode = #moduleMode opts,
                  parserState = {ops = entryOps, lexer = #lexer (O.parserState opts)},
                  libraryPaths = [],
                  loadFile = fn _ => NONE
                },
                enableIndexing = true,
                enableDirectCalls = false,
                enableSpans = false,
                expandDcg = true,
                expandTable = false,
                expandChr = false,
                unknown = C.UnknownError
              }
              val qExt = userCompileExtFlags (opts, false)
              val qr = C.compileWithQueryExt (qCfg, qExt, qResolved, goalSrc)
              val qDefPis =
                List.mapPartial
                  (fn (p : W.proc) =>
                    if isSynthesizedUndefinedStub (#atoms (#program qr), #functors (#program qr), [#queryPi qr], p) then NONE
                    else SOME (#pi p))
                  (#procs (#program qr))
            in
              (SOME (#program qr, qDefPis), SOME (#queryPi qr), #vars qr)
            end

      val allUnitItems : (int * W.program * W.pi list) list =
        let
          fun indexUnits (_, [], acc) = List.rev acc
            | indexUnits (i, (u : built_unit) :: rest, acc) =
                indexUnits (i + 1, rest, (i, #wam u, #definedPis u) :: acc)
          val base = indexUnits (0, units, [])
        in
          case queryUnitOpt of
            NONE => base
          | SOME (qProg, qDefPis) => base @ [(List.length base, qProg, qDefPis)]
        end

      val queryUnitIdx = List.length units

      val realMap : W.proc StringMap.map ref = ref StringMap.empty
      val realOrderRev : string list ref = ref []
      val stubMap : W.proc StringMap.map ref = ref StringMap.empty
      val stubOrderRev : string list ref = ref []
      val initPisRev : W.pi list ref = ref []
      val needsMetaCall = ref false
      val needsRepeat = ref false

      fun insertReal (p : W.proc) : unit =
        let val k = piKey (#pi p) in
          case StringMap.find (!realMap, k) of
            NONE =>
              (realMap := StringMap.insert (!realMap, k, p);
               realOrderRev := k :: !realOrderRev)
          | SOME existing =>
              if #name (#pi p) = "$chr_activate" then
                realMap := StringMap.insert (!realMap, k, combineDuplicateProcs (existing, p))
              else
                (* Later unit overrides earlier (e.g. user predicate overriding boot) *)
                realMap := StringMap.insert (!realMap, k, p)
        end

      fun insertStub (p : W.proc) : unit =
        let val k = piKey (#pi p) in
          case StringMap.find (!stubMap, k) of
            SOME _ => ()
          | NONE =>
              (stubMap := StringMap.insert (!stubMap, k, p);
               stubOrderRev := k :: !stubOrderRev)
        end

      fun scanRefs (p : W.proc) : unit =
        List.app (fn b : W.block =>
          List.app (fn ins =>
            case ins of
              W.Call (q, _, _) =>
                (if isSystemMetaPi q then needsMetaCall := true else ();
                 if W.piEq (q, repeatPi) then needsRepeat := true else ())
            | W.Execute (q, _) =>
                (if isSystemMetaPi q then needsMetaCall := true else ();
                 if W.piEq (q, repeatPi) then needsRepeat := true else ())
            | W.DirectCall (q, _, _) =>
                (if isSystemMetaPi q then needsMetaCall := true else ();
                 if W.piEq (q, repeatPi) then needsRepeat := true else ())
            | _ => ()) (#instrs b)) (#blocks p)

      (* Remap and collect every unit's real procs, stubs, and init hooks *)
      val () =
        List.app
          (fn (uIdx, uProg, uDefPis) =>
            let
              val atomMap = Vector.map iAtom (#atoms uProg)
              val funMap =
                Vector.map (fn (aid, ar) => PlTerm.internFunctor (functors, Vector.sub (atomMap, aid), ar))
                           (#functors uProg)
              fun renamePi (pi : W.pi) : W.pi =
                if isPrivateHelperName (#name pi) then
                  {module = #module pi, name = "$u" ^ Int.toString uIdx ^ "$" ^ #name pi, arity = #arity pi}
                else pi
            in
              List.app
                (fn (p : W.proc) =>
                  if isSystemMetaPi (#pi p) then needsMetaCall := true
                  else if W.piEq (#pi p, repeatPi) then needsRepeat := true
                  else
                    let
                      val remapped = remapProc (atomMap, funMap, renamePi, p)
                      val () = scanRefs remapped
                    in
                      if piMember (#pi p, uDefPis) orelse isPrivateHelperName (#name (#pi p)) then
                        insertReal remapped
                      else
                        insertStub remapped
                    end)
                (#procs uProg);
              List.app (fn initPi => initPisRev := renamePi initPi :: !initPisRev) (#init uProg)
            end)
          allUnitItems

      fun hasReal pi = Option.isSome (StringMap.find (!realMap, piKey pi))

      val hasBootCallDynamic = hasReal callDynamic2Pi
      val hasCallCompiledStub =
        Option.isSome (StringMap.find (!stubMap, piKey callCompiled2Pi))
      val userCall1Pi : W.pi = {module = "user", name = "call", arity = 1}
      val hasUserCall1 = hasReal userCall1Pi
      val () = if hasCallCompiledStub orelse hasUserCall1 then needsMetaCall := true else ()

      (* Route `user:call/1` through the unified WAM `system:$meta_call/1`
         dispatcher (exact ISO cut-barrier semantics, transparent cuts across
         `,` / `;` / `->`, zero `(true, true)` loop, full module & dynamic
         dispatch across all linked units). *)
      val () =
        if not hasUserCall1 then ()
        else
          let
            val pb = newBuild userCall1Pi
            val () = bAddBlock (pb, 0, [W.Execute (metaCall1Pi, [0])])
            val p' = bFinish (pb, 0, W.Nondet, false, false)
          in
            realMap := StringMap.insert (!realMap, piKey userCall1Pi, p')
          end

      (* Rewrite `#dynamic = true` procedures to delegate to `user:'$call_dynamic'/2`
         when `boot.pl` is loaded so dynamic predicates backtrack with full ISO LUV
         semantics identically in both `WamInterp` and compiled `.rbc`. *)
      val () =
        if not hasBootCallDynamic then ()
        else
          List.app
            (fn k =>
              case StringMap.find (!realMap, k) of
                SOME p =>
                  if #dynamic p then
                    let
                      val pi = #pi p
                      val ar = #arity pi
                      val pb = newBuild pi
                      val rMod = bReg pb
                      val rGoal = bReg pb
                      val mkGoal =
                        if ar = 0 then W.PutAtom (rGoal, iAtom (#name pi))
                        else W.PutStr (rGoal, iFun (#name pi, ar), List.tabulate (ar, fn i => i))
                      val () = bAddBlock (pb, 0, [
                        W.PutAtom (rMod, iAtom (#module pi)),
                        mkGoal,
                        W.Execute (callDynamic2Pi, [rMod, rGoal])
                      ])
                      val p' = bFinish (pb, 0, W.Nondet, false, true)
                    in
                      realMap := StringMap.insert (!realMap, k, p')
                    end
                  else ()
              | NONE => ())
            (List.rev (!realOrderRev))

      (* Resolve remaining stubs:
         1. `user:'$call_compiled'/2` (synthesized below)
         2. ISO/boot fallback to `user:name/arity` (or any `user` proc in Quintus mode)
         3. Active extension fallback (`tabling`, `chr`, `attvar`, `coroutining`, `swi`, `dcg`)
         4. `$`-prefixed internal `PlBuiltins.allBuiltinNames` primitive bridge
         5. Genuine undefined predicate (runtime `dynamic` DB + `unknown` flag / `UnknownFail`) *)
      val builtinSet : unit StringMap.map =
        List.foldl (fn (nm, m) => StringMap.insert (m, nm, ())) StringMap.empty PlBuiltins.allBuiltinNames

      val bootIsoPiSet : unit StringMap.map =
        List.foldl
          (fn (u : built_unit, acc) =>
            if #name u = "iso/boot" orelse #name u = "iso/iso_modules" then
              List.foldl (fn (pi : W.pi, m) => StringMap.insert (m, piKey pi, ())) acc (#definedPis u)
            else acc)
          StringMap.empty units

      fun isBootIsoPi (pi : W.pi) : bool = Option.isSome (StringMap.find (bootIsoPiSet, piKey pi))

      fun mkTrampoline (pi : W.pi, target : W.pi) : W.proc =
        let
          val pb = newBuild pi
          val argRegs = List.tabulate (#arity pi, fn i => i)
        in
          bAddBlock (pb, 0, [W.Execute (target, argRegs)]);
          bFinish (pb, 0, W.Nondet, false, false)
        end

      fun mkBuiltinBridge (pi : W.pi, bName : string) : W.proc =
        let
          val pb = newBuild pi
          val argRegs = List.tabulate (#arity pi, fn i => i)
        in
          bAddBlock (pb, 0, [W.Builtin (bName, argRegs, NONE), W.Proceed]);
          bFinish (pb, 0, W.Semidet, true, false)
        end

      fun mkFailStub (pi : W.pi) : W.proc =
        let val pb = newBuild pi in
          bAddBlock (pb, 0, [W.Fail]);
          bFinish (pb, 0, W.Semidet, true, false)
        end

      fun mkDynamicUnknownStub (pi : W.pi) : W.proc =
        let
          val pb = newBuild pi
          val ar = #arity pi
          val lEntry = bLbl pb
          val lCheckUnk = bLbl pb
          val rName = bReg pb
          val rArity = bReg pb
          val rSlash = bReg pb
          val rMod = bReg pb
          val rQualPi = bReg pb
          val rFlagNm = bReg pb
          val rFlagVal = bReg pb
          val lUnkFail = bLbl pb
          val lUnkErr = bLbl pb
          val rProc = bReg pb
          val rInner = bReg pb
          val rCtx = bReg pb
          val rErr = bReg pb
          val setupPi = [
            W.PutAtom (rName, iAtom (#name pi)),
            W.PutInt (rArity, IntInf.fromInt ar),
            W.PutStr (rSlash, iFun ("/", 2), [rName, rArity]),
            W.PutAtom (rMod, iAtom (#module pi)),
            W.PutStr (rQualPi, iFun (":", 2), [rMod, rSlash])
          ]
          val () =
            if hasBootCallDynamic then
              let
                val rProps = bReg pb
                val rCur = bReg pb
                val rHd = bReg pb
                val rTl = bReg pb
                val rGoal = bReg pb
                val lDynLoop = bLbl pb
                val lDynCons = bLbl pb
                val lDynNext = bLbl pb
                val lRunDyn = bLbl pb
                val mkGoal =
                  if ar = 0 then W.PutAtom (rGoal, iAtom (#name pi))
                  else if ar = 2 andalso #name pi = "." then W.PutList (rGoal, 0, 1)
                  else W.PutStr (rGoal, iFun (#name pi, ar), List.tabulate (ar, fn i => i))
              in
                bAddBlock (pb, lEntry,
                  setupPi @ [
                    W.PutVar rProps,
                    W.Builtin ("$db_predicate_properties", [rQualPi, rProps], NONE),
                    W.GetVar (rCur, rProps),
                    W.Jump lDynLoop
                  ]);
                bAddBlock (pb, lDynLoop, [
                  W.SwitchOnTerm {
                    arg = rCur,
                    l_var = SOME lCheckUnk,
                    l_atom = SOME lCheckUnk,
                    l_int = SOME lCheckUnk,
                    l_float = SOME lCheckUnk,
                    l_list = SOME lDynCons,
                    l_str = SOME lCheckUnk,
                    l_other = SOME lCheckUnk
                  }
                ]);
                bAddBlock (pb, lDynCons, [
                  W.GetList (rCur, rHd, rTl),
                  W.SwitchOnConst {
                    arg = rHd,
                    atoms = [(iAtom "dynamic", lRunDyn)],
                    ints = [],
                    default = SOME lDynNext
                  }
                ]);
                bAddBlock (pb, lDynNext, [W.GetVar (rCur, rTl), W.Jump lDynLoop]);
                bAddBlock (pb, lRunDyn, [mkGoal, W.Execute (callDynamic2Pi, [rMod, rGoal])])
              end
            else
              bAddBlock (pb, lEntry, setupPi @ [W.Jump lCheckUnk])
          val rCulprit = if #module pi = "user" then rSlash else rQualPi
          val () =
            (bAddBlock (pb, lCheckUnk, [
               W.PutAtom (rFlagNm, iAtom "unknown"),
               W.PutVar rFlagVal,
               W.Builtin ("current_prolog_flag", [rFlagNm, rFlagVal], NONE),
               W.SwitchOnConst {
                 arg = rFlagVal,
                 atoms = [(iAtom "fail", lUnkFail),
                          (iAtom "warning", lUnkFail)],
                 ints = [],
                 default = SOME lUnkErr
               }
             ]);
             bAddBlock (pb, lUnkFail, [W.Fail]);
             bAddBlock (pb, lUnkErr, [
               W.PutAtom (rProc, iAtom "procedure"),
               W.PutStr (rInner, iFun ("existence_error", 2), [rProc, rCulprit]),
               W.PutAtom (rCtx, iAtom (#name pi ^ "/" ^ Int.toString ar)),
               W.PutStr (rErr, iFun ("error", 2), [rInner, rCtx]),
               W.Throw rErr
             ]))
        in
          bFinish (pb, lEntry, W.Nondet, not hasBootCallDynamic, false)
        end

      fun findExtFallback (pi : W.pi) : W.pi option =
        if #strictIso opts then NONE
        else if O.hasExt (opts, "chr") andalso #module pi = "chr"
                andalso #name pi = "$chr_activate" andalso #arity pi = 3 then
          let val userAct : W.pi = {module = "user", name = "$chr_activate", arity = 3} in
            if hasReal userAct then SOME userAct else NONE
          end
        else
          let
            fun tryMods [] = NONE
              | tryMods (m :: ms) =
                  let val cand : W.pi = {module = m, name = #name pi, arity = #arity pi} in
                    if extModAllowed (opts, m, #name pi, #arity pi) andalso hasReal cand then
                      SOME cand
                    else tryMods ms
                  end
          in
            tryMods autoExtMods
          end

      val resolvedStubProcs : W.proc list =
        List.mapPartial
          (fn k =>
            if Option.isSome (StringMap.find (!realMap, k)) then NONE
            else
              case StringMap.find (!stubMap, k) of
                NONE => NONE
              | SOME stubP =>
                  let val pi = #pi stubP in
                    if W.piEq (pi, callCompiled2Pi) then NONE
                    else
                      let val userCand : W.pi = {module = "user", name = #name pi, arity = #arity pi} in
                        if #module pi <> "user" andalso hasReal userCand
                           andalso (#moduleMode opts = M.Quintus orelse isBootIsoPi userCand) then
                          SOME (mkTrampoline (pi, userCand))
                        else
                          case findExtFallback pi of
                            SOME tgt => SOME (mkTrampoline (pi, tgt))
                          | NONE =>
                              if String.size (#name pi) > 0
                                 andalso String.sub (#name pi, 0) = #"$"
                                 andalso Option.isSome (StringMap.find (builtinSet, #name pi)) then
                                SOME (mkBuiltinBridge (pi, #name pi))
                              else
                                (case #unknown opts of
                                   C.UnknownFail => SOME (mkFailStub pi)
                                 | C.UnknownError =>
                                     if #standalone opts then SOME stubP
                                     else SOME (mkDynamicUnknownStub pi))
                      end
                  end)
          (List.rev (!stubOrderRev))

      val allRealProcs =
        List.map (fn k => valOf (StringMap.find (!realMap, k))) (List.rev (!realOrderRev))

      (* Optional `-g GOAL` driver proc appended at the end of `#init` *)
      val (driverProcs, driverInits) =
        case queryRawPiOpt of
          NONE => ([], [])
        | SOME rawQPi =>
            let
              val remappedQPi : W.pi =
                if isPrivateHelperName (#name rawQPi) then
                  {module = #module rawQPi,
                   name = "$u" ^ Int.toString queryUnitIdx ^ "$" ^ #name rawQPi,
                   arity = #arity rawQPi}
                else rawQPi
              val dp =
                makeQueryDriverProc (atoms, #standalone opts, #allSolutions opts, remappedQPi, queryVars)
            in
              ([dp], [queryDriverPi])
            end

      val allInits = List.rev (!initPisRev) @ driverInits
      val atomVec = PlTerm.atomTableToVector atoms
      val functorVec = PlTerm.functorTableToVector functors

      val finalProg =
        if !Pass.level >= 2 then
          let
            val preProg : W.program = {
              atoms = atomVec,
              functors = functorVec,
              procs = allRealProcs @ resolvedStubProcs @ driverProcs,
              init = allInits
            }
            val preOpt = C.optimizeProgram ([], preProg)
            fun procUsesMeta (p : W.proc) : bool =
              List.exists (fn (b : W.block) =>
                List.exists (fn ins =>
                  case ins of
                    W.Call (q, _, _) =>
                      isSystemMetaPi q orelse W.piEq (q, callCompiled2Pi)
                      orelse W.piEq (q, callDynamic2Pi) orelse W.piEq (q, userCall1Pi)
                  | W.Execute (q, _) =>
                      isSystemMetaPi q orelse W.piEq (q, callCompiled2Pi)
                      orelse W.piEq (q, callDynamic2Pi) orelse W.piEq (q, userCall1Pi)
                  | W.DirectCall (q, _, _) =>
                      isSystemMetaPi q orelse W.piEq (q, callCompiled2Pi)
                      orelse W.piEq (q, callDynamic2Pi) orelse W.piEq (q, userCall1Pi)
                  | _ => false) (#instrs b)) (#blocks p)
            fun procUsesRep (p : W.proc) : bool =
              List.exists (fn (b : W.block) =>
                List.exists (fn ins =>
                  case ins of
                    W.Call (q, _, _) => W.piEq (q, repeatPi)
                  | W.Execute (q, _) => W.piEq (q, repeatPi)
                  | W.DirectCall (q, _, _) => W.piEq (q, repeatPi)
                  | _ => false) (#instrs b)) (#blocks p)
            val reallyNeedsMeta = List.exists procUsesMeta (#procs preOpt)
            val reallyNeedsRep = reallyNeedsMeta orelse List.exists procUsesRep (#procs preOpt)
            val mergedPre : W.program =
              if reallyNeedsMeta then
                let
                  val metaProcs =
                    synthesizeUnifiedMetaCall
                      (opts, atoms, functors, entryModule, units, modImports,
                       allRealProcs, hasBootCallDynamic, hasCallCompiledStub)
                  val repProcs = if reallyNeedsRep then [makeRepeatProc ()] else []
                in
                  {atoms = PlTerm.atomTableToVector atoms,
                   functors = PlTerm.functorTableToVector functors,
                   procs = allRealProcs @ resolvedStubProcs @ metaProcs @ repProcs @ driverProcs,
                   init = allInits}
                end
              else
                let
                  val repProcs = if reallyNeedsRep then [makeRepeatProc ()] else []
                in
                  {atoms = #atoms preOpt,
                   functors = #functors preOpt,
                   procs = #procs preOpt @ repProcs,
                   init = allInits}
                end
            val annProg = finalizeAnnotations (#enableDirectCalls opts, mergedPre)
          in
            C.optimizeProgram ([], annProg)
          end
        else
          let
            (* Unified meta-call + `$call_compiled/2` + `$repeat/0` *)
            val metaProcs =
              if !needsMetaCall orelse hasCallCompiledStub then
                (needsRepeat := true;
                 synthesizeUnifiedMetaCall
                   (opts, atoms, functors, entryModule, units, modImports,
                    allRealProcs, hasBootCallDynamic, hasCallCompiledStub))
              else []
            val repeatProcs = if !needsRepeat then [makeRepeatProc ()] else []
            val mergedRaw : W.program = {
              atoms = PlTerm.atomTableToVector atoms,
              functors = PlTerm.functorTableToVector functors,
              procs = allRealProcs @ resolvedStubProcs @ metaProcs @ repeatProcs @ driverProcs,
              init = allInits
            }
          in
            finalizeAnnotations (#enableDirectCalls opts, mergedRaw)
          end
    in
      (finalProg, queryVars)
    end

  (* ---- High-level build entry point ---- *)

  fun buildProgram (opts : O.options, progName : string, files : string list) : build_result =
    let
      val {units, entryModule, entryOps, entryImports, modImports, storeDir, readLayers} =
        buildUnits (opts, progName, files)
      val (prog, queryVars) =
        joinWamPrograms (opts, units, entryModule, entryOps, entryImports, modImports)
      val allIfaces = List.map #iface units
    in
      {units = units,
       entryModule = entryModule,
       entryOps = entryOps,
       entryImports = entryImports,
       allIfaces = allIfaces,
       program = prog,
       queryVars = queryVars,
       storeDir = storeDir,
       readLayers = readLayers}
    end

  (* ---- Compiling a validated `Wam.program` to `.rbc` bytecode ---- *)

  fun memoFits (opts : O.options) : bool =
    StoreCli.memoFits {whole = #whole opts}

  fun compileToBytecode
      {opts : O.options, progName : string, entryModule : string, prog : W.program,
       storeDir : string option, readLayers : string list, out : string} : unit =
    let
      val target = !CompilerSettings.target
      val () = StoreCli.setTargetOpcodes target

      val (supportOpt, supportDigest) =
        if #standalone opts then (NONE, "standalone")
        else
          let
            val supRoot = findSupportDir (opts, progName)
            val supDir = pathJoin (supRoot, target)
            val layer = SupportAbi.loadDir supDir
            val digest = Pickle.hash (SupportAbi.formatManifest layer)
          in
            (SOME layer, digest)
          end

      val codeConfig = St.codeConfiguration (opts, supportDigest)
      val codeSettings = St.codeSettings (opts, supportDigest)
      val canMemo = memoFits opts andalso (Option.isSome storeDir orelse not (null readLayers))
      val linkKey =
        if canMemo orelse #verifyStore opts then
          St.key ("link", [("wam", Pickle.hash (I.encodeWam prog))])
        else ""

      fun sayLink (what : string) : unit =
        if #showUnits opts then eprint ("rprolog: link: " ^ what ^ "\n") else ()

      fun produce () : unit =
        let
          val attvarHookPi : W.pi = {module = "attvar", name = "$run_attr_wakeup", arity = 3}
          val wakeupHookOpt =
            if Option.isSome (W.findProc (prog, attvarHookPi)) then SOME attvarHookPi else NONE
          val lowerOpts : WamToMid.options = {
            standalone = #standalone opts,
            support = supportOpt,
            builtins = [],
            importedProcs = [],
            occursCheck = #occursCheck opts,
            swiMode = O.isSwiRuntime opts,
            entry = WamToMid.EntryInit,
            reportOutcome = false,
            wakeupHook = wakeupHookOpt
          }
          val () =
            if Pass.asked (Pass.dumpAfter, "wamtmid") then
              ignore (Pass.stage {
                name = "wamtmid",
                showIn = NONE,
                show = fn (l : WamToMid.lowered) => MidText.show (#mid l),
                check = fn _ => (),
                size = fn (l : WamToMid.lowered) => Mid.size (#mid l)
              } WamToMid.lower (lowerOpts, prog))
            else ()
        in
          case supportOpt of
            NONE =>
              let val code = WamToMid.compileWhole (lowerOpts, prog) in
                Emit.writeFileAs (MidPipeline.fingerprint (), out, code)
              end
          | SOME layer =>
              let
                val cfgSpec : WamToMid.config_spec = {
                  swiMode = O.isSwiRuntime opts,
                  quintusMode = (#moduleMode opts = M.Quintus),
                  unknownFail = (#unknown opts = C.UnknownFail),
                  occursCheck = #occursCheck opts,
                  entryModule = entryModule,
                  extensions =
                    sortBy String.compare
                      (List.filter (fn e => O.hasExt (opts, e))
                         ["attvar", "chr", "clpb", "clpfd", "clpq", "clpr",
                          "delimited", "rationals", "swi-dicts", "swi-strings", "tabling"])
                }
                val mainUnit =
                  WamToMid.compileWholeWithSupport (
                    {identity = "rprolog:main", lower = lowerOpts, config = cfgSpec},
                    prog)
              in
                SupportAbi.linkWithSupport {
                  supportUnits = SupportAbi.units layer,
                  prologUnits = [mainUnit],
                  target = target,
                  out = out
                }
              end
        end
    in
      StoreCli.withLinkMemo {
        memoFits = canMemo,
        verify = #verifyStore opts,
        out = out,
        find = fn () => St.lookupLink {
          storeDir = storeDir,
          readLayers = readLayers,
          config = codeConfig,
          key = linkKey,
          lintLevel = St.codeLintLevel (),
          verify = false,
          onVerifyError = Error
        },
        verifyFind = fn () => St.lookupLink {
          storeDir = storeDir,
          readLayers = readLayers,
          config = codeConfig,
          key = linkKey,
          lintLevel = St.codeLintLevel (),
          verify = true,
          onVerifyError = Error
        },
        store = fn b => St.storeLink {
          storeDir = storeDir,
          settings = codeSettings,
          config = codeConfig,
          key = linkKey,
          lintLevel = St.codeLintLevel (),
          bytes = b
        },
        produce = produce,
        onMismatch = fn () => Error "--verify-store: linked bytecode differs from store entry",
        say = sayLink
      };
      MidNative.write (out, Error)
    end

  (* ---- Precompiled stdlib (`.pli`/`.rbu`/`RLB1`) and per-unit `.rbu` pipeline ---- *)

  fun mkdirp (dir : string) : unit =
    if dir = "" orelse dirExists dir then ()
    else
      let val parent = OS.Path.dir dir in
        if parent <> "" andalso parent <> dir then mkdirp parent else ();
        (OS.FileSys.mkDir dir) handle OS.SysErr _ =>
          if dirExists dir then () else raise Error ("cannot create directory: " ^ dir)
      end

  fun midSettingsTag () : string =
    Pickle.hash (String.concatWith "\n"
      (List.map (fn (k, v) => k ^ "=" ^ v) (MidPipeline.codeSettings ())))

  fun unitStem (unitId : string) : string =
    String.translate (fn #"/" => "_" | #":" => "_" | c => str c) unitId

  fun findStdlibDir (opts : O.options, progName : string) : string option =
    if #noStdlib opts then NONE
    else
      case #stdlibDir opts of
        SOME d => SOME d
      | NONE =>
          let
            val baseDir = OS.Path.dir progName
            val candidates =
              ["bin/rprolog.stdlib.layer",
               pathJoin (baseDir, "rprolog.stdlib.layer"),
               pathJoin (baseDir, "../lib/rprolog/rprolog.stdlib.layer")]
          in
            List.find (fn d =>
              fileExists (pathJoin (d, "manifest.tsv"))
              orelse fileExists (pathJoin (d, "registers/base_iso.rbl"))
              orelse fileExists (pathJoin (d, "stack/base_iso.rbl"))) candidates
          end

  fun resolveTargetStdlibDir (opts : O.options, progName : string, target : string) : string option =
    case findStdlibDir (opts, progName) of
      NONE => NONE
    | SOME root =>
        let val tgtDir = pathJoin (root, target) in
          if dirExists tgtDir then SOME tgtDir else NONE
        end

  type stdlib_desc = {
    unitName : string,
    modName : string,
    relPath : string,
    isExt : bool
  }

  val allStdlibDescs : stdlib_desc list = [
    {unitName = "iso/boot", modName = "user", relPath = "iso/boot.pl", isExt = false},
    {unitName = "iso/iso_modules", modName = "user", relPath = "iso/iso_modules.pl", isExt = false},
    {unitName = "ext/attvar", modName = "attvar", relPath = "ext/attvar.pl", isExt = true},
    {unitName = "ext/coroutining", modName = "coroutining", relPath = "ext/coroutining.pl", isExt = true},
    {unitName = "ext/tabling", modName = "tabling", relPath = "ext/tabling.pl", isExt = true},
    {unitName = "ext/chr", modName = "chr", relPath = "ext/chr.pl", isExt = true},
    {unitName = "ext/swi", modName = "swi", relPath = "ext/swi.pl", isExt = true}
  ]

  fun stdlibDescsForOptions (opts : O.options) : stdlib_desc list =
    let
      val base = [
        {unitName = "iso/boot", modName = "user", relPath = "iso/boot.pl", isExt = false},
        {unitName = "iso/iso_modules", modName = "user", relPath = "iso/iso_modules.pl", isExt = false}
      ]
      val att =
        if O.needsAttvar opts then [
          {unitName = "ext/attvar", modName = "attvar", relPath = "ext/attvar.pl", isExt = true},
          {unitName = "ext/coroutining", modName = "coroutining", relPath = "ext/coroutining.pl", isExt = true}
        ] else []
      val tbl =
        if O.hasExt (opts, "tabling") then [
          {unitName = "ext/tabling", modName = "tabling", relPath = "ext/tabling.pl", isExt = true}
        ] else []
      val chr =
        if O.hasExt (opts, "chr") then [
          {unitName = "ext/chr", modName = "chr", relPath = "ext/chr.pl", isExt = true}
        ] else []
      val swi =
        if O.hasExt (opts, "swi-strings") orelse O.hasExt (opts, "swi-dicts")
           orelse O.hasExt (opts, "rationals") then [
          {unitName = "ext/swi", modName = "swi", relPath = "ext/swi.pl", isExt = true}
        ] else []
    in
      base @ att @ tbl @ chr @ swi
    end

  fun isAllSwiStdlib (opts : O.options) : bool =
    O.needsAttvar opts
    andalso O.hasExt (opts, "tabling")
    andalso O.hasExt (opts, "chr")
    andalso O.hasExt (opts, "swi-strings")
    andalso O.hasExt (opts, "swi-dicts")
    andalso O.hasExt (opts, "rationals")

  fun isPureIsoStdlib (opts : O.options) : bool =
    not (O.needsAttvar opts)
    andalso not (O.hasExt (opts, "tabling"))
    andalso not (O.hasExt (opts, "chr"))
    andalso not (O.hasExt (opts, "swi-strings"))
    andalso not (O.hasExt (opts, "swi-dicts"))
    andalso not (O.hasExt (opts, "rationals"))

  val perUnitBuiltinSet : unit StringMap.map =
    List.foldl (fn (nm, m) => StringMap.insert (m, nm, ())) StringMap.empty PlBuiltins.allBuiltinNames

  fun mkUnitTrampoline (pi : W.pi, target : W.pi) : W.proc =
    let
      val pb = newBuild pi
      val argRegs = List.tabulate (#arity pi, fn i => i)
    in
      bAddBlock (pb, 0, [W.Execute (target, argRegs)]);
      bFinish (pb, 0, W.Nondet, false, false)
    end

  fun mkUnitBuiltinBridge (pi : W.pi, bName : string) : W.proc =
    let
      val pb = newBuild pi
      val argRegs = List.tabulate (#arity pi, fn i => i)
    in
      bAddBlock (pb, 0, [W.Builtin (bName, argRegs, NONE), W.Proceed]);
      bFinish (pb, 0, W.Semidet, true, false)
    end

  fun mkRuntimeDispatchStub (atoms : PlTerm.atom_table, functors : PlTerm.functor_table, pi : W.pi) : W.proc =
    let
      fun iAtom s = PlTerm.internAtom (atoms, s)
      fun iFun (nm, ar) = PlTerm.internFunctor (functors, iAtom nm, ar)
      val pb = newBuild pi
      val ar = #arity pi
      val argRegs = List.tabulate (ar, fn i => i)
      val rMod = bReg pb
      val rGoal = bReg pb
      val mkGoal =
        if ar = 0 then W.PutAtom (rGoal, iAtom (#name pi))
        else W.PutStr (rGoal, iFun (#name pi, ar), argRegs)
    in
      bAddBlock (pb, 0, [
        W.PutAtom (rMod, iAtom (#module pi)),
        mkGoal,
        W.Execute (metaCallOpaque2Pi, [rMod, rGoal])
      ]);
      bFinish (pb, 0, W.Nondet, false, false)
    end

  fun exportedPisOfIface (iface : M.iface) : W.pi list =
    List.map (fn ({name, arity}, _) => {module = #name iface, name = name, arity = arity}) (#exportedPreds iface)

  fun buildAliasesForModule (modName : string, modImports : (string * M.import_spec list) list,
                             exportedPreds : (M.pi * M.qual_pi) list)
      : WamToMid.meta_alias list =
    let
      val imps =
        case List.find (fn (m, _) => m = modName) modImports of
          SOME (_, xs) => xs
        | NONE => []
      val expSet : unit StringMap.map =
        List.foldl (fn ((p, _), m) =>
          StringMap.insert (m, piKey {module = modName, name = #name p, arity = #arity p}, ()))
          StringMap.empty exportedPreds
      val fromImps =
        List.mapPartial
          (fn M.ImportPred ip =>
                let
                  val lpi : W.pi = {module = modName, name = #localName ip, arity = #arity ip}
                  val isExp = Option.isSome (StringMap.find (expSet, piKey lpi))
                in
                  SOME {
                    aliasMod = modName,
                    aliasName = #localName ip,
                    arity = #arity ip,
                    tgtMod = #module (#origin ip),
                    tgtName = #name (#origin ip),
                    exported = isExp
                  }
                end
            | M.ImportOp _ => NONE) imps
      val impSeen =
        List.foldl (fn (a : WamToMid.meta_alias, m) =>
          StringMap.insert (m, #aliasMod a ^ ":" ^ #aliasName a ^ "/" ^ Int.toString (#arity a), ()))
          StringMap.empty fromImps
      val fromReexps =
        List.mapPartial
          (fn (p : M.pi, orig : M.qual_pi) =>
            if #module orig = modName andalso #name orig = #name p then NONE
            else
              let val k = modName ^ ":" ^ #name p ^ "/" ^ Int.toString (#arity p) in
                if Option.isSome (StringMap.find (impSeen, k)) then NONE
                else SOME {
                  aliasMod = modName,
                  aliasName = #name p,
                  arity = #arity p,
                  tgtMod = #module orig,
                  tgtName = #name orig,
                  exported = true
                }
              end) exportedPreds
      val raw = fromImps @ fromReexps
    in
      sortBy (fn (a, b) =>
        case String.compare (#aliasMod a, #aliasMod b) of
          EQUAL => (case String.compare (#aliasName a, #aliasName b) of
                      EQUAL => Int.compare (#arity a, #arity b)
                    | ord => ord)
        | ord => ord) raw
    end

  fun importedOfExported (exps : WamToMid.exported_proc list) : WamToMid.imported_proc list =
    List.map (fn ep => {
      pi = #pi ep,
      cpsKey = #cpsKey ep,
      directKey = #directKey ep,
      det = #det ep
    }) exps

  fun preparePerUnitWam
      {opts : O.options, isStdlibUnit : bool, synthesizeMetaCall : bool, isBootInit : bool,
       unitName : string, rawWam : W.program,
       defPis : W.pi list, bootIsoPis : W.pi list, importedProcs : WamToMid.exported_proc list,
       allowAutoExt : bool, quintusCompat : bool} : W.program =
    let
      val atoms = PlTerm.atomTableFromVector (#atoms rawWam)
      val functors = PlTerm.functorTableFromVector (#functors rawWam)
      fun iAtom s = PlTerm.internAtom (atoms, s)
      fun iFun (nm, ar) = PlTerm.internFunctor (functors, iAtom nm, ar)

      val impMap : WamToMid.exported_proc StringMap.map =
        List.foldl (fn (ep : WamToMid.exported_proc, m) => StringMap.insert (m, piKey (#pi ep), ep))
                   StringMap.empty importedProcs
      fun hasImp (pi : W.pi) = Option.isSome (StringMap.find (impMap, piKey pi))

      val bootSet : unit StringMap.map =
        List.foldl (fn (pi : W.pi, m) => StringMap.insert (m, piKey pi, ()))
                   StringMap.empty bootIsoPis
      fun isBootPi (pi : W.pi) = Option.isSome (StringMap.find (bootSet, piKey pi))

      val (realProcs0Raw, stubProcs) =
        List.partition
          (fn (p : W.proc) => not (isSynthesizedUndefinedStub (#atoms rawWam, #functors rawWam, defPis, p)))
          (#procs rawWam)

      (* Strip per-unit PlCompile-synthesized meta/repeat/call_compiled procedures when
         this unit delegates to the decoupled shared $meta_call family (iso/boot or first unit). *)
      val realProcs0 =
        if synthesizeMetaCall then realProcs0Raw
        else
          List.filter
            (fn (p : W.proc) =>
              not (isSystemMetaPi (#pi p) orelse W.piEq (#pi p, repeatPi) orelse W.piEq (#pi p, callCompiled2Pi)))
            realProcs0Raw

      val localSet : unit StringMap.map =
        List.foldl (fn (p : W.proc, m) => StringMap.insert (m, piKey (#pi p), ()))
                   StringMap.empty realProcs0
      fun hasLocalOrImp (pi : W.pi) =
        Option.isSome (StringMap.find (localSet, piKey pi)) orelse hasImp pi

      val hasBootCallDyn = hasLocalOrImp callDynamic2Pi
      val userCall1Pi : W.pi = {module = "user", name = "call", arity = 1}

      val realProcs =
        List.map (fn (p : W.proc) =>
          if isBootInit andalso W.piEq (#pi p, userCall1Pi) then
            let val pb = newBuild userCall1Pi in
              bAddBlock (pb, 0, [W.Execute (metaCall1Pi, [0])]);
              bFinish (pb, 0, W.Nondet, false, false)
            end
          else if hasBootCallDyn andalso #dynamic p then
            let
              val pi = #pi p
              val ar = #arity pi
              val pb = newBuild pi
              val rMod = bReg pb
              val rGoal = bReg pb
              val mkGoal =
                if ar = 0 then W.PutAtom (rGoal, iAtom (#name pi))
                else W.PutStr (rGoal, iFun (#name pi, ar), List.tabulate (ar, fn i => i))
              val () = bAddBlock (pb, 0, [
                W.PutAtom (rMod, iAtom (#module pi)),
                mkGoal,
                W.Execute (callDynamic2Pi, [rMod, rGoal])
              ])
            in
              bFinish (pb, 0, W.Nondet, false, true)
            end
          else p) realProcs0

      fun extTarget (pi : W.pi) : W.pi option =
        if not allowAutoExt then NONE
        else if (isStdlibUnit orelse O.hasExt (opts, "chr"))
                andalso #module pi = "chr" andalso #name pi = "$chr_activate"
                andalso #arity pi = 3 then
          let val uAct : W.pi = {module = "user", name = "$chr_activate", arity = 3} in
            if hasLocalOrImp uAct then SOME uAct else NONE
          end
        else
          let
            fun tryM [] = NONE
              | tryM (m :: ms) =
                  let val cand : W.pi = {module = m, name = #name pi, arity = #arity pi} in
                    if (isStdlibUnit orelse extModAllowed (opts, m, #name pi, #arity pi))
                       andalso hasLocalOrImp cand then SOME cand
                    else tryM ms
                  end
          in
            tryM autoExtMods
          end

      val resolvedStubs =
        List.mapPartial
          (fn (stubP : W.proc) =>
            let val pi = #pi stubP in
              if hasLocalOrImp pi then NONE
              else if isSystemMetaPi pi orelse W.piEq (pi, repeatPi) orelse W.piEq (pi, callCompiled2Pi) then
                NONE
              else
                let val userCand : W.pi = {module = "user", name = #name pi, arity = #arity pi} in
                  if #module pi <> "user" andalso hasLocalOrImp userCand
                     andalso (quintusCompat orelse isBootPi userCand) then
                    SOME (mkUnitTrampoline (pi, userCand))
                  else
                    case extTarget pi of
                      SOME tgt => SOME (mkUnitTrampoline (pi, tgt))
                    | NONE =>
                        if String.size (#name pi) > 0
                           andalso String.sub (#name pi, 0) = #"$"
                           andalso Option.isSome (StringMap.find (perUnitBuiltinSet, #name pi)) then
                          SOME (mkUnitBuiltinBridge (pi, #name pi))
                        else
                          SOME (mkRuntimeDispatchStub (atoms, functors, pi))
                end
            end) stubProcs

      val cleanProcs = realProcs @ resolvedStubs
      val cleanWam : W.program = {
        atoms = PlTerm.atomTableToVector atoms,
        functors = PlTerm.functorTableToVector functors,
        procs = cleanProcs,
        init = #init rawWam
      }
      val finalWam = finalizeAnnotations (#enableDirectCalls opts, cleanWam)
      val finalProcs = #procs finalWam
      val () =
        if Pass.linting' 0 then
          let
            fun mkDummyLintProc (pi : W.pi, det : W.det) : W.proc = {
              pi = pi,
              det = det,
              shift_free = false,
              dynamic = false,
              arity = #arity pi,
              nregs = #arity pi,
              entry = 0,
              blocks = [{label = 0, instrs = [W.Fail]}]
            }
            val present0 =
              List.foldl (fn (p : W.proc, m) => StringMap.insert (m, piKey (#pi p), ()))
                         StringMap.empty finalProcs
            val synthMetaPis = [
              repeatPi, metaCall1Pi, metaCallOpaque2Pi, metaCallCut3Pi,
              metaCallExpOpaque2Pi, metaCallExpCut3Pi, callCompiled2Pi
            ]
            val (impDummies, present1) =
              List.foldl
                (fn (ep : WamToMid.exported_proc, (acc, seen)) =>
                  let val k = piKey (#pi ep) in
                    if Option.isSome (StringMap.find (seen, k)) then (acc, seen)
                    else (mkDummyLintProc (#pi ep, #det ep) :: acc, StringMap.insert (seen, k, ()))
                  end)
                ([], present0) importedProcs
            val (allDummies, _) =
              List.foldl
                (fn (pi : W.pi, (acc, seen)) =>
                  let val k = piKey pi in
                    if Option.isSome (StringMap.find (seen, k)) then (acc, seen)
                    else (mkDummyLintProc (pi, W.Nondet) :: acc, StringMap.insert (seen, k, ()))
                  end)
                (impDummies, present1) synthMetaPis
            val lintWam : W.program = {
              atoms = #atoms finalWam,
              functors = #functors finalWam,
              procs = finalProcs @ List.rev allDummies,
              init = #init finalWam
            }
          in
            WL.check lintWam
          end
        else ()
    in
      finalWam
    end

  fun lowerBuiltUnit
      {unitName : string, modName : string, wam : W.program, defPis : W.pi list,
       exportedPis : W.pi list, aliases : WamToMid.meta_alias list,
       isBootInit : bool, isBootIso : bool, initRuntime : bool, synthesizeMetaCall : bool,
       enableDirectCalls : bool, supportLayer : SupportAbi.layer,
       accExported : WamToMid.exported_proc list, bootIsoPis : W.pi list,
       opts : O.options, isStdlibUnit : bool}
      : Link.unitCode * WamToMid.exported_proc list =
    let
      val allowAutoExt = isStdlibUnit orelse not (#strictIso opts)
      val quintusCompat = not isStdlibUnit andalso #moduleMode opts = M.Quintus
      val cleanProg =
        preparePerUnitWam {
          opts = opts,
          isStdlibUnit = isStdlibUnit,
          synthesizeMetaCall = synthesizeMetaCall,
          isBootInit = isBootInit,
          unitName = unitName,
          rawWam = wam,
          defPis = defPis,
          bootIsoPis = bootIsoPis,
          importedProcs = accExported,
          allowAutoExt = allowAutoExt,
          quintusCompat = quintusCompat
        }
      val attvarHookPi : W.pi = {module = "attvar", name = "$run_attr_wakeup", arity = 3}
      val hasLocalAttvarHook = Option.isSome (W.findProc (cleanProg, attvarHookPi))
      val wakeupHookOpt = if hasLocalAttvarHook then SOME attvarHookPi else NONE
      val lowerOpts : WamToMid.options = {
        standalone = false,
        support = SOME supportLayer,
        builtins = [],
        importedProcs = importedOfExported accExported,
        occursCheck = PlTerm.OccursFalse,
        swiMode = false,
        entry = if isBootInit then WamToMid.EntryInit else WamToMid.EntryLibrary,
        reportOutcome = false,
        wakeupHook = wakeupHookOpt
      }
      val umeta : WamToMid.unit_meta = {
        initRuntime = initRuntime,
        bootIso = isBootIso,
        autoExt = isStdlibUnit andalso strMember (modName, autoExtMods),
        exportedPis = exportedPis,
        aliases = aliases,
        synthesizeMetaCall = synthesizeMetaCall
      }
    in
      WamToMid.compileUnitWithMeta ({identity = unitName, lower = lowerOpts}, umeta, cleanProg)
    end

  fun mergeExportedProcs (acc : WamToMid.exported_proc list, exps : WamToMid.exported_proc list)
      : WamToMid.exported_proc list =
    let
      val seen = List.foldl (fn (ep : WamToMid.exported_proc, m) => StringMap.insert (m, piKey (#pi ep), ep))
                            StringMap.empty acc
      val updated = List.foldl (fn (ep : WamToMid.exported_proc, m) => StringMap.insert (m, piKey (#pi ep), ep))
                               seen exps
    in
      StringMap.foldr (op ::) [] updated
    end

  fun emitStdlib (opts : O.options, progName : string, outDir : string) : unit =
    let
      val shareDir = findShareDir (opts, progName)
      val supRoot = findSupportDir (opts, progName)
      val savedTarget = !CompilerSettings.target
      val () = CompilerSettings.target := "registers" (* temporary normalize *)
      val () = CompilerSettings.target := savedTarget

      val tgtList =
        let
          val avail =
            List.filter (fn t => fileExists (pathJoin (pathJoin (supRoot, t), "units"))) ["registers", "stack"]
        in
          if null avail then [!CompilerSettings.target] else avail
        end

      val isoModCfg : M.config = {
        mode = M.Iso13211_2,
        parserState = PlParser.strictIsoState,
        libraryPaths = [pathJoin (shareDir, "iso")],
        loadFile = fn p => tryReadFile p
      }
      val extModCfg : M.config = {
        mode = M.Quintus,
        parserState = PlParser.swiState,
        libraryPaths = [pathJoin (shareDir, "ext"), pathJoin (shareDir, "iso")],
        loadFile = fn p => tryReadFile p
      }

      (* Compile all stdlib modules to WAM first (target-independent) *)
      val stdlibSources : (stdlib_desc * string * M.resolved_module * W.program * W.pi list) list =
        List.mapPartial
          (fn d =>
            let val fullPath = pathJoin (shareDir, #relPath d) in
              if not (fileExists fullPath) then NONE
              else
                let
                  val src = readFile fullPath
                  val srcHash = Pickle.hash src
                  val cfg = if #isExt d then extModCfg else isoModCfg
                  val mExt = if #isExt d then M.allExtFlags else M.strictIsoExtFlags
                  val res = M.resolveSourceWith (cfg, mExt, fullPath, src)
                  val rm =
                    case M.findModule (res, #modName d) of
                      SOME m => m
                    | NONE =>
                        case #modules res of
                          m :: _ => m
                        | [] => raise Error ("stdlib file " ^ fullPath ^ " produced no module")
                  val (wam, defPis) = compileOneModule (opts, cfg, rm, not (#isExt d), #isExt d)
                in
                  SOME (d, srcHash, rm, wam, defPis)
                end
            end) allStdlibDescs

      val () = mkdirp outDir
      val manifestRowsRev : string list ref = ref []

      fun emitForTarget (tgt : string) : unit =
        let
          val () = CompilerSettings.target := tgt
          val () = StoreCli.setTargetOpcodes tgt
          val fp = MidPipeline.fingerprint ()
          val supDir = pathJoin (supRoot, tgt)
          val supLayer = SupportAbi.loadDir supDir
          val (supUnits, _) = MidSupport.parted (SupportAbi.units supLayer)   (* the end comes behind the base *)
          val supDig = Pickle.hash (SupportAbi.formatManifest supLayer)
          val tgtDir = pathJoin (outDir, tgt)
          val () = mkdirp tgtDir

          val accExp : WamToMid.exported_proc list ref = ref []
          val bootIsoPisRev : W.pi list ref = ref []
          val isoRbusRev : Link.unitCode list ref = ref []
          val isoHashesRev : string list ref = ref []
          val swiRbusRev : Link.unitCode list ref = ref []
          val swiHashesRev : string list ref = ref []

          val () =
            List.app
              (fn (d : stdlib_desc, srcHash : string, rm : M.resolved_module, wam : W.program, defPis : W.pi list) =>
                let
                  val uName = #unitName d
                  val isBootInit = (uName = "iso/boot")
                  val isBootIso = not (#isExt d)
                  val (uc, exps) =
                    lowerBuiltUnit {
                      unitName = uName,
                      modName = #modName d,
                      wam = wam,
                      defPis = defPis,
                      exportedPis = exportedPisOfIface (#iface rm),
                      aliases = [],
                      isBootInit = isBootInit,
                      isBootIso = isBootIso,
                      initRuntime = isBootInit,
                      synthesizeMetaCall = isBootInit,
                      enableDirectCalls = #enableDirectCalls opts,
                      supportLayer = supLayer,
                      accExported = !accExp,
                      bootIsoPis = !bootIsoPisRev,
                      opts = opts,
                      isStdlibUnit = true
                    }
                  val stem = unitStem uName
                  val rbuPath = pathJoin (tgtDir, stem ^ ".rbu")
                  val pliPath = pathJoin (tgtDir, stem ^ ".pli")
                  val rbuBytes = String.concat (UnitFile.chunks (fp, uc))
                  val codeHash = Pickle.hash rbuBytes
                  val meta : I.stdlib_meta = {
                    unitId = uName,
                    iface = #iface rm,
                    defPis = defPis,
                    exportedProcs = exps,
                    target = tgt,
                    optTag = midSettingsTag (),
                    enableDirect = #enableDirectCalls opts,
                    codeHash = codeHash
                  }
                  val pliBytes = I.encodeStdlibMeta meta
                in
                  UnitFile.write (rbuPath, fp, uc);
                  writeBytes (pliPath, pliBytes);
                  accExp := mergeExportedProcs (!accExp, exps);
                  if isBootIso then
                    (bootIsoPisRev := defPis @ (!bootIsoPisRev);
                     isoRbusRev := uc :: (!isoRbusRev);
                     isoHashesRev := codeHash :: (!isoHashesRev))
                  else ();
                  swiRbusRev := uc :: (!swiRbusRev);
                  swiHashesRev := codeHash :: (!swiHashesRev);
                  manifestRowsRev :=
                    (String.concatWith "\t" [tgt, uName, srcHash, stem ^ ".pli", stem ^ ".rbu", codeHash])
                    :: (!manifestRowsRev)
                end)
              stdlibSources

          val isoDigest = Pickle.hash (supDig ^ "\n" ^ String.concatWith "\n" (List.rev (!isoHashesRev)))
          val swiDigest = Pickle.hash (supDig ^ "\n" ^ String.concatWith "\n" (List.rev (!swiHashesRev)))
          val isoBasePath = pathJoin (tgtDir, "base_iso.rbl")
          val swiBasePath = pathJoin (tgtDir, "base_swi.rbl")
        in
          LinkBase.writePrelinkedBase {
            baseDigest = isoDigest,
            target = tgt,
            units = supUnits @ List.rev (!isoRbusRev),
            outPath = isoBasePath
          };
          LinkBase.writePrelinkedBase {
            baseDigest = swiDigest,
            target = tgt,
            units = supUnits @ List.rev (!swiRbusRev),
            outPath = swiBasePath
          }
        end

      val () = List.app emitForTarget tgtList
      val () = CompilerSettings.target := savedTarget
      val () = StoreCli.setTargetOpcodes savedTarget
      val manifestText = String.concat (List.map (fn r => r ^ "\n") (List.rev (!manifestRowsRev)))
    in
      FileIo.writeText (pathJoin (outDir, "manifest.tsv"), manifestText)
    end

  fun buildQueryWamUnit
      {opts : O.options, allIfaces : M.iface list, entryModule : string,
       entryOps : PlOp.table, entryImports : M.import_spec list}
      : (W.program * W.pi list * M.resolved_module option) option =
    case #goal opts of
      NONE => NONE
    | SOME goalSrc =>
        let
          val queryContextMod =
            case #moduleMode opts of
              M.Iso13211_2 => "user"
            | M.Quintus => entryModule
          val autoExtImports : M.import_spec list =
            if #strictIso opts then []
            else
              List.concat
                (List.mapPartial
                   (fn (iface : M.iface) =>
                     if strMember (#name iface, autoExtMods) then
                       SOME (List.mapPartial
                               (fn (p : M.pi, orig : M.qual_pi) =>
                                 if extModAllowed (opts, #name iface, #name p, #arity p) then
                                   SOME (M.ImportPred {
                                     fromModule = #name iface,
                                     origName = #name p,
                                     localName = #name p,
                                     arity = #arity p,
                                     origin = orig,
                                     span = PlSource.noSpan
                                   })
                                 else NONE)
                               (#exportedPreds iface))
                     else NONE)
                   allIfaces)
          val mergedImports =
            let
              fun hasLocal (nm, ar, imps) =
                List.exists (fn M.ImportPred ip => #localName ip = nm andalso #arity ip = ar
                              | M.ImportOp _ => false) imps
            in
              entryImports
              @ List.filter (fn M.ImportPred ip => not (hasLocal (#localName ip, #arity ip, entryImports))
                              | M.ImportOp _ => false) autoExtImports
            end
          fun stubModOfIface (iface : M.iface) : M.resolved_module =
            {name = #name iface,
             file = "",
             exports = List.map (fn (p, _) => M.ExportPred {name = #name p, arity = #arity p, isDcg = false, span = PlSource.noSpan})
                                (#exportedPreds iface),
             imports = if #name iface = queryContextMod then mergedImports else [],
             ops = if #name iface = queryContextMod then entryOps else #ops (O.parserState opts),
             exportedOps = #exportedOps iface,
             metaPreds = #exportedMeta iface,
             directives = [],
             preds =
               if #name iface = queryContextMod then
                 List.mapPartial
                   (fn M.ImportPred ip =>
                         SOME {pi = {name = #localName ip, arity = #arity ip},
                               qualified = #origin ip,
                               exported = false,
                               importedFrom = SOME (#origin ip),
                               isDynamic = false,
                               isMultifile = false,
                               isDiscontiguous = false,
                               isTransparent = false,
                               meta = NONE,
                               clauses = []}
                     | M.ImportOp _ => NONE) mergedImports
               else [],
             clauses = [],
             iface = iface}
          val ifaceMods =
            let
              val seen : string list ref = ref []
              val acc : M.resolved_module list ref = ref []
              fun addIf (iface : M.iface) =
                if strMember (#name iface, !seen) then ()
                else (seen := #name iface :: !seen; acc := stubModOfIface iface :: !acc)
            in
              List.app addIf allIfaces;
              if not (strMember (queryContextMod, !seen)) then
                addIf {name = queryContextMod, mode = #moduleMode opts, exportedPreds = [],
                       exportedOps = [], exportedMeta = [], dependencies = []}
              else ();
              List.rev (!acc)
            end
          val qResolved : M.resolved_program = {
            mode = #moduleMode opts,
            entryModule = queryContextMod,
            modules = ifaceMods,
            allClauses = [],
            initGoals = []
          }
          val qCfg : C.config = {
            moduleConfig = {
              mode = #moduleMode opts,
              parserState = {ops = entryOps, lexer = #lexer (O.parserState opts)},
              libraryPaths = [],
              loadFile = fn _ => NONE
            },
            enableIndexing = true,
            enableDirectCalls = false,
            enableSpans = false,
            expandDcg = true,
            expandTable = false,
            expandChr = false,
            unknown = C.UnknownError
          }
          val qExt = userCompileExtFlags (opts, false)
          val qr = C.compileWithQueryExt (qCfg, qExt, qResolved, goalSrc)
          val rawProg = #program qr
          val qDefPis =
            List.mapPartial
              (fn (p : W.proc) =>
                if isSynthesizedUndefinedStub (#atoms rawProg, #functors rawProg, [#queryPi qr], p) then NONE
                else SOME (#pi p))
              (#procs rawProg)
          val atoms = PlTerm.atomTableFromVector (#atoms rawProg)
          val functors = PlTerm.functorTableFromVector (#functors rawProg)
          val driverProc =
            makeQueryDriverProc (atoms, #standalone opts, #allSolutions opts, #queryPi qr, #vars qr)
          val combined : W.program = {
            atoms = PlTerm.atomTableToVector atoms,
            functors = PlTerm.functorTableToVector functors,
            procs = (#procs rawProg) @ [driverProc],
            init = (#init rawProg) @ [queryDriverPi]
          }
          val qRmOpt = M.findModule (qResolved, queryContextMod)
        in
          SOME (combined, queryDriverPi :: qDefPis, qRmOpt)
        end

  fun compileInputToBytecode
      {opts : O.options, progName : string, files : string list, out : string} : unit =
    if #standalone opts orelse (#whole opts andalso !Pass.level >= 2) then
      let
        val built = buildProgram (opts, progName, files)
        val prog =
          if Pass.asked (Pass.dumpAfter, "wam") then
            Pass.stage {
              name = "wam",
              showIn = NONE,
              show = WT.show,
              check = fn _ => (),
              size = fn (w : W.program) => List.length (#procs w)
            } (fn () => #program built) ()
          else #program built
      in
        compileToBytecode {
          opts = opts,
          progName = progName,
          entryModule = #entryModule built,
          prog = prog,
          storeDir = #storeDir built,
          readLayers = #readLayers built,
          out = out
        }
      end
    else
      let
        val target = !CompilerSettings.target
        val () = StoreCli.setTargetOpcodes target
        val fp = MidPipeline.fingerprint ()
        val supRoot = findSupportDir (opts, progName)
        val supDir = pathJoin (supRoot, target)
        val supportLayer = SupportAbi.loadDir supDir
        val supportDigest = Pickle.hash (SupportAbi.formatManifest supportLayer)
        val shareDir = findShareDir (opts, progName)

        val rootFile = case files of f :: _ => f | [] => "."
        val {storeDir, readLayers} =
          StoreCli.resolvePaths {
            storeFor = St.storeFor,
            store = #store opts,
            noStore = #noStore opts,
            layers = #layers opts,
            snapshot = #snapshot opts,
            whole = #whole opts,
            root = rootFile
          }
        val verify = #verifyStore opts
        val canMemo = memoFits opts andalso (Option.isSome storeDir orelse not (null readLayers))

        (* Check if precompiled stdlib .pli / .rbu / .rbl matches current options & target;
           --native makes its code of the units compiled here (MidNative) *)
        val activeDescs = stdlibDescsForOptions opts
        val precompiledOpt :
              (string * (stdlib_desc * I.stdlib_meta * Link.unitCode option) list * (string * string) option * string) option =
          if #whole opts orelse verify orelse #noStdlib opts orelse !CompilerSettings.native then NONE
          else
            case resolveTargetStdlibDir (opts, progName, target) of
              NONE => NONE
            | SOME stdlibTgtDir =>
                let
                  fun loadOne (d : stdlib_desc) =
                    let
                      val stem = unitStem (#unitName d)
                      val pliPath = pathJoin (stdlibTgtDir, stem ^ ".pli")
                      val rbuPath = pathJoin (stdlibTgtDir, stem ^ ".rbu")
                    in
                      if not (fileExists pliPath andalso fileExists rbuPath) then NONE
                      else
                        let
                          val meta = I.decodeStdlibMeta (bytesOf pliPath)
                        in
                          if #unitId meta = #unitName d
                             andalso #target meta = target
                             andalso #optTag meta = midSettingsTag ()
                             andalso #enableDirect meta = (#enableDirectCalls opts) then
                            SOME (d, meta, NONE)
                          else NONE
                        end
                    end
                    handle I.Bad _ => NONE | IO.Io _ => NONE

                  val loaded = List.mapPartial loadOne activeDescs
                in
                  if List.length loaded <> List.length activeDescs then NONE
                  else
                    let
                      val stdlibDig =
                        Pickle.hash (supportDigest ^ "\n"
                          ^ String.concatWith "\n" (List.map (fn (_, m, _) => #codeHash m) loaded))
                      val isoBase = pathJoin (stdlibTgtDir, "base_iso.rbl")
                      val swiBase = pathJoin (stdlibTgtDir, "base_swi.rbl")
                      val baseOpt =
                        if isPureIsoStdlib opts andalso fileExists isoBase
                           andalso EmitBase.baseHeaderMatches {
                             path = isoBase, expectedTarget = target,
                             expectedFingerprint = fp, expectedDigest = stdlibDig} then
                          SOME (isoBase, stdlibDig)
                        else if isAllSwiStdlib opts andalso fileExists swiBase
                                andalso EmitBase.baseHeaderMatches {
                                  path = swiBase, expectedTarget = target,
                                  expectedFingerprint = fp, expectedDigest = stdlibDig} then
                          SOME (swiBase, stdlibDig)
                        else NONE
                    in
                      SOME (stdlibTgtDir, loaded, baseOpt, stdlibDig)
                    end
                end

        val preloadedForBuild =
          case precompiledOpt of
            NONE => NONE
          | SOME (_, items, _, _) =>
              SOME (List.map (fn (d, m, _) => (#unitName d, #modName d, #iface m, #isExt d)) items)

        val built = buildUnitsWithPreload (opts, progName, files, preloadedForBuild)

        val stdlibDigest =
          case precompiledOpt of
            SOME (_, _, _, dig) => dig
          | NONE =>
              Pickle.hash (String.concatWith "\n"
                (List.mapPartial (fn (u : built_unit) =>
                   if String.isPrefix "iso/" (#name u) orelse String.isPrefix "ext/" (#name u) then
                     SOME (#name u ^ ":" ^ I.fingerprint (#iface u))
                   else NONE) (#units built)))

        val codeConfig = St.codeConfigurationWithStdlib (opts, supportDigest, stdlibDigest)
        val codeSettings = St.codeSettingsWithStdlib (opts, supportDigest, stdlibDigest)

        val inputHashes =
          List.concat
            (List.map (fn (u : built_unit) =>
               [(#name u, Pickle.hash (I.encode (#iface u))), (#name u ^ " code", #sum u)]) (#units built))
        val linkKey =
          if canMemo orelse verify then
            St.key ("link",
              inputHashes
              @ [("goal", getOpt (#goal opts, "")),
                 ("allsol", if #allSolutions opts then "1" else "0"),
                 ("stdlib", stdlibDigest)])
          else ""

        fun sayLink (what : string) : unit =
          if #showUnits opts then eprint ("rprolog: link: " ^ what ^ "\n") else ()

        fun rbuMemoGet (uKey : string) : (Link.unitCode * WamToMid.exported_proc list) option =
          if not canMemo orelse verify then NONE
          else
            case St.lookupLink {
              storeDir = storeDir, readLayers = readLayers,
              config = codeConfig, key = uKey, lintLevel = St.codeLintLevel (),
              verify = false, onVerifyError = Error
            } of
              NONE => NONE
            | SOME blob =>
                let
                  val (rbuBytes, exps) = I.decodeRbuBundle blob
                  val (_, uc) = UnitFile.read rbuBytes
                in
                  SOME (uc, exps)
                end
                handle I.Bad _ => NONE | UnitFile.Bad _ => NONE

        fun rbuMemoPut (uKey : string, uc : Link.unitCode, exps : WamToMid.exported_proc list) : unit =
          if not canMemo then ()
          else
            let
              val rbuBytes = String.concat (UnitFile.chunks (fp, uc))
              val blob = I.encodeRbuBundle (rbuBytes, exps)
            in
              St.storeLink {
                storeDir = storeDir, settings = codeSettings, config = codeConfig,
                key = uKey, lintLevel = St.codeLintLevel (), bytes = blob
              }
            end

        fun aliasText ({aliasMod, aliasName, arity, tgtMod, tgtName, exported} : WamToMid.meta_alias) : string =
          String.concatWith "\000"
            [aliasMod, aliasName, Int.toString arity, tgtMod, tgtName, if exported then "1" else "0"] ^ "\001"

        fun compileOrCachedUnit
            {uName : string, modName : string, wam : W.program, defPis : W.pi list,
             exportedPis : W.pi list, aliases : WamToMid.meta_alias list,
             isBootInit : bool, isBootIso : bool, initRuntime : bool, synthesizeMetaCall : bool,
             accExp : WamToMid.exported_proc list, bootIsoPis : W.pi list,
             isStdlibUnit : bool} : Link.unitCode * WamToMid.exported_proc list =
          let
            val uKey =
              if canMemo orelse verify then
                St.key ("rbu:" ^ uName, [
                  ("wam", Pickle.hash (I.encodeWam wam)),
                  ("exps", Pickle.hash (I.encodeExportedProcs accExp)),
                  ("epis", Pickle.hash (I.encodePiList exportedPis)),
                  ("ali", Pickle.hash (String.concat (List.map aliasText aliases))),
                  ("boot", Pickle.hash (I.encodePiList bootIsoPis)),
                  ("init", if isBootInit then "1" else "0"),
                  ("iso", if isBootIso then "1" else "0"),
                  ("rt", if initRuntime then "1" else "0"),
                  ("mc", if synthesizeMetaCall then "1" else "0"),
                  ("std", if isStdlibUnit then "1" else "0")
                ])
              else ""
          in
            case rbuMemoGet uKey of
              SOME hit => hit
            | NONE =>
                let
                  val res as (uc, exps) =
                    lowerBuiltUnit {
                      unitName = uName,
                      modName = modName,
                      wam = wam,
                      defPis = defPis,
                      exportedPis = exportedPis,
                      aliases = aliases,
                      isBootInit = isBootInit,
                      isBootIso = isBootIso,
                      initRuntime = initRuntime,
                      synthesizeMetaCall = synthesizeMetaCall,
                      enableDirectCalls = #enableDirectCalls opts,
                      supportLayer = supportLayer,
                      accExported = accExp,
                      bootIsoPis = bootIsoPis,
                      opts = opts,
                      isStdlibUnit = isStdlibUnit
                    }
                  val () =
                    if verify then
                      (case St.lookupLink {
                         storeDir = storeDir, readLayers = readLayers,
                         config = codeConfig, key = uKey, lintLevel = St.codeLintLevel (),
                         verify = false, onVerifyError = Error
                       } of
                         SOME oldBlob =>
                           let
                             val rbuBytes = String.concat (UnitFile.chunks (fp, uc))
                             val newBlob = I.encodeRbuBundle (rbuBytes, exps)
                           in
                             if oldBlob = newBlob then ()
                             else raise Error ("--verify-store: .rbu differs for unit " ^ uName)
                           end
                       | NONE => ())
                    else ()
                  val () = rbuMemoPut (uKey, uc, exps)
                in
                  res
                end
          end

        fun produce () : unit =
          let
            val accExp : WamToMid.exported_proc list ref = ref []
            val bootIsoPisRev : W.pi list ref = ref []
            val haveBootInit = ref false
            val stdlibUnitsRev : Link.unitCode list ref = ref []
            val stdlibIfacesRev : M.iface list ref = ref []
            val baseReadyOpt : (string * string) option ref = ref NONE

            (* 1. Stdlib units: either from precompiled stdlib dir or lowered per-unit *)
            val () =
              case precompiledOpt of
                SOME (stdlibTgtDir, items, baseOpt, _) =>
                  (baseReadyOpt := baseOpt;
                   List.app (fn (d : stdlib_desc, meta : I.stdlib_meta, _) =>
                     (stdlibIfacesRev := (#iface meta) :: (!stdlibIfacesRev);
                      accExp := mergeExportedProcs (!accExp, #exportedProcs meta);
                      if not (#isExt d) then
                        bootIsoPisRev := (#defPis meta) @ (!bootIsoPisRev)
                      else ();
                      if #unitName d = "iso/boot" then haveBootInit := true else ();
                      case baseOpt of
                        SOME _ => () (* loaded later cleanly via LinkBase.linkWithBase *)
                      | NONE =>
                          let
                            val stem = unitStem (#unitName d)
                            val (_, uc) = UnitFile.readFile (pathJoin (stdlibTgtDir, stem ^ ".rbu"))
                          in
                            stdlibUnitsRev := uc :: (!stdlibUnitsRev)
                          end))
                     items)
              | NONE => ()

            (* 2. Lower remaining built_units (which includes stdlib if precompiledOpt = NONE, plus user units) *)
            val (stdlibBuilt, userBuilt) =
              List.partition
                (fn (u : built_unit) =>
                  #name u = "iso/boot" orelse #name u = "iso/iso_modules"
                  orelse (#name u = "ext/attvar" orelse #name u = "ext/coroutining"
                          orelse #name u = "ext/tabling" orelse #name u = "ext/chr"
                          orelse #name u = "ext/swi"))
                (#units built)

            val () =
              List.app (fn (u : built_unit) =>
                let
                  val isBootInit = (#name u = "iso/boot")
                  val isBootIso = (#name u = "iso/boot" orelse #name u = "iso/iso_modules")
                  val (uc, exps) =
                    compileOrCachedUnit {
                      uName = #name u,
                      modName = #moduleName u,
                      wam = #wam u,
                      defPis = #definedPis u,
                      exportedPis = exportedPisOfIface (#iface u),
                      aliases = [],
                      isBootInit = isBootInit,
                      isBootIso = isBootIso,
                      initRuntime = isBootInit,
                      synthesizeMetaCall = isBootInit,
                      accExp = !accExp,
                      bootIsoPis = !bootIsoPisRev,
                      isStdlibUnit = true
                    }
                in
                  if isBootInit then haveBootInit := true else ();
                  if isBootIso then bootIsoPisRev := (#definedPis u) @ (!bootIsoPisRev) else ();
                  stdlibIfacesRev := (#iface u) :: (!stdlibIfacesRev);
                  accExp := mergeExportedProcs (!accExp, exps);
                  stdlibUnitsRev := uc :: (!stdlibUnitsRev)
                end) stdlibBuilt

            (* 3. Runtime config unit `rprolog:config` placed between stdlib and user units *)
            val cfgSpec : WamToMid.config_spec = {
              swiMode = O.isSwiRuntime opts,
              quintusMode = (#moduleMode opts = M.Quintus),
              unknownFail = (#unknown opts = C.UnknownFail),
              occursCheck = #occursCheck opts,
              entryModule = #entryModule built,
              extensions =
                sortBy String.compare
                  (List.filter (fn e => O.hasExt (opts, e))
                     ["attvar", "chr", "clpb", "clpfd", "clpq", "clpr",
                      "delimited", "rationals", "swi-dicts", "swi-strings", "tabling"])
            }
            val configUnit =
              WamToMid.compileConfigUnit {
                identity = "rprolog:config",
                support = supportLayer,
                config = cfgSpec
              }

            (* 4. Lower user modules (and on-demand libraries loaded during user resolution) *)
            val userUnitsRev : Link.unitCode list ref = ref []
            val () =
              List.app (fn (u : built_unit) =>
                let
                  val needInitHere = not (!haveBootInit)
                  val expPis = exportedPisOfIface (#iface u)
                  val aliases = buildAliasesForModule (#moduleName u, #modImports built, #exportedPreds (#iface u))
                  val (uc, exps) =
                    compileOrCachedUnit {
                      uName = #name u,
                      modName = #moduleName u,
                      wam = #wam u,
                      defPis = #definedPis u,
                      exportedPis = expPis,
                      aliases = aliases,
                      isBootInit = needInitHere,
                      isBootIso = false,
                      initRuntime = needInitHere,
                      synthesizeMetaCall = needInitHere,
                      accExp = !accExp,
                      bootIsoPis = !bootIsoPisRev,
                      isStdlibUnit = false
                    }
                in
                  haveBootInit := true;
                  accExp := mergeExportedProcs (!accExp, exps);
                  userUnitsRev := uc :: (!userUnitsRev)
                end) userBuilt

            (* 5. Optional `-g GOAL` driver unit `rprolog:query` *)
            val allIfaces = List.rev (!stdlibIfacesRev) @ List.map #iface userBuilt
            val queryUnits : Link.unitCode list =
              case buildQueryWamUnit {
                     opts = opts,
                     allIfaces = allIfaces,
                     entryModule = #entryModule built,
                     entryOps = #entryOps built,
                     entryImports = #entryImports built
                   } of
                NONE => []
              | SOME (qWam, qDefPis, qRmOpt) =>
                  let
                    val needInitHere = not (!haveBootInit)
                    val qExpPis =
                      case qRmOpt of
                        NONE => []
                      | SOME rm => exportedPisOfIface (#iface rm)
                    val qAliases =
                      case qRmOpt of
                        NONE => []
                      | SOME rm => buildAliasesForModule (#name rm, [(#name rm, #imports rm)], #exportedPreds (#iface rm))
                    val qModNm = case qRmOpt of SOME rm => #name rm | NONE => "user"
                    val (uc, _) =
                      compileOrCachedUnit {
                        uName = "rprolog:query",
                        modName = qModNm,
                        wam = qWam,
                        defPis = qDefPis,
                        exportedPis = qExpPis,
                        aliases = qAliases,
                        isBootInit = needInitHere,
                        isBootIso = false,
                        initRuntime = needInitHere,
                        synthesizeMetaCall = needInitHere,
                        accExp = !accExp,
                        bootIsoPis = !bootIsoPisRev,
                        isStdlibUnit = false
                      }
                  in
                    [uc]
                  end

            val tailUnits =
              if List.null (!stdlibUnitsRev) andalso Option.isSome (!baseReadyOpt) then
                [configUnit] @ List.rev (!userUnitsRev) @ queryUnits
              else if !haveBootInit andalso List.null stdlibBuilt andalso not (Option.isSome precompiledOpt) then
                (* Edge case: no iso/boot unit existed at all; first user unit ran initRuntime *)
                [configUnit] @ List.rev (!userUnitsRev) @ queryUnits
              else
                List.rev (!stdlibUnitsRev) @ [configUnit] @ List.rev (!userUnitsRev) @ queryUnits
          in
            case !baseReadyOpt of
              SOME (basePath, _) =>
                LinkBase.linkWithBase {
                  basePath = basePath,
                  tailUnits = tailUnits @ [MidSupport.ending supDir],
                  target = target,
                  out = out
                }
            | NONE =>
                SupportAbi.linkWithSupport {
                  supportUnits = SupportAbi.units supportLayer,
                  prologUnits = tailUnits,
                  target = target,
                  out = out
                }
          end
      in
        StoreCli.withLinkMemo {
          memoFits = canMemo,
          verify = verify,
          out = out,
          find = fn () => St.lookupLink {
            storeDir = storeDir,
            readLayers = readLayers,
            config = codeConfig,
            key = linkKey,
            lintLevel = St.codeLintLevel (),
            verify = false,
            onVerifyError = Error
          },
          verifyFind = fn () => St.lookupLink {
            storeDir = storeDir,
            readLayers = readLayers,
            config = codeConfig,
            key = linkKey,
            lintLevel = St.codeLintLevel (),
            verify = true,
            onVerifyError = Error
          },
          store = fn b => St.storeLink {
            storeDir = storeDir,
            settings = codeSettings,
            config = codeConfig,
            key = linkKey,
            lintLevel = St.codeLintLevel (),
            bytes = b
          },
          produce = produce,
          onMismatch = fn () => Error "--verify-store: linked bytecode differs from store entry",
          say = sayLink
        };
        MidNative.write (out, Error)
      end
end
