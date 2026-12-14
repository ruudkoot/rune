(* W3C SVG 1.1 and SVG 2 path data parsing, formatting, curve algebra, and
   shape-to-path constructors (docs/plans/lib/svg.md, M6). *)

(* Implements: SVG_PATH *)
structure SvgPath : SVG_PATH =
struct
  datatype cmd =
      MoveTo of {rel : bool, pt : Geom2d.point}
    | LineTo of {rel : bool, pt : Geom2d.point}
    | HorizTo of {rel : bool, x : real}
    | VertTo of {rel : bool, y : real}
    | CubicTo of {rel : bool, c1 : Geom2d.point, c2 : Geom2d.point, pt : Geom2d.point}
    | SmoothCubicTo of {rel : bool, c2 : Geom2d.point, pt : Geom2d.point}
    | QuadTo of {rel : bool, c : Geom2d.point, pt : Geom2d.point}
    | SmoothQuadTo of {rel : bool, pt : Geom2d.point}
    | ArcTo of {
        rel : bool, rx : real, ry : real, xAxisRotation : real,
        largeArc : bool, sweep : bool, pt : Geom2d.point
      }
    | ClosePath

  type t = cmd list

  exception PathError of {offset : int, message : string}

  (* ---- Internal geometry helpers ---- *)

  fun addPt ({x = x1, y = y1} : Geom2d.point, {x = x2, y = y2} : Geom2d.point) : Geom2d.point =
    {x = x1 + x2, y = y1 + y2}

  fun diffPt ({x = x1, y = y1} : Geom2d.point, {x = x2, y = y2} : Geom2d.point) : Geom2d.point =
    {x = x1 - x2, y = y1 - y2}

  fun samePt ({x = x1, y = y1} : Geom2d.point, {x = x2, y = y2} : Geom2d.point) : bool =
    Real.== (x1, x2) andalso Real.== (y1, y2)

  fun absPt (rel : bool, cur : Geom2d.point, p : Geom2d.point) : Geom2d.point =
    if rel then addPt (cur, p) else p

  fun reflectCtrl (cur : Geom2d.point, NONE) : Geom2d.point = cur
    | reflectCtrl (cur, SOME c) =
        {x = 2.0 * #x cur - #x c, y = 2.0 * #y cur - #y c}

  (* ---- Deterministic character-level state-machine parser ---- *)

  fun isWsp (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  fun isDigit (c : char) : bool =
    c >= #"0" andalso c <= #"9"

  fun canStartNumber (c : char) : bool =
    isDigit c orelse c = #"-" orelse c = #"+" orelse c = #"."

  fun skipWsp (s : string, i : int) : int =
    let
      val len = String.size s
      fun go k =
        if k < len andalso isWsp (String.sub (s, k)) then go (k + 1)
        else k
    in
      go i
    end

  fun skipOptCommaWsp (s : string, i : int) : int * bool =
    let
      val len = String.size s
      val j = skipWsp (s, i)
    in
      if j < len andalso String.sub (s, j) = #"," then
        (skipWsp (s, j + 1), true)
      else
        (j, false)
    end

  fun skipDigits (s : string, i : int) : int =
    let
      val len = String.size s
      fun go k =
        if k < len andalso isDigit (String.sub (s, k)) then go (k + 1)
        else k
    in
      go i
    end

  fun scanNumber (s : string, i : int) : real * int =
    let
      val len = String.size s
    in
      if i >= len then
        raise PathError {offset = i, message = "unexpected end of path data while reading number"}
      else
        let
          val c0 = String.sub (s, i)
          val (neg, i1) =
            if c0 = #"-" then (true, i + 1)
            else if c0 = #"+" then (false, i + 1)
            else (false, i)
          val intStart = i1
          val intEnd = skipDigits (s, intStart)
          val intLen = intEnd - intStart
          val (fracStart, fracEnd) =
            if intEnd < len andalso String.sub (s, intEnd) = #"." then
              let val fs = intEnd + 1
              in (fs, skipDigits (s, fs)) end
            else
              (intEnd, intEnd)
          val fracLen = fracEnd - fracStart
        in
          if intLen = 0 andalso fracLen = 0 then
            raise PathError {offset = i, message = "expected number in path data"}
          else
            let
              val (hasExp, expNeg, expStart, expEnd, endPos) =
                if fracEnd < len
                   andalso (String.sub (s, fracEnd) = #"e"
                            orelse String.sub (s, fracEnd) = #"E") then
                  let
                    val e1 = fracEnd + 1
                    val (eNeg, e2) =
                      if e1 < len andalso String.sub (s, e1) = #"-" then (true, e1 + 1)
                      else if e1 < len andalso String.sub (s, e1) = #"+" then (false, e1 + 1)
                      else (false, e1)
                    val e3 = skipDigits (s, e2)
                  in
                    if e3 > e2 then (true, eNeg, e2, e3, e3)
                    else (false, false, fracEnd, fracEnd, fracEnd)
                  end
                else
                  (false, false, fracEnd, fracEnd, fracEnd)
              val intPart =
                if intLen > 0 then String.substring (s, intStart, intLen)
                else "0"
              val fracPart =
                if fracLen > 0 then "." ^ String.substring (s, fracStart, fracLen)
                else ""
              val expPart =
                if hasExp then
                  "e" ^ (if expNeg then "~" else "")
                  ^ String.substring (s, expStart, expEnd - expStart)
                else ""
              val smlStr = (if neg then "~" else "") ^ intPart ^ fracPart ^ expPart
            in
              case Real.fromString smlStr of
                SOME v =>
                  if Real.isFinite v then (v, endPos)
                  else raise PathError {offset = i, message = "non-finite number in path data"}
              | NONE =>
                  raise PathError {offset = i, message = "invalid number in path data"}
            end
        end
    end

  fun scanNextNumber (s : string, i : int) : real * int =
    let val (j, _) = skipOptCommaWsp (s, i)
    in scanNumber (s, j) end

  (* Single-bit flag scanner for SVG elliptical arc large-arc-flag and sweep-flag:
     consumes exactly one '0' or '1' character without requiring trailing whitespace. *)
  fun scanFlag (s : string, i : int) : bool * int =
    let
      val (j, _) = skipOptCommaWsp (s, i)
      val len = String.size s
    in
      if j >= len then
        raise PathError {offset = j, message = "unexpected end of path data while reading arc flag"}
      else
        case String.sub (s, j) of
          #"0" => (false, j + 1)
        | #"1" => (true, j + 1)
        | c =>
            raise PathError {
              offset = j,
              message = "expected arc flag '0' or '1', found '" ^ String.str c ^ "'"
            }
    end

  fun scanPointFirst (s : string, i : int) : Geom2d.point * int =
    let
      val (x, i1) = scanNumber (s, i)
      val (y, i2) = scanNextNumber (s, i1)
    in
      ({x = x, y = y}, i2)
    end

  fun scanPointNext (s : string, i : int) : Geom2d.point * int =
    let
      val (x, i1) = scanNextNumber (s, i)
      val (y, i2) = scanNextNumber (s, i1)
    in
      ({x = x, y = y}, i2)
    end

  fun parse (s : string) : t =
    let
      val len = String.size s

      fun readOneArg (cmdChar : char, i : int) : cmd * int =
        case cmdChar of
          #"M" => let val (p, i1) = scanPointFirst (s, i) in (MoveTo {rel = false, pt = p}, i1) end
        | #"m" => let val (p, i1) = scanPointFirst (s, i) in (MoveTo {rel = true, pt = p}, i1) end
        | #"L" => let val (p, i1) = scanPointFirst (s, i) in (LineTo {rel = false, pt = p}, i1) end
        | #"l" => let val (p, i1) = scanPointFirst (s, i) in (LineTo {rel = true, pt = p}, i1) end
        | #"H" => let val (x, i1) = scanNumber (s, i) in (HorizTo {rel = false, x = x}, i1) end
        | #"h" => let val (x, i1) = scanNumber (s, i) in (HorizTo {rel = true, x = x}, i1) end
        | #"V" => let val (y, i1) = scanNumber (s, i) in (VertTo {rel = false, y = y}, i1) end
        | #"v" => let val (y, i1) = scanNumber (s, i) in (VertTo {rel = true, y = y}, i1) end
        | #"C" =>
            let
              val (c1, i1) = scanPointFirst (s, i)
              val (c2, i2) = scanPointNext (s, i1)
              val (pt, i3) = scanPointNext (s, i2)
            in (CubicTo {rel = false, c1 = c1, c2 = c2, pt = pt}, i3) end
        | #"c" =>
            let
              val (c1, i1) = scanPointFirst (s, i)
              val (c2, i2) = scanPointNext (s, i1)
              val (pt, i3) = scanPointNext (s, i2)
            in (CubicTo {rel = true, c1 = c1, c2 = c2, pt = pt}, i3) end
        | #"S" =>
            let
              val (c2, i1) = scanPointFirst (s, i)
              val (pt, i2) = scanPointNext (s, i1)
            in (SmoothCubicTo {rel = false, c2 = c2, pt = pt}, i2) end
        | #"s" =>
            let
              val (c2, i1) = scanPointFirst (s, i)
              val (pt, i2) = scanPointNext (s, i1)
            in (SmoothCubicTo {rel = true, c2 = c2, pt = pt}, i2) end
        | #"Q" =>
            let
              val (c, i1) = scanPointFirst (s, i)
              val (pt, i2) = scanPointNext (s, i1)
            in (QuadTo {rel = false, c = c, pt = pt}, i2) end
        | #"q" =>
            let
              val (c, i1) = scanPointFirst (s, i)
              val (pt, i2) = scanPointNext (s, i1)
            in (QuadTo {rel = true, c = c, pt = pt}, i2) end
        | #"T" => let val (p, i1) = scanPointFirst (s, i) in (SmoothQuadTo {rel = false, pt = p}, i1) end
        | #"t" => let val (p, i1) = scanPointFirst (s, i) in (SmoothQuadTo {rel = true, pt = p}, i1) end
        | #"A" =>
            let
              val (rx, i1) = scanNumber (s, i)
              val (ry, i2) = scanNextNumber (s, i1)
              val (rot, i3) = scanNextNumber (s, i2)
              val (la, i4) = scanFlag (s, i3)
              val (sw, i5) = scanFlag (s, i4)
              val (pt, i6) = scanPointNext (s, i5)
            in
              (ArcTo {rel = false, rx = rx, ry = ry, xAxisRotation = rot,
                      largeArc = la, sweep = sw, pt = pt}, i6)
            end
        | #"a" =>
            let
              val (rx, i1) = scanNumber (s, i)
              val (ry, i2) = scanNextNumber (s, i1)
              val (rot, i3) = scanNextNumber (s, i2)
              val (la, i4) = scanFlag (s, i3)
              val (sw, i5) = scanFlag (s, i4)
              val (pt, i6) = scanPointNext (s, i5)
            in
              (ArcTo {rel = true, rx = rx, ry = ry, xAxisRotation = rot,
                      largeArc = la, sweep = sw, pt = pt}, i6)
            end
        | _ =>
            raise PathError {offset = i, message = "unexpected path command"}

      fun contChar #"M" = #"L"
        | contChar #"m" = #"l"
        | contChar c = c

      fun readCont (c : char, i : int, acc : cmd list) : cmd list * int =
        let
          val (j, sawComma) = skipOptCommaWsp (s, i)
        in
          if j >= len then
            if sawComma then
              raise PathError {offset = i, message = "trailing comma in path data"}
            else
              (acc, j)
          else if canStartNumber (String.sub (s, j)) then
            let val (cmdVal, iNext) = readOneArg (c, j)
            in readCont (c, iNext, cmdVal :: acc) end
          else if sawComma then
            raise PathError {offset = j, message = "expected number after comma in path data"}
          else
            (acc, j)
        end

      fun isValidCmd (c : char) : bool =
        case c of
          #"M" => true | #"m" => true
        | #"L" => true | #"l" => true
        | #"H" => true | #"h" => true
        | #"V" => true | #"v" => true
        | #"C" => true | #"c" => true
        | #"S" => true | #"s" => true
        | #"Q" => true | #"q" => true
        | #"T" => true | #"t" => true
        | #"A" => true | #"a" => true
        | #"Z" => true | #"z" => true
        | _ => false

      fun cmdLoop (i : int, first : bool, acc : cmd list) : t =
        let val j = skipWsp (s, i)
        in
          if j >= len then List.rev acc
          else
            let val c = String.sub (s, j)
            in
              if not (isValidCmd c) then
                raise PathError {
                  offset = j,
                  message = "unexpected character '" ^ String.str c ^ "': expected path command"
                }
              else if first andalso c <> #"M" andalso c <> #"m" then
                raise PathError {
                  offset = j,
                  message = "path data must start with 'M' or 'm', found '" ^ String.str c ^ "'"
                }
              else if c = #"Z" orelse c = #"z" then
                cmdLoop (j + 1, false, ClosePath :: acc)
              else
                let
                  val argStart = skipWsp (s, j + 1)
                  val (firstCmd, i1) = readOneArg (c, argStart)
                  val (acc1, i2) = readCont (contChar c, i1, firstCmd :: acc)
                in
                  cmdLoop (i2, false, acc1)
                end
            end
        end
    in
      cmdLoop (0, true, [])
    end

  (* ---- Serialization ---- *)

  fun fmtPt (f : real -> string) ({x, y} : Geom2d.point) : string =
    f x ^ " " ^ f y

  fun cmdToString (f : real -> string) (c : cmd) : string =
    case c of
      MoveTo {rel, pt} => (if rel then "m " else "M ") ^ fmtPt f pt
    | LineTo {rel, pt} => (if rel then "l " else "L ") ^ fmtPt f pt
    | HorizTo {rel, x} => (if rel then "h " else "H ") ^ f x
    | VertTo {rel, y} => (if rel then "v " else "V ") ^ f y
    | CubicTo {rel, c1, c2, pt} =>
        (if rel then "c " else "C ") ^ fmtPt f c1 ^ " " ^ fmtPt f c2 ^ " " ^ fmtPt f pt
    | SmoothCubicTo {rel, c2, pt} =>
        (if rel then "s " else "S ") ^ fmtPt f c2 ^ " " ^ fmtPt f pt
    | QuadTo {rel, c, pt} =>
        (if rel then "q " else "Q ") ^ fmtPt f c ^ " " ^ fmtPt f pt
    | SmoothQuadTo {rel, pt} =>
        (if rel then "t " else "T ") ^ fmtPt f pt
    | ArcTo {rel, rx, ry, xAxisRotation, largeArc, sweep, pt} =>
        (if rel then "a " else "A ") ^ f rx ^ " " ^ f ry ^ " " ^ f xAxisRotation
        ^ " " ^ (if largeArc then "1" else "0")
        ^ " " ^ (if sweep then "1" else "0")
        ^ " " ^ fmtPt f pt
    | ClosePath => "Z"

  fun toString (path : t) : string =
    String.concatWith " " (List.map (cmdToString SvgNum.format) path)

  fun toCompactString {precision} (path : t) : string =
    let
      val f = SvgNum.formatWith precision

      fun pushNum (tok : string, (hasPrev : bool, chunks : string list)) : bool * string list =
        let
          val needSpace =
            hasPrev andalso not (String.size tok > 0 andalso String.sub (tok, 0) = #"-")
        in
          if needSpace then (true, tok :: " " :: chunks)
          else (true, tok :: chunks)
        end

      fun pushPt ({x, y} : Geom2d.point, st) =
        pushNum (f y, pushNum (f x, st))

      fun pushCmdHeader (letter : char, allowElide : bool, cont : char option, hasPrev, chunks) =
        if allowElide andalso cont = SOME letter then
          (hasPrev, chunks)
        else
          (false, String.str letter :: chunks)

      fun go ([], _, _, chunks) = String.concat (List.rev chunks)
        | go (c :: rest, cont, hasPrev, chunks) =
            case c of
              MoveTo {rel, pt} =>
                let
                  val letter = if rel then #"m" else #"M"
                  val nextCont = SOME (if rel then #"l" else #"L")
                  val (hp0, ch0) = pushCmdHeader (letter, false, cont, hasPrev, chunks)
                  val (hp1, ch1) = pushPt (pt, (hp0, ch0))
                in
                  go (rest, nextCont, hp1, ch1)
                end
            | LineTo {rel, pt} =>
                let
                  val letter = if rel then #"l" else #"L"
                  val (hp0, ch0) = pushCmdHeader (letter, true, cont, hasPrev, chunks)
                  val (hp1, ch1) = pushPt (pt, (hp0, ch0))
                in
                  go (rest, SOME letter, hp1, ch1)
                end
            | HorizTo {rel, x} =>
                let
                  val letter = if rel then #"h" else #"H"
                  val (hp0, ch0) = pushCmdHeader (letter, true, cont, hasPrev, chunks)
                  val (hp1, ch1) = pushNum (f x, (hp0, ch0))
                in
                  go (rest, SOME letter, hp1, ch1)
                end
            | VertTo {rel, y} =>
                let
                  val letter = if rel then #"v" else #"V"
                  val (hp0, ch0) = pushCmdHeader (letter, true, cont, hasPrev, chunks)
                  val (hp1, ch1) = pushNum (f y, (hp0, ch0))
                in
                  go (rest, SOME letter, hp1, ch1)
                end
            | CubicTo {rel, c1, c2, pt} =>
                let
                  val letter = if rel then #"c" else #"C"
                  val (hp0, ch0) = pushCmdHeader (letter, true, cont, hasPrev, chunks)
                  val st1 = pushPt (c1, (hp0, ch0))
                  val st2 = pushPt (c2, st1)
                  val (hp1, ch1) = pushPt (pt, st2)
                in
                  go (rest, SOME letter, hp1, ch1)
                end
            | SmoothCubicTo {rel, c2, pt} =>
                let
                  val letter = if rel then #"s" else #"S"
                  val (hp0, ch0) = pushCmdHeader (letter, true, cont, hasPrev, chunks)
                  val st1 = pushPt (c2, (hp0, ch0))
                  val (hp1, ch1) = pushPt (pt, st1)
                in
                  go (rest, SOME letter, hp1, ch1)
                end
            | QuadTo {rel, c, pt} =>
                let
                  val letter = if rel then #"q" else #"Q"
                  val (hp0, ch0) = pushCmdHeader (letter, true, cont, hasPrev, chunks)
                  val st1 = pushPt (c, (hp0, ch0))
                  val (hp1, ch1) = pushPt (pt, st1)
                in
                  go (rest, SOME letter, hp1, ch1)
                end
            | SmoothQuadTo {rel, pt} =>
                let
                  val letter = if rel then #"t" else #"T"
                  val (hp0, ch0) = pushCmdHeader (letter, true, cont, hasPrev, chunks)
                  val (hp1, ch1) = pushPt (pt, (hp0, ch0))
                in
                  go (rest, SOME letter, hp1, ch1)
                end
            | ArcTo {rel, rx, ry, xAxisRotation, largeArc, sweep, pt} =>
                let
                  val letter = if rel then #"a" else #"A"
                  val (hp0, ch0) = pushCmdHeader (letter, true, cont, hasPrev, chunks)
                  val st1 = pushNum (f rx, (hp0, ch0))
                  val st2 = pushNum (f ry, st1)
                  val st3 = pushNum (f xAxisRotation, st2)
                  val st4 = pushNum (if largeArc then "1" else "0", st3)
                  val st5 = pushNum (if sweep then "1" else "0", st4)
                  val (hp1, ch1) = pushPt (pt, st5)
                in
                  go (rest, SOME letter, hp1, ch1)
                end
            | ClosePath =>
                go (rest, NONE, false, "Z" :: chunks)
    in
      go (path, NONE, false, [])
    end

  (* ---- Coordinate and shorthand normalization ---- *)

  fun toAbsolute (path : t) : t =
    let
      fun go ([], _, _, acc) = List.rev acc
        | go (c :: rest, cur : Geom2d.point, start : Geom2d.point, acc) =
            case c of
              MoveTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, p, MoveTo {rel = false, pt = p} :: acc) end
            | LineTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, start, LineTo {rel = false, pt = p} :: acc) end
            | HorizTo {rel, x} =>
                let
                  val ax = if rel then #x cur + x else x
                  val p = {x = ax, y = #y cur}
                in go (rest, p, start, HorizTo {rel = false, x = ax} :: acc) end
            | VertTo {rel, y} =>
                let
                  val ay = if rel then #y cur + y else y
                  val p = {x = #x cur, y = ay}
                in go (rest, p, start, VertTo {rel = false, y = ay} :: acc) end
            | CubicTo {rel, c1, c2, pt} =>
                let
                  val ac1 = absPt (rel, cur, c1)
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                in go (rest, p, start, CubicTo {rel = false, c1 = ac1, c2 = ac2, pt = p} :: acc) end
            | SmoothCubicTo {rel, c2, pt} =>
                let
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                in go (rest, p, start, SmoothCubicTo {rel = false, c2 = ac2, pt = p} :: acc) end
            | QuadTo {rel, c, pt} =>
                let
                  val ac = absPt (rel, cur, c)
                  val p = absPt (rel, cur, pt)
                in go (rest, p, start, QuadTo {rel = false, c = ac, pt = p} :: acc) end
            | SmoothQuadTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, start, SmoothQuadTo {rel = false, pt = p} :: acc) end
            | ArcTo {rel, rx, ry, xAxisRotation, largeArc, sweep, pt} =>
                let val p = absPt (rel, cur, pt)
                in
                  go (rest, p, start,
                      ArcTo {rel = false, rx = rx, ry = ry, xAxisRotation = xAxisRotation,
                             largeArc = largeArc, sweep = sweep, pt = p} :: acc)
                end
            | ClosePath =>
                go (rest, start, start, ClosePath :: acc)
    in
      go (path, Geom2d.origin, Geom2d.origin, [])
    end

  fun toRelative (path : t) : t =
    let
      fun go ([], _, _, acc) = List.rev acc
        | go (c :: rest, cur : Geom2d.point, start : Geom2d.point, acc) =
            case c of
              MoveTo {rel, pt} =>
                let
                  val p = absPt (rel, cur, pt)
                  val dp = diffPt (p, cur)
                in go (rest, p, p, MoveTo {rel = true, pt = dp} :: acc) end
            | LineTo {rel, pt} =>
                let
                  val p = absPt (rel, cur, pt)
                  val dp = diffPt (p, cur)
                in go (rest, p, start, LineTo {rel = true, pt = dp} :: acc) end
            | HorizTo {rel, x} =>
                let
                  val ax = if rel then #x cur + x else x
                  val dx = ax - #x cur
                  val p = {x = ax, y = #y cur}
                in go (rest, p, start, HorizTo {rel = true, x = dx} :: acc) end
            | VertTo {rel, y} =>
                let
                  val ay = if rel then #y cur + y else y
                  val dy = ay - #y cur
                  val p = {x = #x cur, y = ay}
                in go (rest, p, start, VertTo {rel = true, y = dy} :: acc) end
            | CubicTo {rel, c1, c2, pt} =>
                let
                  val ac1 = absPt (rel, cur, c1)
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                in
                  go (rest, p, start,
                      CubicTo {rel = true, c1 = diffPt (ac1, cur),
                               c2 = diffPt (ac2, cur), pt = diffPt (p, cur)} :: acc)
                end
            | SmoothCubicTo {rel, c2, pt} =>
                let
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                in
                  go (rest, p, start,
                      SmoothCubicTo {rel = true, c2 = diffPt (ac2, cur),
                                     pt = diffPt (p, cur)} :: acc)
                end
            | QuadTo {rel, c, pt} =>
                let
                  val ac = absPt (rel, cur, c)
                  val p = absPt (rel, cur, pt)
                in
                  go (rest, p, start,
                      QuadTo {rel = true, c = diffPt (ac, cur), pt = diffPt (p, cur)} :: acc)
                end
            | SmoothQuadTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, start, SmoothQuadTo {rel = true, pt = diffPt (p, cur)} :: acc) end
            | ArcTo {rel, rx, ry, xAxisRotation, largeArc, sweep, pt} =>
                let val p = absPt (rel, cur, pt)
                in
                  go (rest, p, start,
                      ArcTo {rel = true, rx = rx, ry = ry, xAxisRotation = xAxisRotation,
                             largeArc = largeArc, sweep = sweep, pt = diffPt (p, cur)} :: acc)
                end
            | ClosePath =>
                go (rest, start, start, ClosePath :: acc)
    in
      go (path, Geom2d.origin, Geom2d.origin, [])
    end

  fun expandShorthands (path : t) : t =
    let
      fun go ([], _, _, _, _, acc) = List.rev acc
        | go (c :: rest, cur, start, lastCubic, lastQuad, acc) =
            case c of
              MoveTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, p, NONE, NONE, c :: acc) end
            | LineTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, start, NONE, NONE, c :: acc) end
            | HorizTo {rel, x} =>
                let
                  val ax = if rel then #x cur + x else x
                  val p = {x = ax, y = #y cur}
                  val out =
                    if rel then LineTo {rel = true, pt = {x = x, y = 0.0}}
                    else LineTo {rel = false, pt = p}
                in go (rest, p, start, NONE, NONE, out :: acc) end
            | VertTo {rel, y} =>
                let
                  val ay = if rel then #y cur + y else y
                  val p = {x = #x cur, y = ay}
                  val out =
                    if rel then LineTo {rel = true, pt = {x = 0.0, y = y}}
                    else LineTo {rel = false, pt = p}
                in go (rest, p, start, NONE, NONE, out :: acc) end
            | CubicTo {rel, c1 = _, c2, pt} =>
                let
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                in go (rest, p, start, SOME ac2, NONE, c :: acc) end
            | SmoothCubicTo {rel, c2, pt} =>
                let
                  val ac1 = reflectCtrl (cur, lastCubic)
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                  val out =
                    if rel then CubicTo {rel = true, c1 = diffPt (ac1, cur), c2 = c2, pt = pt}
                    else CubicTo {rel = false, c1 = ac1, c2 = ac2, pt = p}
                in go (rest, p, start, SOME ac2, NONE, out :: acc) end
            | QuadTo {rel, c = qc, pt} =>
                let
                  val ac = absPt (rel, cur, qc)
                  val p = absPt (rel, cur, pt)
                in go (rest, p, start, NONE, SOME ac, c :: acc) end
            | SmoothQuadTo {rel, pt} =>
                let
                  val ac = reflectCtrl (cur, lastQuad)
                  val p = absPt (rel, cur, pt)
                  val out =
                    if rel then QuadTo {rel = true, c = diffPt (ac, cur), pt = pt}
                    else QuadTo {rel = false, c = ac, pt = p}
                in go (rest, p, start, NONE, SOME ac, out :: acc) end
            | ArcTo {rel, pt, ...} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, start, NONE, NONE, c :: acc) end
            | ClosePath =>
                go (rest, start, start, NONE, NONE, ClosePath :: acc)
    in
      go (path, Geom2d.origin, Geom2d.origin, NONE, NONE, [])
    end

  fun arcsToCubics (path : t) : t =
    let
      fun go ([], _, _, _, acc) = List.rev acc
        | go (c :: rest, cur, start, prevWasArc, acc) =
            case c of
              MoveTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, p, false, c :: acc) end
            | LineTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, start, false, c :: acc) end
            | HorizTo {rel, x} =>
                let val p = {x = if rel then #x cur + x else x, y = #y cur}
                in go (rest, p, start, false, c :: acc) end
            | VertTo {rel, y} =>
                let val p = {x = #x cur, y = if rel then #y cur + y else y}
                in go (rest, p, start, false, c :: acc) end
            | CubicTo {rel, pt, ...} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, start, false, c :: acc) end
            | SmoothCubicTo {rel, c2, pt} =>
                let
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                  (* If immediately following an ArcTo that was just turned into CubicTo,
                     expand this S/s with c1 = cur so it does not spuriously reflect
                     the generated cubic's control point. *)
                  val out =
                    if prevWasArc then
                      if rel then CubicTo {rel = true, c1 = Geom2d.origin, c2 = c2, pt = pt}
                      else CubicTo {rel = false, c1 = cur, c2 = ac2, pt = p}
                    else c
                in go (rest, p, start, false, out :: acc) end
            | QuadTo {rel, pt, ...} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, start, false, c :: acc) end
            | SmoothQuadTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in go (rest, p, start, false, c :: acc) end
            | ArcTo {rel, rx, ry, xAxisRotation, largeArc, sweep, pt} =>
                let
                  val p = absPt (rel, cur, pt)
                  val cubics =
                    Geom2d.arcToCubics {
                      from = cur, rx = rx, ry = ry,
                      xAxisRotationDeg = xAxisRotation,
                      largeArc = largeArc, sweep = sweep, to = p
                    }
                  fun addCubic ((p0, c1, c2, p3), a) =
                    let
                      val cmdOut =
                        if rel then
                          CubicTo {
                            rel = true,
                            c1 = diffPt (c1, p0),
                            c2 = diffPt (c2, p0),
                            pt = diffPt (p3, p0)
                          }
                        else
                          CubicTo {rel = false, c1 = c1, c2 = c2, pt = p3}
                    in
                      cmdOut :: a
                    end
                  val acc' = List.foldl addCubic acc cubics
                in
                  go (rest, p, start, true, acc')
                end
            | ClosePath =>
                go (rest, start, start, false, ClosePath :: acc)
    in
      go (path, Geom2d.origin, Geom2d.origin, false, [])
    end

  (* ---- Subpath decomposition, queries, transform, reverse ---- *)

  type subpath_info = {
    start : Geom2d.point,
    segs : Geom2d.segment list,
    closed : bool
  }

  fun decomposeSubpaths (path : t) : subpath_info list =
    let
      fun flush (NONE, acc) = acc
        | flush (SOME {start, segsRev, closed}, acc) =
            {start = start, segs = List.rev segsRev, closed = closed} :: acc

      fun pushSeg (seg, curOpt, startPt) =
        case curOpt of
          NONE => SOME {start = startPt, segsRev = [seg], closed = false}
        | SOME {start, segsRev, closed} =>
            SOME {start = start, segsRev = seg :: segsRev, closed = closed}

      fun go ([], _, _, _, _, curSub, acc) =
            List.rev (flush (curSub, acc))
        | go (c :: rest, cur, start, lastCubic, lastQuad, curSub, acc) =
            case c of
              MoveTo {rel, pt} =>
                let
                  val p = absPt (rel, cur, pt)
                  val acc' = flush (curSub, acc)
                  val sub' = SOME {start = p, segsRev = [], closed = false}
                in
                  go (rest, p, p, NONE, NONE, sub', acc')
                end
            | LineTo {rel, pt} =>
                let
                  val p = absPt (rel, cur, pt)
                  val sub' = pushSeg (Geom2d.SegLine (cur, p), curSub, start)
                in
                  go (rest, p, start, NONE, NONE, sub', acc)
                end
            | HorizTo {rel, x} =>
                let
                  val p = {x = if rel then #x cur + x else x, y = #y cur}
                  val sub' = pushSeg (Geom2d.SegLine (cur, p), curSub, start)
                in
                  go (rest, p, start, NONE, NONE, sub', acc)
                end
            | VertTo {rel, y} =>
                let
                  val p = {x = #x cur, y = if rel then #y cur + y else y}
                  val sub' = pushSeg (Geom2d.SegLine (cur, p), curSub, start)
                in
                  go (rest, p, start, NONE, NONE, sub', acc)
                end
            | CubicTo {rel, c1, c2, pt} =>
                let
                  val ac1 = absPt (rel, cur, c1)
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                  val sub' = pushSeg (Geom2d.SegCubic (cur, ac1, ac2, p), curSub, start)
                in
                  go (rest, p, start, SOME ac2, NONE, sub', acc)
                end
            | SmoothCubicTo {rel, c2, pt} =>
                let
                  val ac1 = reflectCtrl (cur, lastCubic)
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                  val sub' = pushSeg (Geom2d.SegCubic (cur, ac1, ac2, p), curSub, start)
                in
                  go (rest, p, start, SOME ac2, NONE, sub', acc)
                end
            | QuadTo {rel, c = qc, pt} =>
                let
                  val ac = absPt (rel, cur, qc)
                  val p = absPt (rel, cur, pt)
                  val sub' = pushSeg (Geom2d.SegQuad (cur, ac, p), curSub, start)
                in
                  go (rest, p, start, NONE, SOME ac, sub', acc)
                end
            | SmoothQuadTo {rel, pt} =>
                let
                  val ac = reflectCtrl (cur, lastQuad)
                  val p = absPt (rel, cur, pt)
                  val sub' = pushSeg (Geom2d.SegQuad (cur, ac, p), curSub, start)
                in
                  go (rest, p, start, NONE, SOME ac, sub', acc)
                end
            | ArcTo {rel, rx, ry, xAxisRotation, largeArc, sweep, pt} =>
                let
                  val p = absPt (rel, cur, pt)
                  val arc = {
                    from = cur, rx = rx, ry = ry,
                    xAxisRotationDeg = xAxisRotation,
                    largeArc = largeArc, sweep = sweep, to = p
                  }
                  val sub' = pushSeg (Geom2d.SegArc arc, curSub, start)
                in
                  go (rest, p, start, NONE, NONE, sub', acc)
                end
            | ClosePath =>
                let
                  val subWithClose =
                    if samePt (cur, start) then curSub
                    else pushSeg (Geom2d.SegLine (cur, start), curSub, start)
                  val closedSub =
                    case subWithClose of
                      NONE => SOME {start = start, segsRev = [], closed = true}
                    | SOME {start = st, segsRev, closed = _} =>
                        SOME {start = st, segsRev = segsRev, closed = true}
                  val acc' = flush (closedSub, acc)
                in
                  go (rest, start, start, NONE, NONE, NONE, acc')
                end
    in
      go (path, Geom2d.origin, Geom2d.origin, NONE, NONE, NONE, [])
    end

  fun toSubpaths (path : t) : Geom2d.segment list list =
    List.foldr
      (fn ({segs, ...} : subpath_info, acc) =>
        case segs of
          [] => acc
        | _ => segs :: acc)
      []
      (decomposeSubpaths path)

  fun transform (m : Geom2d.matrix) (path : t) : t =
    let
      fun go ([], _, _, acc) = List.rev acc
        | go (c :: rest, cur, start, acc) =
            case c of
              MoveTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in
                  go (rest, p, p, MoveTo {rel = false, pt = Geom2d.applyPoint (m, p)} :: acc)
                end
            | LineTo {rel, pt} =>
                let
                  val p = absPt (rel, cur, pt)
                  val p' =
                    case Geom2d.transformSegment (m, Geom2d.SegLine (cur, p)) of
                      Geom2d.SegLine (_, p1) => p1
                    | _ => Geom2d.applyPoint (m, p)
                in
                  go (rest, p, start, LineTo {rel = false, pt = p'} :: acc)
                end
            | HorizTo {rel, x} =>
                let
                  val p = {x = if rel then #x cur + x else x, y = #y cur}
                  val p' =
                    case Geom2d.transformSegment (m, Geom2d.SegLine (cur, p)) of
                      Geom2d.SegLine (_, p1) => p1
                    | _ => Geom2d.applyPoint (m, p)
                in
                  go (rest, p, start, LineTo {rel = false, pt = p'} :: acc)
                end
            | VertTo {rel, y} =>
                let
                  val p = {x = #x cur, y = if rel then #y cur + y else y}
                  val p' =
                    case Geom2d.transformSegment (m, Geom2d.SegLine (cur, p)) of
                      Geom2d.SegLine (_, p1) => p1
                    | _ => Geom2d.applyPoint (m, p)
                in
                  go (rest, p, start, LineTo {rel = false, pt = p'} :: acc)
                end
            | CubicTo {rel, c1, c2, pt} =>
                let
                  val ac1 = absPt (rel, cur, c1)
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                  val cmd' =
                    case Geom2d.transformSegment (m, Geom2d.SegCubic (cur, ac1, ac2, p)) of
                      Geom2d.SegCubic (_, q1, q2, q3) =>
                        CubicTo {rel = false, c1 = q1, c2 = q2, pt = q3}
                    | _ =>
                        CubicTo {
                          rel = false,
                          c1 = Geom2d.applyPoint (m, ac1),
                          c2 = Geom2d.applyPoint (m, ac2),
                          pt = Geom2d.applyPoint (m, p)
                        }
                in
                  go (rest, p, start, cmd' :: acc)
                end
            | SmoothCubicTo {rel, c2, pt} =>
                let
                  val ac2 = absPt (rel, cur, c2)
                  val p = absPt (rel, cur, pt)
                in
                  go (rest, p, start,
                      SmoothCubicTo {
                        rel = false,
                        c2 = Geom2d.applyPoint (m, ac2),
                        pt = Geom2d.applyPoint (m, p)
                      } :: acc)
                end
            | QuadTo {rel, c = qc, pt} =>
                let
                  val ac = absPt (rel, cur, qc)
                  val p = absPt (rel, cur, pt)
                  val cmd' =
                    case Geom2d.transformSegment (m, Geom2d.SegQuad (cur, ac, p)) of
                      Geom2d.SegQuad (_, q1, q2) => QuadTo {rel = false, c = q1, pt = q2}
                    | _ =>
                        QuadTo {
                          rel = false,
                          c = Geom2d.applyPoint (m, ac),
                          pt = Geom2d.applyPoint (m, p)
                        }
                in
                  go (rest, p, start, cmd' :: acc)
                end
            | SmoothQuadTo {rel, pt} =>
                let val p = absPt (rel, cur, pt)
                in
                  go (rest, p, start,
                      SmoothQuadTo {rel = false, pt = Geom2d.applyPoint (m, p)} :: acc)
                end
            | ArcTo {rel, rx, ry, xAxisRotation, largeArc, sweep, pt} =>
                let
                  val p = absPt (rel, cur, pt)
                  val arc = {
                    from = cur, rx = rx, ry = ry,
                    xAxisRotationDeg = xAxisRotation,
                    largeArc = largeArc, sweep = sweep, to = p
                  }
                  val cmd' =
                    case Geom2d.transformSegment (m, Geom2d.SegArc arc) of
                      Geom2d.SegArc a' =>
                        ArcTo {
                          rel = false,
                          rx = #rx a',
                          ry = #ry a',
                          xAxisRotation = #xAxisRotationDeg a',
                          largeArc = #largeArc a',
                          sweep = #sweep a',
                          pt = #to a'
                        }
                    | _ => LineTo {rel = false, pt = Geom2d.applyPoint (m, p)}
                in
                  go (rest, p, start, cmd' :: acc)
                end
            | ClosePath =>
                go (rest, start, start, ClosePath :: acc)
    in
      go (path, Geom2d.origin, Geom2d.origin, [])
    end

  fun reverseSeg (Geom2d.SegLine (p0, p1)) = Geom2d.SegLine (p1, p0)
    | reverseSeg (Geom2d.SegQuad (p0, p1, p2)) = Geom2d.SegQuad (p2, p1, p0)
    | reverseSeg (Geom2d.SegCubic (p0, p1, p2, p3)) = Geom2d.SegCubic (p3, p2, p1, p0)
    | reverseSeg (Geom2d.SegArc a) =
        Geom2d.SegArc {
          from = #to a,
          rx = #rx a,
          ry = #ry a,
          xAxisRotationDeg = #xAxisRotationDeg a,
          largeArc = #largeArc a,
          sweep = not (#sweep a),
          to = #from a
        }

  fun segStart (Geom2d.SegLine (p0, _)) = p0
    | segStart (Geom2d.SegQuad (p0, _, _)) = p0
    | segStart (Geom2d.SegCubic (p0, _, _, _)) = p0
    | segStart (Geom2d.SegArc a) = #from a

  fun segToCmd (Geom2d.SegLine (_, p1)) = LineTo {rel = false, pt = p1}
    | segToCmd (Geom2d.SegQuad (_, c, p2)) = QuadTo {rel = false, c = c, pt = p2}
    | segToCmd (Geom2d.SegCubic (_, c1, c2, p3)) = CubicTo {rel = false, c1 = c1, c2 = c2, pt = p3}
    | segToCmd (Geom2d.SegArc a) =
        ArcTo {
          rel = false,
          rx = #rx a,
          ry = #ry a,
          xAxisRotation = #xAxisRotationDeg a,
          largeArc = #largeArc a,
          sweep = #sweep a,
          pt = #to a
        }

  fun dropTrailingClosingLine (startPt : Geom2d.point, segs : Geom2d.segment list) : Geom2d.segment list =
    case List.rev segs of
      Geom2d.SegLine (p0, pEnd) :: restRev =>
        if samePt (pEnd, startPt) andalso not (samePt (p0, startPt)) then
          List.rev restRev
        else
          segs
    | _ => segs

  fun reverseSubpath ({start, segs, closed} : subpath_info) : cmd list =
    case segs of
      [] =>
        if closed then [MoveTo {rel = false, pt = start}, ClosePath]
        else [MoveTo {rel = false, pt = start}]
    | _ =>
        let
          val revSegs = List.map reverseSeg (List.rev segs)
          val newStart = segStart (List.hd revSegs)
          val trimmed =
            if closed then dropTrailingClosingLine (newStart, revSegs)
            else revSegs
          val cmds = MoveTo {rel = false, pt = newStart} :: List.map segToCmd trimmed
        in
          if closed then cmds @ [ClosePath] else cmds
        end

  fun reverse (path : t) : t =
    List.concat (List.map reverseSubpath (decomposeSubpaths path))

  fun bounds (path : t) : Geom2d.bbox =
    let
      val subpaths = decomposeSubpaths path
      val segBox =
        List.foldl
          (fn ({segs, ...} : subpath_info, bb) =>
            List.foldl
              (fn (seg, acc) => Geom2d.unionBBox (acc, Geom2d.Box (Geom2d.segmentBounds seg)))
              bb
              segs)
          Geom2d.EmptyBox
          subpaths
    in
      case segBox of
        Geom2d.Box _ => segBox
      | Geom2d.EmptyBox =>
          Geom2d.boxFromPoints (List.map #start subpaths)
    end

  fun totalLength (path : t) : real =
    List.foldl
      (fn (segs, acc) =>
        List.foldl (fn (seg, s) => s + Geom2d.segmentLength seg) acc segs)
      0.0
      (toSubpaths path)

  (* ---- Shape-to-path constructors (W3C SVG 2 section 9) ---- *)

  fun ofRect {x, y, width, height, rx, ry} : t =
    if not (width > 0.0) orelse not (height > 0.0) then []
    else
      let
        val rx' = Real.min (Real.max (0.0, rx), 0.5 * width)
        val ry' = Real.min (Real.max (0.0, ry), 0.5 * height)
      in
        if not (rx' > 0.0) orelse not (ry' > 0.0) then
          [MoveTo {rel = false, pt = {x = x, y = y}},
           HorizTo {rel = false, x = x + width},
           VertTo {rel = false, y = y + height},
           HorizTo {rel = false, x = x},
           ClosePath]
        else
          let
            fun cornerArc pt =
              ArcTo {
                rel = false, rx = rx', ry = ry', xAxisRotation = 0.0,
                largeArc = false, sweep = true, pt = pt
              }
          in
            [MoveTo {rel = false, pt = {x = x + rx', y = y}},
             HorizTo {rel = false, x = x + width - rx'},
             cornerArc {x = x + width, y = y + ry'},
             VertTo {rel = false, y = y + height - ry'},
             cornerArc {x = x + width - rx', y = y + height},
             HorizTo {rel = false, x = x + rx'},
             cornerArc {x = x, y = y + height - ry'},
             VertTo {rel = false, y = y + ry'},
             cornerArc {x = x + rx', y = y},
             ClosePath]
          end
      end

  fun ofEllipse {cx, cy, rx, ry} : t =
    if not (rx > 0.0) orelse not (ry > 0.0) then []
    else
      [MoveTo {rel = false, pt = {x = cx + rx, y = cy}},
       ArcTo {
         rel = false, rx = rx, ry = ry, xAxisRotation = 0.0,
         largeArc = false, sweep = true, pt = {x = cx - rx, y = cy}
       },
       ArcTo {
         rel = false, rx = rx, ry = ry, xAxisRotation = 0.0,
         largeArc = false, sweep = true, pt = {x = cx + rx, y = cy}
       },
       ClosePath]

  fun ofCircle {cx, cy, r} : t =
    ofEllipse {cx = cx, cy = cy, rx = r, ry = r}

  fun ofLine {x1, y1, x2, y2} : t =
    [MoveTo {rel = false, pt = {x = x1, y = y1}},
     LineTo {rel = false, pt = {x = x2, y = y2}}]

  fun ofPolyline ([] : Geom2d.point list) : t = []
    | ofPolyline (p0 :: rest) =
        MoveTo {rel = false, pt = p0}
        :: List.map (fn p => LineTo {rel = false, pt = p}) rest

  fun ofPolygon ([] : Geom2d.point list) : t = []
    | ofPolygon (p0 :: rest) =
        (MoveTo {rel = false, pt = p0}
         :: List.map (fn p => LineTo {rel = false, pt = p}) rest)
        @ [ClosePath]

  (* ---- Cardinal / Catmull-Rom cubic Bezier spline ---- *)

  fun catmullRom {tension, closed} (pts : Geom2d.point list) : t =
    let
      val v = Vector.fromList pts
      val n = Vector.length v
    in
      if n = 0 then []
      else if n = 1 then
        if closed then [MoveTo {rel = false, pt = Vector.sub (v, 0)}, ClosePath]
        else [MoveTo {rel = false, pt = Vector.sub (v, 0)}]
      else
        let
          val s = (1.0 - tension) / 6.0
          fun at i =
            if closed then Vector.sub (v, ((i mod n) + n) mod n)
            else if i < 0 then Vector.sub (v, 0)
            else if i >= n then Vector.sub (v, n - 1)
            else Vector.sub (v, i)
          val segCount = if closed then n else n - 1
          fun build (i, acc) =
            if i >= segCount then List.rev acc
            else
              let
                val p0 = at (i - 1)
                val p1 = at i
                val p2 = at (i + 1)
                val p3 = at (i + 2)
                val c1 = {
                  x = #x p1 + s * (#x p2 - #x p0),
                  y = #y p1 + s * (#y p2 - #y p0)
                }
                val c2 = {
                  x = #x p2 - s * (#x p3 - #x p1),
                  y = #y p2 - s * (#y p3 - #y p1)
                }
                val segCmd = CubicTo {rel = false, c1 = c1, c2 = c2, pt = p2}
              in
                build (i + 1, segCmd :: acc)
              end
          val cubics = build (0, [])
          val head = MoveTo {rel = false, pt = Vector.sub (v, 0)}
        in
          if closed then (head :: cubics) @ [ClosePath]
          else head :: cubics
        end
    end
end
