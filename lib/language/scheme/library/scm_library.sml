(* Unified Scheme library system IR, R7RS-small `(define-library ...)`
   loader, `cond-expand`, `include`/`include-ci`/`include-library-declarations`,
   dependency topological sorting, and unit linker
   (docs/plans/language/scheme.md, D10, D12, M14, M18).

   Implements: SCM_LIBRARY *)
structure ScmLibrary :> SCM_LIBRARY =
struct
  structure S = ScmSource
  structure D = ScmDialect
  structure Da = ScmDatum
  structure R = ScmReader
  structure P = ScmPrint
  structure Sc = ScmScopes
  structure Stx = ScmSyntaxObj
  structure C = ScmCore
  structure CT = ScmCoreText
  structure CL = ScmCoreLint
  structure Ex = ScmExpand
  structure EL = ScmExpandLint
  structure R6 = ScmR6rsLib

  exception LibraryError = R6.LibraryError

  fun formatError (sp : S.span, msg : string) : string =
    S.formatSpan sp ^ ": library error: " ^ msg

  fun fail (sp : S.span, msg : string) : 'a =
    raise LibraryError (sp, msg)

  (* ---- Library names, versions, and keys ---- *)

  type lib_name = string list
  type version = int list

  datatype sub_ver_ref = datatype R6.sub_ver_ref
  datatype version_ref = datatype R6.version_ref

  val libNameToString = R6.libNameToString
  val libNameEq = R6.libNameEq

  fun libNameCompare ([], []) = EQUAL
    | libNameCompare ([], _) = LESS
    | libNameCompare (_, []) = GREATER
    | libNameCompare (a :: ar, b :: br) =
        case String.compare (a, b) of
          EQUAL => libNameCompare (ar, br)
        | ord => ord

  val libNameKey = R6.libNameKey
  val versionToString = R6.versionToString
  val versionMatches = R6.versionMatches

  (* ---- Unified library IR ---- *)

  datatype export_spec = datatype R6.export_spec
  datatype import_set = datatype R6.import_set

  datatype feature_req =
      FeatId of string
    | FeatLib of lib_name
    | FeatAnd of feature_req list
    | FeatOr of feature_req list
    | FeatNot of feature_req
    | FeatElse

  type library_def = {
    name : lib_name,
    version : version option,
    exports : export_spec list,
    imports : import_set list,
    body : Stx.stx list,
    isR6rs : bool,
    sourceFile : string,
    span : S.span
  }

  type program_def = {
    libraries : library_def list,
    imports : import_set list,
    body : Stx.stx list,
    hasExplicitImports : bool,
    isR6rs : bool,
    sourceFile : string,
    span : S.span
  }

  type exported_global_info = {
    lib : C.lib_ref,
    slot : int,
    internalName : string,
    externalName : string
  }

  type lib_iface = {
    name : lib_name,
    version : version option,
    std : D.std,
    phasing : D.phasing,
    deps : (lib_name * version option) list,
    exports : Ex.exported_binding list,
    hiddenExports : Ex.exported_binding list,
    globals : exported_global_info list,
    isR6rs : bool
  }

  type compiled_unit = {
    iface : lib_iface,
    program : C.program
  }

  type builtin_lib = {
    name : lib_name,
    version : version option,
    exports : Ex.exported_binding list
  }

  type options = {
    dialect : D.config,
    libDirs : string list,
    shareDir : string option,
    version : string,
    littleEndian : bool option,
    isWindows : bool option,
    builtinLibs : builtin_lib list,
    includeBuiltinDefaults : bool,
    defaultEnvWhenNoImport : bool
  }

  fun defaultOptions (cfg : D.config) : options = {
    dialect = cfg,
    libDirs = [],
    shareDir = NONE,
    version = "0.1.0",
    littleEndian = NONE,
    isWindows = NONE,
    builtinLibs = [],
    includeBuiltinDefaults = true,
    defaultEnvWhenNoImport = true
  }

  (* ---- Platform & feature queries ---- *)

  fun detectWindowsHost () : bool =
    OS.Path.toString {isAbs = true, vol = "", arcs = ["a"]} = "\\a"

  fun isWindowsOpt (opts : options) : bool =
    case #isWindows opts of
      SOME w => w
    | NONE => detectWindowsHost ()

  fun isLittleEndianOpt (opts : options) : bool =
    case #littleEndian opts of
      SOME le => le
    | NONE => true

  fun standardFeatures (opts : options) : string list =
    let
      val cfg = #dialect opts
      val stdFeats =
        case #std cfg of
          D.R7rsSmall => [
            "r7rs",
            "exact-closed",
            "exact-complex",
            "ieee-float",
            "full-unicode",
            "ratios"
          ]
        | D.R6rs => ["r6rs", "exact-closed", "exact-complex", "ieee-float", "full-unicode", "ratios"]
        | D.R5rs => ["r5rs"]
        | D.R4rs => ["r4rs"]
        | D.Ieee1178 => ["ieee-1178"]
      val osFeat = if isWindowsOpt opts then "windows" else "posix"
      val endFeat = if isLittleEndianOpt opts then "little-endian" else "big-endian"
      val verFeats =
        if #version opts <> "" then ["rscheme", "rscheme-" ^ #version opts]
        else ["rscheme"]
      val srfiFeats =
        List.map (fn n => "srfi-" ^ Int.toString n) (#srfi (#exts cfg))
    in
      stdFeats @ [osFeat, endFeat] @ verFeats @ srfiFeats
    end

  fun isSrfiLibName (["srfi", nStr] : lib_name) : int option =
        if String.size nStr > 0 andalso CharVector.all Char.isDigit nStr then
          Int.fromString nStr
        else NONE
    | isSrfiLibName _ = NONE

  fun isLibraryAllowed (cfg : D.config, name : lib_name) : bool =
    case name of
      [] => false
    | head :: _ =>
        case #std cfg of
          D.R7rsSmall =>
            if head = "rnrs" then false
            else
              (case isSrfiLibName name of
                 SOME n => D.hasSrfi (cfg, n)
               | NONE => true)
        | D.R6rs =>
            if head = "scheme" then false
            else
              (case isSrfiLibName name of
                 SOME n => D.hasSrfi (cfg, n)
               | NONE => true)
        | _ => false

  fun checkLibraryAllowed (sp : S.span, cfg : D.config, name : lib_name) : unit =
    case #std cfg of
      D.R7rsSmall =>
        (case name of
           "rnrs" :: _ =>
             fail (sp, "R6RS library " ^ libNameToString name ^ " cannot be imported in r7rs-small mode")
         | _ =>
             (case isSrfiLibName name of
                SOME n =>
                  if D.hasSrfi (cfg, n) then ()
                  else fail (sp, "library " ^ libNameToString name ^
                                 " is disabled in strict mode (use --ext=srfi or --ext=srfi-" ^
                                 Int.toString n ^ ")")
              | NONE => ()))
    | D.R6rs =>
        (case name of
           "scheme" :: _ =>
             fail (sp, "R7RS library " ^ libNameToString name ^ " cannot be imported in r6rs mode")
         | _ =>
             (case isSrfiLibName name of
                SOME n =>
                  if D.hasSrfi (cfg, n) then ()
                  else fail (sp, "library " ^ libNameToString name ^
                                 " is disabled in strict mode (use --ext=srfi or --ext=srfi-" ^
                                 Int.toString n ^ ")")
              | NONE => ()))
    | other =>
        fail (sp, "libraries are not supported in " ^ D.stdName other ^ " mode")

  (* ---- Built-in fallback libraries ---- *)

  val r7rsCoreBuiltinExports : Ex.exported_binding list option ref = ref NONE
  val r6rsCoreBuiltinExports : Ex.exported_binding list option ref = ref NONE

  fun getR7rsCoreBuiltinExports () : Ex.exported_binding list =
    case !r7rsCoreBuiltinExports of
      SOME bs => bs
    | NONE =>
        let
          val bs = Ex.exportBindings (Ex.initialEnv (D.configFor D.R7rsSmall), [])
          val () = r7rsCoreBuiltinExports := SOME bs
        in
          bs
        end

  fun getR6rsCoreBuiltinExports () : Ex.exported_binding list =
    case !r6rsCoreBuiltinExports of
      SOME bs => bs
    | NONE =>
        let
          val bs = Ex.r6rsCoreExports () @ Ex.r6rsSyntaxCaseExports ()
          val () = r6rsCoreBuiltinExports := SOME bs
        in
          bs
        end

  fun defaultBuiltinLibs (opts : options) : builtin_lib list =
    if not (#includeBuiltinDefaults opts) then []
    else
      case #std (#dialect opts) of
        D.R7rsSmall =>
          [{name = ["scheme", "base"], version = NONE, exports = getR7rsCoreBuiltinExports ()},
           {name = ["rscheme", "core"], version = NONE, exports = getR7rsCoreBuiltinExports ()}]
      | D.R6rs => R6.r6rsBuiltinLibs ()
      | _ => []

  fun findInBuiltins (bs : builtin_lib list, name : lib_name) : builtin_lib option =
    List.find (fn b => libNameEq (#name b, name)) bs

  (* ---- File reading, path resolution, and case-folded reading ---- *)

  fun fileReadable (path : string) : bool =
    (not (OS.FileSys.isDir path) andalso OS.FileSys.access (path, [OS.FileSys.A_READ]))
    handle OS.SysErr _ => false

  fun dirOfFile (file : string) : string =
    if file = "" orelse String.isPrefix "<" file then ""
    else OS.Path.dir file

  fun readFileText (sp : S.span, path : string) : string =
    let
      val ins = TextIO.openIn path
        handle IO.Io _ => fail (sp, "cannot open file: " ^ path)
    in
      (TextIO.inputAll ins before TextIO.closeIn ins)
      handle e => (TextIO.closeIn ins handle _ => (); raise e)
    end

  val validPathPart = R6.validPathPart

  fun libRelPath (std : D.std, name : lib_name) : string option =
    if null name orelse not (List.all validPathPart name) then NONE
    else
      let
        val ext = if std = D.R6rs then ".sls" else ".sld"
        val revParts = List.rev name
        val last = hd revParts ^ ext
        val arcs = List.rev (last :: tl revParts)
      in
        SOME (OS.Path.toString {isAbs = false, vol = "", arcs = arcs})
      end

  fun checkLibraryAllowedWithInternalSrfi (allowSrfi : bool, sp : S.span, cfg : D.config, name : lib_name) : unit =
    if allowSrfi andalso Option.isSome (isSrfiLibName name) then ()
    else checkLibraryAllowed (sp, cfg, name)

  fun isShareSrfiPath (opts : options, name : lib_name, path : string) : bool =
    case isSrfiLibName name of
      SOME _ =>
        (case libRelPath (#std (#dialect opts), name) of
           SOME rel =>
             let val shareBase = Option.getOpt (#shareDir opts, "share/rscheme") in
               path = OS.Path.concat (shareBase, rel)
             end
         | NONE => false)
    | NONE => false

  fun findLibraryFileWithSrfi (opts : options, allowSrfi : bool, name : lib_name) : string option =
    let
      val cfg = #dialect opts
      val std = #std cfg
      val stdOk =
        (std = D.R6rs andalso (case name of "scheme" :: _ => false | _ => true))
        orelse (std = D.R7rsSmall andalso (case name of "rnrs" :: _ => false | _ => true))
    in
      if not stdOk then NONE
      else if isLibraryAllowed (cfg, name) then
        case libRelPath (std, name) of
          NONE => NONE
        | SOME relPath =>
            let
              val libDirCandidates =
                List.map (fn d => OS.Path.concat (d, relPath)) (#libDirs opts)
              val shareBase = Option.getOpt (#shareDir opts, "share/rscheme")
              val shareCandidate =
                case name of
                  "srfi" :: _ => OS.Path.concat (shareBase, relPath)
                | _ =>
                    let val sub = if std = D.R6rs then "r6rs" else "r7rs" in
                      OS.Path.concat (OS.Path.concat (shareBase, sub), relPath)
                    end
            in
              List.find fileReadable (libDirCandidates @ [shareCandidate])
            end
      else if allowSrfi andalso Option.isSome (isSrfiLibName name) then
        case libRelPath (std, name) of
          NONE => NONE
        | SOME relPath =>
            let
              val shareBase = Option.getOpt (#shareDir opts, "share/rscheme")
              val shareCandidate = OS.Path.concat (shareBase, relPath)
            in
              if fileReadable shareCandidate then SOME shareCandidate else NONE
            end
      else NONE
    end

  fun findLibraryFile (opts : options, name : lib_name) : string option =
    findLibraryFileWithSrfi (opts, false, name)

  fun libraryExists (opts : options, inlineNames : lib_name list, name : lib_name) : bool =
    let val cfg = #dialect opts in
      isLibraryAllowed (cfg, name) andalso
      (List.exists (fn n => libNameEq (n, name)) inlineNames
       orelse Option.isSome (findInBuiltins (#builtinLibs opts, name))
       orelse Option.isSome (findLibraryFile (opts, name))
       orelse Option.isSome (findInBuiltins (defaultBuiltinLibs opts, name)))
    end

  val ciPrefix = "#!fold-case\n"
  val ciPrefixLen = 12

  fun adjustPosCi ({file, line, col, offset} : S.pos) : S.pos =
    {file = file,
     line = Int.max (1, line - 1),
     col = col,
     offset = Int.max (0, offset - ciPrefixLen)}

  fun adjustSpanCi ({start, stop} : S.span) : S.span =
    if S.isNoSpan {start = start, stop = stop} then S.noSpan
    else {start = adjustPosCi start, stop = adjustPosCi stop}

  fun adjustSpannedCi (Da.Spanned (node, sp)) : Da.spanned =
    let
      val node' =
        case node of
          Da.SPair (a, d) => Da.SPair (adjustSpannedCi a, adjustSpannedCi d)
        | Da.SVec v => Da.SVec (Vector.map adjustSpannedCi v)
        | Da.SLabelDef (id, body) => Da.SLabelDef (id, adjustSpannedCi body)
        | other => other
    in
      Da.Spanned (node', adjustSpanCi sp)
    end

  fun readSpannedFile (cfg : D.config, sp : S.span, path : string, ci : bool) : Stx.stx list =
    let
      val text = readFileText (sp, path)
      val spList =
        if ci then
          (List.map adjustSpannedCi (R.readSpanned (cfg, path, ciPrefix ^ text))
           handle R.ReadError (rsp, msg) => raise R.ReadError (adjustSpanCi rsp, msg))
        else
          R.readSpanned (cfg, path, text)
    in
      List.map Stx.fromSpanned spList
    end

  fun resolveIncludePath (opts : options, baseDir : string, sp : S.span, fname : string) : string =
    if fname = "" then fail (sp, "empty include filename")
    else if OS.Path.isAbsolute fname then
      if fileReadable fname then fname
      else fail (sp, "include file not found: " ^ fname)
    else
      let
        val fromBase = if baseDir <> "" then [OS.Path.concat (baseDir, fname)] else []
        val fromLibs = List.map (fn d => OS.Path.concat (d, fname)) (#libDirs opts)
        val candidates = fromBase @ fromLibs @ [fname]
      in
        case List.find fileReadable candidates of
          SOME p => p
        | NONE => fail (sp, "include file not found: " ^ fname)
      end

  (* ---- Parsing library names, versions, export specs, import sets, cond-expand ---- *)

  val parseLibName = R6.parseLibName
  val parseLibNameAndVersion = R6.parseLibNameAndVersion
  val parseSubVerRef = R6.parseSubVerRef
  val parseVersionRef = R6.parseVersionRef
  val parseImportLevel = R6.parseImportLevel
  val parseLibRefWithVer = R6.parseLibRefWithVer
  val parseImportSet = R6.parseR6rsImportSpec

  fun importSetTarget (ImpLib {name, verRef, span}) = (name, verRef, span)
    | importSetTarget (ImpOnly (s, _, _)) = importSetTarget s
    | importSetTarget (ImpExcept (s, _, _)) = importSetTarget s
    | importSetTarget (ImpPrefix (s, _, _)) = importSetTarget s
    | importSetTarget (ImpRename (s, _, _)) = importSetTarget s
    | importSetTarget (ImpFor (s, _, _)) = importSetTarget s

  fun applyImportSet (imp : import_set, bindings : Ex.exported_binding list)
      : (Ex.exported_binding * int) list =
    let
      fun distinctNames (bs : (Ex.exported_binding * int) list) : StringSet.set =
        List.foldl (fn ((b, _), acc) => StringSet.add (acc, #name b)) StringSet.empty bs

      fun checkPresent (sp : S.span, who : string, avail : StringSet.set, ids : string list) : unit =
        List.app (fn nm =>
          if StringSet.member (avail, nm) then ()
          else fail (sp, "import " ^ who ^ ": identifier \"" ^ nm ^ "\" is not exported")) ids
    in
      case imp of
        ImpLib _ => List.map (fn b => (b, 0)) bindings
      | ImpOnly (sub, ids, sp) =>
          let
            val inner = applyImportSet (sub, bindings)
            val avail = distinctNames inner
            val () = checkPresent (sp, "only", avail, ids)
            val keep = List.foldl (fn (nm, s) => StringSet.add (s, nm)) StringSet.empty ids
          in
            List.filter (fn (b, _) => StringSet.member (keep, #name b)) inner
          end
      | ImpExcept (sub, ids, sp) =>
          let
            val inner = applyImportSet (sub, bindings)
            val avail = distinctNames inner
            val () = checkPresent (sp, "except", avail, ids)
            val drop = List.foldl (fn (nm, s) => StringSet.add (s, nm)) StringSet.empty ids
          in
            List.filter (fn (b, _) => not (StringSet.member (drop, #name b))) inner
          end
      | ImpPrefix (sub, pfx, _) =>
          let val inner = applyImportSet (sub, bindings) in
            List.map (fn ({name, phase, scopes, target}, sh) =>
              ({name = pfx ^ name, phase = phase, scopes = scopes, target = target}, sh)) inner
          end
      | ImpRename (sub, pairs, sp) =>
          let
            val inner = applyImportSet (sub, bindings)
            val avail = distinctNames inner
            val () = checkPresent (sp, "rename", avail, List.map #1 pairs)
            val renameMap =
              List.foldl (fn ((oldNm, newNm), m) =>
                if StringMap.member (m, oldNm) then
                  fail (sp, "import rename: duplicate source identifier \"" ^ oldNm ^ "\"")
                else
                  StringMap.insert (m, oldNm, newNm)) StringMap.empty pairs
            val renamed =
              List.map (fn (b as {name, phase, scopes, target}, sh) =>
                case StringMap.find (renameMap, name) of
                  SOME newNm => ({name = newNm, phase = phase, scopes = scopes, target = target}, sh)
                | NONE => (b, sh)) inner
            (* Verify no two distinct original names collapsed onto the same output name *)
            val outOrigins : StringSet.set StringMap.map ref = ref StringMap.empty
            val () =
              ListPair.app (fn ((origB, _), (newB, _)) =>
                let
                  val outNm = #name newB
                  val origNm = #name origB
                  val prev = Option.getOpt (StringMap.find (!outOrigins, outNm), StringSet.empty)
                  val updated = StringSet.add (prev, origNm)
                in
                  if StringSet.numItems updated > 1 then
                    fail (sp, "import rename: collision on target identifier \"" ^ outNm ^ "\"")
                  else
                    outOrigins := StringMap.insert (!outOrigins, outNm, updated)
                end) (inner, renamed)
          in
            renamed
          end
      | ImpFor (sub, levels, _) =>
          let val inner = applyImportSet (sub, bindings) in
            List.concat (List.map (fn lv =>
              List.map (fn (b, sh) => (b, sh + lv)) inner) levels)
          end
    end

  fun parseFeatureReq (stx : Stx.stx) : feature_req =
    let val sp = Stx.syntaxSourceSpan stx in
      case Stx.identName stx of
        SOME "else" => FeatElse
      | SOME nm => FeatId nm
      | NONE =>
          case Stx.syntaxList stx of
            SOME (opS :: rest) =>
              (case Stx.identName opS of
                 SOME "library" =>
                   (case rest of
                      [libS] => FeatLib (parseLibName libS)
                    | _ => fail (sp, "cond-expand (library ...) expects 1 library name"))
               | SOME "and" => FeatAnd (List.map parseFeatureReq rest)
               | SOME "or" => FeatOr (List.map parseFeatureReq rest)
               | SOME "not" =>
                   (case rest of
                      [sub] => FeatNot (parseFeatureReq sub)
                    | _ => fail (sp, "cond-expand (not ...) expects 1 requirement"))
               | _ => fail (sp, "cond-expand: invalid feature requirement: " ^ Stx.formatStx stx))
          | _ => fail (sp, "cond-expand: invalid feature requirement: " ^ Stx.formatStx stx)
    end

  fun evalFeatureReq (opts : options) (hasLib : lib_name -> bool) (req : feature_req) : bool =
    let
      val feats = standardFeatures opts
      fun hasFeat nm = List.exists (fn f => f = nm) feats
      fun eval r =
        case r of
          FeatId nm => hasFeat nm
        | FeatLib name => isLibraryAllowed (#dialect opts, name) andalso hasLib name
        | FeatAnd rs => List.all eval rs
        | FeatOr rs => List.exists eval rs
        | FeatNot r1 => not (eval r1)
        | FeatElse => false
    in
      eval req
    end

  fun parseExportSpecs (args : Stx.stx list) : export_spec list =
    List.map (fn spec =>
      let val sp = Stx.syntaxSourceSpan spec in
        case Stx.identName spec of
          SOME nm => ExportId {name = nm, span = sp}
        | NONE =>
            case Stx.syntaxList spec of
              SOME [kw, intId, extId] =>
                if Stx.identName kw = SOME "rename" then
                  case (Stx.identName intId, Stx.identName extId) of
                    (SOME i, SOME e) => ExportRename {internal = i, external = e, span = sp}
                  | _ => fail (sp, "export rename expects two identifiers")
                else fail (sp, "invalid export specification: " ^ Stx.formatStx spec)
            | _ => fail (sp, "invalid export specification: " ^ Stx.formatStx spec)
      end) args

  fun selectCondExpandClause (opts : options, hasLib : lib_name -> bool, sp : S.span, clauses : Stx.stx list)
      : Stx.stx list =
    let
      fun walk [] = fail (sp, "cond-expand: no matching clause")
        | walk (cl :: rest) =
            let val clSp = Stx.syntaxSourceSpan cl in
              case Stx.syntaxList cl of
                SOME (reqS :: body) =>
                  let val req = parseFeatureReq reqS in
                    case req of
                      FeatElse =>
                        if not (null rest) then
                          fail (clSp, "cond-expand: else clause must be last")
                        else body
                    | _ =>
                        if evalFeatureReq opts hasLib req then body
                        else walk rest
                  end
              | _ => fail (clSp, "cond-expand: malformed clause: " ^ Stx.formatStx cl)
            end
    in
      walk clauses
    end

  (* ---- Parsing (define-library ...) and .sld files ---- *)

  fun parseDefineLibraryInternal
      (allowSrfi : bool, opts : options, inlineNames : lib_name list, baseDir : string, sourceFile : string, stx : Stx.stx)
      : library_def =
    let
      val sp = Stx.syntaxSourceSpan stx
      val cfg = #dialect opts
      val () =
        if #std cfg = D.R7rsSmall then ()
        else fail (sp, "define-library is only supported in r7rs-small mode")
      val (name, decls) =
        case Stx.syntaxList stx of
          SOME (kw :: nameS :: ds) =>
            if Stx.identName kw = SOME "define-library" then
              let val nm = parseLibName nameS in
                checkLibraryAllowedWithInternalSrfi (allowSrfi, Stx.syntaxSourceSpan nameS, cfg, nm);
                (nm, ds)
              end
            else fail (sp, "expected define-library form")
        | _ => fail (sp, "malformed define-library form")

      val exportsRef : export_spec list ref = ref []
      val importsRef : import_set list ref = ref []
      val bodyRef : Stx.stx list ref = ref []

      fun hasLib (nm : lib_name) : bool =
        libraryExists (opts, inlineNames, nm) orelse
        (allowSrfi andalso Option.isSome (isSrfiLibName nm) andalso
         Option.isSome (findLibraryFileWithSrfi (opts, true, nm)))

      fun readStrings (who : string, args : Stx.stx list) : (string * S.span) list =
        List.map (fn a =>
          case Stx.syntaxToDatum a of
            Da.DStr path => (path, Stx.syntaxSourceSpan a)
          | _ => fail (Stx.syntaxSourceSpan a, who ^ ": expected string filename")) args

      fun processDecl (incStack : string list, curBaseDir : string, d : Stx.stx) : unit =
        let val dsp = Stx.syntaxSourceSpan d in
          case Stx.syntaxList d of
            SOME (kwS :: args) =>
              (case Stx.identName kwS of
                 SOME "export" =>
                   exportsRef := !exportsRef @ parseExportSpecs args
               | SOME "import" =>
                   importsRef := !importsRef @ List.map (fn a => parseImportSet (cfg, a)) args
               | SOME "begin" =>
                   bodyRef := !bodyRef @ args
               | SOME "include" =>
                   List.app (fn (fname, fsp) =>
                     let
                       val p = resolveIncludePath (opts, curBaseDir, fsp, fname)
                       val forms = readSpannedFile (cfg, fsp, p, false)
                     in
                       bodyRef := !bodyRef @ forms
                     end) (readStrings ("include", args))
               | SOME "include-ci" =>
                   List.app (fn (fname, fsp) =>
                     let
                       val p = resolveIncludePath (opts, curBaseDir, fsp, fname)
                       val forms = readSpannedFile (cfg, fsp, p, true)
                     in
                       bodyRef := !bodyRef @ forms
                     end) (readStrings ("include-ci", args))
               | SOME "include-library-declarations" =>
                   List.app (fn (fname, fsp) =>
                     let
                       val p = resolveIncludePath (opts, curBaseDir, fsp, fname)
                       val () =
                         if List.exists (fn x => x = p) incStack then
                           fail (fsp, "circular include-library-declarations: " ^ p)
                         else ()
                       val subDecls = readSpannedFile (cfg, fsp, p, false)
                       val subDir = dirOfFile p
                     in
                       List.app (fn sd => processDecl (p :: incStack, subDir, sd)) subDecls
                     end) (readStrings ("include-library-declarations", args))
               | SOME "cond-expand" =>
                   let val chosen = selectCondExpandClause (opts, hasLib, dsp, args) in
                     List.app (fn cd => processDecl (incStack, curBaseDir, cd)) chosen
                   end
               | SOME other =>
                   fail (dsp, "unknown library declaration: " ^ other)
               | NONE =>
                   fail (dsp, "library declaration must begin with a keyword"))
          | _ => fail (dsp, "malformed library declaration: " ^ Stx.formatStx d)
        end

      val () = List.app (fn d => processDecl ([], baseDir, d)) decls
    in
      {
        name = name,
        version = NONE,
        exports = !exportsRef,
        imports = !importsRef,
        body = !bodyRef,
        isR6rs = false,
        sourceFile = sourceFile,
        span = sp
      }
    end

  fun parseDefineLibraryWithKnown
      (opts : options, inlineNames : lib_name list, baseDir : string, sourceFile : string, stx : Stx.stx)
      : library_def =
    parseDefineLibraryInternal (false, opts, inlineNames, baseDir, sourceFile, stx)

  fun parseDefineLibrary (opts : options, baseDir : string, stx : Stx.stx) : library_def =
    parseDefineLibraryWithKnown (opts, [], baseDir, "", stx)

  fun parseR6rsLibrary (opts : options, sourceFile : string, stx : Stx.stx) : library_def =
    R6.parseR6rsLibrary (#dialect opts, checkLibraryAllowed, sourceFile, stx)

  fun scanLibNameIfDefineLib (allowVer : bool, s : Stx.stx) : lib_name option =
    case Stx.syntaxList s of
      SOME (kw :: nameS :: _) =>
        if Stx.identName kw = SOME "define-library" then
          (SOME (#1 (parseLibNameAndVersion (allowVer, nameS))) handle LibraryError _ => NONE)
        else NONE
    | _ => NONE

  fun parseFileLibrariesWithSrfi (opts : options, allowSrfi : bool, path : string) : library_def list =
    let
      val cfg = #dialect opts
      val stxs = readSpannedFile (cfg, S.noSpan, path, false)
      fun checkAllowed (sp, c, nm) = checkLibraryAllowedWithInternalSrfi (allowSrfi, sp, c, nm)
    in
      case #std cfg of
        D.R6rs => List.map (fn s => R6.parseR6rsLibrary (cfg, checkAllowed, path, s)) stxs
      | D.R7rsSmall =>
          let
            val baseDir = dirOfFile path
            val inlineNames = List.mapPartial (fn s => scanLibNameIfDefineLib (false, s)) stxs
          in
            List.map (fn s => parseDefineLibraryInternal (allowSrfi, opts, inlineNames, baseDir, path, s)) stxs
          end
      | other =>
          fail (S.noSpan, "libraries are not supported in " ^ D.stdName other ^ " mode")
    end

  fun parseFileLibraries (opts : options, path : string) : library_def list =
    parseFileLibrariesWithSrfi (opts, false, path)

  (* ---- Parsing top-level programs ---- *)

  fun parseProgram (opts : options, file : string, src : string) : program_def =
    let
      val cfg = #dialect opts
      val isR6 = (#std cfg = D.R6rs)
      val stxs = List.map Stx.fromSpanned (R.readSpanned (cfg, file, src))
      val baseDir = dirOfFile file
      val inlineNames =
        if isR6 then List.mapPartial R6.scanR6rsLibraryName stxs
        else List.mapPartial (fn s => scanLibNameIfDefineLib (false, s)) stxs

      fun hasLib (nm : lib_name) : bool =
        libraryExists (opts, inlineNames, nm)

      val libsRef : library_def list ref = ref []
      val importsRef : import_set list ref = ref []
      val bodyRef : Stx.stx list ref = ref []
      val hasExpImpRef : bool ref = ref false

      fun isDefineLibraryForm s =
        case Stx.syntaxList s of
          SOME (kw :: _) => Stx.identName kw = SOME "define-library"
        | _ => false

      fun isR6rsLibraryForm s =
        case Stx.syntaxList s of
          SOME (kw :: _) => Stx.identName kw = SOME "library"
        | _ => false

      fun isImportForm s =
        case Stx.syntaxList s of
          SOME (kw :: _) => Stx.identName kw = SOME "import"
        | _ => false

      fun isTopCondExpand s =
        case Stx.syntaxList s of
          SOME (kw :: _) => Stx.identName kw = SOME "cond-expand"
        | _ => false

      fun isTopInclude s =
        case Stx.syntaxList s of
          SOME (kw :: _) =>
            (case Stx.identName kw of SOME "include" => true | SOME "include-ci" => true | _ => false)
        | _ => false

      fun processTopForm (curBaseDir : string, s : Stx.stx) : unit =
        let val sp = Stx.syntaxSourceSpan s in
          if isR6 then
            if not (!hasExpImpRef) andalso null (!bodyRef) andalso isR6rsLibraryForm s then
              libsRef := !libsRef @ [parseR6rsLibrary (opts, file, s)]
            else if not (!hasExpImpRef) andalso null (!bodyRef) andalso isImportForm s then
              case Stx.syntaxList s of
                SOME (_ :: args) =>
                  (hasExpImpRef := true;
                   importsRef := List.map (fn a => parseImportSet (cfg, a)) args)
              | _ => fail (sp, "malformed import form")
            else
              bodyRef := !bodyRef @ [s]
          else if isDefineLibraryForm s then
            libsRef := !libsRef @ [parseDefineLibraryWithKnown (opts, inlineNames, curBaseDir, file, s)]
          else if isImportForm s then
            case Stx.syntaxList s of
              SOME (_ :: args) =>
                (hasExpImpRef := true;
                 importsRef := !importsRef @ List.map (fn a => parseImportSet (cfg, a)) args)
            | _ => fail (sp, "malformed import form")
          else if isTopCondExpand s andalso null (!bodyRef) then
            (* Before body forms start, cond-expand can expand to imports or libraries *)
            case Stx.syntaxList s of
              SOME (_ :: clauses) =>
                let val chosen = selectCondExpandClause (opts, hasLib, sp, clauses) in
                  List.app (fn c => processTopForm (curBaseDir, c)) chosen
                end
            | _ => fail (sp, "malformed cond-expand")
          else if isTopInclude s andalso null (!bodyRef) then
            case Stx.syntaxList s of
              SOME (kw :: args) =>
                let val ci = (Stx.identName kw = SOME "include-ci") in
                  List.app (fn a =>
                    case Stx.syntaxToDatum a of
                      Da.DStr fname =>
                        let
                          val p = resolveIncludePath (opts, curBaseDir, Stx.syntaxSourceSpan a, fname)
                          val forms = readSpannedFile (cfg, Stx.syntaxSourceSpan a, p, ci)
                          val subDir = dirOfFile p
                        in
                          List.app (fn f => processTopForm (subDir, f)) forms
                        end
                    | _ => fail (Stx.syntaxSourceSpan a, "include expects string filename")) args
                end
            | _ => fail (sp, "malformed include")
          else
            bodyRef := !bodyRef @ [s]
        end

      val () = List.app (fn s => processTopForm (baseDir, s)) stxs
    in
      {
        libraries = !libsRef,
        imports = !importsRef,
        body = !bodyRef,
        hasExplicitImports = !hasExpImpRef,
        isR6rs = isR6,
        sourceFile = file,
        span = case stxs of [] => S.noSpan | s :: _ => Stx.syntaxSourceSpan s
      }
    end

  (* ---- Topological sorting & circular import detection ---- *)

  fun topoSort (libs : library_def list, rootDeps : lib_name list) : library_def list =
    let
      val libMap : library_def StringMap.map =
        List.foldl (fn (lib, m) =>
          let val k = libNameKey (#name lib) in
            if StringMap.member (m, k) then
              fail (#span lib, "duplicate library definition: " ^ libNameToString (#name lib))
            else
              StringMap.insert (m, k, lib)
          end) StringMap.empty libs

      val stateMap : int StringMap.map ref = ref StringMap.empty (* 1 = visiting, 2 = done *)
      val orderRev : library_def list ref = ref []

      fun formatCycle (stack : lib_name list, target : lib_name) : string =
        let
          fun takeUntil ([], acc) = List.rev acc
            | takeUntil (n :: rest, acc) =
                if libNameEq (n, target) then List.rev (n :: acc)
                else takeUntil (rest, n :: acc)
          val path = takeUntil (stack, [target])
        in
          String.concatWith " -> " (List.map libNameToString path)
        end

      fun visit (sp : S.span, stack : lib_name list, name : lib_name) : unit =
        let val k = libNameKey name in
          case StringMap.find (!stateMap, k) of
            SOME 2 => ()
          | SOME 1 => fail (sp, "circular library import: " ^ formatCycle (stack, name))
          | _ =>
              (case StringMap.find (libMap, k) of
                 NONE => fail (sp, "library not found: " ^ libNameToString name)
               | SOME lib =>
                   let
                     val () = stateMap := StringMap.insert (!stateMap, k, 1)
                     val () =
                       List.app (fn imp =>
                         let val (depNm, _, depSp) = importSetTarget imp in
                           visit (depSp, name :: stack, depNm)
                         end) (#imports lib)
                     val () = stateMap := StringMap.insert (!stateMap, k, 2)
                   in
                     orderRev := lib :: !orderRev
                   end)
        end

      val roots = if null rootDeps then List.map #name libs else rootDeps
      val () = List.app (fn r => visit (S.noSpan, [], r)) roots
    in
      List.rev (!orderRev)
    end

  (* ---- Preprocessing body-level include / include-ci / cond-expand ---- *)

  fun preprocessBodyForms
      (opts : options, hasLib : lib_name -> bool, baseDir : string,
       allowInclude : bool, allowCondExpand : bool, forms : Stx.stx list)
      : Stx.stx list =
    let
      fun shadowedNames (fs : Stx.stx list, acc : StringSet.set) : StringSet.set =
        List.foldl (fn (f, s) =>
          case Stx.syntaxList f of
            SOME (kw :: lhs :: _) =>
              let val kn = Stx.identName kw in
                if kn = SOME "define" orelse kn = SOME "define-syntax" then
                  case Stx.identName lhs of
                    SOME id => StringSet.add (s, id)
                  | NONE =>
                      (case Stx.syntaxPair lhs of
                         SOME (fnId, _) =>
                           (case Stx.identName fnId of SOME id => StringSet.add (s, id) | NONE => s)
                       | NONE => s)
                else if kn = SOME "begin" then
                  (case Stx.syntaxList f of SOME (_ :: sub) => shadowedNames (sub, s) | _ => s)
                else s
              end
          | _ => s) acc fs

      val shadowed = shadowedNames (forms, StringSet.empty)

      fun goForm (curDir : string, s : Stx.stx) : Stx.stx list =
        let val sp = Stx.syntaxSourceSpan s in
          case Stx.syntaxList s of
            SOME (kwS :: args) =>
              (case Stx.identName kwS of
                 SOME "include" =>
                   if allowInclude andalso not (StringSet.member (shadowed, "include")) then
                     let
                       val loaded =
                         List.concat (List.map (fn a =>
                           case Stx.syntaxToDatum a of
                             Da.DStr fname =>
                               let
                                 val p = resolveIncludePath (opts, curDir, Stx.syntaxSourceSpan a, fname)
                                 val subDir = dirOfFile p
                                 val subForms = readSpannedFile (#dialect opts, Stx.syntaxSourceSpan a, p, false)
                               in
                                 List.concat (List.map (fn sf => goForm (subDir, sf)) subForms)
                               end
                           | _ => fail (Stx.syntaxSourceSpan a, "include: expected string filename")) args)
                     in
                       loaded
                     end
                   else [s]
               | SOME "include-ci" =>
                   if allowInclude andalso not (StringSet.member (shadowed, "include-ci")) then
                     let
                       val loaded =
                         List.concat (List.map (fn a =>
                           case Stx.syntaxToDatum a of
                             Da.DStr fname =>
                               let
                                 val p = resolveIncludePath (opts, curDir, Stx.syntaxSourceSpan a, fname)
                                 val subDir = dirOfFile p
                                 val subForms = readSpannedFile (#dialect opts, Stx.syntaxSourceSpan a, p, true)
                               in
                                 List.concat (List.map (fn sf => goForm (subDir, sf)) subForms)
                               end
                           | _ => fail (Stx.syntaxSourceSpan a, "include-ci: expected string filename")) args)
                     in
                       loaded
                     end
                   else [s]
               | SOME "cond-expand" =>
                   if allowCondExpand andalso not (StringSet.member (shadowed, "cond-expand")) then
                     let val chosen = selectCondExpandClause (opts, hasLib, sp, args) in
                       List.concat (List.map (fn cf => goForm (curDir, cf)) chosen)
                     end
                   else [s]
               | SOME "begin" =>
                   if null args then [s]
                   else
                     let val sub = List.concat (List.map (fn a => goForm (curDir, a)) args) in
                       [Stx.makeList (kwS :: sub, sp)]
                     end
               | _ => [s])
          | _ => [s]
        end
    in
      List.concat (List.map (fn f => goForm (baseDir, f)) forms)
    end

  (* ---- ScmCore global promotion & rewriting helpers ---- *)

  fun collectProgGlobals (e : C.core_exp) : (C.lib_ref * int * string) list =
    let
      val seen : (C.lib_ref * int * string) StringMap.map ref = ref StringMap.empty
      fun add (lib, slot) =
        let val k = C.libRefToString lib ^ "#" ^ Int.toString slot in
          if StringMap.member (!seen, k) then ()
          else seen := StringMap.insert (!seen, k, (lib, slot, #name lib))
        end
      fun walk exp =
        case exp of
          C.Lit _ => ()
        | C.Var _ => ()
        | C.Global (lib, slot) => add (lib, slot)
        | C.SetVar (_, rhs) => walk rhs
        | C.SetGlobal (lib, slot, rhs) => (add (lib, slot); walk rhs)
        | C.Lam {clauses, ...} => List.app (fn (_, _, b) => walk b) clauses
        | C.App (f, args, _) => (walk f; List.app walk args)
        | C.If (c, t, f) => (walk c; walk t; walk f)
        | C.Begin es => List.app walk es
        | C.Let (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.LetrecStar (bs, b) => (List.app (walk o #2) bs; walk b)
        | C.PrimOp (_, args, _) => List.app walk args
        | C.CallCC (f, _) => walk f
        | C.Values es => List.app walk es
        | C.CallWithValues (p, c, _) => (walk p; walk c)
        | C.DynamicWind (b, t, a, _) => (walk b; walk t; walk a)
        | C.WithExnHandler (h, t, _) => (walk h; walk t)
        | C.Raise (ex, _) => walk ex
        | C.RaiseContinuable (ex, _) => walk ex
      val () = walk e
    in
      StringMap.listItems (!seen)
    end

  fun substPromotedVars (promoted : (C.lib_ref * int * string) IntMap.map, exp : C.core_exp) : C.core_exp =
    let
      fun go (e : C.core_exp) : C.core_exp =
        case e of
          C.Var v =>
            (case IntMap.find (promoted, v) of
               SOME (lib, slot, _) => C.Global (lib, slot)
             | NONE => e)
        | C.SetVar (v, rhs) =>
            let val r = go rhs in
              case IntMap.find (promoted, v) of
                SOME (lib, slot, _) => C.SetGlobal (lib, slot, r)
              | NONE => C.SetVar (v, r)
            end
        | _ => C.mapChildren go e
    in
      go exp
    end

  fun mkSeq [] = C.Lit C.CVoid
    | mkSeq [e] = e
    | mkSeq es =
        let
          fun flat [] = []
            | flat (C.Begin xs :: rest) = flat xs @ flat rest
            | flat (C.Lit C.CVoid :: rest) =
                if null rest then [C.Lit C.CVoid] else flat rest
            | flat (x :: rest) = x :: flat rest
        in
          case flat es of
            [] => C.Lit C.CVoid
          | [x] => x
          | xs => C.Begin xs
        end

  fun rewriteTopProgram (promoted : (C.lib_ref * int * string) IntMap.map, prog : C.program) : C.program =
    if IntMap.isEmpty promoted then prog
    else
      let
        fun subst e = substPromotedVars (promoted, e)
        val newInit =
          case #init prog of
            C.LetrecStar (recBinds, exprSeq) =>
              let
                val unpromoted = List.filter (fn (st, _) => not (IntMap.member (promoted, st))) recBinds
              in
                if null unpromoted then
                  let
                    val setSteps = List.map (fn (st, rhs) =>
                      let val (lib, slot, _) = Option.valOf (IntMap.find (promoted, st)) in
                        C.SetGlobal (lib, slot, subst rhs)
                      end) recBinds
                  in
                    mkSeq (setSteps @ [subst exprSeq])
                  end
                else
                  let
                    val localSlots = List.map (fn (st, _) => (st, C.PrimOp ("$uninit", [], C.noSpan))) unpromoted
                    val allSteps = List.map (fn (st, rhs) =>
                      case IntMap.find (promoted, st) of
                        SOME (lib, slot, _) => C.SetGlobal (lib, slot, subst rhs)
                      | NONE => C.SetVar (st, subst rhs)) recBinds
                  in
                    C.Let (localSlots, mkSeq (allSteps @ [subst exprSeq]))
                  end
              end
          | C.Let (slots, seqExp) =>
              let
                val remaining = List.filter (fn (st, _) => not (IntMap.member (promoted, st))) slots
                val body' = subst seqExp
              in
                if null remaining then body'
                else C.Let (remaining, body')
              end
          | other => subst other
      in
        {globals = collectProgGlobals newInit, init = newInit}
      end

  (* ---- Export target comparison & origin tracking ---- *)

  type origin_key = lib_name * string

  fun originEq ((l1, n1) : origin_key, (l2, n2) : origin_key) : bool =
    n1 = n2 andalso libNameEq (l1, l2)

  fun sameExportTarget (a : Ex.exported_target, b : Ex.exported_target) : bool =
    case (a, b) of
      (Ex.ExpGlobal (l1, s1, _), Ex.ExpGlobal (l2, s2, _)) => s1 = s2 andalso C.libRefEq (l1, l2)
    | (Ex.ExpPrim (n1, _), Ex.ExpPrim (n2, _)) => n1 = n2
    | (Ex.ExpCore k1, Ex.ExpCore k2) => k1 = k2
    | (Ex.ExpMacro {isVarTrans = v1, transformer = t1, ...},
       Ex.ExpMacro {isVarTrans = v2, transformer = t2, ...}) =>
        v1 = v2 andalso CT.show t1 = CT.show t2
    | _ => false

  fun bindingKey (nm : string, ph : int) : string =
    Int.toString ph ^ ":" ^ nm

  fun filterHiddenAgainstPublic
      (publicMap : Ex.exported_target StringMap.map, hidden : Ex.exported_binding list)
      : Ex.exported_binding list =
    List.filter (fn {name, phase, target, ...} =>
      case StringMap.find (publicMap, bindingKey (name, phase)) of
        SOME pubTgt => not (sameExportTarget (pubTgt, target))
      | NONE => true) hidden

  (* Collect top-level defined names in expanded-begin body forms so macros
     referencing unexported library `define`s also get promoted globals. *)
  fun collectTopDefinedNames (env : Ex.env, forms : Stx.stx list) : string list =
    let
      val seen : StringSet.set ref = ref StringSet.empty
      val namesRev : string list ref = ref []
      fun addName nm =
        if StringSet.member (!seen, nm) then ()
        else (seen := StringSet.add (!seen, nm); namesRev := nm :: !namesRev)

      fun extractDefineLhs (args : Stx.stx list) : unit =
        case args of
          lhs :: _ =>
            (case Stx.identName lhs of
               SOME nm => addName nm
             | NONE =>
                 case Stx.syntaxPair lhs of
                   SOME (fnId, _) =>
                     (case Stx.identName fnId of SOME nm => addName nm | NONE => ())
                 | NONE => ())
        | [] => ()

      fun extractDefineValues (args : Stx.stx list) : unit =
        case args of
          formals :: _ =>
            let
              val (req, tail) = Stx.syntaxImproperList formals
              val all = if Stx.isNull tail then req else req @ [tail]
            in
              List.app (fn id =>
                case Stx.identName id of SOME nm => addName nm | NONE => ()) all
            end
        | [] => ()

      fun walk (depth : int, s : Stx.stx) : unit =
        if depth > 64 then ()
        else
          case Stx.syntaxList s of
            SOME (kw :: args) =>
              (case Stx.identName kw of
                 SOME "begin" => List.app (fn sub => walk (depth, sub)) args
               | SOME "define" => extractDefineLhs args
               | SOME "define-values" => extractDefineValues args
               | _ =>
                   let val (s', expanded) = Ex.expand1 (env, s) handle Ex.ExpandError _ => (s, false) in
                     if expanded then walk (depth + 1, s') else ()
                   end)
          | _ => ()

      val () = List.app (fn f => walk (0, f)) forms
    in
      List.rev (!namesRev)
    end

  (* ---- Compiling a library unit ---- *)

  type resolved_entry = {
    name : lib_name,
    version : version option,
    exports : Ex.exported_binding list,
    hiddenExports : Ex.exported_binding list,
    origins : origin_key StringMap.map
  }

  fun sameImportedBinding
      (prevTgt : Ex.exported_target, prevOrigOpt : origin_key option,
       target : Ex.exported_target, origOpt : origin_key option) : bool =
    case (prevTgt, target) of
      (Ex.ExpCore k1, Ex.ExpCore k2) => k1 = k2
    | (Ex.ExpPrim (p1, _), Ex.ExpPrim (p2, _)) => p1 = p2
    | (Ex.ExpGlobal (l1, s1, _), Ex.ExpGlobal (l2, s2, _)) =>
        s1 = s2 andalso C.libRefEq (l1, l2)
    | _ =>
        case (prevOrigOpt, origOpt) of
          (SOME o1, SOME o2) => originEq (o1, o2) andalso sameExportTarget (prevTgt, target)
        | _ => sameExportTarget (prevTgt, target)

  fun initNeededUnitsInEnv
      (priorUnits : compiled_unit list,
       expandDeps : StringSet.set,
       pubBindings : (Ex.exported_binding * int) list,
       depHidden : Ex.exported_binding list,
       env : Ex.env) : Ex.env =
    if null priorUnits then env
    else
      let
        val neededRef : StringSet.set ref = ref expandDeps
        fun addLibPath (lib : C.lib_ref) =
          let val p = #libPath lib in
            if not (null p) andalso p <> ["$expand"] then
              neededRef := StringSet.add (!neededRef, libNameKey p)
            else ()
          end
        fun addMacroGlobals (Ex.ExpMacro {transformer, ...}) =
              List.app (fn (lib, _, _) => addLibPath lib) (#globals transformer)
          | addMacroGlobals _ = ()
        val () = List.app (fn (b, _) => addMacroGlobals (#target b)) pubBindings
        val () = List.app (fn b => addMacroGlobals (#target b)) depHidden
        val () =
          List.app (fn (u : compiled_unit) =>
            let val uk = libNameKey (#name (#iface u)) in
              if StringSet.member (!neededRef, uk) then
                List.app (fn (depNm, _) =>
                  neededRef := StringSet.add (!neededRef, libNameKey depNm)) (#deps (#iface u))
              else ()
            end) (List.rev priorUnits)
        val needed = !neededRef
      in
        if StringSet.isEmpty needed then env
        else
          List.foldl (fn (u, e) =>
            if StringSet.member (needed, libNameKey (#name (#iface u))) then
              R6.initUnitInExpandEnv (#program u, e)
            else e) env priorUnits
      end

  fun compileSingleLibrary
      (opts : options,
       hasLib : lib_name -> bool,
       priorUnits : compiled_unit list,
       resolvedMap : resolved_entry StringMap.map,
       nextLibScope : int ref,
       lib : library_def)
      : compiled_unit * resolved_entry =
    let
      val cfg = #dialect opts
      val scLib = !nextLibScope
      val () = nextLibScope := scLib + 20000
      val scLibSet = Sc.singleton scLib

      fun shiftSmallScopeDatum (base : int, d : C.const_datum) : C.const_datum =
        case d of
          C.CNull => C.CNull
        | C.CPair (C.CInt z, rest) =>
            let
              val z' =
                let val n = IntInf.toInt z in
                  if n > 0 andalso n < 1000000 then IntInf.fromInt (base + n)
                  else z
                end handle Overflow => z
            in
              C.CPair (C.CInt z', shiftSmallScopeDatum (base, rest))
            end
        | other => other

      fun shiftSmallScopeSet (base : int, ss : Sc.t) : Sc.t =
        Sc.fromList (List.map (fn s => if s > 0 andalso s < 1000000 then base + s else s)
                              (Sc.toList ss))

      fun parseScopeDatum (d : C.const_datum) : Sc.t =
        let
          fun go (C.CNull, acc) = Sc.fromList acc
            | go (C.CPair (C.CInt z, rest), acc) =
                let val s = IntInf.toInt z handle Overflow => 0 in
                  if s > 0 then go (rest, s :: acc) else go (rest, acc)
                end
            | go (_, acc) = Sc.fromList acc
        in
          go (d, [])
        end

      fun isOwnScopeSet (ss : Sc.t) : bool =
        Sc.equal (ss, scLibSet) orelse
        List.exists (fn s => s = scLib orelse (s > 0 andalso s < 1000000)) (Sc.toList ss)

      fun shiftSmallScopesInProg (base : int, {globals, init} : C.program) : C.program =
        let
          fun go (e : C.core_exp) : C.core_exp =
            case e of
              C.App (f as C.Global ({libPath = ["$expand"], ...}, 9),
                     [symArg, C.Lit scDatum, fArg, lArg, cArg], sp) =>
                C.App (f, [go symArg, C.Lit (shiftSmallScopeDatum (base, scDatum)),
                           go fArg, go lArg, go cArg], sp)
            | _ => C.mapChildren go e
        in
          {globals = globals, init = go init}
        end

      fun shiftTargetScopes (base : int, tgt : Ex.exported_target) : Ex.exported_target =
        case tgt of
          Ex.ExpMacro {id, isVarTrans, transformer, scopesUsed} =>
            let
              val scopesUsed' =
                List.map (fn ss =>
                  Sc.fromList (List.map (fn s => if s > 0 andalso s < 1000000 then base + s else s)
                                        (Sc.toList ss))) scopesUsed
            in
              Ex.ExpMacro {
                id = id,
                isVarTrans = isVarTrans,
                transformer = shiftSmallScopesInProg (base, transformer),
                scopesUsed = scopesUsed'
              }
            end
        | other => other

      (* Resolve imports *)
      val pubBindingsRev : (Ex.exported_binding * int) list ref = ref []
      val pubOriginMap : (Ex.exported_target * origin_key option) StringMap.map ref = ref StringMap.empty
      val impOrigins : origin_key StringMap.map ref = ref StringMap.empty
      val hiddenRev : (Ex.exported_binding * int) list ref = ref []
      val depsRev : (lib_name * version option) list ref = ref []
      val expandDepsRef : StringSet.set ref = ref StringSet.empty

      fun addDep (nm, ver) =
        if List.exists (fn (n, _) => libNameEq (n, nm)) (!depsRev) then ()
        else depsRev := (nm, ver) :: !depsRev

      val callerIsShareSrfi = isShareSrfiPath (opts, #name lib, #sourceFile lib)

      val () =
        List.app (fn imp =>
          let
            val (depName, verRef, impSp) = importSetTarget imp
            val () = checkLibraryAllowedWithInternalSrfi (callerIsShareSrfi, impSp, cfg, depName)
            val depKey = libNameKey depName
            val dep =
              case StringMap.find (resolvedMap, depKey) of
                SOME d => d
              | NONE => fail (impSp, "library not found: " ^ libNameToString depName)
            val () =
              if versionMatches (#version dep, verRef) then ()
              else fail (impSp, "library " ^ libNameToString depName ^ " does not match required version")
            val () = addDep (depName, #version dep)
            val () =
              if #phasing cfg = D.Implicit then
                expandDepsRef := StringSet.add (!expandDepsRef, depKey)
              else ()
            val shifted = applyImportSet (imp, #exports dep)
            val phaseShiftsSeen : int list ref = ref []
            val () =
              List.app (fn (b as {name, phase, scopes, target}, sh) =>
                let
                  val effPhase = phase + sh
                  val k = bindingKey (name, effPhase)
                  val origOpt =
                    (* Trace back through dep's origins if un-prefixed/renamed, else find original name *)
                    case StringMap.find (#origins dep, bindingKey (#name b, phase)) of
                      SOME og => SOME og
                    | NONE => SOME (depName, #name b)
                  val _ = scopes
                in
                  if #phasing cfg = D.Implicit orelse sh > 0 orelse
                     (effPhase > 0 andalso (case target of Ex.ExpGlobal _ => true | _ => false))
                  then
                    expandDepsRef := StringSet.add (!expandDepsRef, depKey)
                  else ();
                  if List.exists (fn s => s = sh) (!phaseShiftsSeen) then ()
                  else phaseShiftsSeen := sh :: !phaseShiftsSeen;
                  case StringMap.find (!pubOriginMap, k) of
                    SOME (prevTgt, prevOrigOpt) =>
                      if sameImportedBinding (prevTgt, prevOrigOpt, target, origOpt) then ()
                      else fail (impSp, "conflicting duplicate import for identifier \"" ^ name ^
                                        "\" in library " ^ libNameToString (#name lib))
                  | NONE =>
                      (pubOriginMap := StringMap.insert (!pubOriginMap, k, (target, origOpt));
                       (case origOpt of
                          SOME og => impOrigins := StringMap.insert (!impOrigins, k, og)
                        | NONE => ());
                       pubBindingsRev := ({name = name, phase = phase, scopes = Sc.empty, target = target}, sh) :: !pubBindingsRev)
                end) shifted
            in
              List.app (fn sh =>
                List.app (fn hb => hiddenRev := (hb, sh) :: !hiddenRev) (#hiddenExports dep))
                (!phaseShiftsSeen)
            end) (#imports lib)

      val pubBindings = List.rev (!pubBindingsRev)
      val pubTargetMap : Ex.exported_target StringMap.map =
        StringMap.map #1 (!pubOriginMap)
      val depHiddenRaw =
        List.map (fn (hb, sh) =>
          {name = #name hb, phase = #phase hb + sh, scopes = #scopes hb, target = #target hb})
          (List.rev (!hiddenRev))
      val depHidden = filterHiddenAgainstPublic (pubTargetMap, depHiddenRaw)

      fun importWithShifts (env : Ex.env, bs : (Ex.exported_binding * int) list) : Ex.env =
        List.foldl (fn ((b, sh), e) => Ex.importBindings (e, [b], sh)) env bs

      val env0 = initNeededUnitsInEnv (priorUnits, !expandDepsRef, pubBindings, depHidden, Ex.emptyEnv cfg)
      val env1 = importWithShifts (env0, pubBindings)
      val env2 = Ex.importBindings (env1, depHidden, 0)

      val isR6 = #isR6rs lib orelse (#std cfg = D.R6rs)
      val allowInc =
        if isR6 then false
        else StringMap.member (pubTargetMap, bindingKey ("include", 0)) orelse
             StringMap.member (pubTargetMap, bindingKey ("begin", 0))
      val allowCE =
        if isR6 then false
        else StringMap.member (pubTargetMap, bindingKey ("cond-expand", 0))
      val baseDir = dirOfFile (#sourceFile lib)
      fun hasLibForLib (nm : lib_name) : bool =
        hasLib nm orelse
        (callerIsShareSrfi andalso Option.isSome (isSrfiLibName nm) andalso
         Option.isSome (findLibraryFileWithSrfi (opts, true, nm)))
      val bodyForms0 =
        if isR6 then #body lib
        else preprocessBodyForms (opts, hasLibForLib, baseDir, allowInc, allowCE, #body lib)
      val bodyForms = List.map (fn s => Stx.addScope (s, scLib)) bodyForms0

      val () = Ex.setHasLibraryHook hasLibForLib
      val res =
        Ex.expand (env2, bodyForms)
        handle e => (Ex.setHasLibraryHook (fn _ => false); raise e)
      val () = Ex.setHasLibraryHook (fn _ => false)
      val () =
        if isR6 then
          R6.checkR6rsLibraryBodyOrder (env2, pubBindings, bodyForms, #program res)
        else ()

      (* Extract all non-Lex exports from res.env preserving scopes; exclude foreign hidden scopes *)
      val allEnvExps = Ex.exportBindings (#env res, [])
      fun findEnvExport (nm : string) : Ex.exported_binding list =
        let
          val rawMatches = List.filter (fn b =>
            #name b = nm andalso
            (isOwnScopeSet (#scopes b) orelse Sc.equal (#scopes b, Sc.empty))) allEnvExps
          val hasOwn = List.exists (fn b => isOwnScopeSet (#scopes b)) rawMatches
          val matches =
            if hasOwn then List.filter (fn b => isOwnScopeSet (#scopes b)) rawMatches
            else rawMatches
          val byPhase : (Ex.exported_binding * bool) IntMap.map ref = ref IntMap.empty
          val () =
            List.app (fn b =>
              let
                val isOwn = isOwnScopeSet (#scopes b)
                val ph = #phase b
              in
                case IntMap.find (!byPhase, ph) of
                  NONE => byPhase := IntMap.insert (!byPhase, ph, (b, isOwn))
                | SOME (_, prevOwn) =>
                    if isOwn andalso not prevOwn then
                      byPhase := IntMap.insert (!byPhase, ph, (b, true))
                    else ()
              end) matches
        in
          List.map #1 (IntMap.listItems (!byPhase))
        end

      fun probeDefineStamp (nm : string) : int option =
        (case Ex.expandOne (#env res, Stx.makeIdent (nm, scLibSet, S.noSpan)) of
           (C.Var st, _) => SOME st
         | _ => NONE)
        handle Ex.ExpandError _ => NONE

      (* Validate no duplicate external export names *)
      val seenExtExports : StringSet.set ref = ref StringSet.empty
      val () =
        List.app (fn es =>
          let
            val (ext, sp) =
              case es of
                ExportId {name, span} => (name, span)
              | ExportRename {external, span, ...} => (external, span)
          in
            if StringSet.member (!seenExtExports, ext) then
              fail (sp, "duplicate export identifier \"" ^ ext ^ "\" in library " ^ libNameToString (#name lib))
            else
              seenExtExports := StringSet.add (!seenExtExports, ext)
          end) (#exports lib)

      val nextSlot = ref 0
      fun allocSlot () = let val s = !nextSlot in nextSlot := s + 1; s end

      val promotedMap : (C.lib_ref * int * string) IntMap.map ref = ref IntMap.empty
      val stampByName : (C.lib_ref * int) StringMap.map ref = ref StringMap.empty
      val pubExportsRev : Ex.exported_binding list ref = ref []
      val ownHiddenRev : Ex.exported_binding list ref = ref []
      val outOrigins : origin_key StringMap.map ref = ref StringMap.empty
      val globInfosRev : exported_global_info list ref = ref []
      val exportedStampsRev : (int * string) list ref = ref []
      val hasMacroExport = ref false
      val rawMacroProgsRev : C.program list ref = ref []
      val seenMacroKeys : StringSet.set ref = ref StringSet.empty

      fun ensurePromotedGlobal (internal : string, stamp : int) : C.lib_ref * int =
        case IntMap.find (!promotedMap, stamp) of
          SOME (libRef, slot, _) => (libRef, slot)
        | NONE =>
            let
              val slot = allocSlot ()
              val nameKey =
                if StringMap.member (!stampByName, internal) then
                  internal ^ "#" ^ Int.toString stamp
                else internal
              val libRef : C.lib_ref = {libPath = #name lib, name = nameKey}
            in
              promotedMap := IntMap.insert (!promotedMap, stamp, (libRef, slot, nameKey));
              if not (StringMap.member (!stampByName, internal)) then
                stampByName := StringMap.insert (!stampByName, internal, (libRef, slot))
              else ();
              (libRef, slot)
            end

      val isRnrsBase = isR6 andalso libNameEq (#name lib, ["rnrs", "base"])
      val rnrsBaseDualPhaseNames = ["syntax-rules", "identifier-syntax", "...", "_", "set!"]

      val () =
        List.app (fn es =>
          let
            val (internal, external, sp) =
              case es of
                ExportId {name, span} => (name, name, span)
              | ExportRename {internal, external, span} => (internal, external, span)
          in
            case probeDefineStamp internal of
              SOME st =>
                let
                  val (libRef, slot) = ensurePromotedGlobal (internal, st)
                  val tgt = Ex.ExpGlobal (libRef, slot, internal)
                in
                  exportedStampsRev := (st, internal) :: !exportedStampsRev;
                  pubExportsRev := {name = external, phase = 0, scopes = Sc.empty, target = tgt} :: !pubExportsRev;
                  ownHiddenRev := {name = internal, phase = 0, scopes = scLibSet, target = tgt} :: !ownHiddenRev;
                  outOrigins := StringMap.insert (!outOrigins, bindingKey (external, 0), (#name lib, internal));
                  globInfosRev := {lib = libRef, slot = slot, internalName = internal, externalName = external} :: !globInfosRev
                end
            | NONE =>
                let val found = findEnvExport internal in
                  if null found then
                    fail (sp, "library " ^ libNameToString (#name lib) ^
                              ": exported identifier \"" ^ internal ^ "\" is not defined")
                  else
                    let
                      val (effectiveFound, extraBindings) =
                        if isRnrsBase andalso List.exists (fn s => s = external) rnrsBaseDualPhaseNames then
                          let
                            val b0Opt = List.find (fn b => #phase b = 0) found
                            val b1Opt = List.find (fn b => #phase b = 1) found
                          in
                            case b0Opt of
                              SOME b0 =>
                                if isOwnScopeSet (#scopes b0) then
                                  (* Own phase-0 macro (e.g. syntax-rules defined in base.sls) overrides
                                     any implicit emptyEnv core binding at phase 1 so phase 0 & 1 match. *)
                                  (List.filter (fn b => #phase b <> 1) found,
                                   [{name = #name b0, phase = 1, scopes = #scopes b0, target = #target b0}])
                                else if Option.isSome b1Opt then (found, [])
                                else (found, [{name = #name b0, phase = 1, scopes = #scopes b0, target = #target b0}])
                            | NONE =>
                                case b1Opt of
                                  SOME b1 => (found, [{name = #name b1, phase = 0, scopes = #scopes b1, target = #target b1}])
                                | NONE => (found, [])
                          end
                        else (found, [])
                    in
                      List.app (fn b =>
                        let
                          val isOwnMacro = isOwnScopeSet (#scopes b)
                          val rawTgt = #target b
                          val tgt =
                            if isOwnMacro then shiftTargetScopes (scLib, rawTgt)
                            else rawTgt
                          val ph = #phase b
                          val shiftedScs =
                            if isOwnMacro then shiftSmallScopeSet (scLib, #scopes b)
                            else scLibSet
                          val _ =
                            case rawTgt of
                              Ex.ExpMacro {transformer, ...} =>
                                (hasMacroExport := true;
                                 if isOwnMacro then
                                   let val mk = Int.toString ph ^ ":" ^ Sc.encode (#scopes b) ^ ":" ^ #name b in
                                     if StringSet.member (!seenMacroKeys, mk) then ()
                                     else (seenMacroKeys := StringSet.add (!seenMacroKeys, mk);
                                           rawMacroProgsRev := transformer :: !rawMacroProgsRev)
                                   end
                                 else ())
                            | _ => ()
                          val og =
                            if isOwnMacro then (#name lib, internal)
                            else
                              case StringMap.find (!impOrigins, bindingKey (internal, ph)) of
                                SOME o0 => o0
                              | NONE => (#name lib, internal)
                        in
                          pubExportsRev := {name = external, phase = ph, scopes = Sc.empty, target = tgt} :: !pubExportsRev;
                          ownHiddenRev := {name = internal, phase = ph, scopes = shiftedScs, target = tgt} :: !ownHiddenRev;
                          outOrigins := StringMap.insert (!outOrigins, bindingKey (external, ph), og)
                        end) (effectiveFound @ extraBindings)
                    end
                end
          end) (#exports lib)

      (* If library exports any macro, promote all remaining top-level defines (both user-written
         and macro-generated temporaries referenced by exported/private macro templates) & keep
         library-local/imported bindings in hiddenExports for hygienic expansion. *)
      val () =
        if !hasMacroExport then
          let
            val topDefStamps : unit IntMap.map =
              case #init (#program res) of
                C.LetrecStar (recBinds, _) =>
                  List.foldl (fn ((st, _), m) => IntMap.insert (m, st, ())) IntMap.empty recBinds
              | C.Let (slots, _) =>
                  List.foldl (fn ((st, _), m) => IntMap.insert (m, st, ())) IntMap.empty slots
              | _ => IntMap.empty

            val allDefNames = collectTopDefinedNames (#env res, bodyForms)
            val () =
              List.app (fn nm =>
                if StringMap.member (!stampByName, nm) then ()
                else
                  case probeDefineStamp nm of
                    SOME st =>
                      let
                        val (libRef, slot) = ensurePromotedGlobal (nm, st)
                        val tgt = Ex.ExpGlobal (libRef, slot, nm)
                      in
                        ownHiddenRev := {name = nm, phase = 0, scopes = scLibSet, target = tgt} :: !ownHiddenRev
                      end
                  | NONE => ()) allDefNames

            fun findOwnMacroRef (nm : string, scs : Sc.t) : Ex.exported_binding option =
              let
                val best : (Ex.exported_binding * int) option ref = ref NONE
                val () =
                  List.app (fn b =>
                    if #name b = nm andalso isOwnScopeSet (#scopes b) andalso Sc.isSubset (#scopes b, scs) then
                      case #target b of
                        Ex.ExpMacro _ =>
                          let val sz = List.length (Sc.toList (#scopes b)) in
                            case !best of
                              NONE => best := SOME (b, sz)
                            | SOME (_, prevSz) => if sz > prevSz then best := SOME (b, sz) else ()
                          end
                      | _ => ()
                    else ()) allEnvExps
              in
                Option.map #1 (!best)
              end

            fun extractStxRefs (prog : C.program) : (string * Sc.t) list =
              let
                val refsRev : (string * Sc.t) list ref = ref []
                fun go (e : C.core_exp) : C.core_exp =
                  (case e of
                     C.App (C.Global ({libPath = ["$expand"], ...}, 9),
                            [C.Lit (C.CSym nm), C.Lit scDatum, _, _, _], _) =>
                       refsRev := (nm, parseScopeDatum scDatum) :: !refsRev
                   | _ => ();
                   C.mapChildren go e)
                val _ = go (#init prog)
              in
                List.rev (!refsRev)
              end

            fun scanMacroWorklist [] = ()
              | scanMacroWorklist (prog :: rest) =
                  let
                    val newProgsRev : C.program list ref = ref []
                    val refs = extractStxRefs prog
                    val () =
                      List.app (fn (nm, unshiftedScs) =>
                        case findOwnMacroRef (nm, unshiftedScs) of
                          SOME b =>
                            let
                              val mk = Int.toString (#phase b) ^ ":" ^ Sc.encode (#scopes b) ^ ":" ^ #name b
                            in
                              if StringSet.member (!seenMacroKeys, mk) then ()
                              else
                                (seenMacroKeys := StringSet.add (!seenMacroKeys, mk);
                                 ownHiddenRev := {
                                   name = #name b,
                                   phase = #phase b,
                                   scopes = shiftSmallScopeSet (scLib, #scopes b),
                                   target = shiftTargetScopes (scLib, #target b)
                                 } :: !ownHiddenRev;
                                 case #target b of
                                   Ex.ExpMacro {transformer, ...} =>
                                     newProgsRev := transformer :: !newProgsRev
                                 | _ => ())
                            end
                        | NONE =>
                            let
                              val stOpt =
                                (case Ex.expandOne (#env res, Stx.makeIdent (nm, unshiftedScs, S.noSpan)) of
                                   (C.Var st, _) =>
                                     if IntMap.member (topDefStamps, st) then SOME st else NONE
                                 | _ => NONE)
                                handle Ex.ExpandError _ => NONE
                            in
                              case stOpt of
                                SOME st =>
                                  let
                                    val (libRef, slot) = ensurePromotedGlobal (nm, st)
                                    val shiftedScs = shiftSmallScopeSet (scLib, unshiftedScs)
                                    val tgt = Ex.ExpGlobal (libRef, slot, nm)
                                  in
                                    ownHiddenRev := {
                                      name = nm,
                                      phase = 0,
                                      scopes = shiftedScs,
                                      target = tgt
                                    } :: !ownHiddenRev
                                  end
                              | NONE => ()
                            end) refs
                  in
                    scanMacroWorklist (List.rev (!newProgsRev) @ rest)
                  end

            val () = scanMacroWorklist (List.rev (!rawMacroProgsRev))
            val () =
              List.app (fn (b, sh) =>
                ownHiddenRev := {
                  name = #name b,
                  phase = #phase b + sh,
                  scopes = scLibSet,
                  target = #target b
                } :: !ownHiddenRev) pubBindings
          in
            ()
          end
        else ()

      val () =
        if isR6 then
          R6.checkR6rsImmutability {
            isLibrary = true,
            libName = #name lib,
            span = #span lib,
            exportedStamps = !exportedStampsRev,
            rawProg = #program res,
            exports = #exports res
          }
        else ()

      val unitProg = rewriteTopProgram (!promotedMap, #program res)
      val () = CL.checkPhase CL.Raw unitProg

      (* Deduplicate transitive hiddenExports by (name, phase, scopes) *)
      val allHiddenRaw = List.rev (!ownHiddenRev) @ depHiddenRaw
      val hiddenSeen : StringSet.set ref = ref StringSet.empty
      val allHidden =
        List.filter (fn {name, phase, scopes, ...} =>
          let val k = Int.toString phase ^ ":" ^ Sc.encode scopes ^ ":" ^ name in
            if StringSet.member (!hiddenSeen, k) then false
            else (hiddenSeen := StringSet.add (!hiddenSeen, k); true)
          end) allHiddenRaw

      val pubExports = List.rev (!pubExportsRev)
      val iface : lib_iface = {
        name = #name lib,
        version = #version lib,
        std = #std cfg,
        phasing = #phasing cfg,
        deps = List.rev (!depsRev),
        exports = pubExports,
        hiddenExports = allHidden,
        globals = List.rev (!globInfosRev),
        isR6rs = #isR6rs lib
      }
      val unit : compiled_unit = {iface = iface, program = unitProg}
      val entry : resolved_entry = {
        name = #name lib,
        version = #version lib,
        exports = pubExports,
        hiddenExports = allHidden,
        origins = !outOrigins
      }
    in
      (unit, entry)
    end

  (* ---- Recursive loading of library graph ---- *)

  fun loadAllLibraries
      (opts : options, extraLibs : library_def list, rootImports : import_set list)
      : library_def list * resolved_entry StringMap.map * lib_name list =
    let
      val cfg = #dialect opts
      val inlineMap : library_def StringMap.map =
        List.foldl (fn (lib, m) =>
          let val k = libNameKey (#name lib) in
            if StringMap.member (m, k) then
              fail (#span lib, "duplicate library definition: " ^ libNameToString (#name lib))
            else
              StringMap.insert (m, k, lib)
          end) StringMap.empty extraLibs

      val builtinList = #builtinLibs opts @ defaultBuiltinLibs opts
      val builtinMap : resolved_entry StringMap.map =
        List.foldl (fn (b, m) =>
          let
            val k = libNameKey (#name b)
            val entry : resolved_entry = {
              name = #name b,
              version = #version b,
              exports = #exports b,
              hiddenExports = [],
              origins = StringMap.empty
            }
          in
            (* Explicit builtinLibs take precedence over fallback defaults *)
            if StringMap.member (m, k) then m
            else StringMap.insert (m, k, entry)
          end) StringMap.empty builtinList

      val loadedLibs : library_def StringMap.map ref = ref inlineMap
      val visitedFiles : StringSet.set ref = ref StringSet.empty
      val visitedLibs : StringSet.set ref = ref StringSet.empty
      val rootDepNamesRev : lib_name list ref = ref []

      fun loadLib (allowInternalSrfi : bool, sp : S.span, name : lib_name) : unit =
        let
          val () = checkLibraryAllowedWithInternalSrfi (allowInternalSrfi, sp, cfg, name)
          val k = libNameKey name
        in
          if StringSet.member (!visitedLibs, k) then ()
          else
            let
              val () = visitedLibs := StringSet.add (!visitedLibs, k)
            in
              case StringMap.find (!loadedLibs, k) of
                SOME lib =>
                  let val nextAllowSrfi = isShareSrfiPath (opts, #name lib, #sourceFile lib) in
                    List.app (fn imp =>
                      let val (depNm, _, depSp) = importSetTarget imp in
                        loadLib (nextAllowSrfi, depSp, depNm)
                      end) (#imports lib)
                  end
              | NONE =>
                  (* Explicit builtinLibs (user-supplied) vs disk .sld vs defaultBuiltinLibs *)
                  case findInBuiltins (#builtinLibs opts, name) of
                    SOME _ => ()
                  | NONE =>
                      case findLibraryFileWithSrfi (opts, allowInternalSrfi, name) of
                        SOME path =>
                          let
                            val allowFileSrfi = allowInternalSrfi andalso isShareSrfiPath (opts, name, path)
                            val () =
                              if StringSet.member (!visitedFiles, path) then ()
                              else
                                let
                                  val () = visitedFiles := StringSet.add (!visitedFiles, path)
                                  val fileLibs = parseFileLibrariesWithSrfi (opts, allowFileSrfi, path)
                                in
                                  List.app (fn fl =>
                                    let val fk = libNameKey (#name fl) in
                                      if StringMap.member (!loadedLibs, fk) then
                                        fail (#span fl, "duplicate library definition: " ^ libNameToString (#name fl))
                                      else
                                        loadedLibs := StringMap.insert (!loadedLibs, fk, fl)
                                    end) fileLibs
                                end
                          in
                            case StringMap.find (!loadedLibs, k) of
                              SOME lib =>
                                let val nextAllowSrfi = isShareSrfiPath (opts, #name lib, #sourceFile lib) in
                                  List.app (fn imp =>
                                    let val (depNm, _, depSp) = importSetTarget imp in
                                      loadLib (nextAllowSrfi, depSp, depNm)
                                    end) (#imports lib)
                                end
                            | NONE =>
                                fail (sp, "file " ^ path ^ " does not define library " ^ libNameToString name)
                          end
                      | NONE =>
                          case findInBuiltins (defaultBuiltinLibs opts, name) of
                            SOME _ => ()
                          | NONE => fail (sp, "library not found: " ^ libNameToString name)
            end
        end

      val () =
        List.app (fn imp =>
          let val (depNm, _, depSp) = importSetTarget imp in
            loadLib (false, depSp, depNm);
            if StringMap.member (!loadedLibs, libNameKey depNm) then
              rootDepNamesRev := depNm :: !rootDepNamesRev
            else ()
          end) rootImports

      val allLibs = StringMap.listItems (!loadedLibs)
      (* Keep only libs that are actually loaded as source libraries (exclude builtins from topoSort) *)
      val filteredRootDeps = List.rev (!rootDepNamesRev)
    in
      (allLibs, builtinMap, filteredRootDeps)
    end

  fun topoSortWithBuiltins
      (opts : options, libs : library_def list, builtinMap : resolved_entry StringMap.map,
       rootDeps : lib_name list) : library_def list =
    let
      val libMap : library_def StringMap.map =
        List.foldl (fn (lib, m) => StringMap.insert (m, libNameKey (#name lib), lib))
          StringMap.empty libs
      val stateMap : int StringMap.map ref = ref StringMap.empty
      val orderRev : library_def list ref = ref []

      fun formatCycle (stack : lib_name list, target : lib_name) : string =
        let
          fun takeUntil ([], acc) = List.rev acc
            | takeUntil (n :: rest, acc) =
                if libNameEq (n, target) then List.rev (n :: acc)
                else takeUntil (rest, n :: acc)
          val path = takeUntil (stack, [target])
        in
          String.concatWith " -> " (List.map libNameToString path)
        end

      fun visit (sp : S.span, stack : lib_name list, name : lib_name) : unit =
        let val k = libNameKey name in
          case StringMap.find (!stateMap, k) of
            SOME 2 => ()
          | SOME 1 => fail (sp, "circular library import: " ^ formatCycle (stack, name))
          | _ =>
              case StringMap.find (libMap, k) of
                SOME lib =>
                  let
                    val () = stateMap := StringMap.insert (!stateMap, k, 1)
                    val () =
                      List.app (fn imp =>
                        let val (depNm, _, depSp) = importSetTarget imp in
                          visit (depSp, name :: stack, depNm)
                        end) (#imports lib)
                    val () = stateMap := StringMap.insert (!stateMap, k, 2)
                  in
                    orderRev := lib :: !orderRev
                  end
              | NONE =>
                  if StringMap.member (builtinMap, k) then
                    stateMap := StringMap.insert (!stateMap, k, 2)
                  else
                    fail (sp, "library not found: " ^ libNameToString name)
        end

      val roots = if null rootDeps then List.map #name libs else rootDeps
      val () = List.app (fn r => visit (S.noSpan, [], r)) roots
      val _ = opts
    in
      List.rev (!orderRev)
    end

  fun compileLibraryGraphWithState
      (opts : options, extraLibs : library_def list, rootImports : import_set list)
      : compiled_unit list * resolved_entry StringMap.map * int ref =
    let
      val (allLibs, builtinMap, rootDeps) = loadAllLibraries (opts, extraLibs, rootImports)
      val sorted =
        if null allLibs then []
        else topoSortWithBuiltins (opts, allLibs, builtinMap, rootDeps)
      val inlineNames = List.map #name extraLibs
      fun hasLib nm = libraryExists (opts, inlineNames, nm)
      val nextLibScope = ref 1000000
      val resolvedMap : resolved_entry StringMap.map ref = ref builtinMap
      val unitsRev : compiled_unit list ref = ref []

      val () =
        List.app (fn lib =>
          let
            val (unit, entry) = compileSingleLibrary (opts, hasLib, List.rev (!unitsRev), !resolvedMap, nextLibScope, lib)
          in
            resolvedMap := StringMap.insert (!resolvedMap, libNameKey (#name lib), entry);
            unitsRev := unit :: !unitsRev
          end) sorted
      val () =
        List.app (fn imp =>
          let val (depNm, verRef, impSp) = importSetTarget imp in
            case StringMap.find (!resolvedMap, libNameKey depNm) of
              SOME dep =>
                if versionMatches (#version dep, verRef) then ()
                else fail (impSp, "library " ^ libNameToString depNm ^ " does not match required version")
            | NONE => fail (impSp, "library not found: " ^ libNameToString depNm)
          end) rootImports
    in
      (List.rev (!unitsRev), !resolvedMap, nextLibScope)
    end

  fun compileLibraryGraph (opts : options, extraLibs : library_def list, rootImports : import_set list)
      : compiled_unit list =
    #1 (compileLibraryGraphWithState (opts, extraLibs, rootImports))

  (* ---- Alpha-freshening and linking units ---- *)

  fun freshenCoreExp (nextVar : int ref, nextLam : int ref, exp : C.core_exp) : C.core_exp =
    let
      fun fv () = let val v = !nextVar in nextVar := v + 1; v end
      fun fl () = let val l = !nextLam in nextLam := l + 1; l end
      fun lookup (ren, v) = case IntMap.find (ren, v) of SOME v' => v' | NONE => v
      fun bind (ren, vs) =
        let
          val (m', revVs) =
            List.foldl (fn (v, (m, acc)) =>
              let val v' = fv () in (IntMap.insert (m, v, v'), v' :: acc) end)
              (ren, []) vs
        in
          (m', List.rev revVs)
        end
      fun go (ren : int IntMap.map, e : C.core_exp) : C.core_exp =
        case e of
          C.Lit _ => e
        | C.Var v => C.Var (lookup (ren, v))
        | C.Global _ => e
        | C.SetVar (v, rhs) => C.SetVar (lookup (ren, v), go (ren, rhs))
        | C.SetGlobal (lib, slot, rhs) => C.SetGlobal (lib, slot, go (ren, rhs))
        | C.Lam {name, clauses, span, ...} =>
            C.Lam {
              id = fl (),
              name = name,
              span = span,
              clauses = List.map (fn (ar, ps, body) =>
                let val (ren', ps') = bind (ren, ps) in
                  (ar, ps', go (ren', body))
                end) clauses
            }
        | C.App (f, args, sp) => C.App (go (ren, f), List.map (fn a => go (ren, a)) args, sp)
        | C.If (c, t, f) => C.If (go (ren, c), go (ren, t), go (ren, f))
        | C.Begin es => C.Begin (List.map (fn a => go (ren, a)) es)
        | C.Let (bs, body) =>
            let
              val rhss = List.map (fn (_, r) => go (ren, r)) bs
              val (ren', vs') = bind (ren, List.map #1 bs)
            in
              C.Let (ListPair.zip (vs', rhss), go (ren', body))
            end
        | C.LetrecStar (bs, body) =>
            let
              val (ren', vs') = bind (ren, List.map #1 bs)
              val rhss = List.map (fn (_, r) => go (ren', r)) bs
            in
              C.LetrecStar (ListPair.zip (vs', rhss), go (ren', body))
            end
        | C.PrimOp (nm, args, sp) => C.PrimOp (nm, List.map (fn a => go (ren, a)) args, sp)
        | C.CallCC (f, sp) => C.CallCC (go (ren, f), sp)
        | C.Values es => C.Values (List.map (fn a => go (ren, a)) es)
        | C.CallWithValues (p, c, sp) => C.CallWithValues (go (ren, p), go (ren, c), sp)
        | C.DynamicWind (b, t, a, sp) => C.DynamicWind (go (ren, b), go (ren, t), go (ren, a), sp)
        | C.WithExnHandler (h, t, sp) => C.WithExnHandler (go (ren, h), go (ren, t), sp)
        | C.Raise (ex, sp) => C.Raise (go (ren, ex), sp)
        | C.RaiseContinuable (ex, sp) => C.RaiseContinuable (go (ren, ex), sp)
    in
      go (IntMap.empty, exp)
    end

  fun linkUnits (units : compiled_unit list, mainProgram : C.program) : C.program =
    if null units then mainProgram
    else
      let
        val nextVar = ref 1
        val nextLam = ref 1
        val unitExps = List.map (fn u => freshenCoreExp (nextVar, nextLam, #init (#program u))) units
        val mainExp = freshenCoreExp (nextVar, nextLam, #init mainProgram)
        val nonVoidUnits =
          List.filter (fn C.Lit C.CVoid => false | _ => true) unitExps
        val combinedInit =
          case nonVoidUnits of
            [] => mainExp
          | _ => mkSeq (nonVoidUnits @ [mainExp])
        val allGlobals = collectProgGlobals combinedInit
        val linked : C.program = {globals = allGlobals, init = combinedInit}
        val () = CL.checkPhase CL.Raw linked
      in
        linked
      end

  (* ---- Compiling a full top-level program ---- *)

  fun compileProgram (opts : options, file : string, src : string) : {
    units : compiled_unit list,
    mainProgram : C.program,
    linkedProgram : C.program,
    exports : Ex.exported_binding list
  } =
    let
      val cfg = #dialect opts
      val progDef = parseProgram (opts, file, src)
      val inlineLibs = #libraries progDef
      val inlineNames = List.map #name inlineLibs
      fun hasLib nm = libraryExists (opts, inlineNames, nm)

      val (units, resolvedMap, _) =
        compileLibraryGraphWithState (opts, inlineLibs, #imports progDef)

      val pubBindingsRev : (Ex.exported_binding * int) list ref = ref []
      val pubOriginMap : (Ex.exported_target * origin_key option) StringMap.map ref = ref StringMap.empty
      val hiddenRev : (Ex.exported_binding * int) list ref = ref []
      val expandDepsRef : StringSet.set ref = ref StringSet.empty

      val () =
        List.app (fn imp =>
          let
            val (depName, verRef, impSp) = importSetTarget imp
            val () = checkLibraryAllowed (impSp, cfg, depName)
            val depKey = libNameKey depName
            val dep =
              case StringMap.find (resolvedMap, depKey) of
                SOME d => d
              | NONE => fail (impSp, "library not found: " ^ libNameToString depName)
            val () =
              if versionMatches (#version dep, verRef) then ()
              else fail (impSp, "library " ^ libNameToString depName ^ " does not match required version")
            val () =
              if #phasing cfg = D.Implicit then
                expandDepsRef := StringSet.add (!expandDepsRef, depKey)
              else ()
            val shifted = applyImportSet (imp, #exports dep)
            val phaseShiftsSeen : int list ref = ref []
            val () =
              List.app (fn (b as {name, phase, scopes = _, target}, sh) =>
                let
                  val effPhase = phase + sh
                  val k = bindingKey (name, effPhase)
                  val origOpt =
                    case StringMap.find (#origins dep, bindingKey (#name b, phase)) of
                      SOME og => SOME og
                    | NONE => SOME (depName, #name b)
                in
                  if #phasing cfg = D.Implicit orelse sh > 0 orelse
                     (effPhase > 0 andalso (case target of Ex.ExpGlobal _ => true | _ => false))
                  then
                    expandDepsRef := StringSet.add (!expandDepsRef, depKey)
                  else ();
                  if List.exists (fn s => s = sh) (!phaseShiftsSeen) then ()
                  else phaseShiftsSeen := sh :: !phaseShiftsSeen;
                  case StringMap.find (!pubOriginMap, k) of
                    SOME (prevTgt, prevOrigOpt) =>
                      if sameImportedBinding (prevTgt, prevOrigOpt, target, origOpt) then ()
                      else fail (impSp, "conflicting duplicate import for identifier \"" ^ name ^ "\"")
                  | NONE =>
                      (pubOriginMap := StringMap.insert (!pubOriginMap, k, (target, origOpt));
                       pubBindingsRev := ({name = name, phase = phase, scopes = Sc.empty, target = target}, sh) :: !pubBindingsRev)
                end) shifted
            in
              List.app (fn sh =>
                List.app (fn hb => hiddenRev := (hb, sh) :: !hiddenRev) (#hiddenExports dep))
                (!phaseShiftsSeen)
            end) (#imports progDef)

      val pubBindings = List.rev (!pubBindingsRev)
      val pubTargetMap = StringMap.map #1 (!pubOriginMap)
      val depHidden = filterHiddenAgainstPublic (pubTargetMap,
        List.map (fn (hb, sh) =>
          {name = #name hb, phase = #phase hb + sh, scopes = #scopes hb, target = #target hb})
          (List.rev (!hiddenRev)))

      val env0 =
        if #hasExplicitImports progDef then
          let
            val eInit = initNeededUnitsInEnv (units, !expandDepsRef, pubBindings, depHidden, Ex.emptyEnv cfg)
            val e1 = List.foldl (fn ((b, sh), e) => Ex.importBindings (e, [b], sh)) eInit pubBindings
          in
            Ex.importBindings (e1, depHidden, 0)
          end
        else if #defaultEnvWhenNoImport opts then
          Ex.initialEnv cfg
        else
          Ex.emptyEnv cfg

      val isR6 = (#std cfg = D.R6rs)
      val allowInc =
        if isR6 then false
        else if #hasExplicitImports progDef then
          StringMap.member (pubTargetMap, bindingKey ("include", 0)) orelse
          StringMap.member (pubTargetMap, bindingKey ("begin", 0))
        else true
      val allowCE =
        if isR6 then false
        else if #hasExplicitImports progDef then
          StringMap.member (pubTargetMap, bindingKey ("cond-expand", 0))
        else true
      val baseDir = dirOfFile (#sourceFile progDef)
      val bodyForms =
        if isR6 then #body progDef
        else preprocessBodyForms (opts, hasLib, baseDir, allowInc, allowCE, #body progDef)
      val () = Ex.setHasLibraryHook hasLib
      val res =
        Ex.expand (env0, bodyForms)
        handle e => (Ex.setHasLibraryHook (fn _ => false); raise e)
      val () = Ex.setHasLibraryHook (fn _ => false)
      val () =
        if isR6 then
          R6.checkR6rsImmutability {
            isLibrary = false,
            libName = ["<program>"],
            span = #span progDef,
            exportedStamps = [],
            rawProg = #program res,
            exports = #exports res
          }
        else ()
      val filteredExports = List.filter (fn b => #name b <> "\000unit_init") (#exports res)
      val () = EL.checkExpandResult (EL.defaultOptions, {
        program = #program res,
        exports = filteredExports,
        env = #env res,
        maxStamp = #maxStamp res,
        maxLamId = #maxLamId res
      })
      val mainProg = #program res
      val linkedProg = linkUnits (units, mainProg)
    in
      {
        units = units,
        mainProgram = mainProg,
        linkedProgram = linkedProg,
        exports = filteredExports
      }
    end

  fun compileSource (opts : options, file : string, src : string) : C.program =
    #linkedProgram (compileProgram (opts, file, src))
end
