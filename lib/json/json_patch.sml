(* RFC 6902 JSON Patch (atomic apply, copy-bomb bounds, minimal structural diff)
   and RFC 7396 JSON Merge Patch. *)

(* Implements: JSON_PATCH *)
structure JsonPatch :> JSON_PATCH =
struct
  datatype operation =
      Add of {path : JsonPointer.pointer, value : Json.value}
    | Remove of {path : JsonPointer.pointer}
    | Replace of {path : JsonPointer.pointer, value : Json.value}
    | Move of {from : JsonPointer.pointer, path : JsonPointer.pointer}
    | Copy of {from : JsonPointer.pointer, path : JsonPointer.pointer}
    | Test of {path : JsonPointer.pointer, value : Json.value}

  type patch = operation list

  fun fail (cat, code, msg) =
    raise JsonPos.JsonError {
      category = cat,
      code = code,
      message = msg,
      span = JsonPos.emptySpan,
      context = NONE
    }

  fun reqString (obj, name) =
    case Json.member (name, obj) of
      SOME (Json.String s) => s
    | SOME _ => fail (JsonPos.Patch, "E_PATCH_FIELD", "patch field '" ^ name ^ "' must be a string")
    | NONE => fail (JsonPos.Patch, "E_PATCH_FIELD", "missing required patch field '" ^ name ^ "'")

  fun reqValue (obj, name) =
    case Json.member (name, obj) of
      SOME v => v
    | NONE => fail (JsonPos.Patch, "E_PATCH_FIELD", "missing required patch field '" ^ name ^ "'")

  fun fromJson (Json.Array items) : patch =
        List.map (fn item =>
          case item of
            Json.Object _ =>
              let
                val opName = reqString (item, "op")
                val path = JsonPointer.parse (reqString (item, "path"))
              in
                case opName of
                  "add" => Add {path = path, value = reqValue (item, "value")}
                | "remove" => Remove {path = path}
                | "replace" => Replace {path = path, value = reqValue (item, "value")}
                | "move" => Move {from = JsonPointer.parse (reqString (item, "from")), path = path}
                | "copy" => Copy {from = JsonPointer.parse (reqString (item, "from")), path = path}
                | "test" => Test {path = path, value = reqValue (item, "value")}
                | _ => fail (JsonPos.Patch, "E_PATCH_OP", "unknown RFC 6902 patch op '" ^ opName ^ "'")
              end
          | _ => fail (JsonPos.Patch, "E_PATCH_OP", "each RFC 6902 patch operation must be an object")) items
    | fromJson _ = fail (JsonPos.Patch, "E_PATCH_DOC", "RFC 6902 patch document must be a JSON array")

  fun toJson (ops : patch) : Json.value =
    Json.Array (List.map (fn p =>
      case p of
        Add {path, value} =>
          Json.Object [("op", Json.String "add"), ("path", Json.String (JsonPointer.toString path)), ("value", value)]
      | Remove {path} =>
          Json.Object [("op", Json.String "remove"), ("path", Json.String (JsonPointer.toString path))]
      | Replace {path, value} =>
          Json.Object [("op", Json.String "replace"), ("path", Json.String (JsonPointer.toString path)), ("value", value)]
      | Move {from, path} =>
          Json.Object [("op", Json.String "move"), ("from", Json.String (JsonPointer.toString from)),
                       ("path", Json.String (JsonPointer.toString path))]
      | Copy {from, path} =>
          Json.Object [("op", Json.String "copy"), ("from", Json.String (JsonPointer.toString from)),
                       ("path", Json.String (JsonPointer.toString path))]
      | Test {path, value} =>
          Json.Object [("op", Json.String "test"), ("path", Json.String (JsonPointer.toString path)), ("value", value)]) ops)

  fun parseArrIdx (s : string) : int option =
    let val n = size s
    in
      if n = 0 then NONE
      else if s = "0" then SOME 0
      else if String.sub (s, 0) = #"0" then NONE
      else if not (CharVector.all Ascii.isDigit s) then NONE
      else (Int.fromString s handle Overflow => NONE)
    end

  (* Exact RFC 6902 add: inserts into array (shifting right), replaces or adds in object *)
  fun patchAdd (ptr : JsonPointer.pointer, newVal : Json.value, doc : Json.value) : Json.value =
    let
      fun go ([], _) = newVal
        | go ([tok], Json.Object ms) =
            let
              fun upd ([], found, acc) =
                    if found then List.rev acc else List.rev ((tok, newVal) :: acc)
                | upd ((k, v) :: rest, found, acc) =
                    if k = tok andalso not found then upd (rest, true, (k, newVal) :: acc)
                    else upd (rest, found, (k, v) :: acc)
            in Json.Object (upd (ms, false, [])) end
        | go ([tok], Json.Array xs) =
            if tok = "-" then Json.Array (xs @ [newVal])
            else
              (case parseArrIdx tok of
                 NONE => fail (JsonPos.Patch, "E_PATCH_INDEX", "invalid array index '" ^ tok ^ "' in add")
               | SOME idx =>
                   let val len = List.length xs
                   in
                     if idx < 0 orelse idx > len then
                       fail (JsonPos.Patch, "E_PATCH_BOUNDS", "array index out of bounds in add")
                     else
                       let
                         fun ins (0, rest, acc) = List.revAppend (acc, newVal :: rest)
                           | ins (i, x :: rest, acc) = ins (i - 1, rest, x :: acc)
                           | ins (_, [], acc) = List.rev (newVal :: acc)
                       in Json.Array (ins (idx, xs, [])) end
                   end)
        | go (tok :: rest, Json.Object ms) =
            let
              fun step ([], _) = fail (JsonPos.Patch, "E_PATCH_PARENT", "missing parent key '" ^ tok ^ "'")
                | step ((k, v) :: tail, acc) =
                    if k = tok then Json.Object (List.revAppend (acc, (k, go (rest, v)) :: tail))
                    else step (tail, (k, v) :: acc)
            in step (ms, []) end
        | go (tok :: rest, Json.Array xs) =
            (case parseArrIdx tok of
               NONE => fail (JsonPos.Patch, "E_PATCH_INDEX", "invalid array index '" ^ tok ^ "'")
             | SOME idx =>
                 let
                   fun step (_, [], _) = fail (JsonPos.Patch, "E_PATCH_BOUNDS", "array index out of bounds")
                     | step (0, x :: tail, acc) = Json.Array (List.revAppend (acc, go (rest, x) :: tail))
                     | step (i, x :: tail, acc) = step (i - 1, tail, x :: acc)
                 in step (idx, xs, []) end)
        | go _ = fail (JsonPos.Patch, "E_PATCH_PARENT", "cannot traverse scalar value")
    in
      go (JsonPointer.tokens ptr, doc)
    end

  fun patchRemove (ptr : JsonPointer.pointer, doc : Json.value) : Json.value =
    JsonPointer.remove (ptr, doc)
    handle JsonPos.JsonError e =>
      fail (JsonPos.Patch, "E_PATCH_REMOVE", #message e)

  (* Exact RFC 6902 replace: target MUST exist; "-" is rejected for arrays *)
  fun patchReplace (ptr : JsonPointer.pointer, newVal : Json.value, doc : Json.value) : Json.value =
    let
      fun go ([], _) = newVal
        | go ([tok], Json.Object ms) =
            let
              fun upd ([], found, acc) =
                    if found then Json.Object (List.rev acc)
                    else fail (JsonPos.Patch, "E_PATCH_MISSING", "replace target key '" ^ tok ^ "' does not exist")
                | upd ((k, v) :: rest, found, acc) =
                    if k = tok andalso not found then upd (rest, true, (k, newVal) :: acc)
                    else upd (rest, found, (k, v) :: acc)
            in upd (ms, false, []) end
        | go ([tok], Json.Array xs) =
            (case parseArrIdx tok of
               NONE => fail (JsonPos.Patch, "E_PATCH_INDEX", "invalid array index '" ^ tok ^ "' in replace")
             | SOME idx =>
                 let
                   fun rep (_, [], _) = fail (JsonPos.Patch, "E_PATCH_BOUNDS", "array index out of bounds in replace")
                     | rep (0, _ :: tail, acc) = Json.Array (List.revAppend (acc, newVal :: tail))
                     | rep (i, x :: tail, acc) = rep (i - 1, tail, x :: acc)
                 in rep (idx, xs, []) end)
        | go (tok :: rest, Json.Object ms) =
            let
              fun step ([], _) = fail (JsonPos.Patch, "E_PATCH_PARENT", "missing parent key '" ^ tok ^ "'")
                | step ((k, v) :: tail, acc) =
                    if k = tok then Json.Object (List.revAppend (acc, (k, go (rest, v)) :: tail))
                    else step (tail, (k, v) :: acc)
            in step (ms, []) end
        | go (tok :: rest, Json.Array xs) =
            (case parseArrIdx tok of
               NONE => fail (JsonPos.Patch, "E_PATCH_INDEX", "invalid array index '" ^ tok ^ "'")
             | SOME idx =>
                 let
                   fun step (_, [], _) = fail (JsonPos.Patch, "E_PATCH_BOUNDS", "array index out of bounds")
                     | step (0, x :: tail, acc) = Json.Array (List.revAppend (acc, go (rest, x) :: tail))
                     | step (i, x :: tail, acc) = step (i - 1, tail, x :: acc)
                 in step (idx, xs, []) end)
        | go _ = fail (JsonPos.Patch, "E_PATCH_PARENT", "cannot traverse scalar value")
    in
      go (JsonPointer.tokens ptr, doc)
    end

  (* Bounded node counter to stop RFC 6902 exponential copy bombs cleanly *)
  fun chargeCopyNodes (budgetRef : int option ref, v : Json.value) : unit =
    case !budgetRef of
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
                  Json.Array xs => List.foldl count left1 xs
                | Json.Object ms => List.foldl (fn ((_, x), l) => count (x, l)) left1 ms
                | _ => left1
            end
          val rem' = count (v, rem)
        in
          budgetRef := SOME rem'
        end

  fun applyWithLimits (lim : JsonConfig.limits) (ops : patch, rootDoc : Json.value) : Json.value =
    let
      val copyBudget = ref (#maxPatchCopyNodes lim)
      fun applyOne (p, doc) =
        case p of
          Add {path, value} => patchAdd (path, value, doc)
        | Remove {path} => patchRemove (path, doc)
        | Replace {path, value} => patchReplace (path, value, doc)
        | Move {from, path} =>
            if JsonPointer.isProperPrefix (from, path) then
              fail (JsonPos.Patch, "E_PATCH_MOVE_SELF",
                    "RFC 6902 move 'from' cannot be a proper prefix of 'path'")
            else if from = path then
              (case JsonPointer.get (from, doc) of
                 SOME _ => doc
               | NONE => fail (JsonPos.Patch, "E_PATCH_MISSING", "move source path does not exist"))
            else
              (case JsonPointer.get (from, doc) of
                 NONE => fail (JsonPos.Patch, "E_PATCH_MISSING", "move source path does not exist")
               | SOME v => patchAdd (path, v, patchRemove (from, doc)))
        | Copy {from, path} =>
            (case JsonPointer.get (from, doc) of
               NONE => fail (JsonPos.Patch, "E_PATCH_MISSING", "copy source path does not exist")
             | SOME v =>
                 (chargeCopyNodes (copyBudget, v);
                  patchAdd (path, v, doc)))
        | Test {path, value} =>
            (case JsonPointer.get (path, doc) of
               NONE => fail (JsonPos.PatchTestFailed, "E_PATCH_TEST", "test target path does not exist")
             | SOME actual =>
                 if Json.equal (actual, value) then doc
                 else fail (JsonPos.PatchTestFailed, "E_PATCH_TEST", "test value mismatch"))
    in
      List.foldl applyOne rootDoc ops
    end

  fun apply (ops, doc) = applyWithLimits JsonConfig.defaultLimits (ops, doc)

  (* ---- Minimal structural RFC 6902 diff ---- *)

  fun hasDuplicateKeys (ms : (string * Json.value) list) : bool =
    let
      val ks = ListSort.sort String.compare (List.map #1 ms)
      fun adj (a :: (rest as b :: _)) = a = b orelse adj rest
        | adj _ = false
    in adj ks end

  fun diff (beforeDoc : Json.value, afterDoc : Json.value) : patch =
    let
      fun go (ptr, a, b, acc) =
        if Json.equal (a, b) then acc
        else
          case (a, b) of
            (Json.Object ma, Json.Object mb) =>
              if hasDuplicateKeys ma orelse hasDuplicateKeys mb then
                Replace {path = ptr, value = b} :: acc
              else
                let
                  fun buildMap ms =
                    List.foldl (fn ((k, v), m) => JsonUtil.StrMap.insert (m, k, v)) JsonUtil.StrMap.empty ms
                  val mapA = buildMap ma
                  val mapB = buildMap mb
                  (* Removals and recursive modifications *)
                  val acc1 =
                    List.foldl (fn ((k, va), a0) =>
                      let val p = JsonPointer.child (ptr, k)
                      in
                        case JsonUtil.StrMap.find (mapB, k) of
                          NONE => Remove {path = p} :: a0
                        | SOME vb => go (p, va, vb, a0)
                      end) acc ma
                  (* Additions *)
                  val acc2 =
                    List.foldl (fn ((k, vb), a0) =>
                      case JsonUtil.StrMap.find (mapA, k) of
                        NONE => Add {path = JsonPointer.child (ptr, k), value = vb} :: a0
                      | SOME _ => a0) acc1 mb
                in
                  acc2
                end
          | (Json.Array xa, Json.Array xb) =>
              let
                val va = Vector.fromList xa
                val vb = Vector.fromList xb
                val na = Vector.length va
                val nb = Vector.length vb
                fun prefixLen i =
                  if i < na andalso i < nb andalso Json.equal (Vector.sub (va, i), Vector.sub (vb, i))
                  then prefixLen (i + 1) else i
                val pref = prefixLen 0
                fun suffixLen s =
                  if pref + s < na andalso pref + s < nb
                     andalso Json.equal (Vector.sub (va, na - 1 - s), Vector.sub (vb, nb - 1 - s))
                  then suffixLen (s + 1) else s
                val suff = suffixLen 0
                val midA = na - pref - suff
                val midB = nb - pref - suff
                val common = Int.min (midA, midB)
                fun diffCommon (i, a0) =
                  if i >= common then a0
                  else
                    let val idx = pref + i
                    in diffCommon (i + 1, go (JsonPointer.index (ptr, idx),
                                              Vector.sub (va, idx), Vector.sub (vb, idx), a0)) end
                val acc1 = diffCommon (0, acc)
                val acc2 =
                  if midA > midB then
                    let
                      val delIdx = pref + common
                      fun emitDels (0, a0) = a0
                        | emitDels (k, a0) = emitDels (k - 1, Remove {path = JsonPointer.index (ptr, delIdx)} :: a0)
                    in emitDels (midA - midB, acc1) end
                  else if midB > midA then
                    let
                      fun emitAdds (i, a0) =
                        if i >= midB then a0
                        else
                          let val idx = pref + i
                              val p = if suff = 0 andalso idx = na - midA + i then JsonPointer.append ptr
                                      else JsonPointer.index (ptr, idx)
                          in emitAdds (i + 1, Add {path = p, value = Vector.sub (vb, idx)} :: a0) end
                    in emitAdds (common, acc1) end
                  else acc1
              in
                acc2
              end
          | _ => Replace {path = ptr, value = b} :: acc
    in
      List.rev (go (JsonPointer.root, beforeDoc, afterDoc, []))
    end

  (* ---- RFC 7396 JSON Merge Patch ---- *)

  fun applyMergePatch (Json.Object pms, target : Json.value) : Json.value =
        let
          val base = case target of Json.Object tms => tms | _ => []
          val (map0, seq0) =
            List.foldl (fn ((k, v), (m, seq)) =>
              case JsonUtil.StrMap.find (m, k) of
                SOME _ => (m, seq)
              | NONE => (JsonUtil.StrMap.insert (m, k, (seq, v)), seq + 1))
              (JsonUtil.StrMap.empty, 0) base
          val (map1, _) =
            List.foldl (fn ((k, pv), (m, seq)) =>
              case pv of
                Json.Null => (JsonUtil.StrMap.delete (m, k), seq)
              | _ =>
                  (case JsonUtil.StrMap.find (m, k) of
                     SOME (s, cur) =>
                       (JsonUtil.StrMap.insert (m, k, (s, applyMergePatch (pv, cur))), seq)
                   | NONE =>
                       (JsonUtil.StrMap.insert (m, k, (seq, applyMergePatch (pv, Json.Null))), seq + 1)))
              (map0, seq0) pms
          val entries =
            JsonUtil.StrMap.foldl (fn (k, (s, v), acc) => (s, k, v) :: acc) [] map1
          val sorted = ListSort.sort (fn ((s1, _, _), (s2, _, _)) => Int.compare (s1, s2)) entries
        in
          Json.Object (List.map (fn (_, k, v) => (k, v)) sorted)
        end
    | applyMergePatch (patch, _) = patch

  fun diffMergePatch (beforeDoc : Json.value, afterDoc : Json.value) : Json.value =
    case (beforeDoc, afterDoc) of
      (Json.Object ma, Json.Object mb) =>
        let
          fun buildMap ms =
            List.foldl (fn ((k, v), m) =>
              case JsonUtil.StrMap.find (m, k) of
                SOME _ => m
              | NONE => JsonUtil.StrMap.insert (m, k, v)) JsonUtil.StrMap.empty ms
          val mapA = buildMap ma
          val mapB = buildMap mb
          val removed =
            List.mapPartial (fn (k, _) =>
              case JsonUtil.StrMap.find (mapB, k) of
                NONE => SOME (k, Json.Null)
              | SOME _ => NONE) ma
          val addedOrChanged =
            List.mapPartial (fn (k, vb) =>
              case JsonUtil.StrMap.find (mapA, k) of
                NONE => SOME (k, vb)
              | SOME va =>
                  if Json.equal (va, vb) then NONE
                  else SOME (k, diffMergePatch (va, vb))) mb
        in
          Json.Object (removed @ addedOrChanged)
        end
    | _ => afterDoc
end
