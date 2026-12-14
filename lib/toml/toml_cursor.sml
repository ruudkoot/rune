(* Pure functional Huet zipper over TomlDoc.doc (docs/plans/lib/toml.md, M8). *)

(* Implements: TOML_CURSOR *)
structure TomlCursor :> TOML_CURSOR =
struct
  datatype step =
      KeyStep of string
    | IndexStep of int

  type crumb = {
    leftRev : step list,
    cur : step,
    right : step list
  }

  type cursor = {
    doc : TomlDoc.doc,
    crumbs : crumb list (* head is immediate parent crumb; tail goes up to root *)
  }

  fun stepToSeg (KeyStep k) = TomlPath.Key k
    | stepToSeg (IndexStep i) = TomlPath.Index i

  fun pathOfCrumbs (crumbs : crumb list) : TomlPath.path =
    TomlPath.fromSegments (List.map (fn cr => stepToSeg (#cur cr)) (List.rev crumbs))

  fun fromDoc d : cursor = {doc = d, crumbs = []}

  fun path (c : cursor) : TomlPath.path = pathOfCrumbs (#crumbs c)

  fun currentValue (c : cursor) : Toml.value =
    case TomlDoc.get (#doc c, path c) of
      SOME v => v
    | NONE => Toml.Table []

  fun currentKey (c : cursor) : string option =
    case #crumbs c of
      {cur = KeyStep k, ...} :: _ => SOME k
    | _ => NONE

  fun currentIndex (c : cursor) : int option =
    case #crumbs c of
      {cur = IndexStep i, ...} :: _ => SOME i
    | _ => NONE

  fun parent (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | _ :: rest => SOME {doc = #doc c, crumbs = rest}

  fun root (c : cursor) : cursor = {doc = #doc c, crumbs = []}

  fun childSteps (v : Toml.value) : step list =
    case v of
      Toml.Table kvs => List.map (fn (k, _) => KeyStep k) kvs
    | Toml.Array xs => List.tabulate (List.length xs, IndexStep)
    | _ => []

  fun splitAtStep (target : step, steps : step list) : (step list * step * step list) option =
    let
      fun loop (_, []) = NONE
        | loop (leftRev, x :: xs) =
            if x = target then SOME (leftRev, x, xs)
            else loop (x :: leftRev, xs)
    in
      loop ([], steps)
    end

  fun downKey (c : cursor, k : string) : cursor option =
    case currentValue c of
      Toml.Table _ =>
        (case splitAtStep (KeyStep k, childSteps (currentValue c)) of
           SOME (lRev, cur, r) =>
             SOME {doc = #doc c, crumbs = {leftRev = lRev, cur = cur, right = r} :: #crumbs c}
         | NONE => NONE)
    | _ => NONE

  fun downIndex (c : cursor, i : int) : cursor option =
    case currentValue c of
      Toml.Array xs =>
        let
          val n = List.length xs
          val pos = if i < 0 then n + i else i
        in
          case splitAtStep (IndexStep pos, childSteps (Toml.Array xs)) of
            SOME (lRev, cur, r) =>
              SOME {doc = #doc c, crumbs = {leftRev = lRev, cur = cur, right = r} :: #crumbs c}
          | NONE => NONE
        end
    | _ => NONE

  fun firstChild (c : cursor) : cursor option =
    case childSteps (currentValue c) of
      [] => NONE
    | x :: xs => SOME {doc = #doc c, crumbs = {leftRev = [], cur = x, right = xs} :: #crumbs c}

  fun lastChild (c : cursor) : cursor option =
    case List.rev (childSteps (currentValue c)) of
      [] => NONE
    | last :: restRev => SOME {doc = #doc c, crumbs = {leftRev = restRev, cur = last, right = []} :: #crumbs c}

  fun nextSibling (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | {leftRev, cur, right = nxt :: restR} :: up =>
        SOME {doc = #doc c, crumbs = {leftRev = cur :: leftRev, cur = nxt, right = restR} :: up}
    | {right = [], ...} :: _ => NONE

  fun prevSibling (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | {leftRev = prev :: restL, cur, right} :: up =>
        SOME {doc = #doc c, crumbs = {leftRev = restL, cur = prev, right = cur :: right} :: up}
    | {leftRev = [], ...} :: _ => NONE

  fun children (c : cursor) : cursor list =
    case firstChild c of
      NONE => []
    | SOME fc =>
        let
          fun collect (cur, acc) =
            case nextSibling cur of
              NONE => List.rev (cur :: acc)
            | SOME nxt => collect (nxt, cur :: acc)
        in
          collect (fc, [])
        end

  fun replaceValue (v : Toml.value) (c : cursor) : cursor =
    {doc = TomlDoc.set (#doc c, path c, v), crumbs = #crumbs c}

  fun modifyValue (f : Toml.value -> Toml.value) (c : cursor) : cursor =
    {doc = TomlDoc.modify (#doc c, path c, f), crumbs = #crumbs c}

  fun delete (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | _ :: up =>
        let
          val d' = TomlDoc.delete (#doc c, path c)
        in
          SOME {doc = d', crumbs = up}
        end

  fun insertAfterArray (v : Toml.value) (c : cursor) : cursor =
    case #crumbs c of
      {leftRev, cur = IndexStep i, right} :: up =>
        let
          val parentPath = pathOfCrumbs up
          val d' = TomlDoc.insertArrayAt (#doc c, parentPath, i + 1, v)
          val n =
            case TomlDoc.get (d', parentPath) of
              SOME (Toml.Array xs) => List.length xs
            | _ => i + 2
          val newRight = List.tabulate (n - (i + 1), fn k => IndexStep (i + 1 + k))
        in
          {doc = d', crumbs = {leftRev = leftRev, cur = IndexStep i, right = newRight} :: up}
        end
    | _ =>
        raise TomlPos.TomlError {
          category = TomlPos.Patch,
          code = "C101",
          message = "insertAfterArray requires cursor focused on an array element",
          span = TomlPos.emptySpan,
          context = NONE
        }

  fun insertAfterKey (k : string, v : Toml.value) (c : cursor) : cursor =
    case #crumbs c of
      {leftRev, cur = KeyStep curK, right} :: up =>
        let
          val parentPath = pathOfCrumbs up
          val d' = TomlDoc.insertAfter (#doc c, parentPath, curK, k, v)
        in
          {doc = d', crumbs = {leftRev = leftRev, cur = KeyStep curK, right = KeyStep k :: right} :: up}
        end
    | _ =>
        raise TomlPos.TomlError {
          category = TomlPos.Patch,
          code = "C102",
          message = "insertAfterKey requires cursor focused on a table entry",
          span = TomlPos.emptySpan,
          context = NONE
        }

  fun setHeaderComment (opt : string option) (c : cursor) : cursor =
    {doc = TomlDoc.setHeaderComment (#doc c, path c, opt), crumbs = #crumbs c}

  fun setInlineComment (opt : string option) (c : cursor) : cursor =
    {doc = TomlDoc.setInlineComment (#doc c, path c, opt), crumbs = #crumbs c}

  fun toDoc (c : cursor) : TomlDoc.doc = #doc c
end
