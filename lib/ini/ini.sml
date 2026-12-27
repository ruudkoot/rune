(* High-level multi-dialect INI data model, lookups, interpolation, typed
   getters, Pretty layout, Json bridge, diff/merge, and atomic persistence
   (docs/plans/lib/ini.md, M4/M5). *)

(* Implements: INI *)
structure Ini :> INI =
struct
  datatype section_key =
      Root
    | Section of {name : string, subsection : string option}

  type entry = {
    key : string,
    arrayKey : IniStream.array_key option,
    value : string option,
    rawValue : string option
  }

  type section = {
    header : section_key,
    entries : entry list
  }

  datatype json_multi_policy =
      JsonLastValue
    | JsonArrayOnMulti
    | JsonAlwaysArray

  datatype role =
      SectionRole
    | SubsectionRole
    | KeyRole
    | DelimiterRole
    | ValueRole
    | CommentRole
    | PunctRole

  datatype diff_entry =
      AddedSection of section_key
    | RemovedSection of section_key
    | AddedKey of section_key * string * string list
    | RemovedKey of section_key * string * string list
    | ChangedKey of section_key * string * string list * string list

  type document = {
    cfg : IniConfig.config,
    sections : section list
  }

  fun err (cat, code, msg, sp) =
    raise IniPos.IniError {
      category = cat,
      code = code,
      message = msg,
      span = sp,
      context = NONE
    }

  fun sec name = Section {name = name, subsection = NONE}
  fun subsec (name, sub) = Section {name = name, subsection = SOME sub}

  fun normSecKey (cfg : IniConfig.config, s : section_key) : section_key =
    case s of
      Root => Root
    | Section {name, subsection} =>
        Section {
          name = IniInput.normalizeCase (IniConfig.sectionCaseOf cfg, name),
          subsection = Option.map (fn sub => IniInput.normalizeCase (IniConfig.subsectionCaseOf cfg, sub)) subsection
        }

  fun normKey (cfg : IniConfig.config, k : string) : string =
    IniInput.normalizeCase (IniConfig.keyCaseOf cfg, k)

  fun sameSec (cfg, a, b) = normSecKey (cfg, a) = normSecKey (cfg, b)

  (* Injective canonical string encodings for O(1) StringTable indexing. *)
  fun canonSecStr (cfg : IniConfig.config, s : section_key) : string =
    case normSecKey (cfg, s) of
      Root => "R"
    | Section {name, subsection = NONE} => "S:" ^ name
    | Section {name, subsection = SOME sub} =>
        "U:" ^ Int.toString (String.size name) ^ ":" ^ name ^ ":" ^ sub

  fun canonEntryKeyStr (cfg : IniConfig.config, k : string, ak : IniStream.array_key option) : string =
    let val nk = normKey (cfg, k)
    in
      case ak of
        NONE => "N:" ^ nk
      | SOME IniStream.ArrayPush => "P:" ^ nk
      | SOME (IniStream.ArrayAssoc sub) =>
          "A:" ^ Int.toString (String.size nk) ^ ":" ^ nk ^ ":" ^ sub
    end

  fun sectionLabel (s : section_key) : string =
    case s of
      Root => ""
    | Section {name, subsection = NONE} => name
    | Section {name, subsection = SOME sub} => name ^ "." ^ sub

  fun empty (cfg : IniConfig.config) : document = {cfg = cfg, sections = []}
  fun configOf (d : document) = #cfg d

  (* ---- Document construction from streaming events (O(N) amortized) ---- *)

  type sec_acc = {
    header : section_key,
    active : bool ref,
    entriesRev : (int * string * entry) list ref,
    seq : int ref,
    seenKeys : unit StringTable.table,
    latestSeq : int StringTable.table,
    resetSeq : int StringTable.table
  }

  fun newSecAcc (hdr : section_key) : sec_acc = {
    header = hdr,
    active = ref true,
    entriesRev = ref [],
    seq = ref 0,
    seenKeys = StringTable.new 8,
    latestSeq = StringTable.new 8,
    resetSeq = StringTable.new 8
  }

  fun pushEntryAcc (cfg : IniConfig.config, acc : sec_acc, sp : IniPos.span, ent : entry) : unit =
    case IniConfig.keyDupPolicyOf cfg of
      IniConfig.KeepAll =>
        #entriesRev acc := (0, "", ent) :: !(#entriesRev acc)
    | IniConfig.KeepFirst =>
        let val ek = canonEntryKeyStr (cfg, #key ent, #arrayKey ent)
        in
          if StringTable.member (#seenKeys acc, ek) then ()
          else (StringTable.insert (#seenKeys acc, ek, ());
                #entriesRev acc := (0, ek, ent) :: !(#entriesRev acc))
        end
    | IniConfig.ErrorDuplicateKey =>
        let val ek = canonEntryKeyStr (cfg, #key ent, #arrayKey ent)
        in
          if StringTable.member (#seenKeys acc, ek) then
            err (IniPos.DuplicateKey, "D002", "duplicate key '" ^ #key ent ^ "'", sp)
          else (StringTable.insert (#seenKeys acc, ek, ());
                #entriesRev acc := (0, ek, ent) :: !(#entriesRev acc))
        end
    | IniConfig.KeepLast =>
        let
          val ek = canonEntryKeyStr (cfg, #key ent, #arrayKey ent)
          val id = !(#seq acc) + 1
        in
          #seq acc := id;
          StringTable.insert (#latestSeq acc, ek, id);
          #entriesRev acc := (id, ek, ent) :: !(#entriesRev acc)
        end
    | IniConfig.SystemdResetOnEmpty =>
        let
          val ek = canonEntryKeyStr (cfg, #key ent, #arrayKey ent)
          val id = !(#seq acc) + 1
        in
          #seq acc := id;
          case #value ent of
            SOME "" => StringTable.insert (#resetSeq acc, ek, id)
          | _ => #entriesRev acc := (id, ek, ent) :: !(#entriesRev acc)
        end

  fun finalizeSecAcc (cfg : IniConfig.config, acc : sec_acc) : section =
    let
      val rawRev = !(#entriesRev acc)
      val kept =
        case IniConfig.keyDupPolicyOf cfg of
          IniConfig.KeepLast =>
            List.foldl (fn ((id, ek, e), out) =>
              case StringTable.find (#latestSeq acc, ek) of
                SOME latest => if id = latest then e :: out else out
              | NONE => out) [] rawRev
        | IniConfig.SystemdResetOnEmpty =>
            List.foldl (fn ((id, ek, e), out) =>
              let val cut = Option.getOpt (StringTable.find (#resetSeq acc, ek), ~1)
              in if id > cut then e :: out else out end) [] rawRev
        | _ =>
            List.foldl (fn ((_, _, e), out) => e :: out) [] rawRev
    in
      {header = #header acc, entries = kept}
    end

  fun parseReader (cfg : IniConfig.config, r : IniStream.reader) : document =
    let
      val secTable : sec_acc StringTable.table = StringTable.new 16
      val secOrderRev : sec_acc list ref = ref []

      fun getOrCreateRoot () : sec_acc =
        let val rk = canonSecStr (cfg, Root)
        in
          case StringTable.find (secTable, rk) of
            SOME acc => acc
          | NONE =>
              let val acc = newSecAcc Root
              in
                StringTable.insert (secTable, rk, acc);
                secOrderRev := acc :: !secOrderRev;
                acc
              end
        end

      fun step (ev, sp, (curAccOpt : sec_acc option, ignoreCur : bool)) =
        case ev of
          IniStream.StartDocument _ => (curAccOpt, ignoreCur)
        | IniStream.EndDocument => (curAccOpt, ignoreCur)
        | IniStream.Comment _ => (curAccOpt, ignoreCur)
        | IniStream.BlankLine => (curAccOpt, ignoreCur)
        | IniStream.SectionHeader {name, subsection, ...} =>
            let
              val sk = Section {name = name, subsection = subsection}
              val ck = canonSecStr (cfg, sk)
            in
              case StringTable.find (secTable, ck) of
                NONE =>
                  let val acc = newSecAcc sk
                  in
                    StringTable.insert (secTable, ck, acc);
                    secOrderRev := acc :: !secOrderRev;
                    (SOME acc, false)
                  end
              | SOME existing =>
                  (case IniConfig.sectionDupPolicyOf cfg of
                     IniConfig.MergeSections => (SOME existing, false)
                   | IniConfig.ErrorDuplicateSection =>
                       err (IniPos.DuplicateSection, "D001",
                            "duplicate section '" ^ sectionLabel sk ^ "'", sp)
                   | IniConfig.KeepLastSection =>
                       let
                         val () = #active existing := false
                         val acc = newSecAcc sk
                       in
                         StringTable.insert (secTable, ck, acc);
                         secOrderRev := acc :: !secOrderRev;
                         (SOME acc, false)
                       end
                   | IniConfig.KeepFirstSection =>
                       (SOME existing, true))
            end
        | IniStream.Entry {key, arrayKey, value, rawValue, ...} =>
            if ignoreCur then (curAccOpt, true)
            else
              let
                val ent : entry = {key = key, arrayKey = arrayKey, value = value, rawValue = rawValue}
                val acc =
                  case curAccOpt of
                    SOME a => a
                  | NONE => getOrCreateRoot ()
                val () = pushEntryAcc (cfg, acc, sp, ent)
              in
                (SOME acc, false)
              end

      val _ = IniStream.fold step (NONE, false) r
      val finalSecs =
        List.foldl (fn (acc, out) =>
          if !(#active acc) then finalizeSecAcc (cfg, acc) :: out else out) [] (!secOrderRev)
    in
      {cfg = cfg, sections = finalSecs}
    end

  fun parseWith (cfg : IniConfig.config) (s : string) : document =
    parseReader (cfg, IniStream.fromString cfg s)

  fun parse (s : string) : document =
    parseWith IniConfig.default s

  fun parseBytes (cfg : IniConfig.config) (bytes : Word8Vector.vector) : document =
    parseReader (cfg, IniStream.fromBytes cfg bytes)

  fun parseFile (cfg : IniConfig.config) (path : string) : document =
    let
      val cfg' =
        case IniConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => IniConfig.withSourceName (SOME path) cfg
    in
      parseBytes cfg' (IniInput.readFileBytesBounded (#maxInputBytes (IniConfig.limitsOf cfg'), path))
    end

  (* ---- Inspection & lookup ---- *)

  fun sections (d : document) : section_key list =
    List.map #header (#sections d)

  fun toList (d : document) : section list = #sections d

  fun findSection (d : document, s : section_key) : section option =
    List.find (fn sec => sameSec (#cfg d, #header sec, s)) (#sections d)

  fun hasSection (d : document, s : section_key) : bool =
    Option.isSome (findSection (d, s))

  fun entries (d : document, s : section_key) : entry list =
    case findSection (d, s) of
      SOME sec => #entries sec
    | NONE => []

  fun keys (d : document, s : section_key) : string list =
    let
      val cfg = #cfg d
      val es = entries (d, s)
      val seen : unit StringTable.table = StringTable.new 16
      fun collect ([], acc) = List.rev acc
        | collect (e :: rest, acc) =
            let val nk = normKey (cfg, #key e)
            in
              if StringTable.member (seen, nk) then collect (rest, acc)
              else (StringTable.insert (seen, nk, ()); collect (rest, #key e :: acc))
            end
    in
      collect (es, [])
    end

  fun lookupDirectEntriesInSec (cfg : IniConfig.config, sec : section, k : string) : entry list =
    let val nk = normKey (cfg, k)
    in List.filter (fn e => normKey (cfg, #key e) = nk) (#entries sec) end

  fun defaultSectionKey (cfg : IniConfig.config) : section_key option =
    Option.map sec (IniConfig.defaultSectionOf cfg)

  fun lookupRawLast (d : document, s : section_key, k : string) : entry option =
    let
      fun lastOf [] = NONE
        | lastOf [x] = SOME x
        | lastOf (_ :: xs) = lastOf xs
    in
      case findSection (d, s) of
        NONE => NONE
      | SOME secRec =>
          (case lastOf (lookupDirectEntriesInSec (#cfg d, secRec, k)) of
             SOME e => SOME e
           | NONE =>
               (case defaultSectionKey (#cfg d) of
                  SOME defSec =>
                    if sameSec (#cfg d, s, defSec) then NONE
                    else
                      (case findSection (d, defSec) of
                         SOME defRec => lastOf (lookupDirectEntriesInSec (#cfg d, defRec, k))
                       | NONE => NONE)
                | NONE => NONE))
    end

  fun hasKey (d : document, s : section_key, k : string) : bool =
    Option.isSome (lookupRawLast (d, s, k))

  fun getRaw (d : document, s : section_key, k : string) : string option option =
    Option.map #value (lookupRawLast (d, s, k))

  fun makeLookup (d : document, activeSec : section_key) : IniInterp.lookup =
    fn (secOpt, k) =>
      let
        val targetSec =
          case secOpt of
            NONE => activeSec
          | SOME name => sec name
      in
        case lookupRawLast (d, targetSec, k) of
          SOME e => #value e
        | NONE => NONE
      end

  fun expandIfNeeded (d : document, s : section_key, k : string, v : string) : string =
    let
      val cfg = #cfg d
    in
      case IniConfig.interpolationOf cfg of
        IniConfig.NoInterpolation => v
      | _ =>
          let
            val opts = IniInterp.optionsFromConfig cfg
          in
            IniInterp.expand opts (makeLookup (d, s)) {
              section = sectionLabel s,
              key = k,
              raw = v
            }
          end
    end

  fun get (d : document, s : section_key, k : string) : string option =
    case lookupRawLast (d, s, k) of
      NONE => NONE
    | SOME e =>
        (case #value e of
           NONE => NONE
         | SOME v => SOME (expandIfNeeded (d, s, #key e, v)))

  fun getAll (d : document, s : section_key, k : string) : string list =
    case findSection (d, s) of
      NONE => []
    | SOME secRec =>
        let
          val direct = lookupDirectEntriesInSec (#cfg d, secRec, k)
          val chosen =
            if not (List.null direct) then direct
            else
              case defaultSectionKey (#cfg d) of
                SOME defSec =>
                  if sameSec (#cfg d, s, defSec) then []
                  else
                    (case findSection (d, defSec) of
                       SOME defRec => lookupDirectEntriesInSec (#cfg d, defRec, k)
                     | NONE => [])
              | NONE => []
        in
          List.mapPartial (fn e =>
            case #value e of
              NONE => NONE
            | SOME v => SOME (expandIfNeeded (d, s, #key e, v))) chosen
        end

  fun getOr (d, s, k, fallback) =
    case get (d, s, k) of
      SOME v => v
    | NONE => fallback

  fun resolveWith (opts : IniInterp.options) (d : document) : document =
    let
      fun resolveSec (s : section) : section =
        let
          val hdr = #header s
          val lkp = makeLookup (d, hdr)
          fun resolveEnt (e : entry) : entry =
            case #value e of
              NONE => e
            | SOME v =>
                let
                  val expanded = IniInterp.expand opts lkp {
                    section = sectionLabel hdr,
                    key = #key e,
                    raw = v
                  }
                in
                  {key = #key e, arrayKey = #arrayKey e, value = SOME expanded, rawValue = SOME expanded}
                end
        in
          {header = hdr, entries = List.map resolveEnt (#entries s)}
        end
    in
      {
        cfg = IniConfig.withInterpolation IniConfig.NoInterpolation (#cfg d),
        sections = List.map resolveSec (#sections d)
      }
    end

  (* ---- Typed value getters ---- *)

  fun typeErr (k, msg) =
    err (IniPos.TypeMismatch, "T001", "key '" ^ k ^ "': " ^ msg, IniPos.emptySpan)

  fun getBool (d : document, s : section_key, k : string) : bool option =
    case get (d, s, k) of
      NONE => NONE
    | SOME raw =>
        let
          val dial = IniConfig.dialectOf (#cfg d)
          val v = IniLexer.trimHspace raw
        in
          if dial = IniConfig.Freedesktop then
            if v = "true" then SOME true
            else if v = "false" then SOME false
            else typeErr (k, "expected Freedesktop boolean 'true' or 'false', got '" ^ v ^ "'")
          else
            let val lo = Ascii.toLower v
            in
              case lo of
                "true" => SOME true
              | "yes" => SOME true
              | "on" => SOME true
              | "1" => SOME true
              | "false" => SOME false
              | "no" => SOME false
              | "off" => SOME false
              | "0" => SOME false
              | "none" =>
                  if dial = IniConfig.Php then SOME false
                  else typeErr (k, "invalid boolean '" ^ v ^ "'")
              | "" =>
                  if dial = IniConfig.Git orelse dial = IniConfig.Php then SOME false
                  else typeErr (k, "empty boolean value")
              | _ => typeErr (k, "invalid boolean '" ^ v ^ "'")
            end
        end

  fun parseSignedIntInfBounded (k : string, raw : string, maxSigDigitsOpt : int option) : IntInf.int =
    let
      val s = IniLexer.trimHspace raw
      val n = String.size s
      val () = if n = 0 then typeErr (k, "empty integer value") else ()
      val (neg, startIdx) =
        case String.sub (s, 0) of
          #"-" => (true, 1)
        | #"+" => (false, 1)
        | _ => (false, 0)
      val body = String.substring (s, startIdx, n - startIdx)
      val m = String.size body
      val () = if m = 0 then typeErr (k, "invalid integer '" ^ s ^ "'") else ()
      val (radix, digits) =
        if m >= 2 andalso String.sub (body, 0) = #"0" then
          let val p = Ascii.toLowerChar (String.sub (body, 1))
          in
            if p = #"x" then (16, String.substring (body, 2, m - 2))
            else if p = #"o" then (8, String.substring (body, 2, m - 2))
            else if p = #"b" then (2, String.substring (body, 2, m - 2))
            else (10, body)
          end
        else (10, body)
      val dn = String.size digits
      val () = if dn = 0 then typeErr (k, "invalid integer '" ^ s ^ "'") else ()
      val base = IntInf.fromInt radix
      fun loop (i, sigCount, acc) =
        if i >= dn then acc
        else
          let
            val c = String.sub (digits, i)
            val dv =
              case Ascii.hexVal c of
                SOME d => if d < radix then d else typeErr (k, "invalid digit in integer '" ^ s ^ "'")
              | NONE => typeErr (k, "invalid digit in integer '" ^ s ^ "'")
            val sig1 = if sigCount = 0 andalso dv = 0 then 0 else sigCount + 1
            val () =
              case maxSigDigitsOpt of
                SOME lim =>
                  if sig1 > lim then typeErr (k, "integer out of platform int range") else ()
              | NONE => ()
          in
            loop (i + 1, sig1, IntInf.+ (IntInf.* (acc, base), IntInf.fromInt dv))
          end
      val mag = loop (0, 0, IntInf.fromInt 0)
    in
      if neg then IntInf.~ mag else mag
    end

  fun parseSignedIntInf (k : string, raw : string) : IntInf.int =
    parseSignedIntInfBounded (k, raw, NONE)

  fun getIntInf (d, s, k) =
    Option.map (fn v => parseSignedIntInf (k, v)) (get (d, s, k))

  fun getInt (d, s, k) =
    case get (d, s, k) of
      NONE => NONE
    | SOME raw =>
        let val i = parseSignedIntInfBounded (k, raw, SOME 64)
        in
          SOME (IntInf.toInt i)
          handle Overflow => typeErr (k, "integer out of platform int range")
        end

  fun getGitInt (d, s, k) =
    case get (d, s, k) of
      NONE => NONE
    | SOME raw =>
        let
          val t = IniLexer.trimHspace raw
          val n = String.size t
          val () = if n = 0 then typeErr (k, "empty Git integer value") else ()
          val lastC = Ascii.toLowerChar (String.sub (t, n - 1))
          val (numPart, mult) =
            if lastC = #"k" then (String.substring (t, 0, n - 1), IntInf.fromInt 1024)
            else if lastC = #"m" then (String.substring (t, 0, n - 1), IntInf.fromInt (1024 * 1024))
            else if lastC = #"g" then (String.substring (t, 0, n - 1), IntInf.fromInt (1024 * 1024 * 1024))
            else (t, IntInf.fromInt 1)
        in
          SOME (IntInf.* (parseSignedIntInf (k, numPart), mult))
        end

  fun getReal (d, s, k) =
    case get (d, s, k) of
      NONE => NONE
    | SOME raw =>
        let
          val t = IniLexer.trimHspace raw
          val n = String.size t
          val () = if n = 0 then typeErr (k, "empty float value") else ()
          (* Disallow leading non-hspace whitespace (e.g. \n, \v) and SML '~' *)
          val () =
            if Char.isSpace (String.sub (t, 0)) orelse CharVector.exists (fn c => c = #"~") t then
              typeErr (k, "invalid float '" ^ t ^ "'")
            else ()
          val smlStr = String.map (fn #"-" => #"~" | c => c) t
        in
          (case Real.scan Substring.getc (Substring.full smlStr) of
             SOME (x, rest) =>
               if Substring.isEmpty rest then SOME x
               else typeErr (k, "invalid float '" ^ t ^ "'")
           | NONE => typeErr (k, "invalid float '" ^ t ^ "'"))
          handle Overflow => typeErr (k, "float overflow '" ^ t ^ "'")
        end

  fun splitFreedesktopList (sep : char, raw : string) : string list =
    let
      val n = String.size raw
      val cur = CharBuf.new 64
      fun loop (i, itemsRev) =
        if i >= n then
          let val tail = CharBuf.toString cur
          in
            if String.size tail = 0 andalso List.null itemsRev then []
            else if String.size tail = 0 then List.rev itemsRev
            else List.rev (tail :: itemsRev)
          end
        else
          let val c = String.sub (raw, i)
          in
            if c = #"\\" andalso i + 1 < n then
              let val nx = String.sub (raw, i + 1)
              in
                (case nx of
                   #"s" => CharBuf.pushChar (cur, #" ")
                 | #"n" => CharBuf.pushChar (cur, #"\n")
                 | #"t" => CharBuf.pushChar (cur, #"\t")
                 | #"r" => CharBuf.pushChar (cur, #"\r")
                 | #"\\" => CharBuf.pushChar (cur, #"\\")
                 | _ => if nx = sep then CharBuf.pushChar (cur, sep)
                        else (CharBuf.pushChar (cur, #"\\"); CharBuf.pushChar (cur, nx)));
                loop (i + 2, itemsRev)
              end
            else if c = sep then
              let
                val item = CharBuf.toString cur
                val () = CharBuf.clear cur
              in
                loop (i + 1, item :: itemsRev)
              end
            else (CharBuf.pushChar (cur, c); loop (i + 1, itemsRev))
          end
    in
      if n = 0 then [] else loop (0, [])
    end

  fun getList (sep : char) (d : document, s : section_key, k : string) : string list option =
    if IniConfig.dialectOf (#cfg d) = IniConfig.Freedesktop then
      case lookupRawLast (d, s, k) of
        NONE => NONE
      | SOME e =>
          (case #rawValue e of
             SOME rv => SOME (splitFreedesktopList (sep, rv))
           | NONE =>
               (case #value e of
                  SOME v => SOME (splitFreedesktopList (sep, v))
                | NONE => NONE))
    else
      case get (d, s, k) of
        NONE => NONE
      | SOME v =>
          let val t = IniLexer.trimHspace v
          in
            if String.size t = 0 then SOME []
            else SOME (List.map IniLexer.trimHspace (String.fields (fn c => c = sep) t))
          end

  (* Freedesktop Desktop Entry section 5 locale fallback *)
  fun localeCandidates (locale : string) : string list =
    let
      val n = String.size locale
      fun findCh (ch, s, i) =
        if i >= String.size s then NONE
        else if String.sub (s, i) = ch then SOME i
        else findCh (ch, s, i + 1)
      (* Split off @modifier *)
      val (beforeMod, modOpt) =
        case findCh (#"@", locale, 0) of
          NONE => (locale, NONE)
        | SOME mi =>
            let val m = String.substring (locale, mi + 1, n - mi - 1)
            in (String.substring (locale, 0, mi), if String.size m = 0 then NONE else SOME m) end
      (* Strip .ENCODING *)
      val base =
        case findCh (#".", beforeMod, 0) of
          NONE => beforeMod
        | SOME di => String.substring (beforeMod, 0, di)
      val (lang, countryOpt) =
        case findCh (#"_", base, 0) of
          NONE => (base, NONE)
        | SOME ui =>
            let val c = String.substring (base, ui + 1, String.size base - ui - 1)
            in (String.substring (base, 0, ui), if String.size c = 0 then NONE else SOME c) end
    in
      if String.size lang = 0 then []
      else
        case (countryOpt, modOpt) of
          (SOME c, SOME m) => [lang ^ "_" ^ c ^ "@" ^ m, lang ^ "_" ^ c, lang ^ "@" ^ m, lang]
        | (SOME c, NONE) => [lang ^ "_" ^ c, lang]
        | (NONE, SOME m) => [lang ^ "@" ^ m, lang]
        | (NONE, NONE) => [lang]
    end

  fun getLocalized (d : document, s : section_key, k : string, locale : string) : string option =
    let
      fun tryAll [] = get (d, s, k)
        | tryAll (cand :: rest) =
            case get (d, s, k ^ "[" ^ cand ^ "]") of
              SOME v => SOME v
            | NONE => tryAll rest
    in
      tryAll (localeCandidates locale)
    end

  (* ---- Pure functional document updates, merge & diff ---- *)

  fun setAll (d : document, s : section_key, k : string, vs : string list) : document =
    let
      val cfg = #cfg d
      val nk = normKey (cfg, k)
      val newEntries = List.map (fn v => {key = k, arrayKey = NONE, value = SOME v, rawValue = SOME v}) vs
      fun updSec (sec : section) : section =
        let
          val kept = List.filter (fn e => normKey (cfg, #key e) <> nk) (#entries sec)
        in
          {header = #header sec, entries = kept @ newEntries}
        end
      val secs1 =
        if hasSection (d, s) then
          List.map (fn sec => if sameSec (cfg, #header sec, s) then updSec sec else sec) (#sections d)
        else
          #sections d @ [{header = s, entries = newEntries}]
    in
      {cfg = cfg, sections = secs1}
    end

  fun set (d, s, k, v) = setAll (d, s, k, [v])

  fun add (d : document, s : section_key, k : string, v : string) : document =
    let
      val cfg = #cfg d
      val ent : entry = {key = k, arrayKey = NONE, value = SOME v, rawValue = SOME v}
      val secs1 =
        if hasSection (d, s) then
          List.map (fn sec =>
            if sameSec (cfg, #header sec, s) then
              {header = #header sec, entries = #entries sec @ [ent]}
            else sec) (#sections d)
        else
          #sections d @ [{header = s, entries = [ent]}]
    in
      {cfg = cfg, sections = secs1}
    end

  fun remove (d : document, s : section_key, k : string) : document =
    let
      val cfg = #cfg d
      val nk = normKey (cfg, k)
      val secs1 =
        List.map (fn sec =>
          if sameSec (cfg, #header sec, s) then
            {header = #header sec, entries = List.filter (fn e => normKey (cfg, #key e) <> nk) (#entries sec)}
          else sec) (#sections d)
    in
      {cfg = cfg, sections = secs1}
    end

  fun removeSection (d : document, s : section_key) : document =
    {cfg = #cfg d, sections = List.filter (fn sec => not (sameSec (#cfg d, #header sec, s))) (#sections d)}

  fun merge (base : document, overlay : document) : document =
    let
      val cfg = #cfg base
      val mergeCfg =
        case IniConfig.keyDupPolicyOf cfg of
          IniConfig.ErrorDuplicateKey => IniConfig.withKeyDupPolicy IniConfig.KeepLast cfg
        | _ => cfg
      val secTable : sec_acc StringTable.table = StringTable.new 16
      val secOrderRev : sec_acc list ref = ref []

      fun getOrAddSec (hdr : section_key) : sec_acc =
        let val ck = canonSecStr (cfg, hdr)
        in
          case StringTable.find (secTable, ck) of
            SOME acc => acc
          | NONE =>
              let val acc = newSecAcc hdr
              in
                StringTable.insert (secTable, ck, acc);
                secOrderRev := acc :: !secOrderRev;
                acc
              end
        end

      fun loadDoc (doc : document) =
        List.app (fn secRec =>
          let val acc = getOrAddSec (#header secRec)
          in
            List.app (fn e => pushEntryAcc (mergeCfg, acc, IniPos.emptySpan, e)) (#entries secRec)
          end) (#sections doc)

      val () = loadDoc base
      val () = loadDoc overlay
      val finalSecs =
        List.foldl (fn (acc, out) => finalizeSecAcc (mergeCfg, acc) :: out) [] (!secOrderRev)
    in
      {cfg = cfg, sections = finalSecs}
    end

  fun groupByNormKey (cfg : IniConfig.config, es : entry list) : (string * string * entry list) list =
    let
      val tbl : (string * entry list ref) StringTable.table = StringTable.new 16
      val orderRev : string list ref = ref []
      val () =
        List.app (fn e =>
          let val nk = normKey (cfg, #key e)
          in
            case StringTable.find (tbl, nk) of
              SOME (_, r) => r := e :: !r
            | NONE =>
                (StringTable.insert (tbl, nk, (#key e, ref [e]));
                 orderRev := nk :: !orderRev)
          end) es
    in
      List.foldl (fn (nk, out) =>
        case StringTable.find (tbl, nk) of
          SOME (origK, r) => (origK, nk, List.rev (!r)) :: out
        | NONE => out) [] (!orderRev)
    end

  fun diff (oldDoc : document, newDoc : document) : diff_entry list =
    let
      val cfg = #cfg oldDoc
      val oldSecTbl : section StringTable.table = StringTable.new 16
      val newSecTbl : section StringTable.table = StringTable.new 16
      val () = List.app (fn s => StringTable.insert (oldSecTbl, canonSecStr (cfg, #header s), s)) (#sections oldDoc)
      val () = List.app (fn s => StringTable.insert (newSecTbl, canonSecStr (cfg, #header s), s)) (#sections newDoc)

      val removedSecs =
        List.mapPartial (fn s =>
          if StringTable.member (newSecTbl, canonSecStr (cfg, #header s)) then NONE
          else SOME (RemovedSection (#header s))) (#sections oldDoc)
      val addedSecs =
        List.mapPartial (fn s =>
          if StringTable.member (oldSecTbl, canonSecStr (cfg, #header s)) then NONE
          else SOME (AddedSection (#header s))) (#sections newDoc)

      fun expandVals (doc : document, hdr : section_key, es : entry list) : string list =
        List.mapPartial (fn e =>
          case #value e of
            NONE => NONE
          | SOME v => SOME (expandIfNeeded (doc, hdr, #key e, v))) es

      fun diffSec (oldSec : section, newSec : section) : diff_entry list =
        let
          val hdr = #header oldSec
          val oldGroups = groupByNormKey (cfg, #entries oldSec)
          val newGroups = groupByNormKey (cfg, #entries newSec)
          val oldKeyTbl : (string * entry list) StringTable.table = StringTable.new 16
          val newKeyTbl : (string * entry list) StringTable.table = StringTable.new 16
          val () = List.app (fn (k, nk, es) => StringTable.insert (oldKeyTbl, nk, (k, es))) oldGroups
          val () = List.app (fn (k, nk, es) => StringTable.insert (newKeyTbl, nk, (k, es))) newGroups
          val remKs =
            List.mapPartial (fn (k, nk, es) =>
              if StringTable.member (newKeyTbl, nk) then NONE
              else SOME (RemovedKey (hdr, k, expandVals (oldDoc, hdr, es)))) oldGroups
          val addKs =
            List.mapPartial (fn (k, nk, es) =>
              if StringTable.member (oldKeyTbl, nk) then NONE
              else SOME (AddedKey (hdr, k, expandVals (newDoc, hdr, es)))) newGroups
          val chgKs =
            List.mapPartial (fn (k, nk, nes) =>
              case StringTable.find (oldKeyTbl, nk) of
                NONE => NONE
              | SOME (_, oes) =>
                  let
                    val ov = expandVals (oldDoc, hdr, oes)
                    val nv = expandVals (newDoc, hdr, nes)
                  in
                    if ov = nv then NONE else SOME (ChangedKey (hdr, k, ov, nv))
                  end) newGroups
        in
          remKs @ addKs @ chgKs
        end

      val commonChanges =
        List.concat (List.mapPartial (fn oldSec =>
          case StringTable.find (newSecTbl, canonSecStr (cfg, #header oldSec)) of
            NONE => NONE
          | SOME newSec => SOME (diffSec (oldSec, newSec))) (#sections oldDoc))
    in
      removedSecs @ addedSecs @ commonChanges
    end

  (* ---- Encoding, atomic file writing & Pretty layout ---- *)

  fun sortSectionKey (a : section, b : section) : order =
    case (#header a, #header b) of
      (Root, Root) => EQUAL
    | (Root, Section _) => LESS
    | (Section _, Root) => GREATER
    | (Section sa, Section sb) =>
        (case String.compare (#name sa, #name sb) of
           EQUAL =>
             (case (#subsection sa, #subsection sb) of
                (NONE, NONE) => EQUAL
              | (NONE, SOME _) => LESS
              | (SOME _, NONE) => GREATER
              | (SOME x, SOME y) => String.compare (x, y))
         | ord => ord)

  fun orderedSections (opts : IniConfig.emit_config, d : document) : section list =
    let
      (* Always place Root first if present *)
      val (roots, nonRoots) = List.partition (fn s => #header s = Root) (#sections d)
      val sortedNonRoots =
        if #sortSections opts then ListSort.sort sortSectionKey nonRoots else nonRoots
      val allSecs = roots @ sortedNonRoots
      fun sortEnts (s : section) : section =
        if #sortKeys opts then
          {header = #header s,
           entries = ListSort.sort (fn (a, b) => String.compare (#key a, #key b)) (#entries s)}
        else s
    in
      List.map sortEnts allSecs
    end

  fun encodeWith (opts : IniConfig.emit_config) (d : document) : string =
    let
      val buf = CharBuf.new 64
      val w = IniStream.writerToSink opts (fn s => CharBuf.pushString (buf, s))
      val secs = orderedSections (opts, d)
      val () = IniStream.writeEvent (w, IniStream.StartDocument {encoding = #encoding opts, hasBom = #emitBom opts})
      val () =
        List.app (fn sec =>
          let
            val () =
              case #header sec of
                Root => ()
              | Section {name, subsection} =>
                  IniStream.writeEvent (w, IniStream.SectionHeader {
                    name = name, subsection = subsection,
                    rawHeader = IniEmitter.formatSectionHeader (opts, name, subsection)
                  })
          in
            List.app (fn e =>
              IniStream.writeEvent (w, IniStream.Entry {
                key = #key e,
                arrayKey = #arrayKey e,
                delimiter = SOME (#delimiter opts),
                value = #value e,
                rawValue = #rawValue e
              })) (#entries sec)
          end) secs
      val () = IniStream.writeEvent (w, IniStream.EndDocument)
      val () = IniStream.finishWriter w
    in
      CharBuf.toString buf
    end

  fun encode (d : document) : string =
    encodeWith (IniConfig.emitFor (IniConfig.dialectOf (#cfg d))) d

  fun toBytes (opts : IniConfig.emit_config) (d : document) : Word8Vector.vector =
    IniInput.encodeWithBom (#encoding opts, #emitBom opts, encodeWith opts d)

  fun writeFile (opts : IniConfig.emit_config) (path : string) (d : document) : unit =
    IniInput.atomicWriteBytes (path, toBytes opts d)

  fun toDoc (opts : IniConfig.emit_config) (d : document) : role Pretty.doc =
    let
      val secs = orderedSections (opts, d)
      fun toLexAk ak =
        case ak of
          NONE => NONE
        | SOME IniStream.ArrayPush => SOME IniLexer.ArrayPush
        | SOME (IniStream.ArrayAssoc sub) => SOME (IniLexer.ArrayAssoc sub)
      fun renderHeader (s : section_key) : role Pretty.doc =
        case s of
          Root => Pretty.empty
        | Section {name, subsection = NONE} =>
            let
              val _ = IniEmitter.formatSectionHeader (opts, name, NONE)
            in
              Pretty.concat [
                Pretty.annotate (PunctRole, Pretty.text "["),
                Pretty.annotate (SectionRole, Pretty.text name),
                Pretty.annotate (PunctRole, Pretty.text "]"),
                Pretty.hardline
              ]
            end
        | Section {name, subsection = SOME sub} =>
            let
              val full = IniEmitter.formatSectionHeader (opts, name, SOME sub)
              val quotedSub = String.substring (full, String.size name + 2, String.size full - String.size name - 3)
            in
              Pretty.concat [
                Pretty.annotate (PunctRole, Pretty.text "["),
                Pretty.annotate (SectionRole, Pretty.text name),
                Pretty.text " ",
                Pretty.annotate (SubsectionRole, Pretty.text quotedSub),
                Pretty.annotate (PunctRole, Pretty.text "]"),
                Pretty.hardline
              ]
            end
      fun formatStreamKeyWithArray (k : string, ak : IniStream.array_key option) : string =
        case ak of
          NONE => k
        | SOME IniStream.ArrayPush => k ^ "[]"
        | SOME (IniStream.ArrayAssoc sub) => k ^ "[" ^ sub ^ "]"
      fun renderEntry (e : entry) : role Pretty.doc =
        let
          val () = IniEmitter.validateKey (opts, #key e, toLexAk (#arrayKey e))
          val kText = formatStreamKeyWithArray (#key e, #arrayKey e)
          val indDoc = if String.size (#indent opts) > 0 then Pretty.text (#indent opts) else Pretty.empty
        in
          case #value e of
            NONE => Pretty.concat [indDoc, Pretty.annotate (KeyRole, Pretty.text kText), Pretty.hardline]
          | SOME v =>
              let
                val vStr = IniEmitter.formatValue (opts, v)
                val sepStr =
                  if #spaceAroundDelimiter opts then
                    if String.size vStr = 0 then " " ^ String.str (#delimiter opts)
                    else " " ^ String.str (#delimiter opts) ^ " "
                  else String.str (#delimiter opts)
                val vLines = IniEmitter.splitLines vStr
                val vDoc =
                  case vLines of
                    [] => Pretty.empty
                  | [one] => Pretty.annotate (ValueRole, Pretty.text one)
                  | first :: rest =>
                      Pretty.concat (
                        Pretty.annotate (ValueRole, Pretty.text first)
                        :: List.concat (List.map (fn ln => [Pretty.hardline, Pretty.annotate (ValueRole, Pretty.text ln)]) rest))
              in
                Pretty.concat [
                  indDoc,
                  Pretty.annotate (KeyRole, Pretty.text kText),
                  Pretty.annotate (DelimiterRole, Pretty.text sepStr),
                  vDoc,
                  Pretty.hardline
                ]
              end
        end
      fun renderSec (idx, s : section) =
        let
          val sep =
            if idx > 0 andalso #blankLineBetweenSections opts then [Pretty.hardline] else []
          val hdr = if #header s = Root then [] else [renderHeader (#header s)]
          val ents = List.map renderEntry (#entries s)
        in
          Pretty.concat (sep @ hdr @ ents)
        end
      fun indexed ([], _) = []
        | indexed (x :: xs, i) = (i, x) :: indexed (xs, i + 1)
    in
      Pretty.concat (List.map renderSec (indexed (secs, 0)))
    end

  fun prettyWith (opts : IniConfig.emit_config) (width : int) (d : document) : string =
    Pretty.render width (toDoc opts d)

  fun pretty (width : int) (d : document) : string =
    prettyWith (IniConfig.emitFor (IniConfig.dialectOf (#cfg d))) width d

  (* ---- Bidirectional lib/json bridge ---- *)

  fun toJson (policy : json_multi_policy) (d : document) : Json.value =
    let
      val cfg = #cfg d
      fun secObj (s : section) : string * Json.value =
        let
          val hdr = #header s
          val grouped = groupByNormKey (cfg, #entries s)
          fun keyField (origK, _, es) =
            let
              val vals =
                List.map (fn e =>
                  case #value e of
                    NONE => Json.Null
                  | SOME v => Json.String (expandIfNeeded (d, hdr, #key e, v))) es
              val jv =
                case policy of
                  JsonLastValue =>
                    (case List.rev vals of
                       [] => Json.Null
                     | v :: _ => v)
                | JsonArrayOnMulti =>
                    (case vals of
                       [] => Json.Null
                     | [single] => single
                     | many => Json.Array many)
                | JsonAlwaysArray => Json.Array vals
            in
              (origK, jv)
            end
        in
          (sectionLabel hdr, Json.Object (List.map keyField grouped))
        end
    in
      Json.Object (List.map secObj (#sections d))
    end

  fun jsonScalarToOpt (j : Json.value) : string option =
    case j of
      Json.String s => SOME s
    | Json.Number n => SOME n
    | Json.Bool true => SOME "true"
    | Json.Bool false => SOME "false"
    | Json.Null => NONE
    | _ => err (IniPos.Serialization, "J002", "INI JSON value must be a scalar or array of scalars", IniPos.emptySpan)

  fun fromJson (cfg : IniConfig.config) (j : Json.value) : document =
    case j of
      Json.Object secFields =>
        let
          val lims = IniConfig.limitsOf cfg
          val secCount = ref 0
          val entCount = ref 0

          fun checkSecLim () =
            let val c = !secCount + 1
            in
              secCount := c;
              case #maxSections lims of
                SOME lim =>
                  if c > lim then err (IniPos.Limit, "L005", "section count exceeds maxSections (" ^ Int.toString lim ^ ")", IniPos.emptySpan)
                  else ()
              | NONE => ()
            end

          fun checkEntLim () =
            let val c = !entCount + 1
            in
              entCount := c;
              case #maxEntries lims of
                SOME lim =>
                  if c > lim then err (IniPos.Limit, "L006", "entry count exceeds maxEntries (" ^ Int.toString lim ^ ")", IniPos.emptySpan)
                  else ()
              | NONE => ()
            end

          fun parseSecKey (name : string) : section_key =
            if name = "" then
              if IniConfig.allowRootKeysOf cfg then Root
              else err (IniPos.MissingSectionHeader, "S012", "dialect forbids root entries in JSON", IniPos.emptySpan)
            else if IniConfig.sectionSyntaxOf cfg = IniConfig.GitSubsection then
              let
                fun findDot i =
                  if i >= String.size name then NONE
                  else if String.sub (name, i) = #"." then SOME i
                  else findDot (i + 1)
              in
                case findDot 0 of
                  NONE => sec name
                | SOME di =>
                    subsec (String.substring (name, 0, di),
                            String.substring (name, di + 1, String.size name - di - 1))
              end
            else sec name

          fun convSection (sName, sVal) : section =
            case sVal of
              Json.Object kFields =>
                let
                  val hdr = parseSecKey sName
                  val () = if hdr <> Root then checkSecLim () else ()
                  fun convField (k, v) : entry list =
                    case v of
                      Json.Array xs =>
                        List.map (fn item =>
                          let
                            val () = checkEntLim ()
                            val sv = jsonScalarToOpt item
                          in {key = k, arrayKey = NONE, value = sv, rawValue = sv} end) xs
                    | scalar =>
                        let
                          val () = checkEntLim ()
                          val sv = jsonScalarToOpt scalar
                        in [{key = k, arrayKey = NONE, value = sv, rawValue = sv}] end
                in
                  {header = hdr, entries = List.concat (List.map convField kFields)}
                end
            | _ => err (IniPos.Serialization, "J001", "each section in JSON must be an object", IniPos.emptySpan)
        in
          {cfg = cfg, sections = List.map convSection secFields}
        end
    | _ => err (IniPos.Serialization, "J001", "top-level JSON value for Ini.fromJson must be an object", IniPos.emptySpan)

  (* ---- Deterministic equality & total ordering ---- *)

  fun canonicalSnapshot (d : document) : (section_key * (string * string option list) list) list =
    let
      val cfg = #cfg d
      fun secSnap (s : section) =
        let
          val nhdr = normSecKey (cfg, #header s)
          val tbl : entry list ref StringTable.table = StringTable.new 16
          val keysRev : string list ref = ref []
          val () =
            List.app (fn e =>
              let val ek = canonEntryKeyStr (cfg, #key e, #arrayKey e)
              in
                case StringTable.find (tbl, ek) of
                  SOME r => r := e :: !r
                | NONE => (StringTable.insert (tbl, ek, ref [e]); keysRev := ek :: !keysRev)
              end) (#entries s)
          fun keySnap ek =
            let
              val es =
                case StringTable.find (tbl, ek) of
                  SOME r => List.rev (!r)
                | NONE => []
              val vs =
                List.map (fn e =>
                  case #value e of
                    NONE => NONE
                  | SOME v => SOME (expandIfNeeded (d, #header s, #key e, v))) es
            in
              (ek, vs)
            end
          val sortedKs = ListSort.sort (fn ((a, _), (b, _)) => String.compare (a, b)) (List.map keySnap (!keysRev))
        in
          (nhdr, sortedKs)
        end
      fun cmpSk (Root, Root) = EQUAL
        | cmpSk (Root, Section _) = LESS
        | cmpSk (Section _, Root) = GREATER
        | cmpSk (Section a, Section b) =
            (case String.compare (#name a, #name b) of
               EQUAL =>
                 (case (#subsection a, #subsection b) of
                    (NONE, NONE) => EQUAL
                  | (NONE, SOME _) => LESS
                  | (SOME _, NONE) => GREATER
                  | (SOME x, SOME y) => String.compare (x, y))
             | ord => ord)
    in
      ListSort.sort (fn ((a, _), (b, _)) => cmpSk (a, b)) (List.map secSnap (#sections d))
    end

  fun compareOptStr (NONE, NONE) = EQUAL
    | compareOptStr (NONE, SOME _) = LESS
    | compareOptStr (SOME _, NONE) = GREATER
    | compareOptStr (SOME a, SOME b) = String.compare (a, b)

  fun compareList cmp ([], []) = EQUAL
    | compareList _ ([], _ :: _) = LESS
    | compareList _ (_ :: _, []) = GREATER
    | compareList cmp (x :: xs, y :: ys) =
        (case cmp (x, y) of
           EQUAL => compareList cmp (xs, ys)
         | ord => ord)

  fun compareSecKey (Root, Root) = EQUAL
    | compareSecKey (Root, Section _) = LESS
    | compareSecKey (Section _, Root) = GREATER
    | compareSecKey (Section a, Section b) =
        (case String.compare (#name a, #name b) of
           EQUAL => compareOptStr (#subsection a, #subsection b)
         | ord => ord)

  fun compare (a : document, b : document) : order =
    let
      val sa = canonicalSnapshot a
      val sb = canonicalSnapshot b
      fun cmpKeyEntry ((k1, v1), (k2, v2)) =
        case String.compare (k1, k2) of
          EQUAL => compareList compareOptStr (v1, v2)
        | ord => ord
      fun cmpSec ((h1, ks1), (h2, ks2)) =
        case compareSecKey (h1, h2) of
          EQUAL => compareList cmpKeyEntry (ks1, ks2)
        | ord => ord
    in
      compareList cmpSec (sa, sb)
    end

  fun equal (a, b) = compare (a, b) = EQUAL
end
