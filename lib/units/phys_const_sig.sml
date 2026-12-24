(* Complete NIST CODATA 2022 fundamental physical constants (~354 entries with
   exact 2019 SI defining values and measured standard uncertainties) plus
   IAU 2015 nominal astronomical constants, exposed as typed `Quantity.t`,
   `UncertainQuantity.t`, and (where exact) `ExactQuantity.t`.

   Area: Science and engineering *)
signature PHYS_CONST =
sig
  (* Metadata and metrological record for one physical constant. *)
  type const_entry = {
    id : string,                       (* Canonical lowercase snake_case key (e.g., `"speed_of_light_in_vacuum"`). *)
    name : string,                     (* Official NIST CODATA 2022 or IAU 2015 display name. *)
    symbol : string,                   (* UTF-8 symbolic notation (e.g., `"c"`, `"h"`, `"k_B"`). *)
    asciiSymbol : string,              (* Strict 7-bit ASCII symbol. *)
    value : real,                      (* Central value in `unit`. *)
    stdUnc : real,                     (* 1-sigma standard uncertainty in `unit` (`0.0` when exact). *)
    exactFactor : Unit.factor option,  (* `SOME f` when defined exactly by rational/pi SI/IAU relation. *)
    unit : Unit.t,                     (* Coherent physical unit of `value` and `stdUnc`. *)
    isExact : bool,                    (* `true` iff defined exact by 2019 SI or IAU 2012/2015. *)
    source : string                    (* Provenance tag (`"CODATA-2022"` or `"IAU-2015"`). *)
  }

  (* Official CODATA edition tag (`"CODATA 2022"`). *)
  val codataVersion : string

  (* ---- Table Lookup & Projection ---- *)

  (* `lookup key` looks up a constant by canonical `id`, exact NIST name, or ASCII symbol. *)
  val lookup : string -> const_entry option

  (* `search query` returns all constants whose `id`, `name`, or symbol contains `query` (case-insensitive). *)
  val search : string -> const_entry list

  (* `all ()` returns the complete sorted catalog of CODATA 2022 and IAU 2015 constants. *)
  val all : unit -> const_entry list

  (* `count ()` returns the total number of constants in the catalog. *)
  val count : unit -> int

  (* `asQuantity e` converts `e` to a nominal `Quantity.t`. *)
  val asQuantity : const_entry -> Quantity.t

  (* `asUncertain e` converts `e` to a GUM `UncertainQuantity.t` carrying `#stdUnc e`. *)
  val asUncertain : const_entry -> UncertainQuantity.t

  (* `asExactOpt e` converts exact rational constant `e` to `SOME ExactQuantity.t`, or `NONE` if irrational or measured. *)
  val asExactOpt : const_entry -> ExactQuantity.t option

  (* ---- Exact 2019 SI Defining Constants ---- *)

  (* Speed of light in vacuum `c = 299792458 m/s` (exact). *)
  val c : UncertainQuantity.t

  (* Planck constant `h = 6.62607015e-34 J*s` (exact). *)
  val h : UncertainQuantity.t

  (* Reduced Planck constant `hbar = h / (2*pi)`. *)
  val hbar : UncertainQuantity.t

  (* Elementary charge `e = 1.602176634e-19 C` (exact). *)
  val eCharge : UncertainQuantity.t

  (* Boltzmann constant `k_B = 1.380649e-23 J/K` (exact). *)
  val kB : UncertainQuantity.t

  (* Avogadro constant `N_A = 6.02214076e23 mol^-1` (exact). *)
  val nA : UncertainQuantity.t

  (* Luminous efficacy `K_cd = 683 lm/W` (exact). *)
  val kCd : UncertainQuantity.t

  (* Caesium-133 hyperfine transition frequency `Delta_nu_Cs = 9192631770 Hz` (exact). *)
  val deltaNuCs : UncertainQuantity.t

  (* ---- Key CODATA 2022 Derived & Measured Constants ---- *)

  (* Newtonian constant of gravitation `G` (CODATA 2022, measured). *)
  val gravG : UncertainQuantity.t

  (* Vacuum electric permittivity `eps_0` (CODATA 2022, measured). *)
  val eps0 : UncertainQuantity.t

  (* Vacuum magnetic permeability `mu_0` (CODATA 2022, measured). *)
  val mu0 : UncertainQuantity.t

  (* Characteristic impedance of vacuum `Z_0 = mu_0 * c`. *)
  val z0 : UncertainQuantity.t

  (* Fine-structure constant `alpha` (dimensionless, CODATA 2022). *)
  val alpha : UncertainQuantity.t

  (* Electron mass `m_e` (CODATA 2022). *)
  val mElectron : UncertainQuantity.t

  (* Proton mass `m_p` (CODATA 2022). *)
  val mProton : UncertainQuantity.t

  (* Neutron mass `m_n` (CODATA 2022). *)
  val mNeutron : UncertainQuantity.t

  (* Muon mass `m_mu` (CODATA 2022). *)
  val mMuon : UncertainQuantity.t

  (* Atomic mass constant `m_u = 1 Da` (CODATA 2022). *)
  val atomicMassUnit : UncertainQuantity.t

  (* Rydberg constant `R_inf` (CODATA 2022). *)
  val rydberg : UncertainQuantity.t

  (* Bohr radius `a_0` (CODATA 2022). *)
  val bohrRadius : UncertainQuantity.t

  (* Hartree energy `E_h` (CODATA 2022). *)
  val hartreeEnergy : UncertainQuantity.t

  (* Stefan-Boltzmann constant `sigma` (exact derived from 2019 SI). *)
  val stefanBoltzmann : UncertainQuantity.t

  (* Molar gas constant `R = N_A * k_B` (exact). *)
  val gasConstantR : UncertainQuantity.t

  (* Faraday constant `F = N_A * e` (exact). *)
  val faraday : UncertainQuantity.t

  (* Bohr magneton `mu_B` (CODATA 2022). *)
  val bohrMagneton : UncertainQuantity.t

  (* Nuclear magneton `mu_N` (CODATA 2022). *)
  val nuclearMagneton : UncertainQuantity.t

  (* Standard acceleration of gravity `g_0 = 9.80665 m/s^2` (exact). *)
  val g0 : UncertainQuantity.t

  (* Standard atmosphere `atm = 101325 Pa` (exact). *)
  val atmStd : UncertainQuantity.t

  (* ---- IAU 2012 / 2015 Nominal Astronomical Constants ---- *)

  (* Exact IAU 2012 Astronomical Unit (`149597870700 m`). *)
  val au : UncertainQuantity.t

  (* Exact parsec (`648000 / pi * AU`). *)
  val parsec : UncertainQuantity.t

  (* Exact Julian light-year (`c * 365.25 d`). *)
  val lightYear : UncertainQuantity.t

  (* IAU 2015 nominal solar mass parameter `GM_sun`. *)
  val gmSun : UncertainQuantity.t

  (* IAU 2015 nominal terrestrial mass parameter `GM_earth`. *)
  val gmEarth : UncertainQuantity.t

  (* IAU 2015 nominal solar equatorial radius `R_sun`. *)
  val solarRadius : UncertainQuantity.t

  (* IAU 2015 nominal solar luminosity `L_sun`. *)
  val solarLuminosity : UncertainQuantity.t
end
