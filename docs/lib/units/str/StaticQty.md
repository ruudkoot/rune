# structure StaticQty

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **StaticQty**

|  |  |
| --- | --- |
| Signature | [`STATIC_QTY`](../sig/STATIC_QTY.md) |
| Status | required |
| Members | 206 |
| Tests | not listed |
| Source | [lib/units/static\_qty.sml](../../../../lib/units/static_qty.sml) |

## Synopsis

```sml
structure StaticQty :> STATIC_QTY
```

Ergonomic Standard ML '97 compile-time static dimensional layer using
concrete phantom types (`'d qty` for linear/relative quantities and
`'d point` for affine absolute scales) across 38 standard SI/engineering
dimensions, avoiding HM difference-list occurs-check and value-restriction
hazards while providing curated cross-dimension combinators and lossless
bridges to dynamic [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t).

## Members

What each means is on [`STATIC_QTY`](../sig/STATIC_QTY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`absorbed_dose`](../sig/STATIC_QTY.md#type-absorbed_dose) | *a type of its own* |
| type | [`acceleration`](../sig/STATIC_QTY.md#type-acceleration) | *a type of its own* |
| type | [`activity`](../sig/STATIC_QTY.md#type-activity) | *a type of its own* |
| type | [`amount`](../sig/STATIC_QTY.md#type-amount) | *a type of its own* |
| type | [`angle`](../sig/STATIC_QTY.md#type-angle) | *a type of its own* |
| type | [`angular_vel`](../sig/STATIC_QTY.md#type-angular_vel) | *a type of its own* |
| type | [`area`](../sig/STATIC_QTY.md#type-area) | *a type of its own* |
| type | [`capacitance`](../sig/STATIC_QTY.md#type-capacitance) | *a type of its own* |
| type | [`charge`](../sig/STATIC_QTY.md#type-charge) | *a type of its own* |
| type | [`concentration`](../sig/STATIC_QTY.md#type-concentration) | *a type of its own* |
| type | [`conductance`](../sig/STATIC_QTY.md#type-conductance) | *a type of its own* |
| type | [`current`](../sig/STATIC_QTY.md#type-current) | *a type of its own* |
| type | [`density`](../sig/STATIC_QTY.md#type-density) | *a type of its own* |
| type | [`dim_tag`](../sig/STATIC_QTY.md#type-dim_tag) | *a type of its own* |
| type | [`dimensionless`](../sig/STATIC_QTY.md#type-dimensionless) | *a type of its own* |
| type | [`dynamic_viscosity`](../sig/STATIC_QTY.md#type-dynamic_viscosity) | *a type of its own* |
| type | [`energy`](../sig/STATIC_QTY.md#type-energy) | *a type of its own* |
| type | [`entropy`](../sig/STATIC_QTY.md#type-entropy) | *a type of its own* |
| type | [`equivalent_dose`](../sig/STATIC_QTY.md#type-equivalent_dose) | *a type of its own* |
| type | [`force`](../sig/STATIC_QTY.md#type-force) | *a type of its own* |
| type | [`frequency`](../sig/STATIC_QTY.md#type-frequency) | *a type of its own* |
| type | [`inductance`](../sig/STATIC_QTY.md#type-inductance) | *a type of its own* |
| type | [`info`](../sig/STATIC_QTY.md#type-info) | *a type of its own* |
| type | [`length`](../sig/STATIC_QTY.md#type-length) | *a type of its own* |
| type | [`luminosity`](../sig/STATIC_QTY.md#type-luminosity) | *a type of its own* |
| type | [`magnetic_field`](../sig/STATIC_QTY.md#type-magnetic_field) | *a type of its own* |
| type | [`magnetic_flux`](../sig/STATIC_QTY.md#type-magnetic_flux) | *a type of its own* |
| type | [`mass`](../sig/STATIC_QTY.md#type-mass) | *a type of its own* |
| type | [`molar_mass`](../sig/STATIC_QTY.md#type-molar_mass) | *a type of its own* |
| type | [`momentum`](../sig/STATIC_QTY.md#type-momentum) | *a type of its own* |
| type | [`point`](../sig/STATIC_QTY.md#type-point) | *a type of its own* |
| type | [`power`](../sig/STATIC_QTY.md#type-power) | *a type of its own* |
| type | [`pressure`](../sig/STATIC_QTY.md#type-pressure) | *a type of its own* |
| type | [`qty`](../sig/STATIC_QTY.md#type-qty) | *a type of its own* |
| type | [`resistance`](../sig/STATIC_QTY.md#type-resistance) | *a type of its own* |
| type | [`solid_angle`](../sig/STATIC_QTY.md#type-solid_angle) | *a type of its own* |
| type | [`temp`](../sig/STATIC_QTY.md#type-temp) | *a type of its own* |
| type | [`time`](../sig/STATIC_QTY.md#type-time) | *a type of its own* |
| type | [`torque`](../sig/STATIC_QTY.md#type-torque) | *a type of its own* |
| type | [`velocity`](../sig/STATIC_QTY.md#type-velocity) | *a type of its own* |
| type | [`voltage`](../sig/STATIC_QTY.md#type-voltage) | *a type of its own* |
| type | [`volume`](../sig/STATIC_QTY.md#type-volume) | *a type of its own* |
| val | [`abs`](../sig/STATIC_QTY.md#val-abs) | `'a qty -> 'a qty` |
| val | [`accelFromForceMass`](../sig/STATIC_QTY.md#val-accelfromforcemass) | `force qty * mass qty -> acceleration qty` |
| val | [`accelFromVelocityTime`](../sig/STATIC_QTY.md#val-accelfromvelocitytime) | `velocity qty * time qty -> acceleration qty` |
| val | [`add`](../sig/STATIC_QTY.md#val-add) | `'a qty * 'a qty -> 'a qty` |
| val | [`amperes`](../sig/STATIC_QTY.md#val-amperes) | `real -> current qty` |
| val | [`angularVelFromAngleTime`](../sig/STATIC_QTY.md#val-angularvelfromangletime) | `angle qty * time qty -> angular_vel qty` |
| val | [`areaFromLengths`](../sig/STATIC_QTY.md#val-areafromlengths) | `length qty * length qty -> area qty` |
| val | [`atan2Same`](../sig/STATIC_QTY.md#val-atan2same) | `'a qty * 'a qty -> angle qty` |
| val | [`bars`](../sig/STATIC_QTY.md#val-bars) | `real -> pressure qty` |
| val | [`bytes`](../sig/STATIC_QTY.md#val-bytes) | `real -> info qty` |
| val | [`celsiusPoint`](../sig/STATIC_QTY.md#val-celsiuspoint) | `real -> temp point` |
| val | [`chargeFromCurrentTime`](../sig/STATIC_QTY.md#val-chargefromcurrenttime) | `current qty * time qty -> charge qty` |
| val | [`clamp`](../sig/STATIC_QTY.md#val-clamp) | `{hi : 'a qty, lo : 'a qty} -> 'a qty -> 'a qty` |
| val | [`close`](../sig/STATIC_QTY.md#val-close) | `{absTol : real, relTol : real} -> 'a qty * 'a qty -> bool` |
| val | [`compare`](../sig/STATIC_QTY.md#val-compare) | `'a qty * 'a qty -> order` |
| val | [`cosAngle`](../sig/STATIC_QTY.md#val-cosangle) | `angle qty -> real` |
| val | [`degrees`](../sig/STATIC_QTY.md#val-degrees) | `real -> angle qty` |
| val | [`densityFromMassVolume`](../sig/STATIC_QTY.md#val-densityfrommassvolume) | `mass qty * volume qty -> density qty` |
| val | [`energyFromForceLength`](../sig/STATIC_QTY.md#val-energyfromforcelength) | `force qty * length qty -> energy qty` |
| val | [`energyFromPowerTime`](../sig/STATIC_QTY.md#val-energyfrompowertime) | `power qty * time qty -> energy qty` |
| val | [`fahrenheitDelta`](../sig/STATIC_QTY.md#val-fahrenheitdelta) | `real -> temp qty` |
| val | [`fahrenheitPoint`](../sig/STATIC_QTY.md#val-fahrenheitpoint) | `real -> temp point` |
| val | [`feet`](../sig/STATIC_QTY.md#val-feet) | `real -> length qty` |
| val | [`forceFromMassAccel`](../sig/STATIC_QTY.md#val-forcefrommassaccel) | `mass qty * acceleration qty -> force qty` |
| val | [`forceFromPressureArea`](../sig/STATIC_QTY.md#val-forcefrompressurearea) | `pressure qty * area qty -> force qty` |
| val | [`freqFromPeriod`](../sig/STATIC_QTY.md#val-freqfromperiod) | `time qty -> frequency qty` |
| val | [`fromDyn`](../sig/STATIC_QTY.md#val-fromdyn) | `'a dim_tag -> Quantity.t -> 'a qty` |
| val | [`grams`](../sig/STATIC_QTY.md#val-grams) | `real -> mass qty` |
| val | [`hertz`](../sig/STATIC_QTY.md#val-hertz) | `real -> frequency qty` |
| val | [`hours`](../sig/STATIC_QTY.md#val-hours) | `real -> time qty` |
| val | [`inAmperes`](../sig/STATIC_QTY.md#val-inamperes) | `current qty -> real` |
| val | [`inBars`](../sig/STATIC_QTY.md#val-inbars) | `pressure qty -> real` |
| val | [`inBytes`](../sig/STATIC_QTY.md#val-inbytes) | `info qty -> real` |
| val | [`inCelsius`](../sig/STATIC_QTY.md#val-incelsius) | `temp point -> real` |
| val | [`inDegrees`](../sig/STATIC_QTY.md#val-indegrees) | `angle qty -> real` |
| val | [`inFahrenheit`](../sig/STATIC_QTY.md#val-infahrenheit) | `temp point -> real` |
| val | [`inFahrenheitDelta`](../sig/STATIC_QTY.md#val-infahrenheitdelta) | `temp qty -> real` |
| val | [`inFeet`](../sig/STATIC_QTY.md#val-infeet) | `length qty -> real` |
| val | [`inGrams`](../sig/STATIC_QTY.md#val-ingrams) | `mass qty -> real` |
| val | [`inHertz`](../sig/STATIC_QTY.md#val-inhertz) | `frequency qty -> real` |
| val | [`inHours`](../sig/STATIC_QTY.md#val-inhours) | `time qty -> real` |
| val | [`inInches`](../sig/STATIC_QTY.md#val-ininches) | `length qty -> real` |
| val | [`inJoules`](../sig/STATIC_QTY.md#val-injoules) | `energy qty -> real` |
| val | [`inKelvin`](../sig/STATIC_QTY.md#val-inkelvin) | `temp point -> real` |
| val | [`inKelvinDelta`](../sig/STATIC_QTY.md#val-inkelvindelta) | `temp qty -> real` |
| val | [`inKibibytes`](../sig/STATIC_QTY.md#val-inkibibytes) | `info qty -> real` |
| val | [`inKilograms`](../sig/STATIC_QTY.md#val-inkilograms) | `mass qty -> real` |
| val | [`inKilometers`](../sig/STATIC_QTY.md#val-inkilometers) | `length qty -> real` |
| val | [`inKmPerHour`](../sig/STATIC_QTY.md#val-inkmperhour) | `velocity qty -> real` |
| val | [`inMeters`](../sig/STATIC_QTY.md#val-inmeters) | `length qty -> real` |
| val | [`inMetersPerSec`](../sig/STATIC_QTY.md#val-inmeterspersec) | `velocity qty -> real` |
| val | [`inMetersPerSec2`](../sig/STATIC_QTY.md#val-inmeterspersec2) | `acceleration qty -> real` |
| val | [`inMiles`](../sig/STATIC_QTY.md#val-inmiles) | `length qty -> real` |
| val | [`inMilesPerHour`](../sig/STATIC_QTY.md#val-inmilesperhour) | `velocity qty -> real` |
| val | [`inMinutes`](../sig/STATIC_QTY.md#val-inminutes) | `time qty -> real` |
| val | [`inNewtonMeters`](../sig/STATIC_QTY.md#val-innewtonmeters) | `torque qty -> real` |
| val | [`inNewtons`](../sig/STATIC_QTY.md#val-innewtons) | `force qty -> real` |
| val | [`inOhms`](../sig/STATIC_QTY.md#val-inohms) | `resistance qty -> real` |
| val | [`inPascals`](../sig/STATIC_QTY.md#val-inpascals) | `pressure qty -> real` |
| val | [`inPounds`](../sig/STATIC_QTY.md#val-inpounds) | `mass qty -> real` |
| val | [`inPsi`](../sig/STATIC_QTY.md#val-inpsi) | `pressure qty -> real` |
| val | [`inRadians`](../sig/STATIC_QTY.md#val-inradians) | `angle qty -> real` |
| val | [`inSeconds`](../sig/STATIC_QTY.md#val-inseconds) | `time qty -> real` |
| val | [`inVolts`](../sig/STATIC_QTY.md#val-involts) | `voltage qty -> real` |
| val | [`inWatts`](../sig/STATIC_QTY.md#val-inwatts) | `power qty -> real` |
| val | [`inches`](../sig/STATIC_QTY.md#val-inches) | `real -> length qty` |
| val | [`joules`](../sig/STATIC_QTY.md#val-joules) | `real -> energy qty` |
| val | [`kelvinDelta`](../sig/STATIC_QTY.md#val-kelvindelta) | `real -> temp qty` |
| val | [`kelvinPoint`](../sig/STATIC_QTY.md#val-kelvinpoint) | `real -> temp point` |
| val | [`kibibytes`](../sig/STATIC_QTY.md#val-kibibytes) | `real -> info qty` |
| val | [`kilograms`](../sig/STATIC_QTY.md#val-kilograms) | `real -> mass qty` |
| val | [`kilometers`](../sig/STATIC_QTY.md#val-kilometers) | `real -> length qty` |
| val | [`kineticEnergy`](../sig/STATIC_QTY.md#val-kineticenergy) | `mass qty * velocity qty -> energy qty` |
| val | [`kmPerHour`](../sig/STATIC_QTY.md#val-kmperhour) | `real -> velocity qty` |
| val | [`lengthFromVelocityTime`](../sig/STATIC_QTY.md#val-lengthfromvelocitytime) | `velocity qty * time qty -> length qty` |
| val | [`lerp`](../sig/STATIC_QTY.md#val-lerp) | `'a qty * 'a qty * real -> 'a qty` |
| val | [`massFromDensityVolume`](../sig/STATIC_QTY.md#val-massfromdensityvolume) | `density qty * volume qty -> mass qty` |
| val | [`max`](../sig/STATIC_QTY.md#val-max) | `'a qty * 'a qty -> 'a qty` |
| val | [`mean`](../sig/STATIC_QTY.md#val-mean) | `'a qty list -> 'a qty` |
| val | [`meters`](../sig/STATIC_QTY.md#val-meters) | `real -> length qty` |
| val | [`metersPerSec`](../sig/STATIC_QTY.md#val-meterspersec) | `real -> velocity qty` |
| val | [`metersPerSec2`](../sig/STATIC_QTY.md#val-meterspersec2) | `real -> acceleration qty` |
| val | [`miles`](../sig/STATIC_QTY.md#val-miles) | `real -> length qty` |
| val | [`milesPerHour`](../sig/STATIC_QTY.md#val-milesperhour) | `real -> velocity qty` |
| val | [`min`](../sig/STATIC_QTY.md#val-min) | `'a qty * 'a qty -> 'a qty` |
| val | [`minutes`](../sig/STATIC_QTY.md#val-minutes) | `real -> time qty` |
| val | [`momentumFromMassVelocity`](../sig/STATIC_QTY.md#val-momentumfrommassvelocity) | `mass qty * velocity qty -> momentum qty` |
| val | [`neg`](../sig/STATIC_QTY.md#val-neg) | `'a qty -> 'a qty` |
| val | [`newtonMeters`](../sig/STATIC_QTY.md#val-newtonmeters) | `real -> torque qty` |
| val | [`newtons`](../sig/STATIC_QTY.md#val-newtons) | `real -> force qty` |
| val | [`ohms`](../sig/STATIC_QTY.md#val-ohms) | `real -> resistance qty` |
| val | [`pascals`](../sig/STATIC_QTY.md#val-pascals) | `real -> pressure qty` |
| val | [`periodFromFreq`](../sig/STATIC_QTY.md#val-periodfromfreq) | `frequency qty -> time qty` |
| val | [`pointAdd`](../sig/STATIC_QTY.md#val-pointadd) | `'a point * 'a qty -> 'a point` |
| val | [`pointCompare`](../sig/STATIC_QTY.md#val-pointcompare) | `'a point * 'a point -> order` |
| val | [`pointFromDyn`](../sig/STATIC_QTY.md#val-pointfromdyn) | `'a dim_tag -> Quantity.point -> 'a point` |
| val | [`pointMax`](../sig/STATIC_QTY.md#val-pointmax) | `'a point * 'a point -> 'a point` |
| val | [`pointMin`](../sig/STATIC_QTY.md#val-pointmin) | `'a point * 'a point -> 'a point` |
| val | [`pointSub`](../sig/STATIC_QTY.md#val-pointsub) | `'a point * 'a point -> 'a qty` |
| val | [`pointToDyn`](../sig/STATIC_QTY.md#val-pointtodyn) | `'a dim_tag -> 'a point -> Quantity.point` |
| val | [`potentialEnergy`](../sig/STATIC_QTY.md#val-potentialenergy) | `mass qty * acceleration qty * length qty -> energy qty` |
| val | [`pounds`](../sig/STATIC_QTY.md#val-pounds) | `real -> mass qty` |
| val | [`powerFromEnergyTime`](../sig/STATIC_QTY.md#val-powerfromenergytime) | `energy qty * time qty -> power qty` |
| val | [`powerFromVoltageCurrent`](../sig/STATIC_QTY.md#val-powerfromvoltagecurrent) | `voltage qty * current qty -> power qty` |
| val | [`pressureFromForceArea`](../sig/STATIC_QTY.md#val-pressurefromforcearea) | `force qty * area qty -> pressure qty` |
| val | [`psi`](../sig/STATIC_QTY.md#val-psi) | `real -> pressure qty` |
| val | [`radians`](../sig/STATIC_QTY.md#val-radians) | `real -> angle qty` |
| val | [`ratio`](../sig/STATIC_QTY.md#val-ratio) | `'a qty * 'a qty -> real` |
| val | [`scale`](../sig/STATIC_QTY.md#val-scale) | `real * 'a qty -> 'a qty` |
| val | [`seconds`](../sig/STATIC_QTY.md#val-seconds) | `real -> time qty` |
| val | [`sinAngle`](../sig/STATIC_QTY.md#val-sinangle) | `angle qty -> real` |
| val | [`sub`](../sig/STATIC_QTY.md#val-sub) | `'a qty * 'a qty -> 'a qty` |
| val | [`sum`](../sig/STATIC_QTY.md#val-sum) | `'a qty list -> 'a qty` |
| val | [`tagAbsorbedDose`](../sig/STATIC_QTY.md#val-tagabsorbeddose) | `absorbed_dose dim_tag` |
| val | [`tagAcceleration`](../sig/STATIC_QTY.md#val-tagacceleration) | `acceleration dim_tag` |
| val | [`tagActivity`](../sig/STATIC_QTY.md#val-tagactivity) | `activity dim_tag` |
| val | [`tagAmount`](../sig/STATIC_QTY.md#val-tagamount) | `amount dim_tag` |
| val | [`tagAngle`](../sig/STATIC_QTY.md#val-tagangle) | `angle dim_tag` |
| val | [`tagAngularVel`](../sig/STATIC_QTY.md#val-tagangularvel) | `angular_vel dim_tag` |
| val | [`tagArea`](../sig/STATIC_QTY.md#val-tagarea) | `area dim_tag` |
| val | [`tagCapacitance`](../sig/STATIC_QTY.md#val-tagcapacitance) | `capacitance dim_tag` |
| val | [`tagCharge`](../sig/STATIC_QTY.md#val-tagcharge) | `charge dim_tag` |
| val | [`tagConcentration`](../sig/STATIC_QTY.md#val-tagconcentration) | `concentration dim_tag` |
| val | [`tagConductance`](../sig/STATIC_QTY.md#val-tagconductance) | `conductance dim_tag` |
| val | [`tagCurrent`](../sig/STATIC_QTY.md#val-tagcurrent) | `current dim_tag` |
| val | [`tagDensity`](../sig/STATIC_QTY.md#val-tagdensity) | `density dim_tag` |
| val | [`tagDimensionless`](../sig/STATIC_QTY.md#val-tagdimensionless) | `dimensionless dim_tag` |
| val | [`tagDynamicViscosity`](../sig/STATIC_QTY.md#val-tagdynamicviscosity) | `dynamic_viscosity dim_tag` |
| val | [`tagEnergy`](../sig/STATIC_QTY.md#val-tagenergy) | `energy dim_tag` |
| val | [`tagEntropy`](../sig/STATIC_QTY.md#val-tagentropy) | `entropy dim_tag` |
| val | [`tagEquivalentDose`](../sig/STATIC_QTY.md#val-tagequivalentdose) | `equivalent_dose dim_tag` |
| val | [`tagForce`](../sig/STATIC_QTY.md#val-tagforce) | `force dim_tag` |
| val | [`tagFrequency`](../sig/STATIC_QTY.md#val-tagfrequency) | `frequency dim_tag` |
| val | [`tagInductance`](../sig/STATIC_QTY.md#val-taginductance) | `inductance dim_tag` |
| val | [`tagInfo`](../sig/STATIC_QTY.md#val-taginfo) | `info dim_tag` |
| val | [`tagLength`](../sig/STATIC_QTY.md#val-taglength) | `length dim_tag` |
| val | [`tagLuminosity`](../sig/STATIC_QTY.md#val-tagluminosity) | `luminosity dim_tag` |
| val | [`tagMagneticField`](../sig/STATIC_QTY.md#val-tagmagneticfield) | `magnetic_field dim_tag` |
| val | [`tagMagneticFlux`](../sig/STATIC_QTY.md#val-tagmagneticflux) | `magnetic_flux dim_tag` |
| val | [`tagMass`](../sig/STATIC_QTY.md#val-tagmass) | `mass dim_tag` |
| val | [`tagMolarMass`](../sig/STATIC_QTY.md#val-tagmolarmass) | `molar_mass dim_tag` |
| val | [`tagMomentum`](../sig/STATIC_QTY.md#val-tagmomentum) | `momentum dim_tag` |
| val | [`tagPower`](../sig/STATIC_QTY.md#val-tagpower) | `power dim_tag` |
| val | [`tagPressure`](../sig/STATIC_QTY.md#val-tagpressure) | `pressure dim_tag` |
| val | [`tagResistance`](../sig/STATIC_QTY.md#val-tagresistance) | `resistance dim_tag` |
| val | [`tagSolidAngle`](../sig/STATIC_QTY.md#val-tagsolidangle) | `solid_angle dim_tag` |
| val | [`tagTemp`](../sig/STATIC_QTY.md#val-tagtemp) | `temp dim_tag` |
| val | [`tagTime`](../sig/STATIC_QTY.md#val-tagtime) | `time dim_tag` |
| val | [`tagTorque`](../sig/STATIC_QTY.md#val-tagtorque) | `torque dim_tag` |
| val | [`tagUnit`](../sig/STATIC_QTY.md#val-tagunit) | `'a dim_tag -> Unit.t` |
| val | [`tagVelocity`](../sig/STATIC_QTY.md#val-tagvelocity) | `velocity dim_tag` |
| val | [`tagVoltage`](../sig/STATIC_QTY.md#val-tagvoltage) | `voltage dim_tag` |
| val | [`tagVolume`](../sig/STATIC_QTY.md#val-tagvolume) | `volume dim_tag` |
| val | [`tanAngle`](../sig/STATIC_QTY.md#val-tanangle) | `angle qty -> real` |
| val | [`timeFromLengthVelocity`](../sig/STATIC_QTY.md#val-timefromlengthvelocity) | `length qty * velocity qty -> time qty` |
| val | [`toDyn`](../sig/STATIC_QTY.md#val-todyn) | `'a dim_tag -> 'a qty -> Quantity.t` |
| val | [`torqueFromForceLength`](../sig/STATIC_QTY.md#val-torquefromforcelength) | `force qty * length qty -> torque qty` |
| val | [`velocityFromAccelTime`](../sig/STATIC_QTY.md#val-velocityfromacceltime) | `acceleration qty * time qty -> velocity qty` |
| val | [`velocityFromLengthTime`](../sig/STATIC_QTY.md#val-velocityfromlengthtime) | `length qty * time qty -> velocity qty` |
| val | [`voltageFromCurrentResistance`](../sig/STATIC_QTY.md#val-voltagefromcurrentresistance) | `current qty * resistance qty -> voltage qty` |
| val | [`volts`](../sig/STATIC_QTY.md#val-volts) | `real -> voltage qty` |
| val | [`volumeFromAreaLength`](../sig/STATIC_QTY.md#val-volumefromarealength) | `area qty * length qty -> volume qty` |
| val | [`watts`](../sig/STATIC_QTY.md#val-watts) | `real -> power qty` |
| val | [`zero`](../sig/STATIC_QTY.md#val-zero) | `unit -> 'a qty` |

---

<sub>Generated by runedoc from lib/units/static\_qty.sml; do not edit.</sub>
