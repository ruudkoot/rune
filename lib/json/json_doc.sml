(* Lossless span-preserving CST minimal-diff updater for JSON, JSONC, and JSON5. *)

(* Implements: JSON_DOC *)
structure JsonDoc : JSON_DOC =
struct
  type doc = JsonCst.doc
  type diff_stats = JsonCst.diff_stats

  fun fail (cat, code, msg) =
    raise JsonPos.JsonError {
      category = cat, code = code, message = msg,
      span = JsonPos.emptySpan, context = NONE
    }

  val parseWith = JsonCst.parseWith
  fun parse s = parseWith JsonConfig.rfc8259 s

  fun parseBytes cfg bytes = parseWith cfg (Byte.bytesToString bytes)

  fun parseFile cfg path =
    let
      val cfg' =
        case JsonConfig.sourceNameOf cfg of
          SOME _ => cfg
        | NONE => JsonConfig.withSourceName (SOME path) cfg
    in
      parseBytes cfg' (JsonUtil.readFileBytesBounded (#maxInputBytes (JsonConfig.limitsOf cfg'), path))
    end

  fun fromValue (opts : JsonConfig.emit_config) (v : Json.value) : doc =
    let
      val text = Json.encodeWith opts v
      val baseCfg =
        if #trailingComma opts then JsonConfig.jsonc else JsonConfig.rfc8259
      val cfg = JsonConfig.withLimits JsonConfig.unlimited baseCfg
    in
      parseWith cfg text
    end

  val toValue = JsonCst.toValue
  val toString = JsonCst.toString
  val toBytes = JsonCst.toBytes
  val diffStats = JsonCst.diffStats

  fun parseArrIdx (s : string) : int option =
    let val n = size s
    in
      if n = 0 then NONE
      else if s = "0" then SOME 0
      else if String.sub (s, 0) = #"0" then NONE
      else if not (CharVector.all Ascii.isDigit s) then NONE
      else (Int.fromString s handle Overflow => NONE)
    end

  fun allowCommentsOf cfg =
    case JsonConfig.dialectOf cfg of
      JsonConfig.Rfc8259 => false
    | JsonConfig.Jsonc => true
    | JsonConfig.Json5 => true

  fun requireCommentDialect cfg =
    if allowCommentsOf cfg then ()
    else fail (JsonPos.DialectError, "E_COMMENT_DIALECT",
               "setting comments requires JsonConfig.jsonc or JsonConfig.json5")

  (* ---- Projection & querying (O(depth) directly on CST) ---- *)

  fun getNode (JsonCst.Doc r, ptr : JsonPointer.pointer) : JsonCst.node option =
    let
      fun walk ([], nd) = SOME nd
        | walk (tok :: rest, JsonCst.NObject {members, ...}) =
            (case List.find (fn JsonCst.ObjMember m => #key m = tok) members of
               SOME (JsonCst.ObjMember m) => walk (rest, #value m)
             | NONE => NONE)
        | walk (tok :: rest, JsonCst.NArray {items, ...}) =
            (case parseArrIdx tok of
               NONE => NONE
             | SOME idx =>
                 let
                   fun nth (_, []) = NONE
                     | nth (0, JsonCst.ArrItem it :: _) = SOME (#value it)
                     | nth (i, _ :: xs) = nth (i - 1, xs)
                 in
                   case nth (idx, items) of
                     SOME v => walk (rest, v)
                   | NONE => NONE
                 end)
        | walk _ = NONE
    in
      walk (JsonPointer.tokens ptr, #root r)
    end

  fun get (d, p) = Option.map JsonCst.nodeToValue (getNode (d, p))
  fun exists (d, p) = Option.isSome (getNode (d, p))
  fun keys (d, p) =
    case getNode (d, p) of
      SOME (JsonCst.NObject {members, ...}) => List.map (fn JsonCst.ObjMember m => #key m) members
    | _ => []

  (* ---- CST node update helpers ---- *)

  fun withRoot (JsonCst.Doc r, newRoot, dRew, dIns, dDel) =
    JsonCst.Doc {
      source = #source r, cfg = #cfg r, bom = #bom r, eol = #eol r,
      leadTrivia = #leadTrivia r, root = newRoot, trailTrivia = #trailTrivia r,
      rewritten = #rewritten r + dRew, inserted = #inserted r + dIns, deleted = #deleted r + dDel
    }

  (* Navigate to a target node and transform it while knowing its container indent *)
  fun updateNodeAt (src : string, tokens : string list, root : JsonCst.node,
                    rootIndent : string,
                    f : JsonCst.node * string -> JsonCst.node) : JsonCst.node =
    let
      fun go ([], nd, curIndent) = f (nd, curIndent)
        | go (tok :: rest, JsonCst.NObject {openTok, members, trailingTrivia, closeTok, ...}, curIndent) =
            let
              fun walk ([], _) = fail (JsonPos.Pointer, "E_DOC_MISSING", "missing object key '" ^ tok ^ "'")
                | walk (JsonCst.ObjMember m :: tail, acc) =
                    if #key m = tok then
                      let
                        val mIndent =
                          let val lt = JsonCst.rawToString (src, #leadTrivia m)
                          in if JsonCst.hasNewline lt then JsonCst.trailingIndent lt else curIndent end
                        val v' = go (rest, #value m, mIndent)
                        val m' = JsonCst.ObjMember {
                          leadTrivia = #leadTrivia m, key = #key m, keyRaw = #keyRaw m,
                          afterKeyTrivia = #afterKeyTrivia m, colon = #colon m,
                          beforeValTrivia = #beforeValTrivia m, value = v',
                          afterValTrivia = #afterValTrivia m, comma = #comma m,
                          inlineTrivia = #inlineTrivia m
                        }
                      in
                        JsonCst.NObject {
                          raw = NONE, openTok = openTok,
                          members = List.revAppend (acc, m' :: tail),
                          trailingTrivia = trailingTrivia, closeTok = closeTok
                        }
                      end
                    else walk (tail, JsonCst.ObjMember m :: acc)
            in walk (members, []) end
        | go (tok :: rest, JsonCst.NArray {openTok, items, trailingTrivia, closeTok, ...}, curIndent) =
            (case parseArrIdx tok of
               NONE => fail (JsonPos.Pointer, "E_DOC_INDEX", "invalid array index '" ^ tok ^ "'")
             | SOME idx =>
                 let
                   fun walk (_, [], _) = fail (JsonPos.Pointer, "E_DOC_BOUNDS", "array index out of bounds")
                     | walk (0, JsonCst.ArrItem it :: tail, acc) =
                         let
                           val itIndent =
                             let val lt = JsonCst.rawToString (src, #leadTrivia it)
                             in if JsonCst.hasNewline lt then JsonCst.trailingIndent lt else curIndent end
                           val v' = go (rest, #value it, itIndent)
                           val it' = JsonCst.ArrItem {
                             leadTrivia = #leadTrivia it, value = v',
                             afterValTrivia = #afterValTrivia it, comma = #comma it,
                             inlineTrivia = #inlineTrivia it
                           }
                         in
                           JsonCst.NArray {
                             raw = NONE, openTok = openTok,
                             items = List.revAppend (acc, it' :: tail),
                             trailingTrivia = trailingTrivia, closeTok = closeTok
                           }
                         end
                     | walk (i, x :: tail, acc) = walk (i - 1, tail, x :: acc)
                 in walk (idx, items, []) end)
        | go _ = fail (JsonPos.Pointer, "E_DOC_TYPE", "cannot traverse scalar JSON node")
    in
      go (tokens, root, rootIndent)
    end

  fun splitLast [] = NONE
    | splitLast xs =
        let val revXs = List.rev xs
        in SOME (List.rev (tl revXs), hd revXs) end

  (* ---- Surgical minimal-diff updates ---- *)

  fun set (d as JsonCst.Doc r, ptr : JsonPointer.pointer, newVal : Json.value) : doc =
    let
      val src = #source r
      val eol = #eol r
      val allowT = allowCommentsOf (#cfg r)
      val rootIndent = JsonCst.trailingIndent (JsonCst.rawToString (src, #leadTrivia r))
    in
      case splitLast (JsonPointer.tokens ptr) of
        NONE =>
          withRoot (d, JsonCst.formatDirtyValue (newVal, rootIndent, "  ", eol), 1, 0, 0)
      | SOME (parentToks, lastTok) =>
          let
            val didInsert = ref false
            val newRoot = updateNodeAt (src, parentToks, #root r, rootIndent, fn (parentNode, pIndent) =>
              case parentNode of
                JsonCst.NObject {openTok, members, trailingTrivia, closeTok, ...} =>
                  let
                    val style = JsonCst.inferObjStyle (src, members, trailingTrivia, pIndent, eol, allowT)
                    fun updateExisting ([], _) = NONE
                      | updateExisting (JsonCst.ObjMember m :: tail, acc) =
                          if #key m = lastTok then
                            let
                              val mIndent =
                                let val lt = JsonCst.rawToString (src, #leadTrivia m)
                                in if JsonCst.hasNewline lt then JsonCst.trailingIndent lt else #itemIndent style end
                              val m' = JsonCst.ObjMember {
                                leadTrivia = #leadTrivia m, key = #key m, keyRaw = #keyRaw m,
                                afterKeyTrivia = #afterKeyTrivia m, colon = #colon m,
                                beforeValTrivia = #beforeValTrivia m,
                                value = JsonCst.formatDirtyValue (newVal, mIndent, #step style, eol),
                                afterValTrivia = #afterValTrivia m, comma = #comma m,
                                inlineTrivia = #inlineTrivia m
                              }
                            in SOME (List.revAppend (acc, m' :: tail)) end
                          else updateExisting (tail, JsonCst.ObjMember m :: acc)
                  in
                    case updateExisting (members, []) of
                      SOME ms' =>
                        JsonCst.NObject {raw = NONE, openTok = openTok, members = ms',
                                         trailingTrivia = trailingTrivia, closeTok = closeTok}
                    | NONE =>
                        let
                          val () = didInsert := true
                          val wasEmpty = List.null members
                          val prevMs = JsonCst.ensureLastMemberComma members
                          val newMem = JsonCst.mkNewMember (lastTok, newVal, style, wasEmpty, #useTrailingComma style)
                        in
                          JsonCst.NObject {raw = NONE, openTok = openTok, members = prevMs @ [newMem],
                                           trailingTrivia = trailingTrivia, closeTok = closeTok}
                        end
                  end
              | JsonCst.NArray {openTok, items, trailingTrivia, closeTok, ...} =>
                  let
                    val style = JsonCst.inferArrStyle (src, items, trailingTrivia, pIndent, eol, allowT)
                  in
                    if lastTok = "-" then
                      let
                        val () = didInsert := true
                        val wasEmpty = List.null items
                        val prevIts = JsonCst.ensureLastItemComma items
                        val newIt = JsonCst.mkNewItem (newVal, style, wasEmpty, #useTrailingComma style)
                      in
                        JsonCst.NArray {raw = NONE, openTok = openTok, items = prevIts @ [newIt],
                                        trailingTrivia = trailingTrivia, closeTok = closeTok}
                      end
                    else
                      case parseArrIdx lastTok of
                        NONE => fail (JsonPos.Pointer, "E_DOC_INDEX", "invalid array index '" ^ lastTok ^ "'")
                      | SOME idx =>
                          let val len = List.length items
                          in
                            if idx < 0 orelse idx > len then
                              fail (JsonPos.Pointer, "E_DOC_BOUNDS", "array index out of bounds")
                            else if idx = len then
                              let
                                val () = didInsert := true
                                val wasEmpty = List.null items
                                val prevIts = JsonCst.ensureLastItemComma items
                                val newIt = JsonCst.mkNewItem (newVal, style, wasEmpty, #useTrailingComma style)
                              in
                                JsonCst.NArray {raw = NONE, openTok = openTok, items = prevIts @ [newIt],
                                                trailingTrivia = trailingTrivia, closeTok = closeTok}
                              end
                            else
                              let
                                fun rep (_, [], _) = fail (JsonPos.Pointer, "E_DOC_BOUNDS", "array index out of bounds")
                                  | rep (0, JsonCst.ArrItem it :: tail, acc) =
                                      let
                                        val itIndent =
                                          let val lt = JsonCst.rawToString (src, #leadTrivia it)
                                          in if JsonCst.hasNewline lt then JsonCst.trailingIndent lt else #itemIndent style end
                                        val it' = JsonCst.ArrItem {
                                          leadTrivia = #leadTrivia it,
                                          value = JsonCst.formatDirtyValue (newVal, itIndent, #step style, eol),
                                          afterValTrivia = #afterValTrivia it, comma = #comma it,
                                          inlineTrivia = #inlineTrivia it
                                        }
                                      in List.revAppend (acc, it' :: tail) end
                                  | rep (i, x :: tail, acc) = rep (i - 1, tail, x :: acc)
                              in
                                JsonCst.NArray {raw = NONE, openTok = openTok, items = rep (idx, items, []),
                                                trailingTrivia = trailingTrivia, closeTok = closeTok}
                              end
                          end
                  end
              | _ => fail (JsonPos.Pointer, "E_DOC_TYPE", "parent of set target is not an object or array"))
          in
            if !didInsert then withRoot (d, newRoot, 0, 1, 0)
            else withRoot (d, newRoot, 1, 0, 0)
          end
    end

  fun modify (d, ptr, f) =
    case get (d, ptr) of
      SOME v => set (d, ptr, f v)
    | NONE => fail (JsonPos.Pointer, "E_DOC_MISSING", "modify target does not exist")

  fun delete (d as JsonCst.Doc r, ptr : JsonPointer.pointer) : doc =
    let
      val src = #source r
      val eol = #eol r
      val allowT = allowCommentsOf (#cfg r)
      val rootIndent = JsonCst.trailingIndent (JsonCst.rawToString (src, #leadTrivia r))
    in
      case splitLast (JsonPointer.tokens ptr) of
        NONE => fail (JsonPos.Pointer, "E_DOC_ROOT", "cannot delete root JSON document value")
      | SOME (parentToks, lastTok) =>
          let
            val newRoot = updateNodeAt (src, parentToks, #root r, rootIndent, fn (parentNode, pIndent) =>
              case parentNode of
                JsonCst.NObject {openTok, members, trailingTrivia, closeTok, ...} =>
                  let
                    val style = JsonCst.inferObjStyle (src, members, trailingTrivia, pIndent, eol, allowT)
                    fun del ([], found, acc) =
                          if found then List.rev acc
                          else fail (JsonPos.Pointer, "E_DOC_MISSING", "delete key '" ^ lastTok ^ "' does not exist")
                      | del (JsonCst.ObjMember m :: tail, found, acc) =
                          if #key m = lastTok andalso not found then del (tail, true, acc)
                          else del (tail, found, JsonCst.ObjMember m :: acc)
                    val ms' = JsonCst.fixMembersAfterDelete (src, del (members, false, []), #useTrailingComma style, #multiLine style)
                    val trail' =
                      if List.null ms' andalso JsonCst.isWhitespaceOnly (JsonCst.rawToString (src, trailingTrivia))
                      then JsonCst.Dirty "" else trailingTrivia
                  in
                    JsonCst.NObject {raw = NONE, openTok = openTok, members = ms',
                                     trailingTrivia = trail', closeTok = closeTok}
                  end
              | JsonCst.NArray {openTok, items, trailingTrivia, closeTok, ...} =>
                  let
                    val style = JsonCst.inferArrStyle (src, items, trailingTrivia, pIndent, eol, allowT)
                  in
                    case parseArrIdx lastTok of
                      NONE => fail (JsonPos.Pointer, "E_DOC_INDEX", "invalid array index '" ^ lastTok ^ "'")
                    | SOME idx =>
                        let
                          fun del (_, [], _) = fail (JsonPos.Pointer, "E_DOC_BOUNDS", "array index out of bounds")
                            | del (0, _ :: tail, acc) = List.revAppend (acc, tail)
                            | del (i, x :: tail, acc) = del (i - 1, tail, x :: acc)
                          val its' = JsonCst.fixItemsAfterDelete (src, del (idx, items, []), #useTrailingComma style, #multiLine style)
                          val trail' =
                            if List.null its' andalso JsonCst.isWhitespaceOnly (JsonCst.rawToString (src, trailingTrivia))
                            then JsonCst.Dirty "" else trailingTrivia
                        in
                          JsonCst.NArray {raw = NONE, openTok = openTok, items = its',
                                          trailingTrivia = trail', closeTok = closeTok}
                        end
                  end
              | _ => fail (JsonPos.Pointer, "E_DOC_TYPE", "delete parent is not an object or array"))
          in
            withRoot (d, newRoot, 0, 0, 1)
          end
    end

  fun insertAround (beforeFlag : bool)
      (d as JsonCst.Doc r, objPtr : JsonPointer.pointer, existingKey : string, newKey : string, v : Json.value) : doc =
    let
      val src = #source r
      val eol = #eol r
      val allowT = allowCommentsOf (#cfg r)
      val rootIndent = JsonCst.trailingIndent (JsonCst.rawToString (src, #leadTrivia r))
      val newRoot = updateNodeAt (src, JsonPointer.tokens objPtr, #root r, rootIndent, fn (node, pIndent) =>
        case node of
          JsonCst.NObject {openTok, members, trailingTrivia, closeTok, ...} =>
            let
              val style = JsonCst.inferObjStyle (src, members, trailingTrivia, pIndent, eol, allowT)
              fun ins ([], _) = fail (JsonPos.Pointer, "E_DOC_MISSING", "target key '" ^ existingKey ^ "' not found")
                | ins ((m as JsonCst.ObjMember mr) :: tail, acc) =
                    if #key mr = existingKey then
                      if beforeFlag then
                        let
                          val isFirst = List.null acc
                          val newMem = JsonCst.mkNewMember (newKey, v, style, isFirst, true)
                          (* If single-line and m was previously first, ensure space before m without clobbering comments *)
                          val m' =
                            if isFirst andalso not (#multiLine style) then
                              let val lt = JsonCst.rawToString (src, #leadTrivia mr)
                              in
                                if String.isPrefix " " lt orelse String.isPrefix "\t" lt then m
                                else
                                  JsonCst.ObjMember {
                                    leadTrivia = JsonCst.Dirty (" " ^ lt), key = #key mr, keyRaw = #keyRaw mr,
                                    afterKeyTrivia = #afterKeyTrivia mr, colon = #colon mr,
                                    beforeValTrivia = #beforeValTrivia mr, value = #value mr,
                                    afterValTrivia = #afterValTrivia mr, comma = #comma mr,
                                    inlineTrivia = #inlineTrivia mr
                                  }
                              end
                            else m
                        in List.revAppend (acc, newMem :: m' :: tail) end
                      else
                        let
                          val isLast = List.null tail
                          val m' = JsonCst.ensureMemberComma m
                          val hasComma = not isLast orelse #useTrailingComma style
                          val newMem = JsonCst.mkNewMember (newKey, v, style, false, hasComma)
                        in List.revAppend (acc, m' :: newMem :: tail) end
                    else ins (tail, m :: acc)
            in
              JsonCst.NObject {raw = NONE, openTok = openTok, members = ins (members, []),
                               trailingTrivia = trailingTrivia, closeTok = closeTok}
            end
        | _ => fail (JsonPos.Pointer, "E_DOC_TYPE", "insertBefore/insertAfter target is not an object"))
    in
      withRoot (d, newRoot, 0, 1, 0)
    end

  val insertBefore = insertAround true
  val insertAfter = insertAround false

  fun renameKey (d as JsonCst.Doc r, objPtr : JsonPointer.pointer, oldKey : string, newKey : string) : doc =
    let
      val src = #source r
      val rootIndent = JsonCst.trailingIndent (JsonCst.rawToString (src, #leadTrivia r))
      val escOpts = {canonical = false, asciiOnly = false, latin1Fallback = false}
      val newRoot = updateNodeAt (src, JsonPointer.tokens objPtr, #root r, rootIndent, fn (node, _) =>
        case node of
          JsonCst.NObject {openTok, members, trailingTrivia, closeTok, ...} =>
            let
              fun ren ([], found, acc) =
                    if found then List.rev acc
                    else fail (JsonPos.Pointer, "E_DOC_MISSING", "renameKey target '" ^ oldKey ^ "' not found")
                | ren (JsonCst.ObjMember m :: tail, found, acc) =
                    if #key m = oldKey andalso not found then
                      let
                        val m' = JsonCst.ObjMember {
                          leadTrivia = #leadTrivia m, key = newKey,
                          keyRaw = JsonCst.Dirty (JsonUtil.escapeString escOpts newKey),
                          afterKeyTrivia = #afterKeyTrivia m, colon = #colon m,
                          beforeValTrivia = #beforeValTrivia m, value = #value m,
                          afterValTrivia = #afterValTrivia m, comma = #comma m,
                          inlineTrivia = #inlineTrivia m
                        }
                      in ren (tail, true, m' :: acc) end
                    else ren (tail, found, JsonCst.ObjMember m :: acc)
            in
              JsonCst.NObject {raw = NONE, openTok = openTok, members = ren (members, false, []),
                               trailingTrivia = trailingTrivia, closeTok = closeTok}
            end
        | _ => fail (JsonPos.Pointer, "E_DOC_TYPE", "renameKey target is not an object"))
    in
      withRoot (d, newRoot, 1, 0, 0)
    end

  fun mergeObject (d, objPtr, entries) =
    List.foldl (fn ((k, v), acc) => set (acc, JsonPointer.child (objPtr, k), v)) d entries

  fun insertArrayAt (d as JsonCst.Doc r, arrPtr : JsonPointer.pointer, idx : int, v : Json.value) : doc =
    let
      val src = #source r
      val eol = #eol r
      val allowT = allowCommentsOf (#cfg r)
      val rootIndent = JsonCst.trailingIndent (JsonCst.rawToString (src, #leadTrivia r))
      val newRoot = updateNodeAt (src, JsonPointer.tokens arrPtr, #root r, rootIndent, fn (node, pIndent) =>
        case node of
          JsonCst.NArray {openTok, items, trailingTrivia, closeTok, ...} =>
            let
              val len = List.length items
              val () =
                if idx < 0 orelse idx > len then
                  fail (JsonPos.Pointer, "E_DOC_BOUNDS", "insertArrayAt index out of bounds")
                else ()
              val style = JsonCst.inferArrStyle (src, items, trailingTrivia, pIndent, eol, allowT)
              val wasEmpty = len = 0
              val items' =
                if idx = len then
                  let
                    val prev = JsonCst.ensureLastItemComma items
                    val newIt = JsonCst.mkNewItem (v, style, wasEmpty, #useTrailingComma style)
                  in prev @ [newIt] end
                else
                  let
                    fun ins (0, rest, acc) =
                          let
                            val isFirst = List.null acc
                            val newIt = JsonCst.mkNewItem (v, style, isFirst, true)
                            val rest' =
                              case rest of
                                JsonCst.ArrItem it :: tail =>
                                  if isFirst andalso not (#multiLine style) then
                                    let val lt = JsonCst.rawToString (src, #leadTrivia it)
                                    in
                                      if String.isPrefix " " lt orelse String.isPrefix "\t" lt then rest
                                      else
                                        JsonCst.ArrItem {
                                          leadTrivia = JsonCst.Dirty (" " ^ lt), value = #value it,
                                          afterValTrivia = #afterValTrivia it, comma = #comma it,
                                          inlineTrivia = #inlineTrivia it
                                        } :: tail
                                    end
                                  else rest
                              | [] => []
                          in List.revAppend (acc, newIt :: rest') end
                      | ins (i, x :: rest, acc) = ins (i - 1, rest, x :: acc)
                      | ins (_, [], acc) = List.rev acc
                  in ins (idx, items, []) end
            in
              JsonCst.NArray {raw = NONE, openTok = openTok, items = items',
                              trailingTrivia = trailingTrivia, closeTok = closeTok}
            end
        | _ => fail (JsonPos.Pointer, "E_DOC_TYPE", "insertArrayAt target is not an array"))
    in
      withRoot (d, newRoot, 0, 1, 0)
    end

  fun appendArray (d, arrPtr, v) = set (d, JsonPointer.append arrPtr, v)
  fun prependArray (d, arrPtr, v) = insertArrayAt (d, arrPtr, 0, v)

  (* ---- Lossless RFC 6902 applyPatch & RFC 7396 applyMergePatch ---- *)

  fun applyPatch (d as JsonCst.Doc r, ops : JsonPatch.patch) : doc =
    let
      val copyBudget = ref (#maxPatchCopyNodes (JsonConfig.limitsOf (#cfg r)))
      fun chargeCopyNode (nd : JsonCst.node) : unit =
        case !copyBudget of
          NONE => ()
        | SOME rem =>
            let
              fun count (node, left) =
                let val left1 = left - 1
                in
                  if left1 < 0 then
                    fail (JsonPos.Limit, "E_PATCH_COPY_LIMIT",
                          "RFC 6902 copy operation exceeds maxPatchCopyNodes limit")
                  else
                    case node of
                      JsonCst.NArray {items, ...} =>
                        List.foldl (fn (JsonCst.ArrItem it, l) => count (#value it, l)) left1 items
                    | JsonCst.NObject {members, ...} =>
                        List.foldl (fn (JsonCst.ObjMember m, l) => count (#value m, l)) left1 members
                    | _ => left1
                end
            in copyBudget := SOME (count (nd, rem)) end

      fun wrapPatchErr (code, f) =
        f ()
        handle JsonPos.JsonError e =>
          if #category e = JsonPos.Pointer then fail (JsonPos.Patch, code, #message e)
          else raise JsonPos.JsonError e

      fun applyAdd (curDoc, path, value) =
        case splitLast (JsonPointer.tokens path) of
          NONE => set (curDoc, path, value)
        | SOME (parentToks, lastTok) =>
            let val parentPtr = JsonPointer.fromTokens parentToks
            in
              case getNode (curDoc, parentPtr) of
                SOME (JsonCst.NArray _) =>
                  if lastTok = "-" then wrapPatchErr ("E_PATCH_ADD", fn () => appendArray (curDoc, parentPtr, value))
                  else
                    (case parseArrIdx lastTok of
                       SOME idx => wrapPatchErr ("E_PATCH_BOUNDS", fn () => insertArrayAt (curDoc, parentPtr, idx, value))
                     | NONE => fail (JsonPos.Patch, "E_PATCH_INDEX", "invalid array index in add"))
              | SOME (JsonCst.NObject _) => wrapPatchErr ("E_PATCH_ADD", fn () => set (curDoc, path, value))
              | _ => fail (JsonPos.Patch, "E_PATCH_PARENT", "missing or scalar parent in add")
            end

      fun applyOne (opItem, curDoc) =
        case opItem of
          JsonPatch.Add {path, value} => applyAdd (curDoc, path, value)
        | JsonPatch.Remove {path} =>
            wrapPatchErr ("E_PATCH_REMOVE", fn () => delete (curDoc, path))
        | JsonPatch.Replace {path, value} =>
            if exists (curDoc, path) then wrapPatchErr ("E_PATCH_REPLACE", fn () => set (curDoc, path, value))
            else fail (JsonPos.Patch, "E_PATCH_MISSING", "replace target does not exist")
        | JsonPatch.Move {from, path} =>
            if JsonPointer.isProperPrefix (from, path) then
              fail (JsonPos.Patch, "E_PATCH_MOVE_SELF", "move 'from' cannot be a proper prefix of 'path'")
            else if from = path then
              if exists (curDoc, from) then curDoc
              else fail (JsonPos.Patch, "E_PATCH_MISSING", "move source does not exist")
            else
              (case get (curDoc, from) of
                 NONE => fail (JsonPos.Patch, "E_PATCH_MISSING", "move source does not exist")
               | SOME v => applyAdd (wrapPatchErr ("E_PATCH_REMOVE", fn () => delete (curDoc, from)), path, v))
        | JsonPatch.Copy {from, path} =>
            (case getNode (curDoc, from) of
               NONE => fail (JsonPos.Patch, "E_PATCH_MISSING", "copy source does not exist")
             | SOME nd => (chargeCopyNode nd; applyAdd (curDoc, path, JsonCst.nodeToValue nd)))
        | JsonPatch.Test {path, value} =>
            (case get (curDoc, path) of
               NONE => fail (JsonPos.PatchTestFailed, "E_PATCH_TEST", "test target does not exist")
             | SOME actual =>
                 if Json.equal (actual, value) then curDoc
                 else fail (JsonPos.PatchTestFailed, "E_PATCH_TEST", "test value mismatch"))
    in
      List.foldl applyOne d ops
    end

  fun applyMergePatch (d : doc, mergePatch : Json.value) : doc =
    let
      fun deleteAll (acc, ptr) =
        if exists (acc, ptr) then deleteAll (delete (acc, ptr), ptr) else acc
      fun applyAt (curDoc, ptr, mp) =
        case mp of
          Json.Object pms =>
            let
              val curDoc1 =
                case getNode (curDoc, ptr) of
                  SOME (JsonCst.NObject _) => curDoc
                | _ => set (curDoc, ptr, Json.Object [])
            in
              List.foldl (fn ((k, pv), acc) =>
                let val childPtr = JsonPointer.child (ptr, k)
                in
                  case pv of
                    Json.Null => deleteAll (acc, childPtr)
                  | Json.Object _ => applyAt (acc, childPtr, pv)
                  | _ => set (acc, childPtr, pv)
                end) curDoc1 pms
            end
        | _ => set (curDoc, ptr, mp)
    in
      applyAt (d, JsonPointer.root, mergePatch)
    end

  (* ---- JSONC / JSON5 comment getters and setters ---- *)

  fun headerComment (JsonCst.Doc r, ptr : JsonPointer.pointer) : string option =
    let
      val src = #source r
      fun go ([], _) = JsonCst.extractHeaderComment (JsonCst.rawToString (src, #leadTrivia r))
        | go ([tok], JsonCst.NObject {members, ...}) =
            (case List.find (fn JsonCst.ObjMember m => #key m = tok) members of
               SOME (JsonCst.ObjMember m) => JsonCst.extractHeaderComment (JsonCst.rawToString (src, #leadTrivia m))
             | NONE => NONE)
        | go ([tok], JsonCst.NArray {items, ...}) =
            (case parseArrIdx tok of
               NONE => NONE
             | SOME idx =>
                 let
                   fun nth (_, []) = NONE
                     | nth (0, JsonCst.ArrItem it :: _) =
                         JsonCst.extractHeaderComment (JsonCst.rawToString (src, #leadTrivia it))
                     | nth (i, _ :: xs) = nth (i - 1, xs)
                 in nth (idx, items) end)
        | go (tok :: rest, JsonCst.NObject {members, ...}) =
            (case List.find (fn JsonCst.ObjMember m => #key m = tok) members of
               SOME (JsonCst.ObjMember m) => go (rest, #value m)
             | NONE => NONE)
        | go (tok :: rest, JsonCst.NArray {items, ...}) =
            (case parseArrIdx tok of
               NONE => NONE
             | SOME idx =>
                 let
                   fun nth (_, []) = NONE
                     | nth (0, JsonCst.ArrItem it :: _) = go (rest, #value it)
                     | nth (i, _ :: xs) = nth (i - 1, xs)
                 in nth (idx, items) end)
        | go _ = NONE
    in
      go (JsonPointer.tokens ptr, #root r)
    end

  fun inlineComment (JsonCst.Doc r, ptr : JsonPointer.pointer) : string option =
    let
      val src = #source r
      fun go ([], _) = JsonCst.extractInlineComment (JsonCst.rawToString (src, #trailTrivia r))
        | go ([tok], JsonCst.NObject {members, ...}) =
            (case List.find (fn JsonCst.ObjMember m => #key m = tok) members of
               SOME (JsonCst.ObjMember m) => JsonCst.extractInlineComment (JsonCst.rawToString (src, #inlineTrivia m))
             | NONE => NONE)
        | go ([tok], JsonCst.NArray {items, ...}) =
            (case parseArrIdx tok of
               NONE => NONE
             | SOME idx =>
                 let
                   fun nth (_, []) = NONE
                     | nth (0, JsonCst.ArrItem it :: _) =
                         JsonCst.extractInlineComment (JsonCst.rawToString (src, #inlineTrivia it))
                     | nth (i, _ :: xs) = nth (i - 1, xs)
                 in nth (idx, items) end)
        | go (tok :: rest, JsonCst.NObject {members, ...}) =
            (case List.find (fn JsonCst.ObjMember m => #key m = tok) members of
               SOME (JsonCst.ObjMember m) => go (rest, #value m)
             | NONE => NONE)
        | go (tok :: rest, JsonCst.NArray {items, ...}) =
            (case parseArrIdx tok of
               NONE => NONE
             | SOME idx =>
                 let
                   fun nth (_, []) = NONE
                     | nth (0, JsonCst.ArrItem it :: _) = go (rest, #value it)
                     | nth (i, _ :: xs) = nth (i - 1, xs)
                 in nth (idx, items) end)
        | go _ = NONE
    in
      go (JsonPointer.tokens ptr, #root r)
    end

  fun setHeaderComment (d as JsonCst.Doc r, ptr : JsonPointer.pointer, commentOpt : string option) : doc =
    let
      val () = requireCommentDialect (#cfg r)
      val src = #source r
      val eol = #eol r
      val rootIndent = JsonCst.trailingIndent (JsonCst.rawToString (src, #leadTrivia r))
    in
      case splitLast (JsonPointer.tokens ptr) of
        NONE =>
          JsonCst.Doc {
            source = src, cfg = #cfg r, bom = #bom r, eol = eol,
            leadTrivia = JsonCst.replaceHeaderComment (#cfg r, JsonCst.rawToString (src, #leadTrivia r), commentOpt, eol, true),
            root = #root r, trailTrivia = #trailTrivia r,
            rewritten = #rewritten r + 1, inserted = #inserted r, deleted = #deleted r
          }
      | SOME (parentToks, lastTok) =>
          let
            val newRoot = updateNodeAt (src, parentToks, #root r, rootIndent, fn (parentNode, _) =>
              case parentNode of
                JsonCst.NObject {openTok, members, trailingTrivia, closeTok, ...} =>
                  let
                    fun upd ([], found, acc) =
                          if found then List.rev acc
                          else fail (JsonPos.Pointer, "E_DOC_MISSING", "comment target '" ^ lastTok ^ "' not found")
                      | upd (JsonCst.ObjMember m :: tail, found, acc) =
                          if #key m = lastTok andalso not found then
                            let
                              val lead' = JsonCst.replaceHeaderComment (#cfg r, JsonCst.rawToString (src, #leadTrivia m), commentOpt, eol, false)
                              val m' = JsonCst.ObjMember {
                                leadTrivia = lead', key = #key m, keyRaw = #keyRaw m,
                                afterKeyTrivia = #afterKeyTrivia m, colon = #colon m,
                                beforeValTrivia = #beforeValTrivia m, value = #value m,
                                afterValTrivia = #afterValTrivia m, comma = #comma m,
                                inlineTrivia = #inlineTrivia m
                              }
                            in upd (tail, true, m' :: acc) end
                          else upd (tail, found, JsonCst.ObjMember m :: acc)
                  in
                    JsonCst.NObject {raw = NONE, openTok = openTok, members = upd (members, false, []),
                                     trailingTrivia = trailingTrivia, closeTok = closeTok}
                  end
              | JsonCst.NArray {openTok, items, trailingTrivia, closeTok, ...} =>
                  (case parseArrIdx lastTok of
                     NONE => fail (JsonPos.Pointer, "E_DOC_INDEX", "invalid array index '" ^ lastTok ^ "'")
                   | SOME idx =>
                       let
                         fun upd (_, [], _) = fail (JsonPos.Pointer, "E_DOC_BOUNDS", "array index out of bounds")
                           | upd (0, JsonCst.ArrItem it :: tail, acc) =
                               let
                                 val lead' = JsonCst.replaceHeaderComment (#cfg r, JsonCst.rawToString (src, #leadTrivia it), commentOpt, eol, false)
                                 val it' = JsonCst.ArrItem {
                                   leadTrivia = lead', value = #value it,
                                   afterValTrivia = #afterValTrivia it, comma = #comma it,
                                   inlineTrivia = #inlineTrivia it
                                 }
                               in List.revAppend (acc, it' :: tail) end
                           | upd (i, x :: tail, acc) = upd (i - 1, tail, x :: acc)
                       in
                         JsonCst.NArray {raw = NONE, openTok = openTok, items = upd (idx, items, []),
                                         trailingTrivia = trailingTrivia, closeTok = closeTok}
                       end)
              | _ => fail (JsonPos.Pointer, "E_DOC_TYPE", "comment target parent is not an object or array"))
          in
            withRoot (d, newRoot, 1, 0, 0)
          end
    end

  fun setInlineComment (d as JsonCst.Doc r, ptr : JsonPointer.pointer, commentOpt : string option) : doc =
    let
      val () = requireCommentDialect (#cfg r)
      val src = #source r
      val eol = #eol r
      val rootIndent = JsonCst.trailingIndent (JsonCst.rawToString (src, #leadTrivia r))
      val inl = JsonCst.replaceInlineComment (#cfg r, commentOpt)
      val needNl = Option.isSome commentOpt
      fun ensureNextMemberNl [] = []
        | ensureNextMemberNl (JsonCst.ObjMember nm :: rest) =
            JsonCst.ObjMember {
              leadTrivia = JsonCst.ensureLeadingNewline (src, #leadTrivia nm, eol),
              key = #key nm, keyRaw = #keyRaw nm, afterKeyTrivia = #afterKeyTrivia nm,
              colon = #colon nm, beforeValTrivia = #beforeValTrivia nm, value = #value nm,
              afterValTrivia = #afterValTrivia nm, comma = #comma nm, inlineTrivia = #inlineTrivia nm
            } :: rest
      fun ensureNextItemNl [] = []
        | ensureNextItemNl (JsonCst.ArrItem ni :: rest) =
            JsonCst.ArrItem {
              leadTrivia = JsonCst.ensureLeadingNewline (src, #leadTrivia ni, eol),
              value = #value ni, afterValTrivia = #afterValTrivia ni,
              comma = #comma ni, inlineTrivia = #inlineTrivia ni
            } :: rest
    in
      case splitLast (JsonPointer.tokens ptr) of
        NONE =>
          JsonCst.Doc {
            source = src, cfg = #cfg r, bom = #bom r, eol = eol,
            leadTrivia = #leadTrivia r, root = #root r,
            trailTrivia = JsonCst.Dirty (JsonCst.rawToString (src, inl) ^ eol),
            rewritten = #rewritten r + 1, inserted = #inserted r, deleted = #deleted r
          }
      | SOME (parentToks, lastTok) =>
          let
            val newRoot = updateNodeAt (src, parentToks, #root r, rootIndent, fn (parentNode, _) =>
              case parentNode of
                JsonCst.NObject {openTok, members, trailingTrivia, closeTok, ...} =>
                  let
                    fun upd ([], _) =
                          fail (JsonPos.Pointer, "E_DOC_MISSING", "comment target '" ^ lastTok ^ "' not found")
                      | upd (JsonCst.ObjMember m :: tail, acc) =
                          if #key m = lastTok then
                            let
                              val m' = JsonCst.ObjMember {
                                leadTrivia = #leadTrivia m, key = #key m, keyRaw = #keyRaw m,
                                afterKeyTrivia = #afterKeyTrivia m, colon = #colon m,
                                beforeValTrivia = #beforeValTrivia m, value = #value m,
                                afterValTrivia = #afterValTrivia m, comma = #comma m,
                                inlineTrivia = inl
                              }
                              val (tail', trail') =
                                if needNl then
                                  case tail of
                                    [] => ([], JsonCst.ensureLeadingNewline (src, trailingTrivia, eol))
                                  | _ => (ensureNextMemberNl tail, trailingTrivia)
                                else (tail, trailingTrivia)
                            in (List.revAppend (acc, m' :: tail'), trail') end
                          else upd (tail, JsonCst.ObjMember m :: acc)
                    val (ms', trail') = upd (members, [])
                  in
                    JsonCst.NObject {raw = NONE, openTok = openTok, members = ms',
                                     trailingTrivia = trail', closeTok = closeTok}
                  end
              | JsonCst.NArray {openTok, items, trailingTrivia, closeTok, ...} =>
                  (case parseArrIdx lastTok of
                     NONE => fail (JsonPos.Pointer, "E_DOC_INDEX", "invalid array index '" ^ lastTok ^ "'")
                   | SOME idx =>
                       let
                         fun upd (_, [], _) = fail (JsonPos.Pointer, "E_DOC_BOUNDS", "array index out of bounds")
                           | upd (0, JsonCst.ArrItem it :: tail, acc) =
                               let
                                 val it' = JsonCst.ArrItem {
                                   leadTrivia = #leadTrivia it, value = #value it,
                                   afterValTrivia = #afterValTrivia it, comma = #comma it,
                                   inlineTrivia = inl
                                 }
                                 val (tail', trail') =
                                   if needNl then
                                     case tail of
                                       [] => ([], JsonCst.ensureLeadingNewline (src, trailingTrivia, eol))
                                     | _ => (ensureNextItemNl tail, trailingTrivia)
                                   else (tail, trailingTrivia)
                               in (List.revAppend (acc, it' :: tail'), trail') end
                           | upd (i, x :: tail, acc) = upd (i - 1, tail, x :: acc)
                         val (its', trail') = upd (idx, items, [])
                       in
                         JsonCst.NArray {raw = NONE, openTok = openTok, items = its',
                                         trailingTrivia = trail', closeTok = closeTok}
                       end)
              | _ => fail (JsonPos.Pointer, "E_DOC_TYPE", "comment target parent is not an object or array"))
          in
            withRoot (d, newRoot, 1, 0, 0)
          end
    end

  (* ---- Atomic file persistence ---- *)

  fun writeFile (path : string) (d : doc) : unit =
    JsonUtil.writeFileAtomic (path, Byte.bytesToString (toBytes d))

  fun updateFile (cfg : JsonConfig.config) (path : string) (f : doc -> doc) : diff_stats =
    let
      val beforeDoc = parseFile cfg path
      val beforeBytes = toBytes beforeDoc
      val afterDoc = f beforeDoc
      val (afterStr, stats) = JsonCst.renderWithStats afterDoc
      val afterBytes =
        case afterDoc of
          JsonCst.Doc r => Byte.stringToBytes (if #bom r then "\239\187\191" ^ afterStr else afterStr)
      val () =
        if afterBytes <> beforeBytes then
          JsonUtil.writeFileAtomic (path, Byte.bytesToString afterBytes)
        else ()
    in
      stats
    end
end
