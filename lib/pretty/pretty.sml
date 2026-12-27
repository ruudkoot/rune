(* Pretty: documents laid out strictly (Lindig, "Strictly Pretty", 2000)
   with O(1) precomputed flat/broken lookahead summaries and iterative
   traversals.

   Implements: PRETTY *)
structure Pretty :> PRETTY =
struct
  datatype flat_req = Never | Fits of int
  datatype broken_req = NoBreak of int | BreaksAfter of int | BrokenTooWide

  type seq_meta = {
    opening : string,
    closing : string,
    separator : string,
    wOpen : int,
    wClose : int,
    wSep : int
  }

  datatype 'a doc = Node of flat_req * broken_req * 'a node
  and 'a node =
      Empty
    | Txt of string * int
    | Sized of string * int
    | Break of string * int
    | Hard
    | Cat of 'a doc list
    | Nest of int * 'a doc
    | Align of 'a doc
    | Group of 'a doc
    | Ann of 'a * 'a doc
    | Seq of seq_meta * 'a doc list

  datatype 'a piece = Text of string | Newline of int | Begin of 'a | End

  val maxIntOpt : int option = Int.maxInt
  val minIntOpt : int option = Int.minInt

  fun addNonNegOpt (a : int, b : int) : int option =
    case maxIntOpt of
      NONE => SOME (a + b)
    | SOME maxI => if b > maxI - a then NONE else SOME (a + b)

  fun satAddNonNeg (a : int, b : int) : int =
    case maxIntOpt of
      NONE => a + b
    | SOME maxI => if b > maxI - a then maxI else a + b

  fun satAdd (a : int, b : int) : int =
    case (maxIntOpt, minIntOpt) of
      (SOME maxI, SOME minI) =>
        if b > 0 then
          if a > maxI - b then maxI else a + b
        else if b < 0 then
          if a < minI - b then minI else a + b
        else a
    | _ => a + b

  fun combineFlat (Never, _) = Never
    | combineFlat (_, Never) = Never
    | combineFlat (Fits a, Fits b) =
        (case addNonNegOpt (a, b) of
           SOME s => Fits s
         | NONE => Never)

  fun combineBroken (BrokenTooWide, _) = BrokenTooWide
    | combineBroken (BreaksAfter a, _) = BreaksAfter a
    | combineBroken (NoBreak _, BrokenTooWide) = BrokenTooWide
    | combineBroken (NoBreak a, NoBreak b) =
        (case addNonNegOpt (a, b) of
           SOME s => NoBreak s
         | NONE => BrokenTooWide)
    | combineBroken (NoBreak a, BreaksAfter b) =
        (case addNonNegOpt (a, b) of
           SOME s => BreaksAfter s
         | NONE => BrokenTooWide)

  fun flatOf (Node (fr, _, _)) = fr
  fun brokenOf (Node (_, br, _)) = br

  fun width (s : string) : int = DisplayWidth.columns s

  val empty : 'a doc = Node (Fits 0, NoBreak 0, Empty)

  fun text (s : string) : 'a doc =
    let val w = width s
    in Node (Fits w, NoBreak w, Txt (s, w)) end

  val spaceDoc : 'a doc = Node (Fits 1, BreaksAfter 0, Break (" ", 0))
  val cutDoc : 'a doc = Node (Fits 0, BreaksAfter 0, Break ("", 0))
  val line : 'a doc = spaceDoc
  val cut : 'a doc = cutDoc
  val hardline : 'a doc = Node (Never, BreaksAfter 0, Hard)

  fun break (blanks : int, offset : int) : 'a doc =
    let
      val n = Int.max (0, blanks)
      val s =
        if n = 0 then ""
        else if n = 1 then " "
        else CharVector.tabulate (n, fn _ => #" ")
    in
      Node (Fits n, BreaksAfter 0, Break (s, offset))
    end

  fun sized (s : string, w : int) : 'a doc =
    let val w' = Int.max (0, w)
    in Node (Fits w', NoBreak w', Sized (s, w')) end

  fun concat (ds : 'a doc list) : 'a doc =
    let
      fun scan ([], fr, br, accRev) =
            (case accRev of
               [] => empty
             | [only] => only
             | _ => Node (fr, br, Cat (List.rev accRev)))
        | scan (d :: rest, fr, br, accRev) =
            (case d of
               Node (_, _, Empty) => scan (rest, fr, br, accRev)
             | Node (dFr, dBr, _) =>
                 scan (rest, combineFlat (fr, dFr), combineBroken (br, dBr), d :: accRev))
    in
      scan (ds, Fits 0, NoBreak 0, [])
    end

  fun nest (n : int) (d as Node (fr, br, _)) : 'a doc =
    if n = 0 then d else Node (fr, br, Nest (n, d))

  fun align (d as Node (fr, br, _)) : 'a doc =
    Node (fr, br, Align d)

  fun group (d as Node (fr, br, _)) : 'a doc =
    Node (fr, br, Group d)

  fun annotate (a : 'a, d as Node (fr, br, _)) : 'a doc =
    Node (fr, br, Ann (a, d))

  fun mkSeqWithMeta (meta as {wOpen, wClose, wSep, ...} : seq_meta, ds : 'a doc list) : 'a doc =
    let
      val sepFlat = combineFlat (Fits wSep, Fits 1)
      val (fr, br) =
        case ds of
          [] =>
            (combineFlat (Fits wOpen, Fits wClose),
             combineBroken (NoBreak wOpen, NoBreak wClose))
        | [d0] =>
            (combineFlat (Fits wOpen, combineFlat (flatOf d0, Fits wClose)),
             combineBroken (NoBreak wOpen, combineBroken (brokenOf d0, NoBreak wClose)))
        | d0 :: rest =>
            let
              fun foldFlat ([], acc) = combineFlat (acc, Fits wClose)
                | foldFlat (x :: xs, acc) =
                    foldFlat (xs, combineFlat (acc, combineFlat (sepFlat, flatOf x)))
              val flatTotal = foldFlat (rest, combineFlat (Fits wOpen, flatOf d0))
              val brokenTotal =
                combineBroken (NoBreak wOpen, combineBroken (brokenOf d0, BreaksAfter wSep))
            in
              (flatTotal, brokenTotal)
            end
    in
      Node (fr, br, Seq (meta, ds))
    end

  fun sequence {opening, closing, separator} (ds : 'a doc list) : 'a doc =
    mkSeqWithMeta ({
      opening = opening,
      closing = closing,
      separator = separator,
      wOpen = width opening,
      wClose = width closing,
      wSep = width separator
    }, ds)

  val ellipsis : 'a doc = Node (Fits 3, NoBreak 3, Txt ("...", 3))

  datatype 'a bound_frame =
      BNest of int
    | BAlign
    | BGroup
    | BAnn of 'a
    | BCat of int * 'a doc list * 'a doc list
    | BSeq of int * seq_meta * int * 'a doc list * 'a doc list

  fun bound {depth = NONE, length = NONE, nodes = NONE} (d : 'a doc) : 'a doc = d
    | bound {depth, length, nodes} (root : 'a doc) : 'a doc =
    let
      val count = ref 0
      fun atOrOver (SOME lim, cur) = cur >= lim
        | atOrOver (NONE, _) = false
      fun takeNode () =
        case nodes of
          NONE => true
        | SOME lim =>
            if !count >= lim then false
            else (count := !count + 1; true)

      fun enter (level : int, d : 'a doc, frames : 'a bound_frame list) : 'a doc =
        case d of
          Node (_, _, Seq (meta, ds)) =>
            if atOrOver (depth, level) then
              apply (ellipsis, frames)
            else
              stepSeq (level, meta, 0, [], ds, frames)
        | Node (_, _, Cat ds) =>
            (case ds of
               [] => apply (empty, frames)
             | x :: xs => enter (level, x, BCat (level, [], xs) :: frames))
        | Node (_, _, Nest (n, x)) => enter (level, x, BNest n :: frames)
        | Node (_, _, Align x) => enter (level, x, BAlign :: frames)
        | Node (_, _, Group x) => enter (level, x, BGroup :: frames)
        | Node (_, _, Ann (a, x)) => enter (level, x, BAnn a :: frames)
        | leaf => apply (leaf, frames)

      and stepSeq (_, meta, _, doneRev, [], frames) =
            apply (mkSeqWithMeta (meta, List.rev doneRev), frames)
        | stepSeq (level, meta, k, doneRev, x :: rest, frames) =
            if atOrOver (length, k) orelse not (takeNode ()) then
              apply (mkSeqWithMeta (meta, List.rev (ellipsis :: doneRev)), frames)
            else
              enter (satAddNonNeg (level, 1), x, BSeq (level, meta, satAddNonNeg (k, 1), doneRev, rest) :: frames)

      and apply (res : 'a doc, frames : 'a bound_frame list) : 'a doc =
        case frames of
          [] => res
        | BNest n :: fs => apply (nest n res, fs)
        | BAlign :: fs => apply (align res, fs)
        | BGroup :: fs => apply (group res, fs)
        | BAnn a :: fs => apply (annotate (a, res), fs)
        | BCat (_, doneRev, []) :: fs =>
            apply (concat (List.rev (res :: doneRev)), fs)
        | BCat (level, doneRev, next :: rest) :: fs =>
            enter (level, next, BCat (level, res :: doneRev, rest) :: fs)
        | BSeq (level, meta, k, doneRev, rest) :: fs =>
            stepSeq (level, meta, k, res :: doneRev, rest, fs)
    in
      enter (0, root, [])
    end

  datatype mode = Flat | Broken
  datatype 'a item = Doc of int * mode * 'a doc | Close

  fun stackBroken [] = NoBreak 0
    | stackBroken ((_, br) :: _) = br

  fun pushDoc (i : int, m : mode, d : 'a doc, st : ('a item * broken_req) list) =
    case m of
      Flat => (Doc (i, Flat, d), NoBreak 0) :: st
    | Broken => (Doc (i, Broken, d), combineBroken (brokenOf d, stackBroken st)) :: st

  fun pushDocs (i : int, m : mode, ds : 'a doc list, st : ('a item * broken_req) list) =
    List.foldl (fn (d, acc) => pushDoc (i, m, d, acc)) st (List.rev ds)

  fun groupFits (w : int, col : int, fr : flat_req, sRest : broken_req) : bool =
    if w < col then false
    else
      case fr of
        Never => false
      | Fits fx =>
          let val avail = w - col
          in
            fx <= avail andalso
            (case sRest of
               BrokenTooWide => false
             | NoBreak r => r <= avail - fx
             | BreaksAfter r => r <= avail - fx)
          end

  fun layout (w : int) (d : 'a doc) : 'a piece list =
    let
      fun go (_, [], acc) = List.rev acc
        | go (col, (Close, _) :: rest, acc) = go (col, rest, End :: acc)
        | go (col, (Doc (i, m, Node (fr, _, node)), _) :: rest, acc) =
            case node of
              Empty => go (col, rest, acc)
            | Txt (s, sw) => go (satAddNonNeg (col, sw), rest, Text s :: acc)
            | Sized (s, sw) => go (satAddNonNeg (col, sw), rest, Text s :: acc)
            | Break (s, off) =>
                (case m of
                   Flat =>
                     let val sw = String.size s
                     in go (satAddNonNeg (col, sw), rest, if sw = 0 then acc else Text s :: acc) end
                 | Broken =>
                     let val ind = Int.max (0, satAdd (i, off))
                     in go (ind, rest, Newline ind :: acc) end)
            | Hard =>
                let val ind = Int.max (0, i)
                in go (ind, rest, Newline ind :: acc) end
            | Cat ds => go (col, pushDocs (i, m, ds, rest), acc)
            | Nest (n, x) => go (col, pushDoc (satAdd (i, n), m, x, rest), acc)
            | Align x => go (col, pushDoc (col, m, x, rest), acc)
            | Group x =>
                (case m of
                   Flat => go (col, pushDoc (i, Flat, x, rest), acc)
                 | Broken =>
                     let
                       val m' = if groupFits (w, col, flatOf x, stackBroken rest) then Flat else Broken
                     in
                       go (col, pushDoc (i, m', x, rest), acc)
                     end)
            | Ann (a, x) =>
                let
                  val sRest = stackBroken rest
                  val st1 = (Close, sRest) :: rest
                  val st2 = pushDoc (i, m, x, st1)
                in
                  go (col, st2, Begin a :: acc)
                end
            | Seq ({opening, closing, separator, wOpen, wClose, wSep}, ds) =>
                let
                  val m' =
                    case m of
                      Flat => Flat
                    | Broken =>
                        if groupFits (w, col, fr, stackBroken rest) then Flat else Broken
                  val alignI = col
                  val nestI = satAdd (alignI, wOpen)
                  val openDoc = Node (Fits wOpen, NoBreak wOpen, Txt (opening, wOpen))
                  val closeDoc = Node (Fits wClose, NoBreak wClose, Txt (closing, wClose))
                  val sepDoc = Node (Fits wSep, NoBreak wSep, Txt (separator, wSep))
                  val st1 = pushDoc (alignI, m', closeDoc, rest)
                  fun pushItems ([], _, st) = st
                    | pushItems (x :: xs, isLast, st) =
                        let
                          val st' =
                            if isLast then pushDoc (nestI, m', x, st)
                            else
                              let
                                val stA = pushDoc (nestI, m', spaceDoc, st)
                                val stB = pushDoc (nestI, m', sepDoc, stA)
                              in
                                pushDoc (nestI, m', x, stB)
                              end
                        in
                          pushItems (xs, false, st')
                        end
                  val st2 = pushItems (List.rev ds, true, st1)
                  val st3 = pushDoc (alignI, m', openDoc, st2)
                in
                  go (col, st3, acc)
                end
    in
      go (0, [(Doc (0, Broken, d), brokenOf d)], [])
    end

  fun newlineStr (i : int) : string =
    if i <= 0 then "\n"
    else if i >= CharVector.maxLen then raise Size
    else CharVector.tabulate (i + 1, fn 0 => #"\n" | _ => #" ")

  fun renderWith {width = w, start, finish} d =
    let
      fun go ([], _, acc) = String.concat (List.rev acc)
        | go (Text s :: rest, opened, acc) =
            go (rest, opened, if s = "" then acc else s :: acc)
        | go (Newline i :: rest, opened, acc) =
            go (rest, opened, newlineStr i :: acc)
        | go (Begin a :: rest, opened, acc) =
            let val s = start a
            in go (rest, a :: opened, if s = "" then acc else s :: acc) end
        | go (End :: rest, a :: opened, acc) =
            let val s = finish a
            in go (rest, opened, if s = "" then acc else s :: acc) end
        | go (End :: rest, [], acc) =
            go (rest, [], acc)
    in
      go (layout w d, [], [])
    end

  fun render w d =
    let
      fun go ([], acc) = String.concat (List.rev acc)
        | go (Text s :: rest, acc) =
            go (rest, if s = "" then acc else s :: acc)
        | go (Newline i :: rest, acc) =
            go (rest, newlineStr i :: acc)
        | go (Begin _ :: rest, acc) = go (rest, acc)
        | go (End :: rest, acc) = go (rest, acc)
    in
      go (layout w d, [])
    end

  fun flat d =
    let
      fun pushSeqItems ([], _, _, st) = st
        | pushSeqItems (x :: xs, sepDoc, isLast, st) =
            let
              val st' =
                if isLast then x :: st
                else x :: sepDoc :: spaceDoc :: st
            in
              pushSeqItems (xs, sepDoc, false, st')
            end
      fun go ([], acc) = String.concat (List.rev acc)
        | go (Node (_, _, node) :: rest, acc) =
            case node of
              Empty => go (rest, acc)
            | Txt (s, _) => go (rest, if s = "" then acc else s :: acc)
            | Sized (s, _) => go (rest, if s = "" then acc else s :: acc)
            | Break (s, _) => go (rest, if s = "" then acc else s :: acc)
            | Hard => go (rest, "\n" :: acc)
            | Cat ds => go (List.foldl op :: rest (List.rev ds), acc)
            | Nest (_, x) => go (x :: rest, acc)
            | Align x => go (x :: rest, acc)
            | Group x => go (x :: rest, acc)
            | Ann (_, x) => go (x :: rest, acc)
            | Seq ({opening, closing, separator, wOpen, wClose, wSep}, ds) =>
                let
                  val openDoc = Node (Fits wOpen, NoBreak wOpen, Txt (opening, wOpen))
                  val closeDoc = Node (Fits wClose, NoBreak wClose, Txt (closing, wClose))
                  val sepDoc = Node (Fits wSep, NoBreak wSep, Txt (separator, wSep))
                  val st1 = closeDoc :: rest
                  val st2 = pushSeqItems (List.rev ds, sepDoc, true, st1)
                  val st3 = openDoc :: st2
                in
                  go (st3, acc)
                end
    in
      go ([d], [])
    end
end
