# structure SiUnits

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **SiUnits**

|  |  |
| --- | --- |
| Signature | [`SI_UNITS`](../sig/SI_UNITS.md) |
| Status | required |
| Members | 131 |
| Tests | not listed |
| Source | [lib/units/si\_units.sml](../../../../lib/units/si_units.sml) |

## Synopsis

```sml
structure SiUnits :> SI_UNITS
```

Ergonomic pre-constructed [`Unit.t`](../sig/UNIT.md#type-t) constants across SI 2019, CGS/Gaussian/
ESU/EMU, Imperial, US Customary, Nautical, Astronomical, Atomic/Hartree,
Planck, Typography/CSS, IEC binary, affine temperatures, and logarithmic
scales, plus lossless `lib/calendar` temporal bridges.

## Members

What each means is on [`SI_UNITS`](../sig/SI_UNITS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`abAmpere`](../sig/SI_UNITS.md#val-abampere) | `Unit.t` |
| val | [`acre`](../sig/SI_UNITS.md#val-acre) | `Unit.t` |
| val | [`ampere`](../sig/SI_UNITS.md#val-ampere) | `Unit.t` |
| val | [`angstrom`](../sig/SI_UNITS.md#val-angstrom) | `Unit.t` |
| val | [`arcmin`](../sig/SI_UNITS.md#val-arcmin) | `Unit.t` |
| val | [`arcsec`](../sig/SI_UNITS.md#val-arcsec) | `Unit.t` |
| val | [`atm`](../sig/SI_UNITS.md#val-atm) | `Unit.t` |
| val | [`au`](../sig/SI_UNITS.md#val-au) | `Unit.t` |
| val | [`bar`](../sig/SI_UNITS.md#val-bar) | `Unit.t` |
| val | [`barn`](../sig/SI_UNITS.md#val-barn) | `Unit.t` |
| val | [`becquerel`](../sig/SI_UNITS.md#val-becquerel) | `Unit.t` |
| val | [`bel`](../sig/SI_UNITS.md#val-bel) | `Unit.t` |
| val | [`bit`](../sig/SI_UNITS.md#val-bit) | `Unit.t` |
| val | [`bohr`](../sig/SI_UNITS.md#val-bohr) | `Unit.t` |
| val | [`btuIt`](../sig/SI_UNITS.md#val-btuit) | `Unit.t` |
| val | [`byte`](../sig/SI_UNITS.md#val-byte) | `Unit.t` |
| val | [`calorieIt`](../sig/SI_UNITS.md#val-calorieit) | `Unit.t` |
| val | [`calorieTh`](../sig/SI_UNITS.md#val-calorieth) | `Unit.t` |
| val | [`candela`](../sig/SI_UNITS.md#val-candela) | `Unit.t` |
| val | [`centimeter`](../sig/SI_UNITS.md#val-centimeter) | `Unit.t` |
| val | [`coulomb`](../sig/SI_UNITS.md#val-coulomb) | `Unit.t` |
| val | [`cssPixel`](../sig/SI_UNITS.md#val-csspixel) | `Unit.t` |
| val | [`dBSPL`](../sig/SI_UNITS.md#val-dbspl) | `Unit.t` |
| val | [`dBV`](../sig/SI_UNITS.md#val-dbv) | `Unit.t` |
| val | [`dBW`](../sig/SI_UNITS.md#val-dbw) | `Unit.t` |
| val | [`dBm`](../sig/SI_UNITS.md#val-dbm) | `Unit.t` |
| val | [`dalton`](../sig/SI_UNITS.md#val-dalton) | `Unit.t` |
| val | [`day`](../sig/SI_UNITS.md#val-day) | `Unit.t` |
| val | [`decade`](../sig/SI_UNITS.md#val-decade) | `Unit.t` |
| val | [`decibel`](../sig/SI_UNITS.md#val-decibel) | `Unit.t` |
| val | [`degC`](../sig/SI_UNITS.md#val-degc) | `Unit.t` |
| val | [`degF`](../sig/SI_UNITS.md#val-degf) | `Unit.t` |
| val | [`degR`](../sig/SI_UNITS.md#val-degr) | `Unit.t` |
| val | [`degree`](../sig/SI_UNITS.md#val-degree) | `Unit.t` |
| val | [`deltaDegC`](../sig/SI_UNITS.md#val-deltadegc) | `Unit.t` |
| val | [`deltaDegF`](../sig/SI_UNITS.md#val-deltadegf) | `Unit.t` |
| val | [`dyne`](../sig/SI_UNITS.md#val-dyne) | `Unit.t` |
| val | [`electronVolt`](../sig/SI_UNITS.md#val-electronvolt) | `Unit.t` |
| val | [`erg`](../sig/SI_UNITS.md#val-erg) | `Unit.t` |
| val | [`farad`](../sig/SI_UNITS.md#val-farad) | `Unit.t` |
| val | [`foot`](../sig/SI_UNITS.md#val-foot) | `Unit.t` |
| val | [`fromDuration`](../sig/SI_UNITS.md#val-fromduration) | `DateTime.duration -> ExactQuantity.t` |
| val | [`fromDurationReal`](../sig/SI_UNITS.md#val-fromdurationreal) | `DateTime.duration -> Quantity.t` |
| val | [`gallonUk`](../sig/SI_UNITS.md#val-gallonuk) | `Unit.t` |
| val | [`gallonUs`](../sig/SI_UNITS.md#val-gallonus) | `Unit.t` |
| val | [`gauss`](../sig/SI_UNITS.md#val-gauss) | `Unit.t` |
| val | [`gibibyte`](../sig/SI_UNITS.md#val-gibibyte) | `Unit.t` |
| val | [`gigabyte`](../sig/SI_UNITS.md#val-gigabyte) | `Unit.t` |
| val | [`gradian`](../sig/SI_UNITS.md#val-gradian) | `Unit.t` |
| val | [`gram`](../sig/SI_UNITS.md#val-gram) | `Unit.t` |
| val | [`gray`](../sig/SI_UNITS.md#val-gray) | `Unit.t` |
| val | [`hartree`](../sig/SI_UNITS.md#val-hartree) | `Unit.t` |
| val | [`hectare`](../sig/SI_UNITS.md#val-hectare) | `Unit.t` |
| val | [`henry`](../sig/SI_UNITS.md#val-henry) | `Unit.t` |
| val | [`hertz`](../sig/SI_UNITS.md#val-hertz) | `Unit.t` |
| val | [`horsepower`](../sig/SI_UNITS.md#val-horsepower) | `Unit.t` |
| val | [`hour`](../sig/SI_UNITS.md#val-hour) | `Unit.t` |
| val | [`inch`](../sig/SI_UNITS.md#val-inch) | `Unit.t` |
| val | [`jansky`](../sig/SI_UNITS.md#val-jansky) | `Unit.t` |
| val | [`joule`](../sig/SI_UNITS.md#val-joule) | `Unit.t` |
| val | [`julianYear`](../sig/SI_UNITS.md#val-julianyear) | `Unit.t` |
| val | [`katal`](../sig/SI_UNITS.md#val-katal) | `Unit.t` |
| val | [`kelvin`](../sig/SI_UNITS.md#val-kelvin) | `Unit.t` |
| val | [`kibibyte`](../sig/SI_UNITS.md#val-kibibyte) | `Unit.t` |
| val | [`kilobyte`](../sig/SI_UNITS.md#val-kilobyte) | `Unit.t` |
| val | [`kilogram`](../sig/SI_UNITS.md#val-kilogram) | `Unit.t` |
| val | [`kilometer`](../sig/SI_UNITS.md#val-kilometer) | `Unit.t` |
| val | [`kilowattHour`](../sig/SI_UNITS.md#val-kilowatthour) | `Unit.t` |
| val | [`knot`](../sig/SI_UNITS.md#val-knot) | `Unit.t` |
| val | [`lightYear`](../sig/SI_UNITS.md#val-lightyear) | `Unit.t` |
| val | [`liter`](../sig/SI_UNITS.md#val-liter) | `Unit.t` |
| val | [`lumen`](../sig/SI_UNITS.md#val-lumen) | `Unit.t` |
| val | [`lux`](../sig/SI_UNITS.md#val-lux) | `Unit.t` |
| val | [`maxwell`](../sig/SI_UNITS.md#val-maxwell) | `Unit.t` |
| val | [`mebibyte`](../sig/SI_UNITS.md#val-mebibyte) | `Unit.t` |
| val | [`megabyte`](../sig/SI_UNITS.md#val-megabyte) | `Unit.t` |
| val | [`meter`](../sig/SI_UNITS.md#val-meter) | `Unit.t` |
| val | [`micrometer`](../sig/SI_UNITS.md#val-micrometer) | `Unit.t` |
| val | [`microsecond`](../sig/SI_UNITS.md#val-microsecond) | `Unit.t` |
| val | [`mile`](../sig/SI_UNITS.md#val-mile) | `Unit.t` |
| val | [`milliliter`](../sig/SI_UNITS.md#val-milliliter) | `Unit.t` |
| val | [`millimeter`](../sig/SI_UNITS.md#val-millimeter) | `Unit.t` |
| val | [`millisecond`](../sig/SI_UNITS.md#val-millisecond) | `Unit.t` |
| val | [`minute`](../sig/SI_UNITS.md#val-minute) | `Unit.t` |
| val | [`mmHg`](../sig/SI_UNITS.md#val-mmhg) | `Unit.t` |
| val | [`mole`](../sig/SI_UNITS.md#val-mole) | `Unit.t` |
| val | [`nanometer`](../sig/SI_UNITS.md#val-nanometer) | `Unit.t` |
| val | [`nanosecond`](../sig/SI_UNITS.md#val-nanosecond) | `Unit.t` |
| val | [`nauticalMile`](../sig/SI_UNITS.md#val-nauticalmile) | `Unit.t` |
| val | [`neper`](../sig/SI_UNITS.md#val-neper) | `Unit.t` |
| val | [`newton`](../sig/SI_UNITS.md#val-newton) | `Unit.t` |
| val | [`newtonMeter`](../sig/SI_UNITS.md#val-newtonmeter) | `Unit.t` |
| val | [`octave`](../sig/SI_UNITS.md#val-octave) | `Unit.t` |
| val | [`oersted`](../sig/SI_UNITS.md#val-oersted) | `Unit.t` |
| val | [`ohm`](../sig/SI_UNITS.md#val-ohm) | `Unit.t` |
| val | [`one`](../sig/SI_UNITS.md#val-one) | `Unit.t` |
| val | [`ounce`](../sig/SI_UNITS.md#val-ounce) | `Unit.t` |
| val | [`pH`](../sig/SI_UNITS.md#val-ph) | `Unit.t` |
| val | [`parsec`](../sig/SI_UNITS.md#val-parsec) | `Unit.t` |
| val | [`pascal`](../sig/SI_UNITS.md#val-pascal) | `Unit.t` |
| val | [`percent`](../sig/SI_UNITS.md#val-percent) | `Unit.t` |
| val | [`pica`](../sig/SI_UNITS.md#val-pica) | `Unit.t` |
| val | [`poise`](../sig/SI_UNITS.md#val-poise) | `Unit.t` |
| val | [`pound`](../sig/SI_UNITS.md#val-pound) | `Unit.t` |
| val | [`poundForce`](../sig/SI_UNITS.md#val-poundforce) | `Unit.t` |
| val | [`ppb`](../sig/SI_UNITS.md#val-ppb) | `Unit.t` |
| val | [`ppm`](../sig/SI_UNITS.md#val-ppm) | `Unit.t` |
| val | [`psi`](../sig/SI_UNITS.md#val-psi) | `Unit.t` |
| val | [`radian`](../sig/SI_UNITS.md#val-radian) | `Unit.t` |
| val | [`second`](../sig/SI_UNITS.md#val-second) | `Unit.t` |
| val | [`siemens`](../sig/SI_UNITS.md#val-siemens) | `Unit.t` |
| val | [`sievert`](../sig/SI_UNITS.md#val-sievert) | `Unit.t` |
| val | [`statCoulomb`](../sig/SI_UNITS.md#val-statcoulomb) | `Unit.t` |
| val | [`steradian`](../sig/SI_UNITS.md#val-steradian) | `Unit.t` |
| val | [`stokes`](../sig/SI_UNITS.md#val-stokes) | `Unit.t` |
| val | [`tebibyte`](../sig/SI_UNITS.md#val-tebibyte) | `Unit.t` |
| val | [`terabyte`](../sig/SI_UNITS.md#val-terabyte) | `Unit.t` |
| val | [`tesla`](../sig/SI_UNITS.md#val-tesla) | `Unit.t` |
| val | [`toDuration`](../sig/SI_UNITS.md#val-toduration) | `Quantity.t -> DateTime.duration` |
| val | [`toDurationExact`](../sig/SI_UNITS.md#val-todurationexact) | `ExactQuantity.t -> DateTime.duration` |
| val | [`tonne`](../sig/SI_UNITS.md#val-tonne) | `Unit.t` |
| val | [`torr`](../sig/SI_UNITS.md#val-torr) | `Unit.t` |
| val | [`troyOunce`](../sig/SI_UNITS.md#val-troyounce) | `Unit.t` |
| val | [`turn`](../sig/SI_UNITS.md#val-turn) | `Unit.t` |
| val | [`typographicPoint`](../sig/SI_UNITS.md#val-typographicpoint) | `Unit.t` |
| val | [`usSurveyFoot`](../sig/SI_UNITS.md#val-ussurveyfoot) | `Unit.t` |
| val | [`volt`](../sig/SI_UNITS.md#val-volt) | `Unit.t` |
| val | [`watt`](../sig/SI_UNITS.md#val-watt) | `Unit.t` |
| val | [`weber`](../sig/SI_UNITS.md#val-weber) | `Unit.t` |
| val | [`week`](../sig/SI_UNITS.md#val-week) | `Unit.t` |
| val | [`yard`](../sig/SI_UNITS.md#val-yard) | `Unit.t` |

---

<sub>Generated by runedoc from lib/units/si\_units.sml; do not edit.</sub>
