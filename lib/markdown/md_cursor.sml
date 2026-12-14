(* Pure functional Huet zipper over MdDoc.doc (docs/plans/lib/markdown.md, M8). *)

(* Implements: MD_CURSOR *)
structure MdCursor :> MD_CURSOR =
struct
  datatype focus =
      RootFocus
    | SectionFocus of {headingIdx : int, endIdx : int, name : string}
    | BlockFocus of {idx : int, scopeLo : int, scopeHi : int}

  type cursor = {
    doc : MdDoc.doc,
    stack : focus list (* head is current focus, tail is ancestor stack *)
  }

  fun fromDoc d : cursor = {doc = d, stack = [RootFocus]}

  fun scopeBounds (d : MdDoc.doc, f : focus) : (int * int) =
    case f of
      RootFocus => (0, MdDoc.blockCount d)
    | SectionFocus {headingIdx, endIdx, ...} => (headingIdx + 1, endIdx)
    | BlockFocus {scopeLo, scopeHi, ...} => (scopeLo, scopeHi)

  fun currentFocus (c : cursor) : focus =
    case #stack c of f :: _ => f | [] => RootFocus

  fun currentIndex (c : cursor) : int option =
    case currentFocus c of
      RootFocus => NONE
    | SectionFocus {headingIdx, ...} => SOME headingIdx
    | BlockFocus {idx, ...} => SOME idx

  fun currentBlock (c : cursor) : MdAst.block option =
    Option.mapPartial (fn i => MdDoc.blockAt (#doc c, i)) (currentIndex c)

  fun path (c : cursor) : MdPath.path =
    let
      fun segOf f =
        case f of
          RootFocus => NONE
        | SectionFocus {name, ...} => SOME (MdPath.Section name)
        | BlockFocus {idx, scopeLo, ...} => SOME (MdPath.Block (idx - scopeLo))
    in
      MdPath.fromSegments (List.mapPartial segOf (List.rev (#stack c)))
    end

  fun parent (c : cursor) : cursor option =
    case #stack c of
      _ :: (p :: rest) => SOME {doc = #doc c, stack = p :: rest}
    | _ => NONE

  fun root (c : cursor) : cursor = {doc = #doc c, stack = [RootFocus]}

  fun headingMatches (target : string, blk : MdAst.block) : bool =
    case blk of
      MdAst.Heading {id, children, ...} =>
        let
          val title = MdAst.plainText children
          val slug = case id of SOME explicit => explicit | NONE => MdAst.slugify title
        in title = target orelse slug = target orelse slug = MdAst.slugify target end
    | _ => false

  fun downSection (c : cursor, name : string) : cursor option =
    let
      val d = #doc c
      val (lo, hi) = scopeBounds (d, currentFocus c)
      fun findEnd (i, lvl) =
        if i >= hi then hi
        else case MdDoc.blockAt (d, i) of
               SOME (MdAst.Heading {level, ...}) => if level <= lvl then i else findEnd (i + 1, lvl)
             | _ => findEnd (i + 1, lvl)
      fun scan i =
        if i >= hi then NONE
        else
          case MdDoc.blockAt (d, i) of
            SOME (b as MdAst.Heading {level, ...}) =>
              if headingMatches (name, b) then
                SOME {doc = d, stack = SectionFocus {headingIdx = i, endIdx = findEnd (i + 1, level), name = name} :: #stack c}
              else scan (i + 1)
          | _ => scan (i + 1)
    in
      scan lo
    end

  fun downBlock (c : cursor, i : int) : cursor option =
    let
      val d = #doc c
      val (lo, hi) = scopeBounds (d, currentFocus c)
      val absIdx = lo + i
    in
      if i >= 0 andalso absIdx < hi then
        SOME {doc = d, stack = BlockFocus {idx = absIdx, scopeLo = lo, scopeHi = hi} :: #stack c}
      else NONE
    end

  fun firstChild (c : cursor) : cursor option = downBlock (c, 0)

  fun lastChild (c : cursor) : cursor option =
    let val (lo, hi) = scopeBounds (#doc c, currentFocus c) in
      if hi > lo then downBlock (c, hi - lo - 1) else NONE
    end

  fun nextSibling (c : cursor) : cursor option =
    case #stack c of
      BlockFocus {idx, scopeLo, scopeHi} :: up =>
        if idx + 1 < scopeHi then SOME {doc = #doc c, stack = BlockFocus {idx = idx + 1, scopeLo = scopeLo, scopeHi = scopeHi} :: up}
        else NONE
    | _ => NONE

  fun prevSibling (c : cursor) : cursor option =
    case #stack c of
      BlockFocus {idx, scopeLo, scopeHi} :: up =>
        if idx > scopeLo then SOME {doc = #doc c, stack = BlockFocus {idx = idx - 1, scopeLo = scopeLo, scopeHi = scopeHi} :: up}
        else NONE
    | _ => NONE

  fun children (c : cursor) : cursor list =
    let val (lo, hi) = scopeBounds (#doc c, currentFocus c) in
      List.tabulate (Int.max (0, hi - lo), fn i =>
        {doc = #doc c, stack = BlockFocus {idx = lo + i, scopeLo = lo, scopeHi = hi} :: #stack c})
    end

  fun replaceBlock (b : MdAst.block) (c : cursor) : cursor =
    case currentIndex c of
      SOME idx => {doc = MdDoc.setBlock (#doc c, idx, b), stack = #stack c}
    | NONE =>
        raise MdPos.MdError {
          category = MdPos.Patch, code = "C001",
          message = "cannot replaceBlock at document root",
          span = MdPos.emptySpan, context = NONE
        }

  fun insertAfter (b : MdAst.block) (c : cursor) : cursor =
    case #stack c of
      BlockFocus {idx, scopeLo, scopeHi} :: up =>
        {doc = MdDoc.insertBlockAfter (#doc c, idx, b),
         stack = BlockFocus {idx = idx, scopeLo = scopeLo, scopeHi = scopeHi + 1} :: up}
    | SectionFocus {headingIdx, endIdx, name} :: up =>
        {doc = MdDoc.insertBlockAfter (#doc c, headingIdx, b),
         stack = SectionFocus {headingIdx = headingIdx, endIdx = endIdx + 1, name = name} :: up}
    | _ => {doc = MdDoc.appendBlock (#doc c, b), stack = #stack c}

  fun insertBefore (b : MdAst.block) (c : cursor) : cursor =
    case #stack c of
      BlockFocus {idx, scopeLo, scopeHi} :: up =>
        {doc = MdDoc.insertBlockBefore (#doc c, idx, b),
         stack = BlockFocus {idx = idx + 1, scopeLo = scopeLo, scopeHi = scopeHi + 1} :: up}
    | SectionFocus {headingIdx, endIdx, name} :: up =>
        {doc = MdDoc.insertBlockBefore (#doc c, headingIdx, b),
         stack = SectionFocus {headingIdx = headingIdx + 1, endIdx = endIdx + 1, name = name} :: up}
    | _ => {doc = MdDoc.insertBlockBefore (#doc c, 0, b), stack = #stack c}

  fun delete (c : cursor) : cursor option =
    case #stack c of
      BlockFocus {idx, ...} :: up =>
        SOME {doc = MdDoc.deleteBlock (#doc c, idx), stack = up}
    | SectionFocus {headingIdx, ...} :: up =>
        SOME {doc = MdDoc.deleteBlock (#doc c, headingIdx), stack = up}
    | _ => NONE

  fun toDoc (c : cursor) : MdDoc.doc = #doc c
end
