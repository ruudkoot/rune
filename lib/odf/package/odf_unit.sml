(* Exact CSS/XSL-FO length, lib/color, and ISO 8601 duration codecs for ODF
   (docs/plans/lib/odf.md, M2).

   Implements: ODF_UNIT *)
structure OdfUnit :> ODF_UNIT =
struct
  datatype unit_kind = Cm | Mm | In | Pt | Pc | Px | Em | Pct
  type length = {value : real, unit : unit_kind}

  fun isStrictAsciiReal (t : string) : bool =
    let
      val n = size t
      fun scanDigits i =
        if i < n andalso Char.isDigit (String.sub (t, i)) then scanDigits (i + 1) else i
      val i0 =
        if n > 0 andalso (String.sub (t, 0) = #"-" orelse String.sub (t, 0) = #"+") then 1 else 0
      val i1 = scanDigits i0
      val hasInt = i1 > i0
      val (i2, hasFrac) =
        if i1 < n andalso String.sub (t, i1) = #"." then
          let val j = scanDigits (i1 + 1)
          in (j, j > i1 + 1) end
        else (i1, false)
    in
      if not (hasInt orelse hasFrac) then false
      else if i2 = n then true
      else if String.sub (t, i2) = #"e" orelse String.sub (t, i2) = #"E" then
        let
          val e0 =
            if i2 + 1 < n andalso (String.sub (t, i2 + 1) = #"-" orelse String.sub (t, i2 + 1) = #"+") then
              i2 + 2
            else i2 + 1
          val e1 = scanDigits e0
        in
          e1 > e0 andalso e1 = n
        end
      else false
    end

  fun parseRealAscii (s : string) : real option =
    let
      val t = Ascii.trim s
    in
      if not (isStrictAsciiReal t) then NONE
      else
        let
          val smlStr = String.translate (fn #"-" => "~" | #"+" => "" | c => String.str c) t
        in
          case Real.fromString smlStr of
            SOME r => if Real.isFinite r then SOME r else NONE
          | NONE => NONE
        end
    end

  fun formatReal (r : real) : string =
    if not (Real.isFinite r) then "0"
    else
      let
        val neg = r < 0.0
        val a = Real.abs r
        val scaled = Real.round (a * 10000.0) handle Overflow => 0
      in
        if (Real.== (a, 0.0) orelse a >= 1.0e~4)
           andalso a < 1.0e12
           andalso Real.abs (a * 10000.0 - Real.fromInt scaled) < 0.001 then
          let
            val intPart = scaled div 10000
            val fracPart = scaled mod 10000
            val base =
              if fracPart = 0 then Int.toString intPart
              else
                let
                  val raw = StringCvt.padLeft #"0" 4 (Int.toString fracPart)
                  fun strip0 j = if j > 0 andalso String.sub (raw, j - 1) = #"0" then strip0 (j - 1) else j
                in Int.toString intPart ^ "." ^ String.substring (raw, 0, strip0 4) end
          in
            if neg andalso scaled <> 0 then "-" ^ base else base
          end
        else
          String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.GEN (SOME 10)) r)
      end

  fun parseLength (raw : string) : length option =
    let
      val s = Ascii.trim raw
      val n = size s
      fun trySuffix (suf, uk) =
        let val k = size suf
        in
          if n > k andalso String.isSuffix suf s then
            Option.map (fn v => {value = v, unit = uk}) (parseRealAscii (String.substring (s, 0, n - k)))
          else NONE
        end
    in
      case trySuffix ("cm", Cm) of SOME r => SOME r | NONE =>
      case trySuffix ("mm", Mm) of SOME r => SOME r | NONE =>
      case trySuffix ("in", In) of SOME r => SOME r | NONE =>
      case trySuffix ("pt", Pt) of SOME r => SOME r | NONE =>
      case trySuffix ("pc", Pc) of SOME r => SOME r | NONE =>
      case trySuffix ("px", Px) of SOME r => SOME r | NONE =>
      case trySuffix ("em", Em) of SOME r => SOME r | NONE =>
      trySuffix ("%", Pct)
    end

  fun unitStr Cm = "cm"
    | unitStr Mm = "mm"
    | unitStr In = "in"
    | unitStr Pt = "pt"
    | unitStr Pc = "pc"
    | unitStr Px = "px"
    | unitStr Em = "em"
    | unitStr Pct = "%"

  fun formatLength {value, unit} = formatReal value ^ unitStr unit

  fun toPt {value, unit} =
    case unit of
      Pt  => value
    | In  => value * 72.0
    | Cm  => value * (72.0 / 2.54)
    | Mm  => value * (72.0 / 25.4)
    | Pc  => value * 12.0
    | Px  => value * 0.75
    | Em  => value * 12.0
    | Pct => value

  fun toMm l = toPt l * (25.4 / 72.0)
  fun toIn l = toPt l / 72.0

  fun parseColor s = Color.parse (Ascii.trim s)
  fun formatColor c = Color.toHex6 c

  (* ---- ISO 8601 Duration (`[-]P[nD][T[nH][nM][n[.f]S]]`) ---- *)

  fun parseIsoDuration (raw : string) : DateTime.duration option =
    let
      val s = Ascii.trim raw
      val n = size s
      val (neg, i0) =
        if n > 0 andalso String.sub (s, 0) = #"-" then (true, 1)
        else if n > 0 andalso String.sub (s, 0) = #"+" then (false, 1)
        else (false, 0)
    in
      if i0 >= n orelse String.sub (s, i0) <> #"P" then NONE
      else
        let
          val nsPerSec = IntInf.fromInt 1000000000
          fun readDigits i =
            let fun go j = if j < n andalso Char.isDigit (String.sub (s, j)) then go (j + 1) else j
                val j = go i
            in (String.substring (s, i, j - i), j) end
          (* stage: 0=start, 1=after Y, 2=after M, 3=after D, 4=after T, 5=after H, 6=after min, 7=after S *)
          fun loop (i, inTime, stage, totalNs : IntInf.int, sawAny : bool, sawTime : bool) =
            if i >= n then
              if sawAny andalso (not inTime orelse sawTime) then
                let val d = DateTime.durationFromNanos (if neg then IntInf.~ totalNs else totalNs)
                in SOME d end
              else NONE
            else if String.sub (s, i) = #"T" then
              if inTime then NONE else loop (i + 1, true, 4, totalNs, sawAny, false)
            else
              let
                val (numStr, j) = readDigits i
              in
                if size numStr = 0 orelse size numStr > 30 orelse j >= n then NONE
                else
                  case IntInf.fromString numStr of
                    NONE => NONE
                  | SOME numVal =>
                      let
                        val hasFracSep = String.sub (s, j) = #"." orelse String.sub (s, j) = #","
                        val fracRes =
                          if hasFracSep then
                            let
                              val (fStr, j2) = readDigits (j + 1)
                              val fLen = size fStr
                            in
                              if fLen = 0 orelse fLen > 30 then NONE
                              else
                                let
                                  val f9 =
                                    if fLen >= 9 then String.substring (fStr, 0, 9)
                                    else fStr ^ CharVector.tabulate (9 - fLen, fn _ => #"0")
                                in
                                  case IntInf.fromString f9 of
                                    SOME fnv => SOME (fnv, j2, true)
                                  | NONE => NONE
                                end
                            end
                          else SOME (IntInf.fromInt 0, j, false)
                      in
                        case fracRes of
                          NONE => NONE
                        | SOME (fracNs, k, hasFrac) =>
                            if k >= n then NONE
                            else
                              let val des = String.sub (s, k)
                              in
                                if not inTime andalso des = #"Y" andalso stage < 1 andalso not hasFrac then
                                  loop (k + 1, false, 1, IntInf.+ (totalNs, IntInf.* (numVal, IntInf.* (IntInf.fromInt (365 * 86400), nsPerSec))), true, sawTime)
                                else if not inTime andalso des = #"M" andalso stage < 2 andalso not hasFrac then
                                  loop (k + 1, false, 2, IntInf.+ (totalNs, IntInf.* (numVal, IntInf.* (IntInf.fromInt (30 * 86400), nsPerSec))), true, sawTime)
                                else if not inTime andalso des = #"D" andalso stage < 3 andalso not hasFrac then
                                  loop (k + 1, false, 3, IntInf.+ (totalNs, IntInf.* (numVal, IntInf.* (IntInf.fromInt 86400, nsPerSec))), true, sawTime)
                                else if inTime andalso des = #"H" andalso stage < 5 andalso not hasFrac then
                                  loop (k + 1, true, 5, IntInf.+ (totalNs, IntInf.* (numVal, IntInf.* (IntInf.fromInt 3600, nsPerSec))), true, true)
                                else if inTime andalso des = #"M" andalso stage < 6 andalso not hasFrac then
                                  loop (k + 1, true, 6, IntInf.+ (totalNs, IntInf.* (numVal, IntInf.* (IntInf.fromInt 60, nsPerSec))), true, true)
                                else if inTime andalso des = #"S" andalso stage < 7 then
                                  loop (k + 1, true, 7, IntInf.+ (totalNs, IntInf.+ (IntInf.* (numVal, nsPerSec), fracNs)), true, true)
                                else NONE
                              end
                      end
              end
        in
          loop (i0 + 1, false, 0, IntInf.fromInt 0, false, false)
        end
    end

  fun formatIsoDuration (d : DateTime.duration) : string =
    let
      val totNs = DateTime.durationToTotalNanos d
      val neg = IntInf.< (totNs, IntInf.fromInt 0)
      val absNs = IntInf.abs totNs
      val nsPerSec = IntInf.fromInt 1000000000
      val totSec = IntInf.div (absNs, nsPerSec)
      val remNs = IntInf.toInt (IntInf.mod (absNs, nsPerSec))
      val days = IntInf.div (totSec, IntInf.fromInt 86400)
      val r1 = IntInf.mod (totSec, IntInf.fromInt 86400)
      val hrs = IntInf.toInt (IntInf.div (r1, IntInf.fromInt 3600))
      val r2 = IntInf.toInt (IntInf.mod (r1, IntInf.fromInt 3600))
      val mins = r2 div 60
      val secs = r2 mod 60
      val pref = if neg then "-P" else "P"
      val dPart = if days > IntInf.fromInt 0 then IntInf.toString days ^ "D" else ""
      val hPart = if hrs > 0 then Int.toString hrs ^ "H" else ""
      val mPart = if mins > 0 then Int.toString mins ^ "M" else ""
      val sPart =
        if remNs > 0 then
          let
            val f9 = StringCvt.padLeft #"0" 9 (Int.toString remNs)
            fun strip0 j = if j > 0 andalso String.sub (f9, j - 1) = #"0" then strip0 (j - 1) else j
          in Int.toString secs ^ "." ^ String.substring (f9, 0, strip0 9) ^ "S" end
        else if secs > 0 orelse (dPart = "" andalso hPart = "" andalso mPart = "") then
          Int.toString secs ^ "S"
        else ""
      val tPart = if hPart = "" andalso mPart = "" andalso sPart = "" then "" else "T" ^ hPart ^ mPart ^ sPart
    in
      pref ^ dPart ^ tPart
    end
end
