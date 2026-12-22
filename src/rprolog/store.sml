(* rprolog's separate-compilation store over `SectionedStoreFn`
   (docs/plans/language/prolog.md, M15).

   Mirrors `RhcStore` using magic `"RPL"` and version `3`.
   Stores per-unit `{iface, wam, meta, unitCode}` entries keyed by compiler
   identity, language/module/extension flags, unit name, and source hashes,
   validated by dependency usages (`holdsBy`) and rolling preceding-unit
   digests (`prior`).
   Supports read-only snapshots (`bin/rprolog.layer`), `--layer`, read-write
   overlays (`--store` / `RPROLOG_STORE` / `.rprolog`), integrity guards, and
   `--prune-store`. *)
structure RprologStoreBase = SectionedStoreFn (
  struct
    val magic = "RPL"
    val version = 3
    val tool = "rprolog"
    val storeDirName = ".rprolog"
    val envVar = "RPROLOG_STORE"
  end)

structure RprologStore =
struct
  structure B = RprologStoreBase

  val magic = B.magic
  val version = B.version
  val tool = B.tool
  val storeDirName = B.storeDirName
  val envVar = B.envVar

  type usage = B.usage
  type head = B.head
  type sections = B.sections
  type entry = B.entry

  exception Damaged = B.Damaged

  val wamPart = 0
  val metaPart = 1
  val codePart = 2

  val hash = B.hash
  val format = B.format
  val key = B.key
  val differing = B.differing
  val holdsBy = B.holdsBy
  val holds = B.holds
  val priorStart = B.priorStart
  val priorNext = B.priorNext
  val priorOf = B.priorOf
  val lintLevel = B.lintLevel
  val codeLintLevel = B.codeLintLevel
  val baseSettings = B.baseSettings
  val configuration = B.configuration
  val storeFor = B.storeFor
  val partsOf = B.partsOf
  val intact = B.intact
  val fileOf = B.fileOf
  val find = B.find
  val findIn = B.findIn
  val findVerify = B.findVerify
  val lookupIn = B.lookupIn
  val lookupInVerify = B.lookupInVerify
  val lookupLink = B.lookupLink
  val storeLink = B.storeLink
  val store = B.store
  val dropOthers = B.dropOthers

  (* Target-independent front-end/WAM unit configuration so a single
     `bin/rprolog.layer` snapshot serves both `registers` and `stack` targets
     and both `WamInterp` and `-o` builds. *)
  fun unitSettings (opts : RprologOptions.options) : (string * string) list =
    baseSettings ()
    @ [("strict", if #strictIso opts then "1" else "0"),
       ("modules", RprologOptions.moduleModeString (#moduleMode opts)),
       ("exts", RprologOptions.canonicalExtString opts),
       ("unknown", RprologOptions.unknownModeString (#unknown opts)),
       ("direct", if #enableDirectCalls opts then "1" else "0"),
       ("standalone", if #standalone opts then "1" else "0")]

  (* Back-end bytecode configuration including ISA fingerprint, target, -O level,
     occurs_check mode, support-layer manifest digest, and MidOptions/fuel (`B19`). *)
  fun codeSettings (opts : RprologOptions.options, supportDigest : string) : (string * string) list =
    B.codeSettings
      (unitSettings opts
       @ [("occurs", RprologOptions.occursCheckString (#occursCheck opts)),
          ("support", supportDigest)])

  fun unitConfiguration (opts : RprologOptions.options) : string =
    configuration (unitSettings opts)

  fun codeConfiguration (opts : RprologOptions.options, supportDigest : string) : string =
    configuration (codeSettings (opts, supportDigest))

  fun codeSettingsWithStdlib
      (opts : RprologOptions.options, supportDigest : string, stdlibDigest : string) : (string * string) list =
    B.codeSettings
      (unitSettings opts
       @ [("occurs", RprologOptions.occursCheckString (#occursCheck opts)),
          ("support", supportDigest),
          ("stdlib", stdlibDigest)])

  fun codeConfigurationWithStdlib
      (opts : RprologOptions.options, supportDigest : string, stdlibDigest : string) : string =
    configuration (codeSettingsWithStdlib (opts, supportDigest, stdlibDigest))
end
