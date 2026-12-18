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
structure ClStore =
struct
  structure S = UnitStore
  structure P = Pickle
  structure O = ClOptions
  structure Lib = ClLibrary

  val magic = "RLC"
  val version = 1

  type usage = string * string

  type head = {
    usages : usage list,
    exports : string,
    level : int,
    prior : string
  }

  (* Entry sections:
     - `iface`: `ClIface` bytes (`"CLI1"`)
     - `parts 0` (`corePart`): `ClCoreText` bytes (span-stripped target-independent `ClCore`)
     - `parts 1` (`metaPart`): optional unit metadata bytes
     - `parts 2` (`codePart`): optional `UnitFile` or linked `.rbc` bytes *)
  type sections = {
    iface : string,
    parts : int -> string,
    count : int
  }

  type entry = (head, sections) S.entry

  val corePart = 0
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
    S.key (hash, ["rlisp", unitName] @ List.map (fn (m, h) => m ^ " " ^ h) sourceHashes)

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
    else
      let
        val relevantUsages =
          if b <> "" andalso prior () = SOME b then
            List.filter (fn (k, _) => not (String.isPrefix "dep " k)) usages
          else usages
      in
        case judge relevantUsages of
          NONE => S.Stands
        | SOME (k, v, now) =>
            S.Refused ("compile read " ^ k ^ " as " ^ v ^ ", which is " ^ now ^ " now")
      end

  fun holds {level : int, current : string -> string} : head -> S.verdict =
    holdsBy {level = level, prior = fn () => NONE, judge = differing (fn (k, _) => current k)}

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

  fun priorStart (setting : string) : string =
    P.hash ("rlisp-prior " ^ setting)

  fun priorNext (p : string, (name : string, k : string, sum : string)) : string =
    P.hash (String.concatWith "\n" [p, name, k, sum])

  fun priorOf (setting : string, units : (string * string * string) list) : string =
    List.foldl (fn (u, p) => priorNext (p, u)) (priorStart setting) units

  (* ---- Store configuration and policy ---- *)

  fun lintLevel () : int =
    Int.min (Pass.lintLevel (), 2)

  fun codeLintLevel () : int =
    let val l = Int.min (Pass.lintLevel (), 2) in
      if l >= 1 andalso not (Option.isSome (RegVerify.level ())) then 0 else l
    end

  fun unitSettingsFor (opts : O.options, exts : Lib.ext_flags) : (string * string) list =
    [("tool", "rlisp"),
     ("identity", Config.identity),
     ("store", Int.toString version),
     ("hash", P.probe ()),
     ("language", Lib.dialectName (#dialect opts)),
     ("exts", Lib.canonicalExtString exts),
     ("libdirs", canonicalLibDirsString opts)]

  fun unitSettings (opts : O.options) : (string * string) list =
    unitSettingsFor (opts, #exts opts)

  fun codeSettingsFor (opts : O.options, exts : Lib.ext_flags, supportDigest : string, evalDigest : string, stdlibDigest : string)
      : (string * string) list =
    unitSettingsFor (opts, exts)
    @ [("unitfile", Int.toString UnitFile.version),
       ("isa", Int.toString (MidPipeline.fingerprint ())),
       ("target", !CompilerSettings.target),
       ("level", Int.toString (!Pass.level)),
       ("fuel", case !Pass.fuel of NONE => "-" | SOME n => Int.toString n),
       ("passes", case !Pass.only of NONE => "-" | SOME ps => String.concatWith "," ps),
       ("intbits", Int.toString (!Target.intBits)),
       ("support", supportDigest),
       ("evalsupport", evalDigest),
       ("stdlib", stdlibDigest)]
    @ MidOptions.settings ()

  fun codeSettings (opts : O.options, supportDigest : string, evalDigest : string, stdlibDigest : string)
      : (string * string) list =
    codeSettingsFor (opts, #exts opts, supportDigest, evalDigest, stdlibDigest)

  fun unitConfigurationFor (opts : O.options, exts : Lib.ext_flags) : string =
    S.configuration (hash, unitSettingsFor (opts, exts))

  fun unitConfiguration (opts : O.options) : string =
    unitConfigurationFor (opts, #exts opts)

  fun codeConfigurationFor (opts : O.options, exts : Lib.ext_flags, supportDigest : string, evalDigest : string, stdlibDigest : string) : string =
    S.configuration (hash, codeSettingsFor (opts, exts, supportDigest, evalDigest, stdlibDigest))

  fun codeConfiguration (opts : O.options, supportDigest : string, evalDigest : string, stdlibDigest : string) : string =
    codeConfigurationFor (opts, #exts opts, supportDigest, evalDigest, stdlibDigest)

  fun storeFor {given : string option, none : bool, root : string} : string option =
    if none then NONE
    else
      case given of
        SOME d => if d = "" then NONE else SOME d
      | NONE =>
          case OS.Process.getEnv "RLISP_STORE" of
            SOME d => if d = "" then NONE else SOME d
          | NONE =>
              let val dir = OS.Path.dir root in
                if dir = "" then SOME ".rlisp"
                else SOME (OS.Path.joinDirFile {dir = dir, file = ".rlisp"})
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

  fun findVerify ({overlay, layers, config, key = k, holds = h}
                  : {overlay : string option, layers : string list, config : string, key : string, holds : head -> S.verdict})
                 : (head, sections) S.found =
    let
      fun checkOne (d : string) : (head, sections) S.found =
        case S.findAt (format, h) {overlay = false} (d, config, k) of
          S.Found (e, sum) => if intact e then S.Found (e, sum) else S.Missed ("a damaged entry in " ^ d)
        | S.FoundBehind (e, sum) => if intact e then S.FoundBehind (e, sum) else S.Missed ("a damaged entry in " ^ d)
        | S.Missed why => S.Missed why
      fun walk ([], why) = S.Missed why
        | walk (d :: ds, why) =
            case checkOne d of
              S.Missed "no entry" => walk (ds, why)
            | res as S.Missed _ => res
            | found => found
      val dirs = (case overlay of SOME d => [d] | NONE => []) @ layers
    in
      walk (dirs, "no entry")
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
