(* Lossless span-preserving INI CST document editor with minimal-diff updates,
   disabled-entry toggling, and atomic file persistence (docs/plans/lib/ini.md, M6/M7). *)

(* Implements: INI_DOC *)
structure IniDoc : INI_DOC =
struct
  type doc = IniCst.doc

  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  fun patchErr (cat, code, msg) =
    raise IniPos.IniError {
      category = cat,
      code = code,
      message = msg,
      span = IniPos.emptySpan,
      context = NONE
    }

  fun normSec (cfg, s) =
    case s of
      Ini.Root => Ini.Root
    | Ini.Section {name, subsection} =>
        Ini.Section {
          name = IniInput.normalizeCase (IniConfig.sectionCaseOf cfg, name),
          subsection = Option.map (fn sub => IniInput.normalizeCase (IniConfig.subsectionCaseOf cfg, sub)) subsection
        }

  fun normKey (cfg, k) = IniInput.normalizeCase (IniConfig.keyCaseOf cfg, k)
  fun sameSec (cfg, a, b) = normSec (cfg, a) = normSec (cfg, b)
  fun sameKey (cfg, a, b) = normKey (cfg, a) = normKey (cfg, b)

  fun parseWith (cfg : IniConfig.config) (s : string) : doc =
    let
      val bytes = Byte.stringToBytes s
      val (text, {encoding, hasBom}) = IniInput.decodeAllBytes (cfg, bytes)
    in
      IniCst.parseFromText (cfg, text, encoding, hasBom)
    end

  fun parse (s : string) : doc = parseWith IniConfig.default s

  fun parseBytes (cfg : IniConfig.config) (bytes : Word8Vector.vector) : doc =
    let
      val (text, {encoding, hasBom}) = IniInput.decodeAllBytes (cfg, bytes)
    in
      IniCst.parseFromText (cfg, text, encoding, hasBom)
    end

  fun parseFile (cfg : IniConfig.config) (path : string) : doc =
    let
      val cfg' =
        case IniConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => IniConfig.withSourceName (SOME path) cfg
    in
      parseBytes cfg' (IniInput.readFileBytesBounded (#maxInputBytes (IniConfig.limitsOf cfg'), path))
    end

  fun fromDocument (opts : IniConfig.emit_config) (d : Ini.document) : doc =
    let
      val s = Ini.encodeWith opts d
    in
      IniCst.parseFromText (Ini.configOf d, s, #encoding opts, #emitBom opts)
    end

  fun toString (d : doc) : string = IniCst.renderDoc d

  fun toBytes (d : doc) : Word8Vector.vector =
    IniInput.encodeWithBom (#encoding d, #hasBom d, toString d)

  fun toDocument (d : doc) : Ini.document =
    Ini.parseWith (#cfg d) (toString d)

  fun configOf (d : doc) = #cfg d
  fun encodingOf (d : doc) = {scheme = #encoding d, hasBom = #hasBom d}
  fun lineEndingOf (d : doc) = #lineEnding d
  fun diffStats (d : doc) = IniCst.computeDiffStats d

  fun get (d, p) = IniPath.get (p, toDocument d)
  fun getAll (d, p) = IniPath.getAll (p, toDocument d)
  fun exists (d, p) = IniPath.exists (p, toDocument d)
  fun sections d = Ini.sections (toDocument d)
  fun keys (d, s) = Ini.keys (toDocument d, s)

  (* ---- Internal CST mutation helpers ---- *)

  fun withBlocks (d : doc, blocks : IniCst.block list, rw : int, ins : int, del : int) : doc = {
    source = #source d,
    cfg = #cfg d,
    encoding = #encoding d,
    hasBom = #hasBom d,
    lineEnding = #lineEnding d,
    blocks = blocks,
    rewrittenNodes = #rewrittenNodes d + rw,
    insertedNodes = #insertedNodes d + ins,
    deletedNodes = #deletedNodes d + del
  }

  (* Infer style (indent, afterKeyWs, delimiter, afterDelimWs) from existing entries in a block. *)
  fun inferBlockStyle (cfg : IniConfig.config, b : IniCst.block) =
    let
      val emit = IniConfig.emitFor (IniConfig.dialectOf cfg)
      val defDelim = case IniConfig.delimitersOf cfg of d :: _ => d | [] => #delimiter emit
      val defSpace = if #spaceAroundDelimiter emit then " " else ""
      fun firstEntry [] = NONE
        | firstEntry (IniCst.ItemEntry en :: _) = SOME en
        | firstEntry (_ :: rest) = firstEntry rest
    in
      case firstEntry (#items b) of
        SOME en =>
          (case #delimiter en of
             SOME d => {
               indent = #indent en,
               afterKeyWs = if String.size (#afterKeyWs en) > 0 then " " else "",
               delimiter = d,
               afterDelimWs = if String.size (#afterDelimWs en) > 0 then " " else ""
             }
           | NONE => {
               indent = #indent en,
               afterKeyWs = defSpace,
               delimiter = defDelim,
               afterDelimWs = defSpace
             })
      | NONE => {
          indent = #indent emit,
          afterKeyWs = defSpace,
          delimiter = defDelim,
          afterDelimWs = defSpace
        }
    end

  val makeFreshEntry = IniCst.makeFreshEntry
  val ensureTrailingEolOnItem = IniCst.ensureTrailingEolOnItem

  fun ensureBlockEndsWithEol (src : string, eol : string, b : IniCst.block) : IniCst.block =
    case List.rev (#items b) of
      last :: restRev =>
        {header = #header b, headerNode = #headerNode b,
         items = List.rev (ensureTrailingEolOnItem (src, eol, last) :: restRev)}
    | [] =>
        (case #headerNode b of
           NONE => b
         | SOME hn =>
             if #eol hn <> "" then b
             else
               let
                 val s = IniCst.renderSpan (src, #raw hn)
                 val hn1 : IniCst.header_node = {
                   raw = IniCst.Dirty (s ^ eol),
                   indent = #indent hn, header = #header hn,
                   beforeCommentWs = #beforeCommentWs hn,
                   inlineComment = #inlineComment hn, eol = eol
                 }
               in
                 {header = #header b, headerNode = SOME hn1, items = []}
               end)

  (* Insert a new item before trailing blank lines (and before trailing header
     comments belonging to a following section block when `hasNextBlock` is true). *)
  fun appendBeforeTrailingBlanks (src : string, eol : string, hasNextBlock : bool,
                                  items : IniCst.item list, newItem : IniCst.item) : IniCst.item list =
    let
      fun splitTrailComments (IniCst.ItemComment c :: rest, acc) =
            splitTrailComments (rest, IniCst.ItemComment c :: acc)
        | splitTrailComments (rem, acc) = (rem, acc)
      fun splitTrailBlanks (IniCst.ItemBlank b :: rest, acc) =
            splitTrailBlanks (rest, IniCst.ItemBlank b :: acc)
        | splitTrailBlanks (rem, acc) = (List.rev rem, acc)
      val rev0 = List.rev items
      val (afterComRev, trailComs) =
        if hasNextBlock then splitTrailComments (rev0, []) else (rev0, [])
      val (body, trailAll) = splitTrailBlanks (afterComRev, trailComs)
      val body1 =
        case List.rev body of
          [] => [newItem]
        | last :: restRev => List.rev (newItem :: ensureTrailingEolOnItem (src, eol, last) :: restRev)
    in
      body1 @ trailAll
    end

  (* Ensure section `s` exists in `d`. *)
  fun ensureSection (d : doc, s : Ini.section_key) : doc =
    let
      val cfg = #cfg d
      val existsSec = List.exists (fn b => sameSec (cfg, #header b, s)) (#blocks d)
    in
      if existsSec then d
      else
        case s of
          Ini.Root =>
            if not (IniConfig.allowRootKeysOf cfg) then
              patchErr (IniPos.MissingSectionHeader, "S012", "dialect forbids root entries")
            else
              let val rootBlk : IniCst.block = {header = Ini.Root, headerNode = NONE, items = []}
              in withBlocks (d, rootBlk :: #blocks d, 0, 1, 0) end
        | Ini.Section _ =>
            let
              val eol = #lineEnding d
              val emit = IniConfig.emitFor (IniConfig.dialectOf cfg)
              val hn0 : IniCst.header_node = {
                raw = IniCst.Dirty "",
                indent = "",
                header = s,
                beforeCommentWs = "",
                inlineComment = NONE,
                eol = eol
              }
              val hdrTxt = IniCst.renderHeaderDirty (cfg, hn0)
              val hn : IniCst.header_node = {
                raw = IniCst.Dirty hdrTxt, indent = "", header = s,
                beforeCommentWs = "", inlineComment = NONE, eol = eol
              }
              val newBlk : IniCst.block = {header = s, headerNode = SOME hn, items = []}
              val blocks1 =
                case List.rev (#blocks d) of
                  [] => [newBlk]
                | last :: restRev =>
                    let
                      val lastFixed = ensureBlockEndsWithEol (#source d, eol, last)
                      val lastHasBlank =
                        case List.rev (#items lastFixed) of
                          IniCst.ItemBlank _ :: _ => true
                        | _ => false
                      val lastWithSep =
                        if #blankLineBetweenSections emit andalso not lastHasBlank
                           andalso not (#header lastFixed = Ini.Root andalso List.null (#items lastFixed)) then
                          {header = #header lastFixed, headerNode = #headerNode lastFixed,
                           items = #items lastFixed @ [IniCst.ItemBlank {raw = IniCst.Dirty eol}]}
                        else lastFixed
                    in
                      List.rev (newBlk :: lastWithSep :: restRev)
                    end
            in
              withBlocks (d, blocks1, 0, 1, 0)
            end
    end

  fun countKeyMatches (cfg : IniConfig.config, blocks : IniCst.block list, s : Ini.section_key, k : string) : int =
    List.foldl (fn (b, acc) =>
      if sameSec (cfg, #header b, s) then
        List.foldl (fn (IniCst.ItemEntry en, a) => if sameKey (cfg, #key en, k) then a + 1 else a
                     | (_, a) => a) acc (#items b)
      else acc) 0 blocks

  fun validateRawOverride (cfg : IniConfig.config, rv : string) : unit =
    let
      val () = IniInput.validateUtf8 (NONE, rv)
      val () =
        if CharVector.exists (fn c => c = #"\000") rv then
          IniEmitter.serErr ("SE06", "raw value cannot contain NUL byte")
        else ()
      val hasBreak = CharVector.exists (fn c => c = #"\n" orelse c = #"\r") rv
    in
      if not hasBreak then ()
      else
        case IniConfig.multilineModeOf cfg of
          IniConfig.NoMultiline =>
            IniEmitter.serErr ("SE06", "raw value cannot contain newline in single-line dialect")
        | IniConfig.IndentContinuation _ =>
            let
              val lines = IniEmitter.splitLines rv
              val tail = case lines of _ :: rest => rest | [] => []
              val bad =
                List.exists (fn ln =>
                  String.size ln > 0 andalso not (IniLexer.isHspace (String.sub (ln, 0)))) tail
            in
              if bad then IniEmitter.serErr ("SE06", "raw multiline continuation line must be indented")
              else ()
            end
        | IniConfig.BackslashContinuation _ =>
            let
              val lines = IniEmitter.splitLines rv
              fun checkAll [] = ()
                | checkAll [_] = ()
                | checkAll (ln :: rest) =
                    if IniLexer.hasTrailingContinuationBackslash ln then checkAll rest
                    else IniEmitter.serErr ("SE06", "raw backslash continuation line must end with '\\'")
            in
              checkAll lines
            end
        | IniConfig.QuotedMultiline =>
            let
              val (_, _, unclosed) = IniLexer.decodeValue (cfg, NONE, 0, 1, 1, rv)
            in
              if unclosed then IniEmitter.serErr ("SE06", "unterminated raw multiline quoted value")
              else ()
            end
    end

  (* Update a specific occurrence `occIdx` (or last occurrence if `NONE`) of key `k` in section `s`. *)
  fun setInternal (d : doc, s : Ini.section_key, k : string, v : string, rawOv : string option, occOpt : int option) : doc =
    let
      val cfg = #cfg d
      val () = IniEmitter.validateKeyForConfig (cfg, k, NONE)
      val () = case rawOv of SOME rv => validateRawOverride (cfg, rv) | NONE => ()
      val totalMatches = countKeyMatches (cfg, #blocks d, s, k)
    in
      if totalMatches = 0 then
        case occOpt of
          SOME i => patchErr (IniPos.Patch, "PT01", "index " ^ Int.toString i ^ " out of bounds for absent key '" ^ k ^ "'")
        | NONE =>
            let
              val d1 = ensureSection (d, s)
              val nBlocks = List.length (#blocks d1)
              (* Find index of last physical block of section s *)
              fun lastBlockIdx ([], _, best) = best
                | lastBlockIdx (b :: rest, idx, best) =
                    lastBlockIdx (rest, idx + 1, if sameSec (cfg, #header b, s) then idx else best)
              val targetIdx = lastBlockIdx (#blocks d1, 0, 0)
              fun mapBlk (idx, b : IniCst.block) : IniCst.block =
                if idx <> targetIdx then b
                else
                  let
                    val bFixed = ensureBlockEndsWithEol (#source d1, #lineEnding d1, b)
                    val style = inferBlockStyle (cfg, bFixed)
                    val en = makeFreshEntry (cfg, style, #lineEnding d1, k, v, rawOv)
                    val hasNext = idx + 1 < nBlocks
                    val items1 = appendBeforeTrailingBlanks (#source d1, #lineEnding d1, hasNext, #items bFixed, IniCst.ItemEntry en)
                  in
                    {header = #header bFixed, headerNode = #headerNode bFixed, items = items1}
                  end
              fun mapWithIdx ([], _) = []
                | mapWithIdx (x :: xs, i) = mapBlk (i, x) :: mapWithIdx (xs, i + 1)
            in
              withBlocks (d1, mapWithIdx (#blocks d1, 0), 0, 1, 0)
            end
      else
        let
          val targetOcc =
            case occOpt of
              NONE => totalMatches - 1
            | SOME i =>
                let val eff = if i < 0 then totalMatches + i else i
                in
                  if eff < 0 orelse eff >= totalMatches then
                    patchErr (IniPos.Patch, "PT01", "index " ^ Int.toString i ^ " out of bounds for key '" ^ k ^ "'")
                  else eff
                end
          val seen = ref 0
          fun updateEntry (en : IniCst.entry_node) : IniCst.entry_node =
            let
              val en1 : IniCst.entry_node = {
                raw = IniCst.Dirty "",
                indent = #indent en, key = #key en, arrayKey = #arrayKey en,
                afterKeyWs = #afterKeyWs en, delimiter = #delimiter en, afterDelimWs = #afterDelimWs en,
                value = SOME v, rawValue = SOME (Option.getOpt (rawOv, v)), quoteChar = #quoteChar en,
                beforeCommentWs = #beforeCommentWs en, inlineComment = #inlineComment en, eol = #eol en
              }
              val txt = IniCst.renderEntryDirty (cfg, en1, rawOv)
            in
              {
                raw = IniCst.Dirty txt,
                indent = #indent en1, key = #key en1, arrayKey = #arrayKey en1,
                afterKeyWs = #afterKeyWs en1, delimiter = #delimiter en1, afterDelimWs = #afterDelimWs en1,
                value = #value en1, rawValue = #rawValue en1, quoteChar = #quoteChar en1,
                beforeCommentWs = #beforeCommentWs en1, inlineComment = #inlineComment en1, eol = #eol en1
              }
            end
          fun updItem it =
            case it of
              IniCst.ItemEntry en =>
                if sameKey (cfg, #key en, k) then
                  let
                    val cur = !seen
                    val () = seen := cur + 1
                  in
                    if cur = targetOcc then IniCst.ItemEntry (updateEntry en) else it
                  end
                else it
            | _ => it
          val blocks1 =
            List.map (fn b =>
              if sameSec (cfg, #header b, s) then
                {header = #header b, headerNode = #headerNode b, items = List.map updItem (#items b)}
              else b) (#blocks d)
        in
          withBlocks (d, blocks1, 1, 0, 0)
        end
    end

  fun set (d, s, k, v) = setInternal (d, s, k, v, NONE, NONE)
  fun setRaw (d, s, k, rv) = setInternal (d, s, k, rv, SOME rv, NONE)

  fun setAt (d : doc, p : IniPath.path, v : string) : doc =
    case IniPath.targetOf p of
      IniPath.KeyTarget (s, k) => set (d, s, k, v)
    | IniPath.IndexTarget (s, k, i) => setInternal (d, s, k, v, NONE, SOME i)
    | _ => patchErr (IniPos.Path, "PT02", "setAt requires a key or indexed key path")

  fun modify (d : doc, s : Ini.section_key, k : string, f : string -> string) : doc =
    case Ini.get (toDocument d, s, k) of
      NONE => patchErr (IniPos.Patch, "PT03", "key not found for modify: " ^ k)
    | SOME cur => set (d, s, k, f cur)

  fun addEntry (d : doc, s : Ini.section_key, k : string, v : string) : doc =
    let
      val () = IniEmitter.validateKeyForConfig (#cfg d, k, NONE)
      val d1 = ensureSection (d, s)
      val cfg = #cfg d1
      val nBlocks = List.length (#blocks d1)
      fun lastBlockIdx ([], _, best) = best
        | lastBlockIdx (b :: rest, idx, best) =
            lastBlockIdx (rest, idx + 1, if sameSec (cfg, #header b, s) then idx else best)
      val targetIdx = lastBlockIdx (#blocks d1, 0, 0)
      fun mapBlk (idx, b : IniCst.block) : IniCst.block =
        if idx <> targetIdx then b
        else
          let
            val bFixed = ensureBlockEndsWithEol (#source d1, #lineEnding d1, b)
            val style = inferBlockStyle (cfg, bFixed)
            val en = makeFreshEntry (cfg, style, #lineEnding d1, k, v, NONE)
            val hasNext = idx + 1 < nBlocks
            val items1 = appendBeforeTrailingBlanks (#source d1, #lineEnding d1, hasNext, #items bFixed, IniCst.ItemEntry en)
          in
            {header = #header bFixed, headerNode = #headerNode bFixed, items = items1}
          end
      fun mapWithIdx ([], _) = []
        | mapWithIdx (x :: xs, i) = mapBlk (i, x) :: mapWithIdx (xs, i + 1)
    in
      withBlocks (d1, mapWithIdx (#blocks d1, 0), 0, 1, 0)
    end

  fun deleteSection (d : doc, s : Ini.section_key) : doc =
    let
      val cfg = #cfg d
      val removed = ref 0
      val blocks1 =
        List.filter (fn b =>
          if sameSec (cfg, #header b, s) then (removed := !removed + 1; false) else true) (#blocks d)
    in
      withBlocks (d, blocks1, 0, 0, !removed)
    end

  fun deleteAll (d : doc, s : Ini.section_key, k : string) : doc =
    let
      val cfg = #cfg d
      val removed = ref 0
      fun keepItem it =
        case it of
          IniCst.ItemEntry en =>
            if sameKey (cfg, #key en, k) then (removed := !removed + 1; false) else true
        | _ => true
      val blocks1 =
        List.map (fn b =>
          if sameSec (cfg, #header b, s) then
            {header = #header b, headerNode = #headerNode b, items = List.filter keepItem (#items b)}
          else b) (#blocks d)
    in
      withBlocks (d, blocks1, 0, 0, !removed)
    end

  fun deleteIndex (d : doc, s : Ini.section_key, k : string, idx : int) : doc =
    let
      val cfg = #cfg d
      val total =
        List.foldl (fn (b, acc) =>
          if sameSec (cfg, #header b, s) then
            List.foldl (fn (IniCst.ItemEntry en, a) => if sameKey (cfg, #key en, k) then a + 1 else a
                         | (_, a) => a) acc (#items b)
          else acc) 0 (#blocks d)
      val eff = if idx < 0 then total + idx else idx
      val () =
        if eff < 0 orelse eff >= total then
          patchErr (IniPos.Patch, "PT04", "index " ^ Int.toString idx ^ " out of bounds for delete")
        else ()
      val seen = ref 0
      fun keepItem it =
        case it of
          IniCst.ItemEntry en =>
            if sameKey (cfg, #key en, k) then
              let val cur = !seen; val () = seen := cur + 1
              in cur <> eff end
            else true
        | _ => true
      val blocks1 =
        List.map (fn b =>
          if sameSec (cfg, #header b, s) then
            {header = #header b, headerNode = #headerNode b, items = List.filter keepItem (#items b)}
          else b) (#blocks d)
    in
      withBlocks (d, blocks1, 0, 0, 1)
    end

  fun delete (d : doc, p : IniPath.path) : doc =
    case IniPath.targetOf p of
      IniPath.DocRoot => patchErr (IniPos.Patch, "PT05", "cannot delete document root")
    | IniPath.SectionTarget s => deleteSection (d, s)
    | IniPath.KeyTarget (s, k) => deleteAll (d, s, k)
    | IniPath.IndexTarget (s, k, i) => deleteIndex (d, s, k, i)

  fun setAll (d : doc, s : Ini.section_key, k : string, vs : string list) : doc =
    let
      val cfg = #cfg d
      val curCount =
        List.foldl (fn (b, acc) =>
          if sameSec (cfg, #header b, s) then
            List.foldl (fn (IniCst.ItemEntry en, a) => if sameKey (cfg, #key en, k) then a + 1 else a
                         | (_, a) => a) acc (#items b)
          else acc) 0 (#blocks d)
      val newCount = List.length vs
      (* Update overlapping indices in place, append extras, delete surplus *)
      fun updateLoop (docAcc, i, rem) =
        case rem of
          [] =>
            let
              fun delSurplus (da, left) =
                if left <= 0 then da else delSurplus (deleteIndex (da, s, k, i), left - 1)
            in
              delSurplus (docAcc, curCount - i)
            end
        | v :: rest =>
            if i < curCount then
              updateLoop (setInternal (docAcc, s, k, v, NONE, SOME i), i + 1, rest)
            else
              updateLoop (addEntry (docAcc, s, k, v), i + 1, rest)
      val _ = newCount
    in
      updateLoop (d, 0, vs)
    end

  fun insertRelative (isBefore : bool, d : doc, s : Ini.section_key, existingKey : string, newKey : string, v : string) : doc =
    let
      val cfg = #cfg d
      val inserted = ref false
      fun procBlock (b : IniCst.block) : IniCst.block =
        if not (sameSec (cfg, #header b, s)) orelse !inserted then b
        else
          let
            val style = inferBlockStyle (cfg, b)
            val fresh = IniCst.ItemEntry (makeFreshEntry (cfg, style, #lineEnding d, newKey, v, NONE))
            fun walk [] = []
              | walk (it :: rest) =
                  case it of
                    IniCst.ItemEntry en =>
                      if not (!inserted) andalso sameKey (cfg, #key en, existingKey) then
                        (inserted := true;
                         if isBefore then fresh :: it :: rest
                         else ensureTrailingEolOnItem (#source d, #lineEnding d, it) :: fresh :: rest)
                      else it :: walk rest
                  | _ => it :: walk rest
          in
            {header = #header b, headerNode = #headerNode b, items = walk (#items b)}
          end
      val blocks1 = List.map procBlock (#blocks d)
    in
      if !inserted then withBlocks (d, blocks1, 0, 1, 0)
      else patchErr (IniPos.Patch, "PT06", "target key not found for insert: " ^ existingKey)
    end

  fun insertBefore (d, s, existingKey, newKey, v) = insertRelative (true, d, s, existingKey, newKey, v)
  fun insertAfter (d, s, existingKey, newKey, v) = insertRelative (false, d, s, existingKey, newKey, v)

  fun renameKey (d : doc, s : Ini.section_key, oldKey : string, newKey : string) : doc =
    let
      val cfg = #cfg d
      val changed = ref 0
      fun updItem it =
        case it of
          IniCst.ItemEntry en =>
            if sameKey (cfg, #key en, oldKey) then
              let
                val () = changed := !changed + 1
                val en1 : IniCst.entry_node = {
                  raw = IniCst.Dirty "",
                  indent = #indent en, key = newKey, arrayKey = #arrayKey en,
                  afterKeyWs = #afterKeyWs en, delimiter = #delimiter en, afterDelimWs = #afterDelimWs en,
                  value = #value en, rawValue = #rawValue en, quoteChar = #quoteChar en,
                  beforeCommentWs = #beforeCommentWs en, inlineComment = #inlineComment en, eol = #eol en
                }
                val txt = IniCst.renderEntryDirty (cfg, en1, #rawValue en)
              in
                IniCst.ItemEntry {
                  raw = IniCst.Dirty txt,
                  indent = #indent en1, key = newKey, arrayKey = #arrayKey en1,
                  afterKeyWs = #afterKeyWs en1, delimiter = #delimiter en1, afterDelimWs = #afterDelimWs en1,
                  value = #value en1, rawValue = #rawValue en1, quoteChar = #quoteChar en1,
                  beforeCommentWs = #beforeCommentWs en1, inlineComment = #inlineComment en1, eol = #eol en1
                }
              end
            else it
        | _ => it
      val blocks1 =
        List.map (fn b =>
          if sameSec (cfg, #header b, s) then
            {header = #header b, headerNode = #headerNode b, items = List.map updItem (#items b)}
          else b) (#blocks d)
    in
      if !changed = 0 then patchErr (IniPos.Patch, "PT07", "key not found for renameKey: " ^ oldKey)
      else withBlocks (d, blocks1, !changed, 0, 0)
    end

  fun renameSection (d : doc, oldSec : Ini.section_key, newSec : Ini.section_key) : doc =
    let
      val cfg = #cfg d
      val () =
        case newSec of
          Ini.Root => patchErr (IniPos.Patch, "PT08", "cannot rename section to Root")
        | Ini.Section _ => ()
      val () =
        if IniConfig.sectionDupPolicyOf cfg = IniConfig.ErrorDuplicateSection
           andalso not (sameSec (cfg, oldSec, newSec))
           andalso List.exists (fn b => sameSec (cfg, #header b, newSec)) (#blocks d) then
          patchErr (IniPos.DuplicateSection, "D001", "target section already exists for renameSection")
        else ()
      val changed = ref 0
      fun updBlock (b : IniCst.block) : IniCst.block =
        if sameSec (cfg, #header b, oldSec) then
          case #headerNode b of
            NONE => patchErr (IniPos.Patch, "PT08", "cannot rename Root section")
          | SOME hn =>
              let
                val () = changed := !changed + 1
                val hn1 : IniCst.header_node = {
                  raw = IniCst.Dirty "",
                  indent = #indent hn, header = newSec,
                  beforeCommentWs = #beforeCommentWs hn, inlineComment = #inlineComment hn, eol = #eol hn
                }
                val txt = IniCst.renderHeaderDirty (cfg, hn1)
                val hn2 : IniCst.header_node = {
                  raw = IniCst.Dirty txt,
                  indent = #indent hn1, header = newSec,
                  beforeCommentWs = #beforeCommentWs hn1, inlineComment = #inlineComment hn1, eol = #eol hn1
                }
              in
                {header = newSec, headerNode = SOME hn2, items = #items b}
              end
        else b
      val blocks1 = List.map updBlock (#blocks d)
    in
      if !changed = 0 then patchErr (IniPos.Patch, "PT09", "section not found for renameSection")
      else withBlocks (d, blocks1, !changed, 0, 0)
    end

  (* ---- Comment & disabled-entry (`# key = val` / `; key = val`) updates ---- *)

  fun trimCommentText (s : string) : string =
    if String.size s > 0 andalso String.sub (s, 0) = #" " then String.substring (s, 1, String.size s - 1)
    else s

  fun collectTrailingComments (itemsRev : IniCst.item list) : string list =
    let
      fun loop (IniCst.ItemComment cn :: rest, acc) = loop (rest, trimCommentText (#text cn) :: acc)
        | loop (_, acc) = acc
    in
      loop (itemsRev, [])
    end

  val dropTrailingComments = IniCst.dropTrailingComments
  val makeCommentItems = IniCst.makeCommentItems

  fun headerComment (d : doc, p : IniPath.path) : string option =
    let
      val cfg = #cfg d
    in
      case IniPath.targetOf p of
        IniPath.DocRoot =>
          (case #blocks d of
             b :: _ =>
               let
                 fun takeLeading (IniCst.ItemComment cn :: rest, acc) =
                       takeLeading (rest, trimCommentText (#text cn) :: acc)
                   | takeLeading (_, acc) = List.rev acc
                 val cs = if #header b = Ini.Root then takeLeading (#items b, []) else []
               in
                 if List.null cs then NONE else SOME (String.concatWith "\n" cs)
               end
           | [] => NONE)
      | IniPath.SectionTarget s =>
          let
            fun findPrev ([], _) = NONE
              | findPrev (b :: rest, prevOpt) =
                  if sameSec (cfg, #header b, s) then
                    case prevOpt of
                      NONE => NONE
                    | SOME pb =>
                        let val cs = collectTrailingComments (List.rev (#items pb))
                        in if List.null cs then NONE else SOME (String.concatWith "\n" cs) end
                  else findPrev (rest, SOME b)
          in
            findPrev (#blocks d, NONE)
          end
      | IniPath.KeyTarget (s, k) =>
          let
            fun findInItems ([], prevRev) = NONE
              | findInItems (it :: rest, prevRev) =
                  case it of
                    IniCst.ItemEntry en =>
                      if sameKey (cfg, #key en, k) then
                        let val cs = collectTrailingComments prevRev
                        in if List.null cs then NONE else SOME (String.concatWith "\n" cs) end
                      else findInItems (rest, it :: prevRev)
                  | _ => findInItems (rest, it :: prevRev)
            fun scanBlocks [] = NONE
              | scanBlocks (b :: rest) =
                  if sameSec (cfg, #header b, s) then
                    (case findInItems (#items b, []) of
                       SOME c => SOME c
                     | NONE => scanBlocks rest)
                  else scanBlocks rest
          in
            scanBlocks (#blocks d)
          end
      | IniPath.IndexTarget (s, k, idx) =>
          let
            val total = countKeyMatches (cfg, #blocks d, s, k)
            val eff = if idx < 0 then total + idx else idx
          in
            if eff < 0 orelse eff >= total then NONE
            else
              let
                val seen = ref 0
                fun findInItems ([], prevRev) = NONE
                  | findInItems (it :: rest, prevRev) =
                      case it of
                        IniCst.ItemEntry en =>
                          if sameKey (cfg, #key en, k) then
                            let val cur = !seen; val () = seen := cur + 1
                            in
                              if cur = eff then
                                let val cs = collectTrailingComments prevRev
                                in if List.null cs then NONE else SOME (String.concatWith "\n" cs) end
                              else findInItems (rest, it :: prevRev)
                            end
                          else findInItems (rest, it :: prevRev)
                      | _ => findInItems (rest, it :: prevRev)
                fun scanBlocks [] = NONE
                  | scanBlocks (b :: rest) =
                      if sameSec (cfg, #header b, s) then
                        (case findInItems (#items b, []) of
                           SOME c => SOME c
                         | NONE => scanBlocks rest)
                      else scanBlocks rest
              in
                scanBlocks (#blocks d)
              end
          end
    end

  fun setHeaderCommentForOcc (d : doc, s : Ini.section_key, k : string, targetOcc : int, cOpt : string option) : doc =
    let
      val cfg = #cfg d
      val eol = #lineEnding d
      val seen = ref 0
      val done = ref false
      fun editItems (items : IniCst.item list) : IniCst.item list =
        let
          fun walk ([], prevRev) = List.rev prevRev
            | walk (it :: rest, prevRev) =
                case it of
                  IniCst.ItemEntry en =>
                    if not (!done) andalso sameKey (cfg, #key en, k) then
                      let val cur = !seen; val () = seen := cur + 1
                      in
                        if cur = targetOcc then
                          let
                            val () = done := true
                            val (baseRev, _) = dropTrailingComments prevRev
                            val newCs = case cOpt of NONE => [] | SOME txt => makeCommentItems (cfg, #indent en, eol, txt)
                          in
                            List.revAppend (baseRev, newCs @ (it :: rest))
                          end
                        else walk (rest, it :: prevRev)
                      end
                    else walk (rest, it :: prevRev)
                | _ => walk (rest, it :: prevRev)
        in
          walk (items, [])
        end
      val blocks1 =
        List.map (fn b =>
          if sameSec (cfg, #header b, s) andalso not (!done) then
            {header = #header b, headerNode = #headerNode b, items = editItems (#items b)}
          else b) (#blocks d)
    in
      if !done then withBlocks (d, blocks1, 1, 0, 0)
      else patchErr (IniPos.Patch, "PT11", "key not found for setHeaderComment: " ^ k)
    end

  fun setHeaderComment (d : doc, p : IniPath.path, cOpt : string option) : doc =
    let
      val cfg = #cfg d
      val eol = #lineEnding d
    in
      case IniPath.targetOf p of
        IniPath.DocRoot =>
          let
            val newCs = case cOpt of NONE => [] | SOME txt => makeCommentItems (cfg, "", eol, txt)
            val blocks1 =
              case #blocks d of
                [] => [{header = Ini.Root, headerNode = NONE, items = newCs}]
              | b :: rest =>
                  if #header b = Ini.Root then
                    let
                      fun dropLead (IniCst.ItemComment _ :: xs) = dropLead xs
                        | dropLead xs = xs
                    in
                      {header = Ini.Root, headerNode = NONE, items = newCs @ dropLead (#items b)} :: rest
                    end
                  else
                    {header = Ini.Root, headerNode = NONE, items = newCs} :: b :: rest
          in
            withBlocks (d, blocks1, 1, 0, 0)
          end
      | IniPath.SectionTarget s =>
          let
            val newCs = case cOpt of NONE => [] | SOME txt => makeCommentItems (cfg, "", eol, txt)
            fun findIdx ([], _) = NONE
              | findIdx (b :: rest, i) = if sameSec (cfg, #header b, s) then SOME i else findIdx (rest, i + 1)
          in
            case findIdx (#blocks d, 0) of
              NONE => patchErr (IniPos.Patch, "PT10", "section not found for setHeaderComment")
            | SOME 0 =>
                let val rootBlk : IniCst.block = {header = Ini.Root, headerNode = NONE, items = newCs}
                in withBlocks (d, rootBlk :: #blocks d, 1, 0, 0) end
            | SOME idx =>
                let
                  fun mapBlk (i, b : IniCst.block) =
                    if i = idx - 1 then
                      let
                        val (remRev, _) = dropTrailingComments (List.rev (#items b))
                        val bFixed = ensureBlockEndsWithEol (#source d, eol, {header = #header b, headerNode = #headerNode b, items = List.rev remRev})
                      in
                        {header = #header bFixed, headerNode = #headerNode bFixed, items = #items bFixed @ newCs}
                      end
                    else b
                  fun mapWithIdx ([], _) = []
                    | mapWithIdx (x :: xs, i) = mapBlk (i, x) :: mapWithIdx (xs, i + 1)
                in
                  withBlocks (d, mapWithIdx (#blocks d, 0), 1, 0, 0)
                end
          end
      | IniPath.KeyTarget (s, k) => setHeaderCommentForOcc (d, s, k, 0, cOpt)
      | IniPath.IndexTarget (s, k, idx) =>
          let
            val total = countKeyMatches (cfg, #blocks d, s, k)
            val eff = if idx < 0 then total + idx else idx
          in
            if eff < 0 orelse eff >= total then
              patchErr (IniPos.Patch, "PT11", "index " ^ Int.toString idx ^ " out of bounds for setHeaderComment: " ^ k)
            else setHeaderCommentForOcc (d, s, k, eff, cOpt)
          end
    end

  fun inlineComment (d : doc, p : IniPath.path) : string option =
    let
      val cfg = #cfg d
      fun findKeyOcc (s, k, targetOcc) =
        let
          val seen = ref 0
          fun findInItems [] = NONE
            | findInItems (IniCst.ItemEntry en :: rest) =
                if sameKey (cfg, #key en, k) then
                  let val cur = !seen; val () = seen := cur + 1
                  in
                    if cur = targetOcc then Option.map (fn (_, t) => trimCommentText t) (#inlineComment en)
                    else findInItems rest
                  end
                else findInItems rest
            | findInItems (_ :: rest) = findInItems rest
          fun scanBlocks [] = NONE
            | scanBlocks (b :: rest) =
                if sameSec (cfg, #header b, s) then
                  (case findInItems (#items b) of
                     SOME c => SOME c
                   | NONE => if !seen > targetOcc then NONE else scanBlocks rest)
                else scanBlocks rest
        in
          scanBlocks (#blocks d)
        end
    in
      case IniPath.targetOf p of
        IniPath.DocRoot => NONE
      | IniPath.SectionTarget s =>
          (case List.find (fn b => sameSec (cfg, #header b, s)) (#blocks d) of
             SOME b =>
               (case #headerNode b of
                  SOME hn => Option.map (fn (_, t) => trimCommentText t) (#inlineComment hn)
                | NONE => NONE)
           | NONE => NONE)
      | IniPath.KeyTarget (s, k) => findKeyOcc (s, k, 0)
      | IniPath.IndexTarget (s, k, idx) =>
          let
            val total = countKeyMatches (cfg, #blocks d, s, k)
            val eff = if idx < 0 then total + idx else idx
          in
            if eff < 0 orelse eff >= total then NONE
            else findKeyOcc (s, k, eff)
          end
    end

  fun setInlineCommentForOcc (d : doc, s : Ini.section_key, k : string, targetOcc : int,
                              icVal : (char * string) option) : doc =
    let
      val cfg = #cfg d
      val seen = ref 0
      val done = ref false
      fun updItem it =
        case it of
          IniCst.ItemEntry en =>
            if not (!done) andalso sameKey (cfg, #key en, k) then
              let val cur = !seen; val () = seen := cur + 1
              in
                if cur = targetOcc then
                  let
                    val () = done := true
                    val en1 : IniCst.entry_node = {
                      raw = IniCst.Dirty "",
                      indent = #indent en, key = #key en, arrayKey = #arrayKey en,
                      afterKeyWs = #afterKeyWs en, delimiter = #delimiter en, afterDelimWs = #afterDelimWs en,
                      value = #value en, rawValue = #rawValue en, quoteChar = #quoteChar en,
                      beforeCommentWs = if String.size (#beforeCommentWs en) > 0 then #beforeCommentWs en else "  ",
                      inlineComment = icVal, eol = #eol en
                    }
                    val txt = IniCst.renderEntryDirty (cfg, en1, #rawValue en)
                  in
                    IniCst.ItemEntry {
                      raw = IniCst.Dirty txt,
                      indent = #indent en1, key = #key en1, arrayKey = #arrayKey en1,
                      afterKeyWs = #afterKeyWs en1, delimiter = #delimiter en1, afterDelimWs = #afterDelimWs en1,
                      value = #value en1, rawValue = #rawValue en1, quoteChar = #quoteChar en1,
                      beforeCommentWs = #beforeCommentWs en1, inlineComment = icVal, eol = #eol en1
                    }
                  end
                else it
              end
            else it
        | _ => it
      val blocks1 =
        List.map (fn b =>
          if sameSec (cfg, #header b, s) andalso not (!done) then
            {header = #header b, headerNode = #headerNode b, items = List.map updItem (#items b)}
          else b) (#blocks d)
    in
      if !done then withBlocks (d, blocks1, 1, 0, 0)
      else patchErr (IniPos.Patch, "PT14", "key not found for setInlineComment: " ^ k)
    end

  fun setInlineComment (d : doc, p : IniPath.path, cOpt : string option) : doc =
    let
      val cfg = #cfg d
      val emit = IniConfig.emitFor (IniConfig.dialectOf cfg)
      val pfx =
        case IniConfig.inlineCommentPrefixesOf cfg of
          c :: _ => c
        | [] =>
            (case IniConfig.commentPrefixesOf cfg of
               c :: _ => c
             | [] => #commentPrefix emit)
      val icVal = Option.map (fn txt => (pfx, if String.size txt = 0 then "" else " " ^ txt)) cOpt
    in
      case IniPath.targetOf p of
        IniPath.DocRoot => patchErr (IniPos.Patch, "PT12", "document root cannot have an inline comment")
      | IniPath.SectionTarget s =>
          let
            val done = ref false
            fun updBlk (b : IniCst.block) =
              if not (!done) andalso sameSec (cfg, #header b, s) then
                case #headerNode b of
                  NONE => patchErr (IniPos.Patch, "PT12", "Root cannot have an inline comment")
                | SOME hn =>
                    let
                      val () = done := true
                      val hn1 : IniCst.header_node = {
                        raw = IniCst.Dirty "",
                        indent = #indent hn, header = #header hn,
                        beforeCommentWs = if String.size (#beforeCommentWs hn) > 0 then #beforeCommentWs hn else "  ",
                        inlineComment = icVal, eol = #eol hn
                      }
                      val txt = IniCst.renderHeaderDirty (cfg, hn1)
                      val hn2 : IniCst.header_node = {
                        raw = IniCst.Dirty txt, indent = #indent hn1, header = #header hn1,
                        beforeCommentWs = #beforeCommentWs hn1, inlineComment = icVal, eol = #eol hn1
                      }
                    in
                      {header = #header b, headerNode = SOME hn2, items = #items b}
                    end
              else b
            val blocks1 = List.map updBlk (#blocks d)
          in
            if !done then withBlocks (d, blocks1, 1, 0, 0)
            else patchErr (IniPos.Patch, "PT13", "section not found for setInlineComment")
          end
      | IniPath.KeyTarget (s, k) => setInlineCommentForOcc (d, s, k, 0, icVal)
      | IniPath.IndexTarget (s, k, idx) =>
          let
            val total = countKeyMatches (cfg, #blocks d, s, k)
            val eff = if idx < 0 then total + idx else idx
          in
            if eff < 0 orelse eff >= total then
              patchErr (IniPos.Patch, "PT14", "index " ^ Int.toString idx ^ " out of bounds for setInlineComment: " ^ k)
            else setInlineCommentForOcc (d, s, k, eff, icVal)
          end
    end

  fun footerComment (d : doc) : string option =
    case List.rev (#blocks d) of
      [] => NONE
    | last :: _ =>
        let val cs = collectTrailingComments (List.rev (#items last))
        in if List.null cs then NONE else SOME (String.concatWith "\n" cs) end

  fun setFooterComment (d : doc, cOpt : string option) : doc =
    let
      val cfg = #cfg d
      val eol = #lineEnding d
      val newCs = case cOpt of NONE => [] | SOME txt => makeCommentItems (cfg, "", eol, txt)
    in
      case List.rev (#blocks d) of
        [] => withBlocks (d, [{header = Ini.Root, headerNode = NONE, items = newCs}], 1, 0, 0)
      | last :: restRev =>
          let
            val (remRev, _) = dropTrailingComments (List.rev (#items last))
            val lastFixed = ensureBlockEndsWithEol (#source d, eol, {header = #header last, headerNode = #headerNode last, items = List.rev remRev})
            val last1 = {header = #header lastFixed, headerNode = #headerNode lastFixed, items = #items lastFixed @ newCs}
          in
            withBlocks (d, List.rev (last1 :: restRev), 1, 0, 0)
          end
    end

  fun commentOutKey (d : doc, s : Ini.section_key, k : string) : doc =
    let
      val cfg = #cfg d
      val changed = ref 0
      fun updItem it =
        case it of
          IniCst.ItemEntry en =>
            if sameKey (cfg, #key en, k) then
              (changed := !changed + 1;
               IniCst.ItemComment (IniCst.commentOutEntry (cfg, #source d, en)))
            else it
        | _ => it
      val blocks1 =
        List.map (fn b =>
          if sameSec (cfg, #header b, s) then
            {header = #header b, headerNode = #headerNode b, items = List.map updItem (#items b)}
          else b) (#blocks d)
    in
      if !changed = 0 then patchErr (IniPos.Patch, "PT15", "key not found for commentOutKey: " ^ k)
      else withBlocks (d, blocks1, !changed, 0, 0)
    end

  fun uncommentKey (d : doc, s : Ini.section_key, k : string, newValOpt : string option) : doc =
    let
      val cfg = #cfg d
      (* Check direct active entries in physical blocks of `s` (NOT inherited from [DEFAULT]) *)
      val isActive = countKeyMatches (cfg, #blocks d, s, k) > 0
    in
      if isActive then
        case newValOpt of
          NONE => d
        | SOME v => set (d, s, k, v)
      else
        let
          val done = ref false
          fun updItem it =
            case it of
              IniCst.ItemComment cn =>
                (case #disabledEntry cn of
                   SOME de =>
                     if not (!done) andalso sameKey (cfg, #key de, k) then
                       let
                         val () = done := true
                         val rawLine = #indent cn ^ #key de ^ #afterKeyWs de ^ String.str (#delimiter de) ^ #afterDelimWs de ^ #rawRest de
                         val (decoded, icOpt, _) =
                           IniLexer.decodeValue (cfg, NONE, 0, 1, 1, #afterDelimWs de ^ #rawRest de)
                         val vFinal = Option.getOpt (newValOpt, decoded)
                         val origRawVal =
                           IniLexer.trimHspace (case icOpt of
                             SOME ic => String.substring (#rawRest de, 0, Int.max (0, #startCol ic - 1 - String.size (#afterDelimWs de)))
                           | NONE => #rawRest de)
                         val rawFinalOpt =
                           case newValOpt of
                             SOME _ => NONE
                           | NONE => SOME origRawVal
                         val en0 : IniCst.entry_node = {
                           raw = IniCst.Dirty "",
                           indent = #indent cn,
                           key = #key de,
                           arrayKey = NONE,
                           afterKeyWs = #afterKeyWs de,
                           delimiter = SOME (#delimiter de),
                           afterDelimWs = #afterDelimWs de,
                           value = SOME vFinal,
                           rawValue = SOME (Option.getOpt (rawFinalOpt, vFinal)),
                           quoteChar = IniCst.detectQuoteChar (cfg, SOME origRawVal),
                           beforeCommentWs = if Option.isSome icOpt then " " else "",
                           inlineComment = Option.map (fn ic => (#prefix ic, #text ic)) icOpt,
                           eol = #eol cn
                         }
                         val txt =
                           case newValOpt of
                             NONE => rawLine ^ #eol cn
                           | SOME _ => IniCst.renderEntryDirty (cfg, en0, NONE)
                       in
                         IniCst.ItemEntry {
                           raw = IniCst.Dirty txt,
                           indent = #indent en0, key = #key en0, arrayKey = NONE,
                           afterKeyWs = #afterKeyWs en0, delimiter = #delimiter en0, afterDelimWs = #afterDelimWs en0,
                           value = #value en0, rawValue = #rawValue en0, quoteChar = #quoteChar en0,
                           beforeCommentWs = #beforeCommentWs en0, inlineComment = #inlineComment en0, eol = #eol en0
                         }
                       end
                     else it
                 | NONE => it)
            | _ => it
          val blocks1 =
            List.map (fn b =>
              if sameSec (cfg, #header b, s) andalso not (!done) then
                {header = #header b, headerNode = #headerNode b, items = List.map updItem (#items b)}
              else b) (#blocks d)
        in
          if !done then withBlocks (d, blocks1, 1, 0, 0)
          else patchErr (IniPos.Patch, "PT16", "no disabled entry found for uncommentKey: " ^ k)
        end
    end

  fun writeFile (path : string) (d : doc) : unit =
    IniInput.atomicWriteBytes (path, toBytes d)

  fun updateFile (cfg : IniConfig.config) (path : string) (f : doc -> doc) : diff_stats =
    let
      val cfg' =
        case IniConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => IniConfig.withSourceName (SOME path) cfg
      val origBytes = IniInput.readFileBytesBounded (#maxInputBytes (IniConfig.limitsOf cfg'), path)
      val d0 = parseBytes cfg' origBytes
      val d1 = f d0
      val newBytes = toBytes d1
      val () = if newBytes <> origBytes then IniInput.atomicWriteBytes (path, newBytes) else ()
    in
      diffStats d1
    end
end
