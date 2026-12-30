(* OASIS TR 9401:1997 (SGML Open Catalog) parser & resolver, ISO 8879
   Clause 10.2.2 Formal Public Identifier validator, and offline ISO entity
   bridge over lib/entities and lib/uri. *)
structure SgmlCatalog :> SGML_CATALOG =
struct
  datatype owner_kind = IsoOwner | RegisteredOwner | UnregisteredOwner

  type fpi = {
    ownerKind : owner_kind,
    ownerId : string,
    textClass : string,
    unavailable : bool,
    description : string,
    language : string,
    displayVersion : string option
  }

  val validTextClasses = [
    "CAPACITY", "CHARSET", "DOCUMENT", "DTD", "ELEMENTS", "ENTITIES",
    "LPD", "NONSGML", "NOTATION", "SD", "SHORTREF", "SUBDOC", "SYNTAX", "TEXT"
  ]

  fun normalizePublicId (s : string) : string =
    let
      val n = String.size s
      val buf = CharBuf.new n
      fun loop (i, inSpace, started) =
        if i >= n then CharBuf.toString buf
        else
          let val c = String.sub (s, i)
          in
            if c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n" then
              loop (i + 1, true, started)
            else
              (if inSpace andalso started then CharBuf.pushChar (buf, #" ") else ();
               CharBuf.pushChar (buf, c);
               loop (i + 1, false, true))
          end
    in
      loop (0, false, false)
    end

  fun splitDoubleSlash (s : string) : string list =
    let
      val n = String.size s
      fun loop (i, start, acc) =
        if i + 1 < n andalso String.sub (s, i) = #"/" andalso String.sub (s, i + 1) = #"/" then
          loop (i + 2, i + 2, String.substring (s, start, i - start) :: acc)
        else if i >= n then
          List.rev (String.substring (s, start, n - start) :: acc)
        else
          loop (i + 1, start, acc)
    in
      loop (0, 0, [])
    end

  fun parseFpi (raw : string) : fpi option =
    let
      val s = normalizePublicId raw
      val parts = splitDoubleSlash s
      fun parseRest (kind, ownerId, restParts) =
        case restParts of
          clsDesc :: restAfterCls =>
            let
              val (cls, rest1) =
                let
                  val ss = Substring.full clsDesc
                  val (a, b) = Substring.splitl (fn c => c <> #" ") ss
                in (Substring.string a, Ascii.trimLeft (Substring.string b))
                end
              val splitOpt =
                if rest1 = "-" then
                  (case restAfterCls of
                     desc2 :: lang :: tail => SOME (true, desc2, lang, tail)
                   | _ => NONE)
                else
                  (case restAfterCls of
                     lang :: tail => SOME (false, rest1, lang, tail)
                   | _ => NONE)
            in
              case splitOpt of
                NONE => NONE
              | SOME (unavail, desc, lang, tail) =>
                  let
                    val disp =
                      case tail of
                        [] => NONE
                      | [dv] => SOME dv
                      | xs => SOME (String.concatWith "//" xs)
                    val validCls = List.exists (fn c => c = cls) validTextClasses
                    val validLang =
                      if cls = "CHARSET" then String.size lang > 0
                      else String.size lang = 2 andalso CharVector.all (fn c => c >= #"A" andalso c <= #"Z") lang
                  in
                    if String.size ownerId > 0 andalso validCls andalso String.size desc > 0 andalso validLang then
                      SOME {
                        ownerKind = kind,
                        ownerId = ownerId,
                        textClass = cls,
                        unavailable = unavail,
                        description = desc,
                        language = lang,
                        displayVersion = disp
                      }
                    else NONE
                  end
            end
        | [] => NONE
    in
      case parts of
        "+" :: owner :: rest => parseRest (RegisteredOwner, owner, rest)
      | "-" :: owner :: rest => parseRest (UnregisteredOwner, owner, rest)
      | owner :: rest =>
          if String.isPrefix "ISO " owner orelse String.isPrefix "ISO/" owner then
            parseRest (IsoOwner, owner, rest)
          else NONE
      | [] => NONE
    end

  fun formatFpi (f : fpi) : string =
    let
      val ownerPrefix =
        case #ownerKind f of
          IsoOwner => #ownerId f
        | RegisteredOwner => "+//" ^ #ownerId f
        | UnregisteredOwner => "-//" ^ #ownerId f
      val unavailPrefix = if #unavailable f then "-//" else ""
      val dispSuffix =
        case #displayVersion f of
          NONE => ""
        | SOME d => "//" ^ d
    in
      ownerPrefix ^ "//" ^ #textClass f ^ " " ^ unavailPrefix ^
      #description f ^ "//" ^ #language f ^ dispSuffix
    end

  (* ---- OASIS TR 9401:1997 Catalog ---- *)

  datatype entry =
      Public of string * string
    | System of string * string
    | Entity of string * string
    | Doctype of string * string
    | Linktype of string * string
    | Notation of string * string
    | SgmlDecl of string
    | DtdDecl of string * string
    | Document of string
    | Catalog of string
    | Delegate of string * string
    | Base of string
    | Override of bool

  type scoped_entry = {
    entry : entry,
    override : bool,
    baseDir : string option
  }

  datatype catalog = Cat of {
    rawEntries : entry list,
    scoped : scoped_entry list,
    subCatalogs : catalog list,
    delegates : (string * bool * catalog) list
  }

  val empty : catalog = Cat {
    rawEntries = [],
    scoped = [],
    subCatalogs = [],
    delegates = []
  }

  fun catError (pos, code, msg) =
    raise SgmlPos.SgmlError {
      category = SgmlPos.Catalog,
      code = code,
      message = msg,
      span = SgmlPos.spanAt (NONE, pos),
      context = NONE
    }

  fun isAbsolutePath s =
    String.size s > 0 andalso String.sub (s, 0) = #"/"

  fun hasUriScheme s =
    (case Uri.parse (Uri.Rfc3986, s) of
       u => Uri.hasScheme u) handle Uri.InvalidUri _ => false

  fun dirName path =
    let val {dir, ...} = OS.Path.splitDirFile path
    in if dir = "" then "." else dir
    end

  fun resolveRel (baseDirOpt : string option, target : string) : string =
    if isAbsolutePath target orelse hasUriScheme target then target
    else
      case baseDirOpt of
        NONE => target
      | SOME base =>
          if hasUriScheme base then
            ((Uri.toString (Uri.resolve {
                base = Uri.parse (Uri.Rfc3986, base),
                reference = Uri.parse (Uri.Rfc3986, target)
              })) handle Uri.InvalidUri _ => OS.Path.concat (base, target))
          else
            OS.Path.mkCanonical (OS.Path.concat (base, target))

  fun tokenizeCatalog (src : string) : (string * bool * SgmlPos.pos) list =
    let
      val n = String.size src
      fun adv (p : SgmlPos.pos, c) =
        if c = #"\n" then {byteOffset = IntInf.+ (#byteOffset p, IntInf.fromInt 1), bitOffset = 0, line = #line p + 1, column = 1}
        else {byteOffset = IntInf.+ (#byteOffset p, IntInf.fromInt 1), bitOffset = 0, line = #line p, column = #column p + 1}

      fun skip (i, p) =
        if i >= n then (i, p)
        else
          let val c = String.sub (src, i)
          in
            if Ascii.isSpace c then skip (i + 1, adv (p, c))
            else if c = #"-" andalso i + 1 < n andalso String.sub (src, i + 1) = #"-" then
              let
                fun com (j, q) =
                  if j >= n then catError (p, "UNCLOSED-COM", "unterminated comment in SGML catalog")
                  else if String.sub (src, j) = #"-" andalso j + 1 < n andalso String.sub (src, j + 1) = #"-" then
                    skip (j + 2, adv (adv (q, #"-"), #"-"))
                  else com (j + 1, adv (q, String.sub (src, j)))
              in com (i + 2, adv (adv (p, #"-"), #"-"))
              end
            else (i, p)
          end

      fun readQuoted (qch, i, p, startP) =
        let
          val buf = CharBuf.new 32
          fun loop (j, q) =
            if j >= n then catError (startP, "UNCLOSED-LIT", "unterminated quoted string in catalog")
            else
              let val c = String.sub (src, j)
              in
                if c = qch then (CharBuf.toString buf, j + 1, adv (q, c))
                else (CharBuf.pushChar (buf, c); loop (j + 1, adv (q, c)))
              end
        in loop (i, p)
        end

      fun readBare (i, p) =
        let
          val buf = CharBuf.new 16
          fun loop (j, q) =
            if j >= n then (CharBuf.toString buf, j, q)
            else
              let val c = String.sub (src, j)
              in
                if Ascii.isSpace c orelse c = #"\"" orelse c = #"'" then
                  (CharBuf.toString buf, j, q)
                else if c = #"-" andalso j + 1 < n andalso String.sub (src, j + 1) = #"-" then
                  (CharBuf.toString buf, j, q)
                else (CharBuf.pushChar (buf, c); loop (j + 1, adv (q, c)))
              end
        in loop (i, p)
        end

      fun loop (i, p, acc) =
        let val (i1, p1) = skip (i, p)
        in
          if i1 >= n then List.rev acc
          else
            let val c = String.sub (src, i1)
            in
              if c = #"\"" orelse c = #"'" then
                let val (lit, i2, p2) = readQuoted (c, i1 + 1, adv (p1, c), p1)
                in loop (i2, p2, (lit, true, p1) :: acc)
                end
              else
                let val (w, i2, p2) = readBare (i1, p1)
                in loop (i2, p2, (w, false, p1) :: acc)
                end
            end
        end
    in
      loop (0, SgmlPos.start, [])
    end

  fun parseEntries (baseDirOpt : string option, src : string) : entry list * scoped_entry list =
    let
      val toks = tokenizeCatalog src
      fun loop ([], _, _, rawAcc, scAcc) = (List.rev rawAcc, List.rev scAcc)
        | loop ((kw, isQ, pos) :: rest, ovr, curBase, rawAcc, scAcc) =
            let
              val u = if isQ then "" else Ascii.toUpper kw
              fun add (e, nextRest, nextOvr, nextBase) =
                loop (nextRest, nextOvr, nextBase,
                      e :: rawAcc,
                      {entry = e, override = nextOvr, baseDir = nextBase} :: scAcc)
            in
              case (u, rest) of
                ("PUBLIC", (pub, _, _) :: (sys, _, _) :: r) =>
                  add (Public (normalizePublicId pub, resolveRel (curBase, sys)), r, ovr, curBase)
              | ("SYSTEM", (sys1, _, _) :: (sys2, _, _) :: r) =>
                  add (System (sys1, resolveRel (curBase, sys2)), r, ovr, curBase)
              | ("ENTITY", (nm, _, _) :: (sys, _, _) :: r) =>
                  add (Entity (nm, resolveRel (curBase, sys)), r, ovr, curBase)
              | ("DOCTYPE", (nm, _, _) :: (sys, _, _) :: r) =>
                  add (Doctype (nm, resolveRel (curBase, sys)), r, ovr, curBase)
              | ("LINKTYPE", (nm, _, _) :: (sys, _, _) :: r) =>
                  add (Linktype (nm, resolveRel (curBase, sys)), r, ovr, curBase)
              | ("NOTATION", (nm, _, _) :: (sys, _, _) :: r) =>
                  add (Notation (nm, resolveRel (curBase, sys)), r, ovr, curBase)
              | ("SGMLDECL", (sys, _, _) :: r) =>
                  add (SgmlDecl (resolveRel (curBase, sys)), r, ovr, curBase)
              | ("DTDDECL", (pub, _, _) :: (sys, _, _) :: r) =>
                  add (DtdDecl (normalizePublicId pub, resolveRel (curBase, sys)), r, ovr, curBase)
              | ("DOCUMENT", (sys, _, _) :: r) =>
                  add (Document (resolveRel (curBase, sys)), r, ovr, curBase)
              | ("CATALOG", (sys, _, _) :: r) =>
                  add (Catalog (resolveRel (curBase, sys)), r, ovr, curBase)
              | ("DELEGATE", (pfx, _, _) :: (sys, _, _) :: r) =>
                  add (Delegate (normalizePublicId pfx, resolveRel (curBase, sys)), r, ovr, curBase)
              | ("BASE", (b, _, _) :: r) =>
                  let val nb = resolveRel (curBase, b)
                  in add (Base nb, r, ovr, SOME nb)
                  end
              | ("OVERRIDE", (yn, _, p) :: r) =>
                  let val b =
                        if Ascii.eqIgnoreCase (yn, "YES") then true
                        else if Ascii.eqIgnoreCase (yn, "NO") then false
                        else catError (p, "OVERRIDE", "expected YES or NO after OVERRIDE")
                  in add (Override b, r, b, curBase)
                  end
              | ("STORAGE", _ :: r) => loop (r, ovr, curBase, rawAcc, scAcc)
              | ("HEADER", _ :: r) => loop (r, ovr, curBase, rawAcc, scAcc)
              | _ =>
                  (* OASIS TR 9401 Clause 5.2: skip unknown extension keywords gracefully
                     when followed by arguments, or fail on malformed truncated core entry. *)
                  if List.exists (fn k => k = u)
                       ["PUBLIC", "SYSTEM", "ENTITY", "DOCTYPE", "LINKTYPE",
                        "NOTATION", "SGMLDECL", "DTDDECL", "DOCUMENT", "CATALOG",
                        "DELEGATE", "BASE", "OVERRIDE"] then
                    catError (pos, "TRUNCATED", "incomplete " ^ u ^ " catalog entry")
                  else
                    loop (rest, ovr, curBase, rawAcc, scAcc)
            end
    in
      loop (toks, false, baseDirOpt, [], [])
    end

  fun parse {baseUri} (text : string) : catalog =
    let
      val (raw, sc) = parseEntries (baseUri, text)
    in
      Cat {rawEntries = raw, scoped = sc, subCatalogs = [], delegates = []}
    end

  fun readFileAll (path : string) : string option =
    SOME (FileIo.readText path)
    handle IO.Io _ => NONE

  val maxCatalogDepth = 16
  val maxCatalogFiles = 256

  fun parseFileInternal (cache : catalog StringMap.map ref, loadedCount : int ref,
                         path : string, visited : string list, depth : int) : catalog =
    if CharVector.exists (fn c => c = #"\000") path orelse hasUriScheme path then empty
    else
      let
        val canon = OS.Path.mkCanonical path
      in
        if depth > maxCatalogDepth then
          catError (SgmlPos.start, "CATALOG-DEPTH", "catalog inclusion depth limit exceeded at " ^ canon)
        else if List.exists (fn p => p = canon) visited then
          catError (SgmlPos.start, "CATALOG-CYCLE", "cyclic catalog reference to " ^ canon)
        else
          case StringMap.find (!cache, canon) of
            SOME cached => cached
          | NONE =>
              let
                val () = loadedCount := !loadedCount + 1
                val () =
                  if !loadedCount > maxCatalogFiles then
                    catError (SgmlPos.start, "CATALOG-LIMIT",
                              "catalog file load count exceeded limit at " ^ canon)
                  else ()
              in
                case readFileAll canon of
                  NONE => empty
                | SOME text =>
                    let
                      val bdir = SOME (dirName canon)
                      val (raw, sc) = parseEntries (bdir, text)
                      val visited' = canon :: visited
                      fun loadSubs [] = []
                        | loadSubs (Catalog p :: rest) =
                            parseFileInternal (cache, loadedCount, p, visited', depth + 1) :: loadSubs rest
                        | loadSubs (_ :: rest) = loadSubs rest
                      fun loadDels [] = []
                        | loadDels ({entry = Delegate (pfx, p), override, ...} :: rest) =
                            (pfx, override, parseFileInternal (cache, loadedCount, p, visited', depth + 1)) :: loadDels rest
                        | loadDels (_ :: rest) = loadDels rest
                      val res = Cat {
                        rawEntries = raw,
                        scoped = sc,
                        subCatalogs = loadSubs raw,
                        delegates = loadDels sc
                      }
                      val () = cache := StringMap.insert (!cache, canon, res)
                    in
                      res
                    end
              end
      end

  fun parseFile (path : string) : catalog =
    parseFileInternal (ref StringMap.empty, ref 0, path, [], 0)

  fun merge (cats : catalog list) : catalog =
    Cat {
      rawEntries = List.concat (List.map (fn Cat r => #rawEntries r) cats),
      scoped = [],
      subCatalogs = cats,
      delegates = []
    }

  fun entries (Cat r : catalog) : entry list = #rawEntries r

  datatype lookup_kind =
      LookupPublic of string
    | LookupSystem of string
    | LookupEntity of string
    | LookupDoctype of string
    | LookupLinktype of string
    | LookupNotation of string
    | LookupSgmlDecl
    | LookupDtdDecl of string
    | LookupDocument

  fun resolveInOne (Cat cat : catalog, pubOpt : string option, sysOpt : string option, kind : lookup_kind) : string option =
    let
      val hasSys = isSome sysOpt
      val normPubOpt = Option.map normalizePublicId pubOpt

      fun findSystem sys =
        let
          fun loop [] = NONE
            | loop ({entry = System (s1, s2), ...} :: rest) =
                if s1 = sys then SOME s2 else loop rest
            | loop (_ :: rest) = loop rest
        in loop (#scoped cat)
        end

      fun findPublic pub =
        let
          fun loop [] = NONE
            | loop ({entry = Public (p, sys), override, ...} :: rest) =
                if p = pub andalso (not hasSys orelse override) then SOME sys
                else loop rest
            | loop (_ :: rest) = loop rest
        in loop (#scoped cat)
        end

      fun findDelegate pub =
        let
          (* OASIS TR 9401: longest matching prefix wins; respects OVERRIDE. *)
          val matches =
            List.filter (fn (pfx, ovr, _) => (not hasSys orelse ovr) andalso String.isPrefix pfx pub)
              (#delegates cat)
          val sorted =
            ListSort.sort (fn ((a, _, _), (b, _, _)) => Int.compare (String.size b, String.size a)) matches
          fun tryList [] = NONE
            | tryList ((_, _, subcat) :: rest) =
                (case resolveInOne (subcat, SOME pub, sysOpt, LookupPublic pub) of
                   SOME r => SOME r
                 | NONE => tryList rest)
        in tryList sorted
        end

      val normDtdDeclPub =
        case kind of
          LookupDtdDecl pub => SOME (normalizePublicId pub)
        | _ => NONE

      fun findByKind () =
        let
          fun loop [] = NONE
            | loop ({entry = e, override, ...} :: rest) =
                let
                  val allow = not hasSys orelse override
                in
                  case (kind, e) of
                    (LookupEntity nm, Entity (n, s)) => if allow andalso n = nm then SOME s else loop rest
                  | (LookupDoctype nm, Doctype (n, s)) =>
                      if allow andalso Ascii.eqIgnoreCase (n, nm) then SOME s else loop rest
                  | (LookupLinktype nm, Linktype (n, s)) =>
                      if allow andalso Ascii.eqIgnoreCase (n, nm) then SOME s else loop rest
                  | (LookupNotation nm, Notation (n, s)) =>
                      if allow andalso Ascii.eqIgnoreCase (n, nm) then SOME s else loop rest
                  | (LookupSgmlDecl, SgmlDecl s) => SOME s
                  | (LookupDtdDecl _, DtdDecl (p, s)) =>
                      if SOME p = normDtdDeclPub then SOME s else loop rest
                  | (LookupDocument, Document s) => SOME s
                  | _ => loop rest
                end
        in loop (#scoped cat)
        end

      fun direct () =
        case kind of
          LookupSystem sys => findSystem sys
        | LookupSgmlDecl => findByKind ()
        | LookupDtdDecl _ => findByKind ()
        | LookupDocument => findByKind ()
        | LookupPublic pub =>
            let val np = normalizePublicId pub
            in
              case (case sysOpt of SOME s => findSystem s | NONE => NONE) of
                SOME r => SOME r
              | NONE =>
                  (case findPublic np of
                     SOME r => SOME r
                   | NONE => findDelegate np)
            end
        | _ =>
            let
              val r1 = case sysOpt of SOME s => findSystem s | NONE => NONE
            in
              case r1 of
                SOME r => SOME r
              | NONE =>
                  let
                    val r2 =
                      case normPubOpt of
                        SOME np =>
                          (case findPublic np of
                             SOME r => SOME r
                           | NONE => findDelegate np)
                      | NONE => NONE
                  in
                    case r2 of
                      SOME r => SOME r
                    | NONE => findByKind ()
                  end
            end

      fun searchSubs [] = NONE
        | searchSubs (sub :: rest) =
            (case resolveInOne (sub, pubOpt, sysOpt, kind) of
               SOME r => SOME r
             | NONE => searchSubs rest)
    in
      case direct () of
        SOME r => SOME r
      | NONE => searchSubs (#subCatalogs cat)
    end

  fun resolve (cat : catalog) {publicId, systemId, kind} =
    resolveInOne (cat, publicId, systemId, kind)

  (* Offline ISO 8879:1986 / ISO 9573-13 / W3C entity-set bridge over lib/entities *)
  val isoEntityPublicMap : (string * Entities.set) list = [
    ("Added Latin 1", Entities.IsoLat1),
    ("Added Latin 2", Entities.IsoLat2),
    ("Numeric and Special Graphic", Entities.IsoNum),
    ("Publishing", Entities.IsoPub),
    ("General Technical", Entities.IsoTech),
    ("Diacritical Marks", Entities.IsoDia),
    ("Box and Line Drawing", Entities.IsoBox),
    ("Greek Letters", Entities.IsoGrk1),
    ("Monotoniko Greek", Entities.IsoGrk2),
    ("Greek Symbols", Entities.IsoGrk3),
    ("Alternative Greek Symbols", Entities.IsoGrk4),
    ("Russian Cyrillic", Entities.IsoCyr1),
    ("Non-Russian Cyrillic", Entities.IsoCyr2),
    ("Added Math Symbols: Arrow Relations", Entities.IsoAmsA),
    ("Added Math Symbols: Binary Operators", Entities.IsoAmsB),
    ("Added Math Symbols: Delimiters", Entities.IsoAmsC),
    ("Added Math Symbols: Negated Relations", Entities.IsoAmsN),
    ("Added Math Symbols: Ordinary", Entities.IsoAmsO),
    ("Added Math Symbols: Relations", Entities.IsoAmsR),
    ("Latin 1", Entities.Xhtml1Lat1),
    ("Symbols", Entities.Xhtml1Symbol),
    ("Special", Entities.Xhtml1Special)
  ]

  fun resolveIsoEntities (pubId : string) : Entities.set option =
    let val norm = normalizePublicId pubId
    in
      case Entities.resolveCatalog {publicId = SOME norm, systemId = ""} of
        SOME s => SOME s
      | NONE =>
          let
            fun find [] = NONE
              | find ((frag, s) :: rest) =
                  if String.isSubstring frag norm then SOME s else find rest
          in
            if String.isSubstring "//ENTITIES " norm then find isoEntityPublicMap
            else NONE
          end
    end
end
