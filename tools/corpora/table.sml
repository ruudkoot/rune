(* CorporaTable: the table of the corpora (corpora.json, beside this file),
   where a corpus is kept, and whether it is there.

   The command bin/rune-corpora (main.sml) and the test runner
   (tests/runner/corpora.sml) both read the table with this file, so that
   what the one makes is what the other looks for. *)
structure CorporaTable =
struct
  exception Table of string

  (* What is fetched: one file, by its SHA-256, or one commit of a git
     repository, whose name is the hash of what it holds. *)
  datatype pin =
      Archive of {file : string, bytes : IntInf.int, sha256 : string}
    | Git of {commit : string}

  type source = {name : string, what : string, url : string, licence : string, pin : pin}

  (* A program of the machine that a build uses: a command that succeeds
     where it is, and how to install it. *)
  type need = {name : string, probe : string, hint : string}

  (* What a build leaves. A file has its size and its SHA-256; a directory has
     the number, the total size and the listing's SHA-256 of the files under
     it whose names end in `suffix` (`measure` in outputs.sml says how). The
     last three are NONE where the build was never run (README.md, Prepared
     sets). *)
  type output = {path : string, what : string, suffix : string option,
                 files : int option, bytes : IntInf.int option, sha256 : string option}

  type set = {name : string, what : string, sources : string list, sets : string list,
              needs : string list, memory : string, disk : IntInf.int, minutes : int,
              recipe : string option, network : string list, build : string list,
              outputs : output list}

  type table = {sources : source list, needs : need list, sets : set list}

  fun fail why = raise Table why

  (* ---- Reading ---- *)

  fun member (name, value, where') =
    case Json.member (name, value) of
      SOME v => v
    | NONE => fail (where' ^ ": no \"" ^ name ^ "\"")

  fun string (name, value, where') =
    case member (name, value, where') of
      Json.String s => s
    | _ => fail (where' ^ ": \"" ^ name ^ "\" is not a string")

  fun optional read (name, value, where') =
    case Json.member (name, value) of
      NONE => NONE
    | SOME Json.Null => NONE
    | SOME _ => SOME (read (name, value, where'))

  fun number (name, value, where') =
    case Json.toIntInf (member (name, value, where')) of
      SOME n => if IntInf.sign n < 0 then fail (where' ^ ": \"" ^ name ^ "\" is negative") else n
    | NONE => fail (where' ^ ": \"" ^ name ^ "\" is not a whole number")

  fun small (name, value, where') =
    IntInf.toInt (number (name, value, where'))
    handle Overflow => fail (where' ^ ": \"" ^ name ^ "\" is too large")

  fun array (name, value, where') =
    case Json.member (name, value) of
      NONE => []
    | SOME (Json.Array vs) => vs
    | SOME _ => fail (where' ^ ": \"" ^ name ^ "\" is not an array")

  fun strings (name, value, where') =
    List.map (fn Json.String s => s | _ => fail (where' ^ ": \"" ^ name ^ "\" holds something other than strings"))
             (array (name, value, where'))

  fun object (name, value) =
    case member (name, value, "the table") of
      Json.Object ms => ms
    | _ => fail ("\"" ^ name ^ "\" is not an object")

  fun hex n s = size s = n andalso CharVector.all (fn c => Char.isDigit c orelse (c >= #"a" andalso c <= #"f")) s

  fun digest (name, value, where') =
    let val s = string (name, value, where')
    in if hex 64 s then s else fail (where' ^ ": \"" ^ name ^ "\" is not a SHA-256 in lower case") end

  (* a name that is one component of a path and needs no quoting *)
  fun plain s =
    s <> "" andalso not (String.isPrefix "." s) andalso not (String.isPrefix "-" s)
    andalso CharVector.all (fn c => Char.isAlphaNum c orelse Char.contains "._+-" c) s

  fun plainPath s = List.all plain (String.fields (fn c => c = #"/") s)

  fun name (n, kind) = if plain n then n else fail (kind ^ " \"" ^ n ^ "\": the name is not one plain word")

  fun source (n, v) : source =
    let
      val at = "the source " ^ name (n, "the source")
      val url = string ("url", v, at)
      val pin =
        case (Json.member ("commit", v), Json.member ("sha256", v)) of
          (SOME (Json.String commit), NONE) =>
            if hex 40 commit then Git {commit = commit} else fail (at ^ ": \"commit\" is not a commit in full")
        | (NONE, SOME _) =>
            Archive {file = name (string ("file", v, at), "the file of " ^ at), bytes = number ("bytes", v, at),
                     sha256 = digest ("sha256", v, at)}
        | _ => fail (at ^ ": it has either a \"commit\" or a \"sha256\"")
    in
      if String.isPrefix "https://" url orelse String.isPrefix "file:///" url then ()
      else fail (at ^ ": its \"url\" is not https");
      {name = n, what = string ("what", v, at), url = url, licence = string ("licence", v, at), pin = pin}
    end

  fun need (n, v) : need =
    let val at = "the need " ^ name (n, "the need")
    in {name = n, probe = string ("probe", v, at), hint = string ("hint", v, at)} end

  fun output at v : output =
    let
      val path = string ("path", v, at)
      val at = at ^ ", output " ^ path
      val suffix = optional string ("suffix", v, at)
      val sha256 = optional digest ("sha256", v, at)
      val bytes = optional number ("bytes", v, at)
      val files = optional small ("files", v, at)
    in
      if plainPath path then () else fail (at ^ ": the path is not a plain one");
      if isSome sha256 = isSome bytes andalso isSome files = (isSome sha256 andalso isSome suffix) then ()
      else fail (at ^ ": \"sha256\" and \"bytes\" go together, with \"files\" where there is a \"suffix\"");
      {path = path, what = string ("what", v, at), suffix = suffix, files = files, bytes = bytes, sha256 = sha256}
    end

  fun size' (name, value, where') =
    let val s = string (name, value, where')
    in
      if size s > 1 andalso CharVector.all Char.isDigit (String.substring (s, 0, size s - 1))
         andalso (String.isSuffix "G" s orelse String.isSuffix "M" s)
      then s
      else fail (where' ^ ": \"" ^ name ^ "\" is not a size such as 3G")
    end

  fun set v : set =
    let
      val n = name (string ("name", v, "a set"), "the set")
      val at = "the set " ^ n
    in
      {name = n, what = string ("what", v, at), sources = strings ("sources", v, at), sets = strings ("sets", v, at),
       needs = strings ("needs", v, at), memory = size' ("memory", v, at), disk = number ("disk", v, at),
       minutes = small ("minutes", v, at), recipe = optional string ("recipe", v, at),
       network = strings ("network", v, at), build = strings ("build", v, at),
       outputs = List.map (output at) (array ("outputs", v, at))}
    end

  (* Every name a set uses is there, a set comes after the sets it needs, and
     no name occurs twice. *)
  fun check (t as {sources, needs, sets} : table) =
    let
      fun once kind names =
        ignore (List.foldl (fn (n, seen) => if List.exists (fn m => m = n) seen then fail (kind ^ " " ^ n ^ " occurs twice")
                                            else n :: seen) [] names)
      fun known kind names (s : set) n =
        if List.exists (fn m => m = n) names then () else fail ("the set " ^ #name s ^ " names " ^ kind ^ " " ^ n ^ ", which is not there (before it)")
      fun go (_, []) = ()
        | go (before', (s : set) :: rest) =
            (List.app (known "the source" (List.map #name sources) s) (#sources s);
             List.app (known "the need" (List.map #name needs) s) (#needs s);
             List.app (known "the set" before' s) (#sets s);
             if null (#outputs s) then fail ("the set " ^ #name s ^ " has no output") else ();
             once ("the output of " ^ #name s) (List.map #path (#outputs s));
             go (#name s :: before', rest))
    in
      once "the source" (List.map #name sources);
      once "the need" (List.map #name needs);
      once "the set" (List.map #name sets);
      go ([], sets);
      t
    end

  fun parse text : table =
    let
      val v = Json.parse text handle JsonPos.JsonError e => fail (JsonPos.formatError e)
    in
      check {sources = List.map source (object ("sources", v)), needs = List.map need (object ("needs", v)),
             sets = List.map set (array ("sets", v, "the table"))}
    end

  fun read file =
    parse (FileIo.readText file)
    handle Table why => fail (file ^ ": " ^ why)
         | IO.Io _ => fail (file ^ ": it cannot be read")

  fun find (t : table) n = List.find (fn s : set => #name s = n) (#sets t)
  fun get t n = case find t n of SOME s => s | NONE => fail ("the table has no set " ^ n)
  fun sourceOf (t : table) n = valOf (List.find (fn s : source => #name s = n) (#sources t))
  fun needOf (t : table) n = valOf (List.find (fn s : need => #name s = n) (#needs t))

  (* whether a build of the set was checked in, so that its checksums are known *)
  fun pinned (s : set) = List.all (fn out : output => isSome (#sha256 out)) (#outputs s)

  (* ---- Keys and receipts ---- *)

  (* What a set is made from: its sources' checksums, the keys of the sets it
     needs and the commands. A build whose key differs from the table's was
     made from other pins. *)
  fun key t (s : set) =
    let
      fun pinOf n =
        case #pin (sourceOf t n) of
          Archive {sha256, ...} => n ^ ":" ^ sha256
        | Git {commit} => n ^ ":" ^ commit
      val list = Json.Array o List.map Json.String
    in
      Hex.encode (Sha256.digestString (Json.encode (Json.Object
        [("set", Json.String (#name s)),
         ("sources", list (List.map pinOf (#sources s))),
         ("sets", list (List.map (key t o get t) (#sets s))),
         ("recipe", case #recipe s of SOME r => Json.String r | NONE => Json.Null),
         ("network", list (#network s)),
         ("build", list (#build s)),
         ("outputs", list (List.map (fn out : output => #path out ^ " " ^ getOpt (#suffix out, "")) (#outputs s)))])))
    end

  type found = {path : string, files : int, bytes : IntInf.int, sha256 : string}

  fun receiptText (k, found : found list) =
    Json.encodeIndented 2 (Json.Object
      [("key", Json.String k),
       ("outputs", Json.Array (List.map (fn {path, files, bytes, sha256} =>
          Json.Object [("path", Json.String path), ("files", Json.int files), ("bytes", Json.intInf bytes),
                       ("sha256", Json.String sha256)]) found))]) ^ "\n"

  fun receiptOf file : (string * found list) option =
    let
      val v = Json.parse (FileIo.readText file)
      fun one v = {path = string ("path", v, file), files = small ("files", v, file), bytes = number ("bytes", v, file),
                   sha256 = digest ("sha256", v, file)}
    in SOME (string ("key", v, file), List.map one (array ("outputs", v, file))) end
    handle IO.Io _ => NONE | JsonPos.JsonError _ => NONE | Table _ => NONE

  (* ---- Where the corpora are ---- *)

  fun env n = case OS.Process.getEnv n of SOME "" => NONE | v => v

  (* the directory of the corpora: RUNE_CORPORA, or ~/.local/rune-corpora *)
  fun prefix () =
    case (env "RUNE_CORPORA", env "HOME") of
      (SOME d, _) => OS.Path.mkAbsolute {path = d, relativeTo = OS.FileSys.getDir ()}
    | (NONE, SOME h) => h ^ "/.local/rune-corpora"
    | (NONE, NONE) => fail "RUNE_CORPORA is not set, and neither is HOME"

  fun directory (prefix, s : set) = prefix ^ "/" ^ #name s
  fun receipt (prefix, s) = directory (prefix, s) ^ "/receipt.json"

  datatype state =
      Ready of string            (* the directory it is in *)
    | Absent of string           (* why it cannot be used *)

  (* Whether a set is there, made from the table's pins and with the table's
     checksums. It reads the receipt that the build wrote and looks whether
     the outputs exist; `bin/rune-corpora verify` reads them. *)
  fun state t (prefix, s : set) =
    let
      val dir = directory (prefix, s)
      fun exists f = OS.FileSys.access (f, []) handle OS.SysErr _ => false
      fun wrong (found : found list) (out : output) =
        case (List.find (fn f => #path f = #path out) found, #sha256 out) of
          (NONE, _) => true
        | (SOME f, SOME sha) => #sha256 f <> sha
        | (SOME _, NONE) => false
    in
      if not (exists dir) then Absent ("the corpus " ^ #name s ^ " is not in " ^ prefix)
      else
        case receiptOf (receipt (prefix, s)) of
          NONE => Absent (dir ^ " has no receipt that can be read")
        | SOME (k, found) =>
            if k <> key t s then Absent (dir ^ " was made from other pins than the table's")
            else if List.exists (wrong found) (#outputs s) then Absent (dir ^ " was made with other checksums than the table's")
            else case List.find (fn out => not (exists (dir ^ "/" ^ #path out))) (#outputs s) of
                   SOME out => Absent (dir ^ "/" ^ #path out ^ " is missing")
                 | NONE => Ready dir
    end

  (* the command that makes a set, as a person types it at the root *)
  fun command (s : set) = "make corpora CORPORA=" ^ #name s
end
