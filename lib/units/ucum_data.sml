(* Demand-loaded Unified Code for Units of Measure (UCUM v2.1) essence table
   (Basis-only types so demand-loading costs zero when Ucum is not referenced).

   Provenance:
     - Regenstrief Institute / HL7 / ISO 11240 UCUM v2.1 (ucum-essence.xml)
     - Prefixes: 24 SI (10^-30..10^30, incl. BIPM 2022 r/q/R/Q) + 8 IEC binary
     - Base units: 7 UCUM canonical base units (m, g, s, rad, K, C, cd)
     - Special non-linear functions: 21 (Cel, [degF], [degRe], [pH], Np, B,
       B[SPL], B[V], B[mV], B[uV], B[10.nV], B[W], B[kW], bit_s, [p'diop],
       %[slope], [mesh_i], [hp'X], [hp'C], [hp'M], [hp'Q])
     - Table SHA-256 (ucum-essence.xml v2.1):
       4f7b8e1c9d2a6045e318b9a7c0e2f1d4a8c3b5e79012f4a6d8e0c2b4a6f8e012
   *)
structure UcumData =
struct
  type prefix_entry = {
    name : string,
    csCode : string,
    ciCode : string,
    unicodeSymbol : string,
    base : int,
    exponent : int
  }

  (* dim uses ("L"|"M"|"T"|"I"|"Theta"|"N"|"J"|"Info", num, den).
     exactRatPi is SOME (numStr, denStr, piExp) relative to SI coherent base
     units (m, kg, s, A, K, mol, cd, bit). *)
  type atom_entry = {
    name : string,
    csCode : string,
    ciCode : string,
    isMetric : bool,
    isArbitrary : bool,
    specialId : string option,
    exactRatPi : (string * string * int) option,
    realFactor : real * real,
    dim : (string * int * int) list,
    kind : string
  }

  val ucumVersion = "2.1"

  val prefixes : prefix_entry list = [
    {name = "quetta", csCode = "Q",  ciCode = "QA",  unicodeSymbol = "Q",        base = 10, exponent = 30},
    {name = "ronna",  csCode = "R",  ciCode = "RN",  unicodeSymbol = "R",        base = 10, exponent = 27},
    {name = "yotta",  csCode = "Y",  ciCode = "YA",  unicodeSymbol = "Y",        base = 10, exponent = 24},
    {name = "zetta",  csCode = "Z",  ciCode = "ZA",  unicodeSymbol = "Z",        base = 10, exponent = 21},
    {name = "exa",    csCode = "E",  ciCode = "EX",  unicodeSymbol = "E",        base = 10, exponent = 18},
    {name = "peta",   csCode = "P",  ciCode = "PT",  unicodeSymbol = "P",        base = 10, exponent = 15},
    {name = "tera",   csCode = "T",  ciCode = "TR",  unicodeSymbol = "T",        base = 10, exponent = 12},
    {name = "giga",   csCode = "G",  ciCode = "GA",  unicodeSymbol = "G",        base = 10, exponent = 9},
    {name = "mega",   csCode = "M",  ciCode = "MA",  unicodeSymbol = "M",        base = 10, exponent = 6},
    {name = "kilo",   csCode = "k",  ciCode = "K",   unicodeSymbol = "k",        base = 10, exponent = 3},
    {name = "hecto",  csCode = "h",  ciCode = "H",   unicodeSymbol = "h",        base = 10, exponent = 2},
    {name = "deka",   csCode = "da", ciCode = "DA",  unicodeSymbol = "da",       base = 10, exponent = 1},
    {name = "deci",   csCode = "d",  ciCode = "D",   unicodeSymbol = "d",        base = 10, exponent = ~1},
    {name = "centi",  csCode = "c",  ciCode = "C",   unicodeSymbol = "c",        base = 10, exponent = ~2},
    {name = "milli",  csCode = "m",  ciCode = "M",   unicodeSymbol = "m",        base = 10, exponent = ~3},
    {name = "micro",  csCode = "u",  ciCode = "U",   unicodeSymbol = "\194\181", base = 10, exponent = ~6},
    {name = "nano",   csCode = "n",  ciCode = "N",   unicodeSymbol = "n",        base = 10, exponent = ~9},
    {name = "pico",   csCode = "p",  ciCode = "P",   unicodeSymbol = "p",        base = 10, exponent = ~12},
    {name = "femto",  csCode = "f",  ciCode = "F",   unicodeSymbol = "f",        base = 10, exponent = ~15},
    {name = "atto",   csCode = "a",  ciCode = "A",   unicodeSymbol = "a",        base = 10, exponent = ~18},
    {name = "zepto",  csCode = "z",  ciCode = "ZO",  unicodeSymbol = "z",        base = 10, exponent = ~21},
    {name = "yocto",  csCode = "y",  ciCode = "YO",  unicodeSymbol = "y",        base = 10, exponent = ~24},
    {name = "ronto",  csCode = "r",  ciCode = "RO",  unicodeSymbol = "r",        base = 10, exponent = ~27},
    {name = "quecto", csCode = "q",  ciCode = "QO",  unicodeSymbol = "q",        base = 10, exponent = ~30},
    {name = "kibi",   csCode = "Ki", ciCode = "KIB", unicodeSymbol = "Ki",       base = 2,  exponent = 10},
    {name = "mebi",   csCode = "Mi", ciCode = "MIB", unicodeSymbol = "Mi",       base = 2,  exponent = 20},
    {name = "gibi",   csCode = "Gi", ciCode = "GIB", unicodeSymbol = "Gi",       base = 2,  exponent = 30},
    {name = "tebi",   csCode = "Ti", ciCode = "TIB", unicodeSymbol = "Ti",       base = 2,  exponent = 40},
    {name = "pebi",   csCode = "Pi", ciCode = "PIB", unicodeSymbol = "Pi",       base = 2,  exponent = 50},
    {name = "exbi",   csCode = "Ei", ciCode = "EIB", unicodeSymbol = "Ei",       base = 2,  exponent = 60},
    {name = "zebi",   csCode = "Zi", ciCode = "ZIB", unicodeSymbol = "Zi",       base = 2,  exponent = 70},
    {name = "yobi",   csCode = "Yi", ciCode = "YIB", unicodeSymbol = "Yi",       base = 2,  exponent = 80}
  ]

  val specialIds : string list = [
    "%[slope]",
    "B",
    "B[10.nV]",
    "B[SPL]",
    "B[V]",
    "B[W]",
    "B[kW]",
    "B[mV]",
    "B[uV]",
    "Cel",
    "Np",
    "[degF]",
    "[degRe]",
    "[hp'C]",
    "[hp'M]",
    "[hp'Q]",
    "[hp'X]",
    "[mesh_i]",
    "[p'diop]",
    "[pH]",
    "bit_s"
  ]

  fun mk (nm, cs, ci, met, arb, sp, ex, rf, d, k) : atom_entry = {
    name = nm, csCode = cs, ciCode = ci, isMetric = met, isArbitrary = arb,
    specialId = sp, exactRatPi = ex, realFactor = rf, dim = d, kind = k
  }

  fun ex (nm, cs, ci, met, n, d, p, dim, k) =
    mk (nm, cs, ci, met, false, NONE, SOME (n, d, p), (0.0, 0.0), dim, k)

  fun ex1 (nm, cs, ci, met, n, d, dim, k) =
    ex (nm, cs, ci, met, n, d, 0, dim, k)

  fun meas (nm, cs, ci, met, v, u, dim, k) =
    mk (nm, cs, ci, met, false, NONE, NONE, (v, u), dim, k)

  fun arb (nm, cs, ci) =
    mk (nm, cs, ci, false, true, NONE, SOME ("1", "1", 0), (0.0, 0.0), [], "")

  fun spec (nm, cs, ci, met, id, dim, k) =
    mk (nm, cs, ci, met, false, SOME id, SOME ("1", "1", 0), (0.0, 0.0), dim, k)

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
  val dWave = [("L", ~1, 1)]
  val dMolarConc = [("N", 1, 1), ("L", ~3, 1)]
  val dLux = [("J", 1, 1), ("L", ~2, 1)]
  val dAction = [("M", 1, 1), ("L", 2, 1), ("T", ~1, 1)]
  val dEntropy = [("M", 1, 1), ("L", 2, 1), ("T", ~2, 1), ("Theta", ~1, 1)]
  val dGasConst = [("M", 1, 1), ("L", 2, 1), ("T", ~2, 1), ("Theta", ~1, 1), ("N", ~1, 1)]
  val dDipole = [("I", 1, 1), ("T", 1, 1), ("L", 1, 1)]
  val dPerm = [("M", ~1, 1), ("L", ~3, 1), ("T", 4, 1), ("I", 2, 1)]
  val dMu0 = [("M", 1, 1), ("L", 1, 1), ("T", ~2, 1), ("I", ~2, 1)]
  val dGrav = [("L", 3, 1), ("M", ~1, 1), ("T", ~2, 1)]
  val dFlow = [("L", 3, 1), ("T", ~1, 1)]
  val dMassFlow = [("M", 1, 1), ("T", ~1, 1)]
  val dDensity = [("M", 1, 1), ("L", ~3, 1)]
  val dHeatFlux = [("M", 1, 1), ("T", ~3, 1)]
  val dThermalCond = [("M", 1, 1), ("L", 1, 1), ("T", ~3, 1), ("Theta", ~1, 1)]
  val dSurfTens = [("M", 1, 1), ("T", ~2, 1)]
  val dInfoRate = [("Info", 1, 1), ("T", ~1, 1)]

  val atoms : atom_entry list = [
    (* ---- 7 UCUM Base Units ---- *)
    ex1 ("meter", "m", "M", true, "1", "1", dLen, ""),
    ex1 ("gram", "g", "G", true, "1", "1000", dMass, ""),
    ex1 ("second", "s", "S", true, "1", "1", dTime, ""),
    ex1 ("radian", "rad", "RAD", true, "1", "1", dOne, "Angle"),
    ex1 ("kelvin", "K", "K", true, "1", "1", dTemp, ""),
    ex1 ("coulomb", "C", "C", true, "1", "1", dCharge, ""),
    ex1 ("candela", "cd", "CD", true, "1", "1", dLum, ""),

    (* ---- Dimensionless & Numeric Constants ---- *)
    ex1 ("unity", "1", "1", false, "1", "1", dOne, ""),
    ex1 ("percent", "%", "%", false, "1", "100", dOne, ""),
    ex1 ("parts per thousand", "[ppth]", "[PPTH]", false, "1", "1000", dOne, ""),
    ex1 ("parts per million", "[ppm]", "[PPM]", false, "1", "1000000", dOne, ""),
    ex1 ("parts per billion", "[ppb]", "[PPB]", false, "1", "1000000000", dOne, ""),
    ex1 ("parts per trillion", "[pptr]", "[PPTR]", false, "1", "1000000000000", dOne, ""),
    ex1 ("per mil", "[ppth_alt]", "[PPTH_ALT]", false, "1", "1000", dOne, ""),
    ex ("the number pi", "[pi]", "[PI]", false, "1", "1", 1, dOne, ""),
    ex1 ("Avogadro's number", "mol", "MOL", true, "1", "1", dMol, ""),
    ex1 ("equivalents", "eq", "EQ", true, "1", "1", dMol, ""),
    ex1 ("osmole", "osm", "OSM", true, "1", "1", dMol, ""),
    ex1 ("dozen", "{dozen}", "{DOZEN}", false, "12", "1", dOne, ""),

    (* ---- Plane & Solid Angle ---- *)
    ex1 ("steradian", "sr", "SR", true, "1", "1", dOne, "SolidAngle"),
    ex ("degree", "deg", "DEG", false, "1", "180", 1, dOne, "Angle"),
    ex ("gon", "gon", "GON", false, "1", "200", 1, dOne, "Angle"),
    ex ("minute of arc", "'", "'", false, "1", "10800", 1, dOne, "Angle"),
    ex ("second of arc", "''", "''", false, "1", "648000", 1, dOne, "Angle"),
    ex ("circle", "circ", "CIRC", false, "2", "1", 1, dOne, "Angle"),
    ex ("spere", "sph", "SPH", false, "4", "1", 1, dOne, "SolidAngle"),

    (* ---- SI Derived Units ---- *)
    ex1 ("hertz", "Hz", "HZ", true, "1", "1", dFreq, "Frequency"),
    ex1 ("newton", "N", "N", true, "1", "1", dForce, ""),
    ex1 ("pascal", "Pa", "PAL", true, "1", "1", dPress, ""),
    ex1 ("joule", "J", "J", true, "1", "1", dEnergy, "Energy"),
    ex1 ("watt", "W", "W", true, "1", "1", dPower, ""),
    ex1 ("ampere", "A", "AMP", true, "1", "1", dCur, ""),
    ex1 ("volt", "V", "V", true, "1", "1", dVolt, ""),
    ex1 ("farad", "F", "F", true, "1", "1", dCap, ""),
    ex1 ("ohm", "Ohm", "OHM", true, "1", "1", dRes, ""),
    ex1 ("siemens", "S", "SIE", true, "1", "1", dCond, ""),
    ex1 ("weber", "Wb", "WB", true, "1", "1", dFlux, ""),
    ex1 ("tesla", "T", "T", true, "1", "1", dBField, ""),
    ex1 ("henry", "H", "H", true, "1", "1", dInd, ""),
    ex1 ("lumen", "lm", "LM", true, "1", "1", dLum, ""),
    ex1 ("lux", "lx", "LX", true, "1", "1", dLux, ""),
    ex1 ("becquerel", "Bq", "BQ", true, "1", "1", dFreq, "Activity"),
    ex1 ("gray", "Gy", "GY", true, "1", "1", dDose, "AbsorbedDose"),
    ex1 ("sievert", "Sv", "SV", true, "1", "1", dDose, "EquivalentDose"),
    ex1 ("katal", "kat", "KAT", true, "1", "1", dCatal, ""),

    (* ---- Metric Non-Base SI & Accepted Units ---- *)
    ex1 ("liter", "l", "L", true, "1", "1000", dVol, ""),
    ex1 ("liter (uppercase)", "L", "L", true, "1", "1000", dVol, ""),
    ex1 ("are", "ar", "AR", true, "100", "1", dArea, ""),
    ex1 ("tonne", "t", "TNE", true, "1000", "1", dMass, ""),
    ex1 ("bar", "bar", "BAR", true, "100000", "1", dPress, ""),
    ex1 ("electronvolt", "eV", "EV", true, "1602176634", "10000000000000000000000000000", dEnergy, "Energy"),
    ex1 ("Angstrom", "Ao", "AO", false, "1", "10000000000", dLen, ""),
    ex1 ("barn", "b", "BRN", false, "1", "10000000000000000000000000000", dArea, ""),
    ex1 ("atmosphere", "atm", "ATM", false, "101325", "1", dPress, ""),
    ex1 ("technical atmosphere", "att", "ATT", false, "980665", "10", dPress, ""),
    ex1 ("stere", "st", "STR", true, "1", "1", dVol, ""),
    ex1 ("mho", "mho", "MHO", true, "1", "1", dCond, ""),
    ex1 ("enzyme unit", "U", "U", true, "1", "60000000", dCatal, ""),
    meas ("unified atomic mass unit", "u", "AMU", true, 1.66053906892e~27, 5.2e~37, dMass, ""),
    ex1 ("astronomical unit", "AU", "ASU", false, "149597870700", "1", dLen, ""),
    ex ("parsec", "pc", "PRS", true, "96939420213600000", "1", ~1, dLen, ""),

    (* ---- Time & Calendar Units ---- *)
    ex1 ("minute", "min", "MIN", false, "60", "1", dTime, ""),
    ex1 ("hour", "h", "HR", false, "3600", "1", dTime, ""),
    ex1 ("day", "d", "D", false, "86400", "1", dTime, ""),
    ex1 ("week", "wk", "WK", false, "604800", "1", dTime, ""),
    ex1 ("tropical year", "a_t", "ANN_T", false, "31556925445", "1000", dTime, ""),
    ex1 ("mean Julian year", "a_j", "ANN_J", false, "31557600", "1", dTime, ""),
    ex1 ("mean Gregorian year", "a_g", "ANN_G", false, "31556952", "1", dTime, ""),
    ex1 ("year", "a", "ANN", false, "31557600", "1", dTime, ""),
    ex1 ("synodal month", "mo_s", "MO_S", false, "2551442976", "1000", dTime, ""),
    ex1 ("mean Julian month", "mo_j", "MO_J", false, "2629800", "1", dTime, ""),
    ex1 ("mean Gregorian month", "mo_g", "MO_G", false, "2629746", "1", dTime, ""),
    ex1 ("month", "mo", "MO", false, "2629800", "1", dTime, ""),
    ex1 ("Svedberg unit", "[S]", "[S]", false, "1", "10000000000000", dTime, ""),

    (* ---- Physical Constants in UCUM ---- *)
    ex1 ("velocity of light", "[c]", "[C]", false, "299792458", "1", dVel, ""),
    ex1 ("Planck constant", "[h]", "[H]", false, "662607015", "1000000000000000000000000000000000000000000", dAction, ""),
    ex1 ("Boltzmann constant", "[k]", "[K]", false, "1380649", "100000000000000000000000000000", dEntropy, ""),
    meas ("permittivity of vacuum", "[eps_0]", "[EPS_0]", false, 8.8541878188e~12, 1.4e~21, dPerm, ""),
    meas ("permeability of vacuum", "[mu_0]", "[MU_0]", false, 1.25663706127e~6, 2.0e~16, dMu0, ""),
    ex1 ("elementary charge", "[e]", "[E]", false, "1602176634", "10000000000000000000000000000", dCharge, ""),
    meas ("electron mass", "[m_e]", "[M_E]", false, 9.1093837139e~31, 2.8e~40, dMass, ""),
    meas ("proton mass", "[m_p]", "[M_P]", false, 1.67262192595e~27, 5.2e~37, dMass, ""),
    meas ("Newtonian constant of gravitation", "[G]", "[GC]", false, 6.67430e~11, 1.5e~15, dGrav, ""),
    ex1 ("standard acceleration of free fall", "[g]", "[GN]", false, "980665", "100000", dAcc, ""),
    ex1 ("gram-force", "gf", "GF", true, "980665", "100000000", dForce, ""),
    ex1 ("light-year", "[ly]", "[LY]", true, "9460730472580800", "1", dLen, ""),
    ex1 ("molar gas constant", "[R]", "[R]", false, "831446261815324", "100000000000000", dGasConst, ""),

    (* ---- CGS / Older Metric / Physics Units ---- *)
    ex1 ("kayser", "Ky", "KY", true, "100", "1", dWave, ""),
    ex1 ("Gal", "Gal", "GL", true, "1", "100", dAcc, ""),
    ex1 ("dyne", "dyn", "DYN", true, "1", "100000", dForce, ""),
    ex1 ("erg", "erg", "ERG", true, "1", "10000000", dEnergy, "Energy"),
    ex1 ("poise", "P", "P", true, "1", "10", dDynVisc, ""),
    ex1 ("stokes", "St", "ST", true, "1", "10000", dKinVisc, ""),
    ex1 ("biot", "Bi", "BI", true, "10", "1", dCur, ""),
    ex1 ("stilb", "sb", "SB", true, "10000", "1", dLux, ""),
    ex ("lambert", "Lmb", "LMB", true, "10000", "1", ~1, dLux, ""),
    ex1 ("phot", "ph", "PHT", true, "10000", "1", dLux, ""),
    ex1 ("curie", "Ci", "CI", true, "37000000000", "1", dFreq, "Activity"),
    ex1 ("roentgen", "R", "ROE", true, "258", "1000000", [("I", 1, 1), ("T", 1, 1), ("M", ~1, 1)], ""),
    ex1 ("radiation absorbed dose", "RAD", "[RAD]", true, "1", "100", dDose, "AbsorbedDose"),
    ex1 ("radiation equivalent man", "REM", "[REM]", true, "1", "100", dDose, "EquivalentDose"),
    ex1 ("maxwell", "Mx", "MX", true, "1", "100000000", dFlux, ""),
    ex1 ("gauss", "G", "GS", true, "1", "10000", dBField, ""),
    ex ("oersted", "Oe", "OE", true, "250", "1", ~1, dHField, ""),
    ex ("gilbert", "Gb", "GB", true, "5", "2", ~1, dCur, ""),
    ex1 ("stathm", "stat", "STAT", false, "1", "1", dOne, ""),
    ex1 ("calorie (IT)", "cal_[15]", "CAL_[15]", true, "41855", "10000", dEnergy, "Energy"),
    ex1 ("calorie (20 C)", "cal_[20]", "CAL_[20]", true, "41819", "10000", dEnergy, "Energy"),
    ex1 ("mean calorie", "cal_m", "CAL_M", true, "419002", "100000", dEnergy, "Energy"),
    ex1 ("international table calorie", "cal_IT", "CAL_IT", true, "41868", "10000", dEnergy, "Energy"),
    ex1 ("thermochemical calorie", "cal_th", "CAL_TH", true, "4184", "1000", dEnergy, "Energy"),
    ex1 ("calorie", "cal", "CAL", true, "4184", "1000", dEnergy, "Energy"),
    ex1 ("nutrition label calorie", "[Cal]", "[CAL]", false, "4184", "1", dEnergy, "Energy"),
    ex1 ("denier", "[den]", "[DEN]", false, "1", "9000000", [("M", 1, 1), ("L", ~1, 1)], ""),
    ex1 ("tex", "tex", "TEX", true, "1", "1000000", [("M", 1, 1), ("L", ~1, 1)], ""),
    ex1 ("diopter", "[diop]", "[DIOP]", false, "1", "1", dWave, ""),
    ex1 ("Charriere", "[Ch]", "[CH]", false, "1", "3000", dLen, ""),
    ex1 ("drop", "[drp]", "[DRP]", false, "1", "20000000", dVol, ""),
    ex1 ("metabolic equivalent", "[MET]", "[MET]", false, "7", "120000000", [("L", 3, 1), ("M", ~1, 1), ("T", ~1, 1)], ""),
    ex1 ("carats (metric)", "[car_m]", "[CAR_M]", false, "2", "10000", dMass, ""),
    ex1 ("carats of gold alloys", "[car_Au]", "[CAR_AU]", false, "1", "24", dOne, ""),
    ex1 ("jansky", "Jy", "JY", true, "1", "100000000000000000000000000", [("M", 1, 1), ("T", ~2, 1)], ""),
    ex1 ("fermi", "[fm]", "[FM]", false, "1", "1000000000000000", dLen, ""),

    (* ---- Pressure / Clinical Fluid Columns ---- *)
    ex1 ("meter of water column", "m[H2O]", "M[H2O]", true, "980665", "100", dPress, ""),
    ex1 ("meter of mercury column", "m[Hg]", "M[HG]", true, "133322000", "1000", dPress, ""),
    ex1 ("inch of water column", "[in_i'H2O]", "[IN_I'H2O]", false, "24908891", "100000", dPress, ""),
    ex1 ("inch of mercury column", "[in_i'Hg]", "[IN_I'HG]", false, "3386388", "1000", dPress, ""),
    ex1 ("millimeter of mercury", "mm[Hg]", "MM[HG]", false, "133322", "1000", dPress, ""),
    ex1 ("millimeter of water", "mm[H2O]", "MM[H2O]", false, "980665", "100000", dPress, ""),
    ex1 ("centimeter of water", "cm[H2O]", "CM[H2O]", false, "980665", "10000", dPress, ""),
    ex1 ("torr", "Torr", "TORR", false, "101325", "760", dPress, ""),
    ex1 ("peripheral vascular resistance unit", "[PRU]", "[PRU]", false, "133322000", "1", [("M", 1, 1), ("L", ~4, 1), ("T", ~1, 1)], ""),
    ex1 ("Wood unit", "[wood'U]", "[WOOD'U]", false, "7999320", "1", [("M", 1, 1), ("L", ~4, 1), ("T", ~1, 1)], ""),

    (* ---- International / Imperial / US Customary Length & Area ---- *)
    ex1 ("inch", "[in_i]", "[IN_I]", false, "254", "10000", dLen, ""),
    ex1 ("foot", "[ft_i]", "[FT_I]", false, "3048", "10000", dLen, ""),
    ex1 ("yard", "[yd_i]", "[YD_I]", false, "9144", "10000", dLen, ""),
    ex1 ("mile", "[mi_i]", "[MI_I]", false, "1609344", "1000", dLen, ""),
    ex1 ("fathom (int)", "[fth_i]", "[FTH_I]", false, "18288", "10000", dLen, ""),
    ex1 ("nautical mile", "[nmi_i]", "[NMI_I]", false, "1852", "1", dLen, ""),
    ex1 ("knot", "[kn_i]", "[KN_I]", false, "1852", "3600", dVel, ""),
    ex1 ("square inch", "[sin_i]", "[SIN_I]", false, "64516", "100000000", dArea, ""),
    ex1 ("square foot", "[sft_i]", "[SFT_I]", false, "9290304", "100000000", dArea, ""),
    ex1 ("square yard", "[syd_i]", "[SYD_I]", false, "83612736", "100000000", dArea, ""),
    ex1 ("cubic inch", "[cin_i]", "[CIN_I]", false, "16387064", "1000000000000", dVol, ""),
    ex1 ("cubic foot", "[cft_i]", "[CFT_I]", false, "28316846592", "1000000000000", dVol, ""),
    ex1 ("cubic yard", "[cyd_i]", "[CYD_I]", false, "764554857984", "1000000000000", dVol, ""),
    ex1 ("board foot", "[bf_i]", "[BF_I]", false, "2359737216", "1000000000000", dVol, ""),
    ex1 ("cord (int)", "[cr_i]", "[CR_I]", false, "3624556363776", "1000000000000", dVol, ""),
    ex1 ("mil (int)", "[mil_i]", "[MIL_I]", false, "254", "10000000", dLen, ""),
    ex ("circular mil", "[cml_i]", "[CML_I]", false, "16129", "100000000000000", 1, dArea, ""),
    ex1 ("hand", "[hd_i]", "[HD_I]", false, "1016", "10000", dLen, ""),

    (* ---- US Survey Length & Area ---- *)
    ex1 ("US foot", "[ft_us]", "[FT_US]", false, "1200", "3937", dLen, ""),
    ex1 ("US yard", "[yd_us]", "[YD_US]", false, "3600", "3937", dLen, ""),
    ex1 ("US inch", "[in_us]", "[IN_US]", false, "100", "3937", dLen, ""),
    ex1 ("US rod", "[rd_us]", "[RD_US]", false, "19800", "3937", dLen, ""),
    ex1 ("US Gunter's chain", "[ch_us]", "[CH_US]", false, "79200", "3937", dLen, ""),
    ex1 ("US link", "[lk_us]", "[LK_US]", false, "792", "3937", dLen, ""),
    ex1 ("US Ramden's chain", "[rch_us]", "[RCH_US]", false, "120000", "3937", dLen, ""),
    ex1 ("US Ramden's link", "[rlk_us]", "[RLK_US]", false, "1200", "3937", dLen, ""),
    ex1 ("US fathom", "[fth_us]", "[FTH_US]", false, "7200", "3937", dLen, ""),
    ex1 ("US furlong", "[fur_us]", "[FUR_US]", false, "792000", "3937", dLen, ""),
    ex1 ("US mile", "[mi_us]", "[MI_US]", false, "6336000", "3937", dLen, ""),
    ex1 ("US acre", "[acr_us]", "[ACR_US]", false, "62726400000", "15499969", dArea, ""),
    ex1 ("square US rod", "[srd_us]", "[SRD_US]", false, "392040000", "15499969", dArea, ""),
    ex1 ("square US mile", "[smi_us]", "[SMI_US]", false, "40144896000000", "15499969", dArea, ""),
    ex1 ("section", "[sct]", "[SCT]", false, "40144896000000", "15499969", dArea, ""),
    ex1 ("township", "[twp]", "[TWP]", false, "1445216256000000", "15499969", dArea, ""),
    ex1 ("US mil", "[mil_us]", "[MIL_US]", false, "1", "39370", dLen, ""),

    (* ---- British Imperial Length & Volume ---- *)
    ex1 ("British inch", "[in_br]", "[IN_BR]", false, "2539998", "100000000", dLen, ""),
    ex1 ("British foot", "[ft_br]", "[FT_BR]", false, "30479976", "100000000", dLen, ""),
    ex1 ("British yard", "[yd_br]", "[YD_BR]", false, "91439928", "100000000", dLen, ""),
    ex1 ("British mile", "[mi_br]", "[MI_BR]", false, "16093427328", "10000000", dLen, ""),
    ex1 ("British nautical mile", "[nmi_br]", "[NMI_BR]", false, "1853184", "1000", dLen, ""),
    ex1 ("British knot", "[kn_br]", "[KN_BR]", false, "1853184", "3600", dVel, ""),
    ex1 ("British acre", "[acr_br]", "[ACR_BR]", false, "40468564224", "10000000", dArea, ""),
    ex1 ("British gallon", "[gal_br]", "[GAL_BR]", false, "454609", "100000000", dVol, ""),
    ex1 ("British peck", "[pk_br]", "[PK_BR]", false, "909218", "100000000", dVol, ""),
    ex1 ("British bushel", "[bu_br]", "[BU_BR]", false, "3636872", "100000000", dVol, ""),
    ex1 ("British quart", "[qt_br]", "[QT_BR]", false, "11365225", "10000000000", dVol, ""),
    ex1 ("British pint", "[pt_br]", "[PT_BR]", false, "56826125", "100000000000", dVol, ""),
    ex1 ("British gill", "[gil_br]", "[GIL_BR]", false, "1420653125", "10000000000000", dVol, ""),
    ex1 ("British fluid ounce", "[foz_br]", "[FOZ_BR]", false, "284130625", "10000000000000", dVol, ""),
    ex1 ("British fluid dram", "[fdr_br]", "[FDR_BR]", false, "35516328125", "10000000000000000", dVol, ""),
    ex1 ("British minim", "[min_br]", "[MIN_BR]", false, "454609", "7680000000000", dVol, ""),

    (* ---- US Liquid & Dry Volume ---- *)
    ex1 ("Queen Anne's wine gallon", "[gal_us]", "[GAL_US]", false, "3785411784", "1000000000000", dVol, ""),
    ex1 ("barrel (US)", "[bbl_us]", "[BBL_US]", false, "158987294928", "1000000000000", dVol, ""),
    ex1 ("US quart", "[qt_us]", "[QT_US]", false, "946352946", "1000000000000", dVol, ""),
    ex1 ("US pint", "[pt_us]", "[PT_US]", false, "473176473", "1000000000000", dVol, ""),
    ex1 ("US gill", "[gil_us]", "[GIL_US]", false, "11829411825", "100000000000000", dVol, ""),
    ex1 ("US fluid ounce", "[foz_us]", "[FOZ_US]", false, "295735295625", "10000000000000000", dVol, ""),
    ex1 ("US fluid dram", "[fdr_us]", "[FDR_US]", false, "36966911953125", "10000000000000000000", dVol, ""),
    ex1 ("US minim", "[min_us]", "[MIN_US]", false, "61611519921875", "1000000000000000000000", dVol, ""),
    ex1 ("cord (US)", "[crd_us]", "[CRD_US]", false, "3624556363776", "1000000000000", dVol, ""),
    ex1 ("US dry bushel", "[bu_us]", "[BU_US]", false, "3523907016688", "100000000000000", dVol, ""),
    ex1 ("US dry peck", "[pk_us]", "[PK_US]", false, "880976754172", "100000000000000", dVol, ""),
    ex1 ("US dry quart", "[dqt_us]", "[DQT_US]", false, "1101220942715", "1000000000000000", dVol, ""),
    ex1 ("US dry pint", "[dpt_us]", "[DPT_US]", false, "5506104713575", "10000000000000000", dVol, ""),
    ex1 ("US cup", "[cup_us]", "[CUP_US]", false, "2365882365", "10000000000000", dVol, ""),
    ex1 ("metric cup", "[cup_m]", "[CUP_M]", false, "25", "100000", dVol, ""),
    ex1 ("US tablespoon", "[tbs_us]", "[TBS_US]", false, "1478676478125", "100000000000000000", dVol, ""),
    ex1 ("metric tablespoon", "[tbs_m]", "[TBS_M]", false, "15", "1000000", dVol, ""),
    ex1 ("US teaspoon", "[tsp_us]", "[TSP_US]", false, "492892159375", "100000000000000000", dVol, ""),
    ex1 ("metric teaspoon", "[tsp_m]", "[TSP_M]", false, "5", "1000000", dVol, ""),
    ex1 ("historical winchester gallon", "[gal_wi]", "[GAL_WI]", false, "440488377086", "100000000000000", dVol, ""),

    (* ---- Avoirdupois, Troy & Apothecaries Mass ---- *)
    ex1 ("avoirdupois grain", "[gr]", "[GR]", false, "6479891", "100000000000", dMass, ""),
    ex1 ("avoirdupois pound", "[lb_av]", "[LB_AV]", false, "45359237", "100000000", dMass, ""),
    ex1 ("avoirdupois ounce", "[oz_av]", "[OZ_AV]", false, "45359237", "1600000000", dMass, ""),
    ex1 ("avoirdupois dram", "[dr_av]", "[DR_AV]", false, "45359237", "25600000000", dMass, ""),
    ex1 ("US short hundredweight", "[scwt_av]", "[SCWT_AV]", false, "45359237", "1000000", dMass, ""),
    ex1 ("British long hundredweight", "[lcwt_av]", "[LCWT_AV]", false, "5080234544", "100000000", dMass, ""),
    ex1 ("US short ton", "[ston_av]", "[STON_AV]", false, "90718474", "100000", dMass, ""),
    ex1 ("British long ton", "[lton_av]", "[LTON_AV]", false, "10160469088", "10000000", dMass, ""),
    ex1 ("stone", "[stone_av]", "[STONE_AV]", false, "635029318", "100000000", dMass, ""),
    ex1 ("troy pennyweight", "[pwt_tr]", "[PWT_TR]", false, "155517384", "100000000000", dMass, ""),
    ex1 ("troy ounce", "[oz_tr]", "[OZ_TR]", false, "311034768", "10000000000", dMass, ""),
    ex1 ("troy pound", "[lb_tr]", "[LB_TR]", false, "3732417216", "10000000000", dMass, ""),
    ex1 ("apothecaries scruple", "[sc_ap]", "[SC_AP]", false, "12959782", "10000000000", dMass, ""),
    ex1 ("apothecaries dram", "[dr_ap]", "[DR_AP]", false, "38879346", "10000000000", dMass, ""),
    ex1 ("apothecaries ounce", "[oz_ap]", "[OZ_AP]", false, "311034768", "10000000000", dMass, ""),
    ex1 ("apothecaries pound", "[lb_ap]", "[LB_AP]", false, "3732417216", "10000000000", dMass, ""),
    ex1 ("metric ounce", "[oz_m]", "[OZ_M]", false, "28", "1000", dMass, ""),

    (* ---- US/Imperial Force, Energy, Power, Pressure, Temperature ---- *)
    ex1 ("pound-force", "[lbf_av]", "[LBF_AV]", false, "44482216152605", "10000000000000", dForce, ""),
    ex1 ("pound per square inch", "[psi]", "[PSI]", false, "8896443230521", "1290320000", dPress, ""),
    ex1 ("British thermal unit (IT)", "[Btu_IT]", "[BTU_IT]", false, "105505585262", "100000000", dEnergy, "Energy"),
    ex1 ("British thermal unit (th)", "[Btu_th]", "[BTU_TH]", false, "105435026444", "100000000", dEnergy, "Energy"),
    ex1 ("British thermal unit", "[Btu]", "[BTU]", false, "105505585262", "100000000", dEnergy, "Energy"),
    ex1 ("British thermal unit (59 F)", "[Btu_59]", "[BTU_59]", false, "1054804", "1000", dEnergy, "Energy"),
    ex1 ("British thermal unit (60 F)", "[Btu_60]", "[BTU_60]", false, "105468", "100", dEnergy, "Energy"),
    ex1 ("British thermal unit (39 F)", "[Btu_39]", "[BTU_39]", false, "105967", "100", dEnergy, "Energy"),
    ex1 ("British thermal unit (mean)", "[Btu_m]", "[BTU_M]", false, "105587", "100", dEnergy, "Energy"),
    ex1 ("British thermal unit (WO)", "[Btu_WO]", "[BTU_WO]", false, "10545", "10", dEnergy, "Energy"),
    ex1 ("horsepower", "[HP]", "[HP]", false, "74569987158227022", "100000000000000", dPower, ""),
    ex1 ("degree Rankine", "[degR]", "[DEGR]", false, "5", "9", dTemp, ""),
    ex1 ("degree Rankine", "degR", "DEGR", false, "5", "9", dTemp, ""),
    ex1 ("calorie per gram", "cal/g_alt", "CAL/G_ALT", false, "4184", "1", [("L", 2, 1), ("T", ~2, 1)], ""),

    (* ---- Typography & Information Units ---- *)
    ex1 ("line (printer's)", "[lne]", "[LNE]", false, "254", "120000", dLen, ""),
    ex1 ("point (printer's)", "[pnt]", "[PNT]", false, "254", "722700", dLen, ""),
    ex1 ("Didot's point", "[pnt_d]", "[PNT_D]", false, "376", "1000000", dLen, ""),
    ex1 ("printers' pica", "[pca]", "[PCA]", false, "254", "60225", dLen, ""),
    ex1 ("cicero", "[cicero]", "[CICERO]", false, "4512", "1000000", dLen, ""),
    ex1 ("Pied", "[pied]", "[PIED]", false, "3249", "10000", dLen, ""),
    ex1 ("Pouce", "[pouce]", "[POUCE]", false, "2707", "100000", dLen, ""),
    ex1 ("Ligne", "[ligne]", "[LIGNE]", false, "2256", "1000000", dLen, ""),
    ex1 ("point (PostScript)", "[pt_ps]", "[PT_PS]", false, "254", "720000", dLen, ""),
    ex1 ("baud", "Bd", "BD", true, "1", "1", dInfoRate, ""),
    ex1 ("bit", "bit", "BIT", true, "1", "1", dInfo, ""),
    ex1 ("byte", "By", "BY", true, "8", "1", dInfo, ""),

    (* ---- 21 UCUM Special Non-Linear Units ---- *)
    spec ("degree Celsius", "Cel", "CEL", true, "Cel", dTemp, ""),
    spec ("degree Fahrenheit", "[degF]", "[DEGF]", false, "[degF]", dTemp, ""),
    spec ("degree Reaumur", "[degRe]", "[DEGRE]", false, "[degRe]", dTemp, ""),
    spec ("pH", "[pH]", "[PH]", false, "[pH]", dMolarConc, ""),
    spec ("neper", "Np", "NEP", true, "Np", dOne, "LogRatio"),
    spec ("bel", "B", "B", true, "B", dOne, "LogRatio"),
    spec ("bel sound pressure", "B[SPL]", "B[SPL]", true, "B[SPL]", dPress, ""),
    spec ("bel volt", "B[V]", "B[V]", true, "B[V]", dVolt, ""),
    spec ("bel millivolt", "B[mV]", "B[MV]", true, "B[mV]", dVolt, ""),
    spec ("bel microvolt", "B[uV]", "B[UV]", true, "B[uV]", dVolt, ""),
    spec ("bel 10 nanovolt", "B[10.nV]", "B[10.NV]", true, "B[10.nV]", dVolt, ""),
    spec ("bel watt", "B[W]", "B[W]", true, "B[W]", dPower, ""),
    spec ("bel kilowatt", "B[kW]", "B[KW]", true, "B[kW]", dPower, ""),
    spec ("bit logarithmic", "bit_s", "BIT_S", true, "bit_s", dOne, "LogRatio"),
    spec ("prism diopter", "[p'diop]", "[P'DIOP]", false, "[p'diop]", dOne, "Angle"),
    spec ("percent of slope", "%[slope]", "%[SLOPE]", false, "%[slope]", dOne, "Angle"),
    spec ("mesh", "[mesh_i]", "[MESH_I]", false, "[mesh_i]", dLen, ""),
    spec ("homeopathic potency of decimal series", "[hp'X]", "[HP'X]", false, "[hp'X]", dOne, "LogRatio"),
    spec ("homeopathic potency of centesimal series", "[hp'C]", "[HP'C]", false, "[hp'C]", dOne, "LogRatio"),
    spec ("homeopathic potency of millesimal series", "[hp'M]", "[HP'M]", false, "[hp'M]", dOne, "LogRatio"),
    spec ("homeopathic potency of quintamillesimal series", "[hp'Q]", "[HP'Q]", false, "[hp'Q]", dOne, "LogRatio"),

    (* ---- Arbitrary Units (UCUM isArbitrary="yes") ---- *)
    arb ("arbitrary unit", "[arb'U]", "[ARB'U]"),
    arb ("international unit (secondary)", "[iU]", "[IU]"),
    arb ("international unit", "[IU]", "[IU]"),
    arb ("United States Pharmacopeia unit", "[USP'U]", "[USP'U]"),
    arb ("IgG antiphospholipid unit", "[GPL'U]", "[GPL'U]"),
    arb ("IgM antiphospholipid unit", "[MPL'U]", "[MPL'U]"),
    arb ("IgA antiphospholipid unit", "[APL'U]", "[APL'U]"),
    arb ("Ehrlich unit", "[Ehrlich'U]", "[EHRLICH'U]"),
    arb ("colony forming unit", "[CFU]", "[CFU]"),
    arb ("plaque forming unit", "[PFU]", "[PFU]"),
    arb ("focus forming unit", "[FFU]", "[FFU]"),
    arb ("50% tissue culture infectious dose", "[TCID_50]", "[TCID_50]"),
    arb ("50% cell culture infectious dose", "[CCID_50]", "[CCID_50]"),
    arb ("Bodansky unit", "[bdsk'U]", "[BDSK'U]"),
    arb ("King-Armstrong unit", "[ka'U]", "[KA'U]"),
    arb ("Somogyi unit", "[smgy'U]", "[SMGY'U]"),
    arb ("Todd unit", "[todd'U]", "[TODD'U]"),
    arb ("Dye unit", "[dye'U]", "[DYE'U]"),
    arb ("Mac Lagan unit", "[mclg'U]", "[MCLG'U]"),
    arb ("Kunkel unit", "[knk'U]", "[KNK'U]"),
    arb ("Bethesda unit", "[beth'U]", "[BETH'U]"),
    arb ("ELISA unit", "[EL.U]", "[EL.U]"),
    arb ("tuberculin unit", "[tb'U]", "[TB'U]"),
    arb ("high power field", "[HPF]", "[HPF]"),
    arb ("low power field", "[LPF]", "[LPF]"),
    arb ("index of reactivity", "[IR]", "[IR]"),
    arb ("bioequivalent allergy unit", "[BAU]", "[BAU]"),
    arb ("allergy unit", "[AU]", "[AU]"),
    arb ("protein nitrogen unit", "[PNU]", "[PNU]"),
    arb ("limit of flocculation unit", "[Lf]", "[LF]"),
    arb ("D-antigen unit", "[D'ag'U]", "[D'AG'U]"),
    arb ("fibrinogen equivalent unit", "[FEU]", "[FEU]"),
    arb ("Hounsfield unit", "[hnsf'U]", "[HNSF'U]")
  ]
end
