(* Ergonomic pre-constructed `Unit.t` constants across all 13 unit systems
   plus lossless `lib/calendar` temporal bridges.

   Includes SI 2019, CGS/Gaussian/ESU/EMU, Imperial, US Customary, Nautical,
   Astronomical, Atomic/Hartree, Planck, Typography/CSS, IEC binary, affine
   temperatures, and logarithmic scales.

   Area: Science and engineering *)
signature SI_UNITS =
sig
  (* ---- SI Base & Coherent Derived Units ---- *)

  (* Dimensionless unity `1`. *)
  val one : Unit.t

  (* Percentage `%` (`1/100`). *)
  val percent : Unit.t

  (* Parts per million `ppm` (`10^-6`). *)
  val ppm : Unit.t

  (* Parts per billion `ppb` (`10^-9`). *)
  val ppb : Unit.t

  (* SI base unit of length: metre (`m`). *)
  val meter : Unit.t

  (* SI base unit of mass: kilogram (`kg`). *)
  val kilogram : Unit.t

  (* Gram (`g = 10^-3 kg`). *)
  val gram : Unit.t

  (* Metric tonne (`t = 1000 kg`). *)
  val tonne : Unit.t

  (* SI base unit of time: second (`s`). *)
  val second : Unit.t

  (* SI base unit of electric current: ampere (`A`). *)
  val ampere : Unit.t

  (* SI base unit of thermodynamic temperature: kelvin (`K`). *)
  val kelvin : Unit.t

  (* SI base unit of amount of substance: mole (`mol`). *)
  val mole : Unit.t

  (* SI base unit of luminous intensity: candela (`cd`). *)
  val candela : Unit.t

  (* Plane angle radian (`rad`, `KindAngle`). *)
  val radian : Unit.t

  (* Solid angle steradian (`sr`, `KindSolidAngle`). *)
  val steradian : Unit.t

  (* Plane angle degree (`deg = pi/180 rad`, `KindAngle`). *)
  val degree : Unit.t

  (* Plane angle arcminute (`arcmin = deg/60`, `KindAngle`). *)
  val arcmin : Unit.t

  (* Plane angle arcsecond (`arcsec = deg/3600`, `KindAngle`). *)
  val arcsec : Unit.t

  (* Full revolution / turn (`turn = 2*pi rad`, `KindAngle`). *)
  val turn : Unit.t

  (* Gradian (`gon = pi/200 rad`, `KindAngle`). *)
  val gradian : Unit.t

  (* Frequency hertz (`Hz`, `KindFrequency`). *)
  val hertz : Unit.t

  (* Force newton (`N = kg*m/s^2`). *)
  val newton : Unit.t

  (* Pressure pascal (`Pa = N/m^2`). *)
  val pascal : Unit.t

  (* Energy joule (`J = N*m`, `KindEnergy`). *)
  val joule : Unit.t

  (* Torque newton-metre (`N*m`, `KindTorque`, distinct from `joule`). *)
  val newtonMeter : Unit.t

  (* Power watt (`W = J/s`). *)
  val watt : Unit.t

  (* Electric charge coulomb (`C = A*s`). *)
  val coulomb : Unit.t

  (* Electric potential volt (`V = W/A`). *)
  val volt : Unit.t

  (* Capacitance farad (`F = C/V`). *)
  val farad : Unit.t

  (* Resistance ohm (`ohm = V/A`). *)
  val ohm : Unit.t

  (* Conductance siemens (`S = 1/ohm`). *)
  val siemens : Unit.t

  (* Magnetic flux weber (`Wb = V*s`). *)
  val weber : Unit.t

  (* Magnetic flux density tesla (`T = Wb/m^2`). *)
  val tesla : Unit.t

  (* Inductance henry (`H = Wb/A`). *)
  val henry : Unit.t

  (* Luminous flux lumen (`lm = cd*sr`). *)
  val lumen : Unit.t

  (* Illuminance lux (`lx = lm/m^2`). *)
  val lux : Unit.t

  (* Radionuclide activity becquerel (`Bq`, `KindActivity`). *)
  val becquerel : Unit.t

  (* Absorbed radiation dose gray (`Gy`, `KindAbsorbedDose`). *)
  val gray : Unit.t

  (* Equivalent radiation dose sievert (`Sv`, `KindEquivalentDose`). *)
  val sievert : Unit.t

  (* Catalytic activity katal (`kat = mol/s`). *)
  val katal : Unit.t

  (* ---- Common SI Multiples & Non-SI Accepted Units ---- *)

  (* Kilometre (`km = 1000 m`). *)
  val kilometer : Unit.t

  (* Centimetre (`cm = 10^-2 m`). *)
  val centimeter : Unit.t

  (* Millimetre (`mm = 10^-3 m`). *)
  val millimeter : Unit.t

  (* Micrometre (`um = 10^-6 m`). *)
  val micrometer : Unit.t

  (* Nanometre (`nm = 10^-9 m`). *)
  val nanometer : Unit.t

  (* Angstrom (`A = 10^-10 m`). *)
  val angstrom : Unit.t

  (* Millisecond (`ms = 10^-3 s`). *)
  val millisecond : Unit.t

  (* Microsecond (`us = 10^-6 s`). *)
  val microsecond : Unit.t

  (* Nanosecond (`ns = 10^-9 s`). *)
  val nanosecond : Unit.t

  (* Minute (`min = 60 s`). *)
  val minute : Unit.t

  (* Hour (`h = 3600 s`). *)
  val hour : Unit.t

  (* Day (`d = 86400 s`). *)
  val day : Unit.t

  (* Week (`wk = 7 d`). *)
  val week : Unit.t

  (* Julian year (`a_j = 365.25 d`). *)
  val julianYear : Unit.t

  (* Litre (`L = 10^-3 m^3`). *)
  val liter : Unit.t

  (* Millilitre (`mL = 10^-6 m^3`). *)
  val milliliter : Unit.t

  (* Hectare (`ha = 10^4 m^2`). *)
  val hectare : Unit.t

  (* Bar (`bar = 10^5 Pa`). *)
  val bar : Unit.t

  (* Standard atmosphere (`atm = 101325 Pa`). *)
  val atm : Unit.t

  (* Torr (`Torr = 101325/760 Pa`). *)
  val torr : Unit.t

  (* Millimetre of mercury (`mmHg = 133.322387415 Pa`). *)
  val mmHg : Unit.t

  (* Exact 2019 SI electronvolt (`eV = 1.602176634e-19 J`). *)
  val electronVolt : Unit.t

  (* Unified atomic mass unit / dalton (`Da` / `u`, CODATA 2022 measured). *)
  val dalton : Unit.t

  (* Barn nuclear cross-section (`b = 10^-28 m^2`). *)
  val barn : Unit.t

  (* Kilowatt-hour (`kWh = 3.6e6 J`). *)
  val kilowattHour : Unit.t

  (* ---- Affine Temperatures & Relative Temperature Deltas ---- *)

  (* Affine Celsius temperature scale (`degC = K - 273.15`). *)
  val degC : Unit.t

  (* Affine Fahrenheit temperature scale (`degF = (5/9) K - 459.67/1.8`). *)
  val degF : Unit.t

  (* Linear Rankine absolute temperature scale (`degR = (5/9) K`). *)
  val degR : Unit.t

  (* Linear Celsius / Kelvin temperature interval (`delta_degC = K`). *)
  val deltaDegC : Unit.t

  (* Linear Fahrenheit / Rankine temperature interval (`delta_degF = (5/9) K`). *)
  val deltaDegF : Unit.t

  (* ---- Logarithmic & Non-Linear Scales ---- *)

  (* Decibel power ratio (`dB`, `10 * log10(P / P_0)`). *)
  val decibel : Unit.t

  (* Power level relative to 1 mW (`dBm`). *)
  val dBm : Unit.t

  (* Power level relative to 1 W (`dBW`). *)
  val dBW : Unit.t

  (* Voltage level relative to 1 V (`dBV`, `20 * log10(V / 1 V)`). *)
  val dBV : Unit.t

  (* Sound pressure level relative to 20 uPa (`dBSPL`). *)
  val dBSPL : Unit.t

  (* Neper natural-logarithmic ratio (`Np`). *)
  val neper : Unit.t

  (* Bel base-10 logarithmic ratio (`B`). *)
  val bel : Unit.t

  (* Acidity / hydrogen-ion scale (`pH = -log10([H+] / (1 mol/L))`). *)
  val pH : Unit.t

  (* Base-2 frequency ratio octave (`oct`). *)
  val octave : Unit.t

  (* Base-10 ratio decade (`dec`). *)
  val decade : Unit.t

  (* ---- CGS, ESU, EMU & Gaussian Units ---- *)

  (* CGS force dyne (`dyn = 10^-5 N`). *)
  val dyne : Unit.t

  (* CGS energy erg (`erg = 10^-7 J`). *)
  val erg : Unit.t

  (* CGS dynamic viscosity poise (`P = 0.1 Pa*s`). *)
  val poise : Unit.t

  (* CGS kinematic viscosity stokes (`St = 10^-4 m^2/s`). *)
  val stokes : Unit.t

  (* CGS-EMU magnetic flux density gauss (`G = 10^-4 T`). *)
  val gauss : Unit.t

  (* CGS-EMU magnetic flux maxwell (`Mx = 10^-8 Wb`). *)
  val maxwell : Unit.t

  (* CGS-EMU magnetic field strength oersted (`Oe = 1000/(4*pi) A/m`). *)
  val oersted : Unit.t

  (* CGS-ESU / Gaussian electric charge statcoulomb / franklin (`statC`, fractional exponents `g^(1/2)*cm^(3/2)/s`). *)
  val statCoulomb : Unit.t

  (* CGS-EMU electric current abampere / biot (`abA = 10 A`). *)
  val abAmpere : Unit.t

  (* ---- Imperial, US Customary & Nautical Units ---- *)

  (* International inch (`in = 254/10000 m`). *)
  val inch : Unit.t

  (* International foot (`ft = 3048/10000 m`). *)
  val foot : Unit.t

  (* US Survey foot (`us_ft = 1200/3937 m`). *)
  val usSurveyFoot : Unit.t

  (* International yard (`yd = 3 ft`). *)
  val yard : Unit.t

  (* International statute mile (`mi = 5280 ft`). *)
  val mile : Unit.t

  (* International nautical mile (`nmi = 1852 m`). *)
  val nauticalMile : Unit.t

  (* Nautical speed knot (`kt = nmi/h`). *)
  val knot : Unit.t

  (* International acre (`acre = 43560 ft^2`). *)
  val acre : Unit.t

  (* International avoirdupois pound (`lb = 45359237/100000000 kg`). *)
  val pound : Unit.t

  (* International avoirdupois ounce (`oz = lb/16`). *)
  val ounce : Unit.t

  (* Troy ounce (`ozt = 311034768/10000000000 kg`). *)
  val troyOunce : Unit.t

  (* Pound-force (`lbf = lb * g0`). *)
  val poundForce : Unit.t

  (* Pound-force per square inch (`psi = lbf / in^2`). *)
  val psi : Unit.t

  (* US liquid gallon (`gal_us = 231 in^3`). *)
  val gallonUs : Unit.t

  (* UK Imperial gallon (`gal_uk = 454609/100000000 m^3`). *)
  val gallonUk : Unit.t

  (* International Table calorie (`cal_IT = 4.1868 J`). *)
  val calorieIt : Unit.t

  (* Thermochemical calorie (`cal_th = 4.184 J`). *)
  val calorieTh : Unit.t

  (* International Table British thermal unit (`Btu_IT = 1055.05585262 J`). *)
  val btuIt : Unit.t

  (* Mechanical horsepower (`hp = 550 ft*lbf/s`). *)
  val horsepower : Unit.t

  (* ---- Astronomical, Atomic/Planck, Typography & Information Units ---- *)

  (* Exact IAU 2012 Astronomical Unit (`AU = 149597870700 m`). *)
  val au : Unit.t

  (* Exact Julian light-year (`ly = c * 365.25 d`). *)
  val lightYear : Unit.t

  (* Exact parsec (`pc = 648000/pi AU`). *)
  val parsec : Unit.t

  (* Jansky spectral flux density (`Jy = 10^-26 W/(m^2*Hz)`). *)
  val jansky : Unit.t

  (* Atomic length Bohr radius (`a_0`). *)
  val bohr : Unit.t

  (* Atomic energy Hartree (`E_h`). *)
  val hartree : Unit.t

  (* Desktop-publishing PostScript point (`pt = in/72`). *)
  val typographicPoint : Unit.t

  (* PostScript pica (`pc_typo = 12 pt`). *)
  val pica : Unit.t

  (* CSS reference pixel (`px = in/96`). *)
  val cssPixel : Unit.t

  (* Information bit (`bit`). *)
  val bit : Unit.t

  (* Information byte (`B = 8 bit`). *)
  val byte : Unit.t

  (* IEC kibibyte (`KiB = 1024 B`). *)
  val kibibyte : Unit.t

  (* IEC mebibyte (`MiB = 1024^2 B`). *)
  val mebibyte : Unit.t

  (* IEC gibibyte (`GiB = 1024^3 B`). *)
  val gibibyte : Unit.t

  (* IEC tebibyte (`TiB = 1024^4 B`). *)
  val tebibyte : Unit.t

  (* SI kilobyte (`kB = 1000 B`). *)
  val kilobyte : Unit.t

  (* SI megabyte (`MB = 10^6 B`). *)
  val megabyte : Unit.t

  (* SI gigabyte (`GB = 10^9 B`). *)
  val gigabyte : Unit.t

  (* SI terabyte (`TB = 10^12 B`). *)
  val terabyte : Unit.t

  (* ---- `lib/calendar` Bridges ---- *)

  (* `fromDuration d` converts an exact `DateTime.duration` into an `ExactQuantity.t` in seconds (exact nanosecond fraction). *)
  val fromDuration : DateTime.duration -> ExactQuantity.t

  (* `fromDurationReal d` converts `DateTime.duration` into a `Quantity.t` in seconds. *)
  val fromDurationReal : DateTime.duration -> Quantity.t

  (* `toDuration q` converts a time `Quantity.t` to `DateTime.duration` rounded to nearest nanosecond. *)
  val toDuration : Quantity.t -> DateTime.duration

  (* `toDurationExact q` converts an exact rational time `ExactQuantity.t` to `DateTime.duration` (rounded half-to-even at 1 ns). *)
  val toDurationExact : ExactQuantity.t -> DateTime.duration
end
