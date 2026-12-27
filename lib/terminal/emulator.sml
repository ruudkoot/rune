(* Emulator: a terminal in memory, for the tests of what is drawn.

   Implements: EMULATOR *)
structure Emulator :> EMULATOR =
struct
  type cell = {text : string, style : Style.style}
  type saved_cursor = {row : int, col : int, style : Style.style, wrapPending : bool}
  type saved_screen = {
    cells : cell vector vector,
    row : int,
    col : int,
    wrapPending : bool,
    style : Style.style,
    scrollTop : int,
    scrollBot : int
  }
  type screen = {
    columns : int, height : int, policy : Grapheme.policy,
    cells : cell vector vector, row : int, col : int, wrapPending : bool,
    style : Style.style, scrolled : int, pending : string,
    bracketedPaste : bool, cursorVisible : bool,
    scrollTop : int, scrollBot : int,
    savedCursor : saved_cursor option,
    altSaved : saved_screen option
  }

  val blank : cell = {text = " ", style = Style.plain}
  val maxParam = 1000000
  val maxPending = 65536

  fun new {columns, rows, policy} =
    if columns < 1 orelse rows < 1 then raise Size
    else
      {columns = columns, height = rows, policy = policy,
       cells = Vector.tabulate (rows, fn _ => Vector.tabulate (columns, fn _ => blank)),
       row = 0, col = 0, wrapPending = false, style = Style.plain, scrolled = 0, pending = "",
       bracketedPaste = false, cursorVisible = true,
       scrollTop = 0, scrollBot = rows - 1, savedCursor = NONE, altSaved = NONE}

  fun cursor (s : screen) = (#row s, #col s)
  fun scrolled (s : screen) = #scrolled s
  fun modes (s : screen) = {bracketedPaste = #bracketedPaste s, cursorVisible = #cursorVisible s}

  fun resizeGrid (oldCells : cell vector vector, oldCols : int, oldHeight : int, newCols : int, newHeight : int) =
    Vector.tabulate (newHeight, fn i =>
      if i >= oldHeight then Vector.tabulate (newCols, fn _ => blank)
      else
        let
          val oldRow = Vector.sub (oldCells, i)
          val clipFrom =
            if newCols < oldCols andalso #text (Vector.sub (oldRow, newCols)) = "" then
              let
                fun findHead j =
                  if j <= 0 then 0
                  else if #text (Vector.sub (oldRow, j)) = "" then findHead (j - 1)
                  else j
              in
                findHead (newCols - 1)
              end
            else newCols
        in
          Vector.tabulate (newCols, fn j =>
            if j >= oldCols orelse j >= clipFrom then blank
            else Vector.sub (oldRow, j))
        end)

  fun resize (s : screen, {columns, rows}) =
    if columns < 1 orelse rows < 1 then raise Size
    else
      let
        val oldCols = #columns s
        val oldHeight = #height s
        val cells' = resizeGrid (#cells s, oldCols, oldHeight, columns, rows)
        val savedCur' =
          Option.map (fn {row, col, style, ...} =>
            {row = Int.min (row, rows - 1), col = Int.min (col, columns - 1),
             style = style, wrapPending = false}) (#savedCursor s)
        val altSaved' =
          Option.map (fn prev =>
            {cells = resizeGrid (#cells prev, oldCols, oldHeight, columns, rows),
             row = Int.min (#row prev, rows - 1),
             col = Int.min (#col prev, columns - 1),
             wrapPending = false,
             style = #style prev,
             scrollTop = 0,
             scrollBot = rows - 1}) (#altSaved s)
      in
        {columns = columns, height = rows, policy = #policy s,
         cells = cells',
         row = Int.min (#row s, rows - 1), col = Int.min (#col s, columns - 1), wrapPending = false,
         style = #style s, scrolled = #scrolled s, pending = #pending s,
         bracketedPaste = #bracketedPaste s, cursorVisible = #cursorVisible s,
         scrollTop = 0, scrollBot = rows - 1,
         savedCursor = savedCur', altSaved = altSaved'}
      end

  fun row (s : screen, i) =
    let
      val r = Vector.sub (#cells s, i)
      fun last k = if k > 0 andalso Vector.sub (r, k - 1) = blank then last (k - 1) else k
    in
      List.tabulate (last (Vector.length r), fn k => Vector.sub (r, k))
    end

  fun text (s : screen) =
    let
      val lines = List.tabulate (#height s, fn i => String.concat (map #text (row (s, i))))
      fun dropEmpty [] = []
        | dropEmpty ("" :: rest) = dropEmpty rest
        | dropEmpty xs = xs
    in
      String.concatWith "\n" (List.rev (dropEmpty (List.rev lines)))
    end

  (* SGR's parameters applied to a style: the style's own escape, then
     them *)
  fun applySgr (_, "") = Style.plain
    | applySgr (st, params) =
        let val e = Style.sgr st
        in Style.parameters (String.substring (e, 2, size e - 3) ^ ";" ^ params) end

  fun parseSatInt (s : string) : int =
    let
      val len = String.size s
      fun go (i, acc) =
        if i >= len then acc
        else
          let val ch = String.sub (s, i)
          in
            if Char.isDigit ch then
              let
                val d = Char.ord ch - Char.ord #"0"
                val acc' = if acc >= maxParam then maxParam else Int.min (maxParam, acc * 10 + d)
              in go (i + 1, acc') end
            else acc
          end
    in
      go (0, 0)
    end

  fun incompleteUtf8 (bytes : string, i : int) : bool =
    let
      val len = String.size bytes
      val lead = Char.ord (String.sub (bytes, i))
      val need = Option.getOpt (Utf8.leadWidth lead, 1)
      val (lo1, hi1) =
        if lead = 0xE0 then (0xA0, 0xBF)
        else if lead = 0xED then (0x80, 0x9F)
        else if lead = 0xF0 then (0x90, 0xBF)
        else if lead = 0xF4 then (0x80, 0x8F)
        else (0x80, 0xBF)
      fun cont j =
        j >= len
        orelse let
                 val b = Char.ord (String.sub (bytes, j))
                 val (lo, hi) = if j = i + 1 then (lo1, hi1) else (0x80, 0xBF)
               in b >= lo andalso b <= hi andalso cont (j + 1) end
    in
      need > 1 andalso len - i < need andalso cont (i + 1)
    end

  (* The bytes of a write are applied to a mutable copy of the screen; an
     escape or a character that the bytes end inside waits for the next
     write. *)
  fun write (s : screen, bytes) =
    if #pending s <> "" then
      write ({columns = #columns s, height = #height s, policy = #policy s, cells = #cells s,
              row = #row s, col = #col s, wrapPending = #wrapPending s, style = #style s,
              scrolled = #scrolled s, pending = "", bracketedPaste = #bracketedPaste s,
              cursorVisible = #cursorVisible s, scrollTop = #scrollTop s, scrollBot = #scrollBot s,
              savedCursor = #savedCursor s, altSaved = #altSaved s}, #pending s ^ bytes)
    else
    let
      val columns = #columns s
      val height = #height s
      val nBytes = String.size bytes
      val grid = Array.tabulate (height, fn i => Array.tabulate (columns, fn j => Vector.sub (Vector.sub (#cells s, i), j)))
      val r = ref (#row s)
      val c = ref (#col s)
      val wrap = ref (#wrapPending s)
      val style = ref (#style s)
      val scrolledBy = ref (#scrolled s)
      val paste = ref (#bracketedPaste s)
      val visible = ref (#cursorVisible s)
      val scrollTop = ref (#scrollTop s)
      val scrollBot = ref (#scrollBot s)
      val savedCur = ref (#savedCursor s)
      val altSaved = ref (#altSaved s)

      fun put (i, j, cell) = Array.update (Array.sub (grid, i), j, cell)
      fun get (i, j) = Array.sub (Array.sub (grid, i), j)
      fun clamp (x, lo, hi) = Int.max (lo, Int.min (x, hi))
      fun blankRow () = Array.tabulate (columns, fn _ => blank)

      fun snapshotGrid () = Vector.tabulate (height, fn i => Array.vector (Array.sub (grid, i)))

      fun restoreGrid (cellsVec : cell vector vector) =
        let
          fun copyRow i =
            if i >= height then ()
            else
              let
                val srcRow = Vector.sub (cellsVec, i)
                val dstRow = Array.sub (grid, i)
                fun copyCol j =
                  if j >= columns then ()
                  else (Array.update (dstRow, j, Vector.sub (srcRow, j)); copyCol (j + 1))
              in
                copyCol 0;
                copyRow (i + 1)
              end
        in
          copyRow 0
        end

      fun eraseRows (from, to) =
        let
          val lo = clamp (from, 0, height)
          val hi = Int.min (to, height - 1)
          fun go i = if i > hi then () else (Array.update (grid, i, blankRow ()); go (i + 1))
        in
          go lo
        end

      fun scrollRegionUp (top, bot, count) =
        let
          val span = bot - top + 1
          val k = clamp (count, 0, span)
          fun shift i =
            if i + k > bot then ()
            else (Array.update (grid, i, Array.sub (grid, i + k)); shift (i + 1))
          fun clear i =
            if i > bot then ()
            else (Array.update (grid, i, blankRow ()); clear (i + 1))
        in
          if k <= 0 then ()
          else (shift top; clear (bot - k + 1))
        end

      fun scrollRegionDown (top, bot, count) =
        let
          val span = bot - top + 1
          val k = clamp (count, 0, span)
          fun shift i =
            if i < top + k then ()
            else (Array.update (grid, i, Array.sub (grid, i - k)); shift (i - 1))
          fun clear i =
            if i >= top + k then ()
            else (Array.update (grid, i, blankRow ()); clear (i + 1))
        in
          if k <= 0 then ()
          else (shift bot; clear top)
        end

      fun lineFeed () =
        if !r = !scrollBot then
          (scrollRegionUp (!scrollTop, !scrollBot, 1);
           if !scrollTop = 0 then scrolledBy := !scrolledBy + 1 else ())
        else if !r + 1 < height then r := !r + 1
        else ()

      fun reverseIndex () =
        if !r = !scrollTop then scrollRegionDown (!scrollTop, !scrollBot, 1)
        else if !r > 0 then r := !r - 1
        else ()

      fun saveCursor () =
        savedCur := SOME {row = !r, col = !c, style = !style, wrapPending = !wrap}

      fun restoreCursor () =
        case !savedCur of
          NONE => ()
        | SOME {row = sr, col = sc, style = st, wrapPending = wp} =>
            (r := clamp (sr, 0, height - 1);
             c := clamp (sc, 0, columns - 1);
             style := st;
             wrap := wp)

      fun enterAlt (saveCur : bool) =
        (if saveCur then saveCursor () else ();
         if isSome (!altSaved) then ()
         else
           (altSaved := SOME {
              cells = snapshotGrid (),
              row = !r, col = !c, wrapPending = !wrap, style = !style,
              scrollTop = !scrollTop, scrollBot = !scrollBot
            };
            eraseRows (0, height - 1);
            r := 0; c := 0; wrap := false;
            scrollTop := 0; scrollBot := height - 1))

      fun leaveAlt (restoreCur : bool) =
        case !altSaved of
          NONE => ()
        | SOME prev =>
            (restoreGrid (#cells prev);
             r := clamp (#row prev, 0, height - 1);
             c := clamp (#col prev, 0, columns - 1);
             wrap := #wrapPending prev;
             style := #style prev;
             scrollTop := clamp (#scrollTop prev, 0, height - 1);
             scrollBot := clamp (#scrollBot prev, !scrollTop, height - 1);
             altSaved := NONE;
             if restoreCur then restoreCursor () else ())

      fun fullReset () =
        (altSaved := NONE;
         savedCur := NONE;
         eraseRows (0, height - 1);
         r := 0; c := 0; wrap := false;
         style := Style.plain;
         paste := false; visible := true;
         scrollTop := 0; scrollBot := height - 1)

      (* Erase any multi-cell cluster occupying (i, j), including its head and
         all continuation cells, so partial overwrites/erases never leave orphans. *)
      fun clearClusterAt (i, j) =
        if j < 0 orelse j >= columns then ()
        else
          let
            fun findHead k =
              if k > 0 andalso #text (get (i, k)) = "" then findHead (k - 1) else k
            val h = findHead j
            fun clearTail k =
              if k < columns andalso #text (get (i, k)) = "" then (put (i, k, blank); clearTail (k + 1))
              else ()
          in
            put (i, h, blank);
            clearTail (h + 1)
          end

      fun printCluster cl =
        let val w = Grapheme.width (#policy s) cl
        in
          if w = 0 then
            (* a cluster of no width joins the head of the cell before it *)
            let
              val j0 = if !wrap then !c else !c - 1
              fun findHead j =
                if j > 0 andalso #text (get (!r, j)) = "" then findHead (j - 1) else j
            in
              if j0 >= 0 then
                let
                  val j = findHead j0
                  val cell = get (!r, j)
                in
                  put (!r, j, {text = #text cell ^ cl, style = #style cell})
                end
              else ()
            end
          else
            let
              fun putConts k =
                if k >= w orelse !c + k >= columns then ()
                else (clearClusterAt (!r, !c + k); put (!r, !c + k, {text = "", style = !style}); putConts (k + 1))
            in
              (if !wrap orelse (!c > 0 andalso !c + w > columns) then (c := 0; lineFeed ()) else ());
              wrap := false;
              clearClusterAt (!r, !c);
              put (!r, !c, {text = cl, style = !style});
              putConts 1;
              if !c + w >= columns then (c := columns - 1; wrap := true) else c := !c + w
            end
        end

      fun eraseLine (from, to) =
        let
          val lo = clamp (from, 0, columns - 1)
          val hi = Int.min (to, columns - 1)
          fun go j = if j > hi then () else (put (!r, j, blank); go (j + 1))
        in
          if lo <= hi then (clearClusterAt (!r, lo); clearClusterAt (!r, hi); go lo) else ()
        end

      fun insertChars count =
        let
          val k = clamp (count, 0, columns - !c)
          val rowArr = Array.sub (grid, !r)
        in
          if k <= 0 then ()
          else
            let
              val cutCol = columns - k
              val () = if #text (get (!r, !c)) = "" then clearClusterAt (!r, !c) else ()
              val () = if cutCol < columns andalso #text (get (!r, cutCol)) = "" then clearClusterAt (!r, cutCol) else ()
              fun shift j =
                if j < !c + k then ()
                else (Array.update (rowArr, j, Array.sub (rowArr, j - k)); shift (j - 1))
              fun fill j =
                if j >= !c + k then ()
                else (Array.update (rowArr, j, blank); fill (j + 1))
            in
              shift (columns - 1);
              fill (!c)
            end
        end

      fun deleteChars count =
        let
          val k = clamp (count, 0, columns - !c)
          val rowArr = Array.sub (grid, !r)
        in
          if k <= 0 then ()
          else
            let
              val () = if #text (get (!r, !c)) = "" then clearClusterAt (!r, !c) else ()
              val () = if !c + k < columns andalso #text (get (!r, !c + k)) = "" then clearClusterAt (!r, !c + k) else ()
              fun shift j =
                if j + k >= columns then ()
                else (Array.update (rowArr, j, Array.sub (rowArr, j + k)); shift (j + 1))
              fun fill j =
                if j >= columns then ()
                else (Array.update (rowArr, j, blank); fill (j + 1))
            in
              shift (!c);
              fill (columns - k)
            end
        end

      fun numbers p =
        if p = "" then []
        else map parseSatInt (String.fields (fn ch => ch = #";") p)
      fun first (p, default) = case numbers p of n :: _ => if n = 0 then default else n | [] => default
      fun mode p = case numbers p of n :: _ => n | [] => 0

      fun applyDecPrivate (params, isSet) =
        let
          val ms = numbers (String.extract (params, 1, NONE))
          fun one m =
            case m of
              2004 => paste := isSet
            | 25 => visible := isSet
            | 1049 => if isSet then enterAlt true else leaveAlt true
            | 1047 => if isSet then enterAlt false else leaveAlt false
            | 47 => if isSet then enterAlt false else leaveAlt false
            | _ => ()
        in
          List.app one ms
        end

      fun csi (params, inter, final) =
        if inter <> "" then ()
        else if params <> "" andalso Char.contains "?<=>" (String.sub (params, 0)) then
          if String.sub (params, 0) = #"?" then
            (case final of
               #"h" => applyDecPrivate (params, true)
             | #"l" => applyDecPrivate (params, false)
             | _ => ())
          else ()
        else
          case final of
            #"m" => style := applySgr (!style, params)
          | #"h" => ()
          | #"l" => ()
          | #"s" => saveCursor ()
          | #"u" => restoreCursor ()
          | _ =>
              (wrap := false;
               case final of
                 #"A" =>
                   let val lo = if !r >= !scrollTop then !scrollTop else 0
                   in r := clamp (!r - first (params, 1), lo, height - 1) end
               | #"B" =>
                   let val hi = if !r <= !scrollBot then !scrollBot else height - 1
                   in r := clamp (!r + first (params, 1), 0, hi) end
               | #"C" => c := clamp (!c + first (params, 1), 0, columns - 1)
               | #"D" => c := clamp (!c - first (params, 1), 0, columns - 1)
               | #"E" =>
                   let val hi = if !r <= !scrollBot then !scrollBot else height - 1
                   in r := clamp (!r + first (params, 1), 0, hi); c := 0 end
               | #"F" =>
                   let val lo = if !r >= !scrollTop then !scrollTop else 0
                   in r := clamp (!r - first (params, 1), lo, height - 1); c := 0 end
               | #"G" => c := clamp (first (params, 1) - 1, 0, columns - 1)
               | #"d" => r := clamp (first (params, 1) - 1, 0, height - 1)
               | #"H" =>
                   (case numbers params of
                      a :: b :: _ => (r := clamp (Int.max (a, 1) - 1, 0, height - 1); c := clamp (Int.max (b, 1) - 1, 0, columns - 1))
                    | [a] => (r := clamp (Int.max (a, 1) - 1, 0, height - 1); c := 0)
                    | [] => (r := 0; c := 0))
               | #"f" =>
                   (case numbers params of
                      a :: b :: _ => (r := clamp (Int.max (a, 1) - 1, 0, height - 1); c := clamp (Int.max (b, 1) - 1, 0, columns - 1))
                    | [a] => (r := clamp (Int.max (a, 1) - 1, 0, height - 1); c := 0)
                    | [] => (r := 0; c := 0))
               | #"K" =>
                   (case mode params of
                      0 => eraseLine (!c, columns - 1)
                    | 1 => eraseLine (0, !c)
                    | 2 => eraseLine (0, columns - 1)
                    | _ => ())
               | #"J" =>
                   (case mode params of
                      0 => (eraseLine (!c, columns - 1); eraseRows (!r + 1, height - 1))
                    | 1 => (eraseRows (0, !r - 1); eraseLine (0, !c))
                    | 2 => eraseRows (0, height - 1)
                    | 3 => eraseRows (0, height - 1)
                    | _ => ())
               | #"r" =>
                   let
                     val (t1, b1) =
                       case numbers params of
                         a :: b :: _ => (if a = 0 then 1 else a, if b = 0 then height else b)
                       | [a] => (if a = 0 then 1 else a, height)
                       | [] => (1, height)
                     val top = clamp (t1 - 1, 0, height - 1)
                     val bot = clamp (b1 - 1, 0, height - 1)
                   in
                     if top < bot then (scrollTop := top; scrollBot := bot) else ();
                     r := 0; c := 0
                   end
               | #"S" =>
                   let val k = first (params, 1)
                   in
                     scrollRegionUp (!scrollTop, !scrollBot, k);
                     if !scrollTop = 0 then scrolledBy := !scrolledBy + Int.min (k, !scrollBot - !scrollTop + 1) else ()
                   end
               | #"T" => scrollRegionDown (!scrollTop, !scrollBot, first (params, 1))
               | #"L" => if !r >= !scrollTop andalso !r <= !scrollBot then scrollRegionDown (!r, !scrollBot, first (params, 1)) else ()
               | #"M" => if !r >= !scrollTop andalso !r <= !scrollBot then scrollRegionUp (!r, !scrollBot, first (params, 1)) else ()
               | #"@" => insertChars (first (params, 1))
               | #"P" => deleteChars (first (params, 1))
               | #"X" => eraseLine (!c, !c + first (params, 1) - 1)
               | _ => ())

      (* Scan CSI sequence body starting at bodyStart; returns SOME nextIdx or NONE if incomplete *)
      fun scanCsi (startIdx, bodyStart) =
        let
          fun loop (j, stage, pEnd) =
            if j - startIdx > maxPending then SOME j
            else if j >= nBytes then NONE
            else
              let val x = Char.ord (String.sub (bytes, j))
              in
                if stage = 0 andalso x >= 0x30 andalso x <= 0x3F then loop (j + 1, 0, j + 1)
                else if x >= 0x20 andalso x <= 0x2F then loop (j + 1, 1, pEnd)
                else if x >= 0x40 andalso x <= 0x7E then
                  let
                    val params = String.substring (bytes, bodyStart, pEnd - bodyStart)
                    val inter = String.substring (bytes, pEnd, j - pEnd)
                  in
                    csi (params, inter, Char.chr x);
                    SOME (j + 1)
                  end
                else if x = 24 orelse x = 26 then SOME (j + 1) (* CAN / SUB cancels *)
                else if x = 27 then SOME j (* ESC begins new sequence *)
                else SOME (j + 1)
              end
        in
          loop (bodyStart, 0, bodyStart)
        end

      (* Scan OSC / DCS / SOS / PM / APC payload through ST (ESC \, 0x9C) or BEL (OSC) *)
      fun scanControlString (startIdx, bodyStart, isOsc, isSos) =
        let
          fun loop j =
            if j - startIdx > maxPending then SOME j
            else if j >= nBytes then NONE
            else
              let val x = Char.ord (String.sub (bytes, j))
              in
                if isOsc andalso x = 7 then SOME (j + 1)
                else if x = 24 orelse x = 26 then SOME (j + 1)
                else if x = 27 then
                  if j + 1 >= nBytes then NONE
                  else if String.sub (bytes, j + 1) = #"\\" then SOME (j + 2)
                  else if not isSos then SOME j
                  else loop (j + 1)
                else if x = 0x9C then SOME (j + 1)
                else if x >= 0xC2 then
                  (case Utf8.decode (bytes, j) of
                     SOME (_, w) => loop (j + w)
                   | NONE => if incompleteUtf8 (bytes, j) then NONE else loop (j + 1))
                else loop (j + 1)
              end
        in
          loop bodyStart
        end

      (* Scan general ESC sequence with optional intermediates 0x20..0x2F and final 0x30..0x7E *)
      fun scanEscOther (startIdx, j0) =
        let
          fun loop j =
            if j - startIdx > maxPending then SOME j
            else if j >= nBytes then NONE
            else
              let val x = Char.ord (String.sub (bytes, j))
              in
                if x >= 0x20 andalso x <= 0x2F then loop (j + 1)
                else if x >= 0x30 andalso x <= 0x7E then
                  ((if j = j0 then
                      case Char.chr x of
                        #"7" => saveCursor ()
                      | #"8" => restoreCursor ()
                      | #"D" => (wrap := false; lineFeed ())
                      | #"E" => (c := 0; wrap := false; lineFeed ())
                      | #"M" => (wrap := false; reverseIndex ())
                      | #"c" => fullReset ()
                      | _ => ()
                    else ());
                   SOME (j + 1))
                else if x = 24 orelse x = 26 then SOME (j + 1)
                else if x = 27 then SOME j
                else SOME (j + 1)
              end
        in
          loop j0
        end

      (* Advance over a run of printable ASCII and valid UTF-8 text; returns (endIdx, pendingFromOpt) *)
      fun scanTextRun startIdx =
        let
          fun loop k =
            if k >= nBytes then (k, NONE)
            else
              let val x = Char.ord (String.sub (bytes, k))
              in
                if x < 0x20 orelse x = 0x7F orelse (x >= 0x80 andalso x <= 0x9F) then (k, NONE)
                else if x < 0x80 then loop (k + 1)
                else
                  case Utf8.decode (bytes, k) of
                    SOME (_, w) => loop (k + w)
                  | NONE =>
                      if incompleteUtf8 (bytes, k) then (k, SOME k)
                      else loop (k + 1)
              end
        in
          loop startIdx
        end

      (* the bytes from i; what is left unread at the end *)
      fun go i =
        if i >= nBytes then ""
        else
          let val b = Char.ord (String.sub (bytes, i))
          in
            if b = 27 then
              if i + 1 >= nBytes then String.extract (bytes, i, NONE)
              else
                case String.sub (bytes, i + 1) of
                  #"[" =>
                    (case scanCsi (i, i + 2) of
                       NONE => String.extract (bytes, i, NONE)
                     | SOME nextIdx => go nextIdx)
                | #"]" =>
                    (case scanControlString (i, i + 2, true, false) of
                       NONE => String.extract (bytes, i, NONE)
                     | SOME nextIdx => go nextIdx)
                | #"P" =>
                    (case scanControlString (i, i + 2, false, false) of
                       NONE => String.extract (bytes, i, NONE)
                     | SOME nextIdx => go nextIdx)
                | #"X" =>
                    (case scanControlString (i, i + 2, false, true) of
                       NONE => String.extract (bytes, i, NONE)
                     | SOME nextIdx => go nextIdx)
                | #"^" =>
                    (case scanControlString (i, i + 2, false, false) of
                       NONE => String.extract (bytes, i, NONE)
                     | SOME nextIdx => go nextIdx)
                | #"_" =>
                    (case scanControlString (i, i + 2, false, false) of
                       NONE => String.extract (bytes, i, NONE)
                     | SOME nextIdx => go nextIdx)
                | _ =>
                    (case scanEscOther (i, i + 1) of
                       NONE => String.extract (bytes, i, NONE)
                     | SOME nextIdx => go nextIdx)
            else if b = 13 then (c := 0; wrap := false; go (i + 1))
            else if b = 10 then (lineFeed (); go (i + 1))
            else if b = 8 then (c := Int.max (0, !c - 1); wrap := false; go (i + 1))
            else if b = 9 then (c := Int.min (columns - 1, (!c div 8 + 1) * 8); wrap := false; go (i + 1))
            else if b < 32 orelse b = 127 then go (i + 1)
            else if b >= 0x80 andalso b <= 0x9F then
              (* 8-bit C1 controls at non-UTF-8-continuation positions *)
              (case b of
                 0x9B => (* CSI *)
                   (case scanCsi (i, i + 1) of
                      NONE => String.extract (bytes, i, NONE)
                    | SOME nextIdx => go nextIdx)
               | 0x9D => (* OSC *)
                   (case scanControlString (i, i + 1, true, false) of
                      NONE => String.extract (bytes, i, NONE)
                    | SOME nextIdx => go nextIdx)
               | 0x90 => (* DCS *)
                   (case scanControlString (i, i + 1, false, false) of
                      NONE => String.extract (bytes, i, NONE)
                    | SOME nextIdx => go nextIdx)
               | 0x98 => (* SOS *)
                   (case scanControlString (i, i + 1, false, true) of
                      NONE => String.extract (bytes, i, NONE)
                    | SOME nextIdx => go nextIdx)
               | 0x9E => (* PM *)
                   (case scanControlString (i, i + 1, false, false) of
                      NONE => String.extract (bytes, i, NONE)
                    | SOME nextIdx => go nextIdx)
               | 0x9F => (* APC *)
                   (case scanControlString (i, i + 1, false, false) of
                      NONE => String.extract (bytes, i, NONE)
                    | SOME nextIdx => go nextIdx)
               | 0x84 => (wrap := false; lineFeed (); go (i + 1)) (* IND *)
               | 0x85 => (c := 0; wrap := false; lineFeed (); go (i + 1)) (* NEL *)
               | 0x8D => (wrap := false; reverseIndex (); go (i + 1)) (* RI *)
               | _ => go (i + 1))
            else
              let
                val (e, pendOpt) = scanTextRun i
                val () =
                  if e > i then
                    List.app printCluster (Grapheme.clusters (String.substring (bytes, i, e - i)))
                  else ()
              in
                case pendOpt of
                  SOME p => String.extract (bytes, p, NONE)
                | NONE => go e
              end
          end
      val rest = go 0
    in
      {columns = columns, height = height, policy = #policy s,
       cells = snapshotGrid (),
       row = !r, col = !c, wrapPending = !wrap, style = !style, scrolled = !scrolledBy, pending = rest,
       bracketedPaste = !paste, cursorVisible = !visible,
       scrollTop = !scrollTop, scrollBot = !scrollBot,
       savedCursor = !savedCur, altSaved = !altSaved}
    end
end
