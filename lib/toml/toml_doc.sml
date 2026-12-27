(* Lossless dual physical/logical span-preserving CST document editor (M6 & M7). *)

(* Implements: TOML_DOC *)
structure TomlDoc : TOML_DOC =
struct
  type doc = TomlCst.doc
  datatype table_form = datatype TomlCst.table_form
  datatype array_layout = datatype TomlCst.array_layout
  type diff_stats = TomlCst.diff_stats

  fun patchErr (cat, code, msg) =
    raise TomlPos.TomlError {
      category = cat,
      code = code,
      message = msg,
      span = TomlPos.emptySpan,
      context = NONE
    }

  val parseWith = TomlCst.parseWith
  fun parse s = parseWith TomlConfig.default s
  fun parseBytes cfg bytes = parseWith cfg (Byte.bytesToString bytes)

  fun readFileBytes (cfg : TomlConfig.config, path : string) : Word8Vector.vector =
    (case #maxInputBytes (TomlConfig.limitsOf cfg) of
       SOME m => FileIo.readBytesBounded (IntInf.fromInt m, path)
     | NONE => FileIo.readBytes path)
    handle FileIo.FileTooLarge {limit, ...} =>
             patchErr (TomlPos.Limit, "L001", "input exceeds maxInputBytes limit (" ^ IntInf.toString limit ^ ")")
         | IO.Io {name, ...} => patchErr (TomlPos.Io, "IO01", "cannot open file: " ^ name)
         | OS.SysErr (msg, _) => patchErr (TomlPos.Io, "IO01", "cannot open file " ^ path ^ ": " ^ msg)

  fun atomicWriteBytes (path : string, bytes : Word8Vector.vector) : unit =
    FileIo.writeBytesAtomic (path, bytes)
    handle IO.Io {name, ...} => patchErr (TomlPos.Io, "IO04", "atomic write failed for " ^ name)
         | OS.SysErr (msg, _) => patchErr (TomlPos.Io, "IO04", "atomic write failed for " ^ path ^ ": " ^ msg)

  fun parseFile cfg path =
    let
      val cfg' =
        case TomlConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => TomlConfig.withSourceName (SOME path) cfg
    in
      parseBytes cfg' (readFileBytes (cfg', path))
    end

  fun fromValue opts v =
    let
      val s = Toml.encodeWith opts v
      val cfg = TomlConfig.withVersion (#version opts) TomlConfig.default
    in
      parseWith cfg s
    end

  val toString = TomlCst.toString
  val toBytes = TomlCst.toBytes
  val diffStats = TomlCst.diffStats

  fun toValue (d : doc) : Toml.value =
    Toml.parseWith (#cfg d) (toString d)

  fun get (d, p) = TomlPath.get (p, toValue d)
  fun exists (d, p) = TomlPath.exists (p, toValue d)

  fun keys (d, p) =
    case get (d, p) of
      SOME v => Toml.keys v
    | NONE => []

  val set = TomlCst.set
  val delete = TomlCst.delete

  fun modify (d, p, f) =
    case get (d, p) of
      SOME oldV => set (d, p, f oldV)
    | NONE => patchErr (TomlPos.Patch, "PT15", "path not found for modify: " ^ TomlPath.toString p)

  fun insertAround (beforeFlag : bool, d : doc, tblPath : TomlPath.path, existingKey : string, newKey : string, v : Toml.value) : doc =
    let
      val () = if TomlPath.isConcrete tblPath then () else patchErr (TomlPos.Path, "PT06", "insert requires concrete table path")
      val () = TomlEmitter.validateUtf8 newKey
      val () =
        if exists (d, TomlPath.child (tblPath, newKey)) then
          patchErr (TomlPos.DuplicateKey, "PT29", "duplicate key on insert: " ^ newKey)
        else ()
      val tblSegs = TomlPath.segments tblPath
      val targetSegs = tblSegs @ [TomlPath.Key existingKey]
      val nl = #defaultLineEnding d
      fun patchSecs [] = NONE
        | patchSecs (sec :: rest) =
            let
              fun patchEntries [] = NONE
                | patchEntries (e :: es) =
                    if TomlCst.entryFullPath (sec, e) = targetSegs then
                      let
                        val prefixParts =
                          case List.rev (#keyParts e) of
                            _ :: prefRev => List.rev prefRev
                          | [] => []
                        val newEnt = TomlCst.buildFreshEntry (d, #indent e, prefixParts @ [newKey], v)
                        val eWithNl =
                          if not beforeFlag andalso String.size (#lineEnding e) = 0 then
                            {cleanLineSpan = NONE, headerTrivia = #headerTrivia e, indent = #indent e,
                             keyParts = #keyParts e, keyRaw = #keyRaw e, eqRaw = #eqRaw e,
                             value = #value e, wsBeforeComment = #wsBeforeComment e,
                             inlineComment = #inlineComment e, lineEnding = nl}
                          else e
                      in
                        if beforeFlag then SOME (newEnt :: e :: es)
                        else SOME (eWithNl :: newEnt :: es)
                      end
                    else Option.map (fn es' => e :: es') (patchEntries es)
            in
              case patchEntries (#entries sec) of
                SOME entries' =>
                  SOME ({id = #id sec, cleanSectionSpan = NONE, kind = #kind sec,
                         logicalPath = #logicalPath sec, entries = entries'} :: rest)
              | NONE => Option.map (fn r => sec :: r) (patchSecs rest)
            end
    in
      case patchSecs (#sections d) of
        SOME secs' => TomlCst.withDocSections (d, secs', 1, 0)
      | NONE => patchErr (TomlPos.Patch, "PT16", "anchor key not found for insert: " ^ existingKey)
    end

  fun insertBefore (d, tblPath, existingKey, newKey, v) =
    insertAround (true, d, tblPath, existingKey, newKey, v)

  fun insertAfter (d, tblPath, existingKey, newKey, v) =
    insertAround (false, d, tblPath, existingKey, newKey, v)

  fun renameKey (d : doc, tblPath : TomlPath.path, oldKey : string, newKey : string) : doc =
    let
      val () = if TomlPath.isConcrete tblPath then () else patchErr (TomlPos.Path, "PT06", "renameKey requires concrete table path")
      val tblSegs = TomlPath.segments tblPath
      val targetSegs = tblSegs @ [TomlPath.Key oldKey]
      val () = TomlEmitter.validateUtf8 newKey
      val () =
        if newKey <> oldKey andalso exists (d, TomlPath.child (tblPath, newKey)) then
          patchErr (TomlPos.DuplicateKey, "PT29", "duplicate key on renameKey: " ^ newKey)
        else ()
      fun patchSecs [] = NONE
        | patchSecs (sec :: rest) =
            let
              fun patchEntries [] = NONE
                | patchEntries (e :: es) =
                    if TomlCst.entryFullPath (sec, e) = targetSegs then
                      let
                        val prefixParts =
                          case List.rev (#keyParts e) of
                            _ :: prefRev => List.rev prefRev
                          | [] => []
                        val newParts = prefixParts @ [newKey]
                        val updatedE : TomlCst.cst_entry = {
                          cleanLineSpan = NONE,
                          headerTrivia = #headerTrivia e,
                          indent = #indent e,
                          keyParts = newParts,
                          keyRaw = TomlEmitter.formatDottedKey newParts,
                          eqRaw = #eqRaw e,
                          value = #value e,
                          wsBeforeComment = #wsBeforeComment e,
                          inlineComment = #inlineComment e,
                          lineEnding = #lineEnding e
                        }
                      in
                        SOME (updatedE :: es)
                      end
                    else Option.map (fn es' => e :: es') (patchEntries es)
            in
              case patchEntries (#entries sec) of
                SOME entries' =>
                  SOME ({id = #id sec, cleanSectionSpan = NONE, kind = #kind sec,
                         logicalPath = #logicalPath sec, entries = entries'} :: rest)
              | NONE => Option.map (fn r => sec :: r) (patchSecs rest)
            end
    in
      case patchSecs (#sections d) of
        SOME secs' => TomlCst.withDocSections (d, secs', 0, 0)
      | NONE =>
          (* Fallback: rename inside an inline table *)
          (case get (d, TomlPath.child (tblPath, oldKey)) of
             SOME oldV => set (delete (d, TomlPath.child (tblPath, oldKey)), TomlPath.child (tblPath, newKey), oldV)
           | NONE => patchErr (TomlPos.Patch, "PT17", "key not found for renameKey: " ^ oldKey))
    end

  fun mergeTable (d : doc, tblPath : TomlPath.path, entries : Toml.table) : doc =
    List.foldl (fn ((k, v), acc) => set (acc, TomlPath.child (tblPath, k), v)) d entries

  fun insertEntriesInParentOrRoot (d : doc, ks : string list, mkEntries : string * string list -> TomlCst.cst_entry list) : doc =
    let
      val nl = #defaultLineEnding d
      val (parentKs, lastK) =
        case List.rev ks of
          [] => patchErr (TomlPos.Patch, "PT26", "empty table key path")
        | l :: pRev => (List.rev pRev, l)
      val parentSegs = List.map TomlPath.Key parentKs
      fun tryInParent [] = NONE
        | tryInParent (sec :: rest) =
            if #logicalPath sec = parentSegs then
              let
                val ind = TomlCst.detectSectionIndent sec
                val fixed = TomlCst.ensureSectionEndsWithNl (nl, sec)
                val ents = mkEntries (ind, [lastK])
              in
                SOME ({id = #id fixed, cleanSectionSpan = NONE, kind = #kind fixed,
                       logicalPath = #logicalPath fixed, entries = #entries fixed @ ents} :: rest,
                      List.length ents)
              end
            else Option.map (fn (r, cnt) => (sec :: r, cnt)) (tryInParent rest)
    in
      case tryInParent (#sections d) of
        SOME (secs', cnt) => TomlCst.withDocSections (d, secs', cnt, 0)
      | NONE =>
          (case #sections d of
             rootSec :: rest =>
               let
                 val ind = TomlCst.detectSectionIndent rootSec
                 val fixed = TomlCst.ensureSectionEndsWithNl (nl, rootSec)
                 val ents = mkEntries (ind, ks)
               in
                 TomlCst.withDocSections (d,
                   {id = #id fixed, cleanSectionSpan = NONE, kind = #kind fixed,
                    logicalPath = #logicalPath fixed, entries = #entries fixed @ ents} :: rest,
                   List.length ents, 0)
               end
           | [] => d)
    end

  fun hasParentEntryOrInline (d : doc, ks : string list) : bool =
    case List.rev ks of
      [] => false
    | [_] => false
    | _ :: pRev =>
        let val parentSegs = List.map TomlPath.Key (List.rev pRev) in
          List.exists (fn sec =>
            List.exists (fn e =>
              TomlCst.isPrefix (TomlCst.entryFullPath (sec, e), parentSegs)) (#entries sec))
            (#sections d)
        end

  fun ensureTable (d : doc, tblPath : TomlPath.path, form : table_form) : doc =
    if exists (d, tblPath) then
      case get (d, tblPath) of
        SOME (Toml.Table _) => d
      | _ => patchErr (TomlPos.Patch, "PT18", "existing value at path is not a table")
    else
      let
        val segs = TomlPath.segments tblPath
        val nl = #defaultLineEnding d
      in
        case form of
          StandardHeader => set (d, tblPath, Toml.Table [])
        | DottedKeys => set (d, tblPath, Toml.Table [])
        | InlineTable =>
            (case TomlCst.allKeys segs of
               SOME ks =>
                 if List.null ks then d
                 else if hasParentEntryOrInline (d, ks) then set (d, tblPath, Toml.Table [])
                 else
                   insertEntriesInParentOrRoot (d, ks, fn (ind, keyParts) =>
                     [{cleanLineSpan = NONE, headerTrivia = "", indent = ind,
                       keyParts = keyParts, keyRaw = TomlEmitter.formatDottedKey keyParts,
                       eqRaw = " = ", value = TomlCst.DirtyScalar {rendered = "{}", value = Toml.Table []},
                       wsBeforeComment = "", inlineComment = NONE, lineEnding = nl}])
             | NONE => set (d, tblPath, Toml.Table []))
        | MultilineInlineTable =>
            let
              val () =
                case TomlConfig.versionOf (#cfg d) of
                  TomlConfig.V1_1 => ()
                | TomlConfig.V1_0 => patchErr (TomlPos.VersionError, "V104", "MultilineInlineTable requires TOML 1.1.0")
            in
              case TomlCst.allKeys segs of
                SOME ks =>
                  if List.null ks then d
                  else
                    insertEntriesInParentOrRoot (d, ks, fn (ind, keyParts) =>
                      [{cleanLineSpan = NONE, headerTrivia = "", indent = ind,
                        keyParts = keyParts, keyRaw = TomlEmitter.formatDottedKey keyParts,
                        eqRaw = " = ",
                        value = TomlCst.DirtyInlineTable {multiline = true, indent = ind, trailingComma = true, entries = []},
                        wsBeforeComment = "", inlineComment = NONE, lineEnding = nl}])
              | NONE => set (d, tblPath, Toml.Table [])
            end
      end

  fun appendArray (d : doc, arrPath : TomlPath.path, v : Toml.value) : doc =
    set (d, TomlPath.append arrPath, v)

  fun insertArrayAt (d : doc, arrPath : TomlPath.path, idx : int, v : Toml.value) : doc =
    let
      val () = if TomlPath.isConcrete arrPath then () else patchErr (TomlPos.Path, "PT06", "insertArrayAt requires concrete path")
      val segs = TomlPath.segments arrPath
      fun patchVal (indent, cv) =
        let
          val expanded =
            case cv of
              TomlCst.CleanVal {span = (lo, hi), value = Toml.Array _} =>
                TomlCst.expandCleanArray (#cfg d, #source d, lo, hi, indent)
            | TomlCst.DirtyArray _ => cv
            | _ => patchErr (TomlPos.Patch, "PT01", "target is not an array")
        in
          case expanded of
            TomlCst.DirtyArray {layout, indent = ind, trailingComma, items} =>
              let
                val n = List.length items
                val pos = if idx < 0 then Int.max (0, n + idx + 1) else Int.min (n, idx)
                val newItem : TomlCst.cst_arr_item = {
                  leadingTrivia = "",
                  value = TomlCst.makeFreshVal (d, v),
                  inlineComment = NONE
                }
                fun ins (0, xs) = newItem :: xs
                  | ins (_, []) = [newItem]
                  | ins (k, x :: xs) = x :: ins (k - 1, xs)
              in
                TomlCst.DirtyArray {layout = layout, indent = ind, trailingComma = trailingComma, items = ins (pos, items)}
              end
          | _ => patchErr (TomlPos.Patch, "PT01", "expected array")
        end

      fun patchSecs [] = NONE
        | patchSecs (sec :: rest) =
            let
              fun patchEntries [] = NONE
                | patchEntries (e :: es) =
                    if TomlCst.entryFullPath (sec, e) = segs then
                      SOME ({
                        cleanLineSpan = NONE, headerTrivia = #headerTrivia e, indent = #indent e,
                        keyParts = #keyParts e, keyRaw = #keyRaw e, eqRaw = #eqRaw e,
                        value = patchVal (#indent e, #value e),
                        wsBeforeComment = #wsBeforeComment e, inlineComment = #inlineComment e,
                        lineEnding = #lineEnding e
                      } :: es)
                    else Option.map (fn es' => e :: es') (patchEntries es)
            in
              case patchEntries (#entries sec) of
                SOME es' =>
                  SOME ({id = #id sec, cleanSectionSpan = NONE, kind = #kind sec,
                         logicalPath = #logicalPath sec, entries = es'} :: rest)
              | NONE => Option.map (fn r => sec :: r) (patchSecs rest)
            end
    in
      case patchSecs (#sections d) of
        SOME secs' => TomlCst.withDocSections (d, secs', 1, 0)
      | NONE =>
          (* Fallback for nested arrays inside arrays/inline tables *)
          (case get (d, arrPath) of
             SOME (Toml.Array xs) =>
               let
                 val n = List.length xs
                 val pos = if idx < 0 then Int.max (0, n + idx + 1) else Int.min (n, idx)
                 fun ins (0, ys) = v :: ys
                   | ins (_, []) = [v]
                   | ins (k, y :: ys) = y :: ins (k - 1, ys)
               in
                 set (d, arrPath, Toml.Array (ins (pos, xs)))
               end
           | _ => patchErr (TomlPos.Patch, "PT01", "array path not found: " ^ TomlPath.toString arrPath))
    end

  fun prependArray (d, arrPath, v) = insertArrayAt (d, arrPath, 0, v)

  fun appendTable (d : doc, aotPath : TomlPath.path, tbl : Toml.table) : doc =
    let
      val () = if TomlPath.isConcrete aotPath then () else patchErr (TomlPos.Path, "PT06", "appendTable requires concrete path")
      val segs = TomlPath.segments aotPath
      val aotKeys =
        case TomlCst.allKeys segs of
          SOME ks => if List.null ks then patchErr (TomlPos.Patch, "PT19", "empty array-of-tables path") else ks
        | NONE => patchErr (TomlPos.Patch, "PT19", "array-of-tables path must contain only keys")
      val nl = #defaultLineEnding d
      val secs = #sections d

      (* Find last section whose logicalPath begins with segs (including subtables of last AoT element) *)
      fun findLast (i, lastMatch, maxIdx, []) = (lastMatch, maxIdx)
        | findLast (i, lastMatch, maxIdx, (sec : TomlCst.cst_section) :: rest) =
            case TomlCst.dropPrefix (segs, #logicalPath sec) of
              SOME (TomlPath.Index idx :: _) =>
                findLast (i + 1, SOME i, Int.max (maxIdx, idx), rest)
            | _ => findLast (i + 1, lastMatch, maxIdx, rest)

      val (lastPosOpt, maxIdx) = findLast (0, NONE, ~1, secs)
      val () = TomlCst.checkTableKvs tbl
      val () =
        if not (isSome lastPosOpt) andalso exists (d, aotPath) then
          patchErr (TomlPos.TableRedefinition, "PT28", "cannot append [[table]] to existing non-array-of-tables path: " ^ TomlPath.toString aotPath)
        else ()
      val newElemIdx = maxIdx + 1
      val nonEmptyBefore = TomlCst.isDocNonEmpty d
      val newEntries = List.map (fn (k, v) => TomlCst.buildFreshEntry (d, "", [k], v)) tbl
      val newSec : TomlCst.cst_section = {
        id = TomlCst.maxSectionId secs + 1,
        cleanSectionSpan = NONE,
        kind = TomlCst.ArrayTableSection {
          cleanHeaderSpan = NONE,
          headerTrivia = if nonEmptyBefore then nl else "",
          indent = "",
          path = aotKeys,
          elemIndex = newElemIdx,
          headerRaw = "[[" ^ TomlEmitter.formatDottedKey aotKeys ^ "]]",
          wsBeforeComment = "",
          inlineComment = NONE,
          headerLineEnding = nl
        },
        logicalPath = segs @ [TomlPath.Index newElemIdx],
        entries = newEntries
      }
      val newSecs =
        case lastPosOpt of
          SOME pos =>
            let
              fun ins (_, []) = [newSec]
                | ins (i, s :: rs) =
                    if i = pos then TomlCst.ensureSectionEndsWithNl (nl, s) :: newSec :: rs
                    else s :: ins (i + 1, rs)
            in
              ins (0, secs)
            end
        | NONE =>
            let
              val revSecs = List.rev secs
              val fixed =
                case revSecs of
                  [] => []
                | last :: earlier => List.rev (TomlCst.ensureSectionEndsWithNl (nl, last) :: earlier)
            in
              fixed @ [newSec]
            end
    in
      TomlCst.withDocSections (d, newSecs, 1, 0)
    end

  fun deleteTableAt (d : doc, aotPath : TomlPath.path, idx : int) : doc =
    let
      val segs = TomlPath.segments aotPath
      val cnt = TomlCst.countAotAt (#sections d, segs)
      val normIdx =
        if idx < 0 andalso cnt > 0 then
          let val k = cnt + idx in
            if k < 0 then patchErr (TomlPos.Patch, "PT02", "array-of-tables index out of bounds")
            else k
          end
        else idx
      val target = TomlPath.index (aotPath, normIdx)
      val d1 = delete (d, target)
      (* Re-index logicalPath indices > normIdx down by 1 for remaining AoT elements *)
      fun reindexSegs lp =
        case TomlCst.dropPrefix (segs, lp) of
          SOME (TomlPath.Index k :: rest) =>
            if k > normIdx then segs @ (TomlPath.Index (k - 1) :: rest) else lp
        | _ => lp
      fun reindexKind kind =
        case kind of
          TomlCst.ArrayTableSection r =>
            if #path r = (case TomlCst.allKeys segs of SOME ks => ks | NONE => [])
               andalso #elemIndex r > normIdx then
              TomlCst.ArrayTableSection {
                cleanHeaderSpan = #cleanHeaderSpan r, headerTrivia = #headerTrivia r,
                indent = #indent r, path = #path r, elemIndex = #elemIndex r - 1,
                headerRaw = #headerRaw r, wsBeforeComment = #wsBeforeComment r,
                inlineComment = #inlineComment r, headerLineEnding = #headerLineEnding r
              }
            else kind
        | _ => kind
      val secs' =
        List.map (fn sec =>
          {id = #id sec, cleanSectionSpan = #cleanSectionSpan sec,
           kind = reindexKind (#kind sec), logicalPath = reindexSegs (#logicalPath sec),
           entries = #entries sec}) (#sections d1)
    in
      TomlCst.withDocSections (d1, secs', 0, 0)
    end

  (* ---- Comment helpers ---- *)
  fun extractCommentLines (trivia : string) : string option =
    let
      val ls = String.fields (fn c => c = #"\n") (String.translate (fn #"\r" => "" | c => String.str c) trivia)
      val cmts =
        List.mapPartial (fn l =>
          let
            val trimmed = Substring.dropl (fn c => c = #" " orelse c = #"\t") (Substring.full l)
          in
            if Substring.size trimmed > 0 andalso Substring.sub (trimmed, 0) = #"#" then
              let
                val body = Substring.string (Substring.triml 1 trimmed)
                val clean =
                  if String.size body > 0 andalso String.sub (body, 0) = #" " then
                    String.extract (body, 1, NONE)
                  else body
              in
                SOME clean
              end
            else NONE
          end) ls
    in
      if List.null cmts then NONE else SOME (String.concatWith "\n" cmts)
    end

  val keepLeadingBlanks = TomlCst.keepLeadingBlanks
  val formatHeaderCommentBlock = TomlCst.formatHeaderCommentBlock

  fun trimLeadingSpace (s : string) : string =
    if String.size s > 0 andalso String.sub (s, 0) = #" " then String.extract (s, 1, NONE) else s

  fun headerComment (d : doc, p : TomlPath.path) : string option =
    let
      val segs = TomlPath.segments p
      fun find [] = NONE
        | find (sec :: rest) =
            if #logicalPath sec = segs andalso not (List.null segs) then
              (case #kind sec of
                 TomlCst.StandardSection r => extractCommentLines (#headerTrivia r)
               | TomlCst.ArrayTableSection r => extractCommentLines (#headerTrivia r)
               | TomlCst.RootSection => NONE)
            else
              case List.find (fn e => TomlCst.entryFullPath (sec, e) = segs) (#entries sec) of
                SOME e => extractCommentLines (#headerTrivia e)
              | NONE => find rest
    in
      if List.null segs then
        (case #sections d of
           sec :: _ =>
             (case #entries sec of
                e :: _ => extractCommentLines (#headerTrivia e)
              | [] => extractCommentLines (#footerTrivia d))
         | [] => NONE)
      else find (#sections d)
    end

  fun setHeaderComment (d : doc, p : TomlPath.path, cmtOpt : string option) : doc =
    let
      val () = Option.app (TomlEmitter.validateCommentText true) cmtOpt
      val segs = TomlPath.segments p
      val nl = #defaultLineEnding d
      fun patch [] = NONE
        | patch (sec :: rest) =
            if #logicalPath sec = segs andalso not (List.null segs) then
              let
                val newKind =
                  case #kind sec of
                    TomlCst.StandardSection r =>
                      let
                        val blanks = keepLeadingBlanks (#headerTrivia r, nl)
                        val newTriv = blanks ^ formatHeaderCommentBlock (#indent r, nl, cmtOpt)
                      in
                        TomlCst.StandardSection {
                          cleanHeaderSpan = NONE, headerTrivia = newTriv, indent = #indent r,
                          path = #path r, headerRaw = #headerRaw r, wsBeforeComment = #wsBeforeComment r,
                          inlineComment = #inlineComment r, headerLineEnding = #headerLineEnding r
                        }
                      end
                  | TomlCst.ArrayTableSection r =>
                      let
                        val blanks = keepLeadingBlanks (#headerTrivia r, nl)
                        val newTriv = blanks ^ formatHeaderCommentBlock (#indent r, nl, cmtOpt)
                      in
                        TomlCst.ArrayTableSection {
                          cleanHeaderSpan = NONE, headerTrivia = newTriv, indent = #indent r,
                          path = #path r, elemIndex = #elemIndex r, headerRaw = #headerRaw r,
                          wsBeforeComment = #wsBeforeComment r, inlineComment = #inlineComment r,
                          headerLineEnding = #headerLineEnding r
                        }
                      end
                  | TomlCst.RootSection => TomlCst.RootSection
              in
                SOME ({id = #id sec, cleanSectionSpan = NONE, kind = newKind,
                       logicalPath = #logicalPath sec, entries = #entries sec} :: rest)
              end
            else
              let
                fun patchEnt [] = NONE
                  | patchEnt (e :: es) =
                      if TomlCst.entryFullPath (sec, e) = segs then
                        let
                          val blanks = keepLeadingBlanks (#headerTrivia e, nl)
                          val newTriv = blanks ^ formatHeaderCommentBlock (#indent e, nl, cmtOpt)
                        in
                          SOME ({cleanLineSpan = NONE, headerTrivia = newTriv, indent = #indent e,
                                 keyParts = #keyParts e, keyRaw = #keyRaw e, eqRaw = #eqRaw e,
                                 value = #value e, wsBeforeComment = #wsBeforeComment e,
                                 inlineComment = #inlineComment e, lineEnding = #lineEnding e} :: es)
                        end
                      else Option.map (fn es' => e :: es') (patchEnt es)
              in
                case patchEnt (#entries sec) of
                  SOME es' =>
                    SOME ({id = #id sec, cleanSectionSpan = NONE, kind = #kind sec,
                           logicalPath = #logicalPath sec, entries = es'} :: rest)
                | NONE => Option.map (fn r => sec :: r) (patch rest)
              end
    in
      if List.null segs then
        case #sections d of
          rootSec :: rest =>
            (case #entries rootSec of
               e :: es =>
                 let
                   val blanks = keepLeadingBlanks (#headerTrivia e, nl)
                   val newTriv = blanks ^ formatHeaderCommentBlock (#indent e, nl, cmtOpt)
                   val e' = {cleanLineSpan = NONE, headerTrivia = newTriv, indent = #indent e,
                             keyParts = #keyParts e, keyRaw = #keyRaw e, eqRaw = #eqRaw e,
                             value = #value e, wsBeforeComment = #wsBeforeComment e,
                             inlineComment = #inlineComment e, lineEnding = #lineEnding e}
                   val root' = {id = #id rootSec, cleanSectionSpan = NONE, kind = #kind rootSec,
                                logicalPath = #logicalPath rootSec, entries = e' :: es}
                 in
                   TomlCst.withDocSections (d, root' :: rest, 0, 0)
                 end
             | [] =>
                 (case rest of
                    firstSec :: tailSecs =>
                      let
                        val newKind =
                          case #kind firstSec of
                            TomlCst.StandardSection r =>
                              let val newTriv = keepLeadingBlanks (#headerTrivia r, nl) ^ formatHeaderCommentBlock (#indent r, nl, cmtOpt) in
                                TomlCst.StandardSection {cleanHeaderSpan = NONE, headerTrivia = newTriv, indent = #indent r,
                                                         path = #path r, headerRaw = #headerRaw r, wsBeforeComment = #wsBeforeComment r,
                                                         inlineComment = #inlineComment r, headerLineEnding = #headerLineEnding r}
                              end
                          | TomlCst.ArrayTableSection r =>
                              let val newTriv = keepLeadingBlanks (#headerTrivia r, nl) ^ formatHeaderCommentBlock (#indent r, nl, cmtOpt) in
                                TomlCst.ArrayTableSection {cleanHeaderSpan = NONE, headerTrivia = newTriv, indent = #indent r,
                                                           path = #path r, elemIndex = #elemIndex r, headerRaw = #headerRaw r,
                                                           wsBeforeComment = #wsBeforeComment r, inlineComment = #inlineComment r,
                                                           headerLineEnding = #headerLineEnding r}
                              end
                          | TomlCst.RootSection => TomlCst.RootSection
                        val first' = {id = #id firstSec, cleanSectionSpan = NONE, kind = newKind,
                                      logicalPath = #logicalPath firstSec, entries = #entries firstSec}
                      in
                        TomlCst.withDocSections (d, rootSec :: first' :: tailSecs, 0, 0)
                      end
                  | [] =>
                      {cfg = #cfg d, source = #source d, bomBytes = #bomBytes d, defaultLineEnding = nl,
                       sections = #sections d, footerTrivia = formatHeaderCommentBlock ("", nl, cmtOpt),
                       footerSpan = NONE, insertedCount = #insertedCount d, deletedCount = #deletedCount d}))
        | [] =>
            {cfg = #cfg d, source = #source d, bomBytes = #bomBytes d, defaultLineEnding = nl,
             sections = [], footerTrivia = formatHeaderCommentBlock ("", nl, cmtOpt),
             footerSpan = NONE, insertedCount = #insertedCount d, deletedCount = #deletedCount d}
      else
        case patch (#sections d) of
          SOME secs' => TomlCst.withDocSections (d, secs', 0, 0)
        | NONE => patchErr (TomlPos.Patch, "PT20", "path not found for setHeaderComment: " ^ TomlPath.toString p)
    end

  fun inlineComment (d : doc, p : TomlPath.path) : string option =
    let
      val segs = TomlPath.segments p
      fun find [] = NONE
        | find (sec :: rest) =
            if #logicalPath sec = segs andalso not (List.null segs) then
              (case #kind sec of
                 TomlCst.StandardSection r => Option.map trimLeadingSpace (#inlineComment r)
               | TomlCst.ArrayTableSection r => Option.map trimLeadingSpace (#inlineComment r)
               | TomlCst.RootSection => NONE)
            else
              case List.find (fn e => TomlCst.entryFullPath (sec, e) = segs) (#entries sec) of
                SOME e => Option.map trimLeadingSpace (#inlineComment e)
              | NONE => find rest
    in
      find (#sections d)
    end

  fun setInlineComment (d : doc, p : TomlPath.path, cmtOpt : string option) : doc =
    let
      val () = Option.app (TomlEmitter.validateCommentText false) cmtOpt
      val segs = TomlPath.segments p
      val (ws, stored) =
        case cmtOpt of
          NONE => ("", NONE)
        | SOME c => ("  ", SOME (" " ^ c))
      fun patch [] = NONE
        | patch (sec :: rest) =
            if #logicalPath sec = segs andalso not (List.null segs) then
              let
                val newKind =
                  case #kind sec of
                    TomlCst.StandardSection r =>
                      TomlCst.StandardSection {
                        cleanHeaderSpan = NONE, headerTrivia = #headerTrivia r, indent = #indent r,
                        path = #path r, headerRaw = #headerRaw r, wsBeforeComment = ws,
                        inlineComment = stored, headerLineEnding = #headerLineEnding r
                      }
                  | TomlCst.ArrayTableSection r =>
                      TomlCst.ArrayTableSection {
                        cleanHeaderSpan = NONE, headerTrivia = #headerTrivia r, indent = #indent r,
                        path = #path r, elemIndex = #elemIndex r, headerRaw = #headerRaw r,
                        wsBeforeComment = ws, inlineComment = stored, headerLineEnding = #headerLineEnding r
                      }
                  | TomlCst.RootSection => TomlCst.RootSection
              in
                SOME ({id = #id sec, cleanSectionSpan = NONE, kind = newKind,
                       logicalPath = #logicalPath sec, entries = #entries sec} :: rest)
              end
            else
              let
                fun patchEnt [] = NONE
                  | patchEnt (e :: es) =
                      if TomlCst.entryFullPath (sec, e) = segs then
                        SOME ({cleanLineSpan = NONE, headerTrivia = #headerTrivia e, indent = #indent e,
                               keyParts = #keyParts e, keyRaw = #keyRaw e, eqRaw = #eqRaw e,
                               value = #value e, wsBeforeComment = ws,
                               inlineComment = stored, lineEnding = #lineEnding e} :: es)
                      else Option.map (fn es' => e :: es') (patchEnt es)
              in
                case patchEnt (#entries sec) of
                  SOME es' =>
                    SOME ({id = #id sec, cleanSectionSpan = NONE, kind = #kind sec,
                           logicalPath = #logicalPath sec, entries = es'} :: rest)
                | NONE => Option.map (fn r => sec :: r) (patch rest)
              end
    in
      case patch (#sections d) of
        SOME secs' => TomlCst.withDocSections (d, secs', 0, 0)
      | NONE => patchErr (TomlPos.Patch, "PT21", "path not found for setInlineComment: " ^ TomlPath.toString p)
    end

  fun footerComment (d : doc) : string option =
    extractCommentLines (#footerTrivia d)

  fun setFooterComment (d : doc, cmtOpt : string option) : doc =
    let
      val () = Option.app (TomlEmitter.validateCommentText true) cmtOpt
      val nl = #defaultLineEnding d
      val newFooter =
        case cmtOpt of
          NONE => ""
        | SOME c => nl ^ formatHeaderCommentBlock ("", nl, SOME c)
    in
      {
        cfg = #cfg d,
        source = #source d,
        bomBytes = #bomBytes d,
        defaultLineEnding = nl,
        sections = #sections d,
        footerTrivia = newFooter,
        footerSpan = NONE,
        insertedCount = #insertedCount d,
        deletedCount = #deletedCount d
      }
    end

  (* ---- Presentation style updates ---- *)
  fun replaceEntryRendered (d : doc, p : TomlPath.path, renderFn : Toml.value -> TomlCst.cst_val) : doc =
    let
      val segs = TomlPath.segments p
      val curVal =
        case get (d, p) of
          SOME v => v
        | NONE => patchErr (TomlPos.Patch, "PT22", "path not found for style update: " ^ TomlPath.toString p)
      val newCstVal = renderFn curVal
      fun patch [] = NONE
        | patch (sec :: rest) =
            let
              fun patchEnt [] = NONE
                | patchEnt (e :: es) =
                    if TomlCst.entryFullPath (sec, e) = segs then
                      SOME ({cleanLineSpan = NONE, headerTrivia = #headerTrivia e, indent = #indent e,
                             keyParts = #keyParts e, keyRaw = #keyRaw e, eqRaw = #eqRaw e,
                             value = newCstVal, wsBeforeComment = #wsBeforeComment e,
                             inlineComment = #inlineComment e, lineEnding = #lineEnding e} :: es)
                    else Option.map (fn es' => e :: es') (patchEnt es)
            in
              case patchEnt (#entries sec) of
                SOME es' =>
                  SOME ({id = #id sec, cleanSectionSpan = NONE, kind = #kind sec,
                         logicalPath = #logicalPath sec, entries = es'} :: rest)
              | NONE => Option.map (fn r => sec :: r) (patch rest)
            end
    in
      case patch (#sections d) of
        SOME secs' => TomlCst.withDocSections (d, secs', 0, 0)
      | NONE => patchErr (TomlPos.Patch, "PT22", "style update requires direct key-value entry: " ^ TomlPath.toString p)
    end

  fun setStringStyle (d : doc, p : TomlPath.path, style : TomlStream.string_style) : doc =
    let
      val ver = TomlConfig.versionOf (#cfg d)
      val nl = #defaultLineEnding d
      val lexStyle =
        case style of
          TomlStream.Basic => TomlLexer.Basic
        | TomlStream.MultilineBasic => TomlLexer.MultilineBasic
        | TomlStream.Literal => TomlLexer.Literal
        | TomlStream.MultilineLiteral => TomlLexer.MultilineLiteral
    in
      replaceEntryRendered (d, p, fn v =>
        case v of
          Toml.String s =>
            TomlCst.DirtyScalar {
              rendered = TomlEmitter.formatStringWithStyle (ver, nl, lexStyle, s),
              value = v
            }
        | _ => patchErr (TomlPos.Patch, "PT23", "setStringStyle target is not a String"))
    end

  fun setIntRadix (d : doc, p : TomlPath.path, radix : TomlStream.int_radix) : doc =
    let
      val lexRadix =
        case radix of
          TomlStream.Decimal => TomlLexer.Decimal
        | TomlStream.Hex => TomlLexer.Hex
        | TomlStream.Octal => TomlLexer.Octal
        | TomlStream.Binary => TomlLexer.Binary
    in
      replaceEntryRendered (d, p, fn v =>
        case v of
          Toml.Int n =>
            TomlCst.DirtyScalar {
              rendered = TomlEmitter.formatIntRadix (lexRadix, n),
              value = v
            }
        | _ => patchErr (TomlPos.Patch, "PT24", "setIntRadix target is not an Int"))
    end

  fun setArrayLayout (d : doc, p : TomlPath.path, layout : array_layout) : doc =
    let
      val segs = TomlPath.segments p
      fun patch [] = NONE
        | patch (sec :: rest) =
            let
              fun patchEnt [] = NONE
                | patchEnt (e :: es) =
                    if TomlCst.entryFullPath (sec, e) = segs then
                      let
                        val ind = #indent e
                        val newVal =
                          case #value e of
                            TomlCst.CleanVal {span = (lo, hi), value = Toml.Array _} =>
                              (case TomlCst.expandCleanArray (#cfg d, #source d, lo, hi, ind) of
                                 TomlCst.DirtyArray {items, ...} =>
                                   TomlCst.DirtyArray {layout = layout, indent = ind, trailingComma = (layout = MultiLine), items = items}
                               | other => other)
                          | TomlCst.DirtyArray {items, ...} =>
                              TomlCst.DirtyArray {layout = layout, indent = ind, trailingComma = (layout = MultiLine), items = items}
                          | TomlCst.DirtyScalar {value = Toml.Array xs, ...} =>
                              TomlCst.DirtyArray {
                                layout = layout, indent = ind, trailingComma = (layout = MultiLine),
                                items = List.map (fn x => {leadingTrivia = "", value = TomlCst.makeFreshVal (d, x), inlineComment = NONE}) xs
                              }
                          | _ => patchErr (TomlPos.Patch, "PT25", "setArrayLayout target is not an Array")
                      in
                        SOME ({cleanLineSpan = NONE, headerTrivia = #headerTrivia e, indent = ind,
                               keyParts = #keyParts e, keyRaw = #keyRaw e, eqRaw = #eqRaw e,
                               value = newVal, wsBeforeComment = #wsBeforeComment e,
                               inlineComment = #inlineComment e, lineEnding = #lineEnding e} :: es)
                      end
                    else Option.map (fn es' => e :: es') (patchEnt es)
            in
              case patchEnt (#entries sec) of
                SOME es' =>
                  SOME ({id = #id sec, cleanSectionSpan = NONE, kind = #kind sec,
                         logicalPath = #logicalPath sec, entries = es'} :: rest)
              | NONE => Option.map (fn r => sec :: r) (patch rest)
            end
    in
      case patch (#sections d) of
        SOME secs' => TomlCst.withDocSections (d, secs', 0, 0)
      | NONE =>
          (case get (d, p) of
             SOME (Toml.Array _) => patchErr (TomlPos.Patch, "PT22", "style update requires direct key-value entry: " ^ TomlPath.toString p)
           | SOME _ => patchErr (TomlPos.Patch, "PT25", "setArrayLayout target is not an Array")
           | NONE => patchErr (TomlPos.Patch, "PT22", "path not found for style update: " ^ TomlPath.toString p))
    end

  fun setTableForm (d : doc, p : TomlPath.path, form : table_form) : doc =
    let
      val segs = TomlPath.segments p
      val kvs =
        case get (d, p) of
          SOME (Toml.Table kvs) => kvs
        | _ => patchErr (TomlPos.Patch, "PT26", "setTableForm target is not a Table")
      val ks =
        case TomlCst.allKeys segs of
          SOME xs => if List.null xs then patchErr (TomlPos.Patch, "PT26", "cannot change form of root table") else xs
        | NONE => patchErr (TomlPos.Patch, "PT26", "setTableForm requires key-only path")
      val () =
        case form of
          DottedKeys =>
            if List.null kvs then
              patchErr (TomlPos.Patch, "PT27", "cannot represent empty table as dotted keys")
            else ()
        | MultilineInlineTable =>
            (case TomlConfig.versionOf (#cfg d) of
               TomlConfig.V1_1 => ()
             | TomlConfig.V1_0 => patchErr (TomlPos.VersionError, "V104", "MultilineInlineTable requires TOML 1.1.0"))
        | _ => ()
      val dWithout = delete (d, p)
      val nl = #defaultLineEnding dWithout
    in
      case form of
        StandardHeader => set (dWithout, p, Toml.Table kvs)
      | InlineTable =>
          if hasParentEntryOrInline (dWithout, ks) then set (dWithout, p, Toml.Table kvs)
          else
            let
              val opts = TomlCst.emitConfigForDoc dWithout
              val rendered = TomlCst.renderTomlValInline opts (Toml.Table kvs)
            in
              insertEntriesInParentOrRoot (dWithout, ks, fn (ind, keyParts) =>
                [{cleanLineSpan = NONE, headerTrivia = "", indent = ind,
                  keyParts = keyParts, keyRaw = TomlEmitter.formatDottedKey keyParts, eqRaw = " = ",
                  value = TomlCst.DirtyScalar {rendered = rendered, value = Toml.Table kvs},
                  wsBeforeComment = "", inlineComment = NONE, lineEnding = nl}])
            end
      | MultilineInlineTable =>
          let
            val inlineEnts =
              List.map (fn (k, vv) => {
                leadingTrivia = "", keyParts = [k], keyRaw = TomlEmitter.formatKey k,
                eqRaw = " = ", value = TomlCst.makeFreshVal (dWithout, vv), inlineComment = NONE
              }) kvs
          in
            insertEntriesInParentOrRoot (dWithout, ks, fn (ind, keyParts) =>
              [{cleanLineSpan = NONE, headerTrivia = "", indent = ind,
                keyParts = keyParts, keyRaw = TomlEmitter.formatDottedKey keyParts, eqRaw = " = ",
                value = TomlCst.DirtyInlineTable {multiline = true, indent = ind, trailingComma = true, entries = inlineEnts},
                wsBeforeComment = "", inlineComment = NONE, lineEnding = nl}])
          end
      | DottedKeys =>
          insertEntriesInParentOrRoot (dWithout, ks, fn (ind, keyParts) =>
            List.map (fn (k, vv) => TomlCst.buildFreshEntry (dWithout, ind, keyParts @ [k], vv)) kvs)
    end

  (* ---- Atomic persistence ---- *)
  fun writeFile path d =
    atomicWriteBytes (path, toBytes d)

  fun updateFile cfg path f =
    let
      val orig = parseFile cfg path
      val origText = toString orig
      val updated = f orig
      val newText = toString updated
      val stats = diffStats updated
      val () = if newText <> origText then writeFile path updated else ()
    in
      stats
    end
end
