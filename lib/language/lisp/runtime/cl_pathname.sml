(* Structured Common Lisp physical/logical pathnames and POSIX filesystem
   operations (docs/plans/language/lisp.md, M7, M21; CLHS Chapters 19 & 20).

   Implements: CL_PATHNAME *)
structure ClPathname :> CL_PATHNAME =
struct
  structure V = ClVal
  structure C = ClControl

  (* ---- Types ---- *)

  datatype path_case = CaseLocal | CaseCommon

  datatype wild_field =
      WildAny
    | WildHost
    | WildDevice
    | WildDirectory
    | WildName
    | WildType
    | WildVersion

  type logical_rule_entry = {
    fromPat : string,
    toPat : string,
    fromPn : V.cl_pathname option,
    toPn : V.cl_pathname option
  }

  (* Seconds between 1900-01-01 (CL universal time) and 1970-01-01 (POSIX epoch) *)
  val unixToClEpoch : IntInf.int = IntInf.fromLarge 2208988800

  (* ---- Condition helpers ---- *)

  fun fileError (msg : string, p : V.cl_pathname) : 'a =
    C.error (C.makeSimpleCondition ("FILE-ERROR", msg, [("PATHNAME", V.Pathname p)]))

  fun parseError (msg : string) : 'a =
    C.error (C.makeSimpleCondition ("PARSE-ERROR", msg, []))

  (* ---- Case conversion and string helpers ---- *)

  fun toUpperStr (s : string) : string = String.map Char.toUpper s
  fun toLowerStr (s : string) : string = String.map Char.toLower s

  fun isAllLower (s : string) : bool =
    CharVector.exists Char.isAlpha s andalso not (CharVector.exists Char.isUpper s)

  fun isAllUpper (s : string) : bool =
    CharVector.exists Char.isAlpha s andalso not (CharVector.exists Char.isLower s)

  fun swapCommonLocal (s : string) : string =
    if isAllUpper s then toLowerStr s
    else if isAllLower s then toUpperStr s
    else s

  fun convertCaseStr (logical : bool, mode : path_case, s : string) : string =
    if logical then toUpperStr s
    else
      case mode of
        CaseLocal => s
      | CaseCommon => swapCommonLocal s

  fun convertCompCase (logical : bool, mode : path_case, c : V.path_comp) : V.path_comp =
    case c of
      V.PathUnspec => V.PathUnspec
    | V.PathNil => V.PathNil
    | V.PathWild => V.PathWild
    | V.PathExact s => V.PathExact (convertCaseStr (logical, mode, s))
    | V.PathWildStr {prefix, suffix} =>
        V.PathWildStr {
          prefix = convertCaseStr (logical, mode, prefix),
          suffix = convertCaseStr (logical, mode, suffix)
        }

  fun convertDirItemCase (logical : bool, mode : path_case, it : V.path_dir_item) : V.path_dir_item =
    case it of
      V.DirLit s => V.DirLit (convertCaseStr (logical, mode, s))
    | _ => it

  fun convertDirCase (logical : bool, mode : path_case, d : V.path_dir) : V.path_dir =
    case d of
      V.DirUnspec => V.DirUnspec
    | V.DirAbs items => V.DirAbs (List.map (fn it => convertDirItemCase (logical, mode, it)) items)
    | V.DirRel items => V.DirRel (List.map (fn it => convertDirItemCase (logical, mode, it)) items)

  fun optMapStr (f : string -> string, opt : string option) : string option =
    case opt of
      NONE => NONE
    | SOME "" => SOME ""
    | SOME s => SOME (f s)

  (* ---- Runtime defaults ---- *)

  val defaultsRef : V.cl_pathname ref =
    ref (V.ClPathname {
      id = 0,
      host = NONE,
      device = NONE,
      directory = V.DirUnspec,
      name = V.PathNil,
      ptype = V.PathNil,
      version = V.VerNil,
      logical = false
    })

  fun defaultPathnameDefaults () : V.cl_pathname = !defaultsRef

  fun setDefaultPathnameDefaults (p : V.cl_pathname) : unit =
    defaultsRef := p

  (* ---- Construction ---- *)

  fun makePathname {host, device, directory, name, ptype, version, logical} : V.cl_pathname =
    if logical then
      V.ClPathname {
        id = V.freshObjId (),
        host = optMapStr (toUpperStr, host),
        device = optMapStr (toUpperStr, device),
        directory = convertDirCase (true, CaseCommon, directory),
        name = convertCompCase (true, CaseCommon, name),
        ptype = convertCompCase (true, CaseCommon, ptype),
        version = version,
        logical = true
      }
    else
      V.ClPathname {
        id = V.freshObjId (),
        host = host,
        device = device,
        directory = directory,
        name = name,
        ptype = ptype,
        version = version,
        logical = false
      }

  fun compToOptStr (c : V.path_comp) : string option =
    case c of
      V.PathNil => NONE
    | V.PathUnspec => SOME ""
    | V.PathWild => SOME "*"
    | V.PathExact s => SOME s
    | V.PathWildStr {prefix, suffix} => SOME (prefix ^ "*" ^ suffix)

  fun optStrToComp (opt : string option) : V.path_comp =
    case opt of
      NONE => V.PathNil
    | SOME "" => V.PathUnspec
    | SOME "*" => V.PathWild
    | SOME s => V.PathExact s

  fun makePathnameWithCase {
    host, device, directory, name, ptype, version, logical, caseMode, defaults
  } : V.cl_pathname =
    let
      val baseOpt = defaults
      val baseLogical =
        case logical of
          SOME b => b
        | NONE =>
            (case baseOpt of
               SOME (V.ClPathname r) => #logical r
             | NONE => false)
      val baseHost =
        case baseOpt of
          SOME (V.ClPathname r) => #host r
        | NONE => NONE
      val baseDev =
        case baseOpt of
          SOME (V.ClPathname r) => #device r
        | NONE => NONE
      val baseDir =
        case baseOpt of
          SOME (V.ClPathname r) => #directory r
        | NONE => V.DirUnspec
      val baseName =
        case baseOpt of
          SOME (V.ClPathname r) => #name r
        | NONE => V.PathNil
      val baseType =
        case baseOpt of
          SOME (V.ClPathname r) => #ptype r
        | NONE => V.PathNil
      val baseVer =
        case baseOpt of
          SOME (V.ClPathname r) => #version r
        | NONE => V.VerNil
      val hostStr =
        case host of
          NONE => baseHost
        | SOME c => compToOptStr (convertCompCase (baseLogical, caseMode, c))
      val devStr =
        case device of
          NONE => baseDev
        | SOME c => compToOptStr (convertCompCase (baseLogical, caseMode, c))
      val effLogical =
        case logical of
          SOME b => b
        | NONE =>
            (case baseOpt of
               SOME (V.ClPathname r) => #logical r
             | NONE => false)
      val finalDir =
        case directory of
          NONE => baseDir
        | SOME d => convertDirCase (effLogical, caseMode, d)
      val finalName =
        case name of
          NONE => baseName
        | SOME c => convertCompCase (effLogical, caseMode, c)
      val finalType =
        case ptype of
          NONE => baseType
        | SOME c => convertCompCase (effLogical, caseMode, c)
      val finalVer =
        case version of
          NONE => baseVer
        | SOME v => v
    in
      makePathname {
        host = hostStr,
        device = devStr,
        directory = finalDir,
        name = finalName,
        ptype = finalType,
        version = finalVer,
        logical = effLogical
      }
    end

  (* ---- Accessors ---- *)

  fun isLogical (V.ClPathname r : V.cl_pathname) : bool = #logical r

  fun pathnameHost (V.ClPathname r : V.cl_pathname, mode : path_case) : V.path_comp =
    case #host r of
      NONE => V.PathNil
    | SOME "" => V.PathUnspec
    | SOME "*" => V.PathWild
    | SOME s => V.PathExact (convertCaseStr (#logical r, mode, s))

  fun pathnameDevice (V.ClPathname r : V.cl_pathname, mode : path_case) : V.path_comp =
    case #device r of
      NONE => V.PathNil
    | SOME "" => V.PathUnspec
    | SOME "*" => V.PathWild
    | SOME s => V.PathExact (convertCaseStr (#logical r, mode, s))

  fun pathnameDirectory (V.ClPathname r : V.cl_pathname, mode : path_case) : V.path_dir =
    convertDirCase (#logical r, mode, #directory r)

  fun pathnameName (V.ClPathname r : V.cl_pathname, mode : path_case) : V.path_comp =
    convertCompCase (#logical r, mode, #name r)

  fun pathnameType (V.ClPathname r : V.cl_pathname, mode : path_case) : V.path_comp =
    convertCompCase (#logical r, mode, #ptype r)

  fun pathnameVersion (V.ClPathname r : V.cl_pathname) : V.path_version = #version r

  (* ---- Parsing helpers ---- *)

  fun splitOnChar (sep : char, s : string) : string list =
    let
      val n = String.size s
      fun lp (i, start, acc) =
        if i >= n then List.rev (String.substring (s, start, n - start) :: acc)
        else if String.sub (s, i) = sep then
          lp (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
        else lp (i + 1, start, acc)
    in
      if n = 0 then [""] else lp (0, 0, [])
    end

  fun parseComp (s : string) : V.path_comp =
    if s = "" then V.PathNil
    else if s = "*" then V.PathWild
    else
      let
        val n = String.size s
        fun findStar i =
          if i >= n then NONE
          else if String.sub (s, i) = #"*" then SOME i
          else findStar (i + 1)
      in
        case findStar 0 of
          NONE => V.PathExact s
        | SOME idx =>
            V.PathWildStr {
              prefix = String.substring (s, 0, idx),
              suffix = String.substring (s, idx + 1, n - idx - 1)
            }
      end

  fun parseDirSeg (seg : string) : V.path_dir_item =
    if seg = "*" then V.DirWild
    else if seg = "**" then V.DirWildInferiors
    else if seg = ".." then V.DirUp
    else V.DirLit seg

  fun splitFileAndExt (base : string) : V.path_comp * V.path_comp =
    if base = "" then (V.PathNil, V.PathNil)
    else
      let
        val n = String.size base
        fun lastDot i =
          if i <= 0 then NONE
          else if String.sub (base, i) = #"." then SOME i
          else lastDot (i - 1)
      in
        case lastDot (n - 1) of
          NONE => (parseComp base, V.PathNil)
        | SOME idx =>
            if idx = 0 then (parseComp base, V.PathNil)
            else
              let
                val nm = String.substring (base, 0, idx)
                val tp = String.substring (base, idx + 1, n - idx - 1)
              in
                (parseComp nm,
                 if tp = "" then V.PathExact "" else parseComp tp)
              end
      end

  (* Logical word validation (CLHS §19.3.1): letters, digits, hyphen; wildcards may contain `*`. *)
  fun isLogicalWordChar (c : char) : bool =
    Char.isAlphaNum c orelse c = #"-"

  fun isLogicalWord (s : string) : bool =
    s <> "" andalso CharVector.all isLogicalWordChar s

  fun isLogicalWildWord (s : string) : bool =
    s <> "" andalso CharVector.all (fn c => isLogicalWordChar c orelse c = #"*") s

  fun isLogicalHostName (s : string) : bool = isLogicalWord s

  (* ---- Logical host table ---- *)

  val logicalHosts : (string * logical_rule_entry list) list ref = ref []

  fun findLogicalEntry (host : string) : logical_rule_entry list option =
    let val key = toUpperStr host in
      Option.map #2 (List.find (fn (h, _) => h = key) (!logicalHosts))
    end

  fun isLogicalHostDefined (host : string) : bool =
    host <> "" andalso Option.isSome (findLogicalEntry host)

  fun findFirstColon (s : string) : int option =
    let
      val n = String.size s
      fun lp i =
        if i >= n then NONE
        else if String.sub (s, i) = #":" then SOME i
        else lp (i + 1)
    in
      lp 0
    end

  fun findColonBeforeSlash (s : string) : int option =
    let
      val n = String.size s
      fun lp i =
        if i >= n then NONE
        else
          let val c = String.sub (s, i) in
            if c = #"/" then NONE
            else if c = #":" then SOME i
            else lp (i + 1)
          end
    in
      lp 0
    end

  fun parsePhysicalNamestring (raw : string) : V.cl_pathname =
    if raw = "" then
      makePathname {
        host = NONE, device = NONE,
        directory = V.DirUnspec, name = V.PathNil, ptype = V.PathNil,
        version = V.VerNil, logical = false
      }
    else
      let
        val isAbs = String.sub (raw, 0) = #"/"
        val parts = splitOnChar (#"/", raw)
        val (dirSegs, filePart) =
          case List.rev parts of
            [] => ([], "")
          | last :: revInit => (List.rev revInit, last)
        fun cleanSegs xs =
          List.filter (fn s => s <> "" andalso s <> ".") xs
        val dirItems = List.map parseDirSeg (cleanSegs dirSegs)
        val dir =
          if isAbs then V.DirAbs dirItems
          else if List.null dirItems then V.DirUnspec
          else V.DirRel dirItems
        val (name, ptype) = splitFileAndExt filePart
      in
        makePathname {
          host = NONE, device = NONE,
          directory = dir, name = name, ptype = ptype,
          version = V.VerNil, logical = false
        }
      end

  exception LogicalParseFail of string

  fun parseLogicalNamestringCore (raw : string, expectedHostOpt : string option) : V.cl_pathname =
    let
      fun failLP msg = raise LogicalParseFail msg
      val (hostStr, body) =
        case findColonBeforeSlash raw of
          SOME cIdx =>
            let
              val h = String.substring (raw, 0, cIdx)
              val rest = String.substring (raw, cIdx + 1, String.size raw - cIdx - 1)
            in
              if not (isLogicalHostName h) then
                failLP ("Invalid logical pathname host in: " ^ raw)
              else
                (case expectedHostOpt of
                   SOME eh =>
                     if toUpperStr eh <> toUpperStr h then
                       failLP ("Logical host mismatch: expected " ^ eh ^ ", got " ^ h)
                     else ()
                 | NONE => ());
              (toUpperStr h, rest)
            end
        | NONE =>
            (case expectedHostOpt of
               SOME eh =>
                 if not (isLogicalHostName eh) then
                   failLP ("Invalid logical host: " ^ eh)
                 else (toUpperStr eh, raw)
             | NONE => failLP ("Logical pathname missing host in: " ^ raw))
      (* Reject '/' or extra ':' in logical body *)
      val () =
        if CharVector.exists (fn c => c = #"/" orelse c = #":") body then
          failLP ("Illegal character in logical pathname: " ^ raw)
        else ()
      val hasLeadingSemi = String.size body > 0 andalso String.sub (body, 0) = #";"
      val trimmedBody =
        if hasLeadingSemi then String.substring (body, 1, String.size body - 1)
        else body
      val semiParts =
        if trimmedBody = "" then [""]
        else splitOnChar (#";", trimmedBody)
      val (dirSegsRaw, filePart) =
        case List.rev semiParts of
          [] => ([], "")
        | last :: revInit => (List.rev revInit, last)
      fun parseLogicalDirSeg seg =
        if seg = "" then failLP ("Empty directory component in logical pathname: " ^ raw)
        else if seg = "*" then V.DirWild
        else if seg = "**" then V.DirWildInferiors
        else if isLogicalWildWord seg then
          if CharVector.exists (fn c => c = #"*") seg then
            failLP ("Partial wildcard in logical directory not supported: " ^ seg)
          else V.DirLit (toUpperStr seg)
        else failLP ("Invalid logical directory word '" ^ seg ^ "' in: " ^ raw)
      val dirItems = List.map parseLogicalDirSeg dirSegsRaw
      val dir =
        if hasLeadingSemi then V.DirRel dirItems
        else V.DirAbs dirItems
      fun parseLogicalComp s =
        if s = "" then V.PathNil
        else if isLogicalWildWord s then parseComp (toUpperStr s)
        else failLP ("Invalid logical pathname component '" ^ s ^ "' in: " ^ raw)
      fun parseLogicalVer s =
        let val u = toUpperStr s in
          if u = "" then V.VerNil
          else if u = "NEWEST" then V.VerNewest
          else if u = "*" then V.VerWild
          else
            case Int.fromString u of
              SOME n =>
                if n > 0 andalso CharVector.all Char.isDigit u then V.VerInt n
                else failLP ("Invalid logical pathname version '" ^ s ^ "' in: " ^ raw)
            | NONE => failLP ("Invalid logical pathname version '" ^ s ^ "' in: " ^ raw)
        end
      val (name, ptype, ver) =
        if filePart = "" then (V.PathNil, V.PathNil, V.VerNil)
        else
          case splitOnChar (#".", filePart) of
            [nm] => (parseLogicalComp nm, V.PathNil, V.VerNil)
          | [nm, tp] =>
              (if nm = "" then failLP ("Missing name before type in logical pathname: " ^ raw)
               else parseLogicalComp nm,
               if tp = "" then failLP ("Empty type in logical pathname: " ^ raw)
               else parseLogicalComp tp,
               V.VerNil)
          | [nm, tp, vs] =>
              (if nm = "" then failLP ("Missing name in logical pathname: " ^ raw)
               else parseLogicalComp nm,
               if tp = "" then failLP ("Empty type in logical pathname: " ^ raw)
               else parseLogicalComp tp,
               parseLogicalVer vs)
          | _ => failLP ("Too many '.' separators in logical pathname: " ^ raw)
    in
      makePathname {
        host = SOME hostStr,
        device = SOME "",
        directory = dir,
        name = name,
        ptype = ptype,
        version = ver,
        logical = true
      }
    end

  fun parseLogicalNamestring (raw : string, expectedHostOpt : string option) : V.cl_pathname =
    parseLogicalNamestringCore (raw, expectedHostOpt)
    handle LogicalParseFail msg => parseError msg

  fun parseLogicalNamestringOpt (raw : string, expectedHostOpt : string option) : V.cl_pathname option =
    SOME (parseLogicalNamestringCore (raw, expectedHostOpt))
    handle LogicalParseFail _ => NONE

  fun parseNamestring (raw : string) : V.cl_pathname =
    case findColonBeforeSlash raw of
      SOME cIdx =>
        let
          val hostStr = String.substring (raw, 0, cIdx)
          val hasSemi = CharVector.exists (fn c => c = #";") raw
        in
          if isLogicalHostName hostStr andalso (isLogicalHostDefined hostStr orelse hasSemi) then
            parseLogicalNamestring (raw, NONE)
          else
            parsePhysicalNamestring raw
        end
    | NONE => parsePhysicalNamestring raw

  fun parseNamestringWithOpts {raw, host, defaults, start, stop, junkAllowed} : V.cl_pathname option * int =
    let
      val total = String.size raw
      val sIdx = if start < 0 then 0 else if start > total then total else start
      val eIdx =
        case stop of
          NONE => total
        | SOME e => if e < sIdx then sIdx else if e > total then total else e
      val sub = String.substring (raw, sIdx, eIdx - sIdx)
      val V.ClPathname defRec = defaults
      val defaultIsLogical = #logical defRec
      val defaultHostOpt = #host defRec
      fun tryParse () =
        case host of
          SOME h =>
            if isLogicalHostDefined h orelse (defaultIsLogical andalso isLogicalHostName h) then
              SOME (parseLogicalNamestring (sub, SOME h))
            else
              (* Host supplied for physical pathname: check prefix host: mismatch *)
              (case findColonBeforeSlash sub of
                 SOME cIdx =>
                   let val h2 = String.substring (sub, 0, cIdx) in
                     if h2 <> h then parseError ("Host mismatch in parse-namestring")
                     else SOME (parsePhysicalNamestring (String.substring (sub, cIdx + 1, String.size sub - cIdx - 1)))
                   end
               | NONE => SOME (parsePhysicalNamestring sub))
        | NONE =>
            (case findColonBeforeSlash sub of
               SOME cIdx =>
                 let val h = String.substring (sub, 0, cIdx) in
                   if isLogicalHostName h andalso (isLogicalHostDefined h orelse CharVector.exists (fn c => c = #";") sub) then
                     SOME (parseLogicalNamestring (sub, NONE))
                   else SOME (parsePhysicalNamestring sub)
                 end
             | NONE =>
                 if defaultIsLogical then
                   SOME (parseLogicalNamestring (sub, defaultHostOpt))
                 else SOME (parsePhysicalNamestring sub))
    in
      (tryParse (), eIdx)
      handle C.ClCondition _ =>
        if junkAllowed then (NONE, sIdx)
        else parseError ("Cannot parse namestring: " ^ sub)
    end

  (* ---- Namestring formatting ---- *)

  fun compToStr (c : V.path_comp) : string =
    case c of
      V.PathUnspec => ""
    | V.PathNil => ""
    | V.PathWild => "*"
    | V.PathExact s => s
    | V.PathWildStr {prefix, suffix} => prefix ^ "*" ^ suffix

  fun hasWildComp (c : V.path_comp) : bool =
    case c of
      V.PathWild => true
    | V.PathWildStr _ => true
    | _ => false

  fun dirItemToStr (it : V.path_dir_item) : string =
    case it of
      V.DirLit s => s
    | V.DirWild => "*"
    | V.DirWildInferiors => "**"
    | V.DirUp => ".."
    | V.DirBack => ".."

  fun fileNamestring (V.ClPathname p : V.cl_pathname) : string =
    let
      val nStr = compToStr (#name p)
      val tPresent =
        case #ptype p of
          V.PathNil => false
        | V.PathUnspec => false
        | _ => true
      val tStr = compToStr (#ptype p)
      val base =
        if tPresent then nStr ^ "." ^ tStr
        else nStr
      val vStr =
        if #logical p then
          case #version p of
            V.VerNil => ""
          | V.VerUnspec => ""
          | V.VerNewest => ".NEWEST"
          | V.VerWild => ".*"
          | V.VerInt n => "." ^ Int.toString n
        else ""
    in
      base ^ vStr
    end

  fun directoryNamestring (V.ClPathname p : V.cl_pathname) : string =
    if #logical p then
      let
        fun joinSemi items = String.concatWith ";" (List.map dirItemToStr items)
      in
        case #directory p of
          V.DirUnspec => ";"
        | V.DirAbs [] => ""
        | V.DirAbs items => joinSemi items ^ ";"
        | V.DirRel [] => ";"
        | V.DirRel items => ";" ^ joinSemi items ^ ";"
      end
    else
      case #directory p of
        V.DirUnspec => ""
      | V.DirAbs [] => "/"
      | V.DirAbs items => "/" ^ String.concatWith "/" (List.map dirItemToStr items) ^ "/"
      | V.DirRel [] => ""
      | V.DirRel items => String.concatWith "/" (List.map dirItemToStr items) ^ "/"

  fun hostNamestring (V.ClPathname p : V.cl_pathname) : string =
    if #logical p then
      case #host p of
        SOME h => if h <> "" then h else ""
      | NONE => ""
    else ""

  fun namestring (p as V.ClPathname r : V.cl_pathname) : string =
    let
      val hostPrefix =
        if #logical r then
          case #host r of
            SOME h => if h <> "" then h ^ ":" else ""
          | NONE => ""
        else ""
    in
      hostPrefix ^ directoryNamestring p ^ fileNamestring p
    end

  (* ---- Merging ---- *)

  fun collapseBack (items : V.path_dir_item list) : V.path_dir_item list =
    let
      fun step (it, acc) =
        case it of
          V.DirBack =>
            (case acc of
               V.DirLit _ :: rest => rest
             | _ => it :: acc)
        | _ => it :: acc
    in
      List.rev (List.foldl step [] items)
    end

  fun mergeDirs (d : V.path_dir, def : V.path_dir) : V.path_dir =
    case d of
      V.DirUnspec => def
    | V.DirAbs items => V.DirAbs (collapseBack items)
    | V.DirRel relItems =>
        (case def of
           V.DirAbs absItems => V.DirAbs (collapseBack (absItems @ relItems))
         | V.DirRel defRelItems => V.DirRel (collapseBack (defRelItems @ relItems))
         | V.DirUnspec => V.DirRel (collapseBack relItems))

  fun isCompNil (c : V.path_comp) : bool =
    case c of V.PathNil => true | _ => false

  fun mergeComp (c : V.path_comp, def : V.path_comp) : V.path_comp =
    case c of
      V.PathNil => def
    | _ => c

  fun mergeOptStr (s : string option, def : string option) : string option =
    case s of
      NONE => def
    | SOME _ => s

  fun mergePathnamesWithVer (V.ClPathname p, V.ClPathname d, defaultVer : V.path_version) : V.cl_pathname =
    let
      val newHost = mergeOptStr (#host p, #host d)
      val newLogical =
        if #logical p then true
        else case #host p of NONE => #logical d | SOME _ => #logical p
      val newDev = mergeOptStr (#device p, #device d)
      val newDir = mergeDirs (#directory p, #directory d)
      val newName = mergeComp (#name p, #name d)
      val newType = mergeComp (#ptype p, #ptype d)
      val newVer =
        case #version p of
          V.VerNil =>
            if not (isCompNil (#name p)) then defaultVer
            else
              (case #version d of
                 V.VerNil => defaultVer
               | dv => dv)
        | v => v
    in
      makePathname {
        host = newHost,
        device = newDev,
        directory = newDir,
        name = newName,
        ptype = newType,
        version = newVer,
        logical = newLogical
      }
    end

  fun mergePathnames (p : V.cl_pathname, d : V.cl_pathname) : V.cl_pathname =
    mergePathnamesWithVer (p, d, V.VerNewest)

  fun enoughNamestring (p as V.ClPathname pr, def as V.ClPathname dr) : string =
    if #logical pr <> #logical dr orelse (#logical pr andalso #host pr <> #host dr) then
      namestring p
    else if isCompNil (#name pr) andalso isCompNil (#ptype pr) andalso
            #directory pr = V.DirUnspec then
      ""
    else
      let
        (* Drop prefix of directory matching default directory if exact match *)
        fun isPrefix ([], ys) = SOME ys
          | isPrefix (_, []) = NONE
          | isPrefix (x :: xs, y :: ys) = if x = y then isPrefix (xs, ys) else NONE
        val minDir =
          case (#directory pr, #directory dr) of
            (V.DirAbs pItems, V.DirAbs dItems) =>
              (case isPrefix (dItems, pItems) of
                 SOME [] => V.DirUnspec
               | SOME rem => V.DirRel rem
               | NONE => #directory pr)
          | _ =>
              if #directory pr = #directory dr then V.DirUnspec else #directory pr
        val minName =
          if #name pr = #name dr andalso not (isCompNil (#name dr)) then V.PathNil
          else #name pr
        val minType =
          if #ptype pr = #ptype dr andalso not (isCompNil (#ptype dr)) then V.PathNil
          else #ptype pr
        val minPn =
          V.ClPathname {
            id = 0,
            host = if #logical pr then #host pr else NONE,
            device = NONE,
            directory = minDir,
            name = minName,
            ptype = minType,
            version = #version pr,
            logical = #logical pr
          }
      in
        if #logical pr andalso minDir = V.DirUnspec then
          fileNamestring minPn
        else
          namestring minPn
      end

  (* ---- Wildcards, matching, and translation ---- *)

  fun dirItemHasWild (it : V.path_dir_item) : bool =
    case it of
      V.DirWild => true
    | V.DirWildInferiors => true
    | V.DirLit s => CharVector.exists (fn c => c = #"*") s
    | _ => false

  fun dirHasWild (d : V.path_dir) : bool =
    case d of
      V.DirUnspec => false
    | V.DirAbs items => List.exists dirItemHasWild items
    | V.DirRel items => List.exists dirItemHasWild items

  fun wildPathnameFieldP (V.ClPathname p : V.cl_pathname, field : wild_field) : bool =
    case field of
      WildHost => (case #host p of SOME "*" => true | _ => false)
    | WildDevice => (case #device p of SOME "*" => true | _ => false)
    | WildDirectory => dirHasWild (#directory p)
    | WildName => hasWildComp (#name p)
    | WildType => hasWildComp (#ptype p)
    | WildVersion => (case #version p of V.VerWild => true | _ => false)
    | WildAny =>
        (case #host p of SOME "*" => true | _ => false) orelse
        (case #device p of SOME "*" => true | _ => false) orelse
        dirHasWild (#directory p) orelse
        hasWildComp (#name p) orelse
        hasWildComp (#ptype p) orelse
        (case #version p of V.VerWild => true | _ => false)

  fun wildPathnameP (p : V.cl_pathname) : bool =
    wildPathnameFieldP (p, WildAny)

  fun normStr (foldCase : bool, s : string) : string =
    if foldCase then toUpperStr s else s

  fun compToPieces (c : V.path_comp) : string list =
    case c of
      V.PathWild => ["", ""]
    | V.PathExact s => [s]
    | V.PathWildStr {prefix, suffix} => splitOnChar (#"*", prefix ^ "*" ^ suffix)
    | V.PathNil => []
    | V.PathUnspec => []

  fun startsWithAt (s : string, off : int, pat : string, foldCase : bool) : bool =
    let val plen = String.size pat in
      if off + plen > String.size s then false
      else
        let
          fun lp i =
            if i >= plen then true
            else
              let
                val c1 = String.sub (s, off + i)
                val c2 = String.sub (pat, i)
                val eq = if foldCase then Char.toUpper c1 = Char.toUpper c2 else c1 = c2
              in
                eq andalso lp (i + 1)
              end
        in
          lp 0
        end
    end

  fun matchGlobParts (parts : string list, s : string, foldCase : bool) : string list option =
    let
      val slen = String.size s
      fun findNext (pat : string, pos : int, limit : int) : int option =
        if pos > limit - String.size pat then NONE
        else if startsWithAt (s, pos, pat, foldCase) then SOME pos
        else findNext (pat, pos + 1, limit)
    in
      case parts of
        [] => NONE
      | [exact] =>
          if String.size exact = slen andalso startsWithAt (s, 0, exact, foldCase) then SOME []
          else NONE
      | p0 :: rest =>
          let
            val p0Len = String.size p0
          in
            if not (startsWithAt (s, 0, p0, foldCase)) then NONE
            else
              let
                val revRest = List.rev rest
                val lastPat = List.hd revRest
                val midPats = List.rev (List.tl revRest)
                val lastLen = String.size lastPat
                val lastStart = slen - lastLen
              in
                if lastStart < p0Len orelse not (startsWithAt (s, lastStart, lastPat, foldCase)) then
                  NONE
                else
                  let
                    fun matchMid ([], pos, acc) =
                          SOME (List.rev (String.substring (s, pos, lastStart - pos) :: acc))
                      | matchMid (mp :: mps, pos, acc) =
                          (case findNext (mp, pos, lastStart) of
                             NONE => NONE
                           | SOME found =>
                               let val cap = String.substring (s, pos, found - pos) in
                                 matchMid (mps, found + String.size mp, cap :: acc)
                               end)
                  in
                    matchMid (midPats, p0Len, [])
                  end
              end
          end
    end

  (* Returns `SOME captures` when concrete `src` matches pattern `pat`. *)
  fun matchComp (src : V.path_comp, pat : V.path_comp, foldCase : bool) : string list option =
    case (src, pat) of
      (_, V.PathWild) =>
        (case src of
           V.PathNil => SOME [""]
         | V.PathUnspec => SOME [""]
         | V.PathWild => SOME ["*"]
         | V.PathExact s => SOME [s]
         | V.PathWildStr {prefix, suffix} => SOME [prefix ^ "*" ^ suffix])
    | (V.PathNil, V.PathNil) => SOME []
    | (V.PathNil, V.PathUnspec) => SOME []
    | (V.PathUnspec, V.PathNil) => SOME []
    | (V.PathUnspec, V.PathUnspec) => SOME []
    | (V.PathExact s, V.PathExact p) =>
        if normStr (foldCase, s) = normStr (foldCase, p) then SOME [] else NONE
    | (V.PathExact s, V.PathWildStr _) =>
        matchGlobParts (compToPieces pat, s, foldCase)
    | (V.PathWildStr {prefix, suffix}, V.PathWildStr _) =>
        matchGlobParts (compToPieces pat, prefix ^ "*" ^ suffix, foldCase)
    | _ => NONE

  datatype dir_capture =
      CapLit of string
    | CapInf of V.path_dir_item list

  fun matchDirItems (src : V.path_dir_item list, pat : V.path_dir_item list, foldCase : bool)
      : dir_capture list option =
    case (src, pat) of
      ([], []) => SOME []
    | (_, V.DirWildInferiors :: patRest) =>
        let
          fun tryPrefix (consumedRev, rem) =
            case matchDirItems (rem, patRest, foldCase) of
              SOME tailCaps => SOME (CapInf (List.rev consumedRev) :: tailCaps)
            | NONE =>
                (case rem of
                   [] => NONE
                 | x :: xs => tryPrefix (x :: consumedRev, xs))
        in
          tryPrefix ([], src)
        end
    | (V.DirLit s :: ss, V.DirWild :: ps) =>
        (case matchDirItems (ss, ps, foldCase) of
           SOME rest => SOME (CapLit s :: rest)
         | NONE => NONE)
    | (V.DirLit s :: ss, V.DirLit p :: ps) =>
        if CharVector.exists (fn c => c = #"*") p then
          (case matchGlobParts (splitOnChar (#"*", p), s, foldCase) of
             SOME caps =>
               (case matchDirItems (ss, ps, foldCase) of
                  SOME rest => SOME ((List.map CapLit caps) @ rest)
                | NONE => NONE)
           | NONE => NONE)
        else if normStr (foldCase, s) = normStr (foldCase, p) then
          matchDirItems (ss, ps, foldCase)
        else NONE
    | (V.DirUp :: ss, V.DirUp :: ps) => matchDirItems (ss, ps, foldCase)
    | (V.DirBack :: ss, V.DirBack :: ps) => matchDirItems (ss, ps, foldCase)
    | (V.DirWild :: ss, V.DirWild :: ps) =>
        (case matchDirItems (ss, ps, foldCase) of
           SOME rest => SOME (CapLit "*" :: rest)
         | NONE => NONE)
    | _ => NONE

  fun matchVersion (src : V.path_version, pat : V.path_version) : bool =
    case pat of
      V.VerWild => true
    | V.VerNil => true
    | _ => src = pat

  fun pathnameMatchWithCaptures (src as V.ClPathname s, wild as V.ClPathname w)
      : (dir_capture list * string list * string list) option =
    let
      val foldCase = #logical s orelse #logical w
      val hostOk =
        case (#host s, #host w) of
          (_, NONE) => true
        | (_, SOME "") => true
        | (_, SOME "*") => true
        | (SOME h1, SOME h2) => normStr (foldCase, h1) = normStr (foldCase, h2)
        | (NONE, SOME _) => false
      val devOk =
        case (#device s, #device w) of
          (_, NONE) => true
        | (_, SOME "") => true
        | (_, SOME "*") => true
        | (SOME d1, SOME d2) => normStr (foldCase, d1) = normStr (foldCase, d2)
        | (NONE, SOME _) => false
      val dirCapsOpt =
        case (#directory s, #directory w) of
          (_, V.DirUnspec) => SOME []
        | (V.DirAbs ss, V.DirAbs ws) => matchDirItems (ss, ws, foldCase)
        | (V.DirRel ss, V.DirRel ws) => matchDirItems (ss, ws, foldCase)
        | _ => NONE
    in
      if not (hostOk andalso devOk andalso matchVersion (#version s, #version w)) then NONE
      else
        case dirCapsOpt of
          NONE => NONE
        | SOME dCaps =>
            (case (matchComp (#name s, #name w, foldCase), matchComp (#ptype s, #ptype w, foldCase)) of
               (SOME nCaps, SOME tCaps) => SOME (dCaps, nCaps, tCaps)
             | _ => NONE)
    end

  fun pathnameMatchP (src : V.cl_pathname, wild : V.cl_pathname) : bool =
    Option.isSome (pathnameMatchWithCaptures (src, wild))

  fun substComp (srcLogical : bool, toLogical : bool, srcComp : V.path_comp,
                 toComp : V.path_comp, caps : string list) : V.path_comp =
    let
      fun adapt s =
        if srcLogical = toLogical then s
        else if srcLogical andalso not toLogical then swapCommonLocal s
        else toUpperStr s
    in
      case toComp of
        V.PathNil => V.PathNil
      | V.PathUnspec => V.PathUnspec
      | V.PathExact s => V.PathExact (if toLogical then toUpperStr s else s)
      | V.PathWild =>
          (case srcComp of
             V.PathWild => V.PathWild
           | _ =>
               (case caps of
                  c :: _ =>
                    if c = "" then convertCompCase (toLogical, if srcLogical andalso not toLogical then CaseCommon else CaseLocal, srcComp)
                    else V.PathExact (adapt c)
                | [] =>
                    (case srcComp of
                       V.PathExact s => V.PathExact (adapt s)
                     | V.PathWildStr {prefix, suffix} => V.PathWildStr {prefix = adapt prefix, suffix = adapt suffix}
                     | other => other)))
      | V.PathWildStr _ =>
          let
            val pieces = compToPieces toComp
            fun weave ([], _) = ""
              | weave ([last], _) = last
              | weave (p :: ps, []) = p ^ weave (ps, [])
              | weave (p :: ps, c :: cs) = p ^ adapt c ^ weave (ps, cs)
          in
            V.PathExact (weave (pieces, caps))
          end
    end

  fun substDirItems (srcLogical : bool, toLogical : bool,
                     toItems : V.path_dir_item list, caps : dir_capture list)
      : V.path_dir_item list =
    let
      fun adapt s =
        if srcLogical = toLogical then s
        else if srcLogical andalso not toLogical then swapCommonLocal s
        else toUpperStr s
      fun adaptItem it =
        case it of
          V.DirLit s => V.DirLit (adapt s)
        | other => other
      fun lp ([], _, acc) = List.rev acc
        | lp (V.DirWildInferiors :: ts, cs, acc) =
            (case cs of
               CapInf segs :: restCs =>
                 lp (ts, restCs, List.revAppend (List.map adaptItem segs, acc))
             | CapLit s :: restCs =>
                 lp (ts, restCs, V.DirLit (adapt s) :: acc)
             | [] => lp (ts, [], acc))
        | lp (V.DirWild :: ts, cs, acc) =
            (case cs of
               CapLit "*" :: restCs => lp (ts, restCs, V.DirWild :: acc)
             | CapLit s :: restCs => lp (ts, restCs, V.DirLit (adapt s) :: acc)
             | CapInf segs :: restCs =>
                 lp (ts, restCs, List.revAppend (List.map adaptItem segs, acc))
             | [] => lp (ts, [], acc))
        | lp ((it as V.DirLit s) :: ts, cs, acc) =
            if CharVector.exists (fn c => c = #"*") s then
              let
                val pieces = splitOnChar (#"*", s)
                fun weave ([], rem) = ("", rem)
                  | weave ([last], rem) = (last, rem)
                  | weave (p :: ps, CapLit c :: restCs) =
                      let val (tlStr, rem2) = weave (ps, restCs) in
                        (p ^ adapt c ^ tlStr, rem2)
                      end
                  | weave (p :: ps, rem) =
                      let val (tlStr, rem2) = weave (ps, rem) in
                        (p ^ tlStr, rem2)
                      end
                val (built, remCs) = weave (pieces, cs)
              in
                lp (ts, remCs, V.DirLit built :: acc)
              end
            else
              lp (ts, cs, V.DirLit (if toLogical then toUpperStr s else s) :: acc)
        | lp (it :: ts, cs, acc) = lp (ts, cs, it :: acc)
    in
      lp (toItems, caps, [])
    end

  fun translatePathname (src as V.ClPathname sr, fromWild as V.ClPathname fr, toWild as V.ClPathname tr)
      : V.cl_pathname =
    case pathnameMatchWithCaptures (src, fromWild) of
      NONE =>
        fileError ("Source pathname does not match FROM-WILDCARD in TRANSLATE-PATHNAME: "
                   ^ namestring src, src)
    | SOME (dCaps, nCaps, tCaps) =>
        let
          val srcLog = #logical sr
          val toLog = #logical tr
          val newDir =
            case (#directory sr, #directory tr) of
              (_, V.DirUnspec) =>
                (case #directory sr of
                   V.DirUnspec => V.DirUnspec
                 | V.DirAbs items => V.DirAbs (List.map (fn it => convertDirItemCase (toLog, CaseLocal, it)) items)
                 | V.DirRel items => V.DirRel (List.map (fn it => convertDirItemCase (toLog, CaseLocal, it)) items))
            | (_, V.DirAbs items) => V.DirAbs (substDirItems (srcLog, toLog, items, dCaps))
            | (_, V.DirRel items) => V.DirRel (substDirItems (srcLog, toLog, items, dCaps))
          val newName = substComp (srcLog, toLog, #name sr, #name tr, nCaps)
          val newType = substComp (srcLog, toLog, #ptype sr, #ptype tr, tCaps)
          val newVer =
            case #version tr of
              V.VerWild => #version sr
            | v => v
          val _ = fr (* keep fr referenced *)
        in
          makePathname {
            host = #host tr,
            device = #device tr,
            directory = newDir,
            name = newName,
            ptype = newType,
            version = newVer,
            logical = toLog
          }
        end

  (* ---- Logical pathname translations ---- *)

  fun resolveRuleEntry (key : string, e : logical_rule_entry) : V.cl_pathname * V.cl_pathname =
    let
      val fromPn =
        case #fromPn e of
          SOME p => p
        | NONE => parseLogicalNamestring (#fromPat e, SOME key)
      val toPn =
        case #toPn e of
          SOME p => p
        | NONE => parseNamestring (#toPat e)
    in
      (fromPn, toPn)
    end

  fun getLogicalTranslations (host : string) : (V.cl_pathname * V.cl_pathname) list =
    let val key = toUpperStr host in
      case findLogicalEntry key of
        NONE =>
          C.error (C.makeSimpleCondition ("TYPE-ERROR",
                     "No logical pathname translations defined for host: " ^ host,
                     [("DATUM", V.makeString host), ("EXPECTED-TYPE", V.internCl "STRING")]))
      | SOME entries => List.map (fn e => resolveRuleEntry (key, e)) entries
    end

  fun setLogicalTranslations (host : string, rules : (string * string) list) : unit =
    let
      val key = toUpperStr host
      val () =
        if not (isLogicalHostName key) then
          parseError ("Invalid logical pathname host: " ^ host)
        else ()
      val filtered = List.filter (fn (h, _) => h <> key) (!logicalHosts)
      val entries = List.map (fn (f, t) =>
        {
          fromPat = f,
          toPat = t,
          fromPn = SOME (parseLogicalNamestring (f, SOME key)),
          toPn = NONE
        }) rules
    in
      logicalHosts := (key, entries) :: filtered
    end

  fun setLogicalTranslationsPns (host : string, rules : (V.cl_pathname * V.cl_pathname) list) : unit =
    let
      val key = toUpperStr host
      val () =
        if not (isLogicalHostName key) then
          parseError ("Invalid logical pathname host: " ^ host)
        else ()
      val filtered = List.filter (fn (h, _) => h <> key) (!logicalHosts)
      val entries = List.map (fn (fp, tp) =>
        let
          val V.ClPathname fpr = fp
          val fpFixed =
            if #logical fpr andalso #host fpr = SOME key then fp
            else
              makePathname {
                host = SOME key, device = #device fpr, directory = #directory fpr,
                name = #name fpr, ptype = #ptype fpr, version = #version fpr, logical = true
              }
        in
          {
            fromPat = namestring fpFixed,
            toPat = namestring tp,
            fromPn = SOME fpFixed,
            toPn = SOME tp
          }
        end) rules
    in
      logicalHosts := (key, entries) :: filtered
    end

  fun translateLogicalPathname (p as V.ClPathname r : V.cl_pathname) : V.cl_pathname =
    let
      fun step (cur as V.ClPathname cr, depth : int) : V.cl_pathname =
        if not (#logical cr) then cur
        else if depth > 32 then
          fileError ("Logical pathname translation cycle exceeded 32 hops: " ^ namestring cur, cur)
        else
          let
            val host =
              case #host cr of
                SOME h => h
              | NONE => fileError ("Logical pathname has no host: " ^ namestring cur, cur)
            val rules = getLogicalTranslations host
            fun findMatch [] =
                  fileError ("No matching logical pathname translation for: " ^ namestring cur, cur)
              | findMatch ((fromPn, toPn) :: rest) =
                  if pathnameMatchP (cur, fromPn) then
                    translatePathname (cur, fromPn, toPn)
                  else
                    findMatch rest
            val nextPn = findMatch rules
          in
            step (nextPn, depth + 1)
          end
    in
      if not (#logical r) then p else step (p, 0)
    end

  fun tryLoadTranslationsFile (pathStr : string) : (string * string) list option =
    let
      val s = OS.FileSys.fullPath pathStr
    in
      if not (OS.FileSys.access (s, [OS.FileSys.A_READ])) orelse OS.FileSys.isDir s then NONE
      else
        let
          val ins = TextIO.openIn s
          val content = TextIO.inputAll ins
          val () = TextIO.closeIn ins
          (* Parse simple lines or Lisp pairs `(("from" "to") ...)` *)
          val n = String.size content
          fun skipWs i =
            if i < n andalso Char.isSpace (String.sub (content, i)) then skipWs (i + 1)
            else if i < n andalso String.sub (content, i) = #";" then
              let fun skipLine j = if j < n andalso String.sub (content, j) <> #"\n" then skipLine (j + 1) else skipWs j
              in skipLine i end
            else i
          fun readQuoted i =
            let
              val buf = ref ([] : char list)
              fun lp j =
                if j >= n then NONE
                else
                  let val c = String.sub (content, j) in
                    if c = #"\"" then SOME (String.implode (List.rev (!buf)), j + 1)
                    else if c = #"\\" andalso j + 1 < n then
                      (buf := String.sub (content, j + 1) :: (!buf); lp (j + 2))
                    else (buf := c :: (!buf); lp (j + 1))
                  end
            in
              lp (i + 1)
            end
          fun collectStrings (i, acc) =
            let val j = skipWs i in
              if j >= n then List.rev acc
              else if String.sub (content, j) = #"\"" then
                (case readQuoted j of
                   SOME (str, nextIdx) => collectStrings (nextIdx, str :: acc)
                 | NONE => List.rev acc)
              else collectStrings (j + 1, acc)
            end
          fun pairUp [] = []
            | pairUp [_] = []
            | pairUp (a :: b :: rest) = (a, b) :: pairUp rest
        in
          SOME (pairUp (collectStrings (0, [])))
        end
    end handle OS.SysErr _ => NONE

  fun loadLogicalPathnameTranslations (host : string) : bool =
    let val key = toUpperStr host in
      if isLogicalHostDefined key then false
      else
        let
          val lc = toLowerStr key
          val envDir = OS.Process.getEnv "RLISP_LOGICAL_HOSTS_DIR"
          val homeDir = OS.Process.getEnv "HOME"
          val candidates =
            (case envDir of SOME d => [d ^ "/" ^ lc ^ ".translations"] | NONE => []) @
            (case homeDir of
               SOME h => [h ^ "/.config/rlisp/" ^ lc ^ ".translations", h ^ "/" ^ lc ^ ".translations"]
             | NONE => []) @
            ["/etc/rlisp/" ^ lc ^ ".translations"]
          fun search [] =
                fileError ("Cannot find logical pathname translations for host: " ^ host,
                           makePathname {
                             host = SOME key, device = NONE, directory = V.DirAbs [],
                             name = V.PathNil, ptype = V.PathNil, version = V.VerNil, logical = true
                           })
            | search (cand :: rest) =
                case tryLoadTranslationsFile cand of
                  SOME rules => (setLogicalTranslations (key, rules); true)
                | NONE => search rest
        in
          search candidates
        end
    end

  (* ---- Filesystem operations ---- *)

  fun resolvePhysical (p : V.cl_pathname) : V.cl_pathname * string =
    let
      val phys = translateLogicalPathname p
      val () =
        if wildPathnameP phys then
          fileError ("Wildcard pathname not allowed in filesystem operation: " ^ namestring phys, phys)
        else ()
      val s = namestring phys
    in
      (phys, if s = "" then "." else s)
    end

  fun dirPathnameFromAbsStr (full : string) : V.cl_pathname =
    let
      val trimmed =
        if String.size full > 1 andalso String.sub (full, String.size full - 1) = #"/" then
          full
        else full ^ "/"
    in
      parsePhysicalNamestring trimmed
    end

  fun truename (p : V.cl_pathname) : V.cl_pathname =
    let
      val (phys, s) = resolvePhysical p
      val full = OS.FileSys.fullPath s
        handle OS.SysErr (msg, _) =>
          fileError ("truename failed for " ^ s ^ ": " ^ msg, phys)
      val isDir = OS.FileSys.isDir full handle OS.SysErr _ => false
    in
      if isDir then dirPathnameFromAbsStr full
      else parsePhysicalNamestring full
    end

  fun probeFile (p : V.cl_pathname) : V.cl_pathname option =
    let
      val (phys, s) = resolvePhysical p
    in
      if wildPathnameP phys then NONE
      else
        let
          val full = OS.FileSys.fullPath s
          val isDir = OS.FileSys.isDir full handle OS.SysErr _ => false
        in
          if isDir then SOME (dirPathnameFromAbsStr full)
          else SOME (parsePhysicalNamestring full)
        end
    end handle OS.SysErr _ => NONE
             | C.ClCondition _ => NONE

  fun directory (p : V.cl_pathname) : V.cl_pathname list =
    let
      fun hasIllegalUpDir (d : V.path_dir) : bool =
        let
          fun hasWildUp [] = false
            | hasWildUp (V.DirWildInferiors :: V.DirUp :: _) = true
            | hasWildUp (V.DirWildInferiors :: V.DirBack :: _) = true
            | hasWildUp (_ :: rest) = hasWildUp rest
        in
          case d of
            V.DirAbs (V.DirUp :: _) => true
          | V.DirAbs (V.DirBack :: _) => true
          | V.DirAbs xs => hasWildUp xs
          | V.DirRel xs => hasWildUp xs
          | V.DirUnspec => false
        end
      val phys0 as V.ClPathname r0 = translateLogicalPathname p
      val () =
        if hasIllegalUpDir (#directory r0) then
          fileError ("directory: invalid :UP/:BACK component in pathname", p)
        else ()
      val cwdDir = dirPathnameFromAbsStr (OS.FileSys.getDir ())
      val phys as V.ClPathname pr =
        case #directory r0 of
          V.DirAbs _ => phys0
        | _ => mergePathnames (phys0, cwdDir)
      val () =
        if hasIllegalUpDir (#directory pr) then
          fileError ("directory: invalid :UP/:BACK component in pathname", phys)
        else ()
      val dirItems =
        case #directory pr of
          V.DirAbs xs => xs
        | V.DirRel xs => xs
        | V.DirUnspec => []
      val wantDirsOnly = isCompNil (#name pr) andalso isCompNil (#ptype pr)
      fun joinPath (base, seg) =
        if base = "/" then "/" ^ seg else base ^ "/" ^ seg
      fun listSubdirs (dirPath : string) : string list =
        let
          val ds = OS.FileSys.openDir dirPath
          fun loop acc =
            case OS.FileSys.readDir ds of
              NONE => (OS.FileSys.closeDir ds; List.rev acc)
            | SOME entry =>
                if entry = "." orelse entry = ".." then loop acc
                else
                  let
                    val full = joinPath (dirPath, entry)
                    val isLnk = (OS.FileSys.isLink full) handle OS.SysErr _ => false
                    val isD = (not isLnk) andalso ((OS.FileSys.isDir full) handle OS.SysErr _ => false)
                  in
                    if isD then loop (entry :: acc) else loop acc
                  end
        in
          loop []
        end handle OS.SysErr _ => []
      fun listEntries (dirPath : string) : string list =
        let
          val ds = OS.FileSys.openDir dirPath
          fun loop acc =
            case OS.FileSys.readDir ds of
              NONE => (OS.FileSys.closeDir ds; List.rev acc)
            | SOME entry =>
                if entry = "." orelse entry = ".." then loop acc
                else loop (entry :: acc)
        in
          loop []
        end handle OS.SysErr _ => []
      fun sortUnique (xs : V.cl_pathname list) : V.cl_pathname list =
        let
          fun cmp (a, b) = String.compare (namestring a, namestring b)
          fun insert (x, []) = [x]
            | insert (x, y :: ys) =
                case cmp (x, y) of
                  LESS => x :: y :: ys
                | EQUAL => y :: ys
                | GREATER => y :: insert (x, ys)
        in
          List.foldl insert [] xs
        end
      fun collectAtLeaf (curDir : string, acc : V.cl_pathname list) : V.cl_pathname list =
        if wantDirsOnly then
          ((let
              val full = OS.FileSys.fullPath curDir
              val isD = OS.FileSys.isDir full handle OS.SysErr _ => false
            in
              if isD then dirPathnameFromAbsStr full :: acc else acc
            end) handle OS.SysErr _ => acc)
        else
          let
            val entries = listEntries curDir
            fun checkEntry (entry, a) =
              let
                val (en, et) = splitFileAndExt entry
                val ok =
                  Option.isSome (matchComp (en, #name pr, false)) andalso
                  Option.isSome (matchComp (et, #ptype pr, false))
              in
                if not ok then a
                else
                  let
                    val full = OS.FileSys.fullPath (joinPath (curDir, entry))
                    val isD = OS.FileSys.isDir full handle OS.SysErr _ => false
                  in
                    (if isD then dirPathnameFromAbsStr full
                     else parsePhysicalNamestring full) :: a
                  end handle OS.SysErr _ => a
              end
          in
            List.foldl checkEntry acc entries
          end
      fun walkDir (curDir : string, remItems : V.path_dir_item list, acc : V.cl_pathname list)
          : V.cl_pathname list =
        case remItems of
          [] => collectAtLeaf (curDir, acc)
        | V.DirLit seg :: rest =>
            if CharVector.exists (fn c => c = #"*") seg then
              let
                val parts = splitOnChar (#"*", seg)
                val subs = listSubdirs curDir
                fun step (sub, a) =
                  if Option.isSome (matchGlobParts (parts, sub, false)) then
                    walkDir (joinPath (curDir, sub), rest, a)
                  else a
              in
                List.foldl step acc subs
              end
            else
              let
                val nextDir = joinPath (curDir, seg)
                val isD = OS.FileSys.isDir nextDir handle OS.SysErr _ => false
              in
                if isD then walkDir (nextDir, rest, acc) else acc
              end
        | V.DirUp :: rest => walkDir (joinPath (curDir, ".."), rest, acc)
        | V.DirBack :: rest => walkDir (joinPath (curDir, ".."), rest, acc)
        | V.DirWild :: rest =>
            let val subs = listSubdirs curDir in
              List.foldl (fn (sub, a) => walkDir (joinPath (curDir, sub), rest, a)) acc subs
            end
        | V.DirWildInferiors :: rest =>
            let
              (* 0 levels *)
              val acc0 = walkDir (curDir, rest, acc)
              (* 1+ levels *)
              val subs = listSubdirs curDir
            in
              List.foldl (fn (sub, a) => walkDir (joinPath (curDir, sub), V.DirWildInferiors :: rest, a)) acc0 subs
            end
    in
      sortUnique (walkDir ("/", dirItems, []))
    end

  fun deleteFile (p : V.cl_pathname) : bool =
    let
      val (phys, s) = resolvePhysical p
      val () = OS.FileSys.remove s
        handle OS.SysErr (msg, _) =>
          fileError ("delete-file failed for " ^ s ^ ": " ^ msg, phys)
    in
      true
    end

  fun renameFile (oldP : V.cl_pathname, newP : V.cl_pathname) : V.cl_pathname * V.cl_pathname * V.cl_pathname =
    let
      val (oldPhys, oldS) = resolvePhysical oldP
      val oldTrue = truename oldPhys
      val defaultedNew = mergePathnames (newP, oldP)
      val (mergedPhys, newS) = resolvePhysical defaultedNew
      val () =
        if wildPathnameP mergedPhys then
          fileError ("Wildcard target not allowed in rename-file: " ^ newS, mergedPhys)
        else ()
      val () = OS.FileSys.rename {old = oldS, new = newS}
        handle OS.SysErr (msg, _) =>
          fileError ("rename-file failed (" ^ oldS ^ " -> " ^ newS ^ "): " ^ msg, oldPhys)
      val newTrue = truename mergedPhys
    in
      (defaultedNew, oldTrue, newTrue)
    end

  fun ensureDirectoriesExist (p : V.cl_pathname) : V.cl_pathname * bool =
    let
      val phys as V.ClPathname r = translateLogicalPathname p
      val () =
        if wildPathnameP phys then
          fileError ("Wildcard pathname not allowed in ensure-directories-exist: " ^ namestring phys, phys)
        else ()
      val (prefix, segs) =
        case #directory r of
          V.DirUnspec => ("", [])
        | V.DirAbs items => ("/", List.map dirItemToStr items)
        | V.DirRel items => ("", List.map dirItemToStr items)
      val createdAny = ref false
      fun mkdirStep (seg, cur) =
        let
          val next = if cur = "" then seg else if cur = "/" then "/" ^ seg else cur ^ "/" ^ seg
          val exists = (OS.FileSys.isDir next) handle OS.SysErr _ => false
        in
          if exists then next
          else
            (OS.FileSys.mkDir next;
             createdAny := true;
             next)
            handle OS.SysErr (msg, _) =>
              let val existsAfter = (OS.FileSys.isDir next) handle OS.SysErr _ => false in
                if existsAfter then next
                else fileError ("ensure-directories-exist failed at " ^ next ^ ": " ^ msg, phys)
              end
        end
      val _ = List.foldl mkdirStep prefix segs
    in
      (p, !createdAny)
    end

  fun fileAuthor (p : V.cl_pathname) : string option =
    let
      val (phys, s) = resolvePhysical p
      val st = Posix.FileSys.stat s
        handle OS.SysErr (msg, _) =>
          fileError ("file-author failed for " ^ s ^ ": " ^ msg, phys)
      val uid = Posix.FileSys.ST.uid st
      val pw = Posix.SysDB.getpwuid uid
    in
      SOME (Posix.SysDB.Passwd.name pw)
    end handle OS.SysErr _ => NONE

  fun fileWriteDate (p : V.cl_pathname) : IntInf.int option =
    let
      val (phys, s) = resolvePhysical p
      val t = OS.FileSys.modTime s
        handle OS.SysErr (msg, _) =>
          fileError ("file-write-date failed for " ^ s ^ ": " ^ msg, phys)
      val secs = IntInf.fromLarge (Time.toSeconds t)
    in
      SOME (IntInf.+ (secs, unixToClEpoch))
    end

  fun userHomedirPathname () : V.cl_pathname =
    case OS.Process.getEnv "HOME" of
      SOME h =>
        let val norm = if String.size h > 0 andalso String.sub (h, String.size h - 1) = #"/" then h else h ^ "/" in
          parsePhysicalNamestring norm
        end
    | NONE => parsePhysicalNamestring "/"
end
