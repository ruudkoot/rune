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
  fun emuToTwip e = IntInf.div (e, emuPerTwip)
  fun halfPtToPt hp = Real.fromInt hp / 2.0
  fun ptToHalfPt pt = Real.round (pt * 2.0)

  fun degToAngle60000 deg = roundToInf (deg * 60000.0)
  fun angle60000ToDeg a = Real.fromLargeInt a / 60000.0
  fun fracToPct1000 f = roundToInf (f * 100000.0)
  fun pct1000ToFrac p = Real.fromLargeInt p / 100000.0

  fun parseRealAscii s =
    Real.fromString (String.map (fn #"-" => #"~" | c => c) (Ascii.trim s))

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
                 "in" => SOME (inchToEmu v)
               | "pt" => SOME (ptToEmu v)
               | "cm" => SOME (roundToInf (v * 360000.0))
               | "mm" => SOME (mmToEmu v)
               | "pc" => SOME (ptToEmu (v * 12.0))
               | "pi" => SOME (ptToEmu (v * 12.0))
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
