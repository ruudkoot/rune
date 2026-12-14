(* Box-table Pretty.doc formatter with Unicode/ASCII fallback and budgets. *)
structure TableFmt :> TABLE_FMT =
struct
  datatype align = AlignLeft | AlignRight

  datatype role =
      RoleBorder
    | RoleHeader
    | RoleType
    | RoleBanner
    | RoleNull
    | RoleNumber
    | RoleText
    | RoleDefault

  type col_meta = {
    name : string,
    ty : string,
    align : align
  }

  type config = {
    ascii : bool,
    maxRows : int,
    maxCols : int,
    maxCellWidth : int,
    showBanner : bool,
    showTypes : bool,
    nullLabel : string
  }

  type input = {
    title : string option,
    columns : col_meta list,
    fds : string list,
    keySummary : string option,
    nrows : int option,
    rows : string option list list
  }

  val defaultConfig : config = {
    ascii = false,
    maxRows = 20,
    maxCols = 12,
    maxCellWidth = 32,
    showBanner = true,
    showTypes = true,
    nullLabel = "NULL"
  }

  val asciiConfig : config = {
    ascii = true,
    maxRows = 20,
    maxCols = 12,
    maxCellWidth = 32,
    showBanner = true,
    showTypes = true,
    nullLabel = "NULL"
  }

  fun alignForType (ty : string) : align =
    case ty of
      "int" => AlignRight
    | "int64" => AlignRight
    | "word" => AlignRight
    | "real" => AlignRight
    | "rational" => AlignRight
    | _ => AlignLeft

  type box_chars = {
    h : string,
    v : string,
    tl : string,
    tr : string,
    bl : string,
    br : string,
    tm : string,
    bm : string,
    lm : string,
    rm : string,
    cross : string,
    ellip : string
  }

  val unicodeBox : box_chars = {
    h = "\226\148\128",
    v = "\226\148\130",
    tl = "\226\148\140",
    tr = "\226\148\144",
    bl = "\226\148\148",
    br = "\226\148\152",
    tm = "\226\148\172",
    bm = "\226\148\180",
    lm = "\226\148\156",
    rm = "\226\148\164",
    cross = "\226\148\188",
    ellip = "\226\128\166"
  }

  val asciiBox : box_chars = {
    h = "-",
    v = "|",
    tl = "+",
    tr = "+",
    bl = "+",
    br = "+",
    tm = "+",
    bm = "+",
    lm = "+",
    rm = "+",
    cross = "+",
    ellip = "..."
  }

  fun repeatStr (s : string, n : int) : string =
    if n <= 0 then ""
    else String.concat (List.tabulate (n, fn _ => s))

  fun spaces (n : int) : string =
    if n <= 0 then "" else CharVector.tabulate (n, fn _ => #" ")

  fun sanitizeSingleLine (s : string) : string =
    let
      val n = String.size s
      val b = CharBuf.new 64
      fun go i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
          in case c of
               #"\n" => CharBuf.pushString (b, "\\n")
             | #"\r" => CharBuf.pushString (b, "\\r")
             | #"\t" => CharBuf.pushString (b, "\\t")
             | _ => CharBuf.pushChar (b, c);
             go (i + 1)
          end
    in
      go 0;
      CharBuf.contents b
    end

  fun clipText (ellip : string, maxW : int, raw : string) : string =
    let
      val s = sanitizeSingleLine raw
      val w = DisplayWidth.columns s
      val limit = Int.max (4, maxW)
    in
      if w <= limit then s
      else
        let
          val ew = DisplayWidth.columns ellip
          val target = Int.max (1, limit - ew)
          val bytes = String.size s
          (* Safe prefix truncation on byte/UTF-8 boundaries. *)
          fun take (i, curW) =
            if i >= bytes then i
            else
              let
                val b = Char.ord (String.sub (s, i))
              in
                if b < 128 then
                  if curW + 1 > target then i else take (i + 1, curW + 1)
                else if b >= 192 then
                  (* Start of multi-byte UTF-8 scalar: count 1 display col conservatively
                     or use DisplayWidth on prefix slice. *)
                  let
                    fun utfLen () =
                      if b < 224 then 2 else if b < 240 then 3 else 4
                    val nextI = Int.min (bytes, i + utfLen ())
                    val subW = DisplayWidth.columns (String.substring (s, 0, nextI))
                  in
                    if subW > target then i else take (nextI, subW)
                  end
                else
                  take (i + 1, curW)
              end
          val cutIdx = take (0, 0)
        in
          String.substring (s, 0, cutIdx) ^ ellip
        end
    end

  fun padDoc (al : align, width : int, r : role, textStr : string) : role Pretty.doc =
    let
      val w = DisplayWidth.columns textStr
      val pad = Int.max (0, width - w)
      val body = Pretty.annotate (r, Pretty.sized (textStr, w))
    in
      case al of
        AlignLeft =>
          if pad = 0 then body else Pretty.concat [body, Pretty.text (spaces pad)]
      | AlignRight =>
          if pad = 0 then body else Pretty.concat [Pretty.text (spaces pad), body]
    end

  fun formatDoc (cfg : config) (inp : input) : role Pretty.doc =
    let
      val box = if #ascii cfg then asciiBox else unicodeBox
      val allCols = #columns inp
      val totalCols = List.length allCols
      val maxCols = Int.max (1, #maxCols cfg)
      val colTrunc = totalCols > maxCols
      val shownCols =
        if colTrunc then List.take (allCols, maxCols) @ [{name = #ellip box, ty = "", align = AlignLeft}]
        else allCols

      val allRows = #rows inp
      val totalRows = case #nrows inp of SOME n => n | NONE => List.length allRows
      val maxRows = Int.max (0, #maxRows cfg)
      val rowTrunc = List.length allRows > maxRows orelse totalRows > maxRows
      val shownRows =
        if List.length allRows > maxRows then List.take (allRows, maxRows)
        else allRows

      val maxCellW = Int.max (4, #maxCellWidth cfg)
      val nullLabel = #nullLabel cfg

      fun projectRow (cells : string option list) : (string * role * align) list =
        let
          fun takeCols (_, [], _) = []
            | takeCols (i, col :: cols, cs) =
                if colTrunc andalso i = maxCols then
                  [(#ellip box, RoleBanner, AlignLeft)]
                else
                  let
                    val (cellOpt, restCs) =
                      case cs of
                        [] => (NONE, [])
                      | c :: cr => (c, cr)
                    val (txt, r) =
                      case cellOpt of
                        NONE => (clipText (#ellip box, maxCellW, nullLabel), RoleNull)
                      | SOME raw =>
                          let
                            val r0 =
                              case #align col of
                                AlignRight => RoleNumber
                              | AlignLeft => RoleText
                          in
                            (clipText (#ellip box, maxCellW, raw), r0)
                          end
                  in
                    (txt, r, #align col) :: takeCols (i + 1, cols, restCs)
                  end
        in
          takeCols (0, shownCols, cells)
        end

      val projRows = List.map projectRow shownRows
      val colHeaders = List.map (fn c => clipText (#ellip box, maxCellW, #name c)) shownCols
      val colTypes = List.map (fn c => clipText (#ellip box, maxCellW, #ty c)) shownCols

      (* Compute column widths across header, optional types, and visible rows. *)
      val initWidths =
        ListPair.map (fn (h, t) =>
          let val tw = if #showTypes cfg then DisplayWidth.columns t else 0
          in Int.max (1, Int.max (DisplayWidth.columns h, tw)) end) (colHeaders, colTypes)

      fun maxWidths (rowCells, widths) =
        ListPair.map (fn ((txt, _, _), w) => Int.max (w, DisplayWidth.columns txt)) (rowCells, widths)

      val widths = List.foldl maxWidths initWidths projRows

      fun borderLine (leftC : string, midC : string, rightC : string) : role Pretty.doc =
        let
          val segs = List.map (fn w => repeatStr (#h box, w + 2)) widths
          val totalW = List.foldl (fn (w, acc) => acc + w + 3) 1 widths
          val lineStr = leftC ^ String.concatWith midC segs ^ rightC
        in
          Pretty.annotate (RoleBorder, Pretty.sized (lineStr, totalW))
        end

      val bar = Pretty.annotate (RoleBorder, Pretty.sized (#v box, 1))

      fun makeRow (cells : role Pretty.doc list) : role Pretty.doc =
        let
          fun join [] = [bar]
            | join (c :: cs) = bar :: Pretty.text " " :: c :: Pretty.text " " :: join cs
        in
          Pretty.concat (join cells)
        end

      val headerRow =
        makeRow (ListPair.map (fn ((h, c), w) =>
          padDoc (#align c, w, RoleHeader, h)) (ListPair.zip (colHeaders, shownCols), widths))

      val typeRow =
        makeRow (ListPair.map (fn ((t, c), w) =>
          padDoc (#align c, w, RoleType, t)) (ListPair.zip (colTypes, shownCols), widths))

      val dataRows =
        List.map (fn row =>
          makeRow (ListPair.map (fn ((txt, r, al), w) =>
            padDoc (al, w, r, txt)) (row, widths))) projRows

      val bannerDocs =
        if not (#showBanner cfg) then []
        else
          let
            val titlePart =
              case #title inp of
                SOME t => t ^ " "
              | NONE => ""
            val shapeLine =
              Pretty.annotate (RoleBanner,
                Pretty.text (titlePart ^ "(" ^ Int.toString totalRows ^ " rows x "
                             ^ Int.toString totalCols ^ " cols)"))
            val keyDocs =
              case #keySummary inp of
                SOME ks => [Pretty.annotate (RoleBanner, Pretty.text ("keys: " ^ ks))]
              | NONE => []
            val fdDocs =
              if List.null (#fds inp) then []
              else [Pretty.annotate (RoleBanner,
                      Pretty.text ("fds: " ^ String.concatWith "; " (#fds inp)))]
          in
            [shapeLine] @ keyDocs @ fdDocs
          end

      val tableDocs =
        if List.null shownCols then
          [Pretty.annotate (RoleBanner, Pretty.text "(empty schema)")]
        else
          let
            val top = borderLine (#tl box, #tm box, #tr box)
            val mid = borderLine (#lm box, #cross box, #rm box)
            val bot = borderLine (#bl box, #bm box, #br box)
            val headPart =
              if #showTypes cfg then [top, headerRow, typeRow, mid]
              else [top, headerRow, mid]
            val bodyPart =
              if List.null dataRows then
                []
              else
                dataRows
            val footTrunc =
              if rowTrunc orelse colTrunc then
                [Pretty.annotate (RoleBanner,
                  Pretty.text (#ellip box ^ " (showing " ^ Int.toString (List.length shownRows)
                               ^ " of " ^ Int.toString totalRows ^ " rows, "
                               ^ Int.toString (if colTrunc then maxCols else totalCols)
                               ^ " of " ^ Int.toString totalCols ^ " cols)"))]
              else []
          in
            headPart @ bodyPart @ [bot] @ footTrunc
          end

      val allLines = bannerDocs @ tableDocs
      fun joinLines [] = []
        | joinLines [d] = [d]
        | joinLines (d :: ds) = d :: Pretty.hardline :: joinLines ds
    in
      Pretty.concat (joinLines allLines)
    end

  fun formatString (cfg : config) (inp : input) : string =
    Pretty.render 10000 (formatDoc cfg inp)

  fun roleAnsiStart (r : role) : string =
    case r of
      RoleBorder => "\027[2m"
    | RoleHeader => "\027[1m"
    | RoleType => "\027[2m"
    | RoleBanner => "\027[36m"
    | RoleNull => "\027[2m"
    | RoleNumber => "\027[33m"
    | RoleText => ""
    | RoleDefault => ""

  fun roleAnsiEnd (r : role) : string =
    case r of
      RoleText => ""
    | RoleDefault => ""
    | _ => "\027[0m"

  fun formatAnsi (cfg : config) (inp : input) : string =
    Pretty.renderWith {width = 10000, start = roleAnsiStart, finish = roleAnsiEnd} (formatDoc cfg inp)
end
