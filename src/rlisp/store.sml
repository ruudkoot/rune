(* rlisp's separate-compilation store over Rune's `UnitStore`
   (docs/plans/language/lisp.md, M9, M26).

   Uses magic `"RLC"` and version `1`.
   Separates target-independent `unitSettings` (`ClCore` + `ClIface`,
   shared across `registers` and `stack` targets and `ClInterp` vs `-o`)
   from `codeSettings` (target, ISA fingerprint, `-O` level, passes, and
   support/eval-support/stdlib layer digests).
   Supports read-only snapshots (`bin/rlisp.layer`), `--layer`, `--snapshot`,
   read-write overlays (`--store` / `RLISP_STORE` / `.rlisp`), and
   `--prune-store`. *)
structure ClStoreSpec : SECTIONED_STORE_SPEC =
struct
  val magic = "RLC"
  val version = 1
  val tool = "rlisp"
  val storeDirName = ".rlisp"
  val envVar = "RLISP_STORE"
end

structure ClStore =
struct
  structure Base = SectionedStoreFn (ClStoreSpec)
  structure S = UnitStore
  structure P = Pickle
  structure O = ClOptions
  structure Lib = ClLibrary

  val magic = Base.magic
  val version = Base.version

  type usage = Base.usage
  type head = Base.head
  type sections = Base.sections
  type entry = Base.entry

  exception Damaged = Base.Damaged

  val corePart = 0
  val metaPart = 1
  val codePart = 2

  val hash = Base.hash
  val format = Base.format
  val key = Base.key
  val differing = Base.differing
  val holdsBy = Base.holdsBy
  val holds = Base.holds
  val priorStart = Base.priorStart
  val priorNext = Base.priorNext
  val priorOf = Base.priorOf
  val lintLevel = Base.lintLevel
  val codeLintLevel = Base.codeLintLevel
  val storeFor = Base.storeFor
  val partsOf = Base.partsOf
  val intact = Base.intact
  val fileOf = Base.fileOf
  val find = Base.find
  val findIn = Base.findIn
  val findVerify = Base.findVerify
  val lookupIn = Base.lookupIn
  val lookupInVerify = Base.lookupInVerify
  val lookupLink = Base.lookupLink
  val storeLink = Base.storeLink
  val store = Base.store
  val dropOthers = Base.dropOthers

  (* ---- Canonical dialect, extension, and search-dir settings ---- *)

  fun canonDir (d : string) : string =
    if d = "" then ""
    else (OS.FileSys.fullPath d handle OS.SysErr _ => OS.Path.mkCanonical d)

  fun canonicalLibDirsString (opts : O.options) : string =
    case #libDirs opts of
      [] => "-"
    | ds =>
        String.concatWith ";"
          (List.map (fn d =>
            let val c = canonDir d in
              Int.toString (String.size c) ^ ":" ^ c
            end) ds)

  fun priorSettingWithExts (opts : O.options, exts : Lib.ext_flags) : string =
    String.concatWith "\000" [
      Lib.dialectName (#dialect opts),
      Lib.canonicalExtString exts,
      canonicalLibDirsString opts
    ]

  fun priorSettingFor (opts : O.options) : string =
    priorSettingWithExts (opts, #exts opts)

  val priorStart = Base.priorStart
  val priorNext = Base.priorNext
  val priorOf = Base.priorOf

  (* ---- Store configuration and policy ---- *)

  fun unitSettingsFor (opts : O.options, exts : Lib.ext_flags) : (string * string) list =
    Base.baseSettings ()
    @ [("language", Lib.dialectName (#dialect opts)),
       ("exts", Lib.canonicalExtString exts),
       ("libdirs", canonicalLibDirsString opts)]

  fun unitSettings (opts : O.options) : (string * string) list =
    unitSettingsFor (opts, #exts opts)

  fun codeSettingsFor (opts : O.options, exts : Lib.ext_flags, supportDigest : string, evalDigest : string, stdlibDigest : string)
      : (string * string) list =
    Base.codeSettings (unitSettingsFor (opts, exts))
    @ [("support", supportDigest),
       ("evalsupport", evalDigest),
       ("stdlib", stdlibDigest)]

  fun codeSettings (opts : O.options, supportDigest : string, evalDigest : string, stdlibDigest : string)
      : (string * string) list =
    codeSettingsFor (opts, #exts opts, supportDigest, evalDigest, stdlibDigest)

  fun unitConfigurationFor (opts : O.options, exts : Lib.ext_flags) : string =
    Base.configuration (unitSettingsFor (opts, exts))

  fun unitConfiguration (opts : O.options) : string =
    unitConfigurationFor (opts, #exts opts)

  fun codeConfigurationFor (opts : O.options, exts : Lib.ext_flags, supportDigest : string, evalDigest : string, stdlibDigest : string) : string =
    Base.configuration (codeSettingsFor (opts, exts, supportDigest, evalDigest, stdlibDigest))

  fun codeConfiguration (opts : O.options, supportDigest : string, evalDigest : string, stdlibDigest : string) : string =
    codeConfigurationFor (opts, #exts opts, supportDigest, evalDigest, stdlibDigest)
end
