(* rscheme's separate-compilation store instantiated from `SectionedStoreFn`
   (docs/plans/language/scheme.md, M24).

   Uses magic `"RSC"` and version `2`. Separates target-independent
   `unitSettings` (`ScmCore` + `ScmIface`, shared across `registers` and
   `stack` targets and `ScmInterp` vs `-o`) from `codeSettings` (`MidPipeline`
   code settings including `Pass.fuel`, target, ISA fingerprint, `-O` level,
   passes, and support-layer digests). *)
structure ScmStore =
struct
  structure Base = SectionedStoreFn(
    struct
      val magic = "RSC"
      val version = 2
      val tool = "rscheme"
      val storeDirName = ".rscheme"
      val envVar = "RSCHEME_STORE"
    end)

  structure O = ScmOptions
  structure D = ScmDialect

  val magic = Base.magic
  val version = Base.version
  val tool = Base.tool
  val storeDirName = Base.storeDirName
  val envVar = Base.envVar

  type usage = Base.usage
  type head = Base.head
  type sections = Base.sections
  type entry = Base.entry

  exception Damaged = Base.Damaged

  (* Entry sections:
     - `iface`: `ScmIface` bytes (`"SCI2"`)
     - `parts 0` (`corePart`): binary `ScmCore` bytes (`"SCC1"`, span-stripped target-independent `ScmCore`)
     - `parts 1` (`metaPart`): optional unit metadata bytes
     - `parts 2` (`codePart`): optional `UnitFile` or linked `.rbc` bytes *)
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

  (* ---- Canonical dialect, phasing, extension, and lib-dir settings ---- *)

  fun phasingString (p : D.phasing) : string =
    case p of
      D.Explicit => "explicit"
    | D.Implicit => "implicit"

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

  fun priorSettingFor (opts : O.options) : string =
    String.concatWith "\000" [
      D.stdName (#std opts),
      phasingString (#phasing opts),
      O.canonicalExtString opts,
      canonicalLibDirsString opts
    ]

  (* Target-independent front-end / ScmCore unit configuration so a single
     `bin/rscheme.layer` snapshot serves both `registers` and `stack` targets
     and both `ScmInterp` and `-o` builds. Strictly separates `--language`,
     `--phasing`, canonical sorted `--ext` flags, and canonicalized `-I` search
     paths so cached units never cross-contaminate across modes. *)
  fun unitSettings (opts : O.options) : (string * string) list =
    Base.baseSettings ()
    @ [("language", D.stdName (#std opts)),
       ("phasing", phasingString (#phasing opts)),
       ("exts", O.canonicalExtString opts),
       ("libdirs", canonicalLibDirsString opts)]

  fun unitSettingsNoLibDirs (opts : O.options) : (string * string) list =
    Base.baseSettings ()
    @ [("language", D.stdName (#std opts)),
       ("phasing", phasingString (#phasing opts)),
       ("exts", O.canonicalExtString opts),
       ("libdirs", "-")]

  fun codeSettings (opts : O.options, supportDigest : string, evalDigest : string)
      : (string * string) list =
    Base.codeSettings
      (unitSettings opts
       @ [("support", supportDigest),
          ("evalsupport", evalDigest)])

  fun codeSettingsWithStdlib (opts : O.options, supportDigest : string, evalDigest : string, stdlibDigest : string)
      : (string * string) list =
    Base.codeSettings
      (unitSettings opts
       @ [("support", supportDigest),
          ("evalsupport", evalDigest),
          ("stdlib", stdlibDigest)])

  fun unitConfiguration (opts : O.options) : string =
    Base.configuration (unitSettings opts)

  fun unitConfigurationNoLibDirs (opts : O.options) : string =
    Base.configuration (unitSettingsNoLibDirs opts)

  fun codeConfiguration (opts : O.options, supportDigest : string, evalDigest : string) : string =
    Base.configuration (codeSettings (opts, supportDigest, evalDigest))

  fun codeConfigurationWithStdlib (opts : O.options, supportDigest : string, evalDigest : string, stdlibDigest : string) : string =
    Base.configuration (codeSettingsWithStdlib (opts, supportDigest, evalDigest, stdlibDigest))
end
