(* rprolog's separate-compilation store over Rune's `UnitStore`
   (docs/plans/language/prolog.md, M15).

   Mirrors `RhcStore` and `RhcStoreConfig` using magic `"RPL"` and version `1`.
   Stores per-unit `{iface, wam, unitCode}` entries keyed by compiler identity,
   language/module/extension flags, unit name, and source hashes, validated by
   dependency usages (`holdsBy`) and rolling preceding-unit digests (`prior`).
   Supports read-only snapshots (`bin/rprolog.layer`), `--layer`, read-write
   overlays (`--store` / `RPROLOG_STORE` / `.rprolog`), integrity guards, and
   `--prune-store`. *)
structure RprologStore =
struct
  structure S = UnitStore
  structure P = Pickle

  val magic = "RPL"
  val version = 1

  type usage = string * string

  type head = {
    usages : usage list,
    exports : string,
    level : int,
    prior : string
  }

  (* Entry sections:
     - `iface`: `RprologIface` bytes
     - `parts 0` (`wamPart`): `WamText` bytes (target-independent WAM-lite unit)
     - `parts 1` (`metaPart`): encoded defined PIs / unit metadata
     - `parts 2` (`codePart`): optional `UnitFile` or linked `.rbc` bytes *)
  type sections = {
    iface : string,
    parts : int -> string,
    count : int
  }

  type entry = (head, sections) S.entry

  val wamPart = 0
  val metaPart = 1
  val codePart = 2

  fun hash (_ : string, text : string) : string = P.hash text

  fun wUsages (w : P.writer, us : usage list) : unit =
    P.list (fn (w, (k, v)) => (P.string (w, k); P.string (w, v))) (w, us)

  fun rUsages (r : P.reader) : usage list =
    P.rlist (fn r => let val k = P.rstring r in (k, P.rstring r) end) r

  val format : (head, sections) S.format = {
    magic = magic,
    version = version,
    hash = hash,
    writeHead = fn (w, {usages, exports, level, prior}) =>
      (wUsages (w, usages); P.string (w, exports); P.int (w, level); P.string (w, prior)),
    readHead = fn r =>
      let
        val us = rUsages r
        val ex = P.rstring r
        val lv = P.rint r
        val pr = P.rstring r
      in
        {usages = us, exports = ex, level = lv, prior = pr}
      end,
    sections = fn {iface, parts, count} => iface :: List.tabulate (count, parts),
    ofSections = fn get => {iface = get 0, parts = fn i => get (i + 1), count = ~1}
  }

  (* ---- Keys, usage validation, and rolling prior digests ---- *)

  fun key (unitName : string, sourceHashes : (string * string) list) : string =
    S.key (hash, ["rprolog", unitName] @ List.map (fn (m, h) => m ^ " " ^ h) sourceHashes)

  fun differing (current : string * string -> string) (usages : usage list)
      : (string * string * string) option =
    case List.find (fn (k, v) => current (k, v) <> v) usages of
      NONE => NONE
    | SOME (k, v) => SOME (k, v, current (k, v))

  fun holdsBy {level = want : int, prior : unit -> string option,
               judge : usage list -> (string * string * string) option}
              ({usages, level = l, prior = b, ...} : head) : S.verdict =
    if l < want then
      S.Refused ("checked at a lower lint level (" ^ Int.toString l ^ ")")
    else if b <> "" andalso prior () = SOME b then
      S.Stands
    else
      case judge usages of
        NONE => S.Stands
      | SOME (k, v, now) =>
          S.Refused ("compile read " ^ k ^ " as " ^ v ^ ", which is " ^ now ^ " now")

  fun holds {level : int, current : string -> string} : head -> S.verdict =
    holdsBy {level = level, prior = fn () => NONE, judge = differing (fn (k, _) => current k)}

  fun priorStart (setting : string) : string =
    P.hash ("rprolog-prior " ^ setting)

  fun priorNext (p : string, (name : string, k : string, sum : string)) : string =
    P.hash (String.concatWith "\n" [p, name, k, sum])

  fun priorOf (setting : string, units : (string * string * string) list) : string =
    List.foldl (fn (u, p) => priorNext (p, u)) (priorStart setting) units

  (* ---- Store configuration and policy ---- *)

  fun lintLevel () : int =
    let val l = Int.min (Pass.lintLevel (), 2) in
      if l >= 1 andalso not (Option.isSome (RegVerify.level ())) then 0 else l
    end

  (* Target-independent front-end/WAM unit configuration so a single
     `bin/rprolog.layer` snapshot serves both `registers` and `stack` targets
     and both `WamInterp` and `-o` builds. *)
  fun unitSettings (opts : RprologOptions.options) : (string * string) list =
    [("tool", "rprolog"),
     ("identity", Config.identity),
     ("store", Int.toString version),
     ("hash", P.probe ()),
     ("strict", if #strictIso opts then "1" else "0"),
     ("modules", RprologOptions.moduleModeString (#moduleMode opts)),
     ("exts", RprologOptions.canonicalExtString opts),
     ("unknown", RprologOptions.unknownModeString (#unknown opts)),
     ("direct", if #enableDirectCalls opts then "1" else "0"),
     ("standalone", if #standalone opts then "1" else "0")]

  (* Back-end bytecode configuration including ISA fingerprint, target, -O level,
     occurs_check mode, support-layer manifest digest, and the settings of
     Mid's optional optimisations that are not their defaults (MidOptions). *)
  fun codeSettings (opts : RprologOptions.options, supportDigest : string) : (string * string) list =
    unitSettings opts
    @ [("unitfile", Int.toString UnitFile.version),
       ("isa", Int.toString (MidPipeline.fingerprint ())),
       ("target", !CompilerSettings.target),
       ("level", Int.toString (!Pass.level)),
       ("passes", case !Pass.only of NONE => "-" | SOME ps => String.concatWith "," ps),
       ("intbits", Int.toString (!Target.intBits)),
       ("occurs", RprologOptions.occursCheckString (#occursCheck opts)),
       ("support", supportDigest)]
    @ MidOptions.settings ()

  fun unitConfiguration (opts : RprologOptions.options) : string =
    S.configuration (hash, unitSettings opts)

  fun codeConfiguration (opts : RprologOptions.options, supportDigest : string) : string =
    S.configuration (hash, codeSettings (opts, supportDigest))

  fun storeFor {given : string option, none : bool, root : string} : string option =
    if none then NONE
    else
      case given of
        SOME d => if d = "" then NONE else SOME d
      | NONE =>
          case OS.Process.getEnv "RPROLOG_STORE" of
            SOME d => if d = "" then NONE else SOME d
          | NONE =>
              let val dir = OS.Path.dir root in
                if dir = "" then SOME ".rprolog"
                else SOME (OS.Path.joinDirFile {dir = dir, file = ".rprolog"})
              end

  (* ---- Integrity-checked lookup, storage, and pruning ---- *)

  exception Damaged of string

  fun partsOf ({parts, ...} : sections) : string list =
    let
      fun go (i, acc) =
        case (SOME (parts i) handle P.Bad _ => NONE) of
          SOME b => go (i + 1, b :: acc)
        | NONE => List.rev acc
    in
      go (0, [])
    end

  fun intact ({sections = {parts, ...}, ...} : entry) : bool =
    let fun go i = (ignore (parts i); go (i + 1)) in
      go 0 handle P.Bad _ => true | S.Damaged => false
    end

  fun fileOf (dir : string, config : string, k : string, h : head) : string =
    let val w = P.writer () in
      #writeHead format (w, h);
      S.join (S.keyDir (dir, config, k), hash ("store", P.contents w))
    end

  fun guarded (dir : string) (found : (head, sections) S.found) : (head, sections) S.found =
    let
      fun guard ({head, sections = {iface, parts, count}} : entry) : entry =
        {head = head,
         sections = {iface = iface,
                     parts = fn i => parts i handle S.Damaged => raise Damaged dir,
                     count = count}}
    in
      case found of
        S.Found (e, sum) => S.Found (guard e, sum)
      | S.FoundBehind (e, sum) => S.FoundBehind (guard e, sum)
      | missed => missed
    end

  fun find ({overlay, layers, config, key = k, holds = h}
            : {overlay : string, layers : string list, config : string, key : string, holds : head -> S.verdict})
           : (head, sections) S.found =
    let
      fun inLayers ([], why) = S.Missed why
        | inLayers (d :: ds, why) =
            case S.find (format, h) (d, config, k) of
              S.Missed _ => inLayers (ds, why)
            | found => guarded d found
      fun held (e : entry, found) =
        if intact e then found
        else
          ((OS.FileSys.remove (fileOf (overlay, config, k, #head e)) handle OS.SysErr _ => ());
           inLayers (layers, "a damaged entry"))
    in
      case S.findAt (format, h) {overlay = true} (overlay, config, k) of
        S.Missed why => inLayers (layers, why)
      | found as S.Found (e, _) => held (e, found)
      | found as S.FoundBehind (e, _) => held (e, found)
    end

  fun findIn ({layers, config, key = k, holds = h}
              : {layers : string list, config : string, key : string, holds : head -> S.verdict})
             : (head, sections) S.found =
    let
      fun inLayers ([], why) = S.Missed why
        | inLayers (d :: ds, why) =
            case S.find (format, h) (d, config, k) of
              S.Missed w => inLayers (ds, if why = "" then w else why)
            | found => guarded d found
    in
      inLayers (layers, "")
    end

  fun store ({dir, settings, config, key = k, entry}
             : {dir : string, settings : (string * string) list, config : string, key : string, entry : entry})
            : string =
    S.store (format, settings) (dir, config, k, entry)

  fun dropOthers (dir : string, identity : string) : int =
    let
      fun aboutOf d =
        let val f = S.aboutFile (dir, d) in
          (let val ins = TextIO.openIn f in TextIO.inputAll ins before TextIO.closeIn ins end)
          handle IO.Io _ => ""
        end
      fun ofIdentity text =
        List.exists (fn l => l = "identity " ^ identity) (String.fields (fn c => c = #"\n") text)
      val configs =
        List.filter (fn d => (OS.FileSys.isDir (S.join (dir, d)) handle OS.SysErr _ => false))
                    (S.listDir dir)
      val others =
        List.filter (fn d => let val a = aboutOf d in a <> "" andalso not (ofIdentity a) end) configs
      fun drop d =
        let val files = List.map #1 (S.filesUnder (S.join (dir, d), [])) in
          List.app (fn f => OS.FileSys.remove f handle OS.SysErr _ => ()) files;
          S.prune (dir, files)
        end
    in
      List.app drop others;
      List.length others
    end
end
