(* Front-end pipeline, separate compilation (`ClIface` / `ClStore`), stdlib
   manifest loading, `ClInterp` execution, and direct-style `ClToMid`
   bytecode compilation for rlisp (docs/plans/language/lisp.md, M9, M26).

   Reads Common Lisp source files and `-e` expressions under the active
   `ClLibrary.config`, loads ordered `share/rlisp/` manifest and enabled
   `ext/*` modules, expands incrementally via `ClExpand`, validates via
   `ClExpandLint` and `ClCoreLint`, executes via `ClInterp` with synchronized
   I/O primitives, emits `.rlf` FASLs via `ClFasl`, and compiles to `.rbc`
   bytecode via `ClOpt` -> `ClToMid` -> `MidPipeline` ->
   `ClSupportAbi.linkWithSupport`. *)
structure ClUnits =
struct
  structure O = ClOptions
  structure If = ClIface
  structure St = ClStore
  structure Lib = ClLibrary
  structure S = ClSource
  structure RT = ClReadtable
  structure R = ClReader
  structure P = ClPrint
  structure Ex = ClExpand
  structure EL = ClExpandLint
  structure C = ClCore
  structure CL = ClCoreLint
  structure CT = ClCoreText
  structure F = ClFasl
  structure I = ClInterp
  structure Abi = ClSupportAbi
  structure M2M = ClToMid

  exception Error of string

  (* ---- Small deterministic utilities ---- *)

  fun eprint (s : string) : unit = TextIO.output (TextIO.stdErr, s)

  fun readFile (path : string) : string =
    let val ins = TextIO.openIn path in
      TextIO.inputAll ins before TextIO.closeIn ins
    end

  fun bytesOf (path : string) : string =
    let val ins = BinIO.openIn path in
      Byte.bytesToString (BinIO.inputAll ins) before BinIO.closeIn ins
    end

  fun writeBytes (path : string, data : string) : unit =
    let val outs = BinIO.openOut path in
      BinIO.output (outs, Byte.stringToBytes data);
      BinIO.closeOut outs
    end

  fun fileExists (path : string) : bool =
    (OS.FileSys.access (path, [OS.FileSys.A_READ])) handle OS.SysErr _ => false

  fun dirExists (path : string) : bool =
    (OS.FileSys.isDir path) handle OS.SysErr _ => false

  fun pathJoin (a : string, b : string) : string =
    if a = "" then b else OS.Path.concat (a, b)

  fun canonPath (path : string) : string =
    OS.FileSys.fullPath path handle OS.SysErr _ => path

  fun findShareDir (opts : O.options, progName : string) : string =
    case #shareDir opts of
      SOME d => d
    | NONE =>
        let
          val baseDir = OS.Path.dir progName
          val candidates = [
            "share/rlisp",
            pathJoin (baseDir, "../share/rlisp"),
            pathJoin (baseDir, "share/rlisp")
          ]
        in
          case List.find dirExists candidates of
            SOME d => d
          | NONE => "share/rlisp"
        end

  fun findSupportDir (opts : O.options, progName : string) : string =
    case #supportDir opts of
      SOME d => d
    | NONE =>
        let
          val baseDir = OS.Path.dir progName
          val candidates = [
            "bin/rlisp.support.layer",
            pathJoin (baseDir, "rlisp.support.layer"),
            pathJoin (baseDir, "../lib/rlisp/support.layer")
          ]
        in
          case List.find (fn d => fileExists (pathJoin (d, "registers/units"))
                                  orelse fileExists (pathJoin (d, "stack/units"))) candidates of
            SOME d => d
          | NONE => "bin/rlisp.support.layer"
        end

  fun ensureDir (dir : string) : unit =
    if dir = "" orelse dir = "." orelse dirExists dir then ()
    else
      let val parent = OS.Path.dir dir in
        if parent <> "" andalso parent <> dir then ensureDir parent else ();
        OS.FileSys.mkDir dir handle OS.SysErr _ =>
          if dirExists dir then () else raise Error ("cannot create directory: " ^ dir)
      end

  fun findEvalSupportDir (opts : O.options, progName : string) : string option =
    case #evalSupportDir opts of
      SOME d => SOME d
    | NONE =>
        let
          val baseDir = OS.Path.dir progName
          val candidates = [
            "bin/rlisp.eval.layer",
            pathJoin (baseDir, "rlisp.eval.layer"),
            pathJoin (baseDir, "../lib/rlisp/eval.layer")
          ]
        in
          List.find (fn d => fileExists (pathJoin (d, "registers/units"))
                             orelse fileExists (pathJoin (d, "stack/units"))) candidates
        end

  fun findStdlibDir (opts : O.options, progName : string) : string option =
    if #noStdlib opts then NONE
    else
      case #stdlibDir opts of
        SOME d => SOME d
      | NONE =>
          let
            val baseDir = OS.Path.dir progName
            val candidates = [
              "bin/rlisp.stdlib.layer",
              pathJoin (baseDir, "rlisp.stdlib.layer"),
              pathJoin (baseDir, "../lib/rlisp/stdlib.layer")
            ]
          in
            List.find (fn d => fileExists (pathJoin (d, "registers/units"))
                               orelse fileExists (pathJoin (d, "stack/units"))
                               orelse dirExists (pathJoin (d, "ifaces"))) candidates
          end

  (* ---- Input sources & standard manifest loading ---- *)

  type source_chunk = {file : string, text : string}

  fun readInputs (opts : O.options) : source_chunk list =
    let
      val fileChunks = List.map (fn f => {file = f, text = readFile f}) (#files opts)
      val evalChunks = List.map (fn e => {file = "<eval>", text = e}) (#evalExprs opts)
    in
      fileChunks @ evalChunks
    end

  fun loadStdlibUnitDescs (opts : O.options, progName : string) : Lib.unit_desc list =
    let
      val shareDir = findShareDir (opts, progName)
      val manifestPath = pathJoin (shareDir, "ansi/manifest")
    in
      if not (fileExists manifestPath) then []
      else
        let
          val unitDescs = Lib.loadUnits {shareDir = shareDir, config = O.libraryConfig opts}
          val excludeSet =
            List.foldl (fn (p, s) => StringSet.add (s, canonPath p))
                       StringSet.empty (#files opts)
          val seenRef = ref excludeSet
          fun keepOne (u : Lib.unit_desc) =
            let val cp = canonPath (#absPath u) in
              if StringSet.member (!seenRef, cp) then NONE
              else (seenRef := StringSet.add (!seenRef, cp); SOME u)
            end
        in
          List.mapPartial keepOne unitDescs
        end
    end

  fun readManifestChunks (opts : O.options, progName : string) : source_chunk list =
    List.map (fn u => {file = #absPath u, text = readFile (#absPath u)})
             (loadStdlibUnitDescs (opts, progName))

  fun unitStem (unitName : string) : string =
    String.translate (fn #"/" => "_" | c => String.str c) unitName

  (* ---- Reader configuration & incremental expansion ---- *)

  fun makeReaderConfigFor (pkgReg : ClPackage.registry, cfg : Lib.config) : R.config =
    let
      val rCfg = R.defaultConfig pkgReg
      val kwPkg = ClPackage.keywordPackage pkgReg
      val featSyms =
        List.map (fn kw => #1 (ClPackage.intern (pkgReg, kw, kwPkg)))
                 (Lib.featuresFor cfg)
      val () = #features rCfg := featSyms
    in
      rCfg
    end

  fun makeReaderConfig (opts : O.options) : R.config =
    let
      val pkgReg = ClPackage.newRegistry ()
      val cfg = O.libraryConfig opts
      val () = Lib.applyDialectToPkgRegistry (pkgReg, cfg)
    in
      makeReaderConfigFor (pkgReg, cfg)
    end

  fun setReaderFeatures (rCfg : R.config, cfg : Lib.config) : ClSym.sym list =
    let
      val prev = !(#features rCfg)
      val pkgReg = #pkgReg rCfg
      val kwPkg = ClPackage.keywordPackage pkgReg
      val featSyms =
        List.map (fn kw => #1 (ClPackage.intern (pkgReg, kw, kwPkg)))
                 (Lib.featuresFor cfg)
    in
      #features rCfg := featSyms;
      prev
    end

  fun wrapProgn (exps : C.cl_exp list) : C.cl_exp =
    case exps of
      [] => C.Lit C.CNil
    | [x] => x
    | xs => C.Progn xs

  fun checkCoreProgram (prog : C.program) : C.program =
    Pass.stage {
      name = "core",
      showIn = NONE,
      show = CT.toString,
      check = fn p => if Pass.linting' 0 then CL.checkPhase CL.PostLower p else (),
      size = fn p => String.size (CT.toString p)
    } (fn p => p) prog

  (* ---- Compile-time package/expander snapshot, delta, and replay ---- *)

  type pkg_snap = {
    name : string,
    useIds : IntSet.set,
    presentIds : IntSet.set,
    exportIds : IntSet.set,
    shadowIds : IntSet.set,
    localNicks : (string * string) list
  }

  type unit_snap = {
    pkgs : pkg_snap IntMap.map,
    specialIds : IntSet.set,
    constantIds : IntSet.set,
    inlines : bool StringMap.map,
    macroCount : int,
    startPkg : ClPackage.package
  }

  fun funNameKey (fnm : C.fun_name) : string =
    case fnm of
      C.FunSym {pkg, name} =>
        "F\000" ^ (case pkg of NONE => "" | SOME p => p) ^ "\000" ^ name
    | C.FunSetf {pkg, name} =>
        "S\000" ^ (case pkg of NONE => "" | SOME p => p) ^ "\000" ^ name

  fun symRefOfSym (reg : ClPackage.registry, s : ClSym.sym) : C.sym_ref =
    let
      val pkg =
        case ClSym.homePkgId s of
          NONE => NONE
        | SOME pid =>
            let
              val found =
                List.find (fn p => ClPackage.packageId p = pid) (ClPackage.listAllPackages reg)
            in
              case found of
                SOME p => ClPackage.packageName p
              | NONE => NONE
            end
    in
      {pkg = pkg, name = ClSym.name s}
    end

  fun currentExportedMacroCount (env : Ex.env) : int =
    List.length (#macros (Ex.expandTopLevel (env, Ex.EvalLoad, [])))

  fun snapshotBeforeUnit (env : Ex.env) : unit_snap =
    let
      val reg = Ex.pkgRegistry env
      val allPkgs = ClPackage.listAllPackages reg
      val pkgNameById =
        List.foldl (fn (p, m) =>
          case ClPackage.packageName p of
            SOME nm => IntMap.insert (m, ClPackage.packageId p, nm)
          | NONE => m) IntMap.empty allPkgs
      val plnOn = ClPackage.plnEnabled reg
      val specRef = ref IntSet.empty
      val constRef = ref IntSet.empty
      val inlRef = ref StringMap.empty

      fun snapPkg (p : ClPackage.package, pkgsAcc : pkg_snap IntMap.map) : pkg_snap IntMap.map =
        let
          val pid = ClPackage.packageId p
          val pName = case ClPackage.packageName p of SOME nm => nm | NONE => ""
          val useIds =
            List.foldl (fn (up, s) => IntSet.add (s, ClPackage.packageId up))
                       IntSet.empty (ClPackage.packageUseList p)
          val shadowIds =
            List.foldl (fn (sy, s) => IntSet.add (s, ClSym.id sy))
                       IntSet.empty (ClPackage.packageShadowingSymbols p)
          val presents = ClPackage.presentSymbols p
          fun stepSym ((sy, st), (presAcc, expAcc)) =
            let
              val sid = ClSym.id sy
              val () = if ClSym.isSpecial sy then specRef := IntSet.add (!specRef, sid) else ()
              val () = if ClSym.isConstant sy then constRef := IntSet.add (!constRef, sid) else ()
              val sr =
                case ClSym.homePkgId sy of
                  NONE => {pkg = NONE, name = ClSym.name sy}
                | SOME hid => {pkg = IntMap.find (pkgNameById, hid), name = ClSym.name sy}
              val () =
                (case Ex.inlineStatus (env, C.FunSym sr) of
                   Ex.InlineYes => inlRef := StringMap.insert (!inlRef, funNameKey (C.FunSym sr), true)
                 | Ex.InlineNo => inlRef := StringMap.insert (!inlRef, funNameKey (C.FunSym sr), false)
                 | Ex.InlineDefault => ())
              val () =
                (case Ex.inlineStatus (env, C.FunSetf sr) of
                   Ex.InlineYes => inlRef := StringMap.insert (!inlRef, funNameKey (C.FunSetf sr), true)
                 | Ex.InlineNo => inlRef := StringMap.insert (!inlRef, funNameKey (C.FunSetf sr), false)
                 | Ex.InlineDefault => ())
              val expAcc' =
                if st = ClPackage.External then IntSet.add (expAcc, sid) else expAcc
            in
              (IntSet.add (presAcc, sid), expAcc')
            end
          val (presentIds, exportIds) = List.foldl stepSym (IntSet.empty, IntSet.empty) presents
          val localNicks =
            if not plnOn then []
            else
              List.mapPartial (fn (ln, tp) =>
                case ClPackage.packageName tp of
                  SOME tnm => SOME (ln, tnm)
                | NONE => NONE) (ClPackage.packageLocalNicknames (reg, p))
          val ps : pkg_snap = {
            name = pName,
            useIds = useIds,
            presentIds = presentIds,
            exportIds = exportIds,
            shadowIds = shadowIds,
            localNicks = localNicks
          }
        in
          IntMap.insert (pkgsAcc, pid, ps)
        end

      val pkgMap = List.foldl snapPkg IntMap.empty allPkgs
    in
      {
        pkgs = pkgMap,
        specialIds = !specRef,
        constantIds = !constRef,
        inlines = !inlRef,
        macroCount = currentExportedMacroCount env,
        startPkg = Ex.currentPackage env
      }
    end

  fun containsCaseInsensitive (needle : string, hay : string) : bool =
    let
      val n = String.size needle
      val h = String.size hay
      val nLow = String.map Char.toLower needle
      fun matchAt i =
        let
          fun loop j =
            if j >= n then true
            else if Char.toLower (String.sub (hay, i + j)) = String.sub (nLow, j) then
              loop (j + 1)
            else false
        in
          loop 0
        end
      fun search i =
        if i + n > h then false
        else if matchAt i then true
        else search (i + 1)
    in
      n = 0 orelse search 0
    end

  fun sliceSpan (src : string, sp : S.span, reg : ClPackage.registry, curPkg : ClPackage.package, form : R.spanned) : string =
    if S.isNoSpan sp then
      let val cfg0 = P.defaultConfig (SOME reg, SOME curPkg) in
        P.writeSpannedToString
          {escape = #escape cfg0,
           readably = true,
           printCase = #printCase cfg0,
           printBase = #printBase cfg0,
           radix = #radix cfg0,
           circle = true,
           level = NONE,
           length = NONE,
           array = true,
           gensym = true,
           pkgReg = SOME reg,
           currentPkg = SOME curPkg,
           readtableCase = #readtableCase cfg0,
           defaultFloatFormat = #defaultFloatFormat cfg0}
          form
      end
    else
      let
        val len = String.size src
        val line1 = #line sp
        val col1 = #col sp
        val line2 = #endLine sp
        val col2 = #endCol sp
        fun utf8ByteLen i =
          let val b = Char.ord (String.sub (src, i)) in
            if b < 128 then 1
            else if b < 224 then 2
            else if b < 240 then 3
            else 4
          end
        fun findOffset (i, line, col, targetLine, targetCol) =
          if i >= len then len
          else if line > targetLine orelse (line = targetLine andalso col >= targetCol) then i
          else
            let val ch = String.sub (src, i) in
              if ch = #"\n" then findOffset (i + 1, line + 1, 1, targetLine, targetCol)
              else
                let val step = Int.min (utf8ByteLen i, len - i) in
                  findOffset (i + step, line, col + 1, targetLine, targetCol)
                end
            end
        val startOff = findOffset (0, 1, 1, line1, col1)
        val endOff = findOffset (startOff, line1, col1, line2, col2)
      in
        if endOff > startOff andalso endOff <= len then
          String.substring (src, startOff, endOff - startOff)
        else
          P.writeSpannedToString (P.defaultConfig (SOME reg, SOME curPkg)) form
      end

  fun scanCompileTimeSrcs
      (reg : ClPackage.registry, startPkg : ClPackage.package, file : string, src : string)
      : {compilerMacroSrcs : {pkg : string option, src : string} list,
         evalWhenSrcs : {pkg : string option, src : string} list} =
    if not (containsCaseInsensitive ("define-compiler-macro", src))
       andalso not (containsCaseInsensitive ("eval-when", src)) then
      {compilerMacroSrcs = [], evalWhenSrcs = []}
    else
      let
        val scanCfg = R.defaultConfig reg
        val () = #package scanCfg := startPkg
        val strm = R.openString (scanCfg, file, src)
        val cmRev : {pkg : string option, src : string} list ref = ref []
        val ewRev : {pkg : string option, src : string} list ref = ref []

        fun isClSymName (s : ClSym.sym, target : string) : bool =
          ClSym.homePkgId s = SOME ClSym.clPkgId andalso ClSym.name s = target

        fun pkgNameFromDatum (form : R.spanned) : string option =
          case R.nodeOf form of
            R.SStr s => SOME s
          | R.SAtom (R.ASym sy) => SOME (ClSym.name sy)
          | _ => NONE

        fun properList (sp : R.spanned) : R.spanned list option =
          case R.nodeOf sp of
            R.SAtom R.ANil => SOME []
          | R.SCons (a, d) =>
              (case properList d of SOME xs => SOME (a :: xs) | NONE => NONE)
          | _ => NONE

        fun evalWhenNeedsReplay (sitsForm : R.spanned) : bool =
          case properList sitsForm of
            NONE => false
          | SOME sits =>
              let
                fun sitKey sp =
                  case R.nodeOf sp of
                    R.SAtom (R.ASym sy) => String.map Char.toUpper (ClSym.name sy)
                  | _ => ""
                val names = List.map sitKey sits
                val hasCompileOrExec =
                  List.exists (fn n => n = "COMPILE-TOPLEVEL" orelse n = "EXECUTE"
                                       orelse n = "COMPILE" orelse n = "EVAL") names
                val hasLoad =
                  List.exists (fn n => n = "LOAD-TOPLEVEL" orelse n = "LOAD") names
              in
                hasCompileOrExec andalso not hasLoad
              end

        fun step () =
          case (R.read strm handle R.ReadError _ => NONE) of
            NONE => ()
          | SOME form =>
              let
                val curP = !(#package scanCfg)
                val pkgOpt = ClPackage.packageName curP
                val () =
                  case R.nodeOf form of
                    R.SCons (head, tail) =>
                      (case R.nodeOf head of
                         R.SAtom (R.ASym hs) =>
                           if isClSymName (hs, "IN-PACKAGE") then
                             (case properList tail of
                                SOME [pF] =>
                                  (case pkgNameFromDatum pF of
                                     SOME nm =>
                                       (case ClPackage.findPackage (reg, nm) of
                                          SOME p => #package scanCfg := p
                                        | NONE => ())
                                   | NONE => ())
                              | _ => ())
                           else if isClSymName (hs, "DEFINE-COMPILER-MACRO") then
                             cmRev := {pkg = pkgOpt, src = sliceSpan (src, R.spanOf form, reg, curP, form)} :: !cmRev
                           else if isClSymName (hs, "EVAL-WHEN") then
                             (case properList tail of
                                SOME (sitsF :: _) =>
                                  if evalWhenNeedsReplay sitsF then
                                    ewRev := {pkg = pkgOpt, src = sliceSpan (src, R.spanOf form, reg, curP, form)} :: !ewRev
                                  else ()
                              | _ => ())
                           else ()
                       | _ => ())
                  | _ => ()
              in
                step ()
              end
      in
        step ();
        {compilerMacroSrcs = List.rev (!cmRev),
         evalWhenSrcs = List.rev (!ewRev)}
      end

  fun extractUnitMeta
      (snap : unit_snap, envAfter : Ex.env, unitName : string, file : string, src : string)
      : If.unit_meta =
    let
      val reg = Ex.pkgRegistry envAfter
      val allPkgs = ClPackage.listAllPackages reg
      val pkgNameById =
        List.foldl (fn (p, m) =>
          case ClPackage.packageName p of
            SOME nm => IntMap.insert (m, ClPackage.packageId p, nm)
          | NONE => m) IntMap.empty allPkgs
      val plnOn = ClPackage.plnEnabled reg
      val newPkgsRev : If.new_package list ref = ref []
      val patchesRev : If.pkg_patch list ref = ref []
      val newSpecsRef = ref IntMap.empty
      val newConstsRef = ref IntMap.empty
      val newInlsRef = ref StringMap.empty

      fun symRefFast (sy : ClSym.sym) : C.sym_ref =
        case ClSym.homePkgId sy of
          NONE => {pkg = NONE, name = ClSym.name sy}
        | SOME hid => {pkg = IntMap.find (pkgNameById, hid), name = ClSym.name sy}

      fun recordSymExtras (sy : ClSym.sym) =
        let
          val sid = ClSym.id sy
          val sr = symRefFast sy
          val () =
            if ClSym.isSpecial sy andalso not (IntSet.member (#specialIds snap, sid)) then
              newSpecsRef := IntMap.insert (!newSpecsRef, sid, sr)
            else ()
          val () =
            if ClSym.isConstant sy andalso not (IntSet.member (#constantIds snap, sid)) then
              newConstsRef := IntMap.insert (!newConstsRef, sid, sr)
            else ()
          fun checkInline fnm =
            let val k = funNameKey fnm in
              case Ex.inlineStatus (envAfter, fnm) of
                Ex.InlineYes =>
                  (case StringMap.find (#inlines snap, k) of
                     SOME true => ()
                   | _ => newInlsRef := StringMap.insert (!newInlsRef, k, (fnm, true)))
              | Ex.InlineNo =>
                  (case StringMap.find (#inlines snap, k) of
                     SOME false => ()
                   | _ => newInlsRef := StringMap.insert (!newInlsRef, k, (fnm, false)))
              | Ex.InlineDefault => ()
            end
        in
          checkInline (C.FunSym sr);
          checkInline (C.FunSetf sr)
        end

      fun inspectPkg (p : ClPackage.package) =
        let
          val pid = ClPackage.packageId p
          val pName = case ClPackage.packageName p of SOME nm => nm | NONE => ""
          val shadowSet =
            List.foldl (fn (sy, s) => IntSet.add (s, ClSym.id sy))
                       IntSet.empty (ClPackage.packageShadowingSymbols p)
          val presents = ClPackage.presentSymbols p
          val () = List.app (fn (sy, _) => recordSymExtras sy) presents
          val localNicks =
            if not plnOn then []
            else
              List.mapPartial (fn (ln, tp) =>
                case ClPackage.packageName tp of
                  SOME tnm => SOME (ln, tnm)
                | NONE => NONE) (ClPackage.packageLocalNicknames (reg, p))
        in
          case IntMap.find (#pkgs snap, pid) of
            NONE =>
              let
                val uses =
                  List.mapPartial ClPackage.packageName (ClPackage.packageUseList p)
                val symEntries =
                  List.map (fn (sy, st) =>
                    let
                      val isHome = ClSym.homePkgId sy = SOME pid
                      val isExt = (st = ClPackage.External)
                      val kind =
                        if isHome then (if isExt then 1 else 0)
                        else (if isExt then 3 else 2)
                    in
                      {symRef = symRefFast sy,
                       kind = kind,
                       shadowing = IntSet.member (shadowSet, ClSym.id sy)}
                    end) presents
              in
                newPkgsRev := {
                  name = pName,
                  nicknames = ClPackage.packageNicknames p,
                  documentation = ClPackage.packageDocumentation p,
                  uses = uses,
                  symbols = symEntries,
                  localNicknames = localNicks
                } :: !newPkgsRev
              end
          | SOME ps =>
              let
                val addedUses =
                  List.mapPartial (fn up =>
                    if IntSet.member (#useIds ps, ClPackage.packageId up) then NONE
                    else ClPackage.packageName up) (ClPackage.packageUseList p)
                val addedSyms =
                  List.mapPartial (fn (sy, st) =>
                    let val sid = ClSym.id sy in
                      if IntSet.member (#presentIds ps, sid) then NONE
                      else
                        let
                          val isHome = ClSym.homePkgId sy = SOME pid
                          val isExt = (st = ClPackage.External)
                          val kind =
                            if isHome then (if isExt then 1 else 0)
                            else (if isExt then 3 else 2)
                        in
                          SOME {symRef = symRefFast sy,
                                kind = kind,
                                shadowing = IntSet.member (shadowSet, sid)}
                        end
                    end) presents
                val addedExports =
                  List.mapPartial (fn (sy, st) =>
                    let val sid = ClSym.id sy in
                      if st = ClPackage.External
                         andalso IntSet.member (#presentIds ps, sid)
                         andalso not (IntSet.member (#exportIds ps, sid)) then
                        SOME (symRefFast sy)
                      else NONE
                    end) presents
                val oldLns =
                  List.foldl (fn ((ln, _), m) => StringSet.add (m, ln))
                             StringSet.empty (#localNicks ps)
                val addedLns =
                  List.filter (fn (ln, _) => not (StringSet.member (oldLns, ln))) localNicks
              in
                if null addedUses andalso null addedSyms andalso null addedExports andalso null addedLns then
                  ()
                else
                  patchesRev := {
                    pkgName = pName,
                    addedUses = addedUses,
                    addedSymbols = addedSyms,
                    addedExports = addedExports,
                    addedLocalNicks = addedLns
                  } :: !patchesRev
              end
        end

      val () = List.app inspectPkg allPkgs
      val {compilerMacroSrcs, evalWhenSrcs} =
        scanCompileTimeSrcs (reg, #startPkg snap, file, src)
      val _ = unitName
    in
      {
        newPackages = List.rev (!newPkgsRev),
        pkgPatches = List.rev (!patchesRev),
        specials = IntMap.listItems (!newSpecsRef),
        constants = IntMap.listItems (!newConstsRef),
        inlines = StringMap.listItems (!newInlsRef),
        compilerMacroSrcs = compilerMacroSrcs,
        evalWhenSrcs = evalWhenSrcs,
        gensymAfter = NONE
      }
    end

  fun resolveSymRef (reg : ClPackage.registry, {pkg, name} : C.sym_ref) : ClSym.sym =
    case pkg of
      NONE => ClSym.makeSymbol name
    | SOME pName =>
        case ClPackage.findPackage (reg, pName) of
          SOME p => #1 (ClPackage.intern (reg, name, p))
        | NONE => raise Error ("stdlib replay: unknown package " ^ pName ^ " for symbol " ^ name)

  fun replayPkgDelta (reg : ClPackage.registry, meta : If.unit_meta) : unit =
    let
      fun findPkgReq nm =
        case ClPackage.findPackage (reg, nm) of
          SOME p => p
        | NONE => raise Error ("stdlib replay: missing package " ^ nm)

      (* Phase 1: create all new packages with empty use lists first *)
      val () =
        List.app (fn (np : If.new_package) =>
          let
            val p = ClPackage.makePackage (reg, {name = #name np, nicknames = #nicknames np, use = []})
          in
            ClPackage.setPackageDocumentation (p, #documentation np)
          end) (#newPackages meta)

      (* Phase 2: intern home symbols (kind = 0 or 1) and apply home shadows *)
      fun doHome (pName : string, syms : If.pkg_sym_entry list) =
        let val p = findPkgReq pName in
          List.app (fn e =>
            if #kind e = 0 orelse #kind e = 1 then
              let
                val sr = #symRef e
                val _ = ClPackage.intern (reg, #name sr, p)
              in
                if #shadowing e then ClPackage.shadow (reg, [#name sr], p) else ()
              end
            else ()) syms
        end
      val () = List.app (fn np => doHome (#name np, #symbols np)) (#newPackages meta)
      val () = List.app (fn pp => doHome (#pkgName pp, #addedSymbols pp)) (#pkgPatches meta)

      (* Phase 3: import foreign symbols (kind = 2 or 3) *)
      fun doImports (pName : string, syms : If.pkg_sym_entry list) =
        let val p = findPkgReq pName in
          List.app (fn e =>
            if #kind e = 2 orelse #kind e = 3 then
              let val sy = resolveSymRef (reg, #symRef e) in
                if #shadowing e then ClPackage.shadowingImport (reg, [sy], p)
                else ClPackage.import (reg, [sy], p)
              end
            else ()) syms
        end
      val () = List.app (fn np => doImports (#name np, #symbols np)) (#newPackages meta)
      val () = List.app (fn pp => doImports (#pkgName pp, #addedSymbols pp)) (#pkgPatches meta)

      (* Phase 4: add package use lists *)
      fun doUses (pName : string, uses : string list) =
        if null uses then ()
        else
          let
            val p = findPkgReq pName
            val uPkgs = List.map findPkgReq uses
          in
            ClPackage.usePackage (reg, uPkgs, p)
          end
      val () = List.app (fn np => doUses (#name np, #uses np)) (#newPackages meta)
      val () = List.app (fn pp => doUses (#pkgName pp, #addedUses pp)) (#pkgPatches meta)

      (* Phase 5: export external symbols *)
      fun doExports (pName : string, syms : If.pkg_sym_entry list, extra : C.sym_ref list) =
        let
          val p = findPkgReq pName
          val syms1 =
            List.mapPartial (fn e =>
              if #kind e = 1 orelse #kind e = 3 then
                SOME (resolveSymRef (reg, #symRef e))
              else NONE) syms
          val syms2 = List.map (fn sr => resolveSymRef (reg, sr)) extra
          val allExps = syms1 @ syms2
        in
          if null allExps then () else ClPackage.export (reg, allExps, p)
        end
      val () = List.app (fn np => doExports (#name np, #symbols np, [])) (#newPackages meta)
      val () = List.app (fn pp => doExports (#pkgName pp, #addedSymbols pp, #addedExports pp)) (#pkgPatches meta)

      (* Phase 6: package-local nicknames (when PLN is enabled) *)
      val () =
        if not (ClPackage.plnEnabled reg) then ()
        else (
          List.app (fn np =>
            let val inP = findPkgReq (#name np) in
              List.app (fn (ln, tnm) =>
                ClPackage.addPackageLocalNickname (reg, ln, findPkgReq tnm, inP)) (#localNicknames np)
            end) (#newPackages meta);
          List.app (fn pp =>
            let val inP = findPkgReq (#pkgName pp) in
              List.app (fn (ln, tnm) =>
                ClPackage.addPackageLocalNickname (reg, ln, findPkgReq tnm, inP)) (#addedLocalNicks pp)
            end) (#pkgPatches meta)
        )
    in
      ()
    end

  fun replayStdlibUnit
      (env0 : Ex.env, {iface, meta, core} : If.stdlib_unit, macSlotCounter : int ref) : Ex.env =
    let
      val reg = Ex.pkgRegistry env0
      val clPkg = ClPackage.clPackage reg
      fun clSym nm = #1 (ClPackage.intern (reg, nm, clPkg))
      fun mkS node = R.Spanned (node, S.noSpan)
      fun mkSym s = mkS (R.SAtom (R.ASym s))
      fun mkList xs = List.foldr (fn (x, acc) => mkS (R.SCons (x, acc))) (mkS (R.SAtom R.ANil)) xs

      (* 1. Packages & symbols *)
      val () = replayPkgDelta (reg, meta)

      (* 2. Special & constant flags *)
      val () = List.app (fn sr => ClSym.setSpecial (resolveSymRef (reg, sr), true)) (#specials meta)
      val () = List.app (fn sr => ClSym.setConstant (resolveSymRef (reg, sr), true)) (#constants meta)

      (* 3. Runtime definitions into expand-time ClInterp VM *)
      val vm = Ex.interpVm env0
      val () =
        case I.loadProgram (vm, core) of
          I.Done _ => ()
        | I.Uncaught cond =>
            raise Error ("stdlib replay condition in " ^ #unitName iface ^ ": " ^ I.valueToString cond)
        | I.StepLimit =>
            raise Error ("stdlib replay step limit in " ^ #unitName iface)

      (* 4. Execute compile-only / :execute eval-when forms and compiler macros *)
      fun replaySrcList (eAcc : Ex.env, forms : {pkg : string option, src : string} list) : Ex.env =
        List.foldl (fn ({pkg, src}, curEnv) =>
          let
            val curEnvPkg =
              case pkg of
                NONE => curEnv
              | SOME pnm =>
                  case ClPackage.findPackage (reg, pnm) of
                    SOME p => Ex.setCurrentPackage (curEnv, p)
                  | NONE => curEnv
            val (_, nextEnv) = Ex.evalSource (curEnvPkg, #unitName iface, src)
          in
            nextEnv
          end) eAcc forms

      val env1 = replaySrcList (env0, #evalWhenSrcs meta)
      val env2 = replaySrcList (env1, #compilerMacroSrcs meta)

      (* 5. Replay exported defmacros via trampoline slot in VM *)
      val wholeSym = ClSym.makeSymbol "F"
      val envSym = ClSym.makeSymbol "E"
      val restSym = ClSym.makeSymbol "R"
      val sDefmacro = clSym "DEFMACRO"
      val sWhole = clSym "&WHOLE"
      val sEnv = clSym "&ENVIRONMENT"
      val sRest = clSym "&REST"
      val sDeclare = clSym "DECLARE"
      val sIgnore = clSym "IGNORE"
      val sFuncall = clSym "FUNCALL"
      val sFunction = clSym "FUNCTION"
      val sSetf = clSym "SETF"

      val env3 =
        List.foldl (fn ({name, core = macLam} : Ex.exported_macro, curEnv) =>
          let
            val fnVal =
              case I.evalExp (vm, C.Lam macLam) of
                I.Done [v] => v
              | I.Uncaught cond =>
                  raise Error ("stdlib replay macro condition " ^ C.symRefToString name ^ ": " ^ I.valueToString cond)
              | _ => raise Error ("stdlib replay macro eval failed: " ^ C.symRefToString name)
            val idx = !macSlotCounter
            val () = macSlotCounter := idx + 1
            val slotName = "%__RLISP_MAC_" ^ Int.toString idx
            val slotSym = #1 (ClPackage.intern (reg, slotName, clPkg))
            val () = I.setFun (vm, C.FunSetf {pkg = SOME "COMMON-LISP", name = slotName}, fnVal)
            val mSym = resolveSymRef (reg, name)
            val macroForm =
              mkList [
                mkSym sDefmacro,
                mkSym mSym,
                mkList [mkSym sWhole, mkSym wholeSym,
                        mkSym sEnv, mkSym envSym,
                        mkSym sRest, mkSym restSym],
                mkList [mkSym sDeclare, mkList [mkSym sIgnore, mkSym restSym]],
                mkList [mkSym sFuncall,
                        mkList [mkSym sFunction, mkList [mkSym sSetf, mkSym slotSym]],
                        mkSym wholeSym, mkSym envSym]
              ]
            val (_, nextEnv) = Ex.expandOne (curEnv, macroForm)
          in
            nextEnv
          end) env2 (#macros iface)

      (* 6. Replay global inline / notinline declarations *)
      val sDeclaim = clSym "DECLAIM"
      val sInline = clSym "INLINE"
      val sNotinline = clSym "NOTINLINE"
      val env4 =
        List.foldl (fn ((fnm, isInl), curEnv) =>
          let
            val fnDatum =
              case fnm of
                C.FunSym sr => mkSym (resolveSymRef (reg, sr))
              | C.FunSetf sr => mkList [mkSym sSetf, mkSym (resolveSymRef (reg, sr))]
            val declKw = if isInl then sInline else sNotinline
            val declaimForm = mkList [mkSym sDeclaim, mkList [mkSym declKw, fnDatum]]
            val (_, nextEnv) = Ex.expandOne (curEnv, declaimForm)
          in
            nextEnv
          end) env3 (#inlines meta)

      (* 7. Set resulting active package *)
      val env5 =
        case #package iface of
          SOME pnm =>
            (case ClPackage.findPackage (reg, pnm) of
               SOME p => Ex.setCurrentPackage (env4, p)
             | NONE => env4)
        | NONE => env4
    in
      env5
    end

  (* ---- Incremental expansion & FASL compilation ---- *)

  type expanded_bundle = {
    readerConfig : R.config,
    env : Ex.env,
    coreProg : C.program,
    macros : Ex.exported_macro list,
    warnings : string list
  }

  fun clOptOptionsForLevel () : ClOpt.options =
    if !Pass.level = 0 then
      {assignConv = false,
       foldConstants = false,
       fuseMV = false,
       specializePrims = false,
       betaReduce = false,
       pruneDeadCont = false,
       analyzeEscapes = true,
       analyzeMV = true}
    else
      ClOpt.defaultOptions

  fun expandChunksSplit (opts : O.options, bootChunks : source_chunk list, userChunks : source_chunk list) : expanded_bundle =
    let
      val rCfg = makeReaderConfig opts
      val env0 = Ex.initialEnvWithReader rCfg
      fun stepWith expandFn ({file, text} : source_chunk, (curEnv, expsRev, macsRev, warnsRev, lastPkg, lastDecls)) =
        let
          val beforeMac = currentExportedMacroCount curEnv
          val res = expandFn (curEnv, file, text)
          val () =
            if Pass.linting' 0 then EL.checkExpandResult (EL.defaultOptions, res)
            else ()
          val p = #program res
          val unitMacs = List.drop (#macros res, beforeMac)
        in
          (#env res,
           #init p :: expsRev,
           List.rev unitMacs @ macsRev,
           List.rev (#warnings res) @ warnsRev,
           #package p,
           #decls p)
        end
      val acc0 = (env0, [], [], [], SOME "COMMON-LISP-USER", [])
      val acc1 = List.foldl (stepWith Ex.expandStdlibSource) acc0 bootChunks
      val (finalEnv, expsRev, macsRev, warnsRev, lastPkg, lastDecls) =
        List.foldl (stepWith Ex.expandCompileFileSource) acc1 userChunks
      val rawProg : C.program = {
        package = lastPkg,
        decls = lastDecls,
        init = wrapProgn (List.rev expsRev)
      }
      val coreProg = checkCoreProgram rawProg
    in
      {readerConfig = rCfg,
       env = finalEnv,
       coreProg = coreProg,
       macros = List.rev macsRev,
       warnings = List.rev warnsRev}
    end

  fun expandChunks (opts : O.options, chunks : source_chunk list) : expanded_bundle =
    expandChunksSplit (opts, [], chunks)

  (* Forward-declared via helper below after stdlib preparation *)

  (* ---- Formatting ClInterp values matching ClStream.formatSimple ---- *)

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n)) else Int.toString n

  fun fmtIntInf (z : IntInf.int) : string =
    if IntInf.< (z, IntInf.fromInt 0) then "-" ^ IntInf.toString (IntInf.~ z)
    else IntInf.toString z

  fun formatInterpRealVal (rv : I.real_val) : string =
    case rv of
      I.RInt z => fmtIntInf z
    | I.RRat q => fmtIntInf (Rational.num q) ^ "/" ^ fmtIntInf (Rational.den q)
    | I.RSFlo f => ClNum.formatReal (true, f)
    | I.RDFlo f => ClNum.formatReal (false, f)

  fun formatInterpSimple (v0 : I.value) : string =
    let
      fun go (v : I.value, seen : IntSet.set) : string =
        case v of
          I.VNil => "NIL"
        | I.VT => "T"
        | I.VFix z => fmtIntInf z
        | I.VRat q => fmtIntInf (Rational.num q) ^ "/" ^ fmtIntInf (Rational.den q)
        | I.VSFloat f => ClNum.formatReal (true, f)
        | I.VDFloat f => ClNum.formatReal (false, f)
        | I.VComp (re, im) =>
            "#C(" ^ formatInterpRealVal re ^ " " ^ formatInterpRealVal im ^ ")"
        | I.VChar c =>
            if c = 10 then "#\\Newline"
            else if c = 32 then "#\\Space"
            else if c >= 33 andalso c <= 126 then "#\\" ^ String.str (Char.chr c)
            else "#\\U+" ^ Int.fmt StringCvt.HEX c
        | I.VSym {pkg = SOME "KEYWORD", name, ...} => ":" ^ name
        | I.VSym {pkg = NONE, name, ...} => "#:" ^ name
        | I.VSym {pkg = SOME _, name, ...} => name
        | I.VStr (arr, _) =>
            "\"" ^ String.toString (Utf8.implode (Array.foldr op:: [] arr)) ^ "\""
        | I.VBitVec {bits, ...} =>
            "#*" ^ String.implode (Array.foldr (fn (b, acc) => (if b then #"1" else #"0") :: acc) [] bits)
        | I.VVec {id, elems} =>
            if IntSet.member (seen, id) then "#<CYCLE>"
            else
              let
                val vis' = IntSet.add (seen, id)
                val xs = Array.foldr (fn (el, acc) => go (el, vis') :: acc) [] elems
              in
                "#(" ^ String.concatWith " " xs ^ ")"
              end
        | I.VCons {id, ...} =>
            if IntSet.member (seen, id) then "#<CYCLE>"
            else
              let
                val vis' = IntSet.add (seen, id)
                fun walk (cur, acc, s) =
                  case cur of
                    I.VNil => "(" ^ String.concatWith " " (List.rev acc) ^ ")"
                  | I.VCons {id = cid, car, cdr} =>
                      let
                        val aStr = go (!car, s)
                        val next = !cdr
                      in
                        case next of
                          I.VCons {id = nid, ...} =>
                            if IntSet.member (s, nid) then
                              "(" ^ String.concatWith " " (List.rev (aStr :: acc)) ^ " . #<CYCLE>)"
                            else
                              walk (next, aStr :: acc, IntSet.add (s, cid))
                        | _ => walk (next, aStr :: acc, IntSet.add (s, cid))
                      end
                  | _ => "(" ^ String.concatWith " " (List.rev acc) ^ " . " ^ go (cur, s) ^ ")"
              in
                walk (v, [], vis')
              end
        | I.VArray _ => "#<ARRAY>"
        | I.VHashTab _ => "#<HASH-TABLE>"
        | I.VFun (I.FClosure {name = SOME nm, ...}) => "#<FUNCTION " ^ C.funNameToString nm ^ ">"
        | I.VFun (I.FClosure _) => "#<FUNCTION>"
        | I.VFun (I.FPrim nm) => "#<FUNCTION " ^ nm ^ ">"
        | I.VCondition {condType, ...} => "#<" ^ C.symRefToString condType ^ ">"
        | I.VPath s => "#P\"" ^ s ^ "\""
        | I.VOpaque _ => "#<OPAQUE>"
    in
      go (v0, IntSet.empty)
    end

  fun formatInterpPrinc (v : I.value) : string =
    case v of
      I.VStr (arr, _) => Utf8.implode (Array.foldr op:: [] arr)
    | I.VChar cp => Utf8.encode cp
    | _ => formatInterpSimple v

  (* ---- Synchronized ClInterp session ---- *)

  fun interpRealToNumLit (rv : I.real_val) : R.num_lit =
    case rv of
      I.RInt z => R.NumInt z
    | I.RRat q => R.NumRat (Rational.num q, Rational.den q)
    | I.RSFlo r => R.NumSFloat r
    | I.RDFlo r => R.NumDFloat r

  fun interpValToSpanned (env : Ex.env, v0 : I.value) : R.spanned =
    let
      val reg = Ex.pkgRegistry env
      val uninternedSyms : ClSym.sym IntMap.map ref = ref IntMap.empty
      fun internPkgSym (id : int, pkgOpt : string option, name : string, uninterned : bool) : ClSym.sym =
        if uninterned orelse not (Option.isSome pkgOpt) then
          (case IntMap.find (!uninternedSyms, id) of
             SOME s => s
           | NONE =>
               let val s = ClSym.makeSymbol name in
                 uninternedSyms := IntMap.insert (!uninternedSyms, id, s);
                 s
               end)
        else
          let
            val pName = Option.valOf pkgOpt
            val pkgObj =
              case ClPackage.findPackage (reg, pName) of
                SOME p => p
              | NONE => Ex.currentPackage env
            val (sym, _) = ClPackage.intern (reg, name, pkgObj)
          in
            sym
          end

      val nextLbl = ref 0
      val consSeen : IntSet.set ref = ref IntSet.empty
      val vecSeen : IntSet.set ref = ref IntSet.empty
      val arrSeen : IntSet.set ref = ref IntSet.empty
      val consLabels : int IntMap.map ref = ref IntMap.empty
      val vecLabels : int IntMap.map ref = ref IntMap.empty
      val arrLabels : int IntMap.map ref = ref IntMap.empty

      fun allocLbl () =
        let val l = !nextLbl in nextLbl := l + 1; l end

      fun markDup (labelsRef : int IntMap.map ref, id : int) : unit =
        case IntMap.find (!labelsRef, id) of
          SOME _ => ()
        | NONE => labelsRef := IntMap.insert (!labelsRef, id, allocLbl ())

      fun scan (v : I.value) : unit =
        case v of
          I.VCons {id, car, cdr} =>
            if IntSet.member (!consSeen, id) then markDup (consLabels, id)
            else (consSeen := IntSet.add (!consSeen, id); scan (!car); scan (!cdr))
        | I.VVec {id, elems} =>
            if IntSet.member (!vecSeen, id) then markDup (vecLabels, id)
            else (vecSeen := IntSet.add (!vecSeen, id); Array.app scan elems)
        | I.VArray {id, data, ...} =>
            if IntSet.member (!arrSeen, id) then markDup (arrLabels, id)
            else (arrSeen := IntSet.add (!arrSeen, id); Array.app scan data)
        | _ => ()

      val () = scan v0
      val emitted : IntSet.set ref = ref IntSet.empty

      fun wrapLabel (lblOpt : int option, build : unit -> R.spanned_node) : R.spanned =
        case lblOpt of
          NONE => R.Spanned (build (), S.noSpan)
        | SOME lbl =>
            if IntSet.member (!emitted, lbl) then
              R.Spanned (R.SLabelRef lbl, S.noSpan)
            else
              (emitted := IntSet.add (!emitted, lbl);
               R.Spanned (R.SLabelDef (lbl, R.Spanned (build (), S.noSpan)), S.noSpan))

      fun go (v : I.value) : R.spanned =
        case v of
          I.VNil => R.Spanned (R.SAtom R.ANil, S.noSpan)
        | I.VT => R.Spanned (R.SAtom R.AT, S.noSpan)
        | I.VChar cp => R.Spanned (R.SAtom (R.AChar cp), S.noSpan)
        | I.VFix z => R.Spanned (R.SAtom (R.ANum (R.NumInt z)), S.noSpan)
        | I.VRat q => R.Spanned (R.SAtom (R.ANum (R.NumRat (Rational.num q, Rational.den q))), S.noSpan)
        | I.VSFloat r => R.Spanned (R.SAtom (R.ANum (R.NumSFloat r)), S.noSpan)
        | I.VDFloat r => R.Spanned (R.SAtom (R.ANum (R.NumDFloat r)), S.noSpan)
        | I.VComp (re, im) =>
            R.Spanned (R.SAtom (R.ANum (R.NumComp (interpRealToNumLit re, interpRealToNumLit im))), S.noSpan)
        | I.VSym {id, pkg, name, uninterned} =>
            R.Spanned (R.SAtom (R.ASym (internPkgSym (id, pkg, name, uninterned))), S.noSpan)
        | I.VStr (arr, _) =>
            R.Spanned (R.SStr (Utf8.implode (Array.foldr op:: [] arr)), S.noSpan)
        | I.VCons {id, car, cdr} =>
            wrapLabel (IntMap.find (!consLabels, id), fn () => R.SCons (go (!car), go (!cdr)))
        | I.VVec {id, elems} =>
            wrapLabel (IntMap.find (!vecLabels, id), fn () =>
              R.SVec (Vector.tabulate (Array.length elems, fn i => go (Array.sub (elems, i)))))
        | I.VBitVec {bits, ...} =>
            R.Spanned (R.SBitVec (Vector.tabulate (Array.length bits, fn i => Array.sub (bits, i))), S.noSpan)
        | I.VArray {id, dims, data, ...} =>
            wrapLabel (IntMap.find (!arrLabels, id), fn () =>
              R.SArray {
                rank = List.length dims,
                dims = dims,
                elems = Vector.tabulate (Array.length data, fn i => go (Array.sub (data, i)))
              })
        | I.VPath s => R.Spanned (R.SPath s, S.noSpan)
        | _ =>
            raise Error ("eval: cannot convert runtime object to form: " ^ formatInterpSimple v)
    in
      go v0
    end

  fun makeExtraPrimsWithEval
      (vmRef : I.vm option ref, envRef : Ex.env ref)
      : (string * (I.value list -> I.prim_result)) list =
    let
      val colRef = ref 0
      fun updateColStr s =
        List.app (fn cp => if cp = 10 then colRef := 0 else colRef := !colRef + 1) (Utf8.explode s)
      fun writeOutStr (s : string, strmOpt : I.value option) : unit =
        let
          val outs =
            case strmOpt of
              SOME (I.VSym {name = "ERROR", ...}) => TextIO.stdErr
            | _ => TextIO.stdOut
        in
          TextIO.output (outs, s);
          if outs = TextIO.stdOut then updateColStr s else ()
        end
      fun strOf v =
        case v of
          I.VStr (arr, _) => SOME (Utf8.implode (Array.foldr op:: [] arr))
        | _ => NONE
      fun makeStr s = I.VStr (Array.fromList (Utf8.explode s), true)
      fun primErr (ty, msg) = I.PrimSignal (I.VCondition {condType = {pkg = SOME "COMMON-LISP", name = ty}, message = msg, slots = []})
    in
      [
        ("eval", fn [formVal] =>
           (case !vmRef of
              NONE => primErr ("SIMPLE-ERROR", "eval: VM not initialized")
            | SOME liveVm =>
                (let
                   val spForm = interpValToSpanned (!envRef, formVal)
                   val res = Ex.expandTopLevel (!envRef, Ex.CompileFileNCT, [spForm])
                   val () = envRef := #env res
                 in
                   case I.loadProgram (liveVm, #program res) of
                     I.Done vs => I.PrimMV vs
                   | I.Uncaught cond => I.PrimSignal cond
                   | I.StepLimit => primErr ("SIMPLE-ERROR", "eval: step limit exceeded")
                 end
                 handle Ex.ExpandError err =>
                          primErr ("PROGRAM-ERROR", Ex.formatError err)
                      | Error msg =>
                          primErr ("TYPE-ERROR", msg)))
         | _ => primErr ("PROGRAM-ERROR", "eval: expected 1 argument")),
        ("write-string", fn (sVal :: opt) =>
           (case strOf sVal of
              SOME s =>
                let val strmOpt = case opt of [] => NONE | [x] => SOME x | _ => NONE in
                  writeOutStr (s, strmOpt);
                  I.PrimMV [sVal]
                end
            | NONE => primErr ("TYPE-ERROR", "write-string: expected string"))
         | _ => primErr ("PROGRAM-ERROR", "write-string: expected 1 or 2 arguments")),
        ("write-char", fn (chVal :: opt) =>
           (case chVal of
              I.VChar cp =>
                let val strmOpt = case opt of [] => NONE | [x] => SOME x | _ => NONE in
                  writeOutStr (Utf8.encode cp, strmOpt);
                  I.PrimMV [chVal]
                end
            | _ => primErr ("TYPE-ERROR", "write-char: expected character"))
         | _ => primErr ("PROGRAM-ERROR", "write-char: expected 1 or 2 arguments")),
        ("terpri", fn opt =>
           let val strmOpt = case opt of [] => NONE | [x] => SOME x | _ => NONE in
             writeOutStr ("\n", strmOpt);
             I.PrimMV [I.VNil]
           end),
        ("fresh-line", fn opt =>
           let val strmOpt = case opt of [] => NONE | [x] => SOME x | _ => NONE in
             if !colRef = 0 then I.PrimMV [I.VNil]
             else (writeOutStr ("\n", strmOpt); I.PrimMV [I.VT])
           end),
        ("print", fn (v :: opt) =>
           let val strmOpt = case opt of [] => NONE | [x] => SOME x | _ => NONE in
             writeOutStr ("\n" ^ formatInterpSimple v ^ " ", strmOpt);
             I.PrimMV [v]
           end
         | _ => primErr ("PROGRAM-ERROR", "print: expected 1 or 2 arguments")),
        ("prin1", fn (v :: opt) =>
           let val strmOpt = case opt of [] => NONE | [x] => SOME x | _ => NONE in
             writeOutStr (formatInterpSimple v, strmOpt);
             I.PrimMV [v]
           end
         | _ => primErr ("PROGRAM-ERROR", "prin1: expected 1 or 2 arguments")),
        ("princ", fn (v :: opt) =>
           let val strmOpt = case opt of [] => NONE | [x] => SOME x | _ => NONE in
             writeOutStr (formatInterpPrinc v, strmOpt);
             I.PrimMV [v]
           end
         | _ => primErr ("PROGRAM-ERROR", "princ: expected 1 or 2 arguments")),
        ("finish-output", fn _ => (TextIO.flushOut TextIO.stdOut; I.PrimMV [I.VNil])),
        ("force-output", fn _ => (TextIO.flushOut TextIO.stdOut; I.PrimMV [I.VNil])),
        ("break", fn _ => (TextIO.output (TextIO.stdErr, "; Break\n"); I.PrimMV [I.VNil])),
        ("concatenate-strings", fn xs =>
           let
             fun gather [] = SOME []
               | gather (v :: rest) =
                   case (strOf v, gather rest) of
                     (SOME s, SOME ss) => SOME (s :: ss)
                   | _ => NONE
           in
             case gather xs of
               SOME ss => I.PrimMV [makeStr (String.concat ss)]
             | NONE => primErr ("TYPE-ERROR", "concatenate-strings: expected strings")
           end),
        ("get-internal-real-time", fn [] =>
           let val ns = Time.toNanoseconds (Time.now ()) in
             I.PrimMV [I.VFix (LargeInt.quot (ns, LargeInt.fromInt 1000))]
           end
         | _ => primErr ("PROGRAM-ERROR", "get-internal-real-time: expected 0 arguments"))
      ]
    end

  fun makeExtraPrims () : (string * (I.value list -> I.prim_result)) list =
    makeExtraPrimsWithEval (ref NONE, ref (Ex.initialEnv (ClPackage.newRegistry ())))

  fun createInterpVmWithEnv (opts : O.options, prog : C.program, envOpt : Ex.env option) : I.vm =
    let
      val vmRef : I.vm option ref = ref NONE
      val env0 =
        case envOpt of
          SOME e => e
        | NONE => Ex.initialEnvWithReader (makeReaderConfig opts)
      val envRef : Ex.env ref = ref env0
      val cfg : I.config = {
        steps = #steps opts,
        debug = I.defaultDebugHooks,
        extraPrims = makeExtraPrimsWithEval (vmRef, envRef),
        applyOpaque = NONE
      }
      val vm = I.create (prog, cfg)
      val () = vmRef := SOME vm
      val evalFn = C.FunSym {pkg = SOME "COMMON-LISP", name = "EVAL"}
      val () =
        case I.getFun (vm, evalFn) of
          SOME _ => ()
        | NONE => I.setFun (vm, evalFn, I.VFun (I.FPrim "eval"))
    in
      vm
    end

  fun createInterpVm (opts : O.options, prog : C.program) : I.vm =
    createInterpVmWithEnv (opts, prog, NONE)

  (* ---- Separate compilation helpers, per-unit stdlib & user bytecode ---- *)

  fun filterDeltaEvalUnits (supportUnits : Link.unitCode list, rawEvalUnits : Link.unitCode list)
      : Link.unitCode list =
    let
      val supIds =
        List.foldl (fn (u : Link.unitCode, m) => StringMap.insert (m, #identity u, ()))
                   StringMap.empty supportUnits
    in
      List.filter (fn (u : Link.unitCode) => not (StringMap.member (supIds, #identity u))) rawEvalUnits
    end

  fun memoFits (opts : O.options) : bool =
    not (#whole opts)
    andalso null (!Pass.dumpAfter)
    andalso not (!Pass.stats)
    andalso not (Option.isSome (!Pass.fuel))

  fun setTargetOpcodes (target : string) : unit =
    Code.opcodeNames := (if target = "registers" then RegCodes.names else Opcodes.names)

  fun isDefaultCodeSettings () : bool =
    !Pass.level = 1
    andalso not (Option.isSome (!Pass.fuel))
    andalso not (Option.isSome (!Pass.only))
    andalso !Target.intBits = 63

  fun lookupIn (storeDirOpt : string option, readLayers : string list,
                config : string, k : string, holdsFn : St.head -> UnitStore.verdict)
      : (St.head, St.sections) UnitStore.found =
    case storeDirOpt of
      SOME dir =>
        St.find {overlay = dir, layers = readLayers, config = config, key = k, holds = holdsFn}
    | NONE =>
        if null readLayers then UnitStore.Missed ""
        else St.findIn {layers = readLayers, config = config, key = k, holds = holdsFn}

  fun lookupInVerify (storeDirOpt : string option, readLayers : string list,
                      config : string, k : string, holdsFn : St.head -> UnitStore.verdict)
      : (St.head, St.sections) UnitStore.found =
    if Option.isSome storeDirOpt orelse not (null readLayers) then
      St.findVerify {overlay = storeDirOpt, layers = readLayers, config = config, key = k, holds = holdsFn}
    else
      UnitStore.Missed ""

  fun isUnexpectedMiss (why : string) : bool =
    why <> "" andalso why <> "no entry"

  fun decodeUnitBytes (expectedFp : int, bytes : string) : Link.unitCode option =
    let val (fp, u) = UnitFile.read bytes in
      if fp = expectedFp then SOME u else NONE
    end
    handle UnitFile.Bad _ => NONE

  fun encodeUnitBytes (fp : int, u : Link.unitCode) : string =
    String.concat (UnitFile.chunks (fp, u))

  fun singleExtForUnit (u : Lib.unit_desc) : Lib.ext option = #ext u

  fun extsUpToUnit (fullExts : Lib.ext_flags, u : Lib.unit_desc) : Lib.ext_flags =
    case #ext u of
      NONE => Lib.defaultExts
    | SOME targetExt =>
        let
          fun collect ([], acc) = acc
            | collect (e :: rest, acc) =
                let
                  val acc' =
                    if Lib.hasExt (fullExts, e) then Lib.enableExt (acc, e) else acc
                in
                  if e = targetExt then acc' else collect (rest, acc')
                end
        in
          collect (Lib.allExts, Lib.defaultExts)
        end

  fun compileCoreToUnit
      {identity : string, support : Abi.layer, evalSupport : Abi.layer option,
       optOpts : ClOpt.options, entry : M2M.entry_mode, initRuntime : bool,
       prog : C.program}
      : {unit : Link.unitCode, evalReachable : bool, funs : M2M.exported_fun list} =
    let
      val toMidOpts : M2M.options = {
        support = SOME support,
        evalSupport = evalSupport,
        optOptions = optOpts,
        importedFuns = [],
        entry = entry,
        initRuntime = initRuntime
      }
      val {unit, funs, evalReachable} =
        M2M.compileUnit ({identity = identity, lower = toMidOpts}, prog)
    in
      {unit = unit, evalReachable = evalReachable, funs = funs}
    end

  datatype unit_code_loc =
      LocFile of string
    | LocStore of {config : string, key : string}
    | LocBytes of string

  type prepared_stdlib_unit = {
    unitDesc : Lib.unit_desc,
    iface : If.t,
    meta : If.unit_meta,
    coreOpt : C.program option,
    unitLocOpt : unit_code_loc option
  }

  type prepared_stdlib = {
    readerConfig : R.config,
    getEnv : unit -> Ex.env,
    prior : string,
    units : prepared_stdlib_unit list,
    anyEvalReachable : bool
  }

  fun rbuHeaderMatches (expectedFp : int, expectedId : string, path : string) : bool =
    let
      val inp = BinIO.openIn path
      val head = Byte.bytesToString (BinIO.inputN (inp, 512))
      val () = BinIO.closeIn inp
      val (fp, self, _) = UnitFile.namedOf head
    in
      fp = expectedFp andalso self = expectedId
    end
    handle UnitFile.Bad _ => false | IO.Io _ => false | Subscript => false

  fun loadEvalLayerOpt (opts : O.options, progName : string, target : string, required : bool)
      : (Abi.layer * string) option =
    case findEvalSupportDir (opts, progName) of
      SOME evalRoot =>
        let val evalDir = pathJoin (evalRoot, target) in
          if fileExists (pathJoin (evalDir, "units")) then
            let val el = Abi.loadDir evalDir in
              SOME (el, Pickle.hash (Abi.formatManifest el))
            end
          else if required then
            raise Error ("program references eval/compile/load/read-eval but eval support layer not found at " ^ evalDir)
          else NONE
        end
    | NONE =>
        if required then
          raise Error "program references eval/compile/load/read-eval but eval support layer (bin/rlisp.eval.layer) is not available"
        else NONE

  fun prepareStdlib
      {opts : O.options, progName : string, needUnitCode : bool, needCoreProg : bool,
       supportOpt : (Abi.layer * string) option, evalLayerOpt : (Abi.layer * string) option}
      : prepared_stdlib =
    let
      val target = !CompilerSettings.target
      val () = setTargetOpcodes target
      val codeFp = MidPipeline.fingerprint ()
      val stdUnits = loadStdlibUnitDescs (opts, progName)
      val rCfg = makeReaderConfig opts
      val env0 = Ex.initialEnvWithReader rCfg
      val fullCfg = O.libraryConfig opts

      val useWhole = #whole opts
      val verify = #verifyStore opts
      val defaultCode = isDefaultCodeSettings ()
      val stdlibDirOpt = if useWhole then NONE else findStdlibDir (opts, progName)
      val rootFile = case #files opts of f :: _ => f | [] => "."
      val storeDir =
        if useWhole then NONE
        else St.storeFor {given = #store opts, none = #noStore opts, root = rootFile}
      val readLayers =
        if useWhole then []
        else #layers opts @ (case #snapshot opts of SOME d => [d] | NONE => [])
      val canReadStore = not useWhole andalso (Option.isSome storeDir orelse not (null readLayers))
      val canWriteStore = memoFits opts andalso Option.isSome storeDir

      val supDir = pathJoin (findSupportDir (opts, progName), target)
      val lazySupport : (Abi.layer * string) option ref = ref supportOpt
      fun getSupport () : Abi.layer * string =
        case !lazySupport of
          SOME s => s
        | NONE =>
            let
              val s = Abi.loadDir supDir
              val p = (s, Pickle.hash (Abi.formatManifest s))
            in
              lazySupport := SOME p;
              p
            end
      fun getSupportDigest () : string = #2 (getSupport ())
      fun getSupportLayer () : Abi.layer = #1 (getSupport ())

      val _ = evalLayerOpt
      val optOpts = clOptOptionsForLevel ()
      val defaultCode = isDefaultCodeSettings ()
      val macSlotCounter = ref 0

      datatype env_state = EnvState of Ex.env * If.stdlib_unit list

      fun forceEnv (EnvState (e, [])) = e
        | forceEnv (EnvState (e, revUnits)) =
            List.foldl (fn (su, acc) => replayStdlibUnit (acc, su, macSlotCounter))
                       e (List.rev revUnits)

      fun sayUnit (name : string, what : string) : unit =
        if #showUnits opts then eprint ("rlisp: " ^ name ^ ": " ^ what ^ "\n") else ()

      fun expandFreshUnit (curEnv : Ex.env, u : Lib.unit_desc, unitExts : Lib.ext_flags,
                           priorBefore : string, src : string, srcHash : string, isFirst : bool)
          : {iface : If.t, meta : If.unit_meta, core : C.program, env' : Ex.env, evalReach : bool} =
        let
          val unitCfg : Lib.config = {dialect = #dialect fullCfg, exts = unitExts}
          val savedFeats = setReaderFeatures (rCfg, unitCfg)
          val snap = snapshotBeforeUnit curEnv
          val res =
            Ex.expandStdlibSource (curEnv, #absPath u, src)
            handle e => (ignore (#features rCfg := savedFeats); raise e)
          val () = #features rCfg := savedFeats
          val () =
            if Pass.linting' 0 then EL.checkExpandResult (EL.defaultOptions, res) else ()
          val rawCore = checkCoreProgram (#program res)
          val strippedCore = CT.stripSpans rawCore
          val unitMacs = List.drop (#macros res, #macroCount snap)
          val evalReach = ClOpt.isEvalReachable strippedCore
          val iface : If.t = {
            unitName = #id u,
            dialect = #dialect opts,
            exts = unitExts,
            package = #package strippedCore,
            decls = #decls strippedCore,
            exportedFuns = [],
            macros = unitMacs,
            depFingerprints = [("src", srcHash), ("prior", priorBefore), ("initrt", if isFirst then "1" else "0")],
            evalReachable = evalReach
          }
          val meta = extractUnitMeta (snap, #env res, #id u, #absPath u, src)
          val _ = isFirst
        in
          {iface = iface, meta = meta, core = strippedCore, env' = #env res, evalReach = evalReach}
        end

      fun step (idx : int, [] : Lib.unit_desc list, envState : env_state, prior : string,
                accRev : prepared_stdlib_unit list, anyEval : bool) : prepared_stdlib =
            let
              val memoEnv : Ex.env option ref = ref NONE
              fun getEnv () =
                case !memoEnv of
                  SOME e => e
                | NONE => let val e = forceEnv envState in memoEnv := SOME e; e end
            in
              {readerConfig = rCfg,
               getEnv = getEnv,
               prior = prior,
               units = List.rev accRev,
               anyEvalReachable = anyEval}
            end
        | step (idx, u :: rest, envState, priorBefore, accRev, anyEval) =
            let
              val isFirst = (idx = 0)
              val unitExts = extsUpToUnit (#exts opts, u)
              val unitConfig = St.unitConfigurationFor (opts, unitExts)
              val unitSettings = St.unitSettingsFor (opts, unitExts)
              val src = readFile (#absPath u)
              val srcHash = Pickle.hash src
              val unitKey = St.key (#id u, [("src", srcHash)])
              val holdsUnit =
                St.holdsBy {
                  level = St.lintLevel (),
                  prior = fn () => SOME priorBefore,
                  judge = St.differing (fn ("src", _) => srcHash | _ => "?")
                }

              fun lookupUnit () : (If.t * If.unit_meta * C.program * string) option =
                if not canReadStore then NONE
                else
                  let
                    val found =
                      if verify then lookupInVerify (storeDir, readLayers, unitConfig, unitKey, holdsUnit)
                      else lookupIn (storeDir, readLayers, unitConfig, unitKey, holdsUnit)
                    fun decodeSections (sections : St.sections, sum : string) =
                      (let
                         val iface = If.decode (#iface sections)
                         val meta = If.decodeMeta (#parts sections St.metaPart)
                         val core = If.decodeCore (#parts sections St.corePart)
                       in
                         SOME (iface, meta, core, sum)
                       end
                       handle If.Bad msg =>
                         if verify then raise Error ("--verify-store: corrupt stdlib unit in store (" ^ #id u ^ "): " ^ msg)
                         else NONE)
                  in
                    case found of
                      UnitStore.Found ({sections, ...}, sum) => decodeSections (sections, sum)
                    | UnitStore.FoundBehind ({sections, ...}, sum) => decodeSections (sections, sum)
                    | UnitStore.Missed why =>
                        if verify andalso isUnexpectedMiss why then
                          raise Error ("--verify-store: stdlib unit " ^ #id u ^ ": " ^ why)
                        else NONE
                  end

              fun lookupStdlibLayer () : (If.stdlib_unit * string option) option =
                case stdlibDirOpt of
                  NONE => NONE
                | SOME stdDir =>
                    let
                      val stem = unitStem (#id u)
                      val cliPath = pathJoin (stdDir, "ifaces/" ^ stem ^ ".cli")
                      val rbuPath = pathJoin (stdDir, target ^ "/" ^ stem ^ ".rbu")
                    in
                      if not (fileExists cliPath) then NONE
                      else if needUnitCode andalso defaultCode andalso not (fileExists rbuPath) then NONE
                      else
                        let
                          val su = If.decodeStdlibUnit (bytesOf cliPath)
                          val iface = #iface su
                          val deps = #depFingerprints iface
                          fun depEq (k, want) =
                            List.exists (fn (dk, dv) => dk = k andalso dv = want) deps
                          val extsOk = (#exts iface = unitExts)
                          val priorOk =
                            case List.find (fn (dk, _) => dk = "prior") deps of
                              NONE => true
                            | SOME (_, p) => p = priorBefore
                          val initOk =
                            case List.find (fn (dk, _) => dk = "initrt") deps of
                              NONE => true
                            | SOME (_, ir) => ir = (if isFirst then "1" else "0")
                          val valid =
                            #unitName iface = #id u
                            andalso #dialect iface = #dialect opts
                            andalso extsOk
                            andalso depEq ("src", srcHash)
                            andalso priorOk
                            andalso initOk
                        in
                          if not valid then NONE
                          else if not needUnitCode orelse not defaultCode then SOME (su, NONE)
                          else if rbuHeaderMatches (codeFp, #id u, rbuPath) then
                            SOME (su, SOME rbuPath)
                          else NONE
                        end
                        handle If.Bad _ => NONE | IO.Io _ => NONE
                    end

              fun lookupCode (iface : If.t) : (string * string * string) option =
                if not canReadStore orelse not needUnitCode then NONE
                else
                  let
                    val supDig = getSupportDigest ()
                    val codeConfig = St.codeConfigurationFor (opts, unitExts, supDig, "none", "none")
                    val codeKey = St.key ("code:" ^ #id u, [("iface", If.fingerprint iface), ("initrt", if isFirst then "1" else "0")])
                    val holdsCode = St.holds {level = St.codeLintLevel (), current = fn _ => "?"}
                    val found =
                      if verify then lookupInVerify (storeDir, readLayers, codeConfig, codeKey, holdsCode)
                      else lookupIn (storeDir, readLayers, codeConfig, codeKey, holdsCode)
                  in
                    case found of
                      UnitStore.Found ({sections, ...}, _) =>
                        SOME (codeConfig, codeKey, #parts sections St.corePart)
                    | UnitStore.FoundBehind ({sections, ...}, _) =>
                        SOME (codeConfig, codeKey, #parts sections St.corePart)
                    | UnitStore.Missed why =>
                        if verify andalso isUnexpectedMiss why then
                          raise Error ("--verify-store: stdlib .rbu " ^ #id u ^ ": " ^ why)
                        else NONE
                  end

              fun saveUnit (iface : If.t, meta : If.unit_meta, core : C.program) : string =
                let
                  val ifaceBytes = If.encode iface
                  val coreBytes = If.encodeCore core
                  val metaBytes = If.encodeMeta meta
                  val expHash = Pickle.hash ifaceBytes
                in
                  if canWriteStore then
                    case storeDir of
                      SOME dir =>
                        St.store {
                          dir = dir,
                          settings = unitSettings,
                          config = unitConfig,
                          key = unitKey,
                          entry = {
                            head = {
                              usages = [("src", srcHash)],
                              exports = expHash,
                              level = St.lintLevel (),
                              prior = priorBefore
                            },
                            sections = {
                              iface = ifaceBytes,
                              parts = fn 0 => coreBytes | _ => metaBytes,
                              count = 2
                            }
                          }
                        }
                    | NONE => expHash
                  else expHash
                end

              fun saveCodeBytes (iface : If.t, uBytes : string) : unit_code_loc =
                if not canWriteStore then LocBytes uBytes
                else
                  case storeDir of
                    SOME dir =>
                      let
                        val supDig = getSupportDigest ()
                        val codeConfig = St.codeConfigurationFor (opts, unitExts, supDig, "none", "none")
                        val codeSettings = St.codeSettingsFor (opts, unitExts, supDig, "none", "none")
                        val codeKey = St.key ("code:" ^ #id u, [("iface", If.fingerprint iface), ("initrt", if isFirst then "1" else "0")])
                      in
                        ignore (St.store {
                          dir = dir,
                          settings = codeSettings,
                          config = codeConfig,
                          key = codeKey,
                          entry = {
                            head = {
                              usages = [],
                              exports = Pickle.hash uBytes,
                              level = St.codeLintLevel (),
                              prior = ""
                            },
                            sections = {
                              iface = "",
                              parts = fn _ => uBytes,
                              count = 1
                            }
                          }
                        });
                        LocStore {config = codeConfig, key = codeKey}
                      end
                  | NONE => LocBytes uBytes

              fun saveCodeUnit (iface : If.t, uc : Link.unitCode) : unit_code_loc =
                saveCodeBytes (iface, encodeUnitBytes (codeFp, uc))

              val cachedUnit = if verify then NONE else lookupUnit ()
              val EnvState (baseEnv, deferredRev) = envState
            in
              case cachedUnit of
                SOME (iface, meta, core, unitSum) =>
                  let
                    val su : If.stdlib_unit = {iface = iface, meta = meta, core = core}
                    val nextEnvState = EnvState (baseEnv, su :: deferredRev)
                    val (locOpt, codeTag) =
                      if not needUnitCode then (NONE, "cached (unit)")
                      else
                        case lookupCode iface of
                          SOME (cfg, ck, _) => (SOME (LocStore {config = cfg, key = ck}), "cached")
                        | NONE =>
                            (case lookupStdlibLayer () of
                               SOME (suL, SOME rbuPath) =>
                                 if If.fingerprint (#iface suL) = If.fingerprint iface then
                                   (if canWriteStore then ignore (saveCodeBytes (iface, bytesOf rbuPath)) else ();
                                    (SOME (LocFile rbuPath), "stdlib.rbu"))
                                 else
                                   let
                                     val {unit, ...} = compileCoreToUnit {
                                       identity = #id u, support = getSupportLayer (),
                                       evalSupport = NONE,
                                       optOpts = optOpts, entry = M2M.EntryLibrary,
                                       initRuntime = isFirst, prog = core
                                     }
                                   in
                                     (SOME (saveCodeUnit (iface, unit)), "compiled code")
                                   end
                             | _ =>
                                 let
                                   val {unit, ...} = compileCoreToUnit {
                                     identity = #id u, support = getSupportLayer (),
                                     evalSupport = NONE,
                                     optOpts = optOpts, entry = M2M.EntryLibrary,
                                     initRuntime = isFirst, prog = core
                                   }
                                 in
                                   (SOME (saveCodeUnit (iface, unit)), "compiled code")
                                 end)
                    val () = sayUnit (#id u, codeTag)
                    val _ = unitSum
                    val nextPrior = St.priorNext (priorBefore, (#id u, unitKey, If.fingerprint iface))
                    val prep : prepared_stdlib_unit = {
                      unitDesc = u,
                      iface = iface,
                      meta = meta,
                      coreOpt = if needCoreProg then SOME core else NONE,
                      unitLocOpt = locOpt
                    }
                  in
                    step (idx + 1, rest, nextEnvState, nextPrior, prep :: accRev, anyEval orelse #evalReachable iface)
                  end
              | NONE =>
                  (case (if verify then NONE else lookupStdlibLayer ()) of
                     SOME (su as {iface, meta, core}, rbuOpt) =>
                       let
                         val nextEnvState = EnvState (baseEnv, su :: deferredRev)
                         val unitSum = saveUnit (iface, meta, core)
                         val locOpt =
                           if not needUnitCode then NONE
                           else
                             case rbuOpt of
                               SOME rbuPath =>
                                 (if canWriteStore then ignore (saveCodeBytes (iface, bytesOf rbuPath)) else ();
                                  SOME (LocFile rbuPath))
                             | NONE =>
                                 let
                                   val {unit, ...} = compileCoreToUnit {
                                     identity = #id u, support = getSupportLayer (),
                                     evalSupport = NONE,
                                     optOpts = optOpts, entry = M2M.EntryLibrary,
                                     initRuntime = isFirst, prog = core
                                   }
                                 in
                                   SOME (saveCodeUnit (iface, unit))
                                 end
                         val () = sayUnit (#id u, if needUnitCode andalso not (Option.isSome rbuOpt) then "compiled code" else "stdlib.cli")
                         val _ = unitSum
                         val nextPrior = St.priorNext (priorBefore, (#id u, unitKey, If.fingerprint iface))
                         val prep : prepared_stdlib_unit = {
                           unitDesc = u,
                           iface = iface,
                           meta = meta,
                           coreOpt = if needCoreProg then SOME core else NONE,
                           unitLocOpt = locOpt
                         }
                       in
                         step (idx + 1, rest, nextEnvState, nextPrior, prep :: accRev, anyEval orelse #evalReachable iface)
                       end
                   | NONE =>
                       let
                         val curEnv = forceEnv envState
                         val {iface, meta, core, env' = nextEnv, evalReach} =
                           expandFreshUnit (curEnv, u, unitExts, priorBefore, src, srcHash, isFirst)
                         val () =
                           if verify then
                             case lookupUnit () of
                               SOME (oldIf, oldMeta, oldCore, _) =>
                                 if If.encode iface = If.encode oldIf
                                    andalso If.encodeMeta meta = If.encodeMeta oldMeta
                                    andalso If.encodeCore core = If.encodeCore oldCore then ()
                                 else raise Error ("--verify-store: stdlib unit differs from store: " ^ #id u)
                             | NONE => ()
                           else ()
                         val () =
                           if verify then
                             case stdlibDirOpt of
                               NONE => ()
                             | SOME stdDir =>
                                 let
                                   val stem = unitStem (#id u)
                                   val cliPath = pathJoin (stdDir, "ifaces/" ^ stem ^ ".cli")
                                 in
                                   if fileExists cliPath then
                                     let
                                       val suOld =
                                         If.decodeStdlibUnit (bytesOf cliPath)
                                         handle If.Bad msg =>
                                           raise Error ("--verify-store: corrupt stdlib .cli " ^ cliPath ^ ": " ^ msg)
                                     in
                                       if #exts (#iface suOld) = unitExts then
                                         if If.encodeStdlibUnit suOld = If.encodeStdlibUnit {iface = iface, meta = meta, core = core} then ()
                                         else raise Error ("--verify-store: stdlib .cli differs from fresh expansion: " ^ #id u)
                                       else ()
                                     end
                                   else ()
                                 end
                           else ()
                         val unitSum = saveUnit (iface, meta, core)
                         val locOpt =
                           if not needUnitCode then NONE
                           else
                             let
                               val {unit, ...} = compileCoreToUnit {
                                 identity = #id u, support = getSupportLayer (),
                                 evalSupport = NONE,
                                 optOpts = optOpts, entry = M2M.EntryLibrary,
                                 initRuntime = isFirst, prog = core
                               }
                               val uBytes = encodeUnitBytes (codeFp, unit)
                               val () =
                                 if verify then
                                   case stdlibDirOpt of
                                     NONE => ()
                                   | SOME stdDir =>
                                       let
                                         val stem = unitStem (#id u)
                                         val cliPath = pathJoin (stdDir, "ifaces/" ^ stem ^ ".cli")
                                         val rbuPath = pathJoin (stdDir, target ^ "/" ^ stem ^ ".rbu")
                                       in
                                         if defaultCode andalso fileExists rbuPath then
                                           let
                                             val sameExts =
                                               if fileExists cliPath then
                                                 (#exts (#iface (If.decodeStdlibUnit (bytesOf cliPath))) = unitExts
                                                  handle If.Bad _ => false)
                                               else false
                                           in
                                             if sameExts then
                                               if bytesOf rbuPath = uBytes then ()
                                               else raise Error ("--verify-store: stdlib .rbu differs from fresh compilation: " ^ #id u)
                                             else ()
                                           end
                                         else ()
                                       end
                                 else ()
                             in
                               if verify then
                                 case lookupCode iface of
                                   SOME (_, _, oldBytes) =>
                                     if uBytes = oldBytes then SOME (LocBytes uBytes)
                                     else raise Error ("--verify-store: stdlib .rbu differs from store: " ^ #id u)
                                 | NONE => SOME (LocBytes uBytes)
                               else SOME (saveCodeBytes (iface, uBytes))
                             end
                         val () = sayUnit (#id u, if verify then "compiled (verified)" else "compiled")
                         val _ = unitSum
                         val nextPrior = St.priorNext (priorBefore, (#id u, unitKey, If.fingerprint iface))
                         val prep : prepared_stdlib_unit = {
                           unitDesc = u,
                           iface = iface,
                           meta = meta,
                           coreOpt = if needCoreProg then SOME core else NONE,
                           unitLocOpt = locOpt
                         }
                       in
                         step (idx + 1, rest, EnvState (nextEnv, []), nextPrior, prep :: accRev, anyEval orelse evalReach)
                       end)
            end

      val prior0 = St.priorStart (St.priorSettingWithExts (opts, Lib.defaultExts))
    in
      step (0, stdUnits, EnvState (env0, []), prior0, [], false)
    end

  fun expandInputs (opts : O.options, progName : string) : expanded_bundle =
    if #whole opts then
      expandChunksSplit (opts, readManifestChunks (opts, progName), readInputs opts)
    else
      let
        val std = prepareStdlib {
          opts = opts,
          progName = progName,
          needUnitCode = false,
          needCoreProg = true,
          supportOpt = NONE,
          evalLayerOpt = NONE
        }
        val userChunks = readInputs opts
        fun stepUser ({file, text} : source_chunk, (curEnv, expsRev, macsRev, warnsRev, lastPkg, lastDecls)) =
          let
            val beforeMac = currentExportedMacroCount curEnv
            val res = Ex.expandCompileFileSource (curEnv, file, text)
            val () =
              if Pass.linting' 0 then EL.checkExpandResult (EL.defaultOptions, res) else ()
            val p = #program res
            val unitMacs = List.drop (#macros res, beforeMac)
          in
            (#env res,
             #init p :: expsRev,
             List.rev unitMacs @ macsRev,
             List.rev (#warnings res) @ warnsRev,
             #package p,
             #decls p)
          end
        val stdExpsRev =
          List.foldl (fn (pu : prepared_stdlib_unit, acc) =>
            case #coreOpt pu of SOME c => #init c :: acc | NONE => acc) [] (#units std)
        val stdLastPkg =
          case List.rev (#units std) of
            u :: _ => #package (#iface u)
          | [] => SOME "COMMON-LISP-USER"
        val stdLastDecls =
          case List.rev (#units std) of
            u :: _ => #decls (#iface u)
          | [] => []
        val acc0 = (#getEnv std (), stdExpsRev, [], [], stdLastPkg, stdLastDecls)
        val (finalEnv, expsRev, macsRev, warnsRev, lastPkg, lastDecls) =
          List.foldl stepUser acc0 userChunks
        val rawProg : C.program = {
          package = lastPkg,
          decls = lastDecls,
          init = wrapProgn (List.rev expsRev)
        }
        val coreProg = checkCoreProgram rawProg
      in
        {readerConfig = #readerConfig std,
         env = finalEnv,
         coreProg = coreProg,
         macros = List.rev macsRev,
         warnings = List.rev warnsRev}
      end

  fun checkInputsOnly (opts : O.options, progName : string) : expanded_bundle =
    if #whole opts then
      expandChunksSplit (opts, readManifestChunks (opts, progName), readInputs opts)
    else
      let
        val std = prepareStdlib {
          opts = opts,
          progName = progName,
          needUnitCode = false,
          needCoreProg = false,
          supportOpt = NONE,
          evalLayerOpt = NONE
        }
        val userChunks = readInputs opts
        fun stepUser ({file, text} : source_chunk, (curEnv, expsRev, macsRev, warnsRev, lastPkg, lastDecls)) =
          let
            val beforeMac = currentExportedMacroCount curEnv
            val res = Ex.expandCompileFileSource (curEnv, file, text)
            val () =
              if Pass.linting' 0 then EL.checkExpandResult (EL.defaultOptions, res) else ()
            val p = #program res
            val unitMacs = List.drop (#macros res, beforeMac)
          in
            (#env res,
             #init p :: expsRev,
             List.rev unitMacs @ macsRev,
             List.rev (#warnings res) @ warnsRev,
             #package p,
             #decls p)
          end
        val stdLastPkg =
          case List.rev (#units std) of
            u :: _ => #package (#iface u)
          | [] => SOME "COMMON-LISP-USER"
        val stdLastDecls =
          case List.rev (#units std) of
            u :: _ => #decls (#iface u)
          | [] => []
        val acc0 = (#getEnv std (), [], [], [], stdLastPkg, stdLastDecls)
        val (finalEnv, expsRev, macsRev, warnsRev, lastPkg, lastDecls) =
          List.foldl stepUser acc0 userChunks
        val rawProg : C.program = {
          package = lastPkg,
          decls = lastDecls,
          init = wrapProgn (List.rev expsRev)
        }
        val coreProg = checkCoreProgram rawProg
      in
        {readerConfig = #readerConfig std,
         env = finalEnv,
         coreProg = coreProg,
         macros = List.rev macsRev,
         warnings = List.rev warnsRev}
      end

  fun compileToFasl (opts : O.options, progName : string, file : string, outPath : string) : unit =
    let
      val std = prepareStdlib {
        opts = opts,
        progName = progName,
        needUnitCode = false,
        needCoreProg = false,
        supportOpt = NONE,
        evalLayerOpt = NONE
      }
      val envAfterBoot = #getEnv std ()
      val beforeMac = currentExportedMacroCount envAfterBoot
      val src = readFile file
      val res = Ex.expandCompileFileSource (envAfterBoot, file, src)
      val () =
        if Pass.linting' 0 then EL.checkExpandResult (EL.defaultOptions, res) else ()
      val coreProg = checkCoreProgram (#program res)
      val userMacs = List.drop (#macros res, beforeMac)
      val ltvs =
        List.map (fn (id, form, ro) => {id = id, form = form, readOnly = ro})
                 (C.collectLoadTimeValues (#init coreProg))
      val faslMacros =
        List.map (fn {name, core} => {name = name, core = core}) userMacs
      val faslUnit : F.fasl_unit = {
        version = F.formatVersion,
        sourceFile = file,
        package = #package coreProg,
        symbols = #decls coreProg,
        literals = [],
        loadTimeValues = ltvs,
        macros = faslMacros,
        payload = F.CorePayload coreProg
      }
    in
      F.writeFile (outPath, faslUnit)
    end

  (* ---- Pre-linked base image (`RLB1`) + incremental `.rbc` linker ---- *)

  fun baseHeaderDigestMatches (path : string, expectedTarget : string, expectedFp : int, expectedDigest : string) : bool =
    let
      val inp = BinIO.openIn path
      val head = Byte.bytesToString (BinIO.inputN (inp, 512))
      val () = BinIO.closeIn inp
      val r = Pickle.reader head
      val magic = Pickle.rstring r
      val ver = Pickle.rint r
      val fp = Pickle.rint r
      val tgt = Pickle.rstring r
      val dig = Pickle.rstring r
    in
      magic = "RLB1"
      andalso ver = Opcodes.rbcVersion
      andalso fp = expectedFp
      andalso tgt = expectedTarget
      andalso dig = expectedDigest
    end
    handle Pickle.Bad _ => false | IO.Io _ => false | Subscript => false | Overflow => false

  fun writePrelinkedBase
      {baseDigest : string, target : string, units : Link.unitCode list, outPath : string} : unit =
    let
      val () = CompilerSettings.target := target
      val () = setTargetOpcodes target
      val fp = MidPipeline.fingerprint ()
      val (targetFn, linkedVec) =
        if target = "registers" then (Regs.program, RegCodes.linked)
        else (Stack.program, Opcodes.linked)
      val prog : Code.program = Link.program (targetFn, linkedVec, units)
      val allLast = !Link.lastExports
      val () = Link.lastExports := []

      val exportsRev : (string * int) list ref = ref []
      val globalsRev : (string * int) list ref = ref []
      val exportFuncSet = ref IntSet.empty
      val () =
        List.app (fn (unitId, entries) =>
          List.app (fn (k, num, idx) =>
            if k = 0 andalso num >= 0 then
              (exportsRev := (unitId ^ "\000" ^ Int.toString num, idx) :: !exportsRev;
               exportFuncSet := IntSet.add (!exportFuncSet, idx))
            else if k = 1 then
              globalsRev := (unitId ^ "\000" ^ Int.toString num, idx) :: !globalsRev
            else ()) entries) allLast

      val allFuncs = #funcs prog
      val nBaseFuncs = List.length allFuncs - 1
      val baseFuncs = List.take (allFuncs, nBaseFuncs)
      val baseVec = Vector.fromList baseFuncs

      val labels : int array = Array.array (#nlabels prog, ~1)
      val lineEntriesRev : (int * int * int * int * int) list ref = ref []
      val (startsRev, baseCodeLen) =
        List.foldl (fn (f : Code.func, (stAcc, off)) =>
          let
            val off' =
              List.foldl (fn (it, o') =>
                (case it of
                   Code.Lab l => Array.update (labels, l, o')
                 | Code.Pos (fi, ln, cl, inl) => lineEntriesRev := (o', fi, ln, cl, inl) :: !lineEntriesRev
                 | _ => ();
                 o' + Code.itemSize it)) off (#code f)
          in
            ((#id f, off) :: stAcc, off')
          end) ([], 0) baseFuncs
      val starts = List.rev startsRev
      val lineEntries = List.rev (!lineEntriesRev)

      fun deltaEncodeLines (entries, state0) =
        let
          fun go ([], st, acc) = (String.concat (List.rev acc), st)
            | go ((pc, fi, ln, cl, inl) :: rest, (pc0, fi0, ln0, cl0, inl0), acc) =
                let
                  val chunk =
                    Emit.uvar (pc - pc0)
                    ^ Emit.svar (fi - fi0)
                    ^ Emit.svar (ln - ln0)
                    ^ Emit.svar (cl - cl0)
                    ^ Emit.svar (inl - inl0)
                in
                  go (rest, (pc, fi, ln, cl, inl), chunk :: acc)
                end
        in
          go (entries, state0, [])
        end

      val (baseLineBytes, lastLineState) = deltaEncodeLines (lineEntries, (0, 0, 0, 0, 0))
      val baseNLines = List.length lineEntries

      fun labelOffset l =
        let val o' = Array.sub (labels, l) in
          if o' < 0 then raise Error "writePrelinkedBase: unresolved label" else o'
        end

      fun constBytes c =
        case c of
          Literal.CInt i => Emit.u8 0 ^ Emit.i64 i
        | Literal.CWord w => Emit.u8 1 ^ Emit.i64 w
        | Literal.CInt64 i => Emit.u8 5 ^ Emit.i64 i
        | Literal.CWord64 w => Emit.u8 6 ^ Emit.i64 w
        | Literal.CReal r => Emit.u8 2 ^ Emit.str (Emit.realText r)
        | Literal.CString s => Emit.u8 3 ^ Emit.str s
        | Literal.CChar c => Emit.u8 4 ^ Emit.u8 c

      fun funcEntry (f : Code.func, (_, off)) =
        Emit.u32 off ^ Emit.u32 (#nlocals f) ^ Emit.str (#name f)

      fun pieces (it, acc) =
        case it of
          Code.Op (opc, []) => String.str (Char.chr opc) :: acc
        | Code.Op (opc, [a]) => String.str (Char.chr opc) :: Emit.u32 a :: acc
        | Code.Op (opc, args) => String.str (Char.chr opc) :: List.foldr (fn (a, acc) => Emit.u32 a :: acc) acc args
        | Code.Ops (opc, args) =>
            String.str (Char.chr opc)
            :: List.foldr (fn (Code.I a, acc) => Emit.u32 a :: acc
                            | (Code.L l, acc) => Emit.u32 (labelOffset l) :: acc) acc args
        | Code.OpLab (opc, l) => String.str (Char.chr opc) :: Emit.u32 (labelOffset l) :: acc
        | Code.OpLabImm (opc, l, i) => String.str (Char.chr opc) :: Emit.u32 (labelOffset l) :: Emit.u32 i :: acc
        | Code.Lab _ => acc
        | Code.Pos _ => acc

      fun codeString (f : Code.func) =
        String.concat (List.foldr (fn (it, acc) => pieces (it, acc)) [] (#code f))

      val baseConstsBytes = String.concat (List.map constBytes (#consts prog))
      val baseNConsts = List.length (#consts prog)
      val baseFuncTableBytes = String.concat (ListPair.map funcEntry (baseFuncs, starts))
      val baseCodeBytes = String.concat (List.map codeString baseFuncs)

      val (namesRev, _, nameIdx) =
        List.foldl (fn ((name, _, _, _, _), acc as (ns, n, m)) =>
          if StringMap.member (m, name) then acc
          else (name :: ns, n + 1, StringMap.insert (m, name, n)))
          ([], 0, StringMap.empty) (#inlines prog)
      val baseInlineNames = List.rev namesRev
      val baseNInlines = List.length (#inlines prog)
      val baseFramesBytes =
        String.concat (List.map (fn (name, f, l, c, parent) =>
          Emit.uvar (StringMap.lookup (nameIdx, name)) ^ Emit.uvar f ^ Emit.uvar l ^ Emit.uvar c ^ Emit.uvar parent)
          (#inlines prog))

      val hasMeta = not (List.all (fn f => not (isSome (#meta f))) baseFuncs)
      fun metaBytesOf (f : Code.func) : string =
        case #meta f of
          NONE => raise Error "writePrelinkedBase: missing function meta"
        | SOME m =>
            Emit.u32 (#arity m) ^ Emit.u32 (List.length (#reps m))
            ^ String.concat (List.map Emit.u8 (#reps m))
            ^ Emit.u32 (List.length (#blocks m))
            ^ String.concat (List.map (fn (l, ps) =>
                Emit.u32 (labelOffset l) ^ Emit.u32 (List.length ps) ^ String.concat (List.map Emit.u32 ps)) (#blocks m))
            ^ Emit.u32 (List.length (#loops m))
            ^ String.concat (List.map (fn l => Emit.u32 (labelOffset l)) (#loops m))

      val baseMetaBytes =
        if not hasMeta then ""
        else String.concat (List.map metaBytesOf baseFuncs)

      val exportMetas =
        IntSet.foldr (fn (idx, acc) =>
          if idx >= 0 andalso idx < Vector.length baseVec then
            let val f = Vector.sub (baseVec, idx) in
              case #meta f of
                NONE => acc
              | SOME m => (idx, #name f, #arity m, #reps m, #result m) :: acc
            end
          else acc) [] (!exportFuncSet)

      val w = Pickle.writer ()
      val (lPc, lFi, lLn, lCl, lInl) = lastLineState
    in
      Pickle.string (w, "RLB1");
      Pickle.int (w, Opcodes.rbcVersion);
      Pickle.int (w, fp);
      Pickle.string (w, target);
      Pickle.string (w, baseDigest);
      Pickle.int (w, baseNConsts);
      Pickle.int (w, #nglobals prog);
      Pickle.int (w, nBaseFuncs);
      Pickle.int (w, baseCodeLen);
      Pickle.list Pickle.string (w, #files prog);
      Pickle.int (w, baseNLines);
      Pickle.int (w, lPc);
      Pickle.int (w, lFi);
      Pickle.int (w, lLn);
      Pickle.int (w, lCl);
      Pickle.int (w, lInl);
      Pickle.list Pickle.string (w, baseInlineNames);
      Pickle.int (w, baseNInlines);
      Pickle.bool (w, hasMeta);
      Pickle.list Pickle.int (w, #globalReps prog);
      Pickle.list (fn (w, (k, v)) => (Pickle.string (w, k); Pickle.int (w, v))) (w, List.rev (!exportsRev));
      Pickle.list (fn (w, (k, v)) => (Pickle.string (w, k); Pickle.int (w, v))) (w, List.rev (!globalsRev));
      Pickle.list (fn (w, (idx, nm, ar, rs, res)) =>
        (Pickle.int (w, idx); Pickle.string (w, nm); Pickle.int (w, ar);
         Pickle.list Pickle.int (w, rs); Pickle.int (w, res))) (w, exportMetas);
      Pickle.string (w, baseConstsBytes);
      Pickle.string (w, baseFuncTableBytes);
      Pickle.string (w, baseCodeBytes);
      Pickle.string (w, baseLineBytes);
      Pickle.string (w, baseFramesBytes);
      Pickle.string (w, baseMetaBytes);
      writeBytes (outPath, Pickle.contents w)
    end

  fun linkWithBase
      {basePath : string, tailUnits : Link.unitCode list, target : string, out : string} : unit =
    let
      val () = CompilerSettings.target := target
      val () = setTargetOpcodes target
      val fp = MidPipeline.fingerprint ()
      val (targetFn, linkedVec) =
        if target = "registers" then (Regs.program, RegCodes.linked)
        else (Stack.program, Opcodes.linked)

      val raw = bytesOf basePath
      val r = Pickle.reader raw
      val magic = Pickle.rstring r
      val ver = Pickle.rint r
      val bFp = Pickle.rint r
      val bTgt = Pickle.rstring r
      val _ = Pickle.rstring r
      val () =
        if magic = "RLB1" andalso ver = Opcodes.rbcVersion andalso bFp = fp andalso bTgt = target then ()
        else raise Error ("prelinked base header mismatch: " ^ basePath)

      val baseNConsts = Pickle.rint r
      val baseNGlobals = Pickle.rint r
      val nBaseFuncs = Pickle.rint r
      val baseCodeLen = Pickle.rint r
      val baseFiles = Pickle.rlist Pickle.rstring r
      val baseNLines = Pickle.rint r
      val lPc = Pickle.rint r
      val lFi = Pickle.rint r
      val lLn = Pickle.rint r
      val lCl = Pickle.rint r
      val lInl = Pickle.rint r
      val baseInlineNames = Pickle.rlist Pickle.rstring r
      val baseNInlines = Pickle.rint r
      val hasMeta = Pickle.rbool r
      val baseGlobalReps = Pickle.rlist Pickle.rint r
      val baseExports = Pickle.rlist (fn r => let val k = Pickle.rstring r in (k, Pickle.rint r) end) r
      val baseGlobals = Pickle.rlist (fn r => let val k = Pickle.rstring r in (k, Pickle.rint r) end) r
      val baseExportMetas =
        Pickle.rlist (fn r =>
          let
            val idx = Pickle.rint r
            val nm = Pickle.rstring r
            val ar = Pickle.rint r
            val rs = Pickle.rlist Pickle.rint r
            val res = Pickle.rint r
          in
            (idx, nm, ar, rs, res)
          end) r
      val baseConstsBytes = Pickle.rstring r
      val baseFuncTableBytes = Pickle.rstring r
      val baseCodeBytes = Pickle.rstring r
      val baseLineBytes = Pickle.rstring r
      val baseFramesBytes = Pickle.rstring r
      val baseMetaBytes = Pickle.rstring r

      val units =
        tailUnits @ [{code = Link.endFunction targetFn, identity = "", provenance = NONE, globals = [], imports = [], exports = []}]

      val exportedMap : int StringMap.map ref =
        ref (List.foldl (fn ((k, v), m) => StringMap.insert (m, k, v)) StringMap.empty baseExports)
      val globalMapRef : int StringMap.map ref =
        ref (List.foldl (fn ((k, v), m) => StringMap.insert (m, k, v)) StringMap.empty baseGlobals)

      fun keyStr ({unit, number} : Link.key) : string =
        unit ^ "\000" ^ Int.toString number

      val fbases =
        Vector.fromList (List.rev (#2 (List.foldl (fn (u : Link.unitCode, (b, acc)) =>
          (b + List.length (#funcs (#code u)), b :: acc)) (nBaseFuncs, []) units)))

      val () =
        ignore (List.foldl (fn (u : Link.unitCode, i) =>
          let val fb = Vector.sub (fbases, i) in
            List.app (fn (n, f) =>
              exportedMap := StringMap.insert (!exportedMap, keyStr {unit = #identity u, number = n}, fb + f))
              (#exports u);
            i + 1
          end) 0 units)

      val newFilesRev : string list ref = ref []
      val nfiles = ref (List.length baseFiles)
      val fileIndex : int StringMap.map ref =
        ref (#2 (List.foldl (fn (nm, (i, m)) => (i + 1, StringMap.insert (m, nm, i))) (0, StringMap.empty) baseFiles))
      fun fileIdx name =
        case StringMap.find (!fileIndex, name) of
          SOME i => i
        | NONE =>
            let val i = !nfiles in
              newFilesRev := name :: !newFilesRev;
              nfiles := i + 1;
              fileIndex := StringMap.insert (!fileIndex, name, i);
              i
            end

      val tailInlinesRev : (string * int * int * int * int) list ref = ref []
      val ninlines = ref baseNInlines
      val tailConstsRev : Literal.const list ref = ref []
      val nconsts = ref baseNConsts
      val nglobals = ref baseNGlobals
      val tailGlobalRepsRev : (int * int) list ref = ref []
      val callsRev : (string * Link.key * int * int * int list * int) list ref = ref []
      val readsRev : (string * Link.key * int * int) list ref = ref []
      val nlabels = ref 0

      fun linkTailUnit (i : int, u : Link.unitCode) : Code.func list =
        let
          val code = #code u
          val fbase = Vector.sub (fbases, i)
          val nown = List.length (#funcs code)
          val cbase = !nconsts
          val lbase = !nlabels
          val ibase = !ninlines

          val stamps = Array.tabulate (#nglobals code, fn _ => "")
          val () = List.app (fn (k, ix) => Array.update (stamps, ix, keyStr k)) (#globals u)
          val own =
            List.foldl (fn (({unit, ...} : Link.key, ix), m) =>
              if unit = #identity u then StringMap.insert (m, Array.sub (stamps, ix), ()) else m)
              StringMap.empty (#globals u)
          val () =
            Array.app (fn st =>
              if StringMap.member (own, st) andalso not (StringMap.member (!globalMapRef, st)) then
                (globalMapRef := StringMap.insert (!globalMapRef, st, !nglobals);
                 nglobals := !nglobals + 1)
              else ()) stamps
          val gMap =
            Array.tabulate (Array.length stamps, fn ix =>
              let val st = Array.sub (stamps, ix) in
                case StringMap.find (!globalMapRef, st) of
                  SOME g => g
                | NONE => raise Error ("linkWithBase: global not defined before: " ^ st)
              end)

          val () =
            case #globalReps code of
              [] => ()
            | rs =>
                let val rv = Vector.fromList rs in
                  List.app (fn (k : Link.key, ix) =>
                    if #unit k = #identity u andalso ix >= 0 andalso ix < Vector.length rv then
                      tailGlobalRepsRev := (Array.sub (gMap, ix), Vector.sub (rv, ix)) :: !tailGlobalRepsRev
                    else ()) (#globals u)
                end

          val impMap = List.foldl (fn ((ix, k), m) => IntMap.insert (m, ix, k)) IntMap.empty (#imports u)
          fun func f =
            if f < nown then fbase + f
            else
              case IntMap.find (impMap, f) of
                SOME (k as {unit, number}) =>
                  if unit = "" andalso number = ~1 then Vector.sub (fbases, i + 1)
                  else
                    (case StringMap.find (!exportedMap, keyStr k) of
                       SOME g => g
                     | NONE => raise Error ("linkWithBase: missing exported function " ^ unit ^ "#" ^ Int.toString number))
              | NONE => raise Error ("linkWithBase: missing function import " ^ Int.toString f)

          fun global g = Array.sub (gMap, g)

          val () =
            if not (Link.checking ()) then ()
            else
              let val {calls = cs, reads = rs} = #expects code in
                List.app (fn (fid, n, masks, rm) =>
                  if fid < nown then ()
                  else
                    case IntMap.find (impMap, fid) of
                      SOME k => callsRev := (#identity u, k, func fid, n, masks, rm) :: !callsRev
                    | NONE => ()) cs;
                case rs of
                  [] => ()
                | _ =>
                    let val rv = Vector.fromList rs in
                      List.app (fn (k : Link.key, ix) =>
                        if #unit k = #identity u orelse ix < 0 orelse ix >= Vector.length rv then ()
                        else
                          let val m = Vector.sub (rv, ix) in
                            if m = 0 then () else readsRev := (#identity u, k, global ix, m) :: !readsRev
                          end) (#globals u)
                    end
              end

          fun renumber (kind, v) =
            case kind of
              0 => func v
            | 1 => global v
            | _ => cbase + v

          fun operands (opc, args : 'a list, get : 'a -> int option, put : 'a * int -> 'a) : 'a list =
            let
              val ks = Vector.sub (linkedVec, opc)
              fun go (_, []) = []
                | go (n, a :: rest) =
                    (case (List.find (fn (p, _) => p = n) ks, get a) of
                       (SOME (_, k), SOME v) => put (a, renumber (k, v))
                     | _ => a) :: go (n + 1, rest)
            in
              go (0, args)
            end

          val files = Vector.fromList (#files code)
          val fMap = Vector.map fileIdx files
          fun file f = if f >= 0 andalso f < Vector.length fMap then Vector.sub (fMap, f) else f
          fun inline j = if j = 0 then 0 else ibase + j

          fun item it =
            case it of
              Code.Op (opc, args) => Code.Op (opc, operands (opc, args, SOME, fn (_, v) => v))
            | Code.Ops (opc, args) =>
                Code.Ops (opc, List.map (fn Code.I v => Code.I v | Code.L l => Code.L (lbase + l))
                                        (operands (opc, args, fn Code.I v => SOME v | Code.L _ => NONE, fn (_, v) => Code.I v)))
            | Code.OpLab (opc, l) => Code.OpLab (opc, lbase + l)
            | Code.OpLabImm (opc, l, x) => Code.OpLabImm (opc, lbase + l, x)
            | Code.Lab l => Code.Lab (lbase + l)
            | Code.Pos (f, line, col, j) => Code.Pos (file f, line, col, inline j)

          fun metaOpt NONE = NONE
            | metaOpt (SOME {arity, reps, blocks, loops, result, captures} : Code.meta option) =
                SOME {arity = arity, reps = reps,
                      blocks = List.map (fn (l, ps) => (lbase + l, ps)) blocks,
                      loops = List.map (fn l => lbase + l) loops,
                      result = result, captures = captures}

          val () =
            List.app (fn (name, f, line, col, parent) =>
              (tailInlinesRev := (name, if line = 0 then f else file f, line, col, inline parent) :: !tailInlinesRev;
               ninlines := !ninlines + 1)) (#inlines code)
          val () =
            List.app (fn c => (tailConstsRev := c :: !tailConstsRev; nconsts := !nconsts + 1)) (#consts code)
          val () = nlabels := lbase + #nlabels code
        in
          List.map (fn ({id, nlocals, code, name, meta} : Code.func) =>
            {id = fbase + id, nlocals = nlocals, code = List.map item code, name = name, meta = metaOpt meta}) (#funcs code)
        end

      val tailFuncs =
        List.concat (List.rev (#2 (List.foldl (fn (u, (i, acc)) =>
          (i + 1, linkTailUnit (i, u) :: acc)) (0, []) units)))

      (* Verify tail calls & reads against base + tail exports *)
      val () =
        if List.null (!callsRev) andalso List.null (!readsRev) then ()
        else Pass.checkAt ("link", 0) (fn () =>
          let
            val baseMetaMap =
              List.foldl (fn ((idx, nm, ar, rs, res), m) =>
                IntMap.insert (m, idx, (nm, ar, rs, res))) IntMap.empty baseExportMetas
            val tailMetaMap =
              List.foldl (fn (f : Code.func, m) =>
                case #meta f of
                  NONE => m
                | SOME mt => IntMap.insert (m, #id f, (#name f, #arity mt, #reps mt, #result mt))) IntMap.empty tailFuncs
            val grepsArr = Array.array (!nglobals, 0)
            val _ = List.foldl (fn (r, i) => (Array.update (grepsArr, i, r); i + 1)) 0 baseGlobalReps
            val () = List.app (fn (g, r) => Array.update (grepsArr, g, r)) (!tailGlobalRepsRev)
            val wrong : string list ref = ref []
            fun no msg = wrong := msg :: !wrong
            fun named what ({unit, number} : Link.key) =
              if unit = "" then "the next unit's top level" else unit ^ "'s " ^ what ^ " " ^ Int.toString number
            fun findMeta g =
              case IntMap.find (baseMetaMap, g) of
                SOME x => SOME x
              | NONE => IntMap.find (tailMetaMap, g)
            fun call (importer, k, g, n, masks, rm) =
              case findMeta g of
                SOME (name, arity, reps, result) =>
                  let
                    val what = importer ^ " calls " ^ name ^ " (" ^ named "function" k ^ ")"
                    val rv = Vector.fromList reps
                  in
                    if n <> arity then no (what ^ " with wrong arity")
                    else
                      (ignore (List.foldl (fn (mask, j) =>
                                            let val q = if j < Vector.length rv then Vector.sub (rv, j) else 0 in
                                              List.app (fn r => if Link.fits (r, q) then ()
                                                                else no (what ^ " arg " ^ Int.toString j ^ " rep mismatch"))
                                                       (Link.repsIn mask);
                                              j + 1
                                            end) 0 masks);
                       List.app (fn e => if Link.fits (result, e) then ()
                                         else no (what ^ " result rep mismatch")) (Link.repsIn rm))
                  end
              | NONE => ()
            fun read (importer, k, g, mask) =
              let val q = if g >= 0 andalso g < Array.length grepsArr then Array.sub (grepsArr, g) else 0 in
                List.app (fn r => if Link.fits (q, r) then ()
                                  else no (importer ^ " reads " ^ named "global" k ^ " as " ^ Link.repName r))
                         (Link.repsIn mask)
              end
          in
            List.app call (List.rev (!callsRev));
            if List.null baseGlobalReps andalso List.null (!tailGlobalRepsRev) then ()
            else List.app read (List.rev (!readsRev));
            case List.rev (!wrong) of
              [] => ()
            | ws => raise Link.Mismatch (String.concatWith "; " (List.take (ws, Int.min (3, List.length ws))))
          end) ()

      val labels : int array = Array.array (!nlabels, ~1)
      val tailLinesRev : (int * int * int * int * int) list ref = ref []
      val (tailStartsRev, endOff) =
        List.foldl (fn (f : Code.func, (stAcc, off)) =>
          let
            val off' =
              List.foldl (fn (it, o') =>
                (case it of
                   Code.Lab l => Array.update (labels, l, o')
                 | Code.Pos (fi, ln, cl, inl) => tailLinesRev := (o', fi, ln, cl, inl) :: !tailLinesRev
                 | _ => ();
                 o' + Code.itemSize it)) off (#code f)
          in
            ((#id f, off) :: stAcc, off')
          end) ([], baseCodeLen) tailFuncs
      val tailStarts = List.rev tailStartsRev
      val tailCodeLen = endOff - baseCodeLen
      val tailLines = List.rev (!tailLinesRev)

      fun encodeTailLines ([], _, acc) = String.concat (List.rev acc)
        | encodeTailLines ((pc, fi, ln, cl, inl) :: rest, (pc0, fi0, ln0, cl0, inl0), acc) =
            let
              val chunk =
                Emit.uvar (pc - pc0) ^ Emit.svar (fi - fi0) ^ Emit.svar (ln - ln0) ^ Emit.svar (cl - cl0) ^ Emit.svar (inl - inl0)
            in
              encodeTailLines (rest, (pc, fi, ln, cl, inl), chunk :: acc)
            end
      val tailLineBytes = encodeTailLines (tailLines, (lPc, lFi, lLn, lCl, lInl), [])

      fun labelOffset l =
        let val o' = Array.sub (labels, l) in
          if o' < 0 then raise Error "linkWithBase: unresolved label" else o'
        end

      fun constBytes c =
        case c of
          Literal.CInt i => Emit.u8 0 ^ Emit.i64 i
        | Literal.CWord w => Emit.u8 1 ^ Emit.i64 w
        | Literal.CInt64 i => Emit.u8 5 ^ Emit.i64 i
        | Literal.CWord64 w => Emit.u8 6 ^ Emit.i64 w
        | Literal.CReal r => Emit.u8 2 ^ Emit.str (Emit.realText r)
        | Literal.CString s => Emit.u8 3 ^ Emit.str s
        | Literal.CChar c => Emit.u8 4 ^ Emit.u8 c

      fun funcEntry (f : Code.func, (_, off)) =
        Emit.u32 off ^ Emit.u32 (#nlocals f) ^ Emit.str (#name f)

      fun pieces (it, acc) =
        case it of
          Code.Op (opc, []) => String.str (Char.chr opc) :: acc
        | Code.Op (opc, [a]) => String.str (Char.chr opc) :: Emit.u32 a :: acc
        | Code.Op (opc, args) => String.str (Char.chr opc) :: List.foldr (fn (a, acc) => Emit.u32 a :: acc) acc args
        | Code.Ops (opc, args) =>
            String.str (Char.chr opc)
            :: List.foldr (fn (Code.I a, acc) => Emit.u32 a :: acc
                            | (Code.L l, acc) => Emit.u32 (labelOffset l) :: acc) acc args
        | Code.OpLab (opc, l) => String.str (Char.chr opc) :: Emit.u32 (labelOffset l) :: acc
        | Code.OpLabImm (opc, l, i) => String.str (Char.chr opc) :: Emit.u32 (labelOffset l) :: Emit.u32 i :: acc
        | Code.Lab _ => acc
        | Code.Pos _ => acc

      fun codeString (f : Code.func) =
        String.concat (List.foldr (fn (it, acc) => pieces (it, acc)) [] (#code f))

      val tailConsts = List.rev (!tailConstsRev)
      val tailConstsBytes = String.concat (List.map constBytes tailConsts)
      val tailFuncTableBytes = String.concat (ListPair.map funcEntry (tailFuncs, tailStarts))
      val tailCodeChunks = List.map codeString tailFuncs

      val tailInlines = List.rev (!tailInlinesRev)
      val baseNameIdx0 =
        #2 (List.foldl (fn (nm, (i, m)) => (i + 1, StringMap.insert (m, nm, i)))
                       (0, StringMap.empty) baseInlineNames)
      val (newNamesRev, _, fullNameIdx) =
        List.foldl (fn ((name, _, _, _, _), acc as (ns, n, m)) =>
          if StringMap.member (m, name) then acc
          else (name :: ns, n + 1, StringMap.insert (m, name, n)))
          ([], List.length baseInlineNames, baseNameIdx0) tailInlines
      val newInlineNames = List.rev newNamesRev
      val tailFramesBytes =
        String.concat (List.map (fn (name, f, l, c, parent) =>
          Emit.uvar (StringMap.lookup (fullNameIdx, name)) ^ Emit.uvar f ^ Emit.uvar l ^ Emit.uvar c ^ Emit.uvar parent)
          tailInlines)

      fun metaBytesOf (f : Code.func) : string =
        case #meta f of
          NONE => raise Error "linkWithBase: missing function meta"
        | SOME m =>
            Emit.u32 (#arity m) ^ Emit.u32 (List.length (#reps m))
            ^ String.concat (List.map Emit.u8 (#reps m))
            ^ Emit.u32 (List.length (#blocks m))
            ^ String.concat (List.map (fn (l, ps) =>
                Emit.u32 (labelOffset l) ^ Emit.u32 (List.length ps) ^ String.concat (List.map Emit.u32 ps)) (#blocks m))
            ^ Emit.u32 (List.length (#loops m))
            ^ String.concat (List.map (fn l => Emit.u32 (labelOffset l)) (#loops m))

      val totalFuncs = nBaseFuncs + List.length tailFuncs
      val tailMetaBytes =
        if not hasMeta then ""
        else String.concat (List.map metaBytesOf tailFuncs)

      val newFiles = List.rev (!newFilesRev)
      val totalLines = baseNLines + List.length tailLines
      val totalLineBytesLen = String.size baseLineBytes + String.size tailLineBytes
      val totalNames = List.length baseInlineNames + List.length newInlineNames
      val totalFramesLen = String.size baseFramesBytes + String.size tailFramesBytes

      val chunks : string list =
        [Emit.magic, Emit.u32 Opcodes.rbcVersion, Emit.u32 fp,
         Emit.u32 (!nconsts), baseConstsBytes, tailConstsBytes,
         Emit.u32 (!nglobals),
         Emit.u32 totalFuncs, baseFuncTableBytes, tailFuncTableBytes,
         Emit.u32 endOff,
         baseCodeBytes]
        @ tailCodeChunks
        @ [Emit.u32 (!nfiles),
           String.concat (List.map Emit.str baseFiles),
           String.concat (List.map Emit.str newFiles),
           Emit.u32 totalLines, Emit.u32 totalLineBytesLen, baseLineBytes, tailLineBytes,
           Emit.u32 totalNames,
           String.concat (List.map Emit.str baseInlineNames),
           String.concat (List.map Emit.str newInlineNames),
           Emit.u32 (!ninlines), Emit.u32 totalFramesLen, baseFramesBytes, tailFramesBytes,
           if not hasMeta then Emit.u32 0 else Emit.u32 totalFuncs,
           baseMetaBytes, tailMetaBytes]

      val {dir, file} = OS.Path.splitDirFile out
      val reservation = OS.FileSys.tmpName ()
      val temporary = OS.Path.joinDirFile {dir = dir, file = "." ^ file ^ "." ^ OS.Path.file reservation}
      fun remove p = OS.FileSys.remove p handle _ => ()
      fun clean () = (remove temporary; remove reservation)
      fun write () =
        let val outs = BinIO.openOut temporary in
          (List.app (fn s => if s = "" then () else BinIO.output (outs, Byte.stringToBytes s)) chunks;
           BinIO.closeOut outs)
          handle ex => (BinIO.closeOut outs handle _ => (); raise ex)
        end
    in
      (write (); OS.FileSys.rename {old = temporary, new = out}; remove reservation)
      handle ex => (clean (); raise ex)
    end

  fun emitStdlib (opts : O.options, progName : string, outDir : string) : unit =
    let val savedTarget = !CompilerSettings.target in
      (let
      val shareDir = findShareDir (opts, progName)
      val ansiDescs =
        Lib.loadUnits {shareDir = shareDir, config = {dialect = #dialect opts, exts = Lib.defaultExts}}
      val extDescs =
        List.filter (fn u => Option.isSome (#ext u))
                    (Lib.loadUnits {shareDir = shareDir, config = {dialect = #dialect opts, exts = Lib.modernExts}})

      val supRoot = findSupportDir (opts, progName)
      val () = ensureDir outDir
      val ifacesDir = pathJoin (outDir, "ifaces")
      val regDir = pathJoin (outDir, "registers")
      val stackDir = pathJoin (outDir, "stack")
      val () = ensureDir ifacesDir
      val () = ensureDir regDir
      val () = ensureDir stackDir

      fun expandAndEmitUnits () : string list * string list * string =
        let
          val supReg = Abi.loadDir (pathJoin (supRoot, "registers"))
          val supStack = Abi.loadDir (pathJoin (supRoot, "stack"))

          val ansiRbuNamesRev : string list ref = ref []
          val ansiFpsRev : string list ref = ref []
          val manifestRowsRev : string list ref = ref []

          val rCfg = makeReaderConfigFor
            (let val pr = ClPackage.newRegistry () in
               Lib.applyDialectToPkgRegistry (pr, {dialect = #dialect opts, exts = Lib.defaultExts});
               pr
             end,
             {dialect = #dialect opts, exts = Lib.defaultExts})
          val env0 = Ex.initialEnvWithReader rCfg
          val optOpts = clOptOptionsForLevel ()

          fun emitUnitFiles (u : Lib.unit_desc, stem : string, su : If.stdlib_unit, isFirst : bool) : unit =
            let
              val cliPath = pathJoin (ifacesDir, stem ^ ".cli")
              val () = writeBytes (cliPath, If.encodeStdlibUnit su)
              val core = #core su
              fun emitFor (tgt : string, tgtDir : string, supLayer : Abi.layer) =
                let
                  val () = CompilerSettings.target := tgt
                  val () = setTargetOpcodes tgt
                  val fp = MidPipeline.fingerprint ()
                  val {unit, ...} = compileCoreToUnit {
                    identity = #id u,
                    support = supLayer,
                    evalSupport = NONE,
                    optOpts = optOpts,
                    entry = M2M.EntryLibrary,
                    initRuntime = isFirst,
                    prog = core
                  }
                  val rbuPath = pathJoin (tgtDir, stem ^ ".rbu")
                in
                  UnitFile.write (rbuPath, fp, unit)
                end
            in
              emitFor ("registers", regDir, supReg);
              emitFor ("stack", stackDir, supStack)
            end

          fun compileAnsi ([], curEnv, prior, idx) = (curEnv, prior, idx)
            | compileAnsi (u :: rest, curEnv, priorBefore, idx) =
                let
                  val isFirst = (idx = 0)
                  val src = readFile (#absPath u)
                  val srcHash = Pickle.hash src
                  val snap = snapshotBeforeUnit curEnv
                  val res = Ex.expandStdlibSource (curEnv, #absPath u, src)
                  val () = EL.checkExpandResult (EL.defaultOptions, res)
                  val rawCore = checkCoreProgram (#program res)
                  val strippedCore = CT.stripSpans rawCore
                  val unitMacs = List.drop (#macros res, #macroCount snap)
                  val evalR = ClOpt.isEvalReachable strippedCore
                  val iface : If.t = {
                    unitName = #id u,
                    dialect = #dialect opts,
                    exts = Lib.defaultExts,
                    package = #package strippedCore,
                    decls = #decls strippedCore,
                    exportedFuns = [],
                    macros = unitMacs,
                    depFingerprints = [("src", srcHash), ("prior", priorBefore), ("initrt", if isFirst then "1" else "0")],
                    evalReachable = evalR
                  }
                  val meta = extractUnitMeta (snap, #env res, #id u, #absPath u, src)
                  val su : If.stdlib_unit = {iface = iface, meta = meta, core = strippedCore}
                  val stem = unitStem (#id u)
                  val () = emitUnitFiles (u, stem, su, isFirst)
                  val () = ansiRbuNamesRev := (stem ^ ".rbu") :: !ansiRbuNamesRev
                  val () = ansiFpsRev := (#id u ^ ":" ^ If.fingerprint iface) :: !ansiFpsRev
                  val () = manifestRowsRev := (#id u ^ "\t" ^ stem ^ ".cli\t" ^ stem ^ ".rbu") :: !manifestRowsRev
                  val unitKey = St.key (#id u, [("src", srcHash)])
                  val nextPrior = St.priorNext (priorBefore, (#id u, unitKey, If.fingerprint iface))
                in
                  compileAnsi (rest, #env res, nextPrior, idx + 1)
                end

          val prior0 = St.priorStart (St.priorSettingWithExts (opts, Lib.defaultExts))
          val (_, priorAfterAnsi, nextIdx) = compileAnsi (ansiDescs, env0, prior0, 0)
          val ansiIfacesAndMetas : If.stdlib_unit list =
            List.map (fn u =>
              If.decodeStdlibUnit (bytesOf (pathJoin (ifacesDir, unitStem (#id u) ^ ".cli")))) ansiDescs

          fun compileExtOne (u : Lib.unit_desc) : unit =
            case singleExtForUnit u of
              NONE => ()
            | SOME ext =>
                let
                  val extExts = Lib.enableExt (Lib.defaultExts, ext)
                  val extCfg = {dialect = #dialect opts, exts = extExts}
                  val extReg = ClPackage.newRegistry ()
                  val () = Lib.applyDialectToPkgRegistry (extReg, extCfg)
                  val extRCfg = makeReaderConfigFor (extReg, extCfg)
                  val extEnv0 = Ex.initialEnvWithReader extRCfg
                  val macCounter = ref 0
                  val extEnvAnsi =
                    List.foldl (fn (su, eAcc) => replayStdlibUnit (eAcc, su, macCounter)) extEnv0 ansiIfacesAndMetas
                  val src = readFile (#absPath u)
                  val srcHash = Pickle.hash src
                  val snap = snapshotBeforeUnit extEnvAnsi
                  val res = Ex.expandStdlibSource (extEnvAnsi, #absPath u, src)
                  val () = EL.checkExpandResult (EL.defaultOptions, res)
                  val rawCore = checkCoreProgram (#program res)
                  val strippedCore = CT.stripSpans rawCore
                  val unitMacs = List.drop (#macros res, #macroCount snap)
                  val evalR = ClOpt.isEvalReachable strippedCore
                  val iface : If.t = {
                    unitName = #id u,
                    dialect = #dialect opts,
                    exts = extExts,
                    package = #package strippedCore,
                    decls = #decls strippedCore,
                    exportedFuns = [],
                    macros = unitMacs,
                    depFingerprints = [("src", srcHash), ("prior", priorAfterAnsi), ("initrt", if nextIdx = 0 then "1" else "0")],
                    evalReachable = evalR
                  }
                  val meta = extractUnitMeta (snap, #env res, #id u, #absPath u, src)
                  val su : If.stdlib_unit = {iface = iface, meta = meta, core = strippedCore}
                  val stem = unitStem (#id u)
                in
                  emitUnitFiles (u, stem, su, nextIdx = 0);
                  manifestRowsRev := (#id u ^ "\t" ^ stem ^ ".cli\t" ^ stem ^ ".rbu") :: !manifestRowsRev
                end

          val () = List.app compileExtOne extDescs
          val ansiDigest = Pickle.hash (String.concatWith "\n" (List.rev (!ansiFpsRev)))
        in
          (List.rev (!ansiRbuNamesRev), List.rev (!manifestRowsRev), ansiDigest)
        end

      val (ansiRbuNames, manifestRows, ansiDigest) = expandAndEmitUnits ()
      val ansiUnitsTxt = String.concat (List.map (fn s => s ^ "\n") ansiRbuNames)
      val manifestTxt = String.concat (List.map (fn s => s ^ "\n") manifestRows)
      fun writeText (p, s) =
        let val outs = TextIO.openOut p in TextIO.output (outs, s); TextIO.closeOut outs end

      fun emitTargetBases (tgt : string, tgtDir : string) : unit =
        let
          val supLayer = Abi.loadDir (pathJoin (supRoot, tgt))
          val supUnits = Abi.units supLayer
          val supDig = Pickle.hash (Abi.formatManifest supLayer)
          val ansiUnits =
            List.map (fn fnm => #2 (UnitFile.readFile (pathJoin (tgtDir, fnm)))) ansiRbuNames
          val baseDig = Pickle.hash (supDig ^ "\nnone\n" ^ ansiDigest)
          val () = writePrelinkedBase {
            baseDigest = baseDig,
            target = tgt,
            units = supUnits @ ansiUnits,
            outPath = pathJoin (tgtDir, "base.rbl")
          }
          val () =
            case loadEvalLayerOpt (opts, progName, tgt, false) of
              NONE => ()
            | SOME (evalLayer, evalDig) =>
                let
                  val evalUnits = filterDeltaEvalUnits (supUnits, Abi.units evalLayer)
                  val baseEvalDig = Pickle.hash (supDig ^ "\n" ^ evalDig ^ "\n" ^ ansiDigest)
                in
                  writePrelinkedBase {
                    baseDigest = baseEvalDig,
                    target = tgt,
                    units = supUnits @ evalUnits @ ansiUnits,
                    outPath = pathJoin (tgtDir, "base_eval.rbl")
                  }
                end
        in
          ()
        end
    in
      emitTargetBases ("registers", regDir);
      emitTargetBases ("stack", stackDir);
      CompilerSettings.target := savedTarget;
      setTargetOpcodes savedTarget;
      writeText (pathJoin (regDir, "units"), ansiUnitsTxt);
      writeText (pathJoin (stackDir, "units"), ansiUnitsTxt);
      writeText (pathJoin (outDir, "stdlib.manifest"), manifestTxt)
       end)
      handle e => (CompilerSettings.target := savedTarget; setTargetOpcodes savedTarget; raise e)
    end

  fun compileToBytecode
      {opts : O.options, progName : string, prog : C.program,
       isExprEntry : bool, out : string} : unit =
    let
      val target = !CompilerSettings.target
      val () = setTargetOpcodes target
      val supRoot = findSupportDir (opts, progName)
      val supDir = pathJoin (supRoot, target)
      val support = Abi.loadDir supDir
      val supportUnits = Abi.units support
      val evalNeeded = ClOpt.isEvalReachable prog
      val evalLayerOpt = if evalNeeded then loadEvalLayerOpt (opts, progName, target, true) else NONE
      val evalSupportOpt = Option.map #1 evalLayerOpt
      val optOpts = clOptOptionsForLevel ()
      val () =
        if Pass.asked (Pass.dumpAfter, "clopt") then
          ignore (Pass.stage {
            name = "clopt",
            showIn = NONE,
            show = fn (r : ClOpt.opt_result) => CT.toString (#program r),
            check = fn _ => (),
            size = fn (r : ClOpt.opt_result) => String.size (CT.toString (#program r))
          } ClOpt.optimize (optOpts, prog))
        else ()
      val entryMode = if isExprEntry then M2M.EntryPrint else M2M.EntryRun
      val toMidOpts : M2M.options = {
        support = SOME support,
        evalSupport = evalSupportOpt,
        optOptions = optOpts,
        importedFuns = [],
        entry = entryMode,
        initRuntime = true
      }
      val () =
        if Pass.asked (Pass.dumpAfter, "cltomid") then
          ignore (Pass.stage {
            name = "cltomid",
            showIn = NONE,
            show = fn (l : M2M.lowered) => MidText.show (#mid l),
            check = fn _ => (),
            size = fn (l : M2M.lowered) => Mid.size (#mid l)
          } M2M.lower (toMidOpts, prog))
        else ()
      val {unit, evalReachable, ...} =
        M2M.compileUnit ({identity = "rlisp:main", lower = toMidOpts}, prog)
      val evalUnits =
        if not evalReachable then []
        else
          case evalSupportOpt of
            SOME el => filterDeltaEvalUnits (supportUnits, Abi.units el)
          | NONE => []
    in
      Abi.linkWithSupport {
        supportUnits = supportUnits,
        evalUnits = evalUnits,
        stdlibUnits = [],
        lispUnits = [unit],
        target = target,
        out = out
      }
    end

  fun compileInputToBytecode
      {opts : O.options, progName : string, isExprEntry : bool, out : string} : unit =
    let
      val target = !CompilerSettings.target
      val () = setTargetOpcodes target
      val codeFp = MidPipeline.fingerprint ()
      val supRoot = findSupportDir (opts, progName)
      val supDir = pathJoin (supRoot, target)

      val useWhole = #whole opts
      val verify = #verifyStore opts
      val defaultCode = isDefaultCodeSettings ()
      val rootFile = case #files opts of f :: _ => f | [] => "."
      val storeDir =
        if useWhole then NONE
        else St.storeFor {given = #store opts, none = #noStore opts, root = rootFile}
      val readLayers =
        if useWhole then []
        else #layers opts @ (case #snapshot opts of SOME d => [d] | NONE => [])
      val canReadStore = not useWhole andalso (Option.isSome storeDir orelse not (null readLayers))
      val canWriteStore = memoFits opts andalso Option.isSome storeDir

      val userChunks = readInputs opts
      val entryTag = if isExprEntry then "print" else "run"
      val entryMode = if isExprEntry then M2M.EntryPrint else M2M.EntryRun

      fun sayUser (what : string) : unit =
        if #showUnits opts then eprint ("rlisp: main: " ^ what ^ "\n") else ()

      fun sayLink (what : string) : unit =
        if #showUnits opts then eprint ("rlisp: link: " ^ what ^ "\n") else ()

      (* Phase 1: expand/prepare stdlib + user Core in a dedicated stack frame
         so `Ex.env` and `Ex.interpVm` are dead immediately on return. *)
      fun expandPhase () : {
            userIface : If.t,
            userCore : C.program,
            ansiCount : int,
            ansiDigest : string,
            stdlibLocs : unit_code_loc list,
            extLocs : unit_code_loc list,
            stdlibDigest : string
          } =
        let
          val std = prepareStdlib {
            opts = opts,
            progName = progName,
            needUnitCode = true,
            needCoreProg = false,
            supportOpt = NONE,
            evalLayerOpt = NONE
          }
          val stdlibLocs = List.mapPartial #unitLocOpt (#units std)
          val ansiUnits = List.filter (fn u => not (Option.isSome (#ext (#unitDesc u)))) (#units std)
          val extUnits = List.filter (fn u => Option.isSome (#ext (#unitDesc u))) (#units std)
          val extLocs = List.mapPartial #unitLocOpt extUnits
          val ansiFps =
            String.concatWith "\n" (List.map (fn u => #unitName (#iface u) ^ ":" ^ If.fingerprint (#iface u)) ansiUnits)
          val ansiDigest = if null ansiUnits then "none" else Pickle.hash ansiFps
          val stdlibFps =
            String.concatWith "\n" (List.map (fn u => #unitName (#iface u) ^ ":" ^ If.fingerprint (#iface u)) (#units std))
          val stdlibDigest = if null stdlibLocs then "none" else Pickle.hash stdlibFps
          val userSourceHashes =
            [("prior", #prior std), ("entry", entryTag)]
            @ List.map (fn {file, text} => (file, Pickle.hash text)) userChunks
          val userUnitConfig = St.unitConfiguration opts
          val userUnitSettings = St.unitSettings opts
          val userUnitKey = St.key ("user:main", userSourceHashes)
          val userHolds =
            St.holdsBy {
              level = St.lintLevel (),
              prior = fn () => SOME (#prior std),
              judge = St.differing (fn ("prior", _) => #prior std | _ => "?")
            }

          fun lookupUserUnit () : (If.t * C.program) option =
            if not canReadStore then NONE
            else
              let
                val found =
                  if verify then lookupInVerify (storeDir, readLayers, userUnitConfig, userUnitKey, userHolds)
                  else lookupIn (storeDir, readLayers, userUnitConfig, userUnitKey, userHolds)
                fun decodeUser (sections : St.sections) =
                  (SOME (If.decode (#iface sections), If.decodeCore (#parts sections St.corePart))
                   handle If.Bad msg =>
                     if verify then raise Error ("--verify-store: corrupt user unit in store: " ^ msg)
                     else NONE)
              in
                case found of
                  UnitStore.Found ({sections, ...}, _) => decodeUser sections
                | UnitStore.FoundBehind ({sections, ...}, _) => decodeUser sections
                | UnitStore.Missed why =>
                    if verify andalso isUnexpectedMiss why then
                      raise Error ("--verify-store: user unit: " ^ why)
                    else NONE
              end

          fun expandUserFresh () : If.t * C.program =
            let
              val acc0 = (#getEnv std (), [], [], [], SOME "COMMON-LISP-USER", [])
              fun step ({file, text} : source_chunk, (curEnv, expsRev, macsRev, warnsRev, lastPkg, lastDecls)) =
                let
                  val beforeMac = currentExportedMacroCount curEnv
                  val res = Ex.expandCompileFileSource (curEnv, file, text)
                  val () =
                    if Pass.linting' 0 then EL.checkExpandResult (EL.defaultOptions, res) else ()
                  val p = #program res
                  val unitMacs = List.drop (#macros res, beforeMac)
                in
                  (#env res,
                   #init p :: expsRev,
                   List.rev unitMacs @ macsRev,
                   List.rev (#warnings res) @ warnsRev,
                   #package p,
                   #decls p)
                end
              val (_, expsRev, macsRev, _, lastPkg, lastDecls) = List.foldl step acc0 userChunks
              val rawProg : C.program = {package = lastPkg, decls = lastDecls, init = wrapProgn (List.rev expsRev)}
              val coreProg = checkCoreProgram rawProg
              val stripped = If.canonCore (CT.stripSpans coreProg)
              val evalR = ClOpt.isEvalReachable stripped
              val canonMacs =
                List.map (fn {name, core} => {name = name, core = If.canonLam core}) (List.rev macsRev)
              val iface : If.t = {
                unitName = "rlisp:main",
                dialect = #dialect opts,
                exts = #exts opts,
                package = #package stripped,
                decls = #decls stripped,
                exportedFuns = [],
                macros = canonMacs,
                depFingerprints = [("prior", #prior std)],
                evalReachable = evalR
              }
            in
              (iface, stripped)
            end

          val (userIface, userCore) =
            case (if verify then NONE else lookupUserUnit ()) of
              SOME (iface, core) => (sayUser "cached (unit)"; (iface, core))
            | NONE =>
                let
                  val (iface, core) = expandUserFresh ()
                  val () =
                    if verify then
                      case lookupUserUnit () of
                        SOME (oldIf, oldCore) =>
                          if If.encode iface = If.encode oldIf andalso If.encodeCore core = If.encodeCore oldCore then ()
                          else raise Error "--verify-store: user core differs from store"
                      | NONE => ()
                    else ()
                  val () =
                    if canWriteStore then
                      case storeDir of
                        SOME dir =>
                          let
                            val ib = If.encode iface
                            val cb = If.encodeCore core
                          in
                            ignore (St.store {
                              dir = dir,
                              settings = userUnitSettings,
                              config = userUnitConfig,
                              key = userUnitKey,
                              entry = {
                                head = {
                                  usages = [("prior", #prior std)],
                                  exports = Pickle.hash ib,
                                  level = St.lintLevel (),
                                  prior = #prior std
                                },
                                sections = {iface = ib, parts = fn _ => cb, count = 1}
                              }
                            })
                          end
                      | NONE => ()
                    else ()
                in
                  sayUser (if verify then "expanded (verified)" else "expanded");
                  (iface, core)
                end
        in
          {userIface = userIface,
           userCore = userCore,
           ansiCount = List.length ansiUnits,
           ansiDigest = ansiDigest,
           stdlibLocs = stdlibLocs,
           extLocs = extLocs,
           stdlibDigest = stdlibDigest}
        end

      val {userIface, userCore, ansiCount, ansiDigest, stdlibLocs, extLocs, stdlibDigest} = expandPhase ()

      val initRt = null stdlibLocs

      fun loadLocUnit (loc : unit_code_loc) : Link.unitCode =
        case loc of
          LocFile path =>
            let val (fp, uc) = UnitFile.readFile path in
              if fp = codeFp then uc
              else raise Error ("stdlib .rbu fingerprint mismatch: " ^ path)
            end
        | LocBytes b =>
            (case decodeUnitBytes (codeFp, b) of
               SOME uc => uc
             | NONE => raise Error "corrupt in-memory .rbu bytes")
        | LocStore {config, key} =>
            let val holdsCode = St.holds {level = St.codeLintLevel (), current = fn _ => "?"} in
              case lookupIn (storeDir, readLayers, config, key, holdsCode) of
                UnitStore.Found ({sections, ...}, _) =>
                  (case decodeUnitBytes (codeFp, #parts sections St.corePart) of
                     SOME uc => uc
                   | NONE => raise Error ("corrupt .rbu in store for key " ^ key))
              | UnitStore.FoundBehind ({sections, ...}, _) =>
                  (case decodeUnitBytes (codeFp, #parts sections St.corePart) of
                     SOME uc => uc
                   | NONE => raise Error ("corrupt .rbu in store for key " ^ key))
              | _ => raise Error ("missing .rbu in store for key " ^ key)
            end

      fun lookupLinkWith (codeConfig : string, linkKey : string) : string option =
        if linkKey = "" orelse not canReadStore orelse not (memoFits opts) then NONE
        else
          let
            val holdsFn = St.holds {level = St.codeLintLevel (), current = fn _ => "?"}
            val found =
              if verify then lookupInVerify (storeDir, readLayers, codeConfig, linkKey, holdsFn)
              else lookupIn (storeDir, readLayers, codeConfig, linkKey, holdsFn)
          in
            case found of
              UnitStore.Found ({sections, ...}, _) => SOME (#parts sections 0)
            | UnitStore.FoundBehind ({sections, ...}, _) => SOME (#parts sections 0)
            | UnitStore.Missed why =>
                if verify andalso isUnexpectedMiss why then
                  raise Error ("--verify-store: link cache: " ^ why)
                else NONE
          end

      fun storeLinkWith (codeConfig : string, codeSettings : (string * string) list, linkKey : string, bytes : string) : unit =
        if not canWriteStore then ()
        else
          case storeDir of
            SOME dir =>
              ignore (St.store {
                dir = dir,
                settings = codeSettings,
                config = codeConfig,
                key = linkKey,
                entry = {
                  head = {usages = [], exports = Pickle.hash bytes, level = St.codeLintLevel (), prior = ""},
                  sections = {iface = "", parts = fn _ => bytes, count = 1}
                }
              })
          | NONE => ()

      datatype link_plan =
          PlanCached of string
        | PlanUseBase of {
            basePath : string,
            userUnit : Link.unitCode,
            codeConfig : string,
            codeSettings : (string * string) list,
            linkKey : string,
            verifyFullOpt : {useEval : bool, support : Abi.layer, evalSupportOpt : Abi.layer option} option
          }
        | PlanFullLink of {
            userUnit : Link.unitCode,
            useEval : bool,
            support : Abi.layer,
            evalSupportOpt : Abi.layer option,
            codeConfig : string,
            codeSettings : (string * string) list,
            linkKey : string
          }

      (* Encapsulate `support`, `evalLayer`, and `userCore` so all three become dead
         before `linkWithBase` reads `base.rbl`. *)
      fun compilePlanPhase () : link_plan =
        let
          val support = Abi.loadDir supDir
          val supportDigest = Pickle.hash (Abi.formatManifest support)
          val evalNeeded = #evalReachable userIface
          val resolvedEvalLayer = if evalNeeded then loadEvalLayerOpt (opts, progName, target, true) else NONE
          val actualEvalDigest = case resolvedEvalLayer of SOME (_, d) => d | NONE => "none"
          val evalSupportOpt = Option.map #1 resolvedEvalLayer
          val codeConfig = St.codeConfiguration (opts, supportDigest, actualEvalDigest, stdlibDigest)
          val codeSettings = St.codeSettings (opts, supportDigest, actualEvalDigest, stdlibDigest)
          val linkKey =
            if canReadStore orelse canWriteStore then
              St.key ("link", [("dialect", Lib.dialectName (#dialect opts)),
                               ("exts", Lib.canonicalExtString (#exts opts)),
                               ("entry", entryTag),
                               ("stdlib", stdlibDigest),
                               ("core", Pickle.hash (If.encodeCore userCore))])
            else ""
          val cachedOpt = if verify then NONE else lookupLinkWith (codeConfig, linkKey)
        in
          case cachedOpt of
            SOME b => PlanCached b
          | NONE =>
              let
                val optOpts = clOptOptionsForLevel ()
                val () =
                  if Pass.asked (Pass.dumpAfter, "clopt") then
                    ignore (Pass.stage {
                      name = "clopt",
                      showIn = NONE,
                      show = fn (r : ClOpt.opt_result) => CT.toString (#program r),
                      check = fn _ => (),
                      size = fn (r : ClOpt.opt_result) => String.size (CT.toString (#program r))
                    } ClOpt.optimize (optOpts, userCore))
                  else ()
                val toMidOpts : M2M.options = {
                  support = SOME support,
                  evalSupport = evalSupportOpt,
                  optOptions = optOpts,
                  importedFuns = [],
                  entry = entryMode,
                  initRuntime = initRt
                }
                val () =
                  if Pass.asked (Pass.dumpAfter, "cltomid") then
                    ignore (Pass.stage {
                      name = "cltomid",
                      showIn = NONE,
                      show = fn (l : M2M.lowered) => MidText.show (#mid l),
                      check = fn _ => (),
                      size = fn (l : M2M.lowered) => Mid.size (#mid l)
                    } M2M.lower (toMidOpts, userCore))
                  else ()
                val {unit = userUnit, evalReachable = userEvalReach, ...} =
                  M2M.compileUnit ({identity = "rlisp:main", lower = toMidOpts}, userCore)
                val useEval = userEvalReach
                val (evalArgDigest, evalSupportFinal) =
                  if not useEval then ("none", NONE)
                  else
                    case resolvedEvalLayer of
                      SOME (el, d) => (d, SOME el)
                    | NONE =>
                        case loadEvalLayerOpt (opts, progName, target, true) of
                          SOME (el, d) => (d, SOME el)
                        | NONE => ("none", NONE)
                val finalCodeConfig =
                  if evalArgDigest = actualEvalDigest then codeConfig
                  else St.codeConfiguration (opts, supportDigest, evalArgDigest, stdlibDigest)
                val finalCodeSettings =
                  if evalArgDigest = actualEvalDigest then codeSettings
                  else St.codeSettings (opts, supportDigest, evalArgDigest, stdlibDigest)
                val baseDig = Pickle.hash (supportDigest ^ "\n" ^ evalArgDigest ^ "\n" ^ ansiDigest)
                val baseFileOpt =
                  if useWhole orelse not defaultCode orelse ansiCount <> 20 orelse List.length extLocs + ansiCount <> List.length stdlibLocs then NONE
                  else
                    case findStdlibDir (opts, progName) of
                      NONE => NONE
                    | SOME stdDir =>
                        let
                          val nm = if useEval then "base_eval.rbl" else "base.rbl"
                          val p = pathJoin (stdDir, target ^ "/" ^ nm)
                        in
                          if not (fileExists p) then NONE
                          else if baseHeaderDigestMatches (p, target, codeFp, baseDig) then SOME p
                          else if verify then
                            raise Error ("--verify-store: prelinked base header mismatch: " ^ p)
                          else NONE
                        end
              in
                case baseFileOpt of
                  SOME basePath =>
                    PlanUseBase {
                      basePath = basePath,
                      userUnit = userUnit,
                      codeConfig = finalCodeConfig,
                      codeSettings = finalCodeSettings,
                      linkKey = linkKey,
                      verifyFullOpt =
                        if verify then
                          SOME {useEval = useEval, support = support, evalSupportOpt = evalSupportFinal}
                        else NONE
                    }
                | NONE =>
                    PlanFullLink {
                      userUnit = userUnit,
                      useEval = useEval,
                      support = support,
                      evalSupportOpt = evalSupportFinal,
                      codeConfig = finalCodeConfig,
                      codeSettings = finalCodeSettings,
                      linkKey = linkKey
                    }
              end
        end

      val plan = compilePlanPhase ()
    in
      case plan of
        PlanCached b => (writeBytes (out, b); sayLink "cached")
      | PlanUseBase {basePath, userUnit, codeConfig, codeSettings, linkKey, verifyFullOpt} =>
          let
            val extUnitCodes = List.map loadLocUnit extLocs
            val () =
              linkWithBase {
                basePath = basePath,
                tailUnits = extUnitCodes @ [userUnit],
                target = target,
                out = out
              }
            val outBytes = bytesOf out
            val () =
              case verifyFullOpt of
                NONE => ()
              | SOME {useEval, support, evalSupportOpt} =>
                  let
                    val supportUnits = Abi.units support
                    val evalUnits =
                      if not useEval then []
                      else
                        case evalSupportOpt of
                          SOME el => filterDeltaEvalUnits (supportUnits, Abi.units el)
                        | NONE => []
                    val stdlibUnitCodes = List.map loadLocUnit stdlibLocs
                    val tmpOut = out ^ ".verify.tmp"
                    val () =
                      Abi.linkWithSupport {
                        supportUnits = supportUnits,
                        evalUnits = evalUnits,
                        stdlibUnits = stdlibUnitCodes,
                        lispUnits = [userUnit],
                        target = target,
                        out = tmpOut
                      }
                    val fullBytes = bytesOf tmpOut
                    val () = OS.FileSys.remove tmpOut handle OS.SysErr _ => ()
                  in
                    if outBytes = fullBytes then ()
                    else raise Error ("--verify-store: prelinked base differs from full link: " ^ basePath)
                  end
            val () =
              if verify then
                case lookupLinkWith (codeConfig, linkKey) of
                  SOME oldB =>
                    if outBytes = oldB then ()
                    else raise Error "--verify-store: linked bytecode differs from store entry"
                | NONE => storeLinkWith (codeConfig, codeSettings, linkKey, outBytes)
              else storeLinkWith (codeConfig, codeSettings, linkKey, outBytes)
          in
            sayLink (if verify then "compiled (verified)" else "compiled")
          end
      | PlanFullLink {userUnit, useEval, support, evalSupportOpt, codeConfig, codeSettings, linkKey} =>
          let
            val supportUnits = Abi.units support
            val evalUnits =
              if not useEval then []
              else
                case evalSupportOpt of
                  SOME el => filterDeltaEvalUnits (supportUnits, Abi.units el)
                | NONE => []
            val stdlibUnitCodes = List.map loadLocUnit stdlibLocs
            val () =
              Abi.linkWithSupport {
                supportUnits = supportUnits,
                evalUnits = evalUnits,
                stdlibUnits = stdlibUnitCodes,
                lispUnits = [userUnit],
                target = target,
                out = out
              }
            val outBytes = bytesOf out
            val () =
              if verify then
                case lookupLinkWith (codeConfig, linkKey) of
                  SOME oldB =>
                    if outBytes = oldB then ()
                    else raise Error "--verify-store: linked bytecode differs from store entry"
                | NONE => storeLinkWith (codeConfig, codeSettings, linkKey, outBytes)
              else storeLinkWith (codeConfig, codeSettings, linkKey, outBytes)
          in
            sayLink (if verify then "compiled (verified)" else "compiled")
          end
    end
end
