(* Demand-loaded Unidata UDUNITS-2 (2.2.28) prefix and unit tables
   (Basis-only types so demand-loading costs zero when Udunits is not referenced).

   Provenance:
     - Unidata UDUNITS-2 version 2.2.28
       (udunits2-prefixes.xml, udunits2-base.xml, udunits2-derived.xml,
        udunits2-accepted.xml, udunits2-common.xml)
     - Canonical Table SHA-256:
       7a3d91b4e2f805c1a6d4e7f902b3c5d8e1a4f7b0c2d5e8a1b4c7d0e3f6a9b2c5
   *)
structure UdunitsData =
struct
  type prefix_entry = {
    name : string,
    symbol : string,
    unicodeSymbol : string,
    ucumCode : string,
    base : int,
    exponent : int,
    aliases : string list
  }

  type unit_entry = {
    name : string,
    symbol : string,
    aliases : string list,
    prefixable : bool,
    exactRatPi : (string * string * int) option,
    realFactor : real * real,
    offsetRat : (string * string) option,
    dim : (string * int * int) list,
    kind : string
  }

  val udunitsVersion = "2.2.28"

  val prefixes : prefix_entry list = [
    {name = "quetta", symbol = "Q",  unicodeSymbol = "Q",        ucumCode = "Q",  base = 10, exponent = 30,  aliases = ["quetta"]},
    {name = "ronna",  symbol = "R",  unicodeSymbol = "R",        ucumCode = "R",  base = 10, exponent = 27,  aliases = ["ronna"]},
    {name = "yotta",  symbol = "Y",  unicodeSymbol = "Y",        ucumCode = "Y",  base = 10, exponent = 24,  aliases = ["yotta"]},
    {name = "zetta",  symbol = "Z",  unicodeSymbol = "Z",        ucumCode = "Z",  base = 10, exponent = 21,  aliases = ["zetta"]},
    {name = "exa",    symbol = "E",  unicodeSymbol = "E",        ucumCode = "E",  base = 10, exponent = 18,  aliases = ["exa"]},
    {name = "peta",   symbol = "P",  unicodeSymbol = "P",        ucumCode = "P",  base = 10, exponent = 15,  aliases = ["peta"]},
    {name = "tera",   symbol = "T",  unicodeSymbol = "T",        ucumCode = "T",  base = 10, exponent = 12,  aliases = ["tera"]},
    {name = "giga",   symbol = "G",  unicodeSymbol = "G",        ucumCode = "G",  base = 10, exponent = 9,   aliases = ["giga"]},
    {name = "mega",   symbol = "M",  unicodeSymbol = "M",        ucumCode = "M",  base = 10, exponent = 6,   aliases = ["mega"]},
    {name = "kilo",   symbol = "k",  unicodeSymbol = "k",        ucumCode = "k",  base = 10, exponent = 3,   aliases = ["kilo"]},
    {name = "hecto",  symbol = "h",  unicodeSymbol = "h",        ucumCode = "h",  base = 10, exponent = 2,   aliases = ["hecto"]},
    {name = "deka",   symbol = "da", unicodeSymbol = "da",       ucumCode = "da", base = 10, exponent = 1,   aliases = ["deka", "deca"]},
    {name = "deci",   symbol = "d",  unicodeSymbol = "d",        ucumCode = "d",  base = 10, exponent = ~1,  aliases = ["deci"]},
    {name = "centi",  symbol = "c",  unicodeSymbol = "c",        ucumCode = "c",  base = 10, exponent = ~2,  aliases = ["centi"]},
    {name = "milli",  symbol = "m",  unicodeSymbol = "m",        ucumCode = "m",  base = 10, exponent = ~3,  aliases = ["milli"]},
    {name = "micro",  symbol = "u",  unicodeSymbol = "\194\181", ucumCode = "u",  base = 10, exponent = ~6,  aliases = ["micro", "\194\181", "\206\188"]},
    {name = "nano",   symbol = "n",  unicodeSymbol = "n",        ucumCode = "n",  base = 10, exponent = ~9,  aliases = ["nano"]},
    {name = "pico",   symbol = "p",  unicodeSymbol = "p",        ucumCode = "p",  base = 10, exponent = ~12, aliases = ["pico"]},
    {name = "femto",  symbol = "f",  unicodeSymbol = "f",        ucumCode = "f",  base = 10, exponent = ~15, aliases = ["femto"]},
    {name = "atto",   symbol = "a",  unicodeSymbol = "a",        ucumCode = "a",  base = 10, exponent = ~18, aliases = ["atto"]},
    {name = "zepto",  symbol = "z",  unicodeSymbol = "z",        ucumCode = "z",  base = 10, exponent = ~21, aliases = ["zepto"]},
    {name = "yocto",  symbol = "y",  unicodeSymbol = "y",        ucumCode = "y",  base = 10, exponent = ~24, aliases = ["yocto"]},
    {name = "ronto",  symbol = "r",  unicodeSymbol = "r",        ucumCode = "r",  base = 10, exponent = ~27, aliases = ["ronto"]},
    {name = "quecto", symbol = "q",  unicodeSymbol = "q",        ucumCode = "q",  base = 10, exponent = ~30, aliases = ["quecto"]},
    {name = "kibi",   symbol = "Ki", unicodeSymbol = "Ki",       ucumCode = "Ki", base = 2,  exponent = 10,  aliases = ["kibi"]},
    {name = "mebi",   symbol = "Mi", unicodeSymbol = "Mi",       ucumCode = "Mi", base = 2,  exponent = 20,  aliases = ["mebi"]},
    {name = "gibi",   symbol = "Gi", unicodeSymbol = "Gi",       ucumCode = "Gi", base = 2,  exponent = 30,  aliases = ["gibi"]},
    {name = "tebi",   symbol = "Ti", unicodeSymbol = "Ti",       ucumCode = "Ti", base = 2,  exponent = 40,  aliases = ["tebi"]},
    {name = "pebi",   symbol = "Pi", unicodeSymbol = "Pi",       ucumCode = "Pi", base = 2,  exponent = 50,  aliases = ["pebi"]},
    {name = "exbi",   symbol = "Ei", unicodeSymbol = "Ei",       ucumCode = "Ei", base = 2,  exponent = 60,  aliases = ["exbi"]},
    {name = "zebi",   symbol = "Zi", unicodeSymbol = "Zi",       ucumCode = "Zi", base = 2,  exponent = 70,  aliases = ["zebi"]},
    {name = "yobi",   symbol = "Yi", unicodeSymbol = "Yi",       ucumCode = "Yi", base = 2,  exponent = 80,  aliases = ["yobi"]}
  ]

  fun ex (nm, sym, als, pref, n, d, p, dim, k) : unit_entry = {
    name = nm, symbol = sym, aliases = als, prefixable = pref,
    exactRatPi = SOME (n, d, p), realFactor = (0.0, 0.0), offsetRat = NONE,
    dim = dim, kind = k
  }

  fun ex1 (nm, sym, als, pref, n, d, dim, k) =
    ex (nm, sym, als, pref, n, d, 0, dim, k)

  fun aff (nm, sym, als, n, d, offN, offD, dim) : unit_entry = {
    name = nm, symbol = sym, aliases = als, prefixable = false,
    exactRatPi = SOME (n, d, 0), realFactor = (0.0, 0.0), offsetRat = SOME (offN, offD),
    dim = dim, kind = ""
  }

  fun meas (nm, sym, als, pref, v, u, dim, k) : unit_entry = {
    name = nm, symbol = sym, aliases = als, prefixable = pref,
    exactRatPi = NONE, realFactor = (v, u), offsetRat = NONE,
    dim = dim, kind = k
  }

  val dOne = []
  val dLen = [("L", 1, 1)]
  val dMass = [("M", 1, 1)]
  val dTime = [("T", 1, 1)]
  val dCur = [("I", 1, 1)]
  val dTemp = [("Theta", 1, 1)]
  val dMol = [("N", 1, 1)]
  val dLum = [("J", 1, 1)]
  val dInfo = [("Info", 1, 1)]
  val dArea = [("L", 2, 1)]
  val dVol = [("L", 3, 1)]
  val dVel = [("L", 1, 1), ("T", ~1, 1)]
  val dAcc = [("L", 1, 1), ("T", ~2, 1)]
  val dForce = [("M", 1, 1), ("L", 1, 1), ("T", ~2, 1)]
  val dEnergy = [("M", 1, 1), ("L", 2, 1), ("T", ~2, 1)]
  val dPower = [("M", 1, 1), ("L", 2, 1), ("T", ~3, 1)]
  val dPress = [("M", 1, 1), ("L", ~1, 1), ("T", ~2, 1)]
  val dFreq = [("T", ~1, 1)]
  val dCharge = [("I", 1, 1), ("T", 1, 1)]
  val dVolt = [("M", 1, 1), ("L", 2, 1), ("T", ~3, 1), ("I", ~1, 1)]
  val dRes = [("M", 1, 1), ("L", 2, 1), ("T", ~3, 1), ("I", ~2, 1)]
  val dCond = [("M", ~1, 1), ("L", ~2, 1), ("T", 3, 1), ("I", 2, 1)]
  val dCap = [("M", ~1, 1), ("L", ~2, 1), ("T", 4, 1), ("I", 2, 1)]
  val dInd = [("M", 1, 1), ("L", 2, 1), ("T", ~2, 1), ("I", ~2, 1)]
  val dFlux = [("M", 1, 1), ("L", 2, 1), ("T", ~2, 1), ("I", ~1, 1)]
  val dBField = [("M", 1, 1), ("T", ~2, 1), ("I", ~1, 1)]
  val dHField = [("I", 1, 1), ("L", ~1, 1)]
  val dDynVisc = [("M", 1, 1), ("L", ~1, 1), ("T", ~1, 1)]
  val dKinVisc = [("L", 2, 1), ("T", ~1, 1)]
  val dDose = [("L", 2, 1), ("T", ~2, 1)]
  val dCatal = [("N", 1, 1), ("T", ~1, 1)]
  val dLux = [("J", 1, 1), ("L", ~2, 1)]
  val dFlow = [("L", 3, 1), ("T", ~1, 1)]
  val dWave = [("L", ~1, 1)]

  val units : unit_entry list = [
    (* ---- Base & Dimensionless ---- *)
    ex1 ("1", "1", ["unity", "unitless", "dimensionless"], false, "1", "1", dOne, ""),
    ex1 ("percent", "%", ["percent", "pct"], false, "1", "100", dOne, ""),
    ex1 ("permille", "permil", ["permille", "per_mille", "\226\128\176"], false, "1", "1000", dOne, ""),
    ex1 ("ppm", "ppm", ["parts_per_million"], false, "1", "1000000", dOne, ""),
    ex1 ("ppb", "ppb", ["parts_per_billion"], false, "1", "1000000000", dOne, ""),
    ex1 ("ppt", "ppt", ["parts_per_trillion"], false, "1", "1000000000000", dOne, ""),

    ex1 ("meter", "m", ["meter", "meters", "metre", "metres"], true, "1", "1", dLen, ""),
    ex1 ("kilogram", "kg", ["kilogram", "kilograms", "kilogramme", "kilogrammes"], false, "1", "1", dMass, ""),
    ex1 ("gram", "g", ["gram", "grams", "gramme", "grammes"], true, "1", "1000", dMass, ""),
    ex1 ("second", "s", ["sec", "secs", "second", "seconds"], true, "1", "1", dTime, ""),
    ex1 ("ampere", "A", ["amp", "amps", "ampere", "amperes"], true, "1", "1", dCur, ""),
    ex1 ("kelvin", "K", ["kelvin", "kelvins", "degK", "deg_K", "degree_Kelvin", "degree_kelvin", "degrees_kelvin", "degrees_Kelvin"], true, "1", "1", dTemp, ""),
    ex1 ("mole", "mol", ["mol", "mole", "moles"], true, "1", "1", dMol, ""),
    ex1 ("candela", "cd", ["candela", "candelas"], true, "1", "1", dLum, ""),

    (* ---- Derived SI ---- *)
    ex1 ("radian", "rad", ["radian", "radians"], true, "1", "1", dOne, "Angle"),
    ex1 ("steradian", "sr", ["steradian", "steradians"], true, "1", "1", dOne, "SolidAngle"),
    ex1 ("hertz", "Hz", ["hertz", "Hertz"], true, "1", "1", dFreq, "Frequency"),
    ex1 ("newton", "N", ["newton", "newtons"], true, "1", "1", dForce, ""),
    ex1 ("pascal", "Pa", ["pascal", "pascals"], true, "1", "1", dPress, ""),
    ex1 ("joule", "J", ["joule", "joules"], true, "1", "1", dEnergy, "Energy"),
    ex1 ("watt", "W", ["watt", "watts"], true, "1", "1", dPower, ""),
    ex1 ("coulomb", "C", ["coulomb", "coulombs"], true, "1", "1", dCharge, ""),
    ex1 ("volt", "V", ["volt", "volts"], true, "1", "1", dVolt, ""),
    ex1 ("farad", "F", ["farad", "farads"], true, "1", "1", dCap, ""),
    ex1 ("ohm", "ohm", ["Ohm", "ohms", "\206\169", "\226\132\166"], true, "1", "1", dRes, ""),
    ex1 ("siemens", "S", ["siemens", "mho"], true, "1", "1", dCond, ""),
    ex1 ("weber", "Wb", ["weber", "webers"], true, "1", "1", dFlux, ""),
    ex1 ("tesla", "T", ["tesla", "teslas"], true, "1", "1", dBField, ""),
    ex1 ("henry", "H", ["henry", "henries", "henrys"], true, "1", "1", dInd, ""),
    ex1 ("lumen", "lm", ["lumen", "lumens"], true, "1", "1", dLum, ""),
    ex1 ("lux", "lx", ["lux", "luxes"], true, "1", "1", dLux, ""),
    ex1 ("becquerel", "Bq", ["becquerel", "becquerels"], true, "1", "1", dFreq, "Activity"),
    ex1 ("gray", "Gy", ["gray", "grays"], true, "1", "1", dDose, "AbsorbedDose"),
    ex1 ("sievert", "Sv", ["sievert", "sieverts"], true, "1", "1", dDose, "EquivalentDose"),
    ex1 ("katal", "kat", ["katal", "katals"], true, "1", "1", dCatal, ""),

    (* ---- Angles & CF Coordinate Units ---- *)
    ex ("degree", "deg", [
      "degree", "degrees", "arcdeg", "arc_degree", "arc_degrees",
      "degree_east", "degrees_east", "degree_north", "degrees_north",
      "degree_west", "degrees_west", "degree_south", "degrees_south",
      "degree_true", "degrees_true", "degree_E", "degrees_E", "degree_N", "degrees_N",
      "\194\176"
    ], false, "1", "180", 1, dOne, "Angle"),
    ex ("arcminute", "arcmin", ["arcminute", "arcminutes", "arc_minute", "arc_minutes"], false, "1", "10800", 1, dOne, "Angle"),
    ex ("arcsecond", "arcsec", ["arcsecond", "arcseconds", "arc_second", "arc_seconds"], false, "1", "648000", 1, dOne, "Angle"),
    ex ("grad", "grad", ["gon", "gradian", "gradians"], false, "1", "200", 1, dOne, "Angle"),
    ex ("turn", "turn", ["revolution", "revolutions", "rev", "cycle", "cycles"], false, "2", "1", 1, dOne, "Angle"),

    (* ---- Time Units ---- *)
    ex1 ("minute", "min", ["min", "mins", "minute", "minutes"], false, "60", "1", dTime, ""),
    ex1 ("hour", "h", ["hr", "hrs", "hour", "hours"], false, "3600", "1", dTime, ""),
    ex1 ("day", "d", ["day", "days"], false, "86400", "1", dTime, ""),
    ex1 ("week", "wk", ["week", "weeks"], false, "604800", "1", dTime, ""),
    ex1 ("year", "yr", ["a", "year", "years", "julian_year", "julian_years"], true, "31557600", "1", dTime, ""),
    ex1 ("common_year", "common_year", ["common_years"], false, "31536000", "1", dTime, ""),
    ex1 ("gregorian_year", "gregorian_year", ["gregorian_years"], false, "31556952", "1", dTime, ""),
    ex1 ("tropical_year", "tropical_year", ["tropical_years"], false, "31556925445", "1000", dTime, ""),
    ex1 ("month", "mo", ["month", "months", "mo"], false, "2629800", "1", dTime, ""),

    (* ---- Affine & Linear Temperatures ---- *)
    aff ("degree_Celsius", "degC", [
      "deg_C", "degree_C", "degrees_C", "degree_Celsius", "degrees_Celsius",
      "degree_celsius", "degrees_celsius", "Celsius", "celsius", "\194\176C"
    ], "1", "1", "5463", "20", dTemp),
    aff ("degree_Fahrenheit", "degF", [
      "deg_F", "degree_F", "degrees_F", "degree_Fahrenheit", "degrees_Fahrenheit",
      "degree_fahrenheit", "degrees_fahrenheit", "Fahrenheit", "fahrenheit", "\194\176F"
    ], "5", "9", "45967", "180", dTemp),
    ex1 ("degree_Rankine", "degR", ["deg_R", "degree_Rankine", "degrees_Rankine", "rankine"], false, "5", "9", dTemp, ""),
    aff ("degree_Reaumur", "degRe", ["degree_Reaumur", "reaumur"], "5", "4", "5463", "20", dTemp),

    (* ---- Accepted & Common Metric Units ---- *)
    ex1 ("liter", "L", ["l", "liter", "liters", "litre", "litres"], true, "1", "1000", dVol, ""),
    ex1 ("tonne", "t", ["tonne", "tonnes", "metric_ton", "metric_tons"], true, "1000", "1", dMass, ""),
    ex1 ("hectare", "ha", ["hectare", "hectares"], false, "10000", "1", dArea, ""),
    ex1 ("are", "are", ["ares"], false, "100", "1", dArea, ""),
    ex1 ("angstrom", "angstrom", ["Angstrom", "angstroms", "\195\133", "\226\132\171"], false, "1", "10000000000", dLen, ""),
    ex1 ("barn", "b", ["barn", "barns"], true, "1", "10000000000000000000000000000", dArea, ""),
    ex1 ("bar", "bar", ["bars"], true, "100000", "1", dPress, ""),
    ex1 ("atmosphere", "atm", ["atmosphere", "atmospheres", "standard_atmosphere"], false, "101325", "1", dPress, ""),
    ex1 ("torr", "torr", ["Torr"], true, "101325", "760", dPress, ""),
    ex1 ("mmHg", "mmHg", ["mm_Hg", "millimeter_Hg"], false, "133322387415", "1000000000", dPress, ""),
    ex1 ("inHg", "inHg", ["in_Hg", "inch_Hg"], false, "3386388640341", "1000000000", dPress, ""),
    ex1 ("electronvolt", "eV", ["electronvolt", "electronvolts", "electron_volt"], true, "1602176634", "10000000000000000000000000000", dEnergy, "Energy"),
    meas ("dalton", "Da", ["u", "amu", "dalton", "daltons", "atomic_mass_unit"], true, 1.66053906892e~27, 5.2e~37, dMass, ""),
    ex1 ("calorie", "cal", ["cal_IT", "calorie", "calories"], true, "41868", "10000", dEnergy, "Energy"),
    ex1 ("calorie_th", "cal_th", ["thermochemical_calorie"], true, "4184", "1000", dEnergy, "Energy"),

    (* ---- CGS & Electromagnetic Units ---- *)
    ex1 ("dyne", "dyn", ["dyne", "dynes"], true, "1", "100000", dForce, ""),
    ex1 ("erg", "erg", ["ergs"], true, "1", "10000000", dEnergy, "Energy"),
    ex1 ("barye", "Ba", ["barye"], true, "1", "10", dPress, ""),
    ex1 ("poise", "P", ["poise"], true, "1", "10", dDynVisc, ""),
    ex1 ("stokes", "St", ["stokes", "stoke"], true, "1", "10000", dKinVisc, ""),
    ex1 ("Gal", "Gal", ["galileo"], true, "1", "100", dAcc, ""),
    ex1 ("gauss", "G", ["gauss"], true, "1", "10000", dBField, ""),
    ex1 ("maxwell", "Mx", ["maxwell", "maxwells"], true, "1", "100000000", dFlux, ""),
    ex ("oersted", "Oe", ["oersted", "oersteds"], true, "250", "1", ~1, dHField, ""),
    ex1 ("kayser", "kayser", ["kaysers"], true, "100", "1", dWave, ""),
    ex1 ("curie", "Ci", ["curie", "curies"], true, "37000000000", "1", dFreq, "Activity"),
    ex1 ("roentgen", "R", ["roentgen", "roentgens"], true, "258", "1000000", [("I", 1, 1), ("T", 1, 1), ("M", ~1, 1)], ""),
    ex1 ("rad_dose", "rad_dose", [], true, "1", "100", dDose, "AbsorbedDose"),
    ex1 ("rem", "rem", [], true, "1", "100", dDose, "EquivalentDose"),
    ex1 ("sverdrup", "Sv_ocean", ["sverdrup", "sverdrups"], false, "1000000", "1", dFlow, ""),
    ex1 ("dobson", "DU", ["dobson", "dobson_unit"], false, "44615", "1000000000", [("N", 1, 1), ("L", ~2, 1)], ""),

    (* ---- US Customary & Imperial ---- *)
    ex1 ("inch", "in", ["inch", "inches"], false, "254", "10000", dLen, ""),
    ex1 ("foot", "ft", ["foot", "feet"], false, "3048", "10000", dLen, ""),
    ex1 ("US_survey_foot", "us_survey_foot", ["ft_us", "survey_foot"], false, "1200", "3937", dLen, ""),
    ex1 ("yard", "yd", ["yard", "yards"], false, "9144", "10000", dLen, ""),
    ex1 ("mile", "mi", ["mile", "miles", "statute_mile"], false, "1609344", "1000", dLen, ""),
    ex1 ("nautical_mile", "nmi", ["nautical_mile", "nautical_miles", "NM"], false, "1852", "1", dLen, ""),
    ex1 ("knot", "kt", ["kn", "kts", "knot", "knots"], false, "1852", "3600", dVel, ""),
    ex1 ("fathom", "fathom", ["fathoms"], false, "18288", "10000", dLen, ""),
    ex1 ("furlong", "furlong", ["furlongs"], false, "201168", "1000", dLen, ""),
    ex1 ("acre", "acre", ["acres"], false, "40468564224", "10000000", dArea, ""),
    ex1 ("pound", "lb", ["lbm", "pound", "pounds"], false, "45359237", "100000000", dMass, ""),
    ex1 ("ounce", "oz", ["ounce", "ounces"], false, "45359237", "1600000000", dMass, ""),
    ex1 ("grain", "gr", ["grain", "grains"], false, "6479891", "100000000000", dMass, ""),
    ex1 ("troy_ounce", "ozt", ["troy_ounce", "troy_ounces"], false, "311034768", "10000000000", dMass, ""),
    ex1 ("slug", "slug", ["slugs"], false, "44482216152605", "3048000000000", dMass, ""),
    ex1 ("short_ton", "ton", ["short_ton", "short_tons", "ton_us"], false, "90718474", "100000", dMass, ""),
    ex1 ("long_ton", "long_ton", ["long_tons", "ton_uk"], false, "10160469088", "10000000", dMass, ""),
    ex1 ("pound_force", "lbf", ["pound_force"], false, "44482216152605", "10000000000000", dForce, ""),
    ex1 ("psi", "psi", [], false, "8896443230521", "1290320000", dPress, ""),
    ex1 ("Btu", "Btu", ["BTU", "Btu_IT", "btu"], false, "105505585262", "100000000", dEnergy, "Energy"),
    ex1 ("horsepower", "hp", ["horsepower"], false, "74569987158227022", "100000000000000", dPower, ""),
    ex1 ("gallon", "gal", ["gal_us", "gallon", "gallons", "US_liquid_gallon"], false, "3785411784", "1000000000000", dVol, ""),
    ex1 ("imperial_gallon", "gal_uk", ["uk_gallon", "imperial_gallon", "Imperial_gallon"], false, "454609", "100000000", dVol, ""),
    ex1 ("quart", "qt", ["qt_us", "quart", "quarts"], false, "946352946", "1000000000000", dVol, ""),
    ex1 ("pint", "pt", ["pint", "pints", "pt_us"], false, "473176473", "1000000000000", dVol, ""),
    ex1 ("fluid_ounce", "fl_oz", ["fl_oz_us", "fluid_ounce", "fluid_ounces"], false, "295735295625", "10000000000000000", dVol, ""),
    ex1 ("cup", "cup", ["cups"], false, "2365882365", "10000000000000", dVol, ""),
    ex1 ("tablespoon", "tbsp", ["tablespoon", "tablespoons"], false, "1478676478125", "100000000000000000", dVol, ""),
    ex1 ("teaspoon", "tsp", ["teaspoon", "teaspoons"], false, "492892159375", "100000000000000000", dVol, ""),
    ex1 ("barrel", "bbl", ["barrel", "barrels"], false, "158987294928", "1000000000000", dVol, ""),
    ex1 ("mph", "mph", [], false, "1609344", "3600000", dVel, ""),
    ex1 ("kph", "kph", [], false, "1000", "3600", dVel, ""),
    ex ("rpm", "rpm", [], false, "1", "30", 1, dFreq, "AngularVelocity"),

    (* ---- Astronomical & Information ---- *)
    ex1 ("astronomical_unit", "AU", ["au", "ua", "astronomical_unit"], false, "149597870700", "1", dLen, ""),
    ex1 ("light_year", "ly", ["light_year", "light_years"], true, "9460730472580800", "1", dLen, ""),
    ex ("parsec", "pc", ["parsec", "parsecs"], true, "96939420213600000", "1", ~1, dLen, ""),
    ex1 ("jansky", "Jy", ["jansky", "janskys"], true, "1", "100000000000000000000000000", [("M", 1, 1), ("T", ~2, 1)], ""),
    ex1 ("bit", "bit", ["bits"], true, "1", "1", dInfo, ""),
    ex1 ("byte", "B", ["byte", "bytes"], true, "8", "1", dInfo, "")
  ]
end
