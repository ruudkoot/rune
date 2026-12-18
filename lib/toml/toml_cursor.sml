(* Genuine pure functional O(1) Huet zipper over TomlDoc.doc (docs/plans/lib/toml.md, M8). *)

(* Implements: TOML_CURSOR *)
structure TomlCursor :> TOML_CURSOR =
struct
  datatype frame =
      TableFrame of {
        key : string,
        leftRev : (string * Toml.value) list,
        right : (string * Toml.value) list
      }
    | ArrayFrame of {
        index : int,
        leftRev : Toml.value list,
        right : Toml.value list
      }

  type cursor = {
    doc : TomlDoc.doc,
    focus : Toml.value,
    frames : frame list (* head is immediate parent frame; tail goes up to root *)
  }

  fun frameSeg (TableFrame {key, ...}) = TomlPath.Key key
    | frameSeg (ArrayFrame {index, ...}) = TomlPath.Index index

  fun pathOfFrames (frames : frame list) : TomlPath.path =
    TomlPath.fromSegments (List.map frameSeg (List.rev frames))

  fun fromDoc (d : TomlDoc.doc) : cursor =
    {doc = d, focus = TomlDoc.toValue d, frames = []}

  fun path (c : cursor) : TomlPath.path = pathOfFrames (#frames c)

  fun currentValue (c : cursor) : Toml.value = #focus c

  fun currentKey (c : cursor) : string option =
    case #frames c of
      TableFrame {key, ...} :: _ => SOME key
    | _ => NONE

  fun currentIndex (c : cursor) : int option =
    case #frames c of
      ArrayFrame {index, ...} :: _ => SOME index
    | _ => NONE

  fun rebuildParent (focus : Toml.value, fr : frame) : Toml.value =
    case fr of
      TableFrame {key, leftRev, right} =>
        Toml.Table (List.revAppend (leftRev, (key, focus) :: right))
    | ArrayFrame {leftRev, right, ...} =>
        Toml.Array (List.revAppend (leftRev, focus :: right))

  fun parent ({frames = [], ...} : cursor) : cursor option = NONE
    | parent ({doc, focus, frames = fr :: rest} : cursor) =
        SOME {doc = doc, focus = rebuildParent (focus, fr), frames = rest}

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun downKey (c : cursor, target : string) : cursor option =
    case #focus c of
      Toml.Table kvs =>
        let
          fun find ([], _) = NONE
            | find ((k, v) :: rest, leftRev) =
                if k = target then
                  SOME {
                    doc = #doc c,
                    focus = v,
                    frames = TableFrame {key = k, leftRev = leftRev, right = rest} :: #frames c
                  }
                else find (rest, (k, v) :: leftRev)
        in
          find (kvs, [])
        end
    | _ => NONE

  fun downIndex (c : cursor, i : int) : cursor option =
    case #focus c of
      Toml.Array xs =>
        let
          val n = List.length xs
          val target = if i < 0 then n + i else i
          fun find (_, [], _) = NONE
            | find (idx, x :: rest, leftRev) =
                if idx = target then
                  SOME {
                    doc = #doc c,
                    focus = x,
                    frames = ArrayFrame {index = idx, leftRev = leftRev, right = rest} :: #frames c
                  }
                else find (idx + 1, rest, x :: leftRev)
        in
          if target < 0 orelse target >= n then NONE
          else find (0, xs, [])
        end
    | _ => NONE

  fun firstChild (c : cursor) : cursor option =
    case #focus c of
      Toml.Table ((k, v) :: rest) =>
        SOME {
          doc = #doc c,
          focus = v,
          frames = TableFrame {key = k, leftRev = [], right = rest} :: #frames c
        }
    | Toml.Array (v :: rest) =>
        SOME {
          doc = #doc c,
          focus = v,
          frames = ArrayFrame {index = 0, leftRev = [], right = rest} :: #frames c
        }
    | _ => NONE

  fun lastChild (c : cursor) : cursor option =
    case #focus c of
      Toml.Table kvs =>
        (case List.rev kvs of
           [] => NONE
         | (k, v) :: leftRev =>
             SOME {
               doc = #doc c,
               focus = v,
               frames = TableFrame {key = k, leftRev = leftRev, right = []} :: #frames c
             })
    | Toml.Array xs =>
        let val n = List.length xs
        in
          case List.rev xs of
            [] => NONE
          | v :: leftRev =>
              SOME {
                doc = #doc c,
                focus = v,
                frames = ArrayFrame {index = n - 1, leftRev = leftRev, right = []} :: #frames c
              }
        end
    | _ => NONE

  fun nextSibling ({frames = [], ...} : cursor) : cursor option = NONE
    | nextSibling ({doc, focus, frames = TableFrame {key, leftRev, right = (nk, nv) :: rs} :: up} : cursor) =
        SOME {
          doc = doc,
          focus = nv,
          frames = TableFrame {key = nk, leftRev = (key, focus) :: leftRev, right = rs} :: up
        }
    | nextSibling ({doc, focus, frames = ArrayFrame {index, leftRev, right = nv :: rs} :: up} : cursor) =
        SOME {
          doc = doc,
          focus = nv,
          frames = ArrayFrame {index = index + 1, leftRev = focus :: leftRev, right = rs} :: up
        }
    | nextSibling _ = NONE

  fun prevSibling ({frames = [], ...} : cursor) : cursor option = NONE
    | prevSibling ({doc, focus, frames = TableFrame {key, leftRev = (pk, pv) :: ls, right} :: up} : cursor) =
        SOME {
          doc = doc,
          focus = pv,
          frames = TableFrame {key = pk, leftRev = ls, right = (key, focus) :: right} :: up
        }
    | prevSibling ({doc, focus, frames = ArrayFrame {index, leftRev = pv :: ls, right} :: up} : cursor) =
        SOME {
          doc = doc,
          focus = pv,
          frames = ArrayFrame {index = index - 1, leftRev = ls, right = focus :: right} :: up
        }
    | prevSibling _ = NONE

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
    {doc = TomlDoc.set (#doc c, path c, v), focus = v, frames = #frames c}

  fun modifyValue (f : Toml.value -> Toml.value) (c : cursor) : cursor =
    replaceValue (f (#focus c)) c

  fun delete ({frames = [], ...} : cursor) : cursor option = NONE
    | delete (c as {doc, focus = _, frames = fr :: up}) =
        let
          val d' = TomlDoc.delete (doc, path c)
          val parentFocus =
            case fr of
              TableFrame {leftRev, right, ...} => Toml.Table (List.revAppend (leftRev, right))
            | ArrayFrame {leftRev, right, ...} => Toml.Array (List.revAppend (leftRev, right))
        in
          SOME {doc = d', focus = parentFocus, frames = up}
        end

  fun insertAfterArray (v : Toml.value) (c : cursor) : cursor =
    case #frames c of
      ArrayFrame {index, leftRev, right} :: up =>
        let
          val parentPath = pathOfFrames up
          val d' = TomlDoc.insertArrayAt (#doc c, parentPath, index + 1, v)
        in
          {
            doc = d',
            focus = #focus c,
            frames = ArrayFrame {index = index, leftRev = leftRev, right = v :: right} :: up
          }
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
    case #frames c of
      TableFrame {key = curK, leftRev, right} :: up =>
        let
          val parentPath = pathOfFrames up
          val d' = TomlDoc.insertAfter (#doc c, parentPath, curK, k, v)
        in
          {
            doc = d',
            focus = #focus c,
            frames = TableFrame {key = curK, leftRev = leftRev, right = (k, v) :: right} :: up
          }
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
    {doc = TomlDoc.setHeaderComment (#doc c, path c, opt), focus = #focus c, frames = #frames c}

  fun setInlineComment (opt : string option) (c : cursor) : cursor =
    {doc = TomlDoc.setInlineComment (#doc c, path c, opt), focus = #focus c, frames = #frames c}

  fun toDoc (c : cursor) : TomlDoc.doc = #doc c
end
