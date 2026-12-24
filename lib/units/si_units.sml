(* Ergonomic pre-constructed `Unit.t` constants across SI 2019, CGS/Gaussian/
   ESU/EMU, Imperial, US Customary, Nautical, Astronomical, Atomic/Hartree,
   Planck, Typography/CSS, IEC binary, affine temperatures, and logarithmic
   scales, plus lossless `lib/calendar` temporal bridges.

   Implements: SI_UNITS *)
structure SiUnits :> SI_UNITS =
struct
  val reg = UnitRegistry.default

  fun req (sym : string) : Unit.t =
    case UnitRegistry.lookupWithPrefix (reg, sym) of
      SOME u => u
    | NONE =>
        UnitError.fail (UnitError.UnknownUnit,
          "SiUnits: missing built-in unit '" ^ sym ^ "'")

  (* ---- SI Base & Coherent Derived Units ---- *)

  val one = Unit.dimensionless
  val percent = Unit.derived {
    name = "percent", symbol = "%",
    factor = Unit.factorFromRational (Rational.make (1, 100)),
    dim = Dimension.one
  }
  val ppm = Unit.derived {
    name = "parts per million", symbol = "ppm",
    factor = Unit.factorFromRational (Rational.make (1, 1000000)),
    dim = Dimension.one
  }
  val ppb = Unit.derived {
    name = "parts per billion", symbol = "ppb",
    factor = Unit.factorFromRational (Rational.make (1, 1000000000)),
    dim = Dimension.one
  }

  val meter = req "m"
  val kilogram = req "kg"
  val gram = req "g"
  val tonne = req "t"
  val second = req "s"
  val ampere = req "A"
  val kelvin = req "K"
  val mole = req "mol"
  val candela = req "cd"

  val radian = req "rad"
  val steradian = req "sr"
  val degree = req "deg"
  val arcmin = req "arcmin"
  val arcsec = req "arcsec"
  val turn = req "turn"
  val gradian = req "grad"

  val hertz = req "Hz"
  val newton = req "N"
  val pascal = req "Pa"
  val joule = req "J"
  val newtonMeter = Unit.withKind (Dimension.KindTorque, Unit.mul (newton, meter))
  val watt = req "W"
  val coulomb = req "C"
  val volt = req "V"
  val farad = req "F"
  val ohm = req "Ohm"
  val siemens = req "S"
  val weber = req "Wb"
  val tesla = req "T"
  val henry = req "H"
  val lumen = req "lm"
  val lux = req "lx"
  val becquerel = req "Bq"
  val gray = req "Gy"
  val sievert = req "Sv"
  val katal = req "kat"

  (* ---- Common SI Multiples & Non-SI Accepted Units ---- *)

  val kilometer = req "km"
  val centimeter = req "cm"
  val millimeter = req "mm"
  val micrometer = req "um"
  val nanometer = req "nm"
  val angstrom = req "Angstrom"

  val millisecond = req "ms"
  val microsecond = req "us"
  val nanosecond = req "ns"
  val minute = req "min"
  val hour = req "h"
  val day = req "d"
  val week = req "wk"
  val julianYear = req "yr"

  val liter = req "L"
  val milliliter = req "mL"
  val hectare = req "ha"

  val bar = req "bar"
  val atm = req "atm"
  val torr = req "Torr"
  val mmHg = req "mmHg"

  val electronVolt = req "eV"
  val dalton = req "Da"
  val barn = req "b"
  val kilowattHour = Unit.derived {
    name = "kilowatt-hour", symbol = "kWh",
    factor = Unit.factorFromInt 3600000,
    dim = Dimension.energy
  }

  (* ---- Affine Temperatures & Relative Temperature Deltas ---- *)

  val degC = req "degC"
  val degF = req "degF"
  val degR = req "degR"
  val deltaDegC = Unit.deltaOf degC
  val deltaDegF = Unit.deltaOf degF

  (* ---- Logarithmic & Non-Linear Scales ---- *)

  val decibel = req "dB"
  val dBm = req "dBm"
  val dBW = req "dBW"
  val dBV = req "dBV"
  val dBSPL = req "dBSPL"
  val neper = req "Np"
  val bel = req "B_log"
  val pH = req "pH"
  val octave = req "oct"
  val decade = req "dec"

  (* ---- CGS, ESU, EMU & Gaussian Units ---- *)

  val dyne = req "dyn"
  val erg = req "erg"
  val poise = req "P"
  val stokes = req "St"
  val gauss = req "G"
  val maxwell = req "Mx"
  val oersted = req "Oe"
  val statCoulomb = req "statC"
  val abAmpere = req "abA"

  (* ---- Imperial, US Customary & Nautical Units ---- *)

  val inch = req "in"
  val foot = req "ft"
  val usSurveyFoot = req "ft_us"
  val yard = req "yd"
  val mile = req "mi"
  val nauticalMile = req "nmi"
  val knot = req "kt"
  val acre = Unit.derived {
    name = "acre", symbol = "acre",
    factor = Unit.factorFromRational (Rational.make (40468564224, 10000000)),
    dim = Dimension.area
  }
  val pound = req "lb"
  val ounce = req "oz"
  val troyOunce = Unit.derived {
    name = "troy ounce", symbol = "ozt",
    factor = Unit.factorFromRational (Rational.make (311034768, 10000000000)),
    dim = Dimension.mass
  }
  val poundForce = req "lbf"
  val psi = req "psi"
  val gallonUs = req "gal_us"
  val gallonUk = req "gal_uk"
  val calorieIt = req "cal"
  val calorieTh = req "cal_th"
  val btuIt = req "Btu"
  val horsepower = req "hp"

  (* ---- Astronomical, Atomic/Planck, Typography & Information Units ---- *)

  val au = req "AU"
  val lightYear = req "ly"
  val parsec = req "pc"
  val jansky = req "Jy"
  val bohr = req "a_0"
  val hartree = req "E_h"
  val typographicPoint = req "pt"
  val pica = req "pica"
  val cssPixel = req "px"

  val bit = req "bit"
  val byte = req "B"
  val kibibyte = req "KiB"
  val mebibyte = req "MiB"
  val gibibyte = req "GiB"
  val tebibyte = req "TiB"
  val kilobyte = req "kB"
  val megabyte = req "MB"
  val gigabyte = req "GB"
  val terabyte = req "TB"

  (* ---- `lib/calendar` Bridges ---- *)

  val nanosPerSecInf : IntInf.int = IntInf.fromInt 1000000000

  fun fromDuration (d : DateTime.duration) : ExactQuantity.t =
    let
      val totalNanos = DateTime.durationToTotalNanos d
    in
      ExactQuantity.make (Rational.make (totalNanos, nanosPerSecInf), second)
    end

  fun fromDurationReal (d : DateTime.duration) : Quantity.t =
    Quantity.make (DateTime.durationToSecondsReal d, second)

  fun toDuration (q : Quantity.t) : DateTime.duration =
    let
      val secs = Quantity.valueIn (q, second)
      val nanosReal = secs * 1.0e9
      val () =
        if not (Real.isFinite nanosReal) then
          UnitError.fail (UnitError.Overflow, "Duration overflows finite nanoseconds")
        else ()
      val nanosInf =
        Real.toLargeInt IEEEReal.TO_NEAREST nanosReal
        handle Overflow =>
          UnitError.fail (UnitError.Overflow, "Duration overflows IntInf nanoseconds")
    in
      DateTime.durationFromNanos nanosInf
      handle CivilDate.CalendarError msg =>
        UnitError.fail (UnitError.Overflow, "Duration overflows DateTime.duration: " ^ msg)
    end

  fun toDurationExact (q : ExactQuantity.t) : DateTime.duration =
    let
      val secsRat = ExactQuantity.valueIn (q, second)
      val nanosRat = Rational.* (secsRat, Rational.fromIntInf nanosPerSecInf)
      val nanosInf = Rational.round nanosRat
    in
      DateTime.durationFromNanos nanosInf
      handle CivilDate.CalendarError msg =>
        UnitError.fail (UnitError.Overflow, "Duration overflows DateTime.duration: " ^ msg)
    end
end
