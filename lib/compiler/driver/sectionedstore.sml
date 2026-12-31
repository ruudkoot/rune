(* Parameterized sectioned store over `UnitStore` and `MidPipeline`
   shared by multi-language front ends (`rhc`, `rprolog`, `rscheme`, `rlisp`).

   Eliminates cache-drift bugs `B19`-`B23`:
   - `B19`: `codeSettings` delegates to `MidPipeline.codeSettings ()` (includes `Pass.fuel`).
   - `B20`: `holdsBy` inspects all non-`"dep "` usages even when `prior` matches.
   - `B21`: front-end `lintLevel ()` is decoupled from `RegVerify.level ()`,
            while `codeLintLevel ()` delegates to `MidPipeline.codeLintLevel ()`.
   - `B22`: `storeFor` normalizes `SOME ""` to `NONE`.
   - `B23`: provides `findVerify` for `--verify-store` validation.

   Area: Compiler and languages *)
signature SECTIONED_STORE_SPEC =
sig
  (* 3-byte magic identifying the store entry format (e.g. `"RHE"`, `"RPL"`). *)
  val magic : string

  (* Entry format version number. *)
  val version : int

  (* Tool name prefix used in keys, `baseSettings`, and `priorStart`. *)
  val tool : string

  (* Default local store directory name (e.g. `".rhc"`, `".rprolog"`). *)
  val storeDirName : string

  (* Environment variable overriding the default store directory (e.g. `"RHC_STORE"`). *)
  val envVar : string
end

signature SECTIONED_STORE =
sig
  val magic : string
  val version : int
  val tool : string
  val storeDirName : string
  val envVar : string

  (* Recorded dependency or file usage `(key, digest)`. *)
  type usage = string * string

  (* Entry header validated before reading section payloads. *)
  type head = {
    usages : usage list,
    exports : string,
    level : int,
    prior : string
  }

  (* Entry payload sections: `iface` bytes plus indexed `parts`. *)
  type sections = {
    iface : string,
    parts : int -> string,
    count : int
  }

  (* Store entry alias. *)
  type entry = (head, sections) UnitStore.entry

  (* Raised when a read-only layer entry fails integrity verification. *)
  exception Damaged of string

  (* `hash (site, text)` hashes `text` with `Pickle.hash`. *)
  val hash : string * string -> string

  (* `UnitStore.format` descriptor for sectioned entries. *)
  val format : (head, sections) UnitStore.format

  (* `key (unitName, members)` derives a deterministic store key for `unitName`
     and `members` `(name, hash)` pairs. *)
  val key : string * (string * string) list -> string

  (* `differing current usages` finds the first `(k, v)` in `usages` where
     `current (k, v) <> v`, returning `SOME (k, v, now)`. *)
  val differing : (string * string -> string) -> usage list -> (string * string * string) option

  (* `holdsBy {level, prior, judge} head` validates `head`: refuses entries at
     lower lint level, skips `"dep "` usages only when `prior` matches, and
     validates all remaining usages with `judge` (`B20`). *)
  val holdsBy : {
    level : int,
    prior : unit -> string option,
    judge : usage list -> (string * string * string) option
  } -> head -> UnitStore.verdict

  (* `holds {level, current}` validates all usages via `current`. *)
  val holds : {level : int, current : string -> string} -> head -> UnitStore.verdict

  (* `priorStart setting` returns the initial rolling `prior` digest for `setting`. *)
  val priorStart : string -> string

  (* `priorNext (prev, (name, key, sum))` advances the rolling `prior` digest. *)
  val priorNext : string * (string * string * string) -> string

  (* `priorOf (setting, units)` computes the rolling `prior` digest across `units`. *)
  val priorOf : string * (string * string * string) list -> string

  (* `lintLevel ()` returns the front-end lint level capped at `2` (`B21`). *)
  val lintLevel : unit -> int

  (* `codeLintLevel ()` returns `MidPipeline.codeLintLevel ()` (`B21`). *)
  val codeLintLevel : unit -> int

  (* `baseSettings ()` returns common `("tool", ...)` / `("identity", ...)` /
     `("store", ...)` / `("hash", ...)` settings. *)
  val baseSettings : unit -> (string * string) list

  (* `codeSettings unitSettings` appends `MidPipeline.codeSettings ()` (`B19`). *)
  val codeSettings : (string * string) list -> (string * string) list

  (* `configuration settings` hashes `settings` into a configuration directory id. *)
  val configuration : (string * string) list -> string

  (* `codeConfiguration unitSettings` hashes `codeSettings unitSettings`. *)
  val codeConfiguration : (string * string) list -> string

  (* `storeFor {given, none, root}` resolves the writable overlay directory,
     normalizing `SOME ""` to `NONE` (`B22`). *)
  val storeFor : {given : string option, none : bool, root : string} -> string option

  (* `partsOf secs` materializes all indexed `parts` of `secs` in order. *)
  val partsOf : sections -> string list

  (* `intact entry` checks all section hashes of `entry`. *)
  val intact : entry -> bool

  (* `fileOf (dir, config, k, h)` returns the entry file path for `h`. *)
  val fileOf : string * string * string * head -> string

  (* `find spec` looks up an entry in `overlay` (with integrity check and
     touch) then read-only `layers`. *)
  val find : {
    overlay : string,
    layers : string list,
    config : string,
    key : string,
    holds : head -> UnitStore.verdict
  } -> (head, sections) UnitStore.found

  (* `findIn spec` looks up an entry across read-only `layers`. *)
  val findIn : {
    layers : string list,
    config : string,
    key : string,
    holds : head -> UnitStore.verdict
  } -> (head, sections) UnitStore.found

  (* `findVerify spec` looks up an entry across `overlay` and `layers` without
     modifying timestamps or removing damaged entries (`B23`). *)
  val findVerify : {
    overlay : string option,
    layers : string list,
    config : string,
    key : string,
    holds : head -> UnitStore.verdict
  } -> (head, sections) UnitStore.found

  (* `lookupIn spec` dispatches between `find` (when `storeDir` is `SOME`) and
     `findIn` (when `storeDir` is `NONE`). *)
  val lookupIn : {
    storeDir : string option,
    readLayers : string list,
    config : string,
    key : string,
    holds : head -> UnitStore.verdict
  } -> (head, sections) UnitStore.found

  (* `lookupInVerify spec` runs `findVerify` when any overlay or layer exists. *)
  val lookupInVerify : {
    storeDir : string option,
    readLayers : string list,
    config : string,
    key : string,
    holds : head -> UnitStore.verdict
  } -> (head, sections) UnitStore.found

  (* `lookupLink spec` fetches cached linked bytecode bytes (section `0`) for `key`. *)
  val lookupLink : {
    storeDir : string option,
    readLayers : string list,
    config : string,
    key : string,
    lintLevel : int,
    verify : bool,
    onVerifyError : string -> exn
  } -> string option

  (* `storeLink spec` writes linked bytecode bytes to `storeDir` when `SOME`. *)
  val storeLink : {
    storeDir : string option,
    settings : (string * string) list,
    config : string,
    key : string,
    lintLevel : int,
    bytes : string
  } -> unit

  (* `store spec` writes a sectioned entry into `dir` and returns its entry hash. *)
  val store : {
    dir : string,
    settings : (string * string) list,
    config : string,
    key : string,
    entry : entry
  } -> string

  (* `dropOthers (dir, identity)` drops configuration directories in `dir`
     belonging to other identities. *)
  val dropOthers : string * string -> int
