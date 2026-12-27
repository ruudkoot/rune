(* LineEditFn: the line editor over a terminal device; LineEdit is it
   over Device, and a program on another compiler applies it to
   PosixDevice.

   Implements: LINE_EDIT *)
functor LineEditFn (structure Device : DEVICE) :> LINE_EDIT =
struct
  datatype command =
      Insert
    | BeginningOfLine | EndOfLine | ForwardChar | BackwardChar | ForwardWord | BackwardWord
    | PreviousLine | NextLine | PreviousHistory | NextHistory | BeginningOfHistory | EndOfHistory
    | BeginningOfBuffer | EndOfBuffer
    | DeleteChar | DeleteCharOrEnd | BackwardDeleteChar | KillLine | BackwardKillLine
    | KillWord | BackwardKillWord | KillWordBehind | Yank | YankPop
    | TransposeChars | UpcaseWord | DowncaseWord | CapitalizeWord | Undo
    | AcceptOrNewline | Newline | Complete | ReverseSearch | Abort | Cancel | ClearScreen | Suspend
    | Ignore

  datatype keys = Emacs | Vi

  type config = {
    prompt : string, continuation : string,
    isComplete : string -> bool,
    complete : string * int -> {start : int, candidates : string list},
    hint : string -> string option,
    highlight : string -> (int * int * Style.style) list,
    styles : {prompt : Style.style, hint : Style.style, menu : Style.style, search : Style.style,
              control : Style.style, mark : Style.style},
    bindings : (Key.event * command) list,
    escapeTimeout : Time.time,
    policy : Grapheme.policy,
    basic : bool,
    keys : keys}

  type cell = {text : string, style : Style.style}
  type frame = {rows : cell list vector, cursor : int * int}
  datatype outcome = Continue | Accept of string | Cancelled | EndOfInput | Clear | Stop
  datatype result = Line of string | Interrupted | End
  datatype key_result = KeyEvent of Key.event | KeyInterrupted | KeyEnd

  (* ------------------------------------------------------------ keys *)

  fun ctrlKey ch = Key.Char (Char.ord ch, {shift = false, alt = false, ctrl = true})
  fun altKey ch = Key.Char (Char.ord ch, {shift = false, alt = true, ctrl = false})
  fun named n = Key.Named (n, Key.none)
  fun namedWith (n, alt, ctrl) = Key.Named (n, {shift = false, alt = alt, ctrl = ctrl})

  val emacs = [
    (ctrlKey #"a", BeginningOfLine), (named Key.Home, BeginningOfLine),
    (ctrlKey #"e", EndOfLine), (named Key.End, EndOfLine),
    (ctrlKey #"f", ForwardChar), (named Key.Right, ForwardChar),
    (ctrlKey #"b", BackwardChar), (named Key.Left, BackwardChar),
    (altKey #"f", ForwardWord), (namedWith (Key.Right, false, true), ForwardWord), (namedWith (Key.Right, true, false), ForwardWord),
    (altKey #"b", BackwardWord), (namedWith (Key.Left, false, true), BackwardWord), (namedWith (Key.Left, true, false), BackwardWord),
    (named Key.Up, PreviousLine), (named Key.Down, NextLine),
    (ctrlKey #"p", PreviousHistory), (ctrlKey #"n", NextHistory),
    (altKey #"<", BeginningOfHistory), (altKey #">", EndOfHistory),
    (named Key.PageUp, BeginningOfBuffer), (named Key.PageDown, EndOfBuffer),
    (named Key.Delete, DeleteChar), (ctrlKey #"d", DeleteCharOrEnd),
    (named Key.Backspace, BackwardDeleteChar), (namedWith (Key.Backspace, false, true), BackwardDeleteChar),
    (ctrlKey #"k", KillLine), (ctrlKey #"u", BackwardKillLine),
    (altKey #"d", KillWord), (namedWith (Key.Backspace, true, false), BackwardKillWord), (ctrlKey #"w", KillWordBehind),
    (ctrlKey #"y", Yank), (altKey #"y", YankPop),
    (ctrlKey #"t", TransposeChars), (altKey #"u", UpcaseWord), (altKey #"l", DowncaseWord), (altKey #"c", CapitalizeWord),
    (ctrlKey #"_", Undo),
    (named Key.Enter, AcceptOrNewline), (namedWith (Key.Enter, true, false), Newline), (ctrlKey #"j", Newline),
    (named Key.Tab, Complete), (ctrlKey #"r", ReverseSearch),
    (ctrlKey #"g", Abort), (named Key.Escape, Abort), (ctrlKey #"c", Cancel),
    (ctrlKey #"l", ClearScreen), (ctrlKey #"z", Suspend)]

  val defaults : config = {
    prompt = "> ", continuation = "  ",
    isComplete = fn _ => true,
    complete = fn (_, i) => {start = i, candidates = []},
    hint = fn _ => NONE,
    highlight = fn _ => [],
    styles = {prompt = Style.plain, hint = Style.parameters "2", menu = Style.plain, search = Style.parameters "1",
              control = Style.parameters "7", mark = Style.parameters "7"},
    bindings = emacs,
    escapeTimeout = Time.fromMilliseconds 50,
    policy = Grapheme.ByCluster,
    basic = false,
    keys = Emacs}

  fun commandOf (c : config, e) =
    case List.find (fn (k, _) => k = e) (#bindings c) of
      SOME (_, cmd) => cmd
    | NONE =>
        case e of
          Key.Char (ch, {ctrl = false, alt = false, ...}) => if ch >= 32 andalso ch <> 127 then Insert else Ignore
        | Key.Named (n, {shift = true, alt, ctrl}) =>
            (case List.find (fn (k, _) => k = Key.Named (n, {shift = false, alt = alt, ctrl = ctrl})) (#bindings c) of
               SOME (_, cmd) => cmd
             | NONE => Ignore)
        | _ => Ignore

  (* ------------------------------------------------------------ the buffer *)

  (* the lines of the text and the cursor: a line and a byte of it *)
  type buffer = {lines : string vector, row : int, col : int}

  fun textOf ({lines, ...} : buffer) = String.concatWith "\n" (Vector.foldr (op ::) [] lines)

  fun offsetOf ({lines, row, col} : buffer) =
    Vector.foldli (fn (i, l, n) => if i < row then n + size l + 1 else n) 0 lines + col

  fun fromText (t, offset) =
    let
      val offset = Int.max (0, offset)
      val lines = Vector.fromList (String.fields (fn c => c = #"\n") t)
      fun find (i, at) =
        let val l = Vector.sub (lines, i)
        in
          if offset <= at + size l orelse i + 1 >= Vector.length lines then {lines = lines, row = i, col = Int.min (offset - at, size l)}
          else find (i + 1, at + size l + 1)
        end
    in
      find (0, 0)
    end

  fun lineOf ({lines, row, ...} : buffer) = Vector.sub (lines, row)

  fun setLine ({lines, row, ...} : buffer, l, col) = {lines = Vector.update (lines, row, l), row = row, col = col}

  (* the boundaries of clusters in a line *)
  fun nextBoundary (l, i) = if i >= size l then size l else Int.min (size l, Grapheme.next (l, i))
  fun prevBoundary (l, i) =
    let fun go j = let val k = nextBoundary (l, j) in if k >= i orelse k = j then j else go k end
    in if i <= 0 then 0 else go 0 end

  fun isWord c = Char.isAlphaNum c orelse c = #"_" orelse c = #"'" orelse Char.ord c >= 128

  (* the end of the next word of t from i, and the start of the one before *)
  fun wordEnd (t, i) =
    let
      fun skip (j, p) = if j < size t andalso p (String.sub (t, j)) then skip (j + 1, p) else j
    in
      skip (skip (i, not o isWord), isWord)
    end
  fun wordStart (t, i) =
    let
      fun skip (j, p) = if j > 0 andalso p (String.sub (t, j - 1)) then skip (j - 1, p) else j
    in
      skip (skip (i, not o isWord), isWord)
    end
  (* Ctrl-W's word: up to a blank *)
  fun blankStart (t, i) =
    let
      fun skip (j, p) = if j > 0 andalso p (String.sub (t, j - 1)) then skip (j - 1, p) else j
    in
      skip (skip (i, Char.isSpace), not o Char.isSpace)
    end

  fun replaceText (b : buffer, from, to, s) =
    let val t = textOf b
    in fromText (String.substring (t, 0, from) ^ s ^ String.extract (t, to, NONE), from + size s) end

  fun insertText (b : buffer, s) =
    if CharVector.exists (fn c => c = #"\n") s then let val i = offsetOf b in replaceText (b, i, i, s) end
    else
      let val l = lineOf b
      in setLine (b, String.substring (l, 0, #col b) ^ s ^ String.extract (l, #col b, NONE), #col b + size s) end

  (* ------------------------------------------------------------ the state *)

  datatype last = Other | Typed | Killed | Yanked of int | Tabbed

  (* a search of the history: what is sought, the entry the incremental
     search is at, what was there before, whether nothing has it, and the
     entry of the fuzzy menu chosen (~1: none) *)
  type search = {query : string, at : int, original : buffer, failing : bool, pick : int}

  (* Vi's mode: normal or inserting, and in the normal mode a count and a
     command begun (d c y with no motion yet, g, r) *)
  type vi = {normal : bool, count : int, pending : string}
  val inserting : vi = {normal = false, count = 0, pending = ""}

  type state = {buf : buffer, ring : string list, last : last, undo : buffer list,
                history : string vector, place : int, saved : buffer, prefix : string,
                search : search option, menu : string list option, vi : vi}

  fun start (history, t) =
    let val b = fromText (t, size t)
    in
      {buf = b, ring = [], last = Other, undo = [], history = history, place = Vector.length history,
       saved = b, prefix = "", search = NONE, menu = NONE, vi = inserting}
    end

  fun normal (s : state) = #normal (#vi s)

  fun text (s : state) = textOf (#buf s)
  fun cursor (s : state) = offsetOf (#buf s)

  fun withBuf ({ring, last, undo, history, place, saved, prefix, search, menu, vi, ...} : state) b : state =
    {buf = b, ring = ring, last = last, undo = undo, history = history, place = place, saved = saved,
     prefix = prefix, search = search, menu = menu, vi = vi}
  fun withLast ({buf, ring, undo, history, place, saved, prefix, search, menu, vi, ...} : state) l : state =
    {buf = buf, ring = ring, last = l, undo = undo, history = history, place = place, saved = saved,
     prefix = prefix, search = search, menu = menu, vi = vi}
  fun withRing ({buf, last, undo, history, place, saved, prefix, search, menu, vi, ...} : state) r : state =
    {buf = buf, ring = r, last = last, undo = undo, history = history, place = place, saved = saved,
     prefix = prefix, search = search, menu = menu, vi = vi}
  fun withUndo ({buf, ring, last, history, place, saved, prefix, search, menu, vi, ...} : state) u : state =
    {buf = buf, ring = ring, last = last, undo = u, history = history, place = place, saved = saved,
     prefix = prefix, search = search, menu = menu, vi = vi}
  fun withPlace ({buf, ring, last, undo, history, search, menu, vi, ...} : state) (place, saved, prefix) : state =
    {buf = buf, ring = ring, last = last, undo = undo, history = history, place = place, saved = saved,
     prefix = prefix, search = search, menu = menu, vi = vi}
  fun withSearch ({buf, ring, last, undo, history, place, saved, prefix, menu, vi, ...} : state) se : state =
    {buf = buf, ring = ring, last = last, undo = undo, history = history, place = place, saved = saved,
     prefix = prefix, search = se, menu = menu, vi = vi}
  fun withMenu ({buf, ring, last, undo, history, place, saved, prefix, search, vi, ...} : state) m : state =
    {buf = buf, ring = ring, last = last, undo = undo, history = history, place = place, saved = saved,
     prefix = prefix, search = search, menu = m, vi = vi}
  fun withVi ({buf, ring, last, undo, history, place, saved, prefix, search, menu, ...} : state) v : state =
    {buf = buf, ring = ring, last = last, undo = undo, history = history, place = place, saved = saved,
     prefix = prefix, search = search, menu = menu, vi = v}

  (* an edit: what was there pushed to be undone (typing groups until a
     blank), then the new buffer *)
  fun edit (s : state, b, l) =
    let
      val group = (case (#last s, l) of (Typed, Typed) => true | _ => false)
      val undo = if group then #undo s else List.take (#buf s :: #undo s, Int.min (100, 1 + List.length (#undo s)))
    in
      withLast (withUndo (withBuf s b) undo) l
    end

  fun move (s, b) = withLast (withBuf s b) Other

  (* the killed text joined to the last kill when this one follows it *)
  fun kill (s : state, from, to, backward) =
    let
      val t = textOf (#buf s)
      val k = String.substring (t, from, to - from)
      val ring = case (#last s, #ring s) of
                   (Killed, r :: rest) => (if backward then k ^ r else r ^ k) :: rest
                 | (_, ring) => List.take (k :: ring, Int.min (60, 1 + List.length ring))
    in
      if from = to then withLast s Other
      else withLast (withRing (edit (s, replaceText (#buf s, from, to, ""), Other)) ring) Killed
    end

  (* ------------------------------------------------------------ history *)

  fun load (s : state, i) =
    let val e = Vector.sub (#history s, i)
    in withLast (withBuf (withPlace s (i, #saved s, #prefix s)) (fromText (e, size e))) Other end

  fun fresh (s : state) = #place s = Vector.length (#history s)

  (* the entry before or after the place that begins with what was typed
     (Vi's k and j: any entry) *)
  fun previousBy (s : state, byPrefix) =
    let
      val s = if fresh s then withPlace s (#place s, #buf s, if byPrefix then textOf (#buf s) else "") else s
      val now = textOf (#buf s)
      fun go i = if i < 0 then s
                 else let val e = Vector.sub (#history s, i)
                      in if String.isPrefix (#prefix s) e andalso e <> now then load (s, i) else go (i - 1) end
    in
      go (#place s - 1)
    end
  fun previous s = previousBy (s, true)

  fun next (s : state) =
    let
      val n = Vector.length (#history s)
      val now = textOf (#buf s)
      fun go i = if i >= n then
                   if fresh s then s
                   else withLast (withBuf (withPlace s (n, #saved s, "")) (#saved s)) Other
                 else let val e = Vector.sub (#history s, i)
                      in if String.isPrefix (#prefix s) e andalso e <> now then load (s, i) else go (i + 1) end
    in
      go (#place s + 1)
    end

  (* the newest entry from i down that has the query, and where in it *)
  fun searchFrom (s : state, query, i) =
    let
      fun has e =
        let fun at j = if j + size query > size e then NONE
                       else if String.substring (e, j, size query) = query then SOME j else at (j + 1)
        in at 0 end
      fun go i = if i < 0 then NONE
                 else case has (Vector.sub (#history s, i)) of SOME j => SOME (i, j) | NONE => go (i - 1)
    in
      go i
    end

  (* The fuzzy menu of a search (D11): the entries that have the query's
     characters in order, ignoring case, the best first -- a character
     after the one before it, or at a word's start, scores more -- and of
     those that score the same the newest; each entry once, at most
     `menuSize` of them, by their place in the history. *)
  val menuSize = 8
  fun fuzzyScore (query : string, entry : string) : int option =
    let
      val q = Ascii.toLower query
      val e = Ascii.toLower entry
      fun go (qi, ei, prev, score) =
        if qi >= size q then SOME score
        else if ei >= size e then NONE
        else if String.sub (q, qi) = String.sub (e, ei) then
          let
            val adjacent = prev = ei - 1
            val start = ei = 0 orelse not (isWord (String.sub (e, ei - 1)))
          in go (qi + 1, ei + 1, ei, score + 1 + (if adjacent then 3 else 0) + (if start then 2 else 0)) end
        else go (qi, ei + 1, prev, score)
    in
      if q = "" then NONE else go (0, 0, ~2, 0)
    end
  fun fuzzy (history : string vector, query : string) : int list =
    let
      fun gather (i, seen, acc) =
        if i < 0 then acc
        else
          let val e = Vector.sub (history, i)
          in
            if StringSet.member (seen, e) then gather (i - 1, seen, acc)
            else
              let val seen' = StringSet.add (seen, e)
              in
                case fuzzyScore (query, e) of
                  SOME sc => gather (i - 1, seen', (sc, i) :: acc)
                | NONE => gather (i - 1, seen', acc)
              end
          end
      val scored = gather (Vector.length history - 1, StringSet.empty, [])
      val sorted =
        ListSort.sort
          (fn ((s1, i1), (s2, i2)) =>
            case Int.compare (s2, s1) of
              EQUAL => Int.compare (i2, i1)
            | ord => ord)
          scored
    in
      List.map #2 (List.take (sorted, Int.min (menuSize, List.length sorted)))
    end

  (* ------------------------------------------------------------ commands *)

  (* a paste's line ends, CR LF and CR, as newlines *)
  fun normalise t =
    let
      fun go (#"\r" :: #"\n" :: rest, acc) = go (rest, #"\n" :: acc)
        | go (#"\r" :: rest, acc) = go (rest, #"\n" :: acc)
        | go (c :: rest, acc) = go (rest, c :: acc)
        | go ([], acc) = String.implode (rev acc)
    in
      go (String.explode t, [])
    end

  fun commonPrefix [] = ""
    | commonPrefix (x :: xs) =
        let
          fun two (a, b) =
            let fun go i = if i < size a andalso i < size b andalso String.sub (a, i) = String.sub (b, i) then go (i + 1) else i
            in String.substring (a, 0, go 0) end
          val p = foldl two x xs
          fun valid p = if Utf8.isValid p then p else valid (String.substring (p, 0, size p - 1))
        in
          valid p
        end

  fun caseWord (s : state, f) =
    let
      val t = textOf (#buf s)
      val i = offsetOf (#buf s)
      val j = wordEnd (t, i)
      val w = f (String.substring (t, i, j - i))
    in
      edit (s, replaceText (#buf s, i, j, w), Other)
    end

  fun capitalize w =
    let
      fun go (_, []) = []
        | go (seen, c :: rest) =
            if isWord c then (if seen then Char.toLower c else Char.toUpper c) :: go (true, rest)
            else c :: go (seen, rest)
    in
      String.implode (go (false, String.explode w))
    end

  fun command (c : config, s : state, cmd, e) : state * outcome =
    let
      val b = #buf s
      val l = lineOf b
      val t = textOf b
      val i = offsetOf b
      val lastRow = Vector.length (#lines b) - 1
      val atEnd = #row b = lastRow andalso #col b = size l
      fun cont s = (s, Continue)
      fun hinted () = case #hint c t of SOME h => if atEnd andalso h <> "" then SOME h else NONE | NONE => NONE
      fun column (line, col) = Grapheme.width (#policy c) (String.substring (line, 0, col))
      fun atColumn (line, w) =
        let
          fun go (j, accW) =
            let val k = nextBoundary (line, j)
            in
              if k = j then j
              else
                let val cw = Grapheme.width (#policy c) (String.substring (line, j, k - j))
                in if accW + cw > w then j else go (k, accW + cw) end
            end
        in go (0, 0) end
      fun toRow r = move (s, {lines = #lines b, row = r, col = atColumn (Vector.sub (#lines b, r), column (l, #col b))})
    in
      case cmd of
        Insert =>
          (case e of
             Key.Char (ch, _) =>
               let val str = Utf8.encode ch handle Chr => ""
               in cont (edit (s, insertText (b, str), if CharVector.all (fn x => isWord x) str then Typed else Other)) end
           | _ => cont s)
      | BeginningOfLine => cont (move (s, setLine (b, l, 0)))
      | EndOfLine =>
          (case hinted () of
             SOME h => cont (edit (s, insertText (b, h), Other))
           | NONE => cont (move (s, setLine (b, l, size l))))
      | ForwardChar =>
          (case hinted () of
             SOME h => cont (edit (s, insertText (b, h), Other))
           | NONE =>
               if #col b < size l then cont (move (s, setLine (b, l, nextBoundary (l, #col b))))
               else if #row b < lastRow then cont (move (s, {lines = #lines b, row = #row b + 1, col = 0}))
               else cont s)
      | BackwardChar =>
          if #col b > 0 then cont (move (s, setLine (b, l, prevBoundary (l, #col b))))
          else if #row b > 0 then
            let val r = #row b - 1 in cont (move (s, {lines = #lines b, row = r, col = size (Vector.sub (#lines b, r))})) end
          else cont s
      | ForwardWord => cont (move (s, fromText (t, wordEnd (t, i))))
      | BackwardWord => cont (move (s, fromText (t, wordStart (t, i))))
      | PreviousLine => if #row b > 0 then cont (toRow (#row b - 1)) else cont (previous s)
      | NextLine => if #row b < lastRow then cont (toRow (#row b + 1)) else cont (next s)
      | PreviousHistory => cont (previous s)
      | NextHistory => cont (next s)
      | BeginningOfHistory =>
          if Vector.length (#history s) = 0 then cont s
          else
            let val s = if fresh s then withPlace s (#place s, b, "") else withPlace s (#place s, #saved s, "")
            in cont (load (s, 0)) end
      | EndOfHistory =>
          if fresh s then cont s
          else cont (withLast (withBuf (withPlace s (Vector.length (#history s), #saved s, "")) (#saved s)) Other)
      | BeginningOfBuffer => cont (move (s, fromText (t, 0)))
      | EndOfBuffer => cont (move (s, fromText (t, size t)))
      | DeleteChar =>
          if i >= size t then cont s
          else
            let val j = if #col b < size l then i + (nextBoundary (l, #col b) - #col b) else i + 1
            in cont (edit (s, replaceText (b, i, j, ""), Other)) end
      | DeleteCharOrEnd => if t = "" then (s, EndOfInput) else command (c, s, DeleteChar, e)
      | BackwardDeleteChar =>
          if i = 0 then cont s
          else
            let val j = if #col b > 0 then i - (#col b - prevBoundary (l, #col b)) else i - 1
            in cont (edit (s, replaceText (b, j, i, ""), Other)) end
      | KillLine =>
          if #col b = size l then (if #row b < lastRow then cont (kill (s, i, i + 1, false)) else cont s)
          else cont (kill (s, i, i + (size l - #col b), false))
      | BackwardKillLine => cont (kill (s, i - #col b, i, true))
      | KillWord => cont (kill (s, i, wordEnd (t, i), false))
      | BackwardKillWord => cont (kill (s, wordStart (t, i), i, true))
      | KillWordBehind => cont (kill (s, blankStart (t, i), i, true))
      | Yank =>
          (case #ring s of
             [] => cont s
           | k :: _ => cont (edit (s, insertText (b, k), Yanked (size k))))
      | YankPop =>
          (case (#last s, #ring s) of
             (Yanked n, k :: rest) =>
               let
                 val ring = rest @ [k]
                 val y = hd ring
               in
                 cont (withLast (withRing (withBuf s (replaceText (b, i - n, i, y))) ring) (Yanked (size y)))
               end
           | _ => cont s)
      | TransposeChars =>
          if #col b = 0 orelse size l < 2 then cont s
          else
            let
              val at = if #col b = size l then prevBoundary (l, #col b) else #col b
            in
              if at = 0 then cont s
              else
                let
                  val p = prevBoundary (l, at)
                  val q = nextBoundary (l, at)
                  val swapped = String.substring (l, 0, p) ^ String.substring (l, at, q - at) ^ String.substring (l, p, at - p)
                                ^ String.extract (l, q, NONE)
                in
                  cont (edit (s, setLine (b, swapped, q), Other))
                end
            end
      | UpcaseWord => cont (caseWord (s, Ascii.toUpper))
      | DowncaseWord => cont (caseWord (s, Ascii.toLower))
      | CapitalizeWord => cont (caseWord (s, capitalize))
      | Undo =>
          (case #undo s of
             [] => cont s
           | u :: rest => cont (withLast (withUndo (withBuf s u) rest) Other))
      | AcceptOrNewline =>
          if #isComplete c t then (s, Accept t) else command (c, s, Newline, e)
      | Newline =>
          let
            fun indent j = if j < size l andalso (String.sub (l, j) = #" " orelse String.sub (l, j) = #"\t") then indent (j + 1) else j
          in
            cont (edit (s, insertText (b, "\n" ^ String.substring (l, 0, indent 0)), Other))
          end
      | Complete =>
          let
            val {start = st, candidates} = #complete c (t, i)
            val st = Int.max (0, Int.min (st, i))
            val typed = i - st
          in
            case candidates of
              [] => cont (withLast s Other)
            | [one] => cont (edit (s, replaceText (b, st, i, one), Other))
            | many =>
                let val p = commonPrefix many
                in
                  if size p > typed then cont (withLast (edit (s, replaceText (b, st, i, p), Other)) Tabbed)
                  else if #last s = Tabbed then cont (withMenu (withLast s Other) (SOME many))
                  else cont (withLast s Tabbed)
                end
          end
      | ReverseSearch =>
          cont (withSearch (withLast s Other) (SOME {query = "", at = Vector.length (#history s), original = b, failing = false, pick = ~1}))
      | Abort => cont (withMenu (withSearch (withLast s Other) NONE) NONE)
      | Cancel => (s, Cancelled)
      | ClearScreen => (s, Clear)
      | Suspend => (s, Stop)
      | Ignore => cont s
    end

  (* a key while searching: the query grows or shrinks and the match is
     sought again; Ctrl-R seeks an older one; Enter accepts the match, and
     Ctrl-G or Escape gives back what was there; any other key ends the
     search, keeping the match, and does what it does *)
  fun searching (c : config, s : state, se : search, e) =
    let
      val {query, at, original, pick, ...} = se
      (* the fuzzy menu's entry n chosen, the line its text *)
      fun choose n =
        case List.drop (fuzzy (#history s, query), n) handle Subscript => [] of
          k :: _ =>
            let
              val entry = Vector.sub (#history s, k)
              val s = withPlace (withSearch s (SOME {query = query, at = at, original = original, failing = false, pick = n}))
                                (k, original, "")
            in (withBuf s (fromText (entry, size entry)), Continue) end
        | [] => (s, Continue)
      fun seek (q, from) =
        case searchFrom (s, q, from) of
          SOME (k, j) =>
            let
              val entry = Vector.sub (#history s, k)
              val s = withPlace (withSearch s (SOME {query = q, at = k, original = original, failing = false, pick = ~1}))
                                (k, original, "")
            in
              (withBuf s (fromText (entry, j)), Continue)
            end
        | NONE => (withSearch s (SOME {query = q, at = at, original = original,
                                       failing = q <> "" andalso null (fuzzy (#history s, q)), pick = ~1}), Continue)
      val cmd = commandOf (c, e)
    in
      case (cmd, e) of
        (Insert, Key.Char (ch, _)) => seek (query ^ (Utf8.encode ch handle Chr => ""),
                                            if at < Vector.length (#history s) then at else at - 1)
      | (ReverseSearch, _) => seek (query, at - 1)
      | (NextLine, _) => choose (pick + 1)
      | (PreviousLine, _) => if pick > 0 then choose (pick - 1) else seek (query, Vector.length (#history s) - 1)
      | (BackwardDeleteChar, _) =>
          let val q = if query = "" then "" else String.substring (query, 0, prevBoundary (query, size query))
          in seek (q, Vector.length (#history s) - 1) end
      | (AcceptOrNewline, _) => let val s = withSearch s NONE in (s, Accept (text s)) end
      | (Abort, _) => (withPlace (withBuf (withSearch s NONE) original) (Vector.length (#history s), original, ""), Continue)
      | _ => command (c, withSearch s NONE, cmd, e)
    end

  (* ------------------------------------------------------------ Vi *)

  (* the classes of Vi's words: blank, word, other *)
  fun viClass ch = if Char.isSpace ch then 0 else if isWord ch then 1 else 2

  (* the line of t that i is in: where it begins, where it ends (its newline or the end) *)
  fun lineStart (t, i) = if i > 0 andalso String.sub (t, i - 1) <> #"\n" then lineStart (t, i - 1) else i
  fun lineEnd (t, i) = if i < size t andalso String.sub (t, i) <> #"\n" then lineEnd (t, i + 1) else i
  fun firstNonBlank (t, i) =
    let fun go j = if j < size t andalso (String.sub (t, j) = #" " orelse String.sub (t, j) = #"\t") then go (j + 1) else j
    in go (lineStart (t, i)) end

  fun nextClusterOnLine (t, j) =
    let val le = lineEnd (t, j)
    in if j >= le then le else Int.min (le, Grapheme.next (t, j)) end

  fun prevClusterOnLine (t, j) =
    let
      val ls = lineStart (t, j)
    in
      if j <= ls then ls
      else
        let val line = String.substring (t, ls, lineEnd (t, j) - ls)
        in ls + prevBoundary (line, j - ls) end
    end

  (* w: the start of the next word; e: the last character of this or the
     next; b: the start of this or the last; across lines *)
  fun viNextWord (t, i) =
    let
      val n = size t
      fun skip (j, k) = if j < n andalso viClass (String.sub (t, j)) = k then skip (j + 1, k) else j
      val j = if i < n andalso viClass (String.sub (t, i)) <> 0 then skip (i, viClass (String.sub (t, i))) else i
    in skip (j, 0) end
  fun viWordEnd (t, i) =
    let
      val n = size t
      fun blanks j = if j < n andalso viClass (String.sub (t, j)) = 0 then blanks (j + 1) else j
      val afterCur = if i < n then nextClusterOnLine (t, i) else n
      val j0 = if afterCur = i andalso i < n then i + 1 else afterCur
      val j = blanks j0
      fun run (j, k) = if j + 1 < n andalso viClass (String.sub (t, j + 1)) = k then run (j + 1, k) else j
    in
      if j >= n then prevClusterOnLine (t, n)
      else prevClusterOnLine (t, run (j, viClass (String.sub (t, j))) + 1)
    end
  fun viWordBack (t, i) =
    let
      fun blanks j = if j > 0 andalso viClass (String.sub (t, j - 1)) = 0 then blanks (j - 1) else j
      val j = blanks i
      fun run (j, k) = if j > 0 andalso viClass (String.sub (t, j - 1)) = k then run (j - 1, k) else j
    in if j = 0 then 0 else run (j - 1, viClass (String.sub (t, j - 1))) end

  (* the normal mode's cursor is on a character: not after a line's last *)
  fun onChar (s : state) =
    let val b = #buf s val l = lineOf b
    in if #col b > 0 andalso #col b >= size l then withBuf s (setLine (b, l, prevBoundary (l, size l))) else s end

  val maxViCount = 100000

  fun viNormal (c : config, s : state, e) : state * outcome =
    let
      val vi = #vi s
      val b = #buf s
      val t = textOf b
      val i = offsetOf b
      val n = if #count vi = 0 then 1 else #count vi
      fun normalVi (s : state) = withVi s {normal = true, count = 0, pending = ""}
      fun done s = (onChar (normalVi s), Continue)
      fun insert (s, at) = (withVi (move (s, fromText (textOf (#buf s), at))) inserting, Continue)
      fun repeat f =
        let
          fun go (0, x) = x
            | go (k, x) =
                let val x' = f x
                in if x' = x then x else go (k - 1, x') end
        in go (n, i) end
      fun next1 j = nextClusterOnLine (t, j)
      fun prev1 j = prevClusterOnLine (t, j)
      (* a motion's target from the cursor, as many times as the count *)
      fun motion ch =
        case ch of
          #"h" => SOME (repeat prev1)
        | #"l" => SOME (repeat next1)
        | #"w" => SOME (repeat (fn j => viNextWord (t, j)))
        | #"b" => SOME (repeat (fn j => viWordBack (t, j)))
        | #"e" => SOME (repeat (fn j => viWordEnd (t, j)))
        | #"0" => SOME (lineStart (t, i))
        | #"^" => SOME (firstNonBlank (t, i))
        | #"$" => SOME (lineEnd (t, i))
        | _ => NONE
      (* the bytes an operator with the motion covers *)
      fun range (ch, j) =
        case ch of
          #"e" => (Int.min (i, j), next1 (Int.max (i, j)))
        | #"w" => (i, Int.min (j, lineEnd (t, i)))
        | _ => (Int.min (i, j), Int.max (i, j))
      (* a whole line: with its newline where another follows, else the one before *)
      fun lineRange () =
        let val ls = lineStart (t, i) val le = lineEnd (t, i)
        in if le < size t then (ls, le + 1) else if ls > 0 then (ls - 1, le) else (ls, le) end
      (* the ring takes a whole line with its newline, which p puts as a line *)
      fun theLine () = String.substring (t, lineStart (t, i), lineEnd (t, i) - lineStart (t, i)) ^ "\n"
      fun ring (s : state, k) = withRing s (List.take (k :: #ring s, Int.min (60, 1 + List.length (#ring s))))
      fun yank (from, to) = ring (s, String.substring (t, from, to - from))
      fun operate (opr, from, to) =
        case opr of
          "d" => done (kill (s, from, to, false))
        | "c" => insert (kill (s, from, to, false), from)
        | _ => done (move (yank (from, to), fromText (t, from)))
      (* an edit, and the cursor at a byte of what it made *)
      fun editAt (s, b', at) = let val s = edit (s, b', Other) in move (s, fromText (textOf (#buf s), at)) end
      fun pend p = (withVi s {normal = true, count = #count vi, pending = p}, Continue)
      fun cmd command' = let val (s', out) = command (c, normalVi s, command', e) in (onChar s', out) end
    in
      case e of
        Key.Char (ch32, {ctrl = false, alt = false, ...}) =>
          let val ch = if ch32 < 128 then Char.chr ch32 else #"\000"
          in
            case (#pending vi, ch) of
              ("r", _) =>
                if i < size t andalso String.sub (t, i) <> #"\n" then
                  done (editAt (s, replaceText (b, i, next1 i, Utf8.encode ch32 handle Chr => ""), i))
                else done s
            | ("g", #"g") => done (move (s, fromText (t, 0)))
            | ("g", _) => done s
            | (opr, _) =>
                (* a digit is a count, but 0 first, which is a motion *)
                if Char.isDigit ch andalso (ch <> #"0" orelse #count vi > 0) then
                  let
                    val nextCount =
                      if #count vi >= maxViCount then maxViCount
                      else Int.min (maxViCount, 10 * #count vi + (ch32 - 48))
                  in
                    (withVi s {normal = true, count = nextCount, pending = opr}, Continue)
                  end
                else if opr <> "" then
                  if String.str ch = opr then
                    let val (from, to) = lineRange ()
                    in
                      case opr of
                        "c" =>
                          let val ls = lineStart (t, i) val le = lineEnd (t, i)
                          in insert (ring (edit (s, replaceText (b, ls, le, ""), Other), theLine ()), ls) end
                      | "d" =>
                          let val s' = ring (edit (s, replaceText (b, from, to, ""), Other), theLine ())
                          in done (move (s', fromText (textOf (#buf s'), firstNonBlank (textOf (#buf s'), Int.min (from, size (textOf (#buf s'))))))) end
                      | _ => done (ring (s, theLine ()))
                    end
                  else if opr = "c" andalso ch = #"w" andalso i < size t andalso viClass (String.sub (t, i)) <> 0 then
                    (* cw on a word changes to the end of the word it is in
                       (of the count's words) *)
                    let
                      fun runEnd j =
                        let val k = viClass (String.sub (t, j))
                            fun go j = if j + 1 < size t andalso viClass (String.sub (t, j + 1)) = k then go (j + 1) else j
                        in prevClusterOnLine (t, go j + 1) end
                      fun words (0, j) = j
                        | words (m, j) =
                            let val j' = viWordEnd (t, j)
                            in if j' = j then j else words (m - 1, j') end
                      val last = words (n - 1, runEnd i)
                    in operate (opr, i, next1 last) end
                  else
                    (case motion ch of
                       SOME j => let val (from, to) = range (ch, j) in operate (opr, from, to) end
                     | NONE => done s)
                else
                  case motion ch of
                    SOME j => done (move (s, fromText (t, j)))
                  | NONE =>
                      case ch of
                        #"i" => insert (s, i)
                      | #"a" => insert (s, next1 i)
                      | #"I" => insert (s, firstNonBlank (t, i))
                      | #"A" => insert (s, lineEnd (t, i))
                      | #"o" => let val le = lineEnd (t, i) in insert (edit (s, replaceText (b, le, le, "\n"), Other), le + 1) end
                      | #"O" => let val ls = lineStart (t, i) in insert (edit (s, replaceText (b, ls, ls, "\n"), Other), ls) end
                      | #"x" => done (kill (s, i, repeat next1, false))
                      | #"X" => done (kill (s, repeat prev1, i, false))
                      | #"D" => done (kill (s, i, lineEnd (t, i), false))
                      | #"C" => insert (kill (s, i, lineEnd (t, i), false), i)
                      | #"s" => insert (kill (s, i, repeat next1, false), i)
                      | #"S" => let val ls = lineStart (t, i) in insert (kill (s, ls, lineEnd (t, i), false), ls) end
                      | #"d" => pend "d"
                      | #"c" => pend "c"
                      | #"y" => pend "y"
                      | #"g" => pend "g"
                      | #"r" => pend "r"
                      | #"~" =>
                          if i < size t andalso String.sub (t, i) <> #"\n" then
                            let
                              val x = String.sub (t, i)
                            in
                              if Char.ord x < 128 then
                                let val y = if Char.isUpper x then Char.toLower x else Char.toUpper x
                                in done (editAt (s, replaceText (b, i, i + 1, String.str y), next1 i)) end
                              else done (move (s, fromText (t, next1 i)))
                            end
                          else done s
                      (* p after the cursor, P before it; a line after or
                         before the line; the cursor on the last character
                         put, or a line's first *)
                      | #"p" =>
                          (case #ring s of
                             [] => done s
                           | k :: _ =>
                               if k = "" then done s
                               else if String.isSuffix "\n" k then
                                 let val le = lineEnd (t, i)
                                 in
                                   if le < size t then done (editAt (s, replaceText (b, le + 1, le + 1, k), le + 1))
                                   else done (editAt (s, replaceText (b, le, le, "\n" ^ String.substring (k, 0, size k - 1)), le + 1))
                                 end
                               else
                                 let val at = next1 i
                                 in done (editAt (s, replaceText (b, at, at, k), at + prevBoundary (k, size k))) end)
                      | #"P" =>
                          (case #ring s of
                             [] => done s
                           | k :: _ =>
                               if k = "" then done s
                               else if String.isSuffix "\n" k then
                                 let val ls = lineStart (t, i) in done (editAt (s, replaceText (b, ls, ls, k), ls)) end
                               else done (editAt (s, replaceText (b, i, i, k), i + prevBoundary (k, size k))))
                      | #"u" => cmd Undo
                      | #"j" =>
                          if #row b < Vector.length (#lines b) - 1 then cmd NextLine else done (next s)
                      | #"k" =>
                          if #row b > 0 then cmd PreviousLine else done (previousBy (s, false))
                      | #"G" => done (move (s, fromText (t, lineStart (t, size t))))
                      | _ => done s
          end
      | Key.Named (Key.Escape, _) => done s
      | Key.Paste p => insert (edit (s, insertText (b, normalise p), Other), i + size (normalise p))
      | _ => cmd (commandOf (c, e))
    end

  fun step (c : config, s : state, e) =
    let val s = case e of Key.Named (Key.Tab, _) => s | _ => withMenu s NONE
    in
      case (#search s, e) of
        (SOME se, _) => searching (c, s, se, e)
      | (NONE, _) =>
          if #keys c = Vi andalso #normal (#vi s) then viNormal (c, s, e)
          else
            case e of
              Key.Paste p => (edit (s, insertText (#buf s, normalise p), Other), Continue)
            | Key.Named (Key.Escape, {ctrl = false, alt = false, shift = false}) =>
                if #keys c = Vi then
                  (* Vi's normal mode, the cursor on the character before *)
                  let val b = #buf s val l = lineOf b
                  in (onChar (withVi (move (s, setLine (b, l, prevBoundary (l, #col b)))) {normal = true, count = 0, pending = ""}),
                      Continue)
                  end
                else command (c, s, commandOf (c, e), e)
            | _ => command (c, s, commandOf (c, e), e)
    end

  (* ------------------------------------------------------------ layout *)

  fun cellsOf (policy, t, style, control) =
    List.concat (map (fn cl =>
      let val b = Char.ord (String.sub (cl, 0))
      in
        if b < 32 orelse b = 127 then
          [{text = "^", style = control}, {text = String.str (Char.chr (if b = 127 then 63 else b + 64)), style = control}]
        else
          let val w = Grapheme.width policy cl
          in
            if w <= 1 then [{text = cl, style = style}]
            else {text = cl, style = style} :: List.tabulate (w - 1, fn _ => {text = "", style = style})
          end
      end) (Grapheme.clusters t))

  (* spans by where they begin, those that begin together in their order *)
  fun sortSpans xs =
    ListSort.sort (fn ((a, _, _), (b, _, _)) => Int.compare (a, b)) xs

  fun trimRow cells =
    let
      fun drop [] = []
        | drop (x :: rest) = if x = {text = " ", style = Style.plain} then drop rest else x :: rest
    in
      rev (drop (rev cells))
    end

  (* A row being built: the rows finished, the cells of the one begun
     (last first) and its column. *)
  type builder = {rows : cell list list ref, cur : cell list ref, col : int ref, columns : int, policy : Grapheme.policy}

  fun builder (columns, policy) : builder = {rows = ref [], cur = ref [], col = ref 0, columns = columns, policy = policy}

  fun finish (b : builder) = (#rows b := rev (!(#cur b)) :: !(#rows b); #cur b := []; #col b := 0)

  fun emit (b : builder) (cell : cell, w) =
    if w = 0 then
      (case !(#cur b) of
         (p : cell) :: rest => #cur b := {text = #text p ^ #text cell, style = #style p} :: rest
       | [] => (#cur b := [cell]; #col b := 1))
    else ((if !(#col b) + w > #columns b then finish b else ()); #cur b := cell :: !(#cur b); #col b := !(#col b) + 1)

  fun emitCells (b : builder) cells =
    let
      fun width (x : cell) = if Grapheme.width (#policy b) (#text x) = 0 andalso #text x <> " " then 0 else 1
      fun takeConts ((y : cell) :: ys, acc) =
            if #text y = "" then takeConts (ys, y :: acc) else (List.rev acc, y :: ys)
        | takeConts ([], acc) = (List.rev acc, [])
      fun pushCell cell =
        (if !(#col b) >= #columns b then finish b else ();
         #cur b := cell :: !(#cur b);
         #col b := !(#col b) + 1)
      fun go [] = ()
        | go ((x : cell) :: rest) =
            if #text x <> "" then
              let val (conts, after) = takeConts (rest, [])
              in
                if null conts then (emit b (x, width x); go after)
                else
                  let val w = 1 + List.length conts
                  in
                    if !(#col b) > 0 andalso !(#col b) + w > #columns b then finish b else ();
                    pushCell x;
                    List.app pushCell conts;
                    go after
                  end
              end
            else (emit b (x, 1); go rest)
    in
      go cells
    end

  (* The rows of one line of the input: its prompt, its text in the styles
     of its spans (offsets in the line), wrapped at the width, and the hint
     after it when there is one; and where the cursor is in them, when it
     is in this line at byte cursorCol. A line that fills its last row has
     a row of its own after it, where the cursor after it is. *)
  fun lineRows (c : config, columns, prompt, l, spans, cursorCol, hint) =
    let
      val styles = #styles c
      val policy = #policy c
      val b = builder (columns, policy)
      val cursorAt = ref NONE
      fun mark w =
        cursorAt := SOME (if !(#col b) >= columns orelse (w > 0 andalso !(#col b) + w > columns)
                          then (List.length (!(#rows b)) + 1, 0)
                          else (List.length (!(#rows b)), !(#col b)))
      (* the style at p, which only grows: the spans that have begun by p,
         the one that began last winning *)
      val waiting = ref (sortSpans spans)
      val active = ref [] : (int * int * Style.style) list ref
      fun styleAt p =
        let
          fun take () =
            case !waiting of
              (sp as (a, _, _)) :: rest => if a <= p then (active := sp :: !active; waiting := rest; take ()) else ()
            | [] => ()
        in
          take ();
          active := List.filter (fn (_, z, _) => z > p) (!active);
          case !active of (_, _, st) :: _ => st | [] => Style.plain
        end
      fun go j =
        if j >= size l then (if cursorCol = SOME j then mark 0 else ())
        else
          let
            val n = nextBoundary (l, j)
            val cl = String.substring (l, j, n - j)
            val first = Char.ord (String.sub (cl, 0))
            val w = if cl = "\t" then 1 else if first < 32 orelse first = 127 then 2 else Grapheme.width policy cl
            val () = if cursorCol = SOME j then mark w else ()
          in
            if cl = "\t" then
              let fun pad () = (emit b ({text = " ", style = styleAt j}, 1);
                                if !(#col b) mod 8 <> 0 andalso !(#col b) < columns then pad () else ())
              in pad () end
            else emitCells b (cellsOf (policy, cl, styleAt j, #control styles));
            go n
          end
    in
      emitCells b (cellsOf (policy, prompt, #prompt styles, #control styles));
      go 0;
      (case hint of SOME h => emitCells b (cellsOf (policy, h, #hint styles, #control styles)) | NONE => ());
      if !(#col b) >= columns then finish b else ();
      finish b;
      (rev (!(#rows b)), !cursorAt)
    end

  (* The rows of the lines of the last layout, by line, and what they were
     laid out with: a line whose text, prompt, spans and hint have not changed
     is not laid out again (most keys change one line of the input). *)
  val laidOut : {context : (int * string * string * Style.style * Style.style * Style.style * Grapheme.policy),
                 lines : (string * string * (int * int * Style.style) list * string option * cell list list) vector} option ref = ref NONE

  fun layoutWith (c : config, s : state, columns, extras) : frame =
    let
      val b = #buf s
      val policy = #policy c
      val styles = #styles c
      val lines = #lines b
      val n = Vector.length lines
      val t = textOf b
      val spans = sortSpans (#highlight c t)
      val lastLine = n - 1
      val atEnd = #row b = lastLine andalso #col b = size (Vector.sub (lines, lastLine))
      val hint = if extras andalso atEnd andalso not (isSome (#search s)) then #hint c t else NONE
      (* the spans of each line, relative to it *)
      val starts = Vector.fromList (rev (#2 (Vector.foldl (fn (l, (at, acc)) => (at + size l + 1, at :: acc)) (0, []) lines)))
      val perLine = Array.array (n, []) : (int * int * Style.style) list array
      (* the spans come by where they begin, so the line of each is found
         from the line of the one before *)
      val () =
        let
          fun place (_, []) = ()
            | place (k, (a, z, st) :: rest) =
                let
                  fun line j = if j + 1 < n andalso Vector.sub (starts, j + 1) <= a then line (j + 1) else j
                  val k = line k
                  fun put j =
                    if j >= n orelse Vector.sub (starts, j) >= z then ()
                    else
                      let val at = Vector.sub (starts, j)
                      in Array.update (perLine, j, (Int.max (a - at, 0), z - at, st) :: Array.sub (perLine, j)); put (j + 1) end
                in
                  put k; place (k, rest)
                end
        in
          place (0, spans);
          Array.modify rev perLine
        end
      val context = (columns, #prompt c, #continuation c, #prompt styles, #control styles, #hint styles, policy)
      val previous = case !laidOut of SOME {context = c', lines = ls} => if c' = context then ls else Vector.fromList [] | NONE => Vector.fromList []
      val shift = n - Vector.length previous
      (* a line's rows from the last layout: at the same place, or where it
         was before lines were added or taken away above it; with the same
         prompt and hint, since the first line has its own prompt and a hint
         disappears once the cursor leaves the end *)
      fun cached (k, prompt, l, sp, h) =
        let
          fun at i = if i >= 0 andalso i < Vector.length previous then
                       let val (p', l', sp', h', rows) = Vector.sub (previous, i)
                       in if l' = l andalso p' = prompt andalso sp' = sp andalso h' = h then SOME rows else NONE end
                     else NONE
        in
          case at k of SOME r => SOME r | NONE => if shift <> 0 then at (k - shift) else NONE
        end
      val cursorRow = ref 0
      val cursorCol = ref 0
      val count = ref 0
      val built =
        Vector.tabulate (n, fn k =>
          let
            val l = Vector.sub (lines, k)
            val sp = Array.sub (perLine, k)
            val prompt = if k = 0 then #prompt c else #continuation c
            val here = if k = #row b then SOME (#col b) else NONE
            val h = if k = lastLine then hint else NONE
            val rows =
              case (here, h, cached (k, prompt, l, sp, h)) of
                (NONE, NONE, SOME rows) => rows
              | _ =>
                  let val (rows, at) = lineRows (c, columns, prompt, l, sp, here, h)
                  in
                    (case at of SOME (r, col) => (cursorRow := !count + r; cursorCol := col) | NONE => ());
                    rows
                  end
          in
            count := !count + List.length rows;
            (prompt, l, sp, h, rows)
          end)
      val () = laidOut := SOME {context = context, lines = built}
      val bodyRows = Vector.foldr (fn ((_, _, _, _, rows), acc) => rows @ acc) [] built
      (* the cursor after a full row is at the start of the next *)
      val bodyRows = if !cursorRow >= List.length bodyRows then bodyRows @ [[]] else bodyRows
      val extra = builder (columns, policy)
      fun truncateWidth (s : string, maxW : int) : string =
        if maxW <= 0 then ""
        else
          let
            val len = size s
            fun go (j, accW) =
              if j >= len then s
              else
                let
                  val k = nextBoundary (s, j)
                  val cl = String.substring (s, j, k - j)
                  val b0 = Char.ord (String.sub (cl, 0))
                  val w = if b0 < 32 orelse b0 = 127 then 2 else Grapheme.width policy cl
                in
                  if accW + w > maxW then String.substring (s, 0, j)
                  else go (k, accW + w)
                end
          in
            go (0, 0)
          end
      val () =
        if not extras then ()
        else
          case (#search s, #menu s) of
            (SOME {query, failing, pick, ...}, _) =>
              (emitCells extra (cellsOf (policy, (if failing then "(failing reverse-i-search)`" else "(reverse-i-search)`")
                                                 ^ query ^ "'", #search styles, #control styles));
               finish extra;
               (* the fuzzy menu: each entry's first line, the chosen one marked *)
               List.foldl (fn (k, n) =>
                             let
                               val entry = Vector.sub (#history s, k)
                               val first = case String.fields (fn ch => ch = #"\n") entry of l :: _ => l | [] => ""
                               val first = truncateWidth (first, Int.max (0, columns - 2))
                             in
                               emitCells extra (cellsOf (policy, (if n = pick then "> " else "  ") ^ first,
                                                         if n = pick then #search styles else #menu styles, #control styles));
                               finish extra;
                               n + 1
                             end)
                          0 (fuzzy (#history s, query));
               ())
          | (NONE, SOME cands) =>
              let
                val w = foldl (fn (x, m) => Int.max (Grapheme.width policy x, m)) 0 cands + 2
                val per = Int.max (1, columns div w)
                val shown = List.take (cands, Int.min (List.length cands, per * 8))
                fun put [] = ()
                  | put xs =
                      let
                        val now = List.take (xs, Int.min (per, List.length xs))
                        val rest = List.drop (xs, List.length now)
                      in
                        List.app (fn x => (emitCells extra (cellsOf (policy, x, #menu styles, #control styles));
                                           List.app (fn _ => emit extra ({text = " ", style = Style.plain}, 1))
                                                    (List.tabulate (Int.max (0, w - Grapheme.width policy x), fn _ => ()))))
                                 now;
                        finish extra;
                        put rest
                      end
              in
                put shown;
                if List.length cands > List.length shown then
                  (emitCells extra (cellsOf (policy, "(" ^ Int.toString (List.length cands - List.length shown) ^ " more)",
                                             #menu styles, #control styles));
                   finish extra)
                else ()
              end
          | (NONE, NONE) => ()
    in
      {rows = Vector.fromList (map trimRow (bodyRows @ rev (!(#rows extra)))), cursor = (!cursorRow, !cursorCol)}
    end

  fun layout (c, s, columns) = layoutWith (c, s, Int.max (columns, 2), true)

  (* ------------------------------------------------------------ drawing *)

  fun diff {old : frame option, new : frame, columns, drawn} =
    let
      val out = ref [] : string list ref
      fun put s = out := s :: !out
      val oldRows = case old of SOME f => #rows f | NONE => Vector.fromList []
      val cur = ref (case old of SOME f => #1 (#cursor f) | NONE => 0)
      val drawn = ref (Int.max (drawn, 1))
      fun csi (n, f) = put ("\027[" ^ Int.toString n ^ f)
      fun moveTo i =
        if i < !cur then (csi (!cur - i, "A"); cur := i)
        else if i > !cur then
          let val existing = Int.min (i, !drawn - 1)
          in
            (if existing > !cur then csi (existing - !cur, "B") else ());
            cur := existing;
            while !cur < i do (put "\r\n"; cur := !cur + 1; drawn := Int.max (!drawn, !cur + 1))
          end
        else ()
      fun firstDifference (old, new) =
        let
          fun go (k, (x : cell) :: xs, y :: ys) = if x = y then go (k + 1, xs, ys) else k
            | go (k, _, _) = k
        in
          go (0, old, new)
        end
      val n = Vector.length (#rows new)
      fun row i =
        let
          val now = Vector.sub (#rows new, i)
          val was = if i < Vector.length oldRows then SOME (Vector.sub (oldRows, i)) else NONE
        in
          if was = SOME now then ()
          else
            let
              val oldCells = getOpt (was, [])
              val k = firstDifference (oldCells, now)
              (* not inside a wide cluster, of either row *)
              fun half (cells : cell list, j) = j < List.length cells andalso #text (List.nth (cells, j)) = ""
              fun back j = if j > 0 andalso (half (now, j) orelse half (oldCells, j)) then back (j - 1) else j
              val k = back k
              val style = ref Style.plain
              val rest = List.drop (now, Int.min (k, List.length now))
            in
              moveTo i;
              csi (k + 1, "G");
              List.app (fn {text, style = st} => (put (Style.change (!style, st)); style := st; put text)) rest;
              (if !style <> Style.plain then put (Style.sgr Style.plain) else ());
              if List.length now < columns then put "\027[K" else ()
            end
        end
      val () = List.app row (List.tabulate (n, fn i => i))
      val () = if Vector.length oldRows > n then (moveTo n; put "\r\027[J") else ()
      val (r, col) = #cursor new
      val () = moveTo r
      val () = csi (col + 1, "G")
    in
      (String.concat (rev (!out)), !drawn)
    end

  (* the rows of a frame that fit a terminal of that height, around the
     cursor, from the top the last frame showed when the cursor is still
     among them *)
  fun window ({rows, cursor = (r, col)} : frame, height, top) =
    let
      val n = Vector.length rows
      val height = Int.max (height, 1)
      val top = if n <= height then 0
                else if r < top then r
                else if r >= top + height then r - height + 1
                else Int.min (top, n - height)
      val shown = Int.min (height, n - top)
    in
      ({rows = VectorSlice.vector (VectorSlice.slice (rows, top, SOME shown)), cursor = (r - top, col)}, top)
    end

  (* ------------------------------------------------------------ the loop *)

  fun env name = case OS.Process.getEnv name of SOME v => v | NONE => ""

  fun envBasic () =
    not (Device.available ())
    orelse List.exists (fn t => env "TERM" = t) ["dumb", "unknown", "cons25", "emacs"]
    orelse String.isSubstring "comint" (env "INSIDE_EMACS")
    orelse env "RUNE_BASIC_REPL" <> ""

  fun isBasic (c : config) = #basic c orelse envBasic ()

  val basic = isBasic
  val keepRaw = ref false
  type promptHook = unit -> unit
  val beforePrompt = ref (fn () => ()) : promptHook ref

  fun basicLine (c : config) =
    let
      fun ask (prompt, acc) =
        (TextIO.output (TextIO.stdOut, prompt); TextIO.flushOut TextIO.stdOut;
         case TextIO.inputLine TextIO.stdIn of
           NONE => if null acc then End else Line (String.concatWith "\n" (rev acc))
         | SOME l =>
             let
               val l = if String.isSuffix "\n" l then String.substring (l, 0, size l - 1) else l
               val l = if String.isSuffix "\r" l then String.substring (l, 0, size l - 1) else l
               val t = String.concatWith "\n" (rev (l :: acc))
             in
               if #isComplete c t then Line t else ask (#continuation c, l :: acc)
             end)
    in
      ask (#prompt c, [])
    end

  val pasteOn = "\027[?2004h"
  val pasteOff = "\027[?2004l"
  val syncOn = "\027[?2026h"
  val syncOff = "\027[?2026l"

  fun suspend () =
    Posix.Process.kill (Posix.Process.K_PROC (Posix.ProcEnv.getpid ()), Posix.Signal.tstp)
    handle OS.SysErr _ => ()

  (* Windows stops no process: there Ctrl-Z does nothing *)
  fun canStop () =
    not (List.exists (fn (k, v) => k = "sysname" andalso v = "Windows") (Posix.ProcEnv.uname ()))
    handle _ => false

  (* ---- what the terminal says of itself, asked once (docs/plans/repl.md,
     D9 and M13) ----
     At the first read the editor writes, at the start of the line, a
     family of three joined by zero-width joiners -- two columns where the
     terminal draws a cluster as one, six where it draws each code point --
     asks where the cursor is, rubs the line out, and asks for the kitty
     keyboard protocol's flags and the device's attributes, which every
     terminal answers. The answers come among the keys: the cursor's
     column is the policy of widths, which then overrides the config's;
     the flags say the protocol is spoken, and from the next read the
     editor turns on its first flag, keys told apart -- Escape at once,
     Ctrl-I apart from Tab -- and off again at the end of each read (and
     in the undo the runtime writes however the program ends). *)
  val asked = ref false
  val measured : Grapheme.policy option ref = ref NONE
  val kitty = ref false
  val probe = "\240\159\145\168\226\128\141\240\159\145\169\226\128\141\240\159\145\167"

  fun terminal () = {policy = !measured, kitty = !kitty}

  (* ---- keys typed ahead ----
     A read gives whatever was typed since the last one, and a burst can
     hold the key that ends the line and the keys typed after it: the next
     line, typed while the program was busy. Those keys, and the decoder
     holding the beginning of a key not complete, are kept for the next
     readLine, which takes them before it reads. *)
  val ahead : (Key.event list * Key.decoder) ref = ref ([], Key.empty)

  fun withPolicy ({prompt, continuation, isComplete, complete, hint, highlight, styles, bindings, escapeTimeout,
                   basic, keys, ...} : config, policy) : config =
    {prompt = prompt, continuation = continuation, isComplete = isComplete, complete = complete, hint = hint,
     highlight = highlight, styles = styles, bindings = bindings, escapeTimeout = escapeTimeout, policy = policy,
     basic = basic, keys = keys}

  (* an answer of the terminal's among the keys: taken, and not a key *)
  fun answered (e : Key.event) : bool =
    case e of
      Key.CursorAt (_, col) =>
        (if isSome (!measured) then ()
         else measured := SOME (if col - 1 >= 4 then Grapheme.ByCodePoint else Grapheme.ByCluster);
         true)
    | Key.Reply r =>
        (if String.isPrefix "\027[?" r andalso String.isSuffix "u" r then kitty := true else (); true)
    | _ => false

  fun readLine (c : config, h) =
    if isBasic c then
      (case basicLine c of
         Line t => (case h of SOME h => PromptHistory.add (h, t) | NONE => (); Line t)
       | r => r)
    else
      let
        val c = case !measured of SOME p => withPolicy (c, p) | NONE => c
        (* the kitty protocol, where the terminal said at an earlier read that it speaks it *)
        val kittyOn = !kitty
        val () = case h of SOME h => PromptHistory.refresh h | NONE => ()
        val history = case h of SOME h => PromptHistory.entries h | NONE => Vector.fromList []
        val seen = ref (Device.resizes ())
        val size = ref (Device.size ())
        val shown : frame option ref = ref NONE
        val top = ref 0
        val drawn = ref 1
        fun columns () = #columns (!size)
        fun draw (s, extras) =
          let
            val cols = Int.max (columns (), 2)
            val full = layoutWith (c, s, cols, extras)
            val (w, t) = window (full, #rows (!size), !top)
            val (bytes, d) = diff {old = !shown, new = w, columns = cols, drawn = !drawn}
          in
            Device.write (syncOn ^ bytes ^ syncOff);
            shown := SOME w; top := t; drawn := d
          end
        (* the mark of a line the program left unfinished, as zsh's
           PROMPT_SP: on a line of its own it is overwritten *)
        fun mark () =
          Device.write (Style.sgr (#mark (#styles c)) ^ "%" ^ Style.sgr Style.plain
                          ^ CharVector.tabulate (Int.max (0, columns () - 1), fn _ => #" ") ^ "\r\027[K")
        (* the frame drawn again after a resize. Wider, the rows drawn are
           where they were, and it is drawn over them. Narrower, a terminal
           that reflows (VTE, kitty, Windows' console) has wrapped them onto
           more rows and one that does not (xterm, tmux) has cut them, and
           the editor cannot tell which: it leaves what it drew, as fish
           does, and draws again on a line of its own below the cursor,
           which keeps every line the program wrote above. *)
        fun redraw (s, wider) =
          ((case (!shown, wider) of
              (SOME f, true) =>
                if #1 (#cursor f) > 0 then Device.write ("\027[" ^ Int.toString (#1 (#cursor f)) ^ "A") else ()
            | (SOME _, false) => Device.write "\r\n"
            | (NONE, _) => ());
           Device.write "\r\027[J";
           shown := NONE; drawn := 1; top := 0; draw (s, true))
        fun finish (s, ending) =
          let
            val cols = Int.max (columns (), 2)
            val full = layoutWith (c, s, cols, false)
            val (w, t) = window (full, #rows (!size), !top)
            val last = Vector.length (#rows w) - 1
            val (bytes, _) = diff {old = !shown, new = {rows = #rows w, cursor = (last, 0)},
                                   columns = cols, drawn = !drawn}
          in
            Device.write (bytes ^ "\027[" ^ Int.toString (List.length (Vector.sub (#rows w, last)) + 1) ^ "G"
                            ^ ending ^ "\r\n");
            top := t
          end
        (* Vi's mode as the cursor's shape (DECSCUSR): a block in the
           normal mode, a bar while inserting; as it was at the end *)
        val shaped = ref NONE
        fun shape s =
          if #keys c <> Vi then ()
          else
            let val want = normal s
            in if !shaped = SOME want then () else (shaped := SOME want; Device.write (if want then "\027[2 q" else "\027[6 q")) end
        fun unshape () = if isSome (!shaped) then Device.write "\027[0 q" else ()
        fun loop (s, d) =
          let
            val wait = if Key.pending d then SOME (#escapeTimeout c) else NONE
            val got = Device.read wait
            val r = Device.resizes ()
            val (s, d) =
              if r <> !seen then
                let val earlier = columns ()
                in seen := r; size := Device.size (); redraw (s, columns () >= earlier); (s, d) end
              else (s, d)
          in
            case got of
              NONE => (finish (s, ""); End)
            | SOME bytes =>
                let
                  val (events, d) = if bytes = "" then (if Key.pending d then Key.flush d else ([], d))
                                    else Key.feed (d, bytes)
                in
                  keys (s, d, events, bytes <> "" orelse not (null events))
                end
          end
        (* the keys of a read, one by one; fresh says whether there is
           anything new to draw. The keys after the one that ends the line
           were typed ahead, for the next readLine (ahead). *)
        and keys (s, d, events, fresh) =
          let
            fun run (s, []) = (s, NONE)
              | run (s, e :: es) =
                  if answered e then run (s, es) else
                  case step (c, s, e) of
                    (s, Continue) => run (s, es)
                  | (s, Clear) => (Device.write "\027[H\027[2J"; shown := NONE; drawn := 1; top := 0; run (s, es))
                  | (s, Stop) =>
                      if not (canStop ()) then run (s, es) else
                      (finish (s, ""); Device.leave (); suspend ();
                       Device.enter {undo = pasteOff ^ (if kittyOn then "\027[<u" else "")};
                       Device.write (pasteOn ^ (if kittyOn then "\027[>1u" else ""));
                       size := Device.size (); seen := Device.resizes ();
                       shown := NONE; drawn := 1; top := 0; run (s, es))
                  | (s, outcome) => (ahead := (es, d); (s, SOME outcome))
          in
            case run (s, events) of
              (s, NONE) => (if fresh then (shape s; draw (s, true)) else (); loop (s, d))
            | (s, SOME (Accept t)) => (finish (s, ""); Line t)
            | (s, SOME Cancelled) => (finish (s, "^C"); Interrupted)
            | (s, SOME _) => (finish (s, ""); End)
          end
        val () = Device.enter {undo = pasteOff ^ (if kittyOn then "\027[<u" else "")}
        (* a failure here, including an interrupt at the prompt's
           announcement, puts the terminal back: the caller does not *)
        val result =
          let
            val () = Device.write (pasteOn ^ (if kittyOn then "\027[>1u" else ""))
            val () = if !asked then ()
                     else (asked := true; Device.write ("\r" ^ probe ^ "\027[6n\r\027[K\027[?u\027[c"))
            val () = mark ()
            (* announced only once the terminal is raw: a key typed at the
               announcement is not translated or echoed, as it would be while
               the terminal is still cooked *)
            val () = !beforePrompt ()
            val s = start (history, "")
            (* the keys the last read typed ahead come first *)
            val (early, d) = !ahead
            val () = ahead := ([], Key.empty)
          in
            shape s; draw (s, true);
            if null early then loop (s, d) else keys (s, d, early, true)
          end
          handle x => (unshape (); Device.leave (); raise x)
        (* an accepted line goes quiet, not back and not full raw. Back
           turns echo on. Full raw takes Ctrl-C as a byte, through the
           history write and until the caller is quiet itself. The escapes
           leave would write go out now: quiet replaces them and would not. *)
        fun restore () =
          if !keepRaw andalso (case result of Line _ => true | _ => false) then
            (Device.write (pasteOff ^ (if kittyOn then "\027[<u" else ""));
             (Device.quiet () handle x => (Device.leave (); raise x)))
          else Device.leave ()
      in
        unshape ();
        restore ();
        (case (result, h) of (Line t, SOME h) => PromptHistory.add (h, t) | _ => ());
        result
      end

  fun basicKey (prompt : string) : key_result =
    (TextIO.output (TextIO.stdOut, prompt); TextIO.flushOut TextIO.stdOut;
     case TextIO.inputLine TextIO.stdIn of
       NONE => KeyEnd
     | SOME line =>
         let
           val n = size line
           val n = if n > 0 andalso String.sub (line, n - 1) = #"\n" then n - 1 else n
           val n = if n > 0 andalso String.sub (line, n - 1) = #"\r" then n - 1 else n
         in
           if n = 0 then KeyEvent (Key.Named (Key.Enter, Key.none))
           else
             let val (cp, _) = Utf8.next (String.substring (line, 0, n), 0) in
               if cp = 9 then KeyEvent (Key.Named (Key.Tab, Key.none))
               else KeyEvent (Key.Char (cp, Key.none))
             end
         end)

  fun readKey {prompt : string, promptStyle : Style.style, basic : bool, escapeTimeout : Time.time} : key_result =
    if basic orelse envBasic () then basicKey prompt
    else
      let
        val kittyOn = !kitty
        val undo = if kittyOn then "\027[<u" else ""
        fun writePrompt () =
          if prompt = "" then ()
          else if promptStyle = Style.plain then Device.write prompt
          else Device.write (Style.sgr promptStyle ^ prompt ^ Style.sgr Style.plain)
        fun classify (e : Key.event) : key_result =
          if e = ctrlKey #"c" then KeyInterrupted
          else if e = ctrlKey #"d" then KeyEnd
          else KeyEvent e
        fun takeEof ([], _) = KeyEnd
          | takeEof (e :: es, d) =
              if answered e then takeEof (es, d)
              else (ahead := (es, d); classify e)
        fun take ([], d) = loop d
          | take (e :: es, d) =
              if answered e then take (es, d)
              else (ahead := (es, d); classify e)
        and loop d =
          let
            val wait = if Key.pending d then SOME escapeTimeout else NONE
          in
            case Device.read wait of
              NONE =>
                if Key.pending d then
                  let val (events, d') = Key.flush d
                  in takeEof (events, d') end
                else KeyEnd
            | SOME bytes =>
                let
                  val (events, d') =
                    if bytes = "" then
                      if Key.pending d then Key.flush d else ([], d)
                    else Key.feed (d, bytes)
                in
                  take (events, d')
                end
          end
        val () = Device.enter {undo = undo}
        val result =
          let
            val () = if kittyOn then Device.write "\027[>1u" else ()
            val () = writePrompt ()
            val (early, d) = !ahead
            val () = ahead := ([], Key.empty)
          in
            take (early, d)
          end
          handle x => (Device.leave (); raise x)
        fun restore () =
          if !keepRaw andalso (case result of KeyEvent _ => true | _ => false) then
            ((if kittyOn then Device.write "\027[<u" else ());
             (Device.quiet () handle x => (Device.leave (); raise x)))
          else Device.leave ()
      in
        restore ();
        result
      end
end
