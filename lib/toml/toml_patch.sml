(* Structural patch and minimal diff over Toml.value and TomlPath.path. *)

(* Implements: TOML_PATCH *)
structure TomlPatch :> TOML_PATCH =
struct
  datatype operation =
      Add of {path : TomlPath.path, value : Toml.value}
    | Remove of {path : TomlPath.path}
    | Replace of {path : TomlPath.path, value : Toml.value}
    | Move of {from : TomlPath.path, path : TomlPath.path}
    | Copy of {from : TomlPath.path, path : TomlPath.path}
    | Test of {path : TomlPath.path, value : Toml.value}

  type patch = operation list

  fun fail (cat, code, msg) =
    raise TomlPos.TomlError {
      category = cat, code = code, message = msg,
      span = TomlPos.emptySpan, context = NONE
    }

  fun keyOfSeg seg =
    case seg of
      TomlPath.Key s => s
    | TomlPath.Index i =>
        String.translate (fn #"~" => "-" | c => String.str c) (Int.toString i)
    | _ => fail (TomlPos.Path, "P013", "non-concrete segment in patch path")

  fun countNodes v =
    case v of
      Toml.Array xs => List.foldl (fn (x, acc) => acc + countNodes x) 1 xs
    | Toml.Table kvs => List.foldl (fn ((_, x), acc) => acc + countNodes x) 1 kvs
    | _ => 1

  fun splitLast [] = NONE
    | splitLast xs =
        let val revXs = List.rev xs in
          SOME (List.rev (tl revXs), hd revXs)
        end

  fun resolveArrIdx (len : int, i : int) : int option =
    let val idx = if i < 0 then len + i else i in
      if idx >= 0 andalso idx < len then SOME idx else NONE
    end

  fun replaceInList (0, v, _ :: xs) = v :: xs
    | replaceInList (i, v, x :: xs) = x :: replaceInList (i - 1, v, xs)
    | replaceInList (_, _, []) = []

  fun insertInList (0, v, xs) = v :: xs
    | insertInList (i, v, x :: xs) = x :: insertInList (i - 1, v, xs)
    | insertInList (_, v, []) = [v]

  fun removeInList (0, _ :: xs) = xs
    | removeInList (i, x :: xs) = x :: removeInList (i - 1, xs)
    | removeInList (_, []) = []

  fun setTableKey (kvs : (string * Toml.value) list, k : string, v : Toml.value) : (string * Toml.value) list =
    let
      val found = ref false
      val kvs' = List.map (fn (ek, ev) => if not (!found) andalso ek = k then (found := true; (ek, v)) else (ek, ev)) kvs
    in
      if !found then kvs' else kvs @ [(k, v)]
    end

  fun removeTableKey (kvs : (string * Toml.value) list, k : string) : (string * Toml.value) list option =
    let
      fun go ([], false, _) = NONE
        | go ([], true, acc) = SOME (List.rev acc)
        | go ((ek, ev) :: rest, found, acc) =
            if not found andalso ek = k then go (rest, true, acc)
            else go (rest, found, (ek, ev) :: acc)
    in
      go (kvs, false, [])
    end

  fun updateParent (doc : Toml.value, parentPath : TomlPath.path, f : Toml.value -> Toml.value) : Toml.value =
    let
      fun go ([], v) = f v
        | go (seg :: rest, Toml.Table kvs) =
            let
              val k = keyOfSeg seg
              val found = ref false
              val kvs' =
                List.map (fn (ek, ev) =>
                  if not (!found) andalso ek = k then (found := true; (ek, go (rest, ev)))
                  else (ek, ev)) kvs
            in
              if !found then Toml.Table kvs'
              else fail (TomlPos.Patch, "P101", "patch path table key '" ^ k ^ "' does not exist")
            end
        | go (seg :: rest, Toml.Array xs) =
            let
              val len = List.length xs
              val idxOpt =
                case seg of
                  TomlPath.Index i => resolveArrIdx (len, i)
                | TomlPath.Key s => (case (Int.fromString s handle Overflow => NONE) of SOME i => resolveArrIdx (len, i) | NONE => NONE)
                | _ => NONE
            in
              case idxOpt of
                NONE => fail (TomlPos.Patch, "P102", "patch array index out of bounds")
              | SOME i =>
                  let val updated = go (rest, List.nth (xs, i)) in
                    Toml.Array (replaceInList (i, updated, xs))
                  end
            end
        | go _ = fail (TomlPos.Patch, "P103", "cannot descend through scalar in patch path")
    in
      go (TomlPath.segments parentPath, doc)
    end

  fun applyAdd (doc : Toml.value, p : TomlPath.path, v : Toml.value) : Toml.value =
    let
      val () = if TomlPath.isConcrete p then () else fail (TomlPos.Path, "P014", "patch path must be concrete")
    in
      case splitLast (TomlPath.segments p) of
        NONE => v
      | SOME (parentSegs, lastSeg) =>
          updateParent (doc, TomlPath.fromSegments parentSegs, fn container =>
            case container of
              Toml.Table kvs => Toml.Table (setTableKey (kvs, keyOfSeg lastSeg, v))
            | Toml.Array xs =>
                let val len = List.length xs in
                  case lastSeg of
                    TomlPath.Append => Toml.Array (xs @ [v])
                  | TomlPath.Index i =>
                      if i < 0 orelse i > len then fail (TomlPos.Patch, "P102", "add index out of bounds")
                      else Toml.Array (insertInList (i, v, xs))
                  | TomlPath.Key s =>
                      (case (Int.fromString s handle Overflow => NONE) of
                         SOME i =>
                           if i < 0 orelse i > len then fail (TomlPos.Patch, "P102", "add index out of bounds")
                           else Toml.Array (insertInList (i, v, xs))
                       | NONE => fail (TomlPos.Patch, "P102", "invalid array index in patch"))
                  | _ => fail (TomlPos.Patch, "P102", "invalid array index in patch")
                end
            | _ => fail (TomlPos.Patch, "P103", "cannot add inside scalar value"))
    end

  fun applyRemove (doc : Toml.value, p : TomlPath.path) : Toml.value =
    let
      val () = if TomlPath.isConcrete p then () else fail (TomlPos.Path, "P014", "patch path must be concrete")
    in
      case splitLast (TomlPath.segments p) of
        NONE => fail (TomlPos.Patch, "P104", "cannot remove document root")
      | SOME (parentSegs, lastSeg) =>
          updateParent (doc, TomlPath.fromSegments parentSegs, fn container =>
            case container of
              Toml.Table kvs =>
                (case removeTableKey (kvs, keyOfSeg lastSeg) of
                   SOME kvs' => Toml.Table kvs'
                 | NONE => fail (TomlPos.Patch, "P105", "remove target key does not exist"))
            | Toml.Array xs =>
                let
                  val len = List.length xs
                  val idxOpt =
                    case lastSeg of
                      TomlPath.Index i => resolveArrIdx (len, i)
                    | TomlPath.Key s => (case (Int.fromString s handle Overflow => NONE) of SOME i => resolveArrIdx (len, i) | NONE => NONE)
                    | _ => NONE
                in
                  case idxOpt of
                    SOME i => Toml.Array (removeInList (i, xs))
                  | NONE => fail (TomlPos.Patch, "P102", "remove index out of bounds")
                end
            | _ => fail (TomlPos.Patch, "P103", "cannot remove from scalar value"))
    end

  fun applyReplace (doc : Toml.value, p : TomlPath.path, v : Toml.value) : Toml.value =
    let
      val () = if TomlPath.isConcrete p then () else fail (TomlPos.Path, "P014", "patch path must be concrete")
    in
      case splitLast (TomlPath.segments p) of
        NONE => v
      | SOME (parentSegs, lastSeg) =>
          updateParent (doc, TomlPath.fromSegments parentSegs, fn container =>
            case container of
              Toml.Table kvs =>
                let
                  val k = keyOfSeg lastSeg
                  val found = ref false
                  val kvs' = List.map (fn (ek, ev) => if not (!found) andalso ek = k then (found := true; (ek, v)) else (ek, ev)) kvs
                in
                  if !found then Toml.Table kvs'
                  else fail (TomlPos.Patch, "P105", "replace target key '" ^ k ^ "' does not exist")
                end
            | Toml.Array xs =>
                let
                  val len = List.length xs
                  val idxOpt =
                    case lastSeg of
                      TomlPath.Index i => resolveArrIdx (len, i)
                    | TomlPath.Key s => (case (Int.fromString s handle Overflow => NONE) of SOME i => resolveArrIdx (len, i) | NONE => NONE)
                    | _ => NONE
                in
                  case idxOpt of
                    SOME i => Toml.Array (replaceInList (i, v, xs))
                  | NONE => fail (TomlPos.Patch, "P102", "replace index out of bounds")
                end
            | _ => fail (TomlPos.Patch, "P103", "cannot replace inside scalar value"))
    end

  fun isProperPrefix (a : TomlPath.path, b : TomlPath.path) : bool =
    let
      fun go ([], _ :: _) = true
        | go (x :: xs, y :: ys) = x = y andalso go (xs, ys)
        | go _ = false
    in
      go (TomlPath.segments a, TomlPath.segments b)
    end

  fun applyWithLimits (limits : TomlConfig.limits) (ops : patch, doc : Toml.value) : Toml.value =
    let
      val remaining = ref (#maxKeys limits)
      fun chargeCopy v =
        case !remaining of
          NONE => ()
        | SOME left =>
            let val rem = left - countNodes v in
              if rem < 0 then fail (TomlPos.Limit, "L008", "patch copy exceeds maxKeys limit")
              else remaining := SOME rem
            end
      fun step (op1, cur) =
        case op1 of
          Add {path, value} => applyAdd (cur, path, value)
        | Remove {path} => applyRemove (cur, path)
        | Replace {path, value} => applyReplace (cur, path, value)
        | Move {from, path} =>
            if isProperPrefix (from, path) then
              fail (TomlPos.Patch, "P106", "move target cannot be a proper descendant of source")
            else
              (case TomlPath.get (from, cur) of
                 NONE => fail (TomlPos.Patch, "P105", "move source path does not exist")
               | SOME v =>
                   if TomlPath.equal (from, path) then cur
                   else applyAdd (applyRemove (cur, from), path, v))
        | Copy {from, path} =>
            (case TomlPath.get (from, cur) of
               NONE => fail (TomlPos.Patch, "P105", "copy source path does not exist")
             | SOME v => (chargeCopy v; applyAdd (cur, path, v)))
        | Test {path, value} =>
            (case TomlPath.get (path, cur) of
               SOME v =>
                 if Toml.equal (v, value) then cur
                 else fail (TomlPos.Patch, "P107", "patch test operation failed")
             | NONE => fail (TomlPos.Patch, "P107", "patch test target does not exist"))
    in
      List.foldl step doc ops
    end

  fun apply (ops, doc) = applyWithLimits TomlConfig.defaultLimits (ops, doc)

  fun diff (a : Toml.value, b : Toml.value) : patch =
    let
      fun go (p : TomlPath.path, v1 : Toml.value, v2 : Toml.value, acc : operation list) : operation list =
        if Toml.equal (v1, v2) then acc
        else
          case (v1, v2) of
            (Toml.Table ms1, Toml.Table ms2) =>
              let
                fun findEntry (k, []) = NONE
                  | findEntry (k, (ek, ev) :: rest) =
                      if ek = k then SOME ev else findEntry (k, rest)
                val acc1 =
                  List.foldl (fn ((k, _), acc0) =>
                    case findEntry (k, ms2) of
                      NONE => Remove {path = TomlPath.child (p, k)} :: acc0
                    | SOME _ => acc0) acc ms1
                val acc2 =
                  List.foldl (fn ((k, v2'), acc0) =>
                    let val cp = TomlPath.child (p, k) in
                      case findEntry (k, ms1) of
                        NONE => Add {path = cp, value = v2'} :: acc0
                      | SOME v1' => go (cp, v1', v2', acc0)
                    end) acc1 ms2
              in
                acc2
              end
          | (Toml.Array xs1, Toml.Array xs2) =>
              let
                val n1 = List.length xs1
                val n2 = List.length xs2
                val common = Int.min (n1, n2)
                fun diffCommon (i, [], _, acc0) = acc0
                  | diffCommon (i, _, [], acc0) = acc0
                  | diffCommon (i, x :: rx, y :: ry, acc0) =
                      diffCommon (i + 1, rx, ry, go (TomlPath.index (p, i), x, y, acc0))
                val acc1 =
                  if n1 > n2 then
                    let
                      fun remExtra (k, acc0) =
                        if k < n2 then acc0
                        else remExtra (k - 1, Remove {path = TomlPath.index (p, k)} :: acc0)
                    in
                      remExtra (n1 - 1, diffCommon (0, xs1, xs2, acc))
                    end
                  else if n2 > n1 then
                    let
                      val ysTail = List.drop (xs2, common)
                      fun addExtra (k, [], acc0) = acc0
                        | addExtra (k, y :: ry, acc0) =
                            addExtra (k + 1, ry, Add {path = TomlPath.index (p, k), value = y} :: acc0)
                    in
                      addExtra (common, ysTail, diffCommon (0, xs1, xs2, acc))
                    end
                  else diffCommon (0, xs1, xs2, acc)
              in
                acc1
              end
          | _ => Replace {path = p, value = v2} :: acc
    in
      List.rev (go (TomlPath.root, a, b, []))
    end

  fun applyMergePatch (patch : Toml.value, target : Toml.value) : Toml.value =
    case patch of
      Toml.Table pKvs =>
        let
          val baseKvs =
            case target of
              Toml.Table tKvs => tKvs
            | _ => []
          fun step ((k, v), acc) =
            let
              val existing =
                case List.find (fn (ek, _) => ek = k) acc of
                  SOME (_, ev) => ev
                | NONE => Toml.Table []
            in
              setTableKey (acc, k, applyMergePatch (v, existing))
            end
        in
          Toml.Table (List.foldl step baseKvs pKvs)
        end
    | _ => patch

  fun diffMergePatch (a : Toml.value, b : Toml.value) : Toml.value =
    case (a, b) of
      (Toml.Table ms1, Toml.Table ms2) =>
        let
          fun findEntry (k, []) = NONE
            | findEntry (k, (ek, ev) :: rest) =
                if ek = k then SOME ev else findEntry (k, rest)
          val updates =
            List.foldr (fn ((k, v2), acc) =>
              case findEntry (k, ms1) of
                NONE => (k, v2) :: acc
              | SOME v1 =>
                  if Toml.equal (v1, v2) then acc
                  else (k, diffMergePatch (v1, v2)) :: acc) [] ms2
        in
          Toml.Table updates
        end
    | _ => b
end
