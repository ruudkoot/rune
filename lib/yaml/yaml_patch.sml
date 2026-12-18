(* Structural patch and minimal diff over Yaml.value and YamlPath.path. *)

(* Implements: YAML_PATCH *)
structure YamlPatch :> YAML_PATCH =
struct
  datatype operation =
      Add of {path : YamlPath.path, value : Yaml.value}
    | Remove of {path : YamlPath.path}
    | Replace of {path : YamlPath.path, value : Yaml.value}
    | Move of {from : YamlPath.path, path : YamlPath.path}
    | Copy of {from : YamlPath.path, path : YamlPath.path}
    | Test of {path : YamlPath.path, value : Yaml.value}

  type patch = operation list

  fun fail (cat, code, msg) =
    raise YamlPos.YamlError {
      category = cat, code = code, message = msg,
      span = YamlPos.emptySpan, context = NONE
    }

  fun keyOfSeg seg =
    case seg of
      YamlPath.Key s => Yaml.String s
    | YamlPath.ValueKey v => v
    | YamlPath.Index i =>
        Yaml.String (String.translate (fn #"~" => "-" | c => String.str c) (Int.toString i))
    | _ => fail (YamlPos.Path, "P013", "non-concrete segment in patch path")

  fun countNodes v =
    case v of
      Yaml.Seq xs => List.foldl (fn (x, acc) => acc + countNodes x) 1 xs
    | Yaml.Map kvs => List.foldl (fn ((_, x), acc) => acc + countNodes x) 1 kvs
    | _ => 1

  fun splitLast [] = NONE
    | splitLast xs =
        let val revXs = List.rev xs in
          SOME (List.rev (tl revXs), hd revXs)
        end

  fun resolveSeqIdx (len : int, i : int) : int option =
    let val idx = if i < 0 then len + i else i in
      if idx >= 0 andalso idx < len then SOME idx else NONE
    end

  fun getAt (doc : Yaml.value, p : YamlPath.path) : Yaml.value option =
    YamlPath.get (p, doc)

  fun replaceInList (0, v, _ :: xs) = v :: xs
    | replaceInList (i, v, x :: xs) = x :: replaceInList (i - 1, v, xs)
    | replaceInList (_, _, []) = []

  fun insertInList (0, v, xs) = v :: xs
    | insertInList (i, v, x :: xs) = x :: insertInList (i - 1, v, xs)
    | insertInList (_, v, []) = [v]

  fun removeInList (0, _ :: xs) = xs
    | removeInList (i, x :: xs) = x :: removeInList (i - 1, xs)
    | removeInList (_, []) = []

  fun setMapKey (kvs : (Yaml.value * Yaml.value) list, k : Yaml.value, v : Yaml.value) : (Yaml.value * Yaml.value) list =
    let
      val found = ref false
      val kvs' = List.map (fn (ek, ev) => if not (!found) andalso Yaml.equal (ek, k) then (found := true; (ek, v)) else (ek, ev)) kvs
    in
      if !found then kvs' else kvs @ [(k, v)]
    end

  fun removeMapKey (kvs : (Yaml.value * Yaml.value) list, k : Yaml.value) : (Yaml.value * Yaml.value) list option =
    let
      fun go ([], false, _) = NONE
        | go ([], true, acc) = SOME (List.rev acc)
        | go ((ek, ev) :: rest, found, acc) =
            if not found andalso Yaml.equal (ek, k) then go (rest, true, acc)
            else go (rest, found, (ek, ev) :: acc)
    in
      go (kvs, false, [])
    end

  fun updateParent (doc : Yaml.value, parentPath : YamlPath.path, f : Yaml.value -> Yaml.value) : Yaml.value =
    let
      fun go ([], v) = f v
        | go (seg :: rest, Yaml.Map kvs) =
            let
              val k = keyOfSeg seg
              val found = ref false
              val kvs' =
                List.map (fn (ek, ev) =>
                  if not (!found) andalso Yaml.equal (ek, k) then (found := true; (ek, go (rest, ev)))
                  else (ek, ev)) kvs
            in
              if !found then Yaml.Map kvs'
              else fail (YamlPos.Patch, "U001", "patch path mapping key does not exist")
            end
        | go (seg :: rest, Yaml.Seq xs) =
            let
              val len = List.length xs
              val idxOpt =
                case seg of
                  YamlPath.Index i => resolveSeqIdx (len, i)
                | YamlPath.Key s => (case (Int.fromString s handle Overflow => NONE) of SOME i => resolveSeqIdx (len, i) | NONE => NONE)
                | _ => NONE
            in
              case idxOpt of
                NONE => fail (YamlPos.Patch, "U003", "patch sequence index out of bounds")
              | SOME i =>
                  let val updated = go (rest, List.nth (xs, i)) in
                    Yaml.Seq (replaceInList (i, updated, xs))
                  end
            end
        | go _ = fail (YamlPos.Patch, "U004", "cannot descend through scalar in patch path")
    in
      go (YamlPath.segments parentPath, doc)
    end

  fun applyAdd (doc : Yaml.value, p : YamlPath.path, v : Yaml.value) : Yaml.value =
    let
      val () = if YamlPath.isConcrete p then () else fail (YamlPos.Path, "P014", "patch path must be concrete")
    in
      case splitLast (YamlPath.segments p) of
        NONE => v
      | SOME (parentSegs, lastSeg) =>
          updateParent (doc, YamlPath.fromSegments parentSegs, fn container =>
            case container of
              Yaml.Map kvs => Yaml.Map (setMapKey (kvs, keyOfSeg lastSeg, v))
            | Yaml.Seq xs =>
                let val len = List.length xs in
                  case lastSeg of
                    YamlPath.Append => Yaml.Seq (xs @ [v])
                  | YamlPath.Index i =>
                      if i < 0 orelse i > len then fail (YamlPos.Patch, "U003", "add index out of bounds")
                      else Yaml.Seq (insertInList (i, v, xs))
                  | YamlPath.Key s =>
                      (case (Int.fromString s handle Overflow => NONE) of
                         SOME i =>
                           if i < 0 orelse i > len then fail (YamlPos.Patch, "U003", "add index out of bounds")
                           else Yaml.Seq (insertInList (i, v, xs))
                       | NONE => fail (YamlPos.Patch, "U003", "invalid sequence index in patch"))
                  | _ => fail (YamlPos.Patch, "U003", "invalid sequence index in patch")
                end
            | _ => fail (YamlPos.Patch, "U004", "cannot add inside scalar value"))
    end

  fun applyRemove (doc : Yaml.value, p : YamlPath.path) : Yaml.value =
    let
      val () = if YamlPath.isConcrete p then () else fail (YamlPos.Path, "P014", "patch path must be concrete")
    in
      case splitLast (YamlPath.segments p) of
        NONE => fail (YamlPos.Patch, "U006", "cannot remove document root")
      | SOME (parentSegs, lastSeg) =>
          updateParent (doc, YamlPath.fromSegments parentSegs, fn container =>
            case container of
              Yaml.Map kvs =>
                (case removeMapKey (kvs, keyOfSeg lastSeg) of
                   SOME kvs' => Yaml.Map kvs'
                 | NONE => fail (YamlPos.Patch, "U007", "remove target key does not exist"))
            | Yaml.Seq xs =>
                let
                  val len = List.length xs
                  val idxOpt =
                    case lastSeg of
                      YamlPath.Index i => resolveSeqIdx (len, i)
                    | YamlPath.Key s => (case (Int.fromString s handle Overflow => NONE) of SOME i => resolveSeqIdx (len, i) | NONE => NONE)
                    | _ => NONE
                in
                  case idxOpt of
                    SOME i => Yaml.Seq (removeInList (i, xs))
                  | NONE => fail (YamlPos.Patch, "U003", "remove index out of bounds")
                end
            | _ => fail (YamlPos.Patch, "U004", "cannot remove from scalar value"))
    end

  fun applyReplace (doc : Yaml.value, p : YamlPath.path, v : Yaml.value) : Yaml.value =
    let
      val () = if YamlPath.isConcrete p then () else fail (YamlPos.Path, "P014", "patch path must be concrete")
    in
      case splitLast (YamlPath.segments p) of
        NONE => v
      | SOME (parentSegs, lastSeg) =>
          updateParent (doc, YamlPath.fromSegments parentSegs, fn container =>
            case container of
              Yaml.Map kvs =>
                let
                  val k = keyOfSeg lastSeg
                  val found = ref false
                  val kvs' = List.map (fn (ek, ev) => if not (!found) andalso Yaml.equal (ek, k) then (found := true; (ek, v)) else (ek, ev)) kvs
                in
                  if !found then Yaml.Map kvs'
                  else fail (YamlPos.Patch, "U007", "replace target key does not exist")
                end
            | Yaml.Seq xs =>
                let
                  val len = List.length xs
                  val idxOpt =
                    case lastSeg of
                      YamlPath.Index i => resolveSeqIdx (len, i)
                    | YamlPath.Key s => (case (Int.fromString s handle Overflow => NONE) of SOME i => resolveSeqIdx (len, i) | NONE => NONE)
                    | _ => NONE
                in
                  case idxOpt of
                    SOME i => Yaml.Seq (replaceInList (i, v, xs))
                  | NONE => fail (YamlPos.Patch, "U003", "replace index out of bounds")
                end
            | _ => fail (YamlPos.Patch, "U004", "cannot replace inside scalar value"))
    end

  fun isProperPrefix (a : YamlPath.path, b : YamlPath.path) : bool =
    let
      fun go ([], _ :: _) = true
        | go (x :: xs, y :: ys) = YamlPath.equal (YamlPath.fromSegments [x], YamlPath.fromSegments [y]) andalso go (xs, ys)
        | go _ = false
    in
      go (YamlPath.segments a, YamlPath.segments b)
    end

  fun applyWithLimits (limits : YamlConfig.limits) (ops : patch, doc : Yaml.value) : Yaml.value =
    let
      val remaining = ref (#maxExpandedNodes limits)
      fun chargeCopy v =
        case !remaining of
          NONE => ()
        | SOME left =>
            let val rem = left - countNodes v in
              if rem < 0 then fail (YamlPos.Limit, "L008", "patch copy exceeds maxExpandedNodes")
              else remaining := SOME rem
            end
      fun step (op1, cur) =
        case op1 of
          Add {path, value} => applyAdd (cur, path, value)
        | Remove {path} => applyRemove (cur, path)
        | Replace {path, value} => applyReplace (cur, path, value)
        | Move {from, path} =>
            if isProperPrefix (from, path) then
              fail (YamlPos.Patch, "U013", "move target cannot be a proper descendant of source")
            else
              (case getAt (cur, from) of
                 NONE => fail (YamlPos.Patch, "U007", "move source path does not exist")
               | SOME v =>
                   if YamlPath.equal (from, path) then cur
                   else applyAdd (applyRemove (cur, from), path, v))
        | Copy {from, path} =>
            (case getAt (cur, from) of
               NONE => fail (YamlPos.Patch, "U007", "copy source path does not exist")
             | SOME v => (chargeCopy v; applyAdd (cur, path, v)))
        | Test {path, value} =>
            (case getAt (cur, path) of
               SOME v =>
                 if Yaml.equal (v, value) then cur
                 else fail (YamlPos.Patch, "U014", "patch test operation failed")
             | NONE => fail (YamlPos.Patch, "U014", "patch test target does not exist"))
    in
      List.foldl step doc ops
    end

  fun apply (ops, doc) = applyWithLimits YamlConfig.defaultLimits (ops, doc)

  fun segForKey (Yaml.String k) = YamlPath.Key k
    | segForKey v = YamlPath.ValueKey v

  fun diff (a : Yaml.value, b : Yaml.value) : patch =
    let
      fun go (p : YamlPath.path, v1 : Yaml.value, v2 : Yaml.value, acc : operation list) : operation list =
        if Yaml.equal (v1, v2) then acc
        else
          case (v1, v2) of
            (Yaml.Map ms1, Yaml.Map ms2) =>
              let
                fun findEntry (k, []) = NONE
                  | findEntry (k, (ek, ev) :: rest) =
                      if Yaml.equal (ek, k) then SOME ev else findEntry (k, rest)
                val acc1 =
                  List.foldl (fn ((k, _), a) =>
                    case findEntry (k, ms2) of
                      NONE => Remove {path = YamlPath.concat (p, YamlPath.fromSegments [segForKey k])} :: a
                    | SOME _ => a) acc ms1
                val acc2 =
                  List.foldl (fn ((k, v2'), a) =>
                    let val cp = YamlPath.concat (p, YamlPath.fromSegments [segForKey k]) in
                      case findEntry (k, ms1) of
                        NONE => Add {path = cp, value = v2'} :: a
                      | SOME v1' => go (cp, v1', v2', a)
                    end) acc1 ms2
              in
                acc2
              end
          | (Yaml.Seq xs1, Yaml.Seq xs2) =>
              let
                val n1 = List.length xs1
                val n2 = List.length xs2
                val common = Int.min (n1, n2)
                fun diffCommon (i, [], _, a) = a
                  | diffCommon (i, _, [], a) = a
                  | diffCommon (i, x :: rx, y :: ry, a) =
                      diffCommon (i + 1, rx, ry, go (YamlPath.index (p, i), x, y, a))
                val acc1 =
                  if n1 > n2 then
                    let
                      fun remExtra (k, a) =
                        if k < n2 then a
                        else remExtra (k - 1, Remove {path = YamlPath.index (p, k)} :: a)
                    in
                      remExtra (n1 - 1, diffCommon (0, xs1, xs2, acc))
                    end
                  else if n2 > n1 then
                    let
                      val ysTail = List.drop (xs2, common)
                      fun addExtra (k, [], a) = a
                        | addExtra (k, y :: ry, a) =
                            addExtra (k + 1, ry, Add {path = YamlPath.index (p, k), value = y} :: a)
                    in
                      addExtra (common, ysTail, diffCommon (0, xs1, xs2, acc))
                    end
                  else diffCommon (0, xs1, xs2, acc)
              in
                acc1
              end
          | _ => Replace {path = p, value = v2} :: acc
    in
      List.rev (go (YamlPath.root, a, b, []))
    end

  fun applyMergePatch (patch : Yaml.value, target : Yaml.value) : Yaml.value =
    case patch of
      Yaml.Map pKvs =>
        let
          val baseKvs =
            case target of
              Yaml.Map tKvs => tKvs
            | _ => []
          fun step ((k, Yaml.Null), acc) =
                (case removeMapKey (acc, k) of SOME acc' => acc' | NONE => acc)
            | step ((k, v), acc) =
                let
                  val existing =
                    case List.find (fn (ek, _) => Yaml.equal (ek, k)) acc of
                      SOME (_, ev) => ev
                    | NONE => Yaml.Map []
                in
                  setMapKey (acc, k, applyMergePatch (v, existing))
                end
        in
          Yaml.Map (List.foldl step baseKvs pKvs)
        end
    | _ => patch

  fun diffMergePatch (a : Yaml.value, b : Yaml.value) : Yaml.value =
    case (a, b) of
      (Yaml.Map ms1, Yaml.Map ms2) =>
        let
          fun findEntry (k, []) = NONE
            | findEntry (k, (ek, ev) :: rest) =
                if Yaml.equal (ek, k) then SOME ev else findEntry (k, rest)
          val removals =
            List.foldr (fn ((k, _), acc) =>
              case findEntry (k, ms2) of
                NONE => (k, Yaml.Null) :: acc
              | SOME _ => acc) [] ms1
          val updates =
            List.foldr (fn ((k, v2), acc) =>
              case findEntry (k, ms1) of
                NONE => (k, v2) :: acc
              | SOME v1 =>
                  if Yaml.equal (v1, v2) then acc
                  else (k, diffMergePatch (v1, v2)) :: acc) [] ms2
        in
          Yaml.Map (removals @ updates)
        end
    | _ => b
end
