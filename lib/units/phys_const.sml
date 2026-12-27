(* Complete NIST CODATA 2022 fundamental physical constants and IAU 2012/2015
   nominal astronomical constants.

   Projects entries into `Quantity.t`, `UncertainQuantity.t`, and (when
   rational) `ExactQuantity.t`.

   Implements: PHYS_CONST *)
structure PhysConst :> PHYS_CONST =
struct
  type const_entry = {
    id : string,
    name : string,
    symbol : string,
    asciiSymbol : string,
    value : real,
    stdUnc : real,
    exactFactor : Unit.factor option,
    unit : Unit.t,
    isExact : bool,
    source : string
  }

  val codataVersion = PhysConstData.codataVersion

  (* ---- Unit Expression Builder for CODATA 2022 Table ---- *)

  val reg = UnitRegistry.default

  val cVelUnit = Unit.derived {
    name = "speed of light",
    symbol = "c",
    factor = Unit.factorFromInt 299792458,
    dim = Dimension.velocity
  }

  val mevUnit = Unit.withPrefix (valOf (Unit.lookupPrefix "M"), SiUnits.electronVolt)
  val gevUnit = Unit.withPrefix (valOf (Unit.lookupPrefix "G"), SiUnits.electronVolt)
  val fmUnit = Unit.withPrefix (valOf (Unit.lookupPrefix "f"), SiUnits.meter)
  val mhzUnit = Unit.withPrefix (valOf (Unit.lookupPrefix "M"), SiUnits.hertz)

  fun lookupAtom (tok : string) : Unit.t =
    case tok of
      "1" => Unit.dimensionless
    | "m" => SiUnits.meter
    | "kg" => SiUnits.kilogram
    | "s" => SiUnits.second
    | "A" => SiUnits.ampere
    | "K" => SiUnits.kelvin
    | "mol" => SiUnits.mole
    | "cd" => SiUnits.candela
    | "Hz" => SiUnits.hertz
    | "MHz" => mhzUnit
    | "N" => SiUnits.newton
    | "Pa" => SiUnits.pascal
    | "J" => SiUnits.joule
    | "W" => SiUnits.watt
    | "C" => SiUnits.coulomb
    | "V" => SiUnits.volt
    | "F" => SiUnits.farad
    | "ohm" => SiUnits.ohm
    | "S" => SiUnits.siemens
    | "Wb" => SiUnits.weber
    | "T" => SiUnits.tesla
    | "H" => SiUnits.henry
    | "lm" => SiUnits.lumen
    | "sr" => SiUnits.steradian
    | "eV" => SiUnits.electronVolt
    | "MeV" => mevUnit
    | "GeV" => gevUnit
    | "fm" => fmUnit
    | "u" => SiUnits.dalton
    | "E_h" => SiUnits.hartree
    | "c" => cVelUnit
    | _ =>
        (case UnitRegistry.lookupWithPrefix (reg, tok) of
          SOME u => u
        | NONE =>
            UnitError.fail (UnitError.UnknownUnit,
              "PhysConst: unknown unit token '" ^ tok ^ "'"))

  fun parseUnitExpr (expr : string) : Unit.t =
    if expr = "" orelse expr = "1" then Unit.dimensionless
    else if expr = "(GeV/c^2)^-2" then
      Unit.pow (Unit.divOp (gevUnit, Unit.pow (cVelUnit, 2)), ~2)
    else if expr = "MeV/c" then
      Unit.divOp (mevUnit, cVelUnit)
    else if expr = "eV/Hz" then
      Unit.divOp (SiUnits.electronVolt, SiUnits.hertz)
    else
      let
        val parts = String.tokens Char.isSpace expr
        fun parseFactor (tok : string) : Unit.t =
          case String.fields (fn ch => ch = #"^") tok of
            [baseTok] => lookupAtom baseTok
          | [baseTok, expTok] =>
              let
                val baseU = lookupAtom baseTok
                val e =
                  case Int.fromString expTok of
                    SOME n => n
                  | NONE =>
                      if String.size expTok > 1 andalso String.sub (expTok, 0) = #"-" then
                        case Int.fromString (String.extract (expTok, 1, NONE)) of
                          SOME n => ~n
                        | NONE =>
                            UnitError.fail (UnitError.ParseError,
                              "Invalid exponent in PhysConst unit: " ^ tok)
                      else
                        UnitError.fail (UnitError.ParseError,
                          "Invalid exponent in PhysConst unit: " ^ tok)
              in
                Unit.pow (baseU, e)
              end
          | _ =>
              UnitError.fail (UnitError.ParseError,
                "Malformed unit factor in PhysConst: " ^ tok)
      in
        List.foldl (fn (tok, acc) => Unit.mul (acc, parseFactor tok))
          Unit.dimensionless parts
      end

  fun buildEntry (r : PhysConstData.raw_entry) : const_entry =
    let
      val exactFac =
        case #exactRatPi r of
          NONE => NONE
        | SOME (numI, denI, piExp) =>
            SOME (Unit.factorFromPi (Rational.make (numI, denI), Rational.fromInt piExp))
    in
      {
        id = #id r,
        name = #name r,
        symbol = #symbol r,
        asciiSymbol = #asciiSymbol r,
        value = #value r,
        stdUnc = #stdUnc r,
        exactFactor = exactFac,
        unit = parseUnitExpr (#unitExpr r),
        isExact = #isExact r,
        source = #source r
      }
    end

  val catalog : const_entry list = List.map buildEntry PhysConstData.entries
  val catalogCount : int = List.length catalog

  val lowerAscii = Ascii.toLower

  val byKey : const_entry StringMap.map =
    List.foldl (fn (e : const_entry, m) =>
      let
        val m1 = StringMap.insert (m, #id e, e)
        val m2 = StringMap.insert (m1, lowerAscii (#name e), e)
        val m3 =
          if #asciiSymbol e <> "" andalso #asciiSymbol e <> #id e then
            StringMap.insert (m2, lowerAscii (#asciiSymbol e), e)
          else m2
      in
        m3
      end) StringMap.empty catalog

  (* ---- Table Lookup & Projection ---- *)

  fun lookup (key : string) : const_entry option =
    case StringMap.find (byKey, key) of
      SOME e => SOME e
    | NONE => StringMap.find (byKey, lowerAscii (Ascii.trim key))

  fun search (query : string) : const_entry list =
    let
      val q = lowerAscii (Ascii.trim query)
    in
      if q = "" then catalog
      else
        List.filter (fn e : const_entry =>
          String.isSubstring q (lowerAscii (#id e))
          orelse String.isSubstring q (lowerAscii (#name e))
          orelse String.isSubstring q (lowerAscii (#asciiSymbol e))) catalog
    end

  fun all () : const_entry list = catalog

  fun count () : int = catalogCount

  fun asQuantity (e : const_entry) : Quantity.t =
    Quantity.make (#value e, #unit e)

  fun asUncertain (e : const_entry) : UncertainQuantity.t =
    if #isExact e then
      UncertainQuantity.exact (#value e, #unit e)
    else
      UncertainQuantity.fromValUnc {
        value = #value e,
        stdUnc = #stdUnc e,
        unit = #unit e,
        tag = SOME (#id e)
      }

  fun asExactOpt (e : const_entry) : ExactQuantity.t option =
    case #exactFactor e of
      NONE => NONE
    | SOME fac =>
        (case Unit.factorToRationalOpt fac of
          SOME q => SOME (ExactQuantity.make (q, #unit e))
        | NONE => NONE)

  fun reqUncertain (id : string) : UncertainQuantity.t =
    case lookup id of
      SOME e => asUncertain e
    | NONE =>
        UnitError.fail (UnitError.UnknownUnit,
          "PhysConst: missing constant '" ^ id ^ "'")

  (* ---- Exact 2019 SI Defining Constants ---- *)

  val c = reqUncertain "speed_of_light_in_vacuum"
  val h = reqUncertain "planck_constant"
  val hbar = reqUncertain "reduced_planck_constant"
  val eCharge = reqUncertain "elementary_charge"
  val kB = reqUncertain "boltzmann_constant"
  val nA = reqUncertain "avogadro_constant"
  val kCd = reqUncertain "luminous_efficacy"
  val deltaNuCs = reqUncertain "hyperfine_transition_frequency_of_cs_133"

  (* ---- Key CODATA 2022 Derived & Measured Constants ---- *)

  val gravG = reqUncertain "newtonian_constant_of_gravitation"
  val eps0 = reqUncertain "vacuum_electric_permittivity"
  val mu0 = reqUncertain "vacuum_mag_permeability"
  val z0 = UncertainQuantity.mul (mu0, c)
  val alpha = reqUncertain "fine_structure_constant"
  val mElectron = reqUncertain "electron_mass"
  val mProton = reqUncertain "proton_mass"
  val mNeutron = reqUncertain "neutron_mass"
  val mMuon = reqUncertain "muon_mass"
  val atomicMassUnit = reqUncertain "atomic_mass_constant"
  val rydberg = reqUncertain "rydberg_constant"
  val bohrRadius = reqUncertain "bohr_radius"
  val hartreeEnergy = reqUncertain "hartree_energy"
  val stefanBoltzmann = reqUncertain "stefan_boltzmann_constant"
  val gasConstantR = reqUncertain "molar_gas_constant"
  val faraday = reqUncertain "faraday_constant"
  val bohrMagneton = reqUncertain "bohr_magneton"
  val nuclearMagneton = reqUncertain "nuclear_magneton"
  val g0 = reqUncertain "standard_acceleration_of_gravity"
  val atmStd = reqUncertain "standard_atmosphere"

  (* ---- IAU 2012 / 2015 Nominal Astronomical Constants ---- *)

  val au = reqUncertain "astronomical_unit"
  val parsec = reqUncertain "parsec"
  val lightYear = reqUncertain "light_year"
  val gmSun = reqUncertain "nominal_solar_mass_parameter"
  val gmEarth = reqUncertain "nominal_terrestrial_mass_parameter"
  val solarRadius = reqUncertain "nominal_solar_radius"
  val solarLuminosity = reqUncertain "nominal_solar_luminosity"
end
