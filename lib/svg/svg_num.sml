(* Finite ASCII numeric formatting and SVG/CSS number and point-list parsing
   (docs/plans/lib/svg.md, M6). *)

(* Implements: SVG_NUM *)
structure SvgNum : SVG_NUM =
struct
  exception SvgNumberError of string

  val defaultPrecision : int = 6

  (* ---- Internal ASCII helpers ---- *)

  fun isWsp (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\f"

  fun isDigit (c : char) : bool =
    c >= #"0" andalso c <= #"9"

  fun replaceTilde (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun trimFracZeros (s : string) : string =
    let
      val len = String.size s
      fun findDot i =
        if i >= len then NONE
        else if String.sub (s, i) = #"." then SOME i
        else findDot (i + 1)
    in
      case findDot 0 of
        NONE => s
      | SOME _ =>
          let
            fun stripZeros i =
              if i > 0 andalso String.sub (s, i - 1) = #"0" then
                stripZeros (i - 1)
              else i
            val j = stripZeros len
            val k =
              if j > 0 andalso String.sub (s, j - 1) = #"." then j - 1
              else j
          in
            String.substring (s, 0, k)
          end
    end

  fun formatSci (p : int) (ax : real) : string =
    let
      val raw = Real.fmt (StringCvt.SCI (SOME p)) ax
      val len = String.size raw
      fun findExp i =
        if i >= len then NONE
        else
          let val c = String.sub (raw, i)
          in
            if c = #"E" orelse c = #"e" then SOME i
            else findExp (i + 1)
          end
    in
      case findExp 0 of
        NONE => trimFracZeros (replaceTilde raw)
      | SOME idx =>
          let
            val mant = trimFracZeros (replaceTilde (String.substring (raw, 0, idx)))
            val expRaw = replaceTilde (String.substring (raw, idx + 1, len - idx - 1))
            val expClean =
              if String.size expRaw > 0 andalso String.sub (expRaw, 0) = #"+" then
                String.substring (expRaw, 1, String.size expRaw - 1)
              else expRaw
          in
            if mant = "0" orelse mant = "-0" then "0"
            else mant ^ "e" ^ expClean
          end
    end

  (* ---- Formatting ---- *)

  fun formatWith (prec : int) (x : real) : string =
    if Real.isNan x then
      raise SvgNumberError "non-finite SVG number: NaN"
    else if not (Real.isFinite x) then
      raise SvgNumberError (if x > 0.0 then "non-finite SVG number: +Infinity"
                            else "non-finite SVG number: -Infinity")
    else if Real.== (x, 0.0) then
      "0"
    else
      let
        val p = Int.max (0, Int.min (17, prec))
        val neg = x < 0.0
        val ax = Real.abs x
        val body =
          if ax >= 1.0e15 then
            formatSci p ax
          else
            trimFracZeros (replaceTilde (Real.fmt (StringCvt.FIX (SOME p)) ax))
      in
        if body = "0" orelse body = "-0" then "0"
        else if neg then "-" ^ body
        else body
      end

  fun format (x : real) : string = formatWith defaultPrecision x

  fun formatInt (n : int) : string = replaceTilde (Int.toString n)

  (* ---- Deterministic SVG/CSS <number> scanner ---- *)

  fun skipWsp (s : string, i : int) : int =
    let
      val len = String.size s
      fun go k =
        if k < len andalso isWsp (String.sub (s, k)) then go (k + 1)
        else k
    in
      go i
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

  (* Scans [+-]?([0-9]+(\.[0-9]+)?|[0-9]+\.|\.[0-9]+)([eE][+-]?[0-9]+)? starting at i.
     Backtracks an incomplete exponent (e.g. "10em" -> 10.0 leaving "em"). *)
  fun scanNumber (s : string, i : int) : (real * int) option =
    let
      val len = String.size s
    in
      if i >= len then NONE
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
          if intLen = 0 andalso fracLen = 0 then NONE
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
                  if Real.isFinite v then SOME (v, endPos)
                  else NONE
              | NONE => NONE
            end
        end
    end

  fun parse (s : string) : real option =
    let
      val len = String.size s
      val i0 = skipWsp (s, 0)
    in
      case scanNumber (s, i0) of
        NONE => NONE
      | SOME (v, i1) =>
          if skipWsp (s, i1) = len then SOME v
          else NONE
    end

  fun parseList (s : string) : real list option =
    let
      val len = String.size s
      fun loop (i : int, first : bool, acc : real list) : real list option =
        let
          val i1 = skipWsp (s, i)
        in
          if i1 >= len then SOME (List.rev acc)
          else
            let
              val (i2, sawComma) =
                if not first andalso String.sub (s, i1) = #"," then
                  (skipWsp (s, i1 + 1), true)
                else
                  (i1, false)
            in
              if i2 >= len then
                if sawComma then NONE
                else SOME (List.rev acc)
              else
                case scanNumber (s, i2) of
                  NONE => NONE
                | SOME (v, i3) => loop (i3, false, v :: acc)
            end
        end
    in
      loop (0, true, [])
    end

  fun pairPoints ([] : real list, acc : Geom2d.point list) : Geom2d.point list option =
        SOME (List.rev acc)
    | pairPoints ([_], _) = NONE
    | pairPoints (x :: y :: rest, acc) =
        pairPoints (rest, {x = x, y = y} :: acc)

  fun parsePointList (s : string) : Geom2d.point list option =
    case parseList s of
      NONE => NONE
    | SOME xs => pairPoints (xs, [])

  fun formatPointList (prec : int) (pts : Geom2d.point list) : string =
    String.concatWith " "
      (List.map (fn {x, y} => formatWith prec x ^ "," ^ formatWith prec y) pts)
end
