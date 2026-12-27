(* Parser and emitter for Graphviz `xdot` drawing operation streams.

   Implements: DOT_XDOT *)
structure DotXdot :> DOT_XDOT =
struct
  datatype text_align = TextLeft | TextCenter | TextRight

  datatype op_item =
      FilledEllipse of {x : real, y : real, w : real, h : real}
    | UnfilledEllipse of {x : real, y : real, w : real, h : real}
    | FilledPolygon of DotAttr.point2 list
    | UnfilledPolygon of DotAttr.point2 list
    | Polyline of DotAttr.point2 list
    | UnfilledBezier of DotAttr.point2 list
    | FilledBezier of DotAttr.point2 list
    | Text of {x : real, y : real, align : text_align, width : real, text : string}
    | FontChar of int
    | FillColor of string
    | PenColor of string
    | Font of {size : real, name : string}
    | Style of string
    | Image of {x : real, y : real, w : real, h : real, path : string}
    | Hyperlink of {rect : (real * real * real * real) option, url : string}

  fun parseWithLimits (lim : DotLimits.limits) (src : string) : op_item list =
    let
      val () = DotLimits.validate lim
      val n = String.size src
      val () = DotLimits.checkAttrBytes (lim, n)

      fun sub i = String.sub (src, i)

      fun skipWs i =
        if i < n andalso Ascii.isSpace (sub i) then skipWs (i + 1) else i

      fun readWord i =
        let
          val s = skipWs i
          fun go j =
            if j < n andalso not (Ascii.isSpace (sub j)) then go (j + 1) else j
          val e = go s
        in
          if e = s then DotError.fail (DotError.XdotError, "unexpected end of xdot stream")
          else (String.substring (src, s, e - s), e)
        end

      fun parseStrictInt (w : string) : int option =
        let
          val len = String.size w
          fun allDigits i =
            i < len andalso
            let fun go j = j >= len orelse (Ascii.isDigit (String.sub (w, j)) andalso go (j + 1))
            in go i end
          val valid =
            if len = 0 then false
            else
              let val c0 = String.sub (w, 0)
              in if c0 = #"-" orelse c0 = #"+" then allDigits 1 else allDigits 0 end
        in
          if not valid then NONE
          else (Int.fromString w handle Overflow => NONE)
        end

      fun parseStrictReal (w : string) : real option =
        let
          val len = String.size w
          fun scanDigits i =
            if i < len andalso Ascii.isDigit (String.sub (w, i)) then scanDigits (i + 1) else i
          val valid =
            if len = 0 then false
            else
              let
                val i0 = if String.sub (w, 0) = #"-" orelse String.sub (w, 0) = #"+" then 1 else 0
                val i1 = scanDigits i0
                val hasInt = i1 > i0
                val (i2, hasFrac) =
                  if i1 < len andalso String.sub (w, i1) = #"." then
                    let val j = scanDigits (i1 + 1) in (j, j > i1 + 1) end
                  else (i1, false)
              in
                if not (hasInt orelse hasFrac) then false
                else if i2 = len then true
                else if String.sub (w, i2) = #"e" orelse String.sub (w, i2) = #"E" then
                  let
                    val i3 =
                      if i2 + 1 < len andalso (String.sub (w, i2 + 1) = #"-" orelse String.sub (w, i2 + 1) = #"+")
                      then i2 + 2 else i2 + 1
                    val i4 = scanDigits i3
                  in i4 > i3 andalso i4 = len end
                else false
              end
        in
          if not valid then NONE
          else
            case (Real.fromString w handle Overflow => NONE) of
              SOME v => if Real.isFinite v then SOME v else NONE
            | NONE => NONE
        end

      fun readInt i =
        let
          val (w, i') = readWord i
        in
          case parseStrictInt w of
            SOME v => (v, i')
          | NONE => DotError.fail (DotError.XdotError, "expected integer in xdot, got '" ^ w ^ "'")
        end

      fun readReal i =
        let
          val (w, i') = readWord i
        in
          case parseStrictReal w of
            SOME v => (v, i')
          | NONE => DotError.fail (DotError.XdotError, "expected real in xdot, got '" ^ w ^ "'")
        end

      fun readSizedBytes i =
        let
          val (len, i1) = readInt i
          val () =
            if len < 0 then DotError.fail (DotError.XdotError, "negative byte length in xdot")
            else DotLimits.checkAttrBytes (lim, len)
          val i2 = skipWs i1
          val () =
            if i2 >= n orelse sub i2 <> #"-" then
              DotError.fail (DotError.XdotError, "expected '-' before xdot byte payload")
            else ()
          val start = i2 + 1
          val () =
            if len > n - start then
              DotError.fail (DotError.XdotError, "truncated xdot byte payload")
            else ()
          fun atBoundary j = j = n orelse Ascii.isSpace (sub j)
          fun readEscaped (idx, rem, buf) =
            if rem = 0 then
              if atBoundary idx then SOME (CharBuf.toString buf, idx)
              else NONE
            else if idx >= n then NONE
            else
              let val c = sub idx
              in
                if c = #"\\" andalso idx + 1 < n then
                  let
                    val d = sub (idx + 1)
                    val chOpt =
                      case d of
                        #"n" => SOME #"\n"
                      | #"r" => SOME #"\r"
                      | #"t" => SOME #"\t"
                      | #"\\" => SOME #"\\"
                      | #"\"" => SOME #"\""
                      | _ => NONE
                  in
                    case chOpt of
                      SOME ch => (CharBuf.pushChar (buf, ch); readEscaped (idx + 2, rem - 1, buf))
                    | NONE => (CharBuf.pushChar (buf, c); readEscaped (idx + 1, rem - 1, buf))
                  end
                else
                  (CharBuf.pushChar (buf, c); readEscaped (idx + 1, rem - 1, buf))
              end
        in
          if atBoundary (start + len) then
            (String.substring (src, start, len), start + len)
          else
            case readEscaped (start, len, CharBuf.new len) of
              SOME res => res
            | NONE => DotError.fail (DotError.XdotError, "truncated or misaligned xdot byte payload")
        end

      fun readPoints i =
        let
          val (cnt, i1) = readInt i
          val () =
            if cnt < 0 then DotError.fail (DotError.XdotError, "negative point count in xdot")
            else if cnt > #maxAttrBytes lim then DotError.fail (DotError.LimitExceeded, "xdot point count exceeds limit")
            else if cnt > n - i1 then DotError.fail (DotError.XdotError, "truncated xdot point list")
            else ()
          fun loop (0, idx, acc) = (List.rev acc, idx)
            | loop (k, idx, acc) =
                let
                  val (x, idx1) = readReal idx
                  val (y, idx2) = readReal idx1
                in
                  loop (k - 1, idx2, {x = x, y = y} :: acc)
                end
        in
          loop (cnt, i1, [])
        end

      fun read4Reals i =
        let
          val (a, i1) = readReal i
          val (b, i2) = readReal i1
          val (c, i3) = readReal i2
          val (d, i4) = readReal i3
        in
          (a, b, c, d, i4)
        end

      fun isOpcodeWord (w : string) : bool =
        String.size w = 1 andalso Char.contains "EePpLBbTtCcFSIH" (String.sub (w, 0))

      fun tryBareHyperlink i =
        (let
           val (u, i2) = readSizedBytes i
           val nextPos = skipWs i2
         in
           if nextPos >= n then SOME (u, i2)
           else
             let val (w, _) = readWord nextPos
             in if isOpcodeWord w then SOME (u, i2) else NONE end
         end)
        handle DotError.DotError {code = DotError.XdotError, ...} => NONE

      fun loop (i, opCnt, acc) =
        let
          val s = skipWs i
        in
          if s >= n then List.rev acc
          else
            let
              val opCnt' = opCnt + 1
              val () = DotLimits.checkXdotOps (lim, opCnt')
              val (opTok, i1) = readWord s
            in
              if String.size opTok <> 1 then
                DotError.fail (DotError.XdotError, "invalid xdot opcode '" ^ opTok ^ "'")
              else
                case String.sub (opTok, 0) of
                  #"E" =>
                    let val (x, y, w, h, i2) = read4Reals i1
                    in loop (i2, opCnt', FilledEllipse {x = x, y = y, w = w, h = h} :: acc) end
                | #"e" =>
                    let val (x, y, w, h, i2) = read4Reals i1
                    in loop (i2, opCnt', UnfilledEllipse {x = x, y = y, w = w, h = h} :: acc) end
                | #"P" =>
                    let val (pts, i2) = readPoints i1
                    in loop (i2, opCnt', FilledPolygon pts :: acc) end
                | #"p" =>
                    let val (pts, i2) = readPoints i1
                    in loop (i2, opCnt', UnfilledPolygon pts :: acc) end
                | #"L" =>
                    let val (pts, i2) = readPoints i1
                    in loop (i2, opCnt', Polyline pts :: acc) end
                | #"B" =>
                    let val (pts, i2) = readPoints i1
                    in loop (i2, opCnt', UnfilledBezier pts :: acc) end
                | #"b" =>
                    let val (pts, i2) = readPoints i1
                    in loop (i2, opCnt', FilledBezier pts :: acc) end
                | #"T" =>
                    let
                      val (x, i2) = readReal i1
                      val (y, i3) = readReal i2
                      val (j, i4) = readInt i3
                      val align =
                        if j < 0 then TextLeft
                        else if j = 0 then TextCenter
                        else TextRight
                      val (w, i5) = readReal i4
                      val (txt, i6) = readSizedBytes i5
                    in
                      loop (i6, opCnt', Text {x = x, y = y, align = align, width = w, text = txt} :: acc)
                    end
                | #"t" =>
                    let val (flags, i2) = readInt i1
                    in loop (i2, opCnt', FontChar flags :: acc) end
                | #"C" =>
                    let val (c, i2) = readSizedBytes i1
                    in loop (i2, opCnt', FillColor c :: acc) end
                | #"c" =>
                    let val (c, i2) = readSizedBytes i1
                    in loop (i2, opCnt', PenColor c :: acc) end
                | #"F" =>
                    let
                      val (sz, i2) = readReal i1
                      val (nm, i3) = readSizedBytes i2
                    in
                      loop (i3, opCnt', Font {size = sz, name = nm} :: acc)
                    end
                | #"S" =>
                    let val (st, i2) = readSizedBytes i1
                    in loop (i2, opCnt', Style st :: acc) end
                | #"I" =>
                    let
                      val (x, y, w, h, i2) = read4Reals i1
                      val (p, i3) = readSizedBytes i2
                    in
                      loop (i3, opCnt', Image {x = x, y = y, w = w, h = h, path = p} :: acc)
                    end
                | #"H" =>
                    (case tryBareHyperlink i1 of
                       SOME (u, i2) =>
                         loop (i2, opCnt', Hyperlink {rect = NONE, url = u} :: acc)
                     | NONE =>
                         let
                           val (x, y, w, h, i2) = read4Reals i1
                           val (u, i3) = readSizedBytes i2
                         in
                           loop (i3, opCnt', Hyperlink {rect = SOME (x, y, w, h), url = u} :: acc)
                         end)
                | c =>
                    DotError.fail (DotError.XdotError, "unknown xdot opcode '" ^ String.str c ^ "'")
            end
        end
    in
      loop (0, 0, [])
    end

  fun parse s = parseWithLimits DotLimits.defaultLimits s

  fun fmtInt n =
    String.translate (fn #"~" => "-" | c => String.str c) (Int.toString n)

  fun fmtReal x =
    let
      val s = Real.toString x
      val n = String.size s
      fun go i acc =
        if i >= n then String.concat (List.rev acc)
        else
          let val c = String.sub (s, i)
          in go (i + 1) ((if c = #"~" then "-" else String.str c) :: acc) end
    in
      go 0 []
    end

  fun fmtBytes s =
    Int.toString (String.size s) ^ " -" ^ s

  fun fmtPoints pts =
    let
      val cnt = Int.toString (List.length pts)
      val coords = List.map (fn {x, y} => fmtReal x ^ " " ^ fmtReal y) pts
    in
      String.concatWith " " (cnt :: coords)
    end

  fun emitOne (opItem : op_item) : string =
    case opItem of
      FilledEllipse {x, y, w, h} =>
        "E " ^ fmtReal x ^ " " ^ fmtReal y ^ " " ^ fmtReal w ^ " " ^ fmtReal h
    | UnfilledEllipse {x, y, w, h} =>
        "e " ^ fmtReal x ^ " " ^ fmtReal y ^ " " ^ fmtReal w ^ " " ^ fmtReal h
    | FilledPolygon pts => "P " ^ fmtPoints pts
    | UnfilledPolygon pts => "p " ^ fmtPoints pts
    | Polyline pts => "L " ^ fmtPoints pts
    | UnfilledBezier pts => "B " ^ fmtPoints pts
    | FilledBezier pts => "b " ^ fmtPoints pts
    | Text {x, y, align, width, text} =>
        let
          val jStr = case align of TextLeft => "-1" | TextCenter => "0" | TextRight => "1"
          val hasNl = CharVector.exists (fn c => c = #"\n" orelse c = #"\r") text
        in
          if not hasNl then
            "T " ^ fmtReal x ^ " " ^ fmtReal y ^ " " ^ jStr ^ " " ^ fmtReal width ^ " " ^ fmtBytes text
          else
            let
              val clean = String.translate (fn #"\r" => "" | c => String.str c) text
              val lines = String.fields (fn c => c = #"\n") clean
              fun emitLine (idx, []) = []
                | emitLine (idx, ln :: rest) =
                    ("T " ^ fmtReal x ^ " " ^ fmtReal (y - 14.0 * Real.fromInt idx)
                     ^ " " ^ jStr ^ " " ^ fmtReal width ^ " " ^ fmtBytes ln)
                    :: emitLine (idx + 1, rest)
            in
              String.concatWith " " (emitLine (0, lines))
            end
        end
    | FontChar f => "t " ^ fmtInt f
    | FillColor c => "C " ^ fmtBytes c
    | PenColor c => "c " ^ fmtBytes c
    | Font {size, name} => "F " ^ fmtReal size ^ " " ^ fmtBytes name
    | Style st => "S " ^ fmtBytes st
    | Image {x, y, w, h, path} =>
        "I " ^ fmtReal x ^ " " ^ fmtReal y ^ " " ^ fmtReal w ^ " " ^ fmtReal h ^ " " ^ fmtBytes path
    | Hyperlink {rect = NONE, url} => "H " ^ fmtBytes url
    | Hyperlink {rect = SOME (x, y, w, h), url} =>
        "H " ^ fmtReal x ^ " " ^ fmtReal y ^ " " ^ fmtReal w ^ " " ^ fmtReal h ^ " " ^ fmtBytes url

  fun toString ops = String.concatWith " " (List.map emitOne ops)
end
