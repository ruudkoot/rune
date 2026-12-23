(* Ergonomic Standard ML '97 compile-time static dimensional layer using
   concrete phantom types (`'d qty` for linear/relative quantities and
   `'d point` for affine absolute scales) across 38 standard SI/engineering
   dimensions, avoiding HM difference-list occurs-check and value-restriction
   hazards while providing curated cross-dimension combinators and lossless
   bridges to dynamic `Quantity.t`.

   Implements: STATIC_QTY *)
structure StaticQty :> STATIC_QTY =
struct
  (* ---- Concrete Phantom Dimension Tags ---- *)

  type dimensionless = unit
  type length = unit
  type mass = unit
  type time = unit
  type current = unit
  type temp = unit
  type amount = unit
  type luminosity = unit
  type info = unit
  type angle = unit
  type solid_angle = unit
  type area = unit
  type volume = unit
  type velocity = unit
  type acceleration = unit
  type force = unit
  type energy = unit
  type torque = unit
  type power = unit
  type pressure = unit
  type frequency = unit
  type angular_vel = unit
  type activity = unit
  type charge = unit
  type voltage = unit
  type resistance = unit
  type conductance = unit
  type capacitance = unit
  type inductance = unit
  type magnetic_flux = unit
  type magnetic_field = unit
  type density = unit
  type momentum = unit
  type dynamic_viscosity = unit
  type entropy = unit
  type molar_mass = unit
  type concentration = unit
  type absorbed_dose = unit
  type equivalent_dose = unit

  (* ---- Core Phantom Quantity Types ---- *)

  type 'd qty = real
  type 'd point = real
  type 'd dim_tag = Unit.t

  (* ---- Internal Helpers ---- *)

  fun ensureFinite (opName : string, x : real) : real =
    if Real.isFinite x then x
    else UnitError.fail (UnitError.Overflow, opName ^ " produced non-finite value")

  fun divChecked (opName : string, a : real, b : real) : real =
    if Real.== (b, 0.0) then
      UnitError.fail (UnitError.Overflow, "Division by zero in " ^ opName)
    else
      ensureFinite (opName, a / b)

  val meter2 = Unit.pow (SiUnits.meter, 2)
  val meter3 = Unit.pow (SiUnits.meter, 3)
  val sec2 = Unit.pow (SiUnits.second, 2)

  (* ---- Runtime Witness Tags for Dynamic Bridges ---- *)

  val tagDimensionless = SiUnits.one
  val tagLength = SiUnits.meter
  val tagMass = SiUnits.kilogram
  val tagTime = SiUnits.second
  val tagCurrent = SiUnits.ampere
  val tagTemp = SiUnits.kelvin
  val tagAmount = SiUnits.mole
  val tagLuminosity = SiUnits.candela
  val tagInfo = SiUnits.bit
  val tagAngle = SiUnits.radian
  val tagSolidAngle = SiUnits.steradian
  val tagArea = meter2
  val tagVolume = meter3
  val tagVelocity = Unit.divOp (SiUnits.meter, SiUnits.second)
  val tagAcceleration = Unit.divOp (SiUnits.meter, sec2)
  val tagForce = SiUnits.newton
  val tagEnergy = SiUnits.joule
  val tagTorque = SiUnits.newtonMeter
  val tagPower = SiUnits.watt
  val tagPressure = SiUnits.pascal
  val tagFrequency = SiUnits.hertz
  val tagAngularVel =
    Unit.withKind (Dimension.KindAngularVelocity, Unit.divOp (SiUnits.radian, SiUnits.second))
  val tagActivity = SiUnits.becquerel
  val tagCharge = SiUnits.coulomb
  val tagVoltage = SiUnits.volt
  val tagResistance = SiUnits.ohm
  val tagConductance = SiUnits.siemens
  val tagCapacitance = SiUnits.farad
  val tagInductance = SiUnits.henry
  val tagMagneticFlux = SiUnits.weber
  val tagMagneticField = SiUnits.tesla
  val tagDensity = Unit.divOp (SiUnits.kilogram, meter3)
  val tagMomentum = Unit.divOp (Unit.mul (SiUnits.kilogram, SiUnits.meter), SiUnits.second)
  val tagDynamicViscosity = Unit.mul (SiUnits.pascal, SiUnits.second)
  val tagEntropy = Unit.divOp (SiUnits.joule, SiUnits.kelvin)
  val tagMolarMass = Unit.divOp (SiUnits.kilogram, SiUnits.mole)
  val tagConcentration = Unit.divOp (SiUnits.mole, meter3)
  val tagAbsorbedDose = SiUnits.gray
  val tagEquivalentDose = SiUnits.sievert

  (* ---- Polymorphic Same-Dimension Operations ---- *)

  fun zero () = 0.0
  fun add (a, b) = ensureFinite ("StaticQty.add", a + b)
  fun sub (a, b) = ensureFinite ("StaticQty.sub", a - b)
  fun neg a = ensureFinite ("StaticQty.neg", ~a)
  fun abs a = Real.abs a

  fun scale (k, a) =
    let
      val _ = ensureFinite ("StaticQty.scale", k)
    in
      ensureFinite ("StaticQty.scale", k * a)
    end

  fun ratio (a, b) = divChecked ("StaticQty.ratio", a, b)
  fun compare (a, b) = Real.compare (a, b)
  fun min (a : real, b : real) = if a <= b then a else b
  fun max (a : real, b : real) = if a >= b then a else b

  fun clamp {lo : real, hi : real} (x : real) =
    if lo > hi then
      UnitError.fail (UnitError.InvalidArgument, "StaticQty.clamp requires lo <= hi")
    else if x < lo then lo
    else if x > hi then hi
    else x

  fun lerp (a, b, t) =
    let
      val _ = ensureFinite ("StaticQty.lerp", t)
    in
      ensureFinite ("StaticQty.lerp", a + t * (b - a))
    end

  fun sum xs =
    let
      fun step (x, (s, c)) =
        let
          val t = s + x
          val c' =
            if Real.abs s >= Real.abs x then c + ((s - t) + x)
            else c + ((x - t) + s)
        in
          (t, c')
        end
      val (s, c) = List.foldl step (0.0, 0.0) xs
    in
      ensureFinite ("StaticQty.sum", s + c)
    end

  fun mean xs =
    if List.null xs then
      UnitError.fail (UnitError.InvalidArgument, "StaticQty.mean requires non-empty list")
    else
      ensureFinite ("StaticQty.mean", sum xs / Real.fromInt (List.length xs))

  fun close {relTol, absTol} (a, b) =
    if not (Real.isFinite relTol) orelse relTol < 0.0
       orelse not (Real.isFinite absTol) orelse absTol < 0.0 then
      UnitError.fail (UnitError.InvalidArgument, "Tolerances must be finite and non-negative")
    else
      let
        val diff = Real.abs (a - b)
        val bound = Real.max (absTol, relTol * Real.max (Real.abs a, Real.abs b))
      in
        Real.isFinite diff andalso diff <= bound
      end

  (* ---- Affine Point Operations ---- *)

  fun pointAdd (p, d) = ensureFinite ("StaticQty.pointAdd", p + d)
  fun pointSub (p1, p2) = ensureFinite ("StaticQty.pointSub", p1 - p2)
  fun pointCompare (p1, p2) = Real.compare (p1, p2)
  fun pointMin (p1 : real, p2 : real) = if p1 <= p2 then p1 else p2
  fun pointMax (p1 : real, p2 : real) = if p1 >= p2 then p1 else p2

  (* ---- Conversion Factors (derived from `SiUnits`) ---- *)

  val ftToM = UnitConvert.convertReal {src = SiUnits.foot, dst = SiUnits.meter, value = 1.0}
  val inToM = UnitConvert.convertReal {src = SiUnits.inch, dst = SiUnits.meter, value = 1.0}
  val miToM = UnitConvert.convertReal {src = SiUnits.mile, dst = SiUnits.meter, value = 1.0}
  val lbToKg = UnitConvert.convertReal {src = SiUnits.pound, dst = SiUnits.kilogram, value = 1.0}
  val degToRad = Math.pi / 180.0
  val mphToMps = miToM / 3600.0
  val psiToPa = UnitConvert.convertReal {src = SiUnits.psi, dst = SiUnits.pascal, value = 1.0}
  val degFDeltaToK = 5.0 / 9.0
  val kelvinZeroCelsius = 273.15
  val kelvinZeroFahrenheit = 459.67 * (5.0 / 9.0)

  (* ---- Ergonomic Typed Constructors & Extractors ---- *)

  fun meters x = ensureFinite ("StaticQty.meters", x)
  fun inMeters q = q

  fun kilometers x = ensureFinite ("StaticQty.kilometers", x * 1000.0)
  fun inKilometers q = q / 1000.0

  fun feet x = ensureFinite ("StaticQty.feet", x * ftToM)
  fun inFeet q = q / ftToM

  fun inches x = ensureFinite ("StaticQty.inches", x * inToM)
  fun inInches q = q / inToM

  fun miles x = ensureFinite ("StaticQty.miles", x * miToM)
  fun inMiles q = q / miToM

  fun kilograms x = ensureFinite ("StaticQty.kilograms", x)
  fun inKilograms q = q

  fun grams x = ensureFinite ("StaticQty.grams", x * 0.001)
  fun inGrams q = q * 1000.0

  fun pounds x = ensureFinite ("StaticQty.pounds", x * lbToKg)
  fun inPounds q = q / lbToKg

  fun seconds x = ensureFinite ("StaticQty.seconds", x)
  fun inSeconds q = q

  fun minutes x = ensureFinite ("StaticQty.minutes", x * 60.0)
  fun inMinutes q = q / 60.0

  fun hours x = ensureFinite ("StaticQty.hours", x * 3600.0)
  fun inHours q = q / 3600.0

  fun kelvinPoint x = ensureFinite ("StaticQty.kelvinPoint", x)
  fun inKelvin p = p

  fun celsiusPoint x = ensureFinite ("StaticQty.celsiusPoint", x + kelvinZeroCelsius)
  fun inCelsius p = p - kelvinZeroCelsius

  fun fahrenheitPoint x =
    ensureFinite ("StaticQty.fahrenheitPoint", x * degFDeltaToK + kelvinZeroFahrenheit)
  fun inFahrenheit p = (p - kelvinZeroFahrenheit) / degFDeltaToK

  fun kelvinDelta x = ensureFinite ("StaticQty.kelvinDelta", x)
  fun inKelvinDelta d = d

  fun fahrenheitDelta x = ensureFinite ("StaticQty.fahrenheitDelta", x * degFDeltaToK)
  fun inFahrenheitDelta d = d / degFDeltaToK

  fun radians x = ensureFinite ("StaticQty.radians", x)
  fun inRadians a = a

  fun degrees x = ensureFinite ("StaticQty.degrees", x * degToRad)
  fun inDegrees a = a / degToRad

  fun metersPerSec x = ensureFinite ("StaticQty.metersPerSec", x)
  fun inMetersPerSec v = v

  fun kmPerHour x = ensureFinite ("StaticQty.kmPerHour", x / 3.6)
  fun inKmPerHour v = v * 3.6

  fun milesPerHour x = ensureFinite ("StaticQty.milesPerHour", x * mphToMps)
  fun inMilesPerHour v = v / mphToMps

  fun metersPerSec2 x = ensureFinite ("StaticQty.metersPerSec2", x)
  fun inMetersPerSec2 a = a

  fun newtons x = ensureFinite ("StaticQty.newtons", x)
  fun inNewtons f = f

  fun joules x = ensureFinite ("StaticQty.joules", x)
  fun inJoules e = e

  fun newtonMeters x = ensureFinite ("StaticQty.newtonMeters", x)
  fun inNewtonMeters tau = tau

  fun watts x = ensureFinite ("StaticQty.watts", x)
  fun inWatts p = p

  fun pascals x = ensureFinite ("StaticQty.pascals", x)
  fun inPascals p = p

  fun bars x = ensureFinite ("StaticQty.bars", x * 1.0e5)
  fun inBars p = p / 1.0e5

  fun psi x = ensureFinite ("StaticQty.psi", x * psiToPa)
  fun inPsi p = p / psiToPa

  fun hertz x = ensureFinite ("StaticQty.hertz", x)
  fun inHertz f = f

  fun amperes x = ensureFinite ("StaticQty.amperes", x)
  fun inAmperes i = i

  fun volts x = ensureFinite ("StaticQty.volts", x)
  fun inVolts v = v

  fun ohms x = ensureFinite ("StaticQty.ohms", x)
  fun inOhms r = r

  fun bytes x = ensureFinite ("StaticQty.bytes", x * 8.0)
  fun inBytes b = b / 8.0

  fun kibibytes x = ensureFinite ("StaticQty.kibibytes", x * 8192.0)
  fun inKibibytes b = b / 8192.0

  (* ---- Curated Cross-Dimension Physics & Engineering Combinators ---- *)

  fun areaFromLengths (w, h) = ensureFinite ("StaticQty.areaFromLengths", w * h)
  fun volumeFromAreaLength (a, h) = ensureFinite ("StaticQty.volumeFromAreaLength", a * h)
  fun velocityFromLengthTime (d, t) = divChecked ("StaticQty.velocityFromLengthTime", d, t)
  fun lengthFromVelocityTime (v, t) = ensureFinite ("StaticQty.lengthFromVelocityTime", v * t)
  fun timeFromLengthVelocity (d, v) = divChecked ("StaticQty.timeFromLengthVelocity", d, v)
  fun accelFromVelocityTime (dv, t) = divChecked ("StaticQty.accelFromVelocityTime", dv, t)
  fun velocityFromAccelTime (a, t) = ensureFinite ("StaticQty.velocityFromAccelTime", a * t)
  fun forceFromMassAccel (m, a) = ensureFinite ("StaticQty.forceFromMassAccel", m * a)
  fun accelFromForceMass (f, m) = divChecked ("StaticQty.accelFromForceMass", f, m)
  fun energyFromForceLength (f, d) = ensureFinite ("StaticQty.energyFromForceLength", f * d)
  fun torqueFromForceLength (f, r) = ensureFinite ("StaticQty.torqueFromForceLength", f * r)
  fun powerFromEnergyTime (e, t) = divChecked ("StaticQty.powerFromEnergyTime", e, t)
  fun energyFromPowerTime (p, t) = ensureFinite ("StaticQty.energyFromPowerTime", p * t)
  fun pressureFromForceArea (f, a) = divChecked ("StaticQty.pressureFromForceArea", f, a)
  fun forceFromPressureArea (p, a) = ensureFinite ("StaticQty.forceFromPressureArea", p * a)
  fun densityFromMassVolume (m, v) = divChecked ("StaticQty.densityFromMassVolume", m, v)
  fun massFromDensityVolume (rho, v) = ensureFinite ("StaticQty.massFromDensityVolume", rho * v)
  fun momentumFromMassVelocity (m, v) = ensureFinite ("StaticQty.momentumFromMassVelocity", m * v)
  fun freqFromPeriod t = divChecked ("StaticQty.freqFromPeriod", 1.0, t)
  fun periodFromFreq f = divChecked ("StaticQty.periodFromFreq", 1.0, f)
  fun angularVelFromAngleTime (theta, t) = divChecked ("StaticQty.angularVelFromAngleTime", theta, t)
  fun voltageFromCurrentResistance (i, r) = ensureFinite ("StaticQty.voltageFromCurrentResistance", i * r)
  fun powerFromVoltageCurrent (v, i) = ensureFinite ("StaticQty.powerFromVoltageCurrent", v * i)
  fun chargeFromCurrentTime (i, t) = ensureFinite ("StaticQty.chargeFromCurrentTime", i * t)
  fun kineticEnergy (m, v) = ensureFinite ("StaticQty.kineticEnergy", 0.5 * m * v * v)
  fun potentialEnergy (m, g, h) = ensureFinite ("StaticQty.potentialEnergy", m * g * h)

  fun sinAngle a = Math.sin a
  fun cosAngle a = Math.cos a
  fun tanAngle a = ensureFinite ("StaticQty.tanAngle", Math.tan a)
  fun atan2Same (y, x) = ensureFinite ("StaticQty.atan2Same", Math.atan2 (y, x))

  (* ---- Lossless Dynamic `Quantity` Bridges ---- *)

  fun tagUnit tag = tag
  fun toDyn tag q = Quantity.make (q, tag)
  fun fromDyn tag q = Quantity.valueIn (q, tag)
  fun pointToDyn tag p = Quantity.point (p, tag)
  fun pointFromDyn tag p = Quantity.pointValue (Quantity.pointTo (p, tag))
end
