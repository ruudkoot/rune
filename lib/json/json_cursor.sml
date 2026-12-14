(* Pure functional Huet zipper over JsonDoc.doc (docs/plans/lib/json.md, M8). *)

(* Implements: JSON_CURSOR *)
structure JsonCursor :> JSON_CURSOR =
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
    doc : JsonDoc.doc,
    crumbs : crumb list
  }

  fun fail (cat, code, msg) =
    raise JsonPos.JsonError {
      category = cat, code = code, message = msg,
      span = JsonPos.emptySpan, context = NONE
    }

  fun stepToTok (KeyStep k) = k
    | stepToTok (IndexStep i) = Int.toString i

  fun pointerOfCrumbs (crumbs : crumb list) : JsonPointer.pointer =
    JsonPointer.fromTokens (List.map (fn cr => stepToTok (#cur cr)) (List.rev crumbs))

  fun fromDoc d : cursor = {doc = d, crumbs = []}

  fun pointer (c : cursor) : JsonPointer.pointer = pointerOfCrumbs (#crumbs c)

  fun currentValue (c : cursor) : Json.value =
    case JsonDoc.get (#doc c, pointer c) of
      SOME v => v
    | NONE => Json.Null

  fun currentKey ({crumbs = cr :: _, ...} : cursor) : string option =
        (case #cur cr of KeyStep k => SOME k | IndexStep _ => NONE)
    | currentKey _ = NONE

  fun currentIndex ({crumbs = cr :: _, ...} : cursor) : int option =
        (case #cur cr of IndexStep i => SOME i | KeyStep _ => NONE)
    | currentIndex _ = NONE

  fun childSteps (v : Json.value) : step list =
    case v of
      Json.Object ms => List.map (fn (k, _) => KeyStep k) ms
    | Json.Array xs => List.tabulate (List.length xs, IndexStep)
    | _ => []

  fun parent ({crumbs = [], ...} : cursor) : cursor option = NONE
    | parent ({doc, crumbs = _ :: rest} : cursor) = SOME {doc = doc, crumbs = rest}

  fun root ({doc, ...} : cursor) : cursor = {doc = doc, crumbs = []}

  fun firstChild (c : cursor) : cursor option =
    case childSteps (currentValue c) of
      [] => NONE
    | s :: ss => SOME {doc = #doc c, crumbs = {leftRev = [], cur = s, right = ss} :: #crumbs c}

  fun lastChild (c : cursor) : cursor option =
    case List.rev (childSteps (currentValue c)) of
      [] => NONE
    | s :: ls => SOME {doc = #doc c, crumbs = {leftRev = ls, cur = s, right = []} :: #crumbs c}

  fun downKey (c : cursor, key : string) : cursor option =
    let
      fun find ([], _) = NONE
        | find ((s as KeyStep k) :: rest, leftRev) =
            if k = key then SOME {doc = #doc c, crumbs = {leftRev = leftRev, cur = s, right = rest} :: #crumbs c}
            else find (rest, s :: leftRev)
        | find (s :: rest, leftRev) = find (rest, s :: leftRev)
    in
      find (childSteps (currentValue c), [])
    end

  fun downIndex (c : cursor, idx : int) : cursor option =
    if idx < 0 then NONE
    else
      let
        fun find ([], _) = NONE
          | find ((s as IndexStep i) :: rest, leftRev) =
              if i = idx then SOME {doc = #doc c, crumbs = {leftRev = leftRev, cur = s, right = rest} :: #crumbs c}
              else find (rest, s :: leftRev)
          | find (s :: rest, leftRev) = find (rest, s :: leftRev)
      in
        find (childSteps (currentValue c), [])
      end

  fun nextSibling ({crumbs = [], ...} : cursor) : cursor option = NONE
    | nextSibling ({doc, crumbs = {leftRev, cur, right = r :: rs} :: rest} : cursor) =
        SOME {doc = doc, crumbs = {leftRev = cur :: leftRev, cur = r, right = rs} :: rest}
    | nextSibling _ = NONE

  fun prevSibling ({crumbs = [], ...} : cursor) : cursor option = NONE
    | prevSibling ({doc, crumbs = {leftRev = l :: ls, cur, right} :: rest} : cursor) =
        SOME {doc = doc, crumbs = {leftRev = ls, cur = l, right = cur :: right} :: rest}
    | prevSibling _ = NONE

  fun children (c : cursor) : cursor list =
    let
      fun go (NONE, acc) = List.rev acc
        | go (SOME cur, acc) = go (nextSibling cur, cur :: acc)
    in
      go (firstChild c, [])
    end

  fun replaceValue (v : Json.value) (c : cursor) : cursor =
    {doc = JsonDoc.set (#doc c, pointer c, v), crumbs = #crumbs c}

  fun modifyValue (f : Json.value -> Json.value) (c : cursor) : cursor =
    {doc = JsonDoc.modify (#doc c, pointer c, f), crumbs = #crumbs c}

  fun delete ({crumbs = [], ...} : cursor) : cursor option = NONE
    | delete (c as {doc, crumbs = _ :: rest}) =
        SOME {doc = JsonDoc.delete (doc, pointer c), crumbs = rest}

  fun renumberIndices (steps : step list, startIdx : int) : step list =
    let
      fun go (_, []) = []
        | go (i, _ :: rest) = IndexStep i :: go (i + 1, rest)
    in
      go (startIdx, steps)
    end

  fun insertAfterArray (v : Json.value) (c : cursor) : cursor =
    case #crumbs c of
      {leftRev, cur = IndexStep i, right} :: rest =>
        let
          val arrPtr = pointerOfCrumbs rest
          val doc' = JsonDoc.insertArrayAt (#doc c, arrPtr, i + 1, v)
          val newStep = IndexStep (i + 1)
          val right' = renumberIndices (right, i + 2)
        in
          {doc = doc', crumbs = {leftRev = IndexStep i :: leftRev, cur = newStep, right = right'} :: rest}
        end
    | _ => fail (JsonPos.Pointer, "E_CURSOR_ARRAY", "insertAfterArray requires focus on an array element")

  fun insertAfterKey (newKey : string, v : Json.value) (c : cursor) : cursor =
    case #crumbs c of
      {leftRev, cur = KeyStep k, right} :: rest =>
        let
          val objPtr = pointerOfCrumbs rest
          val doc' = JsonDoc.insertAfter (#doc c, objPtr, k, newKey, v)
        in
          {doc = doc', crumbs = {leftRev = KeyStep k :: leftRev, cur = KeyStep newKey, right = right} :: rest}
        end
    | _ => fail (JsonPos.Pointer, "E_CURSOR_OBJECT", "insertAfterKey requires focus on an object member")

  fun setHeaderComment (opt : string option) (c : cursor) : cursor =
    {doc = JsonDoc.setHeaderComment (#doc c, pointer c, opt), crumbs = #crumbs c}

  fun setInlineComment (opt : string option) (c : cursor) : cursor =
    {doc = JsonDoc.setInlineComment (#doc c, pointer c, opt), crumbs = #crumbs c}

  fun toDoc ({doc, ...} : cursor) : JsonDoc.doc = doc
end
