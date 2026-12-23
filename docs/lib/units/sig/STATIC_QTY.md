# signature STATIC_QTY

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **STATIC_QTY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 206 of 206 entries documented |
| Tests | not listed |
| Source | [lib/units/static\_qty\_sig.sml](../../../../lib/units/static_qty_sig.sml) |

## Synopsis

```sml
signature STATIC_QTY
structure StaticQty :> STATIC_QTY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`StaticQty`](../str/StaticQty.md) | Ergonomic Standard ML '97 compile-time static dimensional layer using concrete phantom types (`'d qty` for linear/relative quantities and `'d point` for affine absolute scales) across 38 standard SI/engineering dimensions, avoiding HM difference-list occurs-check and value-restriction hazards while providing curated cross-dimension combinators and lossless bridges to dynamic [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t). | [lib/units/static\_qty.sml](../../../../lib/units/static_qty.sml) |

Ergonomic Standard ML '97 compile-time static dimensional layer using
concrete phantom types (`'d qty` for linear/relative quantities and
`'d point` for affine absolute scales) across 38 standard SI/engineering
dimensions, avoiding HM difference-list occurs-check and value-restriction
hazards while providing curated cross-dimension combinators and lossless
bridges to dynamic [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t).

## Contents

[Concrete Phantom Dimension Tags](#concrete-phantom-dimension-tags) &middot;
[Core Phantom Quantity Types](#core-phantom-quantity-types) &middot;
[Runtime Witness Tags for Dynamic Bridges](#runtime-witness-tags-for-dynamic-bridges) &middot;
[Polymorphic Same-Dimension Operations](#polymorphic-same-dimension-operations) &middot;
[Affine Point Operations](#affine-point-operations) &middot;
[Ergonomic Typed Constructors &amp; Extractors](#ergonomic-typed-constructors--extractors) &middot;
[Curated Cross-Dimension Physics &amp; Engineering Combinators](#curated-cross-dimension-physics--engineering-combinators) &middot;
[Lossless Dynamic \`Quantity\` Bridges](#lossless-dynamic-quantity-bridges)

## Interface

<pre>
signature STATIC_QTY =
sig
  type <a href="#type-dimensionless">dimensionless</a>
  type <a href="#type-length">length</a>
  type <a href="#type-mass">mass</a>
  type <a href="#type-time">time</a>
  type <a href="#type-current">current</a>
  type <a href="#type-temp">temp</a>
  type <a href="#type-amount">amount</a>
  type <a href="#type-luminosity">luminosity</a>
  type <a href="#type-info">info</a>
  type <a href="#type-angle">angle</a>
  type <a href="#type-solid_angle">solid_angle</a>
  type <a href="#type-area">area</a>
  type <a href="#type-volume">volume</a>
  type <a href="#type-velocity">velocity</a>
  type <a href="#type-acceleration">acceleration</a>
  type <a href="#type-force">force</a>
  type <a href="#type-energy">energy</a>
  type <a href="#type-torque">torque</a>
  type <a href="#type-power">power</a>
  type <a href="#type-pressure">pressure</a>
  type <a href="#type-frequency">frequency</a>
  type <a href="#type-angular_vel">angular_vel</a>
  type <a href="#type-activity">activity</a>
  type <a href="#type-charge">charge</a>
  type <a href="#type-voltage">voltage</a>
  type <a href="#type-resistance">resistance</a>
  type <a href="#type-conductance">conductance</a>
  type <a href="#type-capacitance">capacitance</a>
  type <a href="#type-inductance">inductance</a>
  type <a href="#type-magnetic_flux">magnetic_flux</a>
  type <a href="#type-magnetic_field">magnetic_field</a>
  type <a href="#type-density">density</a>
  type <a href="#type-momentum">momentum</a>
  type <a href="#type-dynamic_viscosity">dynamic_viscosity</a>
  type <a href="#type-entropy">entropy</a>
  type <a href="#type-molar_mass">molar_mass</a>
  type <a href="#type-concentration">concentration</a>
  type <a href="#type-absorbed_dose">absorbed_dose</a>
  type <a href="#type-equivalent_dose">equivalent_dose</a>
  type 'd <a href="#type-qty">qty</a>
  type 'd <a href="#type-point">point</a>
  type 'd <a href="#type-dim_tag">dim_tag</a>
  val <a href="#val-tagdimensionless">tagDimensionless</a> : dimensionless dim_tag
  val <a href="#val-taglength">tagLength</a> : length dim_tag
  val <a href="#val-tagmass">tagMass</a> : mass dim_tag
  val <a href="#val-tagtime">tagTime</a> : time dim_tag
  val <a href="#val-tagcurrent">tagCurrent</a> : current dim_tag
  val <a href="#val-tagtemp">tagTemp</a> : temp dim_tag
  val <a href="#val-tagamount">tagAmount</a> : amount dim_tag
  val <a href="#val-tagluminosity">tagLuminosity</a> : luminosity dim_tag
  val <a href="#val-taginfo">tagInfo</a> : info dim_tag
  val <a href="#val-tagangle">tagAngle</a> : angle dim_tag
  val <a href="#val-tagsolidangle">tagSolidAngle</a> : solid_angle dim_tag
  val <a href="#val-tagarea">tagArea</a> : area dim_tag
  val <a href="#val-tagvolume">tagVolume</a> : volume dim_tag
  val <a href="#val-tagvelocity">tagVelocity</a> : velocity dim_tag
  val <a href="#val-tagacceleration">tagAcceleration</a> : acceleration dim_tag
  val <a href="#val-tagforce">tagForce</a> : force dim_tag
  val <a href="#val-tagenergy">tagEnergy</a> : energy dim_tag
  val <a href="#val-tagtorque">tagTorque</a> : torque dim_tag
  val <a href="#val-tagpower">tagPower</a> : power dim_tag
  val <a href="#val-tagpressure">tagPressure</a> : pressure dim_tag
  val <a href="#val-tagfrequency">tagFrequency</a> : frequency dim_tag
  val <a href="#val-tagangularvel">tagAngularVel</a> : angular_vel dim_tag
  val <a href="#val-tagactivity">tagActivity</a> : activity dim_tag
  val <a href="#val-tagcharge">tagCharge</a> : charge dim_tag
  val <a href="#val-tagvoltage">tagVoltage</a> : voltage dim_tag
  val <a href="#val-tagresistance">tagResistance</a> : resistance dim_tag
  val <a href="#val-tagconductance">tagConductance</a> : conductance dim_tag
  val <a href="#val-tagcapacitance">tagCapacitance</a> : capacitance dim_tag
  val <a href="#val-taginductance">tagInductance</a> : inductance dim_tag
  val <a href="#val-tagmagneticflux">tagMagneticFlux</a> : magnetic_flux dim_tag
  val <a href="#val-tagmagneticfield">tagMagneticField</a> : magnetic_field dim_tag
  val <a href="#val-tagdensity">tagDensity</a> : density dim_tag
  val <a href="#val-tagmomentum">tagMomentum</a> : momentum dim_tag
  val <a href="#val-tagdynamicviscosity">tagDynamicViscosity</a> : dynamic_viscosity dim_tag
  val <a href="#val-tagentropy">tagEntropy</a> : entropy dim_tag
  val <a href="#val-tagmolarmass">tagMolarMass</a> : molar_mass dim_tag
  val <a href="#val-tagconcentration">tagConcentration</a> : concentration dim_tag
  val <a href="#val-tagabsorbeddose">tagAbsorbedDose</a> : absorbed_dose dim_tag
  val <a href="#val-tagequivalentdose">tagEquivalentDose</a> : equivalent_dose dim_tag
  val <a href="#val-zero">zero</a> : unit -&gt; 'd qty
  val <a href="#val-add">add</a> : 'd qty * 'd qty -&gt; 'd qty
  val <a href="#val-sub">sub</a> : 'd qty * 'd qty -&gt; 'd qty
  val <a href="#val-neg">neg</a> : 'd qty -&gt; 'd qty
  val <a href="#val-abs">abs</a> : 'd qty -&gt; 'd qty
  val <a href="#val-scale">scale</a> : real * 'd qty -&gt; 'd qty
  val <a href="#val-ratio">ratio</a> : 'd qty * 'd qty -&gt; real
  val <a href="#val-compare">compare</a> : 'd qty * 'd qty -&gt; order
  val <a href="#val-min">min</a> : 'd qty * 'd qty -&gt; 'd qty
  val <a href="#val-max">max</a> : 'd qty * 'd qty -&gt; 'd qty
  val <a href="#val-clamp">clamp</a> : {<a href="#fld-clamp.lo">lo</a> : 'd qty, <a href="#fld-clamp.hi">hi</a> : 'd qty} -&gt; 'd qty -&gt; 'd qty
  val <a href="#val-lerp">lerp</a> : 'd qty * 'd qty * real -&gt; 'd qty
  val <a href="#val-sum">sum</a> : 'd qty list -&gt; 'd qty
  val <a href="#val-mean">mean</a> : 'd qty list -&gt; 'd qty
  val <a href="#val-close">close</a> : {<a href="#fld-close.reltol">relTol</a> : real, <a href="#fld-close.abstol">absTol</a> : real} -&gt; 'd qty * 'd qty -&gt; bool
  val <a href="#val-pointadd">pointAdd</a> : 'd point * 'd qty -&gt; 'd point
  val <a href="#val-pointsub">pointSub</a> : 'd point * 'd point -&gt; 'd qty
  val <a href="#val-pointcompare">pointCompare</a> : 'd point * 'd point -&gt; order
  val <a href="#val-pointmin">pointMin</a> : 'd point * 'd point -&gt; 'd point
  val <a href="#val-pointmax">pointMax</a> : 'd point * 'd point -&gt; 'd point
  val <a href="#val-meters">meters</a> : real -&gt; length qty
  val <a href="#val-inmeters">inMeters</a> : length qty -&gt; real
  val <a href="#val-kilometers">kilometers</a> : real -&gt; length qty
  val <a href="#val-inkilometers">inKilometers</a> : length qty -&gt; real
  val <a href="#val-feet">feet</a> : real -&gt; length qty
  val <a href="#val-infeet">inFeet</a> : length qty -&gt; real
  val <a href="#val-inches">inches</a> : real -&gt; length qty
  val <a href="#val-ininches">inInches</a> : length qty -&gt; real
  val <a href="#val-miles">miles</a> : real -&gt; length qty
  val <a href="#val-inmiles">inMiles</a> : length qty -&gt; real
  val <a href="#val-kilograms">kilograms</a> : real -&gt; mass qty
  val <a href="#val-inkilograms">inKilograms</a> : mass qty -&gt; real
  val <a href="#val-grams">grams</a> : real -&gt; mass qty
  val <a href="#val-ingrams">inGrams</a> : mass qty -&gt; real
  val <a href="#val-pounds">pounds</a> : real -&gt; mass qty
  val <a href="#val-inpounds">inPounds</a> : mass qty -&gt; real
  val <a href="#val-seconds">seconds</a> : real -&gt; time qty
  val <a href="#val-inseconds">inSeconds</a> : time qty -&gt; real
  val <a href="#val-minutes">minutes</a> : real -&gt; time qty
  val <a href="#val-inminutes">inMinutes</a> : time qty -&gt; real
  val <a href="#val-hours">hours</a> : real -&gt; time qty
  val <a href="#val-inhours">inHours</a> : time qty -&gt; real
  val <a href="#val-kelvinpoint">kelvinPoint</a> : real -&gt; temp point
  val <a href="#val-inkelvin">inKelvin</a> : temp point -&gt; real
  val <a href="#val-celsiuspoint">celsiusPoint</a> : real -&gt; temp point
  val <a href="#val-incelsius">inCelsius</a> : temp point -&gt; real
  val <a href="#val-fahrenheitpoint">fahrenheitPoint</a> : real -&gt; temp point
  val <a href="#val-infahrenheit">inFahrenheit</a> : temp point -&gt; real
  val <a href="#val-kelvindelta">kelvinDelta</a> : real -&gt; temp qty
  val <a href="#val-inkelvindelta">inKelvinDelta</a> : temp qty -&gt; real
  val <a href="#val-fahrenheitdelta">fahrenheitDelta</a> : real -&gt; temp qty
  val <a href="#val-infahrenheitdelta">inFahrenheitDelta</a> : temp qty -&gt; real
  val <a href="#val-radians">radians</a> : real -&gt; angle qty
  val <a href="#val-inradians">inRadians</a> : angle qty -&gt; real
  val <a href="#val-degrees">degrees</a> : real -&gt; angle qty
  val <a href="#val-indegrees">inDegrees</a> : angle qty -&gt; real
  val <a href="#val-meterspersec">metersPerSec</a> : real -&gt; velocity qty
  val <a href="#val-inmeterspersec">inMetersPerSec</a> : velocity qty -&gt; real
  val <a href="#val-kmperhour">kmPerHour</a> : real -&gt; velocity qty
  val <a href="#val-inkmperhour">inKmPerHour</a> : velocity qty -&gt; real
  val <a href="#val-milesperhour">milesPerHour</a> : real -&gt; velocity qty
  val <a href="#val-inmilesperhour">inMilesPerHour</a> : velocity qty -&gt; real
  val <a href="#val-meterspersec2">metersPerSec2</a> : real -&gt; acceleration qty
  val <a href="#val-inmeterspersec2">inMetersPerSec2</a> : acceleration qty -&gt; real
  val <a href="#val-newtons">newtons</a> : real -&gt; force qty
  val <a href="#val-innewtons">inNewtons</a> : force qty -&gt; real
  val <a href="#val-joules">joules</a> : real -&gt; energy qty
  val <a href="#val-injoules">inJoules</a> : energy qty -&gt; real
  val <a href="#val-newtonmeters">newtonMeters</a> : real -&gt; torque qty
  val <a href="#val-innewtonmeters">inNewtonMeters</a> : torque qty -&gt; real
  val <a href="#val-watts">watts</a> : real -&gt; power qty
  val <a href="#val-inwatts">inWatts</a> : power qty -&gt; real
  val <a href="#val-pascals">pascals</a> : real -&gt; pressure qty
  val <a href="#val-inpascals">inPascals</a> : pressure qty -&gt; real
  val <a href="#val-bars">bars</a> : real -&gt; pressure qty
  val <a href="#val-inbars">inBars</a> : pressure qty -&gt; real
  val <a href="#val-psi">psi</a> : real -&gt; pressure qty
  val <a href="#val-inpsi">inPsi</a> : pressure qty -&gt; real
  val <a href="#val-hertz">hertz</a> : real -&gt; frequency qty
  val <a href="#val-inhertz">inHertz</a> : frequency qty -&gt; real
  val <a href="#val-amperes">amperes</a> : real -&gt; current qty
  val <a href="#val-inamperes">inAmperes</a> : current qty -&gt; real
  val <a href="#val-volts">volts</a> : real -&gt; voltage qty
  val <a href="#val-involts">inVolts</a> : voltage qty -&gt; real
  val <a href="#val-ohms">ohms</a> : real -&gt; resistance qty
  val <a href="#val-inohms">inOhms</a> : resistance qty -&gt; real
  val <a href="#val-bytes">bytes</a> : real -&gt; info qty
  val <a href="#val-inbytes">inBytes</a> : info qty -&gt; real
  val <a href="#val-kibibytes">kibibytes</a> : real -&gt; info qty
  val <a href="#val-inkibibytes">inKibibytes</a> : info qty -&gt; real
  val <a href="#val-areafromlengths">areaFromLengths</a> : length qty * length qty -&gt; area qty
  val <a href="#val-volumefromarealength">volumeFromAreaLength</a> : area qty * length qty -&gt; volume qty
  val <a href="#val-velocityfromlengthtime">velocityFromLengthTime</a> : length qty * time qty -&gt; velocity qty
  val <a href="#val-lengthfromvelocitytime">lengthFromVelocityTime</a> : velocity qty * time qty -&gt; length qty
  val <a href="#val-timefromlengthvelocity">timeFromLengthVelocity</a> : length qty * velocity qty -&gt; time qty
  val <a href="#val-accelfromvelocitytime">accelFromVelocityTime</a> : velocity qty * time qty -&gt; acceleration qty
  val <a href="#val-velocityfromacceltime">velocityFromAccelTime</a> : acceleration qty * time qty -&gt; velocity qty
  val <a href="#val-forcefrommassaccel">forceFromMassAccel</a> : mass qty * acceleration qty -&gt; force qty
  val <a href="#val-accelfromforcemass">accelFromForceMass</a> : force qty * mass qty -&gt; acceleration qty
  val <a href="#val-energyfromforcelength">energyFromForceLength</a> : force qty * length qty -&gt; energy qty
  val <a href="#val-torquefromforcelength">torqueFromForceLength</a> : force qty * length qty -&gt; torque qty
  val <a href="#val-powerfromenergytime">powerFromEnergyTime</a> : energy qty * time qty -&gt; power qty
  val <a href="#val-energyfrompowertime">energyFromPowerTime</a> : power qty * time qty -&gt; energy qty
  val <a href="#val-pressurefromforcearea">pressureFromForceArea</a> : force qty * area qty -&gt; pressure qty
  val <a href="#val-forcefrompressurearea">forceFromPressureArea</a> : pressure qty * area qty -&gt; force qty
  val <a href="#val-densityfrommassvolume">densityFromMassVolume</a> : mass qty * volume qty -&gt; density qty
  val <a href="#val-massfromdensityvolume">massFromDensityVolume</a> : density qty * volume qty -&gt; mass qty
  val <a href="#val-momentumfrommassvelocity">momentumFromMassVelocity</a> : mass qty * velocity qty -&gt; momentum qty
  val <a href="#val-freqfromperiod">freqFromPeriod</a> : time qty -&gt; frequency qty
  val <a href="#val-periodfromfreq">periodFromFreq</a> : frequency qty -&gt; time qty
  val <a href="#val-angularvelfromangletime">angularVelFromAngleTime</a> : angle qty * time qty -&gt; angular_vel qty
  val <a href="#val-voltagefromcurrentresistance">voltageFromCurrentResistance</a> : current qty * resistance qty -&gt; voltage qty
  val <a href="#val-powerfromvoltagecurrent">powerFromVoltageCurrent</a> : voltage qty * current qty -&gt; power qty
  val <a href="#val-chargefromcurrenttime">chargeFromCurrentTime</a> : current qty * time qty -&gt; charge qty
  val <a href="#val-kineticenergy">kineticEnergy</a> : mass qty * velocity qty -&gt; energy qty
  val <a href="#val-potentialenergy">potentialEnergy</a> : mass qty * acceleration qty * length qty -&gt; energy qty
  val <a href="#val-sinangle">sinAngle</a> : angle qty -&gt; real
  val <a href="#val-cosangle">cosAngle</a> : angle qty -&gt; real
  val <a href="#val-tanangle">tanAngle</a> : angle qty -&gt; real
  val <a href="#val-atan2same">atan2Same</a> : 'd qty * 'd qty -&gt; angle qty
  val <a href="#val-tagunit">tagUnit</a> : 'd dim_tag -&gt; Unit.t
  val <a href="#val-todyn">toDyn</a> : 'd dim_tag -&gt; 'd qty -&gt; Quantity.t
  val <a href="#val-fromdyn">fromDyn</a> : 'd dim_tag -&gt; Quantity.t -&gt; 'd qty
  val <a href="#val-pointtodyn">pointToDyn</a> : 'd dim_tag -&gt; 'd point -&gt; Quantity.point
  val <a href="#val-pointfromdyn">pointFromDyn</a> : 'd dim_tag -&gt; Quantity.point -&gt; 'd point
end
</pre>

## Concrete Phantom Dimension Tags

### <a name="type-dimensionless"></a>`dimensionless`

```sml
type dimensionless
```

Phantom tag for dimensionless scalars (`1`).

### <a name="type-length"></a>`length`

```sml
type length
```

Phantom tag for length (`L`).

### <a name="type-mass"></a>`mass`

```sml
type mass
```

Phantom tag for mass (`M`).

### <a name="type-time"></a>`time`

```sml
type time
```

Phantom tag for time (`T`).

### <a name="type-current"></a>`current`

```sml
type current
```

Phantom tag for electric current (`I`).

### <a name="type-temp"></a>`temp`

```sml
type temp
```

Phantom tag for temperature (`Theta`).

### <a name="type-amount"></a>`amount`

```sml
type amount
```

Phantom tag for amount of substance (`N`).

### <a name="type-luminosity"></a>`luminosity`

```sml
type luminosity
```

Phantom tag for luminous intensity (`J`).

### <a name="type-info"></a>`info`

```sml
type info
```

Phantom tag for information capacity (`Info`).

### <a name="type-angle"></a>`angle`

```sml
type angle
```

Phantom tag for plane angle (`KindAngle`).

### <a name="type-solid_angle"></a>`solid_angle`

```sml
type solid_angle
```

Phantom tag for solid angle (`KindSolidAngle`).

### <a name="type-area"></a>`area`

```sml
type area
```

Phantom tag for area (`L^2`).

### <a name="type-volume"></a>`volume`

```sml
type volume
```

Phantom tag for volume (`L^3`).

### <a name="type-velocity"></a>`velocity`

```sml
type velocity
```

Phantom tag for velocity (`L/T`).

### <a name="type-acceleration"></a>`acceleration`

```sml
type acceleration
```

Phantom tag for acceleration (`L/T^2`).

### <a name="type-force"></a>`force`

```sml
type force
```

Phantom tag for force (`M*L/T^2`).

### <a name="type-energy"></a>`energy`

```sml
type energy
```

Phantom tag for energy (`M*L^2/T^2`, `KindEnergy`).

### <a name="type-torque"></a>`torque`

```sml
type torque
```

Phantom tag for torque (`M*L^2/T^2`, `KindTorque`, statically distinct from [`energy`](#type-energy)).

### <a name="type-power"></a>`power`

```sml
type power
```

Phantom tag for power (`M*L^2/T^3`).

### <a name="type-pressure"></a>`pressure`

```sml
type pressure
```

Phantom tag for pressure / stress (`M/(L*T^2)`).

### <a name="type-frequency"></a>`frequency`

```sml
type frequency
```

Phantom tag for periodic frequency (`1/T`, `KindFrequency`).

### <a name="type-angular_vel"></a>`angular_vel`

```sml
type angular_vel
```

Phantom tag for angular velocity (`rad/s`, `KindAngularVelocity`).

### <a name="type-activity"></a>`activity`

```sml
type activity
```

Phantom tag for radionuclide activity (`Bq`, `KindActivity`).

### <a name="type-charge"></a>`charge`

```sml
type charge
```

Phantom tag for electric charge (`I*T`).

### <a name="type-voltage"></a>`voltage`

```sml
type voltage
```

Phantom tag for electric potential (`V`).

### <a name="type-resistance"></a>`resistance`

```sml
type resistance
```

Phantom tag for electric resistance (`ohm`).

### <a name="type-conductance"></a>`conductance`

```sml
type conductance
```

Phantom tag for electric conductance (`S`).

### <a name="type-capacitance"></a>`capacitance`

```sml
type capacitance
```

Phantom tag for electric capacitance (`F`).

### <a name="type-inductance"></a>`inductance`

```sml
type inductance
```

Phantom tag for inductance (`H`).

### <a name="type-magnetic_flux"></a>`magnetic_flux`

```sml
type magnetic_flux
```

Phantom tag for magnetic flux (`Wb`).

### <a name="type-magnetic_field"></a>`magnetic_field`

```sml
type magnetic_field
```

Phantom tag for magnetic flux density (`T`).

### <a name="type-density"></a>`density`

```sml
type density
```

Phantom tag for mass density (`M/L^3`).

### <a name="type-momentum"></a>`momentum`

```sml
type momentum
```

Phantom tag for linear momentum (`M*L/T`).

### <a name="type-dynamic_viscosity"></a>`dynamic_viscosity`

```sml
type dynamic_viscosity
```

Phantom tag for dynamic viscosity (`Pa*s`).

### <a name="type-entropy"></a>`entropy`

```sml
type entropy
```

Phantom tag for entropy / heat capacity (`J/K`).

### <a name="type-molar_mass"></a>`molar_mass`

```sml
type molar_mass
```

Phantom tag for molar mass (`kg/mol`).

### <a name="type-concentration"></a>`concentration`

```sml
type concentration
```

Phantom tag for molar concentration (`mol/m^3`).

### <a name="type-absorbed_dose"></a>`absorbed_dose`

```sml
type absorbed_dose
```

Phantom tag for ionizing absorbed dose (`Gy`, `KindAbsorbedDose`).

### <a name="type-equivalent_dose"></a>`equivalent_dose`

```sml
type equivalent_dose
```

Phantom tag for ionizing equivalent dose (`Sv`, `KindEquivalentDose`).

## Core Phantom Quantity Types

### <a name="type-qty"></a>`qty`

```sml
type 'd qty
```

Compile-time dimension-checked linear or relative quantity stored in canonical SI base value.

### <a name="type-point"></a>`point`

```sml
type 'd point
```

Compile-time dimension-checked affine absolute point (e.g., `temp point` for `degC`/`degF`/`K`).

### <a name="type-dim_tag"></a>`dim_tag`

```sml
type 'd dim_tag
```

Runtime dimension witness tying static phantom `'d` to its canonical [`Unit.t`](../sig/UNIT.md#type-t) for dynamic bridging.

## Runtime Witness Tags for Dynamic Bridges

### <a name="val-tagdimensionless"></a>`tagDimensionless`

```sml
val tagDimensionless : dimensionless dim_tag
```

Tag for [`dimensionless`](#type-dimensionless) ([`SiUnits.one`](../sig/SI_UNITS.md#val-one)).

### <a name="val-taglength"></a>`tagLength`

```sml
val tagLength : length dim_tag
```

Tag for [`length`](#type-length) ([`SiUnits.meter`](../sig/SI_UNITS.md#val-meter)).

### <a name="val-tagmass"></a>`tagMass`

```sml
val tagMass : mass dim_tag
```

Tag for [`mass`](#type-mass) ([`SiUnits.kilogram`](../sig/SI_UNITS.md#val-kilogram)).

### <a name="val-tagtime"></a>`tagTime`

```sml
val tagTime : time dim_tag
```

Tag for [`time`](#type-time) ([`SiUnits.second`](../sig/SI_UNITS.md#val-second)).

### <a name="val-tagcurrent"></a>`tagCurrent`

```sml
val tagCurrent : current dim_tag
```

Tag for [`current`](#type-current) ([`SiUnits.ampere`](../sig/SI_UNITS.md#val-ampere)).

### <a name="val-tagtemp"></a>`tagTemp`

```sml
val tagTemp : temp dim_tag
```

Tag for [`temp`](#type-temp) ([`SiUnits.kelvin`](../sig/SI_UNITS.md#val-kelvin)).

### <a name="val-tagamount"></a>`tagAmount`

```sml
val tagAmount : amount dim_tag
```

Tag for [`amount`](#type-amount) ([`SiUnits.mole`](../sig/SI_UNITS.md#val-mole)).

### <a name="val-tagluminosity"></a>`tagLuminosity`

```sml
val tagLuminosity : luminosity dim_tag
```

Tag for [`luminosity`](#type-luminosity) ([`SiUnits.candela`](../sig/SI_UNITS.md#val-candela)).

### <a name="val-taginfo"></a>`tagInfo`

```sml
val tagInfo : info dim_tag
```

Tag for [`info`](#type-info) ([`SiUnits.bit`](../sig/SI_UNITS.md#val-bit)).

### <a name="val-tagangle"></a>`tagAngle`

```sml
val tagAngle : angle dim_tag
```

Tag for [`angle`](#type-angle) ([`SiUnits.radian`](../sig/SI_UNITS.md#val-radian)).

### <a name="val-tagsolidangle"></a>`tagSolidAngle`

```sml
val tagSolidAngle : solid_angle dim_tag
```

Tag for [`solid_angle`](#type-solid_angle) ([`SiUnits.steradian`](../sig/SI_UNITS.md#val-steradian)).

### <a name="val-tagarea"></a>`tagArea`

```sml
val tagArea : area dim_tag
```

Tag for [`area`](#type-area) (`m^2`).

### <a name="val-tagvolume"></a>`tagVolume`

```sml
val tagVolume : volume dim_tag
```

Tag for [`volume`](#type-volume) (`m^3`).

### <a name="val-tagvelocity"></a>`tagVelocity`

```sml
val tagVelocity : velocity dim_tag
```

Tag for [`velocity`](#type-velocity) (`m/s`).

### <a name="val-tagacceleration"></a>`tagAcceleration`

```sml
val tagAcceleration : acceleration dim_tag
```

Tag for [`acceleration`](#type-acceleration) (`m/s^2`).

### <a name="val-tagforce"></a>`tagForce`

```sml
val tagForce : force dim_tag
```

Tag for [`force`](#type-force) (`N`).

### <a name="val-tagenergy"></a>`tagEnergy`

```sml
val tagEnergy : energy dim_tag
```

Tag for [`energy`](#type-energy) (`J`).

### <a name="val-tagtorque"></a>`tagTorque`

```sml
val tagTorque : torque dim_tag
```

Tag for [`torque`](#type-torque) (`N*m`, `KindTorque`).

### <a name="val-tagpower"></a>`tagPower`

```sml
val tagPower : power dim_tag
```

Tag for [`power`](#type-power) (`W`).

### <a name="val-tagpressure"></a>`tagPressure`

```sml
val tagPressure : pressure dim_tag
```

Tag for [`pressure`](#type-pressure) (`Pa`).

### <a name="val-tagfrequency"></a>`tagFrequency`

```sml
val tagFrequency : frequency dim_tag
```

Tag for [`frequency`](#type-frequency) (`Hz`).

### <a name="val-tagangularvel"></a>`tagAngularVel`

```sml
val tagAngularVel : angular_vel dim_tag
```

Tag for [`angular_vel`](#type-angular_vel) (`rad/s`).

### <a name="val-tagactivity"></a>`tagActivity`

```sml
val tagActivity : activity dim_tag
```

Tag for [`activity`](#type-activity) (`Bq`).

### <a name="val-tagcharge"></a>`tagCharge`

```sml
val tagCharge : charge dim_tag
```

Tag for [`charge`](#type-charge) (`C`).

### <a name="val-tagvoltage"></a>`tagVoltage`

```sml
val tagVoltage : voltage dim_tag
```

Tag for [`voltage`](#type-voltage) (`V`).

### <a name="val-tagresistance"></a>`tagResistance`

```sml
val tagResistance : resistance dim_tag
```

Tag for [`resistance`](#type-resistance) (`ohm`).

### <a name="val-tagconductance"></a>`tagConductance`

```sml
val tagConductance : conductance dim_tag
```

Tag for [`conductance`](#type-conductance) (`S`).

### <a name="val-tagcapacitance"></a>`tagCapacitance`

```sml
val tagCapacitance : capacitance dim_tag
```

Tag for [`capacitance`](#type-capacitance) (`F`).

### <a name="val-taginductance"></a>`tagInductance`

```sml
val tagInductance : inductance dim_tag
```

Tag for [`inductance`](#type-inductance) (`H`).

### <a name="val-tagmagneticflux"></a>`tagMagneticFlux`

```sml
val tagMagneticFlux : magnetic_flux dim_tag
```

Tag for [`magnetic_flux`](#type-magnetic_flux) (`Wb`).

### <a name="val-tagmagneticfield"></a>`tagMagneticField`

```sml
val tagMagneticField : magnetic_field dim_tag
```

Tag for [`magnetic_field`](#type-magnetic_field) (`T`).

### <a name="val-tagdensity"></a>`tagDensity`

```sml
val tagDensity : density dim_tag
```

Tag for [`density`](#type-density) (`kg/m^3`).

### <a name="val-tagmomentum"></a>`tagMomentum`

```sml
val tagMomentum : momentum dim_tag
```

Tag for [`momentum`](#type-momentum) (`kg*m/s`).

### <a name="val-tagdynamicviscosity"></a>`tagDynamicViscosity`

```sml
val tagDynamicViscosity : dynamic_viscosity dim_tag
```

Tag for [`dynamic_viscosity`](#type-dynamic_viscosity) (`Pa*s`).

### <a name="val-tagentropy"></a>`tagEntropy`

```sml
val tagEntropy : entropy dim_tag
```

Tag for [`entropy`](#type-entropy) (`J/K`).

### <a name="val-tagmolarmass"></a>`tagMolarMass`

```sml
val tagMolarMass : molar_mass dim_tag
```

Tag for [`molar_mass`](#type-molar_mass) (`kg/mol`).

### <a name="val-tagconcentration"></a>`tagConcentration`

```sml
val tagConcentration : concentration dim_tag
```

Tag for [`concentration`](#type-concentration) (`mol/m^3`).

### <a name="val-tagabsorbeddose"></a>`tagAbsorbedDose`

```sml
val tagAbsorbedDose : absorbed_dose dim_tag
```

Tag for [`absorbed_dose`](#type-absorbed_dose) (`Gy`).

### <a name="val-tagequivalentdose"></a>`tagEquivalentDose`

```sml
val tagEquivalentDose : equivalent_dose dim_tag
```

Tag for [`equivalent_dose`](#type-equivalent_dose) (`Sv`).

## Polymorphic Same-Dimension Operations

### <a name="val-zero"></a>`zero`

```sml
val zero : unit -> 'd qty
```

`zero ()` returns the zero quantity `0.0` at any linear dimension `'d`.

### <a name="val-add"></a>`add`

```sml
val add : 'd qty * 'd qty -> 'd qty
```

`add (a, b)` sums two quantities of identical static dimension `'d`.

### <a name="val-sub"></a>`sub`

```sml
val sub : 'd qty * 'd qty -> 'd qty
```

`sub (a, b)` subtracts two quantities of identical static dimension `'d`.

### <a name="val-neg"></a>`neg`

```sml
val neg : 'd qty -> 'd qty
```

`neg a` negates `a`.

### <a name="val-abs"></a>`abs`

```sml
val abs : 'd qty -> 'd qty
```

`abs a` takes the absolute value of `a`.

### <a name="val-scale"></a>`scale`

```sml
val scale : real * 'd qty -> 'd qty
```

`scale (k, a)` multiplies `a` by dimensionless [`real`](../../basis/sig/REAL.md#val-fromint) scalar `k`.

### <a name="val-ratio"></a>`ratio`

```sml
val ratio : 'd qty * 'd qty -> real
```

`ratio (a, b)` returns the dimensionless ratio `a / b` of two identically dimensioned quantities.

### <a name="val-compare"></a>`compare`

```sml
val compare : 'd qty * 'd qty -> order
```

`compare (a, b)` orders two identically dimensioned quantities.

### <a name="val-min"></a>`min`

```sml
val min : 'd qty * 'd qty -> 'd qty
```

`min (a, b)` returns the smaller of `a` and `b`.

### <a name="val-max"></a>`max`

```sml
val max : 'd qty * 'd qty -> 'd qty
```

`max (a, b)` returns the larger of `a` and `b`.

### <a name="val-clamp"></a>`clamp`

```sml
val clamp : {lo : 'd qty, hi : 'd qty} -> 'd qty -> 'd qty
```

`clamp {lo, hi} x` clamps `x` into `[lo, hi]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clamp.lo"></a>`lo` | `'d qty` |  |
| <a name="fld-clamp.hi"></a>`hi` | `'d qty` |  |

### <a name="val-lerp"></a>`lerp`

```sml
val lerp : 'd qty * 'd qty * real -> 'd qty
```

`lerp (a, b, t)` linearly interpolates `a + t * (b - a)`.

### <a name="val-sum"></a>`sum`

```sml
val sum : 'd qty list -> 'd qty
```

`sum xs` returns the compensated sum of `xs`.

### <a name="val-mean"></a>`mean`

```sml
val mean : 'd qty list -> 'd qty
```

`mean xs` returns the arithmetic mean of non-empty `xs`.

### <a name="val-close"></a>`close`

```sml
val close : {relTol : real, absTol : real} -> 'd qty * 'd qty -> bool
```

`close {relTol, absTol} (a, b)` checks tolerance agreement in canonical base units.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-close.reltol"></a>`relTol` | `real` |  |
| <a name="fld-close.abstol"></a>`absTol` | `real` |  |

## Affine Point Operations

### <a name="val-pointadd"></a>`pointAdd`

```sml
val pointAdd : 'd point * 'd qty -> 'd point
```

`pointAdd (p, d)` shifts affine point `p` by relative displacement `d` of matching phantom `'d`.

### <a name="val-pointsub"></a>`pointSub`

```sml
val pointSub : 'd point * 'd point -> 'd qty
```

`pointSub (p1, p2)` computes the relative displacement `p1 - p2` between two affine points.

### <a name="val-pointcompare"></a>`pointCompare`

```sml
val pointCompare : 'd point * 'd point -> order
```

`pointCompare (p1, p2)` orders two affine points of dimension `'d`.

### <a name="val-pointmin"></a>`pointMin`

```sml
val pointMin : 'd point * 'd point -> 'd point
```

`pointMin (p1, p2)` returns the lower of `p1` and `p2`.

### <a name="val-pointmax"></a>`pointMax`

```sml
val pointMax : 'd point * 'd point -> 'd point
```

`pointMax (p1, p2)` returns the higher of `p1` and `p2`.

## Ergonomic Typed Constructors &amp; Extractors

### <a name="val-meters"></a><a name="val-inmeters"></a>`meters`, `inMeters`

```sml
val meters : real -> length qty
val inMeters : length qty -> real
```

`meters x` and `inMeters q` construct and extract lengths in metres.

### <a name="val-kilometers"></a><a name="val-inkilometers"></a>`kilometers`, `inKilometers`

```sml
val kilometers : real -> length qty
val inKilometers : length qty -> real
```

`kilometers x` and `inKilometers q` construct and extract lengths in kilometres.

### <a name="val-feet"></a><a name="val-infeet"></a>`feet`, `inFeet`

```sml
val feet : real -> length qty
val inFeet : length qty -> real
```

`feet x` and `inFeet q` construct and extract lengths in international feet.

### <a name="val-inches"></a><a name="val-ininches"></a>`inches`, `inInches`

```sml
val inches : real -> length qty
val inInches : length qty -> real
```

`inches x` and `inInches q` construct and extract lengths in international inches.

### <a name="val-miles"></a><a name="val-inmiles"></a>`miles`, `inMiles`

```sml
val miles : real -> length qty
val inMiles : length qty -> real
```

`miles x` and `inMiles q` construct and extract lengths in statute miles.

### <a name="val-kilograms"></a><a name="val-inkilograms"></a>`kilograms`, `inKilograms`

```sml
val kilograms : real -> mass qty
val inKilograms : mass qty -> real
```

`kilograms x` and `inKilograms q` construct and extract masses in kilograms.

### <a name="val-grams"></a><a name="val-ingrams"></a>`grams`, `inGrams`

```sml
val grams : real -> mass qty
val inGrams : mass qty -> real
```

`grams x` and `inGrams q` construct and extract masses in grams.

### <a name="val-pounds"></a><a name="val-inpounds"></a>`pounds`, `inPounds`

```sml
val pounds : real -> mass qty
val inPounds : mass qty -> real
```

`pounds x` and `inPounds q` construct and extract masses in avoirdupois pounds.

### <a name="val-seconds"></a><a name="val-inseconds"></a>`seconds`, `inSeconds`

```sml
val seconds : real -> time qty
val inSeconds : time qty -> real
```

`seconds x` and `inSeconds q` construct and extract durations in seconds.

### <a name="val-minutes"></a><a name="val-inminutes"></a>`minutes`, `inMinutes`

```sml
val minutes : real -> time qty
val inMinutes : time qty -> real
```

`minutes x` and `inMinutes q` construct and extract durations in minutes.

### <a name="val-hours"></a><a name="val-inhours"></a>`hours`, `inHours`

```sml
val hours : real -> time qty
val inHours : time qty -> real
```

`hours x` and `inHours q` construct and extract durations in hours.

### <a name="val-kelvinpoint"></a><a name="val-inkelvin"></a>`kelvinPoint`, `inKelvin`

```sml
val kelvinPoint : real -> temp point
val inKelvin : temp point -> real
```

`kelvinPoint x` and `inKelvin p` construct and extract absolute temperatures in kelvins.

### <a name="val-celsiuspoint"></a><a name="val-incelsius"></a>`celsiusPoint`, `inCelsius`

```sml
val celsiusPoint : real -> temp point
val inCelsius : temp point -> real
```

`celsiusPoint x` and `inCelsius p` construct and extract absolute temperatures in degrees Celsius.

### <a name="val-fahrenheitpoint"></a><a name="val-infahrenheit"></a>`fahrenheitPoint`, `inFahrenheit`

```sml
val fahrenheitPoint : real -> temp point
val inFahrenheit : temp point -> real
```

`fahrenheitPoint x` and `inFahrenheit p` construct and extract absolute temperatures in degrees Fahrenheit.

### <a name="val-kelvindelta"></a><a name="val-inkelvindelta"></a>`kelvinDelta`, `inKelvinDelta`

```sml
val kelvinDelta : real -> temp qty
val inKelvinDelta : temp qty -> real
```

`kelvinDelta x` and `inKelvinDelta d` construct and extract relative temperature intervals in kelvins/Celsius.

### <a name="val-fahrenheitdelta"></a><a name="val-infahrenheitdelta"></a>`fahrenheitDelta`, `inFahrenheitDelta`

```sml
val fahrenheitDelta : real -> temp qty
val inFahrenheitDelta : temp qty -> real
```

`fahrenheitDelta x` and `inFahrenheitDelta d` construct and extract relative temperature intervals in degrees Fahrenheit.

### <a name="val-radians"></a><a name="val-inradians"></a>`radians`, `inRadians`

```sml
val radians : real -> angle qty
val inRadians : angle qty -> real
```

`radians x` and `inRadians a` construct and extract plane angles in radians.

### <a name="val-degrees"></a><a name="val-indegrees"></a>`degrees`, `inDegrees`

```sml
val degrees : real -> angle qty
val inDegrees : angle qty -> real
```

`degrees x` and `inDegrees a` construct and extract plane angles in degrees.

### <a name="val-meterspersec"></a><a name="val-inmeterspersec"></a>`metersPerSec`, `inMetersPerSec`

```sml
val metersPerSec : real -> velocity qty
val inMetersPerSec : velocity qty -> real
```

`metersPerSec x` and `inMetersPerSec v` construct and extract speeds in m/s.

### <a name="val-kmperhour"></a><a name="val-inkmperhour"></a>`kmPerHour`, `inKmPerHour`

```sml
val kmPerHour : real -> velocity qty
val inKmPerHour : velocity qty -> real
```

`kmPerHour x` and `inKmPerHour v` construct and extract speeds in km/h.

### <a name="val-milesperhour"></a><a name="val-inmilesperhour"></a>`milesPerHour`, `inMilesPerHour`

```sml
val milesPerHour : real -> velocity qty
val inMilesPerHour : velocity qty -> real
```

`milesPerHour x` and `inMilesPerHour v` construct and extract speeds in mph.

### <a name="val-meterspersec2"></a><a name="val-inmeterspersec2"></a>`metersPerSec2`, `inMetersPerSec2`

```sml
val metersPerSec2 : real -> acceleration qty
val inMetersPerSec2 : acceleration qty -> real
```

`metersPerSec2 x` and `inMetersPerSec2 a` construct and extract accelerations in m/s^2.

### <a name="val-newtons"></a><a name="val-innewtons"></a>`newtons`, `inNewtons`

```sml
val newtons : real -> force qty
val inNewtons : force qty -> real
```

`newtons x` and `inNewtons f` construct and extract forces in newtons.

### <a name="val-joules"></a><a name="val-injoules"></a>`joules`, `inJoules`

```sml
val joules : real -> energy qty
val inJoules : energy qty -> real
```

`joules x` and `inJoules e` construct and extract energies in joules.

### <a name="val-newtonmeters"></a><a name="val-innewtonmeters"></a>`newtonMeters`, `inNewtonMeters`

```sml
val newtonMeters : real -> torque qty
val inNewtonMeters : torque qty -> real
```

`newtonMeters x` and `inNewtonMeters tau` construct and extract torques in N\*m (distinct from energy).

### <a name="val-watts"></a><a name="val-inwatts"></a>`watts`, `inWatts`

```sml
val watts : real -> power qty
val inWatts : power qty -> real
```

`watts x` and `inWatts p` construct and extract powers in watts.

### <a name="val-pascals"></a><a name="val-inpascals"></a>`pascals`, `inPascals`

```sml
val pascals : real -> pressure qty
val inPascals : pressure qty -> real
```

`pascals x` and `inPascals p` construct and extract pressures in pascals.

### <a name="val-bars"></a><a name="val-inbars"></a>`bars`, `inBars`

```sml
val bars : real -> pressure qty
val inBars : pressure qty -> real
```

`bars x` and `inBars p` construct and extract pressures in bar.

### <a name="val-psi"></a><a name="val-inpsi"></a>`psi`, `inPsi`

```sml
val psi : real -> pressure qty
val inPsi : pressure qty -> real
```

`psi x` and `inPsi p` construct and extract pressures in psi.

### <a name="val-hertz"></a><a name="val-inhertz"></a>`hertz`, `inHertz`

```sml
val hertz : real -> frequency qty
val inHertz : frequency qty -> real
```

`hertz x` and `inHertz f` construct and extract periodic frequencies in Hz.

### <a name="val-amperes"></a><a name="val-inamperes"></a>`amperes`, `inAmperes`

```sml
val amperes : real -> current qty
val inAmperes : current qty -> real
```

`amperes x` and `inAmperes i` construct and extract currents in amperes.

### <a name="val-volts"></a><a name="val-involts"></a>`volts`, `inVolts`

```sml
val volts : real -> voltage qty
val inVolts : voltage qty -> real
```

`volts x` and `inVolts v` construct and extract electric potentials in volts.

### <a name="val-ohms"></a><a name="val-inohms"></a>`ohms`, `inOhms`

```sml
val ohms : real -> resistance qty
val inOhms : resistance qty -> real
```

`ohms x` and `inOhms r` construct and extract resistances in ohms.

### <a name="val-bytes"></a><a name="val-inbytes"></a>`bytes`, `inBytes`

```sml
val bytes : real -> info qty
val inBytes : info qty -> real
```

`bytes x` and `inBytes b` construct and extract data sizes in bytes.

### <a name="val-kibibytes"></a><a name="val-inkibibytes"></a>`kibibytes`, `inKibibytes`

```sml
val kibibytes : real -> info qty
val inKibibytes : info qty -> real
```

`kibibytes x` and `inKibibytes b` construct and extract data sizes in KiB.

## Curated Cross-Dimension Physics &amp; Engineering Combinators

### <a name="val-areafromlengths"></a>`areaFromLengths`

```sml
val areaFromLengths : length qty * length qty -> area qty
```

`areaFromLengths (w, h)` computes area `w * h`.

### <a name="val-volumefromarealength"></a>`volumeFromAreaLength`

```sml
val volumeFromAreaLength : area qty * length qty -> volume qty
```

`volumeFromAreaLength (a, h)` computes volume `a * h`.

### <a name="val-velocityfromlengthtime"></a>`velocityFromLengthTime`

```sml
val velocityFromLengthTime : length qty * time qty -> velocity qty
```

`velocityFromLengthTime (d, t)` computes velocity `d / t`.

### <a name="val-lengthfromvelocitytime"></a>`lengthFromVelocityTime`

```sml
val lengthFromVelocityTime : velocity qty * time qty -> length qty
```

`lengthFromVelocityTime (v, t)` computes distance `v * t`.

### <a name="val-timefromlengthvelocity"></a>`timeFromLengthVelocity`

```sml
val timeFromLengthVelocity : length qty * velocity qty -> time qty
```

`timeFromLengthVelocity (d, v)` computes travel time `d / v`.

### <a name="val-accelfromvelocitytime"></a>`accelFromVelocityTime`

```sml
val accelFromVelocityTime : velocity qty * time qty -> acceleration qty
```

`accelFromVelocityTime (dv, t)` computes acceleration `dv / t`.

### <a name="val-velocityfromacceltime"></a>`velocityFromAccelTime`

```sml
val velocityFromAccelTime : acceleration qty * time qty -> velocity qty
```

`velocityFromAccelTime (a, t)` computes velocity change `a * t`.

### <a name="val-forcefrommassaccel"></a>`forceFromMassAccel`

```sml
val forceFromMassAccel : mass qty * acceleration qty -> force qty
```

`forceFromMassAccel (m, a)` computes Newton's second law `F = m * a`.

### <a name="val-accelfromforcemass"></a>`accelFromForceMass`

```sml
val accelFromForceMass : force qty * mass qty -> acceleration qty
```

`accelFromForceMass (f, m)` computes `a = F / m`.

### <a name="val-energyfromforcelength"></a>`energyFromForceLength`

```sml
val energyFromForceLength : force qty * length qty -> energy qty
```

`energyFromForceLength (f, d)` computes mechanical work `W = F * d`.

### <a name="val-torquefromforcelength"></a>`torqueFromForceLength`

```sml
val torqueFromForceLength : force qty * length qty -> torque qty
```

`torqueFromForceLength (f, r)` computes torque `tau = F * r` (distinct static type from [`energy`](#type-energy)).

### <a name="val-powerfromenergytime"></a>`powerFromEnergyTime`

```sml
val powerFromEnergyTime : energy qty * time qty -> power qty
```

`powerFromEnergyTime (e, t)` computes `P = E / t`.

### <a name="val-energyfrompowertime"></a>`energyFromPowerTime`

```sml
val energyFromPowerTime : power qty * time qty -> energy qty
```

`energyFromPowerTime (p, t)` computes `E = P * t`.

### <a name="val-pressurefromforcearea"></a>`pressureFromForceArea`

```sml
val pressureFromForceArea : force qty * area qty -> pressure qty
```

`pressureFromForceArea (f, a)` computes `p = F / A`.

### <a name="val-forcefrompressurearea"></a>`forceFromPressureArea`

```sml
val forceFromPressureArea : pressure qty * area qty -> force qty
```

`forceFromPressureArea (p, a)` computes `F = p * A`.

### <a name="val-densityfrommassvolume"></a>`densityFromMassVolume`

```sml
val densityFromMassVolume : mass qty * volume qty -> density qty
```

`densityFromMassVolume (m, v)` computes `rho = m / V`.

### <a name="val-massfromdensityvolume"></a>`massFromDensityVolume`

```sml
val massFromDensityVolume : density qty * volume qty -> mass qty
```

`massFromDensityVolume (rho, v)` computes `m = rho * V`.

### <a name="val-momentumfrommassvelocity"></a>`momentumFromMassVelocity`

```sml
val momentumFromMassVelocity : mass qty * velocity qty -> momentum qty
```

`momentumFromMassVelocity (m, v)` computes `p = m * v`.

### <a name="val-freqfromperiod"></a>`freqFromPeriod`

```sml
val freqFromPeriod : time qty -> frequency qty
```

`freqFromPeriod t` computes `f = 1 / T`.

### <a name="val-periodfromfreq"></a>`periodFromFreq`

```sml
val periodFromFreq : frequency qty -> time qty
```

`periodFromFreq f` computes `T = 1 / f`.

### <a name="val-angularvelfromangletime"></a>`angularVelFromAngleTime`

```sml
val angularVelFromAngleTime : angle qty * time qty -> angular_vel qty
```

`angularVelFromAngleTime (theta, t)` computes `omega = theta / t`.

### <a name="val-voltagefromcurrentresistance"></a>`voltageFromCurrentResistance`

```sml
val voltageFromCurrentResistance : current qty * resistance qty -> voltage qty
```

`voltageFromCurrentResistance (i, r)` computes Ohm's law `V = I * R`.

### <a name="val-powerfromvoltagecurrent"></a>`powerFromVoltageCurrent`

```sml
val powerFromVoltageCurrent : voltage qty * current qty -> power qty
```

`powerFromVoltageCurrent (v, i)` computes electrical power `P = V * I`.

### <a name="val-chargefromcurrenttime"></a>`chargeFromCurrentTime`

```sml
val chargeFromCurrentTime : current qty * time qty -> charge qty
```

`chargeFromCurrentTime (i, t)` computes electric charge `Q = I * t`.

### <a name="val-kineticenergy"></a>`kineticEnergy`

```sml
val kineticEnergy : mass qty * velocity qty -> energy qty
```

`kineticEnergy (m, v)` computes `0.5 * m * v^2`.

### <a name="val-potentialenergy"></a>`potentialEnergy`

```sml
val potentialEnergy : mass qty * acceleration qty * length qty -> energy qty
```

`potentialEnergy (m, g, h)` computes gravitational potential energy `m * g * h`.

### <a name="val-sinangle"></a>`sinAngle`

```sml
val sinAngle : angle qty -> real
```

`sinAngle a` computes `sin(a)` from a typed `angle qty`.

### <a name="val-cosangle"></a>`cosAngle`

```sml
val cosAngle : angle qty -> real
```

`cosAngle a` computes `cos(a)` from a typed `angle qty`.

### <a name="val-tanangle"></a>`tanAngle`

```sml
val tanAngle : angle qty -> real
```

`tanAngle a` computes `tan(a)` from a typed `angle qty`.

### <a name="val-atan2same"></a>`atan2Same`

```sml
val atan2Same : 'd qty * 'd qty -> angle qty
```

`atan2Same (y, x)` computes `atan2(y, x)` as an `angle qty` for two quantities of identical static dimension `'d`.

## Lossless Dynamic \`Quantity\` Bridges

### <a name="val-tagunit"></a>`tagUnit`

```sml
val tagUnit : 'd dim_tag -> Unit.t
```

`tagUnit tag` returns the canonical SI [`Unit.t`](../sig/UNIT.md#type-t) associated with witness `tag`.

### <a name="val-todyn"></a>`toDyn`

```sml
val toDyn : 'd dim_tag -> 'd qty -> Quantity.t
```

`toDyn tag q` converts static `q` into a dynamic [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t) in `tagUnit tag`.

### <a name="val-fromdyn"></a>`fromDyn`

```sml
val fromDyn : 'd dim_tag -> Quantity.t -> 'd qty
```

`fromDyn tag q` validates dynamic `q` against `tagUnit tag` and wraps it as a static `'d qty`.

### <a name="val-pointtodyn"></a>`pointToDyn`

```sml
val pointToDyn : 'd dim_tag -> 'd point -> Quantity.point
```

`pointToDyn tag p` converts static affine point `p` to dynamic [`Quantity.point`](../sig/QUANTITY_POLY.md#val-point).

### <a name="val-pointfromdyn"></a>`pointFromDyn`

```sml
val pointFromDyn : 'd dim_tag -> Quantity.point -> 'd point
```

`pointFromDyn tag p` validates dynamic `p` against `tagUnit tag` and wraps it as `'d point`.

---

<sub>Generated by runedoc from lib/units/static\_qty\_sig.sml; do not edit.</sub>
