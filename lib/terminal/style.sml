(* Style: SGR escapes, the depth of colour, and when to style.

   Implements: STYLE *)
structure Style :> STYLE =
struct
  datatype color = Default | Ansi of int | Indexed of int | Rgb of int * int * int
  type style = {fg : color, bg : color, bold : bool, faint : bool, italic : bool,
                underline : bool, reverse : bool, struck : bool}

  val plain : style = {fg = Default, bg = Default, bold = false, faint = false, italic = false,
                       underline = false, reverse = false, struck = false}

  fun clamp (x, lo, hi) = Int.max (lo, Int.min (x, hi))

  fun colorParameters (base, c) =
    case c of
      Default => []
    | Ansi n =>
        let val k = clamp (n, 0, 15)
        in if k < 8 then [Int.toString (base + k)] else [Int.toString (base + 60 + k - 8)] end
    | Indexed n => [Int.toString (base + 8), "5", Int.toString (clamp (n, 0, 255))]
    | Rgb (r, g, b) =>
        [Int.toString (base + 8), "2",
         Int.toString (clamp (r, 0, 255)),
         Int.toString (clamp (g, 0, 255)),
         Int.toString (clamp (b, 0, 255))]

  fun sgr ({fg, bg, bold, faint, italic, underline, reverse, struck} : style) =
    let
      fun flag (true, p) = [p]
        | flag (false, _) = []
      val ps = List.concat [flag (bold, "1"), flag (faint, "2"), flag (italic, "3"), flag (underline, "4"),
                            flag (reverse, "7"), flag (struck, "9"), colorParameters (30, fg), colorParameters (40, bg)]
    in
      "\027[" ^ String.concatWith ";" ("0" :: ps) ^ "m"
    end

  fun change (a : style, b : style) = if a = b then "" else sgr b

  datatype sgr_param = Single of int | Colon of int option list

  val maxParam = 1000000

  fun parseDigits (s : string) : int option option =
    if s = "" then SOME NONE
    else
      let
        val len = String.size s
        fun go (i, acc) =
          if i >= len then SOME (SOME acc)
          else
            let val c = String.sub (s, i)
            in
              if Char.isDigit c then
                let
                  val d = Char.ord c - Char.ord #"0"
                  val acc' = if acc >= maxParam then maxParam else Int.min (maxParam, acc * 10 + d)
                in go (i + 1, acc') end
              else NONE
            end
      in
        go (0, 0)
      end

  fun parseField (f : string) : sgr_param option =
    if CharVector.exists (fn c => c = #":") f then
      let
        fun subs ([], acc) = SOME (Colon (List.rev acc))
          | subs (sub :: rest, acc) =
              case parseDigits sub of
                NONE => NONE
              | SOME v => subs (rest, v :: acc)
      in
        subs (String.fields (fn c => c = #":") f, [])
      end
    else
      case parseDigits f of
        NONE => NONE
      | SOME NONE => SOME (Single 0)
      | SOME (SOME n) => SOME (Single n)

  fun parameters text =
    let
      fun parseAll [] = []
        | parseAll (f :: fs) =
            case parseField f of
              SOME p => p :: parseAll fs
            | NONE => []
      val ps = parseAll (String.fields (fn c => c = #";") text)
      fun validByte x = x >= 0 andalso x < 256
      fun go ([], s) = s
        | go (param :: rest, s : style) =
            let
              fun set f = go (rest, f s)
              fun fg c = {fg = c, bg = #bg s, bold = #bold s, faint = #faint s, italic = #italic s,
                          underline = #underline s, reverse = #reverse s, struck = #struck s}
              fun bg c = {fg = #fg s, bg = c, bold = #bold s, faint = #faint s, italic = #italic s,
                          underline = #underline s, reverse = #reverse s, struck = #struck s}
              fun setUnderline u =
                {fg = #fg s, bg = #bg s, bold = #bold s, faint = #faint s, italic = #italic s,
                 underline = u, reverse = #reverse s, struck = #struck s}
              fun extended (rest, put) =
                case rest of
                  Single 5 :: Single n :: more =>
                    if validByte n then go (more, put (Indexed n)) else go (more, s)
                | Single 2 :: Single r :: Single g :: Single b :: more =>
                    if validByte r andalso validByte g andalso validByte b then go (more, put (Rgb (r, g, b)))
                    else go (more, s)
                | _ => s
              fun applyColon subs =
                let
                  fun applyExt (put, tail) =
                    case tail of
                      SOME 5 :: SOME n :: _ =>
                        if validByte n then put (Indexed n) else s
                    | SOME 2 :: _ :: SOME r :: SOME g :: SOME b :: _ =>
                        if validByte r andalso validByte g andalso validByte b then put (Rgb (r, g, b)) else s
                    | [SOME 2, SOME r, SOME g, SOME b] =>
                        if validByte r andalso validByte g andalso validByte b then put (Rgb (r, g, b)) else s
                    | _ => s
                in
                  case subs of
                    SOME 38 :: tail => go (rest, applyExt (fg, tail))
                  | SOME 48 :: tail => go (rest, applyExt (bg, tail))
                  | SOME 4 :: SOME 0 :: _ => go (rest, setUnderline false)
                  | SOME 4 :: SOME k :: _ =>
                      if k >= 1 andalso k <= 5 then go (rest, setUnderline true) else go (rest, s)
                  | SOME 4 :: NONE :: _ => go (rest, setUnderline true)
                  | _ => go (rest, s)
                end
            in
              case param of
                Colon subs => applyColon subs
              | Single p =>
                  (case p of
                     0 => go (rest, plain)
                   | 1 => set (fn {fg, bg, faint, italic, underline, reverse, struck, ...} =>
                                 {fg = fg, bg = bg, bold = true, faint = faint, italic = italic,
                                  underline = underline, reverse = reverse, struck = struck})
                   | 2 => set (fn {fg, bg, bold, italic, underline, reverse, struck, ...} =>
                                 {fg = fg, bg = bg, bold = bold, faint = true, italic = italic,
                                  underline = underline, reverse = reverse, struck = struck})
                   | 3 => set (fn {fg, bg, bold, faint, underline, reverse, struck, ...} =>
                                 {fg = fg, bg = bg, bold = bold, faint = faint, italic = true,
                                  underline = underline, reverse = reverse, struck = struck})
                   | 4 => go (rest, setUnderline true)
                   | 7 => set (fn {fg, bg, bold, faint, italic, underline, struck, ...} =>
                                 {fg = fg, bg = bg, bold = bold, faint = faint, italic = italic,
                                  underline = underline, reverse = true, struck = struck})
                   | 9 => set (fn {fg, bg, bold, faint, italic, underline, reverse, ...} =>
                                 {fg = fg, bg = bg, bold = bold, faint = faint, italic = italic,
                                  underline = underline, reverse = reverse, struck = true})
                   | 22 => set (fn {fg, bg, italic, underline, reverse, struck, ...} =>
                                  {fg = fg, bg = bg, bold = false, faint = false, italic = italic,
                                   underline = underline, reverse = reverse, struck = struck})
                   | 23 => set (fn {fg, bg, bold, faint, underline, reverse, struck, ...} =>
                                  {fg = fg, bg = bg, bold = bold, faint = faint, italic = false,
                                   underline = underline, reverse = reverse, struck = struck})
                   | 24 => go (rest, setUnderline false)
                   | 27 => set (fn {fg, bg, bold, faint, italic, underline, struck, ...} =>
                                  {fg = fg, bg = bg, bold = bold, faint = faint, italic = italic,
                                   underline = underline, reverse = false, struck = struck})
                   | 29 => set (fn {fg, bg, bold, faint, italic, underline, reverse, ...} =>
                                  {fg = fg, bg = bg, bold = bold, faint = faint, italic = italic,
                                   underline = underline, reverse = reverse, struck = false})
                   | 38 => extended (rest, fg)
                   | 48 => extended (rest, bg)
                   | 39 => go (rest, fg Default)
                   | 49 => go (rest, bg Default)
                   | _ =>
                       if p >= 30 andalso p <= 37 then go (rest, fg (Ansi (p - 30)))
                       else if p >= 90 andalso p <= 97 then go (rest, fg (Ansi (p - 90 + 8)))
                       else if p >= 40 andalso p <= 47 then go (rest, bg (Ansi (p - 40)))
                       else if p >= 100 andalso p <= 107 then go (rest, bg (Ansi (p - 100 + 8)))
                       else go (rest, s))
            end
    in
      go (ps, plain)
    end

  datatype depth = Mono | Colors16 | Colors256 | TrueColor

  fun env name = case OS.Process.getEnv name of SOME v => v | NONE => ""

  fun depth () =
    if env "NO_COLOR" <> "" then Mono
    else if env "COLORTERM" = "truecolor" orelse env "COLORTERM" = "24bit" then TrueColor
    else if String.isSuffix "256color" (env "TERM") then Colors256
    else Colors16

  (* xterm's levels of the 6x6x6 cube, and its 16 colours *)
  val levels = Vector.fromList [0, 95, 135, 175, 215, 255]
  val sixteen = Vector.fromList [(0, 0, 0), (205, 0, 0), (0, 205, 0), (205, 205, 0), (0, 0, 238), (205, 0, 205),
                                 (0, 205, 205), (229, 229, 229), (127, 127, 127), (255, 0, 0), (0, 255, 0),
                                 (255, 255, 0), (92, 92, 255), (255, 0, 255), (0, 255, 255), (255, 255, 255)]

  fun rgbOf n =
    let val n = clamp (n, 0, 255)
    in
      if n < 16 then Vector.sub (sixteen, n)
      else if n < 232 then
        let val k = n - 16
        in (Vector.sub (levels, k div 36), Vector.sub (levels, k div 6 mod 6), Vector.sub (levels, k mod 6)) end
      else let val v = 8 + 10 * (n - 232) in (v, v, v) end
    end

  fun clampRgb (r, g, b) = (clamp (r, 0, 255), clamp (g, 0, 255), clamp (b, 0, 255))

  fun distance ((r, g, b), (r', g', b')) =
    let val (dr, dg, db) = (r - r', g - g', b - b') in dr * dr + dg * dg + db * db end

  (* the nearest of the indices from..to *)
  fun nearest (rgb, from, to) =
    let
      fun go (i, best, d) =
        if i > to then best
        else let val d' = distance (rgb, rgbOf i) in if d' < d then go (i + 1, i, d') else go (i + 1, best, d) end
    in
      go (from + 1, from, distance (rgb, rgbOf from))
    end

  fun colorAt (d, c) =
    case (d, c) of
      (Mono, _) => Default
    | (_, Default) => Default
    | (TrueColor, Ansi n) => Ansi (clamp (n, 0, 15))
    | (TrueColor, Indexed n) => Indexed (clamp (n, 0, 255))
    | (TrueColor, Rgb rgb) => Rgb (clampRgb rgb)
    | (Colors256, Rgb rgb) => Indexed (nearest (clampRgb rgb, 16, 255))
    | (Colors256, Indexed n) => Indexed (clamp (n, 0, 255))
    | (Colors256, Ansi n) => Ansi (clamp (n, 0, 15))
    | (Colors16, Rgb rgb) => Ansi (nearest (clampRgb rgb, 0, 15))
    | (Colors16, Indexed n) =>
        let val k = clamp (n, 0, 255)
        in Ansi (if k < 16 then k else nearest (rgbOf k, 0, 15)) end
    | (Colors16, Ansi n) => Ansi (clamp (n, 0, 15))

  fun downgrade d ({fg, bg, bold, faint, italic, underline, reverse, struck} : style) =
    {fg = colorAt (d, fg), bg = colorAt (d, bg), bold = bold, faint = faint, italic = italic,
     underline = underline, reverse = reverse, struck = struck}

  datatype choice = Always | Never | Auto

  fun truthy v = v <> "" andalso v <> "0" andalso v <> "false"

  fun onWindows () =
    List.exists (fn (k, v) => k = "sysname" andalso v = "Windows") (Posix.ProcEnv.uname ())
    handle _ => false

  fun enabled (choice, isTerminal) =
    case choice of
      Always => true
    | Never => false
    | Auto =>
        let val dumb = env "TERM" = "dumb" orelse (env "TERM" = "" andalso not (onWindows ()))
        in
          if env "NO_COLOR" <> "" then isTerminal andalso not dumb
          else if truthy (env "FORCE_COLOR") orelse truthy (env "CLICOLOR_FORCE") then true
          else if env "CLICOLOR" = "0" then false
          else if dumb then false
          else isTerminal
        end
end
