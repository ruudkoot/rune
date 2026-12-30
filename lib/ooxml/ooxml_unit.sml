(* Exact typed OOXML measurement, coordinate, percentage, and angle codecs
   (docs/plans/lib/ooxml.md, M4).

   Implements: OOXML_UNIT *)
structure OoxmlUnit :> OOXML_UNIT =
struct
  type emu = IntInf.int
  type twip = IntInf.int

  val emuPerInch : emu = IntInf.fromInt 914400
  val emuPerPt : emu   = IntInf.fromInt 12700
  val emuPerCm : emu   = IntInf.fromInt 360000
  val emuPerMm : emu   = IntInf.fromInt 36000
  val emuPerTwip : emu = IntInf.fromInt 635

  fun roundToInf (r : real) : IntInf.int =
    Real.toLargeInt IEEEReal.TO_NEAREST r

  fun ptToEmu pt = roundToInf (pt * 12700.0)
  fun emuToPt e = Real.fromLargeInt e / 12700.0
  fun inchToEmu i = roundToInf (i * 914400.0)
  fun emuToInch e = Real.fromLargeInt e / 914400.0
  fun mmToEmu m = roundToInf (m * 36000.0)
  fun emuToMm e = Real.fromLargeInt e / 36000.0
  fun twipToEmu tw = IntInf.* (tw, emuPerTwip)
  fun emuToTwip e = IntInf.quot (e, emuPerTwip)
  fun halfPtToPt hp = Real.fromInt hp / 2.0
  fun ptToHalfPt pt = Real.round (pt * 2.0)

  fun degToAngle60000 deg = roundToInf (deg * 60000.0)
  fun angle60000ToDeg a = Real.fromLargeInt a / 60000.0
  fun fracToPct1000 f = roundToInf (f * 100000.0)
  fun pct1000ToFrac p = Real.fromLargeInt p / 100000.0

  (* Strict ST_UniversalMeasure decimal: -?[0-9]+(\.[0-9]+)? *)
  fun isStrictDecimal (s : string) : bool =
    let
      val n = String.size s
      fun isDig c = c >= #"0" andalso c <= #"9"
      fun scanDigits i =
        if i < n andalso isDig (String.sub (s, i)) then scanDigits (i + 1) else i
    in
      if n = 0 orelse n > 64 then false
      else
        let
          val start = if String.sub (s, 0) = #"-" then 1 else 0
          val afterInt = scanDigits start
        in
          if afterInt = start then false
          else if afterInt = n then true
          else if String.sub (s, afterInt) = #"." then
            let val afterFrac = scanDigits (afterInt + 1)
            in afterFrac > afterInt + 1 andalso afterFrac = n end
          else false
        end
    end

  fun parseRealAscii (s : string) : real option =
    if not (isStrictDecimal s) then NONE
    else
      let
        val smlStr =
          if String.sub (s, 0) = #"-" then "~" ^ String.extract (s, 1, NONE)
          else s
      in
        case Real.fromString smlStr of
          SOME v => if Real.isFinite v then SOME v else NONE
        | NONE => NONE
      end

  fun scaleToEmu (v : real, factor : real) : emu option =
    let val scaled = v * factor
    in
      if Real.isFinite scaled then
        (SOME (roundToInf scaled) handle Overflow => NONE | Domain => NONE)
      else NONE
    end

  fun parseUniversalMeasure (raw : string) : emu option =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n < 3 then NONE
      else
        let
          val unitStr = Ascii.toLower (String.substring (s, n - 2, 2))
          val numStr = String.substring (s, 0, n - 2)
        in
          case parseRealAscii numStr of
            NONE => NONE
          | SOME v =>
              (case unitStr of
                 "in" => scaleToEmu (v, 914400.0)
               | "pt" => scaleToEmu (v, 12700.0)
               | "cm" => scaleToEmu (v, 360000.0)
               | "mm" => scaleToEmu (v, 36000.0)
               | "pc" => scaleToEmu (v, 152400.0)
               | "pi" => scaleToEmu (v, 152400.0)
               | _ => NONE)
        end
    end

  fun parseOnOff (raw : string) : bool option =
    case Ascii.toLower (Ascii.trim raw) of
      "1" => SOME true
    | "true" => SOME true
    | "on" => SOME true
    | "0" => SOME false
    | "false" => SOME false
    | "off" => SOME false
    | _ => NONE

  fun formatOnOff (conf : OoxmlNs.conformance) (b : bool) : string =
    case conf of
      OoxmlNs.Strict => if b then "true" else "false"
    | OoxmlNs.Transitional => if b then "1" else "0"
end