end

(* Implements: SECTIONED_STORE *)
functor SectionedStoreFn (Spec : SECTIONED_STORE_SPEC) : SECTIONED_STORE =
struct
  structure S = UnitStore
  structure P = Pickle

  val magic = Spec.magic
  val version = Spec.version
  val tool = Spec.tool
  val storeDirName = Spec.storeDirName
  val envVar = Spec.envVar

  type usage = string * string

  type head = {
    usages : usage list,
    exports : string,
    level : int,
    prior : string
  }

  type sections = {
    iface : string,
    parts : int -> string,
    count : int
  }

  type entry = (head, sections) S.entry

  exception Damaged of string

  fun hash (_ : string, text : string) : string = P.hash text

  fun wUsages (w : P.writer, us : usage list) : unit =
    P.list (fn (w, (k, v)) => (P.string (w, k); P.string (w, v))) (w, us)

  fun rUsages (r : P.reader) : usage list =
    P.rlist (fn r => let val k = P.rstring r in (k, P.rstring r) end) r

  (* its parts in order: as many as it says where it was made here, and of
     one that was read, whose count is ~1, as many as there are *)
  fun partsOf ({parts, count, ...} : sections) : string list =
    if count >= 0 then List.tabulate (count, parts)
    else
      let
        fun go (i, acc) =
          case (SOME (parts i) handle P.Bad _ => NONE) of
            SOME b => go (i + 1, b :: acc)
          | NONE => List.rev acc
      in
        go (0, [])
      end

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
    sections = fn (s as {iface, ...}) => iface :: partsOf s,
    ofSections = fn get => {iface = get 0, parts = fn i => get (i + 1), count = ~1}
  }

  fun key (unitName : string, members : (string * string) list) : string =
    S.key (hash, [tool, unitName] @ List.map (fn (m, h) => m ^ " " ^ h) members)

  fun differing (current : string * string -> string) (usages : usage list)
      : (string * string * string) option =
    case List.find (fn (k, v) => current (k, v) <> v) usages of
      NONE => NONE
    | SOME (k, v) => SOME (k, v, current (k, v))

  (* B20: when `prior` matches, only `"dep "` usages are skipped; all other
     usages (`"inc "`, `"haslib "`, scopes, etc.) remain checked by `judge`. *)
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

  fun priorStart (setting : string) : string =
    P.hash (tool ^ "-prior " ^ setting)

  fun priorNext (p : string, (name : string, k : string, sum : string)) : string =
    P.hash (String.concatWith "\n" [p, name, k, sum])

  fun priorOf (setting : string, units : (string * string * string) list) : string =
    List.foldl (fn (u, p) => priorNext (p, u)) (priorStart setting) units

  (* B21: front-end lint level is decoupled from `RegVerify.level ()`. *)
  fun lintLevel () : int = Int.min (Pass.lintLevel (), 2)

  fun codeLintLevel () : int = MidPipeline.codeLintLevel ()

  fun baseSettings () : (string * string) list =
    [("tool", tool),
     ("identity", Config.identity),
     ("store", Int.toString version),
     ("hash", P.probe ())]

  (* B19: includes `MidPipeline.codeSettings ()` with `Pass.fuel`. *)
  fun codeSettings (unitSettings : (string * string) list) : (string * string) list =
    unitSettings @ MidPipeline.codeSettings ()

  fun configuration (settings : (string * string) list) : string =
    S.configuration (hash, settings)

  fun codeConfiguration (unitSettings : (string * string) list) : string =
    configuration (codeSettings unitSettings)

  (* B22: normalize `SOME ""` to `NONE` for both `given` and `envVar`. *)
  fun storeFor {given : string option, none : bool, root : string} : string option =
    if none then NONE
    else
      case given of
        SOME "" => NONE
      | SOME d => SOME d
      | NONE =>
          case OS.Process.getEnv envVar of
            SOME "" => NONE
          | SOME d => SOME d
          | NONE =>
              let val dir = OS.Path.dir root in
                if dir = "" then SOME storeDirName
                else SOME (OS.Path.joinDirFile {dir = dir, file = storeDirName})
              end

  fun intact ({sections, ...} : entry) : bool =
    (ignore (partsOf sections); true) handle S.Damaged => false | Damaged _ => false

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

  (* B23: shared verification lookup across overlay and read-only layers. *)
  fun findVerify ({overlay, layers, config, key = k, holds = h}
                  : {overlay : string option, layers : string list, config : string, key : string, holds : head -> S.verdict})
                 : (head, sections) S.found =
    let
      (* the first that holds, as find has it, but no further than one that
         is damaged; where none holds, why the first there is does not *)
      fun walk ([], why) = S.Missed why
        | walk (d :: ds, why) =
            let fun whole (e, found) = if intact e then found else S.Missed ("a damaged entry in " ^ d)
            in
              case S.findAt (format, h) {overlay = false} (d, config, k) of
                S.Missed w => walk (ds, if why = "no entry" then w else why)
              | found as S.Found (e, _) => whole (e, found)
              | found as S.FoundBehind (e, _) => whole (e, found)
            end
      val dirs = (case overlay of SOME d => [d] | NONE => []) @ layers
    in
      walk (dirs, "no entry")
    end

  fun lookupIn {storeDir, readLayers, config, key = k, holds = h} =
    case storeDir of
      SOME dir => find {overlay = dir, layers = readLayers, config = config, key = k, holds = h}
    | NONE =>
        if null readLayers then S.Missed ""
        else findIn {layers = readLayers, config = config, key = k, holds = h}

  fun lookupInVerify {storeDir, readLayers, config, key = k, holds = h} =
    if Option.isSome storeDir orelse not (null readLayers) then
      findVerify {overlay = storeDir, layers = readLayers, config = config, key = k, holds = h}
    else
      S.Missed ""

  fun lookupLink {storeDir, readLayers, config, key = k, lintLevel = lvl, verify, onVerifyError} : string option =
    if k = "" then NONE
    else
      let
        val holdsFn = holds {level = lvl, current = fn _ => "?"}
        val found =
          if verify then lookupInVerify {storeDir = storeDir, readLayers = readLayers, config = config, key = k, holds = holdsFn}
          else lookupIn {storeDir = storeDir, readLayers = readLayers, config = config, key = k, holds = holdsFn}
      in
        case found of
          S.Found ({sections, ...}, _) => SOME (#parts sections 0)
        | S.FoundBehind ({sections, ...}, _) => SOME (#parts sections 0)
        | S.Missed why =>
            if verify andalso why <> "" andalso why <> "no entry" then
              raise (onVerifyError why)
            else NONE
      end

  fun storeLink {storeDir, settings, config, key = k, lintLevel = lvl, bytes} : unit =
    case storeDir of
      SOME dir =>
        ignore (S.store (format, settings)
                  (dir, config, k,
                   {head = {usages = [], exports = P.hash bytes, level = lvl, prior = ""},
                    sections = {iface = "", parts = fn _ => bytes, count = 1}}))
    | NONE => ()

  fun store ({dir, settings, config, key = k, entry}
             : {dir : string, settings : (string * string) list, config : string, key : string, entry : entry})
            : string =
    S.store (format, settings) (dir, config, k, entry)

  fun dropOthers (dir : string, identity : string) : int =
    S.dropOthers (dir, identity)
end
