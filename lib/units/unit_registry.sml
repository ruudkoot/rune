(* Immutable persistent unit registries, unit systems, Pint/Astropy-style
   equivalency contexts, and declarative Pint-style definition DSL.

   Implements: UNIT_REGISTRY *)
structure UnitRegistry :> UNIT_REGISTRY =
struct
  datatype system =
      Si
    | Cgs
    | CgsEsu
    | CgsEmu
    | CgsGaussian
    | Imperial
    | UsCustomary
    | Nautical
    | Astronomical
    | Atomic
    | Planck
    | Typography
    | IecBinary
    | CustomSystem of string

  type equivalency_rule = {
    name : string,
    srcDim : Dimension.t,
    dstDim : Dimension.t,
    forward : real -> real,
    backward : real -> real
  }

  type context = {
    name : string,
    rules : equivalency_rule list
  }

  structure DimMap = OrdMapFn (struct
    type ord_key = Dimension.t
    val compare = Dimension.compare
  end)

  fun sysRank s =
    case s of
      Si => 0
    | Cgs => 1
    | CgsEsu => 2
    | CgsEmu => 3
    | CgsGaussian => 4
    | Imperial => 5
    | UsCustomary => 6
    | Nautical => 7
    | Astronomical => 8
    | Atomic => 9
    | Planck => 10
    | Typography => 11
    | IecBinary => 12
    | CustomSystem _ => 13

  fun compareSys (a, b) =
    case Int.compare (sysRank a, sysRank b) of
      EQUAL =>
        (case (a, b) of
          (CustomSystem sa, CustomSystem sb) => String.compare (sa, sb)
        | _ => EQUAL)
    | ord => ord

  structure SysMap = OrdMapFn (struct
    type ord_key = system
    val compare = compareSys
  end)

  type t = {
    limits : UnitLimits.t,
    units : Unit.t StringMap.map,
    aliases : string StringMap.map,
    prefixable : bool StringMap.map,
    prefixes : Unit.prefix StringMap.map,
    maxPrefixLen : int,
    preferred : Unit.t DimMap.map,
    systems : Unit.t list SysMap.map,
    baseDims : Dimension.base_dim StringMap.map
  }

  fun systemToString s =
    case s of
      Si => "SI"
    | Cgs => "CGS"
    | CgsEsu => "CGS-ESU"
    | CgsEmu => "CGS-EMU"
    | CgsGaussian => "CGS-Gaussian"
    | Imperial => "Imperial"
    | UsCustomary => "US-Customary"
    | Nautical => "Nautical"
    | Astronomical => "Astronomical"
    | Atomic => "Atomic"
    | Planck => "Planck"
    | Typography => "Typography"
    | IecBinary => "IEC-Binary"
    | CustomSystem name => name

  val empty : t = {
    limits = UnitLimits.default,
    units = StringMap.singleton ("1", Unit.dimensionless),
    aliases = StringMap.empty,
    prefixable = StringMap.singleton ("1", false),
    prefixes = StringMap.empty,
    maxPrefixLen = 0,
    preferred = DimMap.empty,
    systems = SysMap.empty,
    baseDims = StringMap.empty
  }

  fun limits (reg : t) = #limits reg

  fun withLimits lim (reg : t) : t =
    let
      val () = UnitLimits.validate lim
    in
      {
        limits = lim,
        units = #units reg,
        aliases = #aliases reg,
        prefixable = #prefixable reg,
        prefixes = #prefixes reg,
        maxPrefixLen = #maxPrefixLen reg,
        preferred = #preferred reg,
        systems = #systems reg,
        baseDims = #baseDims reg
      }
    end

  fun checkRegCapacity (reg : t, sym : string) : unit =
    let
      val lim = #limits reg
    in
      if not (StringMap.member (#units reg, sym))
         andalso StringMap.size (#units reg) >= #maxRegistryUnits lim then
        UnitError.fail (UnitError.LimitExceeded,
          "Registry unit count exceeds maxRegistryUnits ("
          ^ Int.toString (#maxRegistryUnits lim) ^ ")")
      else ()
    end

  fun registerUnit {unit, aliases, prefixable} (reg : t) : t =
    let
      val sym = Unit.symbol unit
      val () =
        if sym = "" then
          UnitError.fail (UnitError.InvalidArgument, "Unit symbol cannot be empty")
        else ()
      val () = checkRegCapacity (reg, sym)
      val units' = StringMap.insert (#units reg, sym, unit)
      val pref' = StringMap.insert (#prefixable reg, sym, prefixable)
      val uname = Unit.name unit
      val aliases0 =
        if uname <> "" andalso uname <> sym then
          StringMap.insert (#aliases reg, uname, sym)
        else #aliases reg
      val aliases' =
        List.foldl (fn (a, acc) =>
          if a = "" orelse a = sym then acc
          else StringMap.insert (acc, a, sym)) aliases0 aliases
    in
      {
        limits = #limits reg,
        units = units',
        aliases = aliases',
        prefixable = pref',
        prefixes = #prefixes reg,
        maxPrefixLen = #maxPrefixLen reg,
        preferred = #preferred reg,
        systems = #systems reg,
        baseDims = #baseDims reg
      }
    end

  fun registerAlias (alias, targetSymbol, reg : t) : t =
    if alias = "" then
      UnitError.fail (UnitError.InvalidArgument, "Alias cannot be empty")
    else
      let
        val canon =
          if StringMap.member (#units reg, targetSymbol) then targetSymbol
          else
            case StringMap.find (#aliases reg, targetSymbol) of
              SOME c => c
            | NONE =>
                UnitError.fail (UnitError.UnknownUnit,
                  "Alias target '" ^ targetSymbol ^ "' is not registered")
      in
        {
          limits = #limits reg,
          units = #units reg,
          aliases = StringMap.insert (#aliases reg, alias, canon),
          prefixable = #prefixable reg,
          prefixes = #prefixes reg,
          maxPrefixLen = #maxPrefixLen reg,
          preferred = #preferred reg,
          systems = #systems reg,
          baseDims = #baseDims reg
        }
      end

  fun registerPrefix (p : Unit.prefix, reg : t) : t =
    let
      val keys =
        [#symbol p, #unicodeSymbol p, #ucumCode p, #name p]
        @ (if #name p = "deka" then ["deca"]
           else if #name p = "micro" then ["\206\188"]
           else [])
      val (ps', maxL') =
        List.foldl (fn (k, (m, ml)) =>
          if k = "" then (m, ml)
          else (StringMap.insert (m, k, p), Int.max (ml, String.size k)))
          (#prefixes reg, #maxPrefixLen reg) keys
    in
      {
        limits = #limits reg,
        units = #units reg,
        aliases = #aliases reg,
        prefixable = #prefixable reg,
        prefixes = ps',
        maxPrefixLen = maxL',
        preferred = #preferred reg,
        systems = #systems reg,
        baseDims = #baseDims reg
      }
    end

  fun registerBaseDim (name, baseUnit, reg : t) : t =
    let
      val bd = Dimension.Custom name
      val reg1 = registerUnit {unit = baseUnit, aliases = [], prefixable = true} reg
    in
      {
        limits = #limits reg1,
        units = #units reg1,
        aliases = #aliases reg1,
        prefixable = #prefixable reg1,
        prefixes = #prefixes reg1,
        maxPrefixLen = #maxPrefixLen reg1,
        preferred = #preferred reg1,
        systems = #systems reg1,
        baseDims = StringMap.insert (#baseDims reg1, name, bd)
      }
    end

  fun registerPreferred (u, reg : t) : t =
    {
      limits = #limits reg,
      units = #units reg,
      aliases = #aliases reg,
      prefixable = #prefixable reg,
      prefixes = #prefixes reg,
      maxPrefixLen = #maxPrefixLen reg,
      preferred = DimMap.insert (#preferred reg, Unit.dimension u, u),
      systems = #systems reg,
      baseDims = #baseDims reg
    }

  fun registerSystem (sys, baseUnits, reg : t) : t =
    {
      limits = #limits reg,
      units = #units reg,
      aliases = #aliases reg,
      prefixable = #prefixable reg,
      prefixes = #prefixes reg,
      maxPrefixLen = #maxPrefixLen reg,
      preferred = #preferred reg,
      systems = SysMap.insert (#systems reg, sys, baseUnits),
      baseDims = #baseDims reg
    }

  fun lookup (reg : t, nameOrSym) : Unit.t option =
    case StringMap.find (#units reg, nameOrSym) of
      SOME u => SOME u
    | NONE =>
        (case StringMap.find (#aliases reg, nameOrSym) of
          SOME canon => StringMap.find (#units reg, canon)
        | NONE => NONE)

  fun lookupWithPrefix (reg : t, nameOrSym) : Unit.t option =
    case lookup (reg, nameOrSym) of
      SOME u => SOME u
    | NONE =>
        let
          val n = String.size nameOrSym
          fun tryLen k =
            if k <= 0 then NONE
            else
              let
                val pStr = String.substring (nameOrSym, 0, k)
                val uStr = String.extract (nameOrSym, k, NONE)
              in
                case (StringMap.find (#prefixes reg, pStr), lookup (reg, uStr)) of
                  (SOME p, SOME u) =>
                    let
                      val sym = Unit.symbol u
                      val isPref = Option.getOpt (StringMap.find (#prefixable reg, sym), false)
                    in
                      if isPref andalso Unit.isLinear u then
                        (SOME (Unit.withPrefix (p, u)) handle UnitError.Error _ => NONE)
                      else tryLen (k - 1)
                    end
                | _ => tryLen (k - 1)
              end
        in
          if n <= 1 orelse #maxPrefixLen reg <= 0 then NONE
          else tryLen (Int.min (n - 1, #maxPrefixLen reg))
        end

  fun preferredFor (reg : t, dim) = DimMap.find (#preferred reg, dim)

  fun systemBaseUnits (reg : t, sys) =
    Option.getOpt (SysMap.find (#systems reg, sys), [])

  fun allUnits (reg : t) = StringMap.values (#units reg)

  fun allAliases (reg : t) = StringMap.toList (#aliases reg)

  fun unitCount (reg : t) = StringMap.size (#units reg)

  (* ---- Built-in Registries ---- *)

  fun addPrefixes ps reg = List.foldl registerPrefix reg ps

  fun mkExact (n, d) = Unit.factorFromRational (Rational.make (n, d))
  fun mkExactInt n = Unit.factorFromInt n
  fun mkPi (n, d, p) = Unit.factorFromPi (Rational.make (n, d), Rational.fromInt p)

  val minimalSi : t =
    let
      val r0 = addPrefixes Unit.siPrefixes empty
      val m = Unit.baseUnit {name = "meter", symbol = "m", dim = Dimension.length}
      val kg = Unit.baseUnit {name = "kilogram", symbol = "kg", dim = Dimension.mass}
      val g = Unit.derived {
        name = "gram", symbol = "g",
        factor = mkExact (1, 1000), dim = Dimension.mass
      }
      val s = Unit.baseUnit {name = "second", symbol = "s", dim = Dimension.time}
      val amp = Unit.baseUnit {name = "ampere", symbol = "A", dim = Dimension.current}
      val k = Unit.baseUnit {name = "kelvin", symbol = "K", dim = Dimension.temperature}
      val mol = Unit.baseUnit {name = "mole", symbol = "mol", dim = Dimension.amount}
      val cd = Unit.baseUnit {name = "candela", symbol = "cd", dim = Dimension.luminousIntensity}

      val rad = Unit.baseUnit {name = "radian", symbol = "rad", dim = Dimension.angle}
      val sr = Unit.baseUnit {name = "steradian", symbol = "sr", dim = Dimension.solidAngle}
      val hz = Unit.baseUnit {name = "hertz", symbol = "Hz", dim = Dimension.frequency}
      val newton = Unit.baseUnit {name = "newton", symbol = "N", dim = Dimension.force}
      val pascal = Unit.baseUnit {name = "pascal", symbol = "Pa", dim = Dimension.pressure}
      val joule = Unit.baseUnit {name = "joule", symbol = "J", dim = Dimension.energy}
      val watt = Unit.baseUnit {name = "watt", symbol = "W", dim = Dimension.power}
      val coulomb = Unit.baseUnit {name = "coulomb", symbol = "C", dim = Dimension.charge}
      val volt = Unit.baseUnit {name = "volt", symbol = "V", dim = Dimension.voltage}
      val farad = Unit.baseUnit {name = "farad", symbol = "F", dim = Dimension.capacitance}
      val ohm = Unit.baseUnit {name = "ohm", symbol = "Ohm", dim = Dimension.resistance}
      val siemens = Unit.baseUnit {name = "siemens", symbol = "S", dim = Dimension.conductance}
      val weber = Unit.baseUnit {name = "weber", symbol = "Wb", dim = Dimension.magneticFlux}
      val tesla = Unit.baseUnit {name = "tesla", symbol = "T", dim = Dimension.magneticField}
      val henry = Unit.baseUnit {name = "henry", symbol = "H", dim = Dimension.inductance}
      val degC = Unit.withAffine {
        name = "degree Celsius", symbol = "degC",
        factor = Unit.factorOne,
        offset = mkExact (5463, 20),
        dim = Dimension.temperature
      }
      val lm = Unit.baseUnit {
        name = "lumen", symbol = "lm",
        dim = Dimension.luminousIntensity
      }
      val lx = Unit.baseUnit {
        name = "lux", symbol = "lx",
        dim = Dimension.divOp (Dimension.luminousIntensity, Dimension.area)
      }
      val bq = Unit.baseUnit {name = "becquerel", symbol = "Bq", dim = Dimension.activity}
      val gy = Unit.baseUnit {name = "gray", symbol = "Gy", dim = Dimension.absorbedDose}
      val sv = Unit.baseUnit {name = "sievert", symbol = "Sv", dim = Dimension.equivalentDose}
      val kat = Unit.baseUnit {
        name = "katal", symbol = "kat",
        dim = Dimension.divOp (Dimension.amount, Dimension.time)
      }

      val specs = [
        (m, ["metre", "meters", "metres"], true),
        (kg, ["kilograms", "kilogramme"], false),
        (g, ["gramme", "grams"], true),
        (s, ["sec", "seconds"], true),
        (amp, ["amp", "amperes"], true),
        (k, ["kelvins"], true),
        (mol, ["moles"], true),
        (cd, ["candelas"], true),
        (rad, ["radian", "radians"], true),
        (sr, ["steradian", "steradians"], true),
        (hz, ["hertz"], true),
        (newton, ["newtons"], true),
        (pascal, ["pascals"], true),
        (joule, ["joules"], true),
        (watt, ["watts"], true),
        (coulomb, ["coulombs"], true),
        (volt, ["volts"], true),
        (farad, ["farads"], true),
        (ohm, ["ohm", "ohms", "\206\169", "\226\132\166"], true),
        (siemens, ["siemens"], true),
        (weber, ["webers"], true),
        (tesla, ["teslas"], true),
        (henry, ["henries", "henrys"], true),
        (degC, ["celsius", "degree_Celsius", "\194\176C"], false),
        (lm, ["lumens"], true),
        (lx, ["lux"], true),
        (bq, ["becquerels"], true),
        (gy, ["grays"], true),
        (sv, ["sieverts"], true),
        (kat, ["katals"], true)
      ]
      val r1 =
        List.foldl (fn ((u, als, p), acc) =>
          registerUnit {unit = u, aliases = als, prefixable = p} acc) r0 specs
      val prefList = [
        hz, newton, pascal, joule, watt, coulomb, volt, farad,
        ohm, siemens, weber, tesla, henry, bq, gy, sv, kat
      ]
      val r2 = List.foldl registerPreferred r1 prefList
    in
      registerSystem (Si, [m, kg, s, amp, k, mol, cd], r2)
    end

  val default : t =
    let
      val r0 = addPrefixes Unit.iecPrefixes minimalSi
      fun lookupReq sym =
        case lookup (r0, sym) of
          SOME u => u
        | NONE => UnitError.fail (UnitError.UnknownUnit, "Missing SI unit " ^ sym)
      val m = lookupReq "m"
      val kg = lookupReq "kg"
      val g = lookupReq "g"
      val s = lookupReq "s"
      val amp = lookupReq "A"
      val k = lookupReq "K"
      val mol = lookupReq "mol"
      val cd = lookupReq "cd"
      val rad = lookupReq "rad"
      val pa = lookupReq "Pa"
      val joule = lookupReq "J"
      val watt = lookupReq "W"
      val volt = lookupReq "V"
      val degC = lookupReq "degC"
      val cm = Unit.withPrefix (valOf (Unit.lookupPrefix "c"), m)

      (* Time *)
      val minU = Unit.derived {name = "minute", symbol = "min", factor = mkExactInt 60, dim = Dimension.time}
      val hrU = Unit.derived {name = "hour", symbol = "h", factor = mkExactInt 3600, dim = Dimension.time}
      val dayU = Unit.derived {name = "day", symbol = "d", factor = mkExactInt 86400, dim = Dimension.time}
      val wkU = Unit.derived {name = "week", symbol = "wk", factor = mkExactInt 604800, dim = Dimension.time}
      val yrU = Unit.derived {name = "year", symbol = "yr", factor = mkExactInt 31557600, dim = Dimension.time}

      (* Angle *)
      val degU = Unit.derived {name = "degree", symbol = "deg", factor = mkPi (1, 180, 1), dim = Dimension.angle}
      val arcminU = Unit.derived {name = "arcminute", symbol = "arcmin", factor = mkPi (1, 10800, 1), dim = Dimension.angle}
      val arcsecU = Unit.derived {name = "arcsecond", symbol = "arcsec", factor = mkPi (1, 648000, 1), dim = Dimension.angle}
      val gradU = Unit.derived {name = "gradian", symbol = "grad", factor = mkPi (1, 200, 1), dim = Dimension.angle}
      val turnU = Unit.derived {name = "turn", symbol = "turn", factor = mkPi (2, 1, 1), dim = Dimension.angle}
      val rpmU = Unit.derived {
        name = "revolutions per minute", symbol = "rpm",
        factor = mkPi (1, 30, 1), dim = Dimension.angularVelocity
      }

      (* Area, Volume, Mass, Energy, Pressure *)
      val haU = Unit.derived {name = "hectare", symbol = "ha", factor = mkExactInt 10000, dim = Dimension.area}
      val areU = Unit.derived {name = "are", symbol = "are", factor = mkExactInt 100, dim = Dimension.area}
      val literU = Unit.derived {name = "liter", symbol = "L", factor = mkExact (1, 1000), dim = Dimension.volume}
      val tonneU = Unit.derived {name = "tonne", symbol = "t", factor = mkExactInt 1000, dim = Dimension.mass}
      val daltonU = Unit.derived {
        name = "dalton", symbol = "Da",
        factor = Unit.factorMeasured (1.66053906892e~27, 5.2e~37),
        dim = Dimension.mass
      }
      val angstromU = Unit.derived {
        name = "angstrom", symbol = "Angstrom",
        factor = mkExact (1, 10000000000), dim = Dimension.length
      }
      val barnU = Unit.derived {
        name = "barn", symbol = "b",
        factor = mkExact (1, IntInf.pow (10, 28)), dim = Dimension.area
      }
      val evU = Unit.derived {
        name = "electronvolt", symbol = "eV",
        factor = mkExact (1602176634, IntInf.pow (10, 28)),
        dim = Dimension.energy
      }
      val barU = Unit.derived {name = "bar", symbol = "bar", factor = mkExactInt 100000, dim = Dimension.pressure}
      val atmU = Unit.derived {name = "standard atmosphere", symbol = "atm", factor = mkExactInt 101325, dim = Dimension.pressure}
      val torrU = Unit.derived {name = "torr", symbol = "Torr", factor = mkExact (101325, 760), dim = Dimension.pressure}
      val mmHgU = Unit.derived {
        name = "millimeter of mercury", symbol = "mmHg",
        factor = mkExact (133322387415, 1000000000), dim = Dimension.pressure
      }
      val calItU = Unit.derived {
        name = "calorie", symbol = "cal",
        factor = mkExact (41868, 10000), dim = Dimension.energy
      }
      val calThU = Unit.derived {
        name = "thermochemical calorie", symbol = "cal_th",
        factor = mkExact (4184, 1000), dim = Dimension.energy
      }

      (* Affine & other temperature *)
      val degF = Unit.withAffine {
        name = "degree Fahrenheit", symbol = "degF",
        factor = mkExact (5, 9),
        offset = mkExact (45967, 180),
        dim = Dimension.temperature
      }
      val degR = Unit.derived {
        name = "degree Rankine", symbol = "degR",
        factor = mkExact (5, 9),
        dim = Dimension.temperature
      }
      val degRe = Unit.withAffine {
        name = "degree Reaumur", symbol = "degRe",
        factor = mkExact (5, 4),
        offset = mkExact (5463, 20),
        dim = Dimension.temperature
      }

      (* Imperial & US Customary *)
      val inchU = Unit.derived {name = "inch", symbol = "in", factor = mkExact (254, 10000), dim = Dimension.length}
      val ftU = Unit.derived {name = "foot", symbol = "ft", factor = mkExact (3048, 10000), dim = Dimension.length}
      val ydU = Unit.derived {name = "yard", symbol = "yd", factor = mkExact (9144, 10000), dim = Dimension.length}
      val miU = Unit.derived {name = "mile", symbol = "mi", factor = mkExact (1609344, 1000), dim = Dimension.length}
      val ftUsU = Unit.derived {name = "US survey foot", symbol = "ft_us", factor = mkExact (1200, 3937), dim = Dimension.length}
      val lbU = Unit.derived {name = "pound", symbol = "lb", factor = mkExact (45359237, 100000000), dim = Dimension.mass}
      val ozU = Unit.derived {name = "ounce", symbol = "oz", factor = mkExact (45359237, 1600000000), dim = Dimension.mass}
      val grU = Unit.derived {name = "grain", symbol = "gr", factor = mkExact (45359237, 700000000000), dim = Dimension.mass}
      val lbfU = Unit.derived {
        name = "pound-force", symbol = "lbf",
        factor = mkExact (44482216152605, 10000000000000), dim = Dimension.force
      }
      val slugU = Unit.derived {
        name = "slug", symbol = "slug",
        factor = mkExact (44482216152605, 3048000000000), dim = Dimension.mass
      }
      val tonUsU = Unit.derived {
        name = "short ton", symbol = "ton_us",
        factor = mkExact (90718474, 100000), dim = Dimension.mass
      }
      val tonUkU = Unit.derived {
        name = "long ton", symbol = "ton_uk",
        factor = mkExact (10160469088, 10000000), dim = Dimension.mass
      }
      val psiFactor = mkExact (8896443230521, 1290320000)
      val psiU = Unit.derived {
        name = "pound per square inch", symbol = "psi",
        factor = psiFactor, dim = Dimension.pressure
      }
      val psigU = Unit.withAffine {
        name = "pound per square inch gauge", symbol = "psig",
        factor = psiFactor,
        offset = mkExactInt 101325,
        dim = Dimension.pressure
      }
      val btuU = Unit.derived {
        name = "British thermal unit", symbol = "Btu",
        factor = mkExact (105505585262, 100000000), dim = Dimension.energy
      }
      val hpU = Unit.derived {
        name = "horsepower", symbol = "hp",
        factor = mkExact (74569987158227022, 100000000000000), dim = Dimension.power
      }
      val galUsU = Unit.derived {
        name = "US gallon", symbol = "gal_us",
        factor = mkExact (3785411784, 1000000000000), dim = Dimension.volume
      }
      val qtUsU = Unit.derived {
        name = "US quart", symbol = "qt_us",
        factor = mkExact (946352946, 1000000000000), dim = Dimension.volume
      }
      val ptUsU = Unit.derived {
        name = "US pint", symbol = "pt_us",
        factor = mkExact (473176473, 1000000000000), dim = Dimension.volume
      }
      val flOzUsU = Unit.derived {
        name = "US fluid ounce", symbol = "fl_oz_us",
        factor = mkExact (295735295625, 10000000000000000), dim = Dimension.volume
      }
      val galUkU = Unit.derived {
        name = "Imperial gallon", symbol = "gal_uk",
        factor = mkExact (454609, 100000000), dim = Dimension.volume
      }
      val mphU = Unit.derived {
        name = "miles per hour", symbol = "mph",
        factor = mkExact (1609344, 3600000), dim = Dimension.velocity
      }

      (* Nautical *)
      val nmiU = Unit.derived {name = "nautical mile", symbol = "nmi", factor = mkExactInt 1852, dim = Dimension.length}
      val ktU = Unit.derived {name = "knot", symbol = "kt", factor = mkExact (1852, 3600), dim = Dimension.velocity}
      val fathomU = Unit.derived {name = "fathom", symbol = "fathom", factor = mkExact (18288, 10000), dim = Dimension.length}

      (* CGS / ESU / EMU / Gaussian *)
      val dynU = Unit.derived {name = "dyne", symbol = "dyn", factor = mkExact (1, 100000), dim = Dimension.force}
      val ergU = Unit.derived {name = "erg", symbol = "erg", factor = mkExact (1, 10000000), dim = Dimension.energy}
      val baU = Unit.derived {name = "barye", symbol = "Ba", factor = mkExact (1, 10), dim = Dimension.pressure}
      val poiseU = Unit.derived {name = "poise", symbol = "P", factor = mkExact (1, 10), dim = Dimension.dynamicViscosity}
      val stokesU = Unit.derived {
        name = "stokes", symbol = "St",
        factor = mkExact (1, 10000),
        dim = Dimension.divOp (Dimension.area, Dimension.time)
      }
      val galileoU = Unit.derived {name = "galileo", symbol = "Gal", factor = mkExact (1, 100), dim = Dimension.acceleration}
      val gaussU = Unit.derived {name = "gauss", symbol = "G", factor = mkExact (1, 10000), dim = Dimension.magneticField}
      val mxU = Unit.derived {name = "maxwell", symbol = "Mx", factor = mkExact (1, 100000000), dim = Dimension.magneticFlux}
      val oeU = Unit.derived {
        name = "oersted", symbol = "Oe",
        factor = mkPi (250, 1, ~1),
        dim = Dimension.divOp (Dimension.current, Dimension.length)
      }
      val abCU = Unit.derived {name = "abcoulomb", symbol = "abC", factor = mkExactInt 10, dim = Dimension.charge}
      val abAU = Unit.derived {name = "abampere", symbol = "abA", factor = mkExactInt 10, dim = Dimension.current}
      val abVU = Unit.derived {name = "abvolt", symbol = "abV", factor = mkExact (1, 100000000), dim = Dimension.voltage}
      val statCU = Unit.derived {name = "statcoulomb", symbol = "statC", factor = mkExact (1, 2997924580), dim = Dimension.charge}
      val statAU = Unit.derived {name = "statampere", symbol = "statA", factor = mkExact (1, 2997924580), dim = Dimension.current}
      val statVU = Unit.derived {name = "statvolt", symbol = "statV", factor = mkExact (299792458, 1000000), dim = Dimension.voltage}

      (* Astronomical *)
      val auU = Unit.derived {
        name = "astronomical unit", symbol = "AU",
        factor = mkExact (149597870700, 1), dim = Dimension.length
      }
      val lyU = Unit.derived {
        name = "light-year", symbol = "ly",
        factor = mkExact (9460730472580800, 1), dim = Dimension.length
      }
      val pcU = Unit.derived {
        name = "parsec", symbol = "pc",
        factor = mkPi (96939420213600000, 1, ~1), dim = Dimension.length
      }
      val mSunU = Unit.derived {
        name = "solar mass", symbol = "M_sun",
        factor = Unit.factorMeasured (1.988409870698051e30, 4.4e25),
        dim = Dimension.mass
      }
      val rSunU = Unit.derived {
        name = "solar radius", symbol = "R_sun",
        factor = mkExactInt 695700000, dim = Dimension.length
      }
      val lSunU = Unit.derived {
        name = "solar luminosity", symbol = "L_sun",
        factor = Unit.factorFromRational (Rational.fromIntInf (IntInf.* (3828, IntInf.pow (10, 23)))),
        dim = Dimension.power
      }
      val jyU = Unit.derived {
        name = "jansky", symbol = "Jy",
        factor = mkExact (1, IntInf.pow (10, 26)),
        dim = Dimension.fromExponents [(Dimension.Mass, Rational.one), (Dimension.Time, Rational.fromInt ~2)]
      }

      (* Atomic (Hartree) *)
      val a0U = Unit.derived {
        name = "Bohr radius", symbol = "a_0",
        factor = Unit.factorMeasured (5.29177210544e~11, 8.2e~21), dim = Dimension.length
      }
      val meU = Unit.derived {
        name = "electron mass", symbol = "m_e",
        factor = Unit.factorMeasured (9.1093837139e~31, 2.8e~40), dim = Dimension.mass
      }
      val ehU = Unit.derived {
        name = "Hartree energy", symbol = "E_h",
        factor = Unit.factorMeasured (4.3597447222060e~18, 4.8e~30), dim = Dimension.energy
      }
      val hbarU = Unit.derived {
        name = "reduced Planck constant", symbol = "hbar",
        factor = Unit.factorFromPi (Rational.make (662607015, IntInf.pow (10, 42) * 2), Rational.fromInt ~1),
        dim = Dimension.fromExponents [(Dimension.Mass, Rational.one), (Dimension.Length, Rational.fromInt 2), (Dimension.Time, Rational.fromInt ~1)]
      }
      val tauU = Unit.derived {
        name = "atomic unit of time", symbol = "t_au",
        factor = Unit.factorMeasured (2.4188843265864e~17, 2.6e~29), dim = Dimension.time
      }
      val eChargeU = Unit.derived {
        name = "elementary charge", symbol = "e_charge",
        factor = mkExact (1602176634, IntInf.pow (10, 28)), dim = Dimension.charge
      }

      (* Planck *)
      val lpU = Unit.derived {
        name = "Planck length", symbol = "l_P",
        factor = Unit.factorMeasured (1.616255e~35, 1.8e~40), dim = Dimension.length
      }
      val mpU = Unit.derived {
        name = "Planck mass", symbol = "m_P",
        factor = Unit.factorMeasured (2.176434e~8, 2.4e~13), dim = Dimension.mass
      }
      val tpU = Unit.derived {
        name = "Planck time", symbol = "t_P",
        factor = Unit.factorMeasured (5.391247e~44, 6.0e~49), dim = Dimension.time
      }
      val tempPU = Unit.derived {
        name = "Planck temperature", symbol = "T_P",
        factor = Unit.factorMeasured (1.416784e32, 1.6e27), dim = Dimension.temperature
      }

      (* Typography *)
      val ptTypoU = Unit.derived {name = "point", symbol = "pt", factor = mkExact (254, 720000), dim = Dimension.length}
      val picaU = Unit.derived {name = "pica", symbol = "pica", factor = mkExact (254, 60000), dim = Dimension.length}
      val pxU = Unit.derived {name = "CSS pixel", symbol = "px", factor = mkExact (254, 960000), dim = Dimension.length}

      (* Information / IEC *)
      val bitU = Unit.baseUnit {name = "bit", symbol = "bit", dim = Dimension.information}
      val byteU = Unit.derived {name = "byte", symbol = "B", factor = mkExactInt 8, dim = Dimension.information}

      (* Logarithmic *)
      val logDim = Dimension.withKind (Dimension.KindLogRatio, Dimension.one)
      val dbU = Unit.withLog {
        name = "decibel", symbol = "dB",
        base = 10.0, refFactor = Unit.factorOne, multiplier = 10.0, dim = logDim
      }
      val belU = Unit.withLog {
        name = "bel", symbol = "B_log",
        base = 10.0, refFactor = Unit.factorOne, multiplier = 1.0, dim = logDim
      }
      val npU = Unit.withLog {
        name = "neper", symbol = "Np",
        base = Math.e, refFactor = Unit.factorOne, multiplier = 1.0, dim = logDim
      }
      val dbmU = Unit.withLog {
        name = "decibel-milliwatt", symbol = "dBm",
        base = 10.0, refFactor = mkExact (1, 1000), multiplier = 10.0, dim = Dimension.power
      }
      val dbwU = Unit.withLog {
        name = "decibel-watt", symbol = "dBW",
        base = 10.0, refFactor = Unit.factorOne, multiplier = 10.0, dim = Dimension.power
      }
      val dbvU = Unit.withLog {
        name = "decibel-volt", symbol = "dBV",
        base = 10.0, refFactor = Unit.factorOne, multiplier = 20.0, dim = Dimension.voltage
      }
      val dbsplU = Unit.withLog {
        name = "decibel sound pressure level", symbol = "dBSPL",
        base = 10.0, refFactor = mkExact (2, 100000), multiplier = 20.0, dim = Dimension.pressure
      }
      val phDim = Dimension.fromExponents [(Dimension.Amount, Rational.one), (Dimension.Length, Rational.fromInt ~3)]
      val phU = Unit.withLog {
        name = "pH", symbol = "pH",
        base = 10.0, refFactor = mkExactInt 1000, multiplier = ~1.0, dim = phDim
      }
      val octU = Unit.withLog {
        name = "octave", symbol = "oct",
        base = 2.0, refFactor = Unit.factorOne, multiplier = 1.0, dim = logDim
      }
      val decU = Unit.withLog {
        name = "decade", symbol = "dec",
        base = 10.0, refFactor = Unit.factorOne, multiplier = 1.0, dim = logDim
      }

      val extraSpecs = [
        (minU, ["mins", "minute", "minutes"], false),
        (hrU, ["hr", "hrs", "hour", "hours"], false),
        (dayU, ["day", "days"], false),
        (wkU, ["week", "weeks"], false),
        (yrU, ["a", "year", "years"], true),
        (degU, ["degree", "degrees", "\194\176"], false),
        (arcminU, ["arcminute", "arcminutes"], false),
        (arcsecU, ["arcsecond", "arcseconds"], false),
        (gradU, ["gon", "gradian", "gradians"], false),
        (turnU, ["rev", "cycle", "turns"], false),
        (rpmU, [], false),
        (haU, ["hectares"], false),
        (areU, ["ares"], false),
        (literU, ["l", "litre", "liters", "litres"], true),
        (tonneU, ["tonne", "tonnes", "metric_ton"], true),
        (daltonU, ["u", "amu"], true),
        (angstromU, ["\195\133", "\226\132\171"], false),
        (barnU, ["barns"], true),
        (evU, ["electronvolts"], true),
        (barU, ["bars"], true),
        (atmU, ["atmosphere"], false),
        (torrU, ["torr"], true),
        (mmHgU, [], false),
        (calItU, ["cal_IT", "calorie"], true),
        (calThU, [], true),
        (degF, ["fahrenheit", "degree_Fahrenheit", "\194\176F"], false),
        (degR, ["rankine", "degree_Rankine"], false),
        (degRe, ["reaumur"], false),
        (inchU, ["inch", "inches"], false),
        (ftU, ["foot", "feet"], false),
        (ydU, ["yard", "yards"], false),
        (miU, ["mile", "miles"], false),
        (ftUsU, ["survey_foot"], false),
        (lbU, ["lbm", "pound", "pounds"], false),
        (ozU, ["ounce", "ounces"], false),
        (grU, ["grain", "grains"], false),
        (lbfU, ["pound_force"], false),
        (slugU, ["slugs"], false),
        (tonUsU, ["short_ton", "ton"], false),
        (tonUkU, ["long_ton"], false),
        (psiU, [], false),
        (psigU, [], false),
        (btuU, ["BTU", "Btu_IT"], false),
        (hpU, ["horsepower"], false),
        (galUsU, ["gal", "gallon"], false),
        (qtUsU, ["qt", "quart"], false),
        (ptUsU, ["pt_liq", "pint"], false),
        (flOzUsU, ["fl_oz"], false),
        (galUkU, ["imp_gal"], false),
        (mphU, [], false),
        (nmiU, ["NM", "nautical_mile"], false),
        (ktU, ["kn", "knot", "knots"], false),
        (fathomU, ["fathoms"], false),
        (dynU, ["dyne", "dynes"], true),
        (ergU, ["ergs"], true),
        (baU, ["barye"], true),
        (poiseU, ["poise"], true),
        (stokesU, ["stokes"], true),
        (galileoU, ["galileo"], true),
        (gaussU, ["gauss"], true),
        (mxU, ["maxwell"], true),
        (oeU, ["oersted"], true),
        (abCU, [], true),
        (abAU, [], true),
        (abVU, [], true),
        (statCU, ["Fr", "esu"], true),
        (statAU, [], true),
        (statVU, [], true),
        (auU, ["au", "ua"], false),
        (lyU, ["light_year"], true),
        (pcU, ["parsec"], true),
        (mSunU, ["Msun"], false),
        (rSunU, ["Rsun"], false),
        (lSunU, ["Lsun"], false),
        (jyU, ["jansky"], true),
        (a0U, ["bohr"], false),
        (meU, [], false),
        (ehU, ["hartree"], false),
        (hbarU, [], false),
        (tauU, [], false),
        (eChargeU, [], false),
        (lpU, [], false),
        (mpU, [], false),
        (tpU, [], false),
        (tempPU, [], false),
        (ptTypoU, ["point_typo"], false),
        (picaU, ["pc_typo"], false),
        (pxU, ["pixel"], false),
        (bitU, ["bits"], true),
        (byteU, ["byte", "bytes"], true),
        (dbU, ["decibel"], false),
        (belU, [], false),
        (npU, ["neper"], false),
        (dbmU, [], false),
        (dbwU, [], false),
        (dbvU, [], false),
        (dbsplU, [], false),
        (phU, [], false),
        (octU, ["octave"], false),
        (decU, ["decade"], false)
      ]

      val r1 =
        List.foldl (fn ((u, als, p), acc) =>
          registerUnit {unit = u, aliases = als, prefixable = p} acc) r0 extraSpecs

      val sysList = [
        (Cgs, [cm, g, s]),
        (CgsEsu, [cm, g, s, statAU]),
        (CgsEmu, [cm, g, s, abAU]),
        (CgsGaussian, [cm, g, s]),
        (Imperial, [ftU, lbU, s, amp, k, mol, cd]),
        (UsCustomary, [ftU, lbU, s, amp, k, mol, cd]),
        (Nautical, [nmiU, kg, s, amp, k, mol, cd]),
        (Astronomical, [auU, mSunU, yrU, amp, k, mol, cd]),
        (Atomic, [a0U, meU, tauU, eChargeU, k, mol, cd]),
        (Planck, [lpU, mpU, tpU, tempPU]),
        (Typography, [pxU, kg, s, amp, k, mol, cd]),
        (IecBinary, [m, kg, s, amp, k, mol, cd, bitU])
      ]
    in
      List.foldl (fn ((sys, us), acc) => registerSystem (sys, us, acc)) r1 sysList
    end

  (* ---- Equivalency Contexts ---- *)

  val cSi = 299792458.0
  val hSi = 6.62607015e~34
  val kbSi = 1.380649e~23

  fun invProp k x =
    if not (Real.isFinite x) orelse x <= 0.0 then
      UnitError.fail (UnitError.InvalidArgument, "Equivalency requires strictly positive finite value")
    else k / x

  fun linProp (k : real) (x : real) : real = k * x

  fun spectroscopy () : context =
    let
      val dimLen = Dimension.length
      val dimFreq = Dimension.frequency
      val dimWave = Dimension.inv Dimension.length
      val dimEnergy = Dimension.energy
      val hc = hSi * cSi
    in
      {
        name = "Spectroscopy",
        rules = [
          {name = "wavelength <-> frequency", srcDim = dimLen, dstDim = dimFreq,
           forward = invProp cSi, backward = invProp cSi},
          {name = "wavelength <-> wavenumber", srcDim = dimLen, dstDim = dimWave,
           forward = invProp 1.0, backward = invProp 1.0},
          {name = "wavelength <-> photon energy", srcDim = dimLen, dstDim = dimEnergy,
           forward = invProp hc, backward = invProp hc},
          {name = "frequency <-> photon energy", srcDim = dimFreq, dstDim = dimEnergy,
           forward = linProp hSi, backward = linProp (1.0 / hSi)},
          {name = "frequency <-> wavenumber", srcDim = dimFreq, dstDim = dimWave,
           forward = linProp (1.0 / cSi), backward = linProp cSi},
          {name = "wavenumber <-> photon energy", srcDim = dimWave, dstDim = dimEnergy,
           forward = linProp hc, backward = linProp (1.0 / hc)}
        ]
      }
    end

  fun boltzmann () : context =
    {
      name = "Boltzmann",
      rules = [
        {name = "temperature <-> thermal energy",
         srcDim = Dimension.temperature,
         dstDim = Dimension.energy,
         forward = linProp kbSi,
         backward = linProp (1.0 / kbSi)}
      ]
    }

  fun massEnergy () : context =
    let
      val c2 = cSi * cSi
    in
      {
        name = "MassEnergy",
        rules = [
          {name = "mass <-> relativistic energy",
           srcDim = Dimension.mass,
           dstDim = Dimension.energy,
           forward = linProp c2,
           backward = linProp (1.0 / c2)}
        ]
      }
    end

  fun chemistry {molarMassKgPerMol} : context =
    if not (Real.isFinite molarMassKgPerMol) orelse molarMassKgPerMol <= 0.0 then
      UnitError.fail (UnitError.InvalidArgument, "molarMassKgPerMol must be finite and strictly positive")
    else
      let
        val dimMolConc = Dimension.divOp (Dimension.amount, Dimension.volume)
        val dimMassConc = Dimension.divOp (Dimension.mass, Dimension.volume)
      in
        {
          name = "Chemistry",
          rules = [
            {name = "amount <-> mass",
             srcDim = Dimension.amount,
             dstDim = Dimension.mass,
             forward = linProp molarMassKgPerMol,
             backward = linProp (1.0 / molarMassKgPerMol)},
            {name = "molar concentration <-> mass concentration",
             srcDim = dimMolConc,
             dstDim = dimMassConc,
             forward = linProp molarMassKgPerMol,
             backward = linProp (1.0 / molarMassKgPerMol)}
          ]
        }
      end

  fun gaussianEm () : context =
    let
      (* 1 C = 10 * c_SI statC; 1 statC = 10^-4.5 kg^(1/2)*m^(3/2)*s^-1 *)
      val half = Rational.make (1, 2)
      val threeHalf = Rational.make (3, 2)
      val negHalf = Rational.make (~1, 2)
      val neg1 = Rational.fromInt ~1
      val gaussChargeDim = Dimension.fromExponents [
        (Dimension.Mass, half),
        (Dimension.Length, threeHalf),
        (Dimension.Time, neg1)
      ]
      val gaussBFieldDim = Dimension.fromExponents [
        (Dimension.Mass, half),
        (Dimension.Length, negHalf),
        (Dimension.Time, neg1)
      ]
      val statCInSiMech = Math.sqrt 10.0 * 1.0e~5 (* 10^-4.5 *)
      val coulombToGaussMech = 10.0 * cSi * statCInSiMech
      val teslaToGaussB = 1.0e4 * Math.sqrt 1.0e~1 (* 1 T = 10^4 G, 1 G = 10^-0.5 kg^(1/2) m^(-1/2) s^-1 *)
    in
      {
        name = "GaussianEm",
        rules = [
          {name = "SI charge <-> Gaussian charge",
           srcDim = Dimension.charge,
           dstDim = gaussChargeDim,
           forward = linProp coulombToGaussMech,
           backward = linProp (1.0 / coulombToGaussMech)},
          {name = "SI magnetic field <-> Gaussian magnetic field",
           srcDim = Dimension.magneticField,
           dstDim = gaussBFieldDim,
           forward = linProp teslaToGaussB,
           backward = linProp (1.0 / teslaToGaussB)}
        ]
      }
    end

  fun customContext {name, rules} : context = {name = name, rules = rules}

  fun composeContexts (name, ctxs) : context =
    {
      name = name,
      rules = List.concat (List.map #rules ctxs)
    }

  fun contextName (ctx : context) = #name ctx
  fun contextRules (ctx : context) = #rules ctx

  (* ---- Declarative Pint-style DSL Loader ---- *)

  datatype expr_ast =
      ENum of Rational.t * SourcePos.span
    | EReal of real * SourcePos.span
    | EId of string * SourcePos.span
    | EMul of expr_ast * expr_ast * SourcePos.span
    | EDiv of expr_ast * expr_ast * SourcePos.span
    | EPow of expr_ast * Rational.t * SourcePos.span

  datatype rhs_def =
      DefExpr of expr_ast
    | DefAffine of {
        expr : expr_ast,
        offsetRat : Rational.t option,
        offsetReal : real,
        offsetSign : int,
        span : SourcePos.span
      }
    | DefAlias of string * SourcePos.span

  datatype stmt =
      StmtDim of {name : string, unitName : string option, span : SourcePos.span}
    | StmtPrefix of {name : string, sym : string, factor : Rational.t, span : SourcePos.span}
    | StmtUnit of {lhs : string, def : rhs_def, span : SourcePos.span}

  datatype tok =
      TId of string * SourcePos.span
    | TInt of string * SourcePos.span
    | TFloat of string * SourcePos.span
    | TPlus of SourcePos.span
    | TMinus of SourcePos.span
    | TStar of SourcePos.span
    | TSlash of SourcePos.span
    | TCaret of SourcePos.span
    | TLParen of SourcePos.span
    | TRParen of SourcePos.span
    | TEq of SourcePos.span

  fun tokSpan t =
    case t of
      TId (_, sp) => sp
    | TInt (_, sp) => sp
    | TFloat (_, sp) => sp
    | TPlus sp => sp
    | TMinus sp => sp
    | TStar sp => sp
    | TSlash sp => sp
    | TCaret sp => sp
    | TLParen sp => sp
    | TRParen sp => sp
    | TEq sp => sp

  fun mkPos (lineNum, colNum, byteOff) : SourcePos.pos = {
    byteOffset = IntInf.fromInt byteOff,
    bitOffset = 0,
    line = lineNum,
    column = colNum
  }

  fun mkSpan (srcName, lineNum, c1, b1, c2, b2) : SourcePos.span = {
    source = srcName,
    startPos = mkPos (lineNum, c1, b1),
    endPos = mkPos (lineNum, c2, b2)
  }

  fun isIdentStart c =
    Ascii.isAlpha c orelse c = #"_" orelse c = #"[" orelse c = #"]"

  fun isIdentChar c =
    Ascii.isAlphaNum c orelse c = #"_" orelse c = #"[" orelse c = #"]"

  fun tokenizeLine (lim : UnitLimits.t, srcName, lineNum, lineStartByte, lineStr) : tok list =
    let
      val len = String.size lineStr
      fun scan (i, acc, count) =
        if i >= len then List.rev acc
        else
          let
            val c = String.sub (lineStr, i)
          in
            if Ascii.isSpace c then scan (i + 1, acc, count)
            else if c = #"#" then List.rev acc
            else if c = #"/" andalso i + 1 < len andalso String.sub (lineStr, i + 1) = #"/" then List.rev acc
            else if count >= #maxTokens lim then
              UnitError.failAt (UnitError.LimitExceeded,
                mkSpan (srcName, lineNum, i + 1, lineStartByte + i, i + 2, lineStartByte + i + 1),
                "Definition line exceeds maxTokens")
            else
              let
                fun push (t, nextI) = scan (nextI, t :: acc, count + 1)
                fun sp1 () = mkSpan (srcName, lineNum, i + 1, lineStartByte + i, i + 2, lineStartByte + i + 1)
              in
                case c of
                  #"+" => push (TPlus (sp1 ()), i + 1)
                | #"-" => push (TMinus (sp1 ()), i + 1)
                | #"*" => push (TStar (sp1 ()), i + 1)
                | #"/" => push (TSlash (sp1 ()), i + 1)
                | #"^" => push (TCaret (sp1 ()), i + 1)
                | #"(" => push (TLParen (sp1 ()), i + 1)
                | #")" => push (TRParen (sp1 ()), i + 1)
                | #"=" => push (TEq (sp1 ()), i + 1)
                | #"~" => push (TMinus (sp1 ()), i + 1)
                | _ =>
                    if Ascii.isDigit c then
                      let
                        fun takeDigits j =
                          if j < len andalso Ascii.isDigit (String.sub (lineStr, j)) then takeDigits (j + 1) else j
                        val j0 = takeDigits i
                        val isDot = j0 < len andalso String.sub (lineStr, j0) = #"."
                        val j1 = if isDot then takeDigits (j0 + 1) else j0
                        val hasExp =
                          j1 < len andalso (String.sub (lineStr, j1) = #"e" orelse String.sub (lineStr, j1) = #"E")
                        val (isFloat, jEnd) =
                          if hasExp then
                            let
                              val j2 =
                                if j1 + 1 < len
                                   andalso (String.sub (lineStr, j1 + 1) = #"+"
                                            orelse String.sub (lineStr, j1 + 1) = #"-"
                                            orelse Ascii.isDigit (String.sub (lineStr, j1 + 1))) then
                                  if (String.sub (lineStr, j1 + 1) = #"+" orelse String.sub (lineStr, j1 + 1) = #"-")
                                     andalso j1 + 2 < len andalso Ascii.isDigit (String.sub (lineStr, j1 + 2)) then
                                    takeDigits (j1 + 2)
                                  else if Ascii.isDigit (String.sub (lineStr, j1 + 1)) then
                                    takeDigits (j1 + 1)
                                  else j1
                                else j1
                            in
                              if j2 > j1 then (true, j2) else (isDot, j1)
                            end
                          else (isDot, j1)
                        val txt = String.substring (lineStr, i, jEnd - i)
                        val sp = mkSpan (srcName, lineNum, i + 1, lineStartByte + i, jEnd + 1, lineStartByte + jEnd)
                      in
                        if isFloat then push (TFloat (txt, sp), jEnd)
                        else push (TInt (txt, sp), jEnd)
                      end
                    else if isIdentStart c then
                      let
                        fun takeId j =
                          if j < len andalso isIdentChar (String.sub (lineStr, j)) then takeId (j + 1) else j
                        val jEnd = takeId (i + 1)
                        val txt = String.substring (lineStr, i, jEnd - i)
                        val sp = mkSpan (srcName, lineNum, i + 1, lineStartByte + i, jEnd + 1, lineStartByte + jEnd)
                      in
                        push (TId (txt, sp), jEnd)
                      end
                    else
                      UnitError.failAt (UnitError.ParseError, sp1 (),
                        "Unexpected character '" ^ Char.toString c ^ "' in unit definition")
              end
          end
    in
      scan (0, [], 0)
    end

  fun intInfBitLen (x : IntInf.int) : int =
    let val ax = IntInf.abs x
    in if ax = 0 then 0 else IntInf.log2 ax + 1 end

  fun checkRatBitsLim (lim : UnitLimits.t, sp : SourcePos.span, q : Rational.t) : unit =
    let val maxB = #maxFactorBits lim
    in
      if intInfBitLen (Rational.num q) > maxB orelse intInfBitLen (Rational.den q) > maxB then
        UnitError.failAt (UnitError.LimitExceeded, sp,
          "Unit conversion factor exceeds maxFactorBits (" ^ Int.toString maxB ^ ")")
      else ()
    end

  fun checkUnitLimits (lim : UnitLimits.t, sp : SourcePos.span, u : Unit.t) : Unit.t =
    let
      val () =
        if List.length (Unit.terms u) > #maxTerms lim then
          UnitError.failAt (UnitError.LimitExceeded, sp, "Compound unit exceeds maxTerms")
        else ()
      val () =
        case Unit.factor u of
          Unit.ExactFactor {rat, ...} => checkRatBitsLim (lim, sp, rat)
        | Unit.MeasuredFactor _ => ()
    in
      u
    end

  fun parseSignedIntInfStr (s : string) : IntInf.int option =
    let
      val n = String.size s
    in
      if n = 0 then NONE
      else if String.sub (s, 0) = #"-" then
        Option.map IntInf.~ (IntInf.fromString (String.extract (s, 1, NONE)))
      else if String.sub (s, 0) = #"+" then
        IntInf.fromString (String.extract (s, 1, NONE))
      else IntInf.fromString s
    end

  fun parseRationalFromRealText (s : string) : Rational.t option =
    let
      fun splitExp i =
        if i >= String.size s then (s, SOME (IntInf.fromInt 0))
        else if String.sub (s, i) = #"e" orelse String.sub (s, i) = #"E" then
          let
            val mant = String.substring (s, 0, i)
            val expStr = String.extract (s, i + 1, NONE)
          in
            (mant, parseSignedIntInfStr expStr)
          end
        else splitExp (i + 1)
      val (mant, expOpt) = splitExp 0
      fun splitDot i =
        if i >= String.size mant then (mant, "")
        else if String.sub (mant, i) = #"." then
          (String.substring (mant, 0, i), String.extract (mant, i + 1, NONE))
        else splitDot (i + 1)
      val (whole, frac) = splitDot 0
      val digits = whole ^ frac
    in
      case expOpt of
        NONE => NONE
      | SOME exp10Inf =>
          let
            val shiftInf = IntInf.- (exp10Inf, IntInf.fromInt (String.size frac))
          in
            if IntInf.abs shiftInf > 100 orelse String.size digits > 200 then NONE
            else
              let val totalShift = IntInf.toInt shiftInf
              in
                case IntInf.fromString digits of
                  NONE => NONE
                | SOME iv =>
                    if totalShift >= 0 then
                      SOME (Rational.fromIntInf (IntInf.* (iv, IntInf.pow (10, totalShift))))
                    else
                      SOME (Rational.make (iv, IntInf.pow (10, ~totalShift)))
              end
          end
    end

  fun parseExpr (lim : UnitLimits.t, toks : tok list) : expr_ast * tok list =
    let
      fun parseSignedInt (TMinus sp :: TInt (s, sp2) :: rest) =
            (case IntInf.fromString s of
              SOME iv => (IntInf.~ iv, SourcePos.spanBetween (sp, sp2), rest)
            | NONE => UnitError.failAt (UnitError.ParseError, sp2, "Invalid integer exponent"))
        | parseSignedInt (TPlus _ :: TInt (s, sp2) :: rest) =
            (case IntInf.fromString s of
              SOME iv => (iv, sp2, rest)
            | NONE => UnitError.failAt (UnitError.ParseError, sp2, "Invalid integer exponent"))
        | parseSignedInt (TInt (s, sp) :: rest) =
            (case IntInf.fromString s of
              SOME iv => (iv, sp, rest)
            | NONE => UnitError.failAt (UnitError.ParseError, sp, "Invalid integer exponent"))
        | parseSignedInt (t :: _) =
            UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected integer in exponent")
        | parseSignedInt [] =
            UnitError.fail (UnitError.ParseError, "Unexpected end of expression in exponent")

      fun parseExponent (TLParen sp :: rest) =
            let
              val (n, _, rest1) = parseSignedInt rest
              val (d, spEnd, rest2) =
                case rest1 of
                  TSlash _ :: r => parseSignedInt r
                | r => (1, sp, r)
            in
              case rest2 of
                TRParen spR :: rest3 =>
                  if d = 0 then
                    UnitError.failAt (UnitError.Overflow, spEnd, "Zero denominator in exponent")
                  else (Rational.make (n, d), SourcePos.spanBetween (sp, spR), rest3)
              | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected ')' after rational exponent")
              | [] => UnitError.failAt (UnitError.ParseError, sp, "Unclosed '(' in exponent")
            end
        | parseExponent ts =
            let
              val (n, sp, rest) = parseSignedInt ts
            in
              (Rational.fromIntInf n, sp, rest)
            end

      fun parseAtom (depth, ts) =
        if depth > #maxDepth lim then
          UnitError.fail (UnitError.LimitExceeded, "Parenthesis nesting exceeds maxDepth")
        else
          case ts of
            TLParen sp :: rest =>
              let
                val (e, rest1) = parseMulDiv (depth + 1, rest)
              in
                case rest1 of
                  TRParen _ :: rest2 => (e, rest2)
                | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected ')'")
                | [] => UnitError.failAt (UnitError.ParseError, sp, "Unclosed '('")
              end
          | TInt (s, sp) :: rest =>
              (case IntInf.fromString s of
                SOME iv => (ENum (Rational.fromIntInf iv, sp), rest)
              | NONE => UnitError.failAt (UnitError.ParseError, sp, "Invalid integer literal"))
          | TFloat (s, sp) :: rest =>
              (case parseRationalFromRealText s of
                SOME q => (ENum (q, sp), rest)
              | NONE =>
                  (case Real.fromString s of
                    SOME rv => (EReal (rv, sp), rest)
                  | NONE => UnitError.failAt (UnitError.ParseError, sp, "Invalid float literal")))
          | TId (id, sp) :: rest => (EId (id, sp), rest)
          | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected unit or number")
          | [] => UnitError.fail (UnitError.ParseError, "Unexpected end of unit expression")

      and parsePower (depth, ts) =
        let
          val (lhs, rest) = parseAtom (depth, ts)
        in
          case rest of
            TCaret _ :: rest1 =>
              let
                val (q, spQ, rest2) = parseExponent rest1
                val maxN = IntInf.fromInt (#maxExponentNum lim)
                val maxD = IntInf.fromInt (#maxExponentDen lim)
                val () =
                  if IntInf.abs (Rational.num q) > maxN orelse Rational.den q > maxD then
                    UnitError.failAt (UnitError.LimitExceeded, spQ, "Exponent exceeds UnitLimits")
                  else ()
              in
                (EPow (lhs, q, spQ), rest2)
              end
          | _ => (lhs, rest)
        end

      and parseMulDiv (depth, ts) =
        let
          val (first, rest) = parsePower (depth, ts)
          fun loop (acc, r, terms) =
            if terms > #maxTerms lim then
              UnitError.fail (UnitError.LimitExceeded, "Expression exceeds maxTerms")
            else
              case r of
                TStar sp :: r1 =>
                  let
                    val (rhs, r2) = parsePower (depth, r1)
                  in
                    loop (EMul (acc, rhs, sp), r2, terms + 1)
                  end
              | TSlash sp :: r1 =>
                  let
                    val (rhs, r2) = parsePower (depth, r1)
                  in
                    loop (EDiv (acc, rhs, sp), r2, terms + 1)
                  end
              | _ => (acc, r)
        in
          loop (first, rest, 1)
        end
    in
      parseMulDiv (0, toks)
    end

  fun splitLinesWithOffsets (text : string) : (int * int * string) list =
    let
      val n = String.size text
      fun loop (i, lineStart, lineNum, acc) =
        if i >= n then
          let
            val ln = String.substring (text, lineStart, n - lineStart)
          in
            List.rev ((lineNum, lineStart, ln) :: acc)
          end
        else if String.sub (text, i) = #"\n" then
          let
            val rawLen = i - lineStart
            val cleanLen =
              if rawLen > 0 andalso String.sub (text, i - 1) = #"\r" then rawLen - 1 else rawLen
            val ln = String.substring (text, lineStart, cleanLen)
          in
            loop (i + 1, i + 1, lineNum + 1, (lineNum, lineStart, ln) :: acc)
          end
        else loop (i + 1, lineStart, lineNum, acc)
    in
      if n = 0 then [] else loop (0, 0, 1, [])
    end

  fun parseNumberToken (t : tok) : Rational.t option * real * SourcePos.span =
    case t of
      TInt (s, sp) =>
        (case (IntInf.fromString s, Real.fromString s) of
          (SOME iv, SOME r) => (SOME (Rational.fromIntInf iv), r, sp)
        | _ => UnitError.failAt (UnitError.ParseError, sp, "Invalid number"))
    | TFloat (s, sp) =>
        (case Real.fromString s of
          SOME r => (parseRationalFromRealText s, r, sp)
        | NONE => UnitError.failAt (UnitError.ParseError, sp, "Invalid number"))
    | _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Expected numeric offset")

  fun parseStatements (lim : UnitLimits.t, srcName : string option, text : string) : stmt list =
    let
      val () =
        if String.size text > #maxInputBytes lim then
          UnitError.fail (UnitError.LimitExceeded,
            "Definition text exceeds maxInputBytes (" ^ Int.toString (#maxInputBytes lim) ^ ")")
        else ()
      val lines = splitLinesWithOffsets text
      val () =
        if List.length lines > #maxDefinitionLines lim then
          UnitError.fail (UnitError.LimitExceeded,
            "Definition text exceeds maxDefinitionLines (" ^ Int.toString (#maxDefinitionLines lim) ^ ")")
        else ()
      fun parseOne (lineNum, lineStartByte, lineStr) : stmt option =
        case tokenizeLine (lim, srcName, lineNum, lineStartByte, lineStr) of
          [] => NONE
        | TId ("dimension", sp0) :: TId (dimName, sp1) :: [] =>
            SOME (StmtDim {name = dimName, unitName = NONE, span = SourcePos.spanBetween (sp0, sp1)})
        | TId ("dimension", sp0) :: TId (dimName, _) :: TEq _ :: TId (uName, sp2) :: [] =>
            SOME (StmtDim {name = dimName, unitName = SOME uName, span = SourcePos.spanBetween (sp0, sp2)})
        | TId ("prefix", sp0) :: TId (pSym, _) :: TEq _ :: tokVal :: rest =>
            let
              val (q, spEnd) =
                case tokVal of
                  TInt (s, sp) =>
                    (case IntInf.fromString s of
                      SOME iv => (Rational.fromIntInf iv, sp)
                    | NONE => UnitError.failAt (UnitError.ParseError, sp, "Invalid prefix factor"))
                | TFloat (s, sp) =>
                    (case parseRationalFromRealText s of
                      SOME r => (r, sp)
                    | NONE => UnitError.failAt (UnitError.ParseError, sp, "Prefix factor must be exact rational"))
                | _ => UnitError.failAt (UnitError.ParseError, tokSpan tokVal, "Expected prefix factor")
              val pName =
                case rest of
                  [] => pSym
                | [TId (nm, _)] => nm
                | t :: _ => UnitError.failAt (UnitError.ParseError, tokSpan t, "Unexpected token in prefix")
            in
              SOME (StmtPrefix {name = pName, sym = pSym, factor = q, span = SourcePos.spanBetween (sp0, spEnd)})
            end
        | TId ("alias", sp0) :: TId (al, _) :: TEq _ :: TId (tgt, sp2) :: [] =>
            SOME (StmtUnit {lhs = al, def = DefAlias (tgt, sp2), span = SourcePos.spanBetween (sp0, sp2)})
        | TId ("alias", sp0) :: TId (al, _) :: TId (tgt, sp2) :: [] =>
            SOME (StmtUnit {lhs = al, def = DefAlias (tgt, sp2), span = SourcePos.spanBetween (sp0, sp2)})
        | TId (lhs, sp0) :: TEq _ :: rhsToks =>
            let
              val (expr, rem) = parseExpr (lim, rhsToks)
            in
              case rem of
                [] => SOME (StmtUnit {lhs = lhs, def = DefExpr expr, span = sp0})
              | [TPlus _, numTok] =>
                  let
                    val (ratOpt, off, spEnd) = parseNumberToken numTok
                  in
                    SOME (StmtUnit {
                      lhs = lhs,
                      def = DefAffine {expr = expr, offsetRat = ratOpt, offsetReal = off,
                                       offsetSign = 1,
                                       span = SourcePos.spanBetween (sp0, spEnd)},
                      span = sp0
                    })
                  end
              | [TPlus _, TMinus _, numTok] =>
                  let
                    val (ratOpt, off, spEnd) = parseNumberToken numTok
                  in
                    SOME (StmtUnit {
                      lhs = lhs,
                      def = DefAffine {expr = expr, offsetRat = ratOpt, offsetReal = off,
                                       offsetSign = ~1,
                                       span = SourcePos.spanBetween (sp0, spEnd)},
                      span = sp0
                    })
                  end
              | [TMinus _, numTok] =>
                  let
                    val (ratOpt, off, spEnd) = parseNumberToken numTok
                  in
                    SOME (StmtUnit {
                      lhs = lhs,
                      def = DefAffine {expr = expr, offsetRat = ratOpt, offsetReal = off,
                                       offsetSign = ~1,
                                       span = SourcePos.spanBetween (sp0, spEnd)},
                      span = sp0
                    })
                  end
              | [TMinus _, TMinus _, numTok] =>
                  let
                    val (ratOpt, off, spEnd) = parseNumberToken numTok
                  in
                    SOME (StmtUnit {
                      lhs = lhs,
                      def = DefAffine {expr = expr, offsetRat = ratOpt, offsetReal = off,
                                       offsetSign = 1,
                                       span = SourcePos.spanBetween (sp0, spEnd)},
                      span = sp0
                    })
                  end
              | t :: _ =>
                  UnitError.failAt (UnitError.ParseError, tokSpan t,
                    "Unexpected trailing token in unit definition")
            end
        | t :: _ =>
            UnitError.failAt (UnitError.ParseError, tokSpan t,
              "Expected '<unit> = <expr>', 'alias', 'prefix', or 'dimension'")
    in
      List.mapPartial parseOne lines
    end

  fun exprDeps (e : expr_ast, acc : string list) : string list =
    case e of
      ENum _ => acc
    | EReal _ => acc
    | EId (id, _) => id :: acc
    | EMul (a, b, _) => exprDeps (a, exprDeps (b, acc))
    | EDiv (a, b, _) => exprDeps (a, exprDeps (b, acc))
    | EPow (a, _, _) => exprDeps (a, acc)

  fun defDeps (d : rhs_def) : string list =
    case d of
      DefExpr e => exprDeps (e, [])
    | DefAffine {expr, ...} => exprDeps (expr, [])
    | DefAlias (tgt, _) => [tgt]

  fun loadDefinitions {sourceName, text} (reg : t) : t =
    let
      val lim = #limits reg
      val stmts = parseStatements (lim, sourceName, text)

      (* Phase 1: apply dimension and prefix declarations immediately *)
      fun applyImmediate (st, r) =
        case st of
          StmtDim {name, unitName, ...} =>
            let
              val bd = Dimension.Custom name
              val dim = Dimension.base bd
              val uSym = Option.getOpt (unitName, name)
              val u = Unit.baseUnit {name = name, symbol = uSym, dim = dim}
            in
              registerBaseDim (name, u, r)
            end
        | StmtPrefix {name, sym, factor, span} =>
            let
              val () =
                if Rational.sign factor <= 0 then
                  UnitError.failAt (UnitError.InvalidArgument, span,
                    "Prefix factor must be strictly positive")
                else checkRatBitsLim (lim, span, factor)
              fun log10Exact (q : Rational.t) : int option =
                let
                  fun countPow10 (n : IntInf.int, k) =
                    if n = 1 then SOME k
                    else if n <= 0 then NONE
                    else if IntInf.mod (n, 10) = 0 then countPow10 (IntInf.div (n, 10), k + 1)
                    else NONE
                in
                  if Rational.den q = 1 then countPow10 (Rational.num q, 0)
                  else if Rational.num q = 1 then
                    Option.map (fn k => ~k) (countPow10 (Rational.den q, 0))
                  else NONE
                end
            in
              case log10Exact factor of
                SOME e =>
                  registerPrefix ({
                    name = name,
                    symbol = sym,
                    unicodeSymbol = sym,
                    ucumCode = sym,
                    base = 10,
                    exponent = e
                  }, r)
              | NONE =>
                  let
                    val f = Unit.factorFromRational factor
                    val u = Unit.derived {name = name, symbol = sym, factor = f, dim = Dimension.one}
                  in
                    registerUnit {unit = u, aliases = [], prefixable = false} r
                  end
            end
        | StmtUnit _ => r

      val reg0 = List.foldl applyImmediate reg stmts

      (* Collect unit/alias definitions into a map for topological evaluation *)
      val unitStmts =
        List.mapPartial (fn StmtUnit u => SOME u | _ => NONE) stmts

      val defMap =
        List.foldl (fn (u, m) =>
          if StringMap.member (m, #lhs u) then
            UnitError.failAt (UnitError.ParseError, #span u,
              "Duplicate definition of '" ^ #lhs u ^ "'")
          else StringMap.insert (m, #lhs u, u)) StringMap.empty unitStmts

      (* 3-color cycle detection: 0 = unvisited, 1 = visiting (gray), 2 = done (black) *)
      val stateRef : int StringMap.map ref = ref StringMap.empty
      val orderRef : {lhs : string, def : rhs_def, span : SourcePos.span} list ref = ref []

      fun dfs (depth, name, viaSpan) =
        if depth > #maxDepth lim then
          UnitError.failAt (UnitError.LimitExceeded, viaSpan,
            "Unit definition dependency depth exceeds maxDepth")
        else
          case StringMap.find (defMap, name) of
            NONE => ()
          | SOME st =>
              (case StringMap.find (!stateRef, name) of
                SOME 2 => ()
              | SOME 1 =>
                  UnitError.failAt (UnitError.CyclicDefinition, #span st,
                    "Cyclic unit definition involving '" ^ name ^ "'")
              | _ =>
                  let
                    val () = stateRef := StringMap.insert (!stateRef, name, 1)
                    val deps = defDeps (#def st)
                    val () = List.app (fn d => dfs (depth + 1, d, #span st)) deps
                    val () = stateRef := StringMap.insert (!stateRef, name, 2)
                  in
                    orderRef := st :: (!orderRef)
                  end)

      val () = List.app (fn u => dfs (0, #lhs u, #span u)) unitStmts
      val ordered = List.rev (!orderRef)

      fun evalExpr (r : t, depth : int, e : expr_ast) : Unit.t =
        if depth > #maxDepth lim then
          UnitError.fail (UnitError.LimitExceeded, "Expression depth exceeds maxDepth")
        else
          case e of
            ENum (q, sp) =>
              if Rational.sign q <= 0 then
                UnitError.failAt (UnitError.InvalidArgument, sp, "Scale factor must be positive")
              else
                let
                  val () = checkRatBitsLim (lim, sp, q)
                in
                  Unit.derived {
                    name = Rational.toString q,
                    symbol = Rational.toString q,
                    factor = Unit.factorFromRational q,
                    dim = Dimension.one
                  }
                end
          | EReal (rv, sp) =>
              if not (Real.isFinite rv) orelse rv <= 0.0 then
                UnitError.failAt (UnitError.InvalidArgument, sp, "Scale factor must be finite and positive")
              else
                Unit.derived {
                  name = Real.toString rv,
                  symbol = Real.toString rv,
                  factor = Unit.factorMeasured (rv, 0.0),
                  dim = Dimension.one
                }
          | EId (id, sp) =>
              (case lookupWithPrefix (r, id) of
                SOME u => u
              | NONE =>
                  if id = "pi" then
                    Unit.derived {
                      name = "pi", symbol = "pi",
                      factor = Unit.factorFromPi (Rational.one, Rational.one),
                      dim = Dimension.one
                    }
                  else
                    UnitError.failAt (UnitError.UnknownUnit, sp,
                      "Unknown unit '" ^ id ^ "'"))
          | EMul (a, b, sp) => checkUnitLimits (lim, sp, Unit.mul (evalExpr (r, depth + 1, a), evalExpr (r, depth + 1, b)))
          | EDiv (a, b, sp) => checkUnitLimits (lim, sp, Unit.divOp (evalExpr (r, depth + 1, a), evalExpr (r, depth + 1, b)))
          | EPow (a, q, _) => Unit.powRatWith lim (evalExpr (r, depth + 1, a), q)

      fun evalStmt ({lhs, def, span}, r) =
        case def of
          DefAlias (tgt, spTgt) =>
            (case lookupWithPrefix (r, tgt) of
              SOME u =>
                if Option.isSome (lookup (r, tgt)) then registerAlias (lhs, Unit.symbol u, r)
                else registerUnit {
                  unit = Unit.derived {name = lhs, symbol = lhs, factor = Unit.factor u, dim = Unit.dimension u},
                  aliases = [],
                  prefixable = false
                } r
            | NONE =>
                UnitError.failAt (UnitError.UnknownUnit, spTgt, "Unknown alias target '" ^ tgt ^ "'"))
        | DefExpr e =>
            let
              val u = evalExpr (r, 0, e)
              val namedU =
                case Unit.scale u of
                  Unit.ScaleLinear =>
                    Unit.derived {
                      name = lhs,
                      symbol = lhs,
                      factor = Unit.factor u,
                      dim = Unit.dimension u
                    }
                | Unit.ScaleAffine {offset} =>
                    Unit.withAffine {
                      name = lhs,
                      symbol = lhs,
                      factor = Unit.factor u,
                      offset = offset,
                      dim = Unit.dimension u
                    }
                | Unit.ScaleLog {base, refFactor, multiplier} =>
                    Unit.withLog {
                      name = lhs,
                      symbol = lhs,
                      base = base,
                      refFactor = refFactor,
                      multiplier = multiplier,
                      dim = Unit.dimension u
                    }
                | Unit.ScaleSpecial {id, toLinear, fromLinear, ...} =>
                    let
                      val newId =
                        if String.isPrefix "affine_neg:" id then "affine_neg:" ^ lhs
                        else id
                    in
                      Unit.withSpecial {
                        name = lhs,
                        symbol = lhs,
                        id = newId,
                        dim = Unit.dimension u,
                        toLinear = toLinear,
                        fromLinear = fromLinear
                      }
                    end
            in
              registerUnit {unit = namedU, aliases = [], prefixable = Unit.isLinear u} r
            end
        | DefAffine {expr, offsetRat, offsetReal, offsetSign, span = spAff} =>
            let
              val _ = span
              val u = evalExpr (r, 0, expr)
              val signedOffReal = if offsetSign < 0 then ~offsetReal else offsetReal
              val signedOffRat =
                Option.map (fn q => if offsetSign < 0 then Rational.~ q else q) offsetRat
              val () =
                if not (Real.isFinite signedOffReal) then
                  UnitError.failAt (UnitError.Overflow, spAff, "Non-finite affine offset")
                else ()
              (* Extract existing slope f0 and offset o0 from RHS unit u *)
              val (f0Fac, f0RatOpt, o0RatOpt, o0Real) =
                case Unit.scale u of
                  Unit.ScaleLinear =>
                    let
                      val f = Unit.factor u
                    in
                      (f, Unit.factorToRationalOpt f, SOME Rational.zero, 0.0)
                    end
                | Unit.ScaleAffine {offset} =>
                    let
                      val f = Unit.factor u
                    in
                      (f, Unit.factorToRationalOpt f,
                       Unit.factorToRationalOpt offset, Unit.factorToReal offset)
                    end
                | Unit.ScaleLog _ =>
                    UnitError.failAt (UnitError.LogScaleError, spAff,
                      "Cannot apply affine offset to logarithmic unit " ^ Unit.symbol u)
                | Unit.ScaleSpecial {id, toLinear, ...} =>
                    if String.isPrefix "affine_neg:" id then
                      let
                        val o0R = toLinear 0.0
                        val slopeR = toLinear 1.0 - o0R
                        val f0 =
                          if Real.== (slopeR, 1.0) then Unit.factorOne
                          else Unit.factorMeasured (slopeR, 0.0)
                        val f0Q =
                          if Real.== (slopeR, 1.0) then SOME Rational.one else NONE
                      in
                        (f0, f0Q, NONE, o0R)
                      end
                    else
                      UnitError.failAt (UnitError.LogScaleError, spAff,
                        "Cannot apply affine offset to special unit " ^ Unit.symbol u)
              fun buildWithTotReal (totR : real) : Unit.t =
                if not (Real.isFinite totR) then
                  UnitError.failAt (UnitError.Overflow, spAff, "Non-finite composed affine offset")
                else if Real.== (totR, 0.0) then
                  Unit.derived {
                    name = lhs, symbol = lhs,
                    factor = f0Fac, dim = Unit.dimension u
                  }
                else if totR > 0.0 then
                  Unit.withAffine {
                    name = lhs, symbol = lhs,
                    factor = f0Fac,
                    offset = Unit.factorMeasured (totR, 0.0),
                    dim = Unit.dimension u
                  }
                else
                  let
                    val slope = Unit.factorToReal f0Fac
                  in
                    Unit.withSpecial {
                      name = lhs,
                      symbol = lhs,
                      id = "affine_neg:" ^ lhs,
                      dim = Unit.dimension u,
                      toLinear = fn x => slope * x + totR,
                      fromLinear = fn y => (y - totR) / slope
                    }
                  end
              val composedUnit =
                case (f0RatOpt, signedOffRat, o0RatOpt) of
                  (SOME qF0, SOME qOff, SOME qO0) =>
                    let
                      val qTot = Rational.+ (Rational.* (qF0, qOff), qO0)
                    in
                      case Rational.sign qTot of
                        0 =>
                          Unit.derived {
                            name = lhs, symbol = lhs,
                            factor = f0Fac, dim = Unit.dimension u
                          }
                      | 1 =>
                          Unit.withAffine {
                            name = lhs, symbol = lhs,
                            factor = f0Fac,
                            offset = Unit.factorFromRational qTot,
                            dim = Unit.dimension u
                          }
                      | _ =>
                          let
                            val slope = Rational.toReal qF0
                            val totR = Rational.toReal qTot
                          in
                            Unit.withSpecial {
                              name = lhs,
                              symbol = lhs,
                              id = "affine_neg:" ^ lhs,
                              dim = Unit.dimension u,
                              toLinear = fn x => slope * x + totR,
                              fromLinear = fn y => (y - totR) / slope
                            }
                          end
                    end
                | _ =>
                    buildWithTotReal (Unit.factorToReal f0Fac * signedOffReal + o0Real)
            in
              registerUnit {unit = composedUnit, aliases = [], prefixable = false} r
            end
    in
      List.foldl evalStmt reg0 ordered
    end
end
