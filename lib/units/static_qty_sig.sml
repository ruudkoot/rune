(* Ergonomic Standard ML '97 compile-time static dimensional layer using
   concrete phantom types (`'d qty` for linear/relative quantities and
   `'d point` for affine absolute scales) across 38 standard SI/engineering
   dimensions, avoiding HM difference-list occurs-check and value-restriction
   hazards while providing curated cross-dimension combinators and lossless
   bridges to dynamic `Quantity.t`.

   Area: Science and engineering *)
signature STATIC_QTY =
sig
  (* ---- Concrete Phantom Dimension Tags ---- *)

  (* Phantom tag for dimensionless scalars (`1`). *)
  type dimensionless
  (* Phantom tag for length (`L`). *)
  type length
  (* Phantom tag for mass (`M`). *)
  type mass
  (* Phantom tag for time (`T`). *)
  type time
  (* Phantom tag for electric current (`I`). *)
  type current
  (* Phantom tag for temperature (`Theta`). *)
  type temp
  (* Phantom tag for amount of substance (`N`). *)
  type amount
  (* Phantom tag for luminous intensity (`J`). *)
  type luminosity
  (* Phantom tag for information capacity (`Info`). *)
  type info
  (* Phantom tag for plane angle (`KindAngle`). *)
  type angle
  (* Phantom tag for solid angle (`KindSolidAngle`). *)
  type solid_angle
  (* Phantom tag for area (`L^2`). *)
  type area
  (* Phantom tag for volume (`L^3`). *)
  type volume
  (* Phantom tag for velocity (`L/T`). *)
  type velocity
  (* Phantom tag for acceleration (`L/T^2`). *)
  type acceleration
  (* Phantom tag for force (`M*L/T^2`). *)
  type force
  (* Phantom tag for energy (`M*L^2/T^2`, `KindEnergy`). *)
  type energy
  (* Phantom tag for torque (`M*L^2/T^2`, `KindTorque`, statically distinct from `energy`). *)
  type torque
  (* Phantom tag for power (`M*L^2/T^3`). *)
  type power
  (* Phantom tag for pressure / stress (`M/(L*T^2)`). *)
  type pressure
  (* Phantom tag for periodic frequency (`1/T`, `KindFrequency`). *)
  type frequency
  (* Phantom tag for angular velocity (`rad/s`, `KindAngularVelocity`). *)
  type angular_vel
  (* Phantom tag for radionuclide activity (`Bq`, `KindActivity`). *)
  type activity
  (* Phantom tag for electric charge (`I*T`). *)
  type charge
  (* Phantom tag for electric potential (`V`). *)
  type voltage
  (* Phantom tag for electric resistance (`ohm`). *)
  type resistance
  (* Phantom tag for electric conductance (`S`). *)
  type conductance
  (* Phantom tag for electric capacitance (`F`). *)
  type capacitance
  (* Phantom tag for inductance (`H`). *)
  type inductance
  (* Phantom tag for magnetic flux (`Wb`). *)
  type magnetic_flux
  (* Phantom tag for magnetic flux density (`T`). *)
  type magnetic_field
  (* Phantom tag for mass density (`M/L^3`). *)
  type density
  (* Phantom tag for linear momentum (`M*L/T`). *)
  type momentum
  (* Phantom tag for dynamic viscosity (`Pa*s`). *)
  type dynamic_viscosity
  (* Phantom tag for entropy / heat capacity (`J/K`). *)
  type entropy
  (* Phantom tag for molar mass (`kg/mol`). *)
  type molar_mass
  (* Phantom tag for molar concentration (`mol/m^3`). *)
  type concentration
  (* Phantom tag for ionizing absorbed dose (`Gy`, `KindAbsorbedDose`). *)
  type absorbed_dose
  (* Phantom tag for ionizing equivalent dose (`Sv`, `KindEquivalentDose`). *)
  type equivalent_dose

  (* ---- Core Phantom Quantity Types ---- *)

  (* Compile-time dimension-checked linear or relative quantity stored in canonical SI base value. *)
  type 'd qty

  (* Compile-time dimension-checked affine absolute point (e.g., `temp point` for `degC`/`degF`/`K`). *)
  type 'd point

  (* Runtime dimension witness tying static phantom `'d` to its canonical `Unit.t` for dynamic bridging. *)
  type 'd dim_tag

  (* ---- Runtime Witness Tags for Dynamic Bridges ---- *)

  (* Tag for `dimensionless` (`SiUnits.one`). *)
  val tagDimensionless : dimensionless dim_tag
  (* Tag for `length` (`SiUnits.meter`). *)
  val tagLength : length dim_tag
  (* Tag for `mass` (`SiUnits.kilogram`). *)
  val tagMass : mass dim_tag
  (* Tag for `time` (`SiUnits.second`). *)
  val tagTime : time dim_tag
  (* Tag for `current` (`SiUnits.ampere`). *)
  val tagCurrent : current dim_tag
  (* Tag for `temp` (`SiUnits.kelvin`). *)
  val tagTemp : temp dim_tag
  (* Tag for `amount` (`SiUnits.mole`). *)
  val tagAmount : amount dim_tag
  (* Tag for `luminosity` (`SiUnits.candela`). *)
  val tagLuminosity : luminosity dim_tag
  (* Tag for `info` (`SiUnits.bit`). *)
  val tagInfo : info dim_tag
  (* Tag for `angle` (`SiUnits.radian`). *)
  val tagAngle : angle dim_tag
  (* Tag for `solid_angle` (`SiUnits.steradian`). *)
  val tagSolidAngle : solid_angle dim_tag
  (* Tag for `area` (`m^2`). *)
  val tagArea : area dim_tag
  (* Tag for `volume` (`m^3`). *)
  val tagVolume : volume dim_tag
  (* Tag for `velocity` (`m/s`). *)
  val tagVelocity : velocity dim_tag
  (* Tag for `acceleration` (`m/s^2`). *)
  val tagAcceleration : acceleration dim_tag
  (* Tag for `force` (`N`). *)
  val tagForce : force dim_tag
  (* Tag for `energy` (`J`). *)
  val tagEnergy : energy dim_tag
  (* Tag for `torque` (`N*m`, `KindTorque`). *)
  val tagTorque : torque dim_tag
  (* Tag for `power` (`W`). *)
  val tagPower : power dim_tag
  (* Tag for `pressure` (`Pa`). *)
  val tagPressure : pressure dim_tag
  (* Tag for `frequency` (`Hz`). *)
  val tagFrequency : frequency dim_tag
  (* Tag for `angular_vel` (`rad/s`). *)
  val tagAngularVel : angular_vel dim_tag
  (* Tag for `activity` (`Bq`). *)
  val tagActivity : activity dim_tag
  (* Tag for `charge` (`C`). *)
  val tagCharge : charge dim_tag
  (* Tag for `voltage` (`V`). *)
  val tagVoltage : voltage dim_tag
  (* Tag for `resistance` (`ohm`). *)
  val tagResistance : resistance dim_tag
  (* Tag for `conductance` (`S`). *)
  val tagConductance : conductance dim_tag
  (* Tag for `capacitance` (`F`). *)
  val tagCapacitance : capacitance dim_tag
  (* Tag for `inductance` (`H`). *)
  val tagInductance : inductance dim_tag
  (* Tag for `magnetic_flux` (`Wb`). *)
  val tagMagneticFlux : magnetic_flux dim_tag
  (* Tag for `magnetic_field` (`T`). *)
  val tagMagneticField : magnetic_field dim_tag
  (* Tag for `density` (`kg/m^3`). *)
  val tagDensity : density dim_tag
  (* Tag for `momentum` (`kg*m/s`). *)
  val tagMomentum : momentum dim_tag
  (* Tag for `dynamic_viscosity` (`Pa*s`). *)
  val tagDynamicViscosity : dynamic_viscosity dim_tag
  (* Tag for `entropy` (`J/K`). *)
  val tagEntropy : entropy dim_tag
  (* Tag for `molar_mass` (`kg/mol`). *)
  val tagMolarMass : molar_mass dim_tag
  (* Tag for `concentration` (`mol/m^3`). *)
  val tagConcentration : concentration dim_tag
  (* Tag for `absorbed_dose` (`Gy`). *)
  val tagAbsorbedDose : absorbed_dose dim_tag
  (* Tag for `equivalent_dose` (`Sv`). *)
  val tagEquivalentDose : equivalent_dose dim_tag

  (* ---- Polymorphic Same-Dimension Operations ---- *)

  (* `zero ()` returns the zero quantity `0.0` at any linear dimension `'d`. *)
  val zero : unit -> 'd qty

  (* `add (a, b)` sums two quantities of identical static dimension `'d`. *)
  val add : 'd qty * 'd qty -> 'd qty

  (* `sub (a, b)` subtracts two quantities of identical static dimension `'d`. *)
  val sub : 'd qty * 'd qty -> 'd qty

  (* `neg a` negates `a`. *)
  val neg : 'd qty -> 'd qty

  (* `abs a` takes the absolute value of `a`. *)
  val abs : 'd qty -> 'd qty

  (* `scale (k, a)` multiplies `a` by dimensionless `real` scalar `k`. *)
  val scale : real * 'd qty -> 'd qty

  (* `ratio (a, b)` returns the dimensionless ratio `a / b` of two identically dimensioned quantities. *)
  val ratio : 'd qty * 'd qty -> real

  (* `compare (a, b)` orders two identically dimensioned quantities. *)
  val compare : 'd qty * 'd qty -> order

  (* `min (a, b)` returns the smaller of `a` and `b`. *)
  val min : 'd qty * 'd qty -> 'd qty

  (* `max (a, b)` returns the larger of `a` and `b`. *)
  val max : 'd qty * 'd qty -> 'd qty

  (* `clamp {lo, hi} x` clamps `x` into `[lo, hi]`. *)
  val clamp : {lo : 'd qty, hi : 'd qty} -> 'd qty -> 'd qty

  (* `lerp (a, b, t)` linearly interpolates `a + t * (b - a)`. *)
  val lerp : 'd qty * 'd qty * real -> 'd qty

  (* `sum xs` returns the compensated sum of `xs`. *)
  val sum : 'd qty list -> 'd qty

  (* `mean xs` returns the arithmetic mean of non-empty `xs`. *)
  val mean : 'd qty list -> 'd qty

  (* `close {relTol, absTol} (a, b)` checks tolerance agreement in canonical base units. *)
  val close : {relTol : real, absTol : real} -> 'd qty * 'd qty -> bool

  (* ---- Affine Point Operations ---- *)

  (* `pointAdd (p, d)` shifts affine point `p` by relative displacement `d` of matching phantom `'d`. *)
  val pointAdd : 'd point * 'd qty -> 'd point

  (* `pointSub (p1, p2)` computes the relative displacement `p1 - p2` between two affine points. *)
  val pointSub : 'd point * 'd point -> 'd qty

  (* `pointCompare (p1, p2)` orders two affine points of dimension `'d`. *)
  val pointCompare : 'd point * 'd point -> order

  (* `pointMin (p1, p2)` returns the lower of `p1` and `p2`. *)
  val pointMin : 'd point * 'd point -> 'd point

  (* `pointMax (p1, p2)` returns the higher of `p1` and `p2`. *)
  val pointMax : 'd point * 'd point -> 'd point

  (* ---- Ergonomic Typed Constructors & Extractors ---- *)

  (* `meters x` and `inMeters q` construct and extract lengths in metres. *)
  val meters : real -> length qty
  val inMeters : length qty -> real

  (* `kilometers x` and `inKilometers q` construct and extract lengths in kilometres. *)
  val kilometers : real -> length qty
  val inKilometers : length qty -> real

  (* `feet x` and `inFeet q` construct and extract lengths in international feet. *)
  val feet : real -> length qty
  val inFeet : length qty -> real

  (* `inches x` and `inInches q` construct and extract lengths in international inches. *)
  val inches : real -> length qty
  val inInches : length qty -> real

  (* `miles x` and `inMiles q` construct and extract lengths in statute miles. *)
  val miles : real -> length qty
  val inMiles : length qty -> real

  (* `kilograms x` and `inKilograms q` construct and extract masses in kilograms. *)
  val kilograms : real -> mass qty
  val inKilograms : mass qty -> real

  (* `grams x` and `inGrams q` construct and extract masses in grams. *)
  val grams : real -> mass qty
  val inGrams : mass qty -> real

  (* `pounds x` and `inPounds q` construct and extract masses in avoirdupois pounds. *)
  val pounds : real -> mass qty
  val inPounds : mass qty -> real

  (* `seconds x` and `inSeconds q` construct and extract durations in seconds. *)
  val seconds : real -> time qty
  val inSeconds : time qty -> real

  (* `minutes x` and `inMinutes q` construct and extract durations in minutes. *)
  val minutes : real -> time qty
  val inMinutes : time qty -> real

  (* `hours x` and `inHours q` construct and extract durations in hours. *)
  val hours : real -> time qty
  val inHours : time qty -> real

  (* `kelvinPoint x` and `inKelvin p` construct and extract absolute temperatures in kelvins. *)
  val kelvinPoint : real -> temp point
  val inKelvin : temp point -> real

  (* `celsiusPoint x` and `inCelsius p` construct and extract absolute temperatures in degrees Celsius. *)
  val celsiusPoint : real -> temp point
  val inCelsius : temp point -> real

  (* `fahrenheitPoint x` and `inFahrenheit p` construct and extract absolute temperatures in degrees Fahrenheit. *)
  val fahrenheitPoint : real -> temp point
  val inFahrenheit : temp point -> real

  (* `kelvinDelta x` and `inKelvinDelta d` construct and extract relative temperature intervals in kelvins/Celsius. *)
  val kelvinDelta : real -> temp qty
  val inKelvinDelta : temp qty -> real

  (* `fahrenheitDelta x` and `inFahrenheitDelta d` construct and extract relative temperature intervals in degrees Fahrenheit. *)
  val fahrenheitDelta : real -> temp qty
  val inFahrenheitDelta : temp qty -> real

  (* `radians x` and `inRadians a` construct and extract plane angles in radians. *)
  val radians : real -> angle qty
  val inRadians : angle qty -> real

  (* `degrees x` and `inDegrees a` construct and extract plane angles in degrees. *)
  val degrees : real -> angle qty
  val inDegrees : angle qty -> real

  (* `metersPerSec x` and `inMetersPerSec v` construct and extract speeds in m/s. *)
  val metersPerSec : real -> velocity qty
  val inMetersPerSec : velocity qty -> real

  (* `kmPerHour x` and `inKmPerHour v` construct and extract speeds in km/h. *)
  val kmPerHour : real -> velocity qty
  val inKmPerHour : velocity qty -> real

  (* `milesPerHour x` and `inMilesPerHour v` construct and extract speeds in mph. *)
  val milesPerHour : real -> velocity qty
  val inMilesPerHour : velocity qty -> real

  (* `metersPerSec2 x` and `inMetersPerSec2 a` construct and extract accelerations in m/s^2. *)
  val metersPerSec2 : real -> acceleration qty
  val inMetersPerSec2 : acceleration qty -> real

  (* `newtons x` and `inNewtons f` construct and extract forces in newtons. *)
  val newtons : real -> force qty
  val inNewtons : force qty -> real

  (* `joules x` and `inJoules e` construct and extract energies in joules. *)
  val joules : real -> energy qty
  val inJoules : energy qty -> real

  (* `newtonMeters x` and `inNewtonMeters tau` construct and extract torques in N*m (distinct from energy). *)
  val newtonMeters : real -> torque qty
  val inNewtonMeters : torque qty -> real

  (* `watts x` and `inWatts p` construct and extract powers in watts. *)
  val watts : real -> power qty
  val inWatts : power qty -> real

  (* `pascals x` and `inPascals p` construct and extract pressures in pascals. *)
  val pascals : real -> pressure qty
  val inPascals : pressure qty -> real

  (* `bars x` and `inBars p` construct and extract pressures in bar. *)
  val bars : real -> pressure qty
  val inBars : pressure qty -> real

  (* `psi x` and `inPsi p` construct and extract pressures in psi. *)
  val psi : real -> pressure qty
  val inPsi : pressure qty -> real

  (* `hertz x` and `inHertz f` construct and extract periodic frequencies in Hz. *)
  val hertz : real -> frequency qty
  val inHertz : frequency qty -> real

  (* `amperes x` and `inAmperes i` construct and extract currents in amperes. *)
  val amperes : real -> current qty
  val inAmperes : current qty -> real

  (* `volts x` and `inVolts v` construct and extract electric potentials in volts. *)
  val volts : real -> voltage qty
  val inVolts : voltage qty -> real

  (* `ohms x` and `inOhms r` construct and extract resistances in ohms. *)
  val ohms : real -> resistance qty
  val inOhms : resistance qty -> real

  (* `bytes x` and `inBytes b` construct and extract data sizes in bytes. *)
  val bytes : real -> info qty
  val inBytes : info qty -> real

  (* `kibibytes x` and `inKibibytes b` construct and extract data sizes in KiB. *)
  val kibibytes : real -> info qty
  val inKibibytes : info qty -> real

  (* ---- Curated Cross-Dimension Physics & Engineering Combinators ---- *)

  (* `areaFromLengths (w, h)` computes area `w * h`. *)
  val areaFromLengths : length qty * length qty -> area qty

  (* `volumeFromAreaLength (a, h)` computes volume `a * h`. *)
  val volumeFromAreaLength : area qty * length qty -> volume qty

  (* `velocityFromLengthTime (d, t)` computes velocity `d / t`. *)
  val velocityFromLengthTime : length qty * time qty -> velocity qty

  (* `lengthFromVelocityTime (v, t)` computes distance `v * t`. *)
  val lengthFromVelocityTime : velocity qty * time qty -> length qty

  (* `timeFromLengthVelocity (d, v)` computes travel time `d / v`. *)
  val timeFromLengthVelocity : length qty * velocity qty -> time qty

  (* `accelFromVelocityTime (dv, t)` computes acceleration `dv / t`. *)
  val accelFromVelocityTime : velocity qty * time qty -> acceleration qty

  (* `velocityFromAccelTime (a, t)` computes velocity change `a * t`. *)
  val velocityFromAccelTime : acceleration qty * time qty -> velocity qty

  (* `forceFromMassAccel (m, a)` computes Newton's second law `F = m * a`. *)
  val forceFromMassAccel : mass qty * acceleration qty -> force qty

  (* `accelFromForceMass (f, m)` computes `a = F / m`. *)
  val accelFromForceMass : force qty * mass qty -> acceleration qty

  (* `energyFromForceLength (f, d)` computes mechanical work `W = F * d`. *)
  val energyFromForceLength : force qty * length qty -> energy qty

  (* `torqueFromForceLength (f, r)` computes torque `tau = F * r` (distinct static type from `energy`). *)
  val torqueFromForceLength : force qty * length qty -> torque qty

  (* `powerFromEnergyTime (e, t)` computes `P = E / t`. *)
  val powerFromEnergyTime : energy qty * time qty -> power qty

  (* `energyFromPowerTime (p, t)` computes `E = P * t`. *)
  val energyFromPowerTime : power qty * time qty -> energy qty

  (* `pressureFromForceArea (f, a)` computes `p = F / A`. *)
  val pressureFromForceArea : force qty * area qty -> pressure qty

  (* `forceFromPressureArea (p, a)` computes `F = p * A`. *)
  val forceFromPressureArea : pressure qty * area qty -> force qty

  (* `densityFromMassVolume (m, v)` computes `rho = m / V`. *)
  val densityFromMassVolume : mass qty * volume qty -> density qty

  (* `massFromDensityVolume (rho, v)` computes `m = rho * V`. *)
  val massFromDensityVolume : density qty * volume qty -> mass qty

  (* `momentumFromMassVelocity (m, v)` computes `p = m * v`. *)
  val momentumFromMassVelocity : mass qty * velocity qty -> momentum qty

  (* `freqFromPeriod t` computes `f = 1 / T`. *)
  val freqFromPeriod : time qty -> frequency qty

  (* `periodFromFreq f` computes `T = 1 / f`. *)
  val periodFromFreq : frequency qty -> time qty

  (* `angularVelFromAngleTime (theta, t)` computes `omega = theta / t`. *)
  val angularVelFromAngleTime : angle qty * time qty -> angular_vel qty

  (* `voltageFromCurrentResistance (i, r)` computes Ohm's law `V = I * R`. *)
  val voltageFromCurrentResistance : current qty * resistance qty -> voltage qty

  (* `powerFromVoltageCurrent (v, i)` computes electrical power `P = V * I`. *)
  val powerFromVoltageCurrent : voltage qty * current qty -> power qty

  (* `chargeFromCurrentTime (i, t)` computes electric charge `Q = I * t`. *)
  val chargeFromCurrentTime : current qty * time qty -> charge qty

  (* `kineticEnergy (m, v)` computes `0.5 * m * v^2`. *)
  val kineticEnergy : mass qty * velocity qty -> energy qty

  (* `potentialEnergy (m, g, h)` computes gravitational potential energy `m * g * h`. *)
  val potentialEnergy : mass qty * acceleration qty * length qty -> energy qty

  (* `sinAngle a` computes `sin(a)` from a typed `angle qty`. *)
  val sinAngle : angle qty -> real

  (* `cosAngle a` computes `cos(a)` from a typed `angle qty`. *)
  val cosAngle : angle qty -> real

  (* `tanAngle a` computes `tan(a)` from a typed `angle qty`. *)
  val tanAngle : angle qty -> real

  (* `atan2Same (y, x)` computes `atan2(y, x)` as an `angle qty` for two quantities of identical static dimension `'d`. *)
  val atan2Same : 'd qty * 'd qty -> angle qty

  (* ---- Lossless Dynamic `Quantity` Bridges ---- *)

  (* `tagUnit tag` returns the canonical SI `Unit.t` associated with witness `tag`. *)
  val tagUnit : 'd dim_tag -> Unit.t

  (* `toDyn tag q` converts static `q` into a dynamic `Quantity.t` in `tagUnit tag`. *)
  val toDyn : 'd dim_tag -> 'd qty -> Quantity.t

  (* `fromDyn tag q` validates dynamic `q` against `tagUnit tag` and wraps it as a static `'d qty`. *)
  val fromDyn : 'd dim_tag -> Quantity.t -> 'd qty

  (* `pointToDyn tag p` converts static affine point `p` to dynamic `Quantity.point`. *)
  val pointToDyn : 'd dim_tag -> 'd point -> Quantity.point

  (* `pointFromDyn tag p` validates dynamic `p` against `tagUnit tag` and wraps it as `'d point`. *)
  val pointFromDyn : 'd dim_tag -> Quantity.point -> 'd point
end
