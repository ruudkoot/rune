# signature SI_UNITS

[Physical Units and Dimensional Analysis](../README.md) &rsaquo; Science and engineering &rsaquo; **SI_UNITS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 131 of 131 entries documented |
| Tests | not listed |
| Source | [lib/units/si\_units\_sig.sml](../../../../lib/units/si_units_sig.sml) |

## Synopsis

```sml
signature SI_UNITS
structure SiUnits :> SI_UNITS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SiUnits`](../str/SiUnits.md) | Ergonomic pre-constructed [`Unit.t`](../sig/UNIT.md#type-t) constants across SI 2019, CGS/Gaussian/ ESU/EMU, Imperial, US Customary, Nautical, Astronomical, Atomic/Hartree, Planck, Typography/CSS, IEC binary, affine temperatures, and logarithmic scales, plus lossless `lib/calendar` temporal bridges. | [lib/units/si\_units.sml](../../../../lib/units/si_units.sml) |

Ergonomic pre-constructed [`Unit.t`](../sig/UNIT.md#type-t) constants across SI 2019, CGS/Gaussian/
ESU/EMU, Imperial, US Customary, Nautical, Astronomical, Atomic/Hartree,
Planck, Typography/CSS, IEC binary, affine temperatures, and logarithmic
scales, plus lossless `lib/calendar` temporal bridges.

## Contents

[SI Base &amp; Coherent Derived Units](#si-base--coherent-derived-units) &middot;
[Common SI Multiples &amp; Non-SI Accepted Units](#common-si-multiples--non-si-accepted-units) &middot;
[Affine Temperatures &amp; Relative Temperature Deltas](#affine-temperatures--relative-temperature-deltas) &middot;
[Logarithmic &amp; Non-Linear Scales](#logarithmic--non-linear-scales) &middot;
[CGS, ESU, EMU &amp; Gaussian Units](#cgs-esu-emu--gaussian-units) &middot;
[Imperial, US Customary &amp; Nautical Units](#imperial-us-customary--nautical-units) &middot;
[Astronomical, Atomic/Planck, Typography &amp; Information Units](#astronomical-atomicplanck-typography--information-units) &middot;
[\`lib/calendar\` Bridges](#libcalendar-bridges)

## Interface

<pre>
signature SI_UNITS =
sig
  val <a href="#val-one">one</a> : Unit.t
  val <a href="#val-percent">percent</a> : Unit.t
  val <a href="#val-ppm">ppm</a> : Unit.t
  val <a href="#val-ppb">ppb</a> : Unit.t
  val <a href="#val-meter">meter</a> : Unit.t
  val <a href="#val-kilogram">kilogram</a> : Unit.t
  val <a href="#val-gram">gram</a> : Unit.t
  val <a href="#val-tonne">tonne</a> : Unit.t
  val <a href="#val-second">second</a> : Unit.t
  val <a href="#val-ampere">ampere</a> : Unit.t
  val <a href="#val-kelvin">kelvin</a> : Unit.t
  val <a href="#val-mole">mole</a> : Unit.t
  val <a href="#val-candela">candela</a> : Unit.t
  val <a href="#val-radian">radian</a> : Unit.t
  val <a href="#val-steradian">steradian</a> : Unit.t
  val <a href="#val-degree">degree</a> : Unit.t
  val <a href="#val-arcmin">arcmin</a> : Unit.t
  val <a href="#val-arcsec">arcsec</a> : Unit.t
  val <a href="#val-turn">turn</a> : Unit.t
  val <a href="#val-gradian">gradian</a> : Unit.t
  val <a href="#val-hertz">hertz</a> : Unit.t
  val <a href="#val-newton">newton</a> : Unit.t
  val <a href="#val-pascal">pascal</a> : Unit.t
  val <a href="#val-joule">joule</a> : Unit.t
  val <a href="#val-newtonmeter">newtonMeter</a> : Unit.t
  val <a href="#val-watt">watt</a> : Unit.t
  val <a href="#val-coulomb">coulomb</a> : Unit.t
  val <a href="#val-volt">volt</a> : Unit.t
  val <a href="#val-farad">farad</a> : Unit.t
  val <a href="#val-ohm">ohm</a> : Unit.t
  val <a href="#val-siemens">siemens</a> : Unit.t
  val <a href="#val-weber">weber</a> : Unit.t
  val <a href="#val-tesla">tesla</a> : Unit.t
  val <a href="#val-henry">henry</a> : Unit.t
  val <a href="#val-lumen">lumen</a> : Unit.t
  val <a href="#val-lux">lux</a> : Unit.t
  val <a href="#val-becquerel">becquerel</a> : Unit.t
  val <a href="#val-gray">gray</a> : Unit.t
  val <a href="#val-sievert">sievert</a> : Unit.t
  val <a href="#val-katal">katal</a> : Unit.t
  val <a href="#val-kilometer">kilometer</a> : Unit.t
  val <a href="#val-centimeter">centimeter</a> : Unit.t
  val <a href="#val-millimeter">millimeter</a> : Unit.t
  val <a href="#val-micrometer">micrometer</a> : Unit.t
  val <a href="#val-nanometer">nanometer</a> : Unit.t
  val <a href="#val-angstrom">angstrom</a> : Unit.t
  val <a href="#val-millisecond">millisecond</a> : Unit.t
  val <a href="#val-microsecond">microsecond</a> : Unit.t
  val <a href="#val-nanosecond">nanosecond</a> : Unit.t
  val <a href="#val-minute">minute</a> : Unit.t
  val <a href="#val-hour">hour</a> : Unit.t
  val <a href="#val-day">day</a> : Unit.t
  val <a href="#val-week">week</a> : Unit.t
  val <a href="#val-julianyear">julianYear</a> : Unit.t
  val <a href="#val-liter">liter</a> : Unit.t
  val <a href="#val-milliliter">milliliter</a> : Unit.t
  val <a href="#val-hectare">hectare</a> : Unit.t
  val <a href="#val-bar">bar</a> : Unit.t
  val <a href="#val-atm">atm</a> : Unit.t
  val <a href="#val-torr">torr</a> : Unit.t
  val <a href="#val-mmhg">mmHg</a> : Unit.t
  val <a href="#val-electronvolt">electronVolt</a> : Unit.t
  val <a href="#val-dalton">dalton</a> : Unit.t
  val <a href="#val-barn">barn</a> : Unit.t
  val <a href="#val-kilowatthour">kilowattHour</a> : Unit.t
  val <a href="#val-degc">degC</a> : Unit.t
  val <a href="#val-degf">degF</a> : Unit.t
  val <a href="#val-degr">degR</a> : Unit.t
  val <a href="#val-deltadegc">deltaDegC</a> : Unit.t
  val <a href="#val-deltadegf">deltaDegF</a> : Unit.t
  val <a href="#val-decibel">decibel</a> : Unit.t
  val <a href="#val-dbm">dBm</a> : Unit.t
  val <a href="#val-dbw">dBW</a> : Unit.t
  val <a href="#val-dbv">dBV</a> : Unit.t
  val <a href="#val-dbspl">dBSPL</a> : Unit.t
  val <a href="#val-neper">neper</a> : Unit.t
  val <a href="#val-bel">bel</a> : Unit.t
  val <a href="#val-ph">pH</a> : Unit.t
  val <a href="#val-octave">octave</a> : Unit.t
  val <a href="#val-decade">decade</a> : Unit.t
  val <a href="#val-dyne">dyne</a> : Unit.t
  val <a href="#val-erg">erg</a> : Unit.t
  val <a href="#val-poise">poise</a> : Unit.t
  val <a href="#val-stokes">stokes</a> : Unit.t
  val <a href="#val-gauss">gauss</a> : Unit.t
  val <a href="#val-maxwell">maxwell</a> : Unit.t
  val <a href="#val-oersted">oersted</a> : Unit.t
  val <a href="#val-statcoulomb">statCoulomb</a> : Unit.t
  val <a href="#val-abampere">abAmpere</a> : Unit.t
  val <a href="#val-inch">inch</a> : Unit.t
  val <a href="#val-foot">foot</a> : Unit.t
  val <a href="#val-ussurveyfoot">usSurveyFoot</a> : Unit.t
  val <a href="#val-yard">yard</a> : Unit.t
  val <a href="#val-mile">mile</a> : Unit.t
  val <a href="#val-nauticalmile">nauticalMile</a> : Unit.t
  val <a href="#val-knot">knot</a> : Unit.t
  val <a href="#val-acre">acre</a> : Unit.t
  val <a href="#val-pound">pound</a> : Unit.t
  val <a href="#val-ounce">ounce</a> : Unit.t
  val <a href="#val-troyounce">troyOunce</a> : Unit.t
  val <a href="#val-poundforce">poundForce</a> : Unit.t
  val <a href="#val-psi">psi</a> : Unit.t
  val <a href="#val-gallonus">gallonUs</a> : Unit.t
  val <a href="#val-gallonuk">gallonUk</a> : Unit.t
  val <a href="#val-calorieit">calorieIt</a> : Unit.t
  val <a href="#val-calorieth">calorieTh</a> : Unit.t
  val <a href="#val-btuit">btuIt</a> : Unit.t
  val <a href="#val-horsepower">horsepower</a> : Unit.t
  val <a href="#val-au">au</a> : Unit.t
  val <a href="#val-lightyear">lightYear</a> : Unit.t
  val <a href="#val-parsec">parsec</a> : Unit.t
  val <a href="#val-jansky">jansky</a> : Unit.t
  val <a href="#val-bohr">bohr</a> : Unit.t
  val <a href="#val-hartree">hartree</a> : Unit.t
  val <a href="#val-typographicpoint">typographicPoint</a> : Unit.t
  val <a href="#val-pica">pica</a> : Unit.t
  val <a href="#val-csspixel">cssPixel</a> : Unit.t
  val <a href="#val-bit">bit</a> : Unit.t
  val <a href="#val-byte">byte</a> : Unit.t
  val <a href="#val-kibibyte">kibibyte</a> : Unit.t
  val <a href="#val-mebibyte">mebibyte</a> : Unit.t
  val <a href="#val-gibibyte">gibibyte</a> : Unit.t
  val <a href="#val-tebibyte">tebibyte</a> : Unit.t
  val <a href="#val-kilobyte">kilobyte</a> : Unit.t
  val <a href="#val-megabyte">megabyte</a> : Unit.t
  val <a href="#val-gigabyte">gigabyte</a> : Unit.t
  val <a href="#val-terabyte">terabyte</a> : Unit.t
  val <a href="#val-fromduration">fromDuration</a> : DateTime.duration -&gt; ExactQuantity.t
  val <a href="#val-fromdurationreal">fromDurationReal</a> : DateTime.duration -&gt; Quantity.t
  val <a href="#val-toduration">toDuration</a> : Quantity.t -&gt; DateTime.duration
  val <a href="#val-todurationexact">toDurationExact</a> : ExactQuantity.t -&gt; DateTime.duration
end
</pre>

## SI Base &amp; Coherent Derived Units

### <a name="val-one"></a>`one`

```sml
val one : Unit.t
```

Dimensionless unity `1`.

### <a name="val-percent"></a>`percent`

```sml
val percent : Unit.t
```

Percentage `%` (`1/100`).

### <a name="val-ppm"></a>`ppm`

```sml
val ppm : Unit.t
```

Parts per million [`ppm`](#val-ppm) (`10^-6`).

### <a name="val-ppb"></a>`ppb`

```sml
val ppb : Unit.t
```

Parts per billion [`ppb`](#val-ppb) (`10^-9`).

### <a name="val-meter"></a>`meter`

```sml
val meter : Unit.t
```

SI base unit of length: metre (`m`).

### <a name="val-kilogram"></a>`kilogram`

```sml
val kilogram : Unit.t
```

SI base unit of mass: kilogram (`kg`).

### <a name="val-gram"></a>`gram`

```sml
val gram : Unit.t
```

Gram (`g = 10^-3 kg`).

### <a name="val-tonne"></a>`tonne`

```sml
val tonne : Unit.t
```

Metric tonne (`t = 1000 kg`).

### <a name="val-second"></a>`second`

```sml
val second : Unit.t
```

SI base unit of time: second (`s`).

### <a name="val-ampere"></a>`ampere`

```sml
val ampere : Unit.t
```

SI base unit of electric current: ampere (`A`).

### <a name="val-kelvin"></a>`kelvin`

```sml
val kelvin : Unit.t
```

SI base unit of thermodynamic temperature: kelvin (`K`).

### <a name="val-mole"></a>`mole`

```sml
val mole : Unit.t
```

SI base unit of amount of substance: mole (`mol`).

### <a name="val-candela"></a>`candela`

```sml
val candela : Unit.t
```

SI base unit of luminous intensity: candela (`cd`).

### <a name="val-radian"></a>`radian`

```sml
val radian : Unit.t
```

Plane angle radian (`rad`, `KindAngle`).

### <a name="val-steradian"></a>`steradian`

```sml
val steradian : Unit.t
```

Solid angle steradian (`sr`, `KindSolidAngle`).

### <a name="val-degree"></a>`degree`

```sml
val degree : Unit.t
```

Plane angle degree (`deg = pi/180 rad`, `KindAngle`).

### <a name="val-arcmin"></a>`arcmin`

```sml
val arcmin : Unit.t
```

Plane angle arcminute (`arcmin = deg/60`, `KindAngle`).

### <a name="val-arcsec"></a>`arcsec`

```sml
val arcsec : Unit.t
```

Plane angle arcsecond (`arcsec = deg/3600`, `KindAngle`).

### <a name="val-turn"></a>`turn`

```sml
val turn : Unit.t
```

Full revolution / turn (`turn = 2*pi rad`, `KindAngle`).

### <a name="val-gradian"></a>`gradian`

```sml
val gradian : Unit.t
```

Gradian (`gon = pi/200 rad`, `KindAngle`).

### <a name="val-hertz"></a>`hertz`

```sml
val hertz : Unit.t
```

Frequency hertz (`Hz`, `KindFrequency`).

### <a name="val-newton"></a>`newton`

```sml
val newton : Unit.t
```

Force newton (`N = kg*m/s^2`).

### <a name="val-pascal"></a>`pascal`

```sml
val pascal : Unit.t
```

Pressure pascal (`Pa = N/m^2`).

### <a name="val-joule"></a>`joule`

```sml
val joule : Unit.t
```

Energy joule (`J = N*m`, `KindEnergy`).

### <a name="val-newtonmeter"></a>`newtonMeter`

```sml
val newtonMeter : Unit.t
```

Torque newton-metre (`N*m`, `KindTorque`, distinct from [`joule`](#val-joule)).

### <a name="val-watt"></a>`watt`

```sml
val watt : Unit.t
```

Power watt (`W = J/s`).

### <a name="val-coulomb"></a>`coulomb`

```sml
val coulomb : Unit.t
```

Electric charge coulomb (`C = A*s`).

### <a name="val-volt"></a>`volt`

```sml
val volt : Unit.t
```

Electric potential volt (`V = W/A`).

### <a name="val-farad"></a>`farad`

```sml
val farad : Unit.t
```

Capacitance farad (`F = C/V`).

### <a name="val-ohm"></a>`ohm`

```sml
val ohm : Unit.t
```

Resistance ohm (`ohm = V/A`).

### <a name="val-siemens"></a>`siemens`

```sml
val siemens : Unit.t
```

Conductance siemens (`S = 1/ohm`).

### <a name="val-weber"></a>`weber`

```sml
val weber : Unit.t
```

Magnetic flux weber (`Wb = V*s`).

### <a name="val-tesla"></a>`tesla`

```sml
val tesla : Unit.t
```

Magnetic flux density tesla (`T = Wb/m^2`).

### <a name="val-henry"></a>`henry`

```sml
val henry : Unit.t
```

Inductance henry (`H = Wb/A`).

### <a name="val-lumen"></a>`lumen`

```sml
val lumen : Unit.t
```

Luminous flux lumen (`lm = cd*sr`).

### <a name="val-lux"></a>`lux`

```sml
val lux : Unit.t
```

Illuminance lux (`lx = lm/m^2`).

### <a name="val-becquerel"></a>`becquerel`

```sml
val becquerel : Unit.t
```

Radionuclide activity becquerel (`Bq`, `KindActivity`).

### <a name="val-gray"></a>`gray`

```sml
val gray : Unit.t
```

Absorbed radiation dose gray (`Gy`, `KindAbsorbedDose`).

### <a name="val-sievert"></a>`sievert`

```sml
val sievert : Unit.t
```

Equivalent radiation dose sievert (`Sv`, `KindEquivalentDose`).

### <a name="val-katal"></a>`katal`

```sml
val katal : Unit.t
```

Catalytic activity katal (`kat = mol/s`).

## Common SI Multiples &amp; Non-SI Accepted Units

### <a name="val-kilometer"></a>`kilometer`

```sml
val kilometer : Unit.t
```

Kilometre (`km = 1000 m`).

### <a name="val-centimeter"></a>`centimeter`

```sml
val centimeter : Unit.t
```

Centimetre (`cm = 10^-2 m`).

### <a name="val-millimeter"></a>`millimeter`

```sml
val millimeter : Unit.t
```

Millimetre (`mm = 10^-3 m`).

### <a name="val-micrometer"></a>`micrometer`

```sml
val micrometer : Unit.t
```

Micrometre (`um = 10^-6 m`).

### <a name="val-nanometer"></a>`nanometer`

```sml
val nanometer : Unit.t
```

Nanometre (`nm = 10^-9 m`).

### <a name="val-angstrom"></a>`angstrom`

```sml
val angstrom : Unit.t
```

Angstrom (`A = 10^-10 m`).

### <a name="val-millisecond"></a>`millisecond`

```sml
val millisecond : Unit.t
```

Millisecond (`ms = 10^-3 s`).

### <a name="val-microsecond"></a>`microsecond`

```sml
val microsecond : Unit.t
```

Microsecond (`us = 10^-6 s`).

### <a name="val-nanosecond"></a>`nanosecond`

```sml
val nanosecond : Unit.t
```

Nanosecond (`ns = 10^-9 s`).

### <a name="val-minute"></a>`minute`

```sml
val minute : Unit.t
```

Minute (`min = 60 s`).

### <a name="val-hour"></a>`hour`

```sml
val hour : Unit.t
```

Hour (`h = 3600 s`).

### <a name="val-day"></a>`day`

```sml
val day : Unit.t
```

Day (`d = 86400 s`).

### <a name="val-week"></a>`week`

```sml
val week : Unit.t
```

Week (`wk = 7 d`).

### <a name="val-julianyear"></a>`julianYear`

```sml
val julianYear : Unit.t
```

Julian year (`a_j = 365.25 d`).

### <a name="val-liter"></a>`liter`

```sml
val liter : Unit.t
```

Litre (`L = 10^-3 m^3`).

### <a name="val-milliliter"></a>`milliliter`

```sml
val milliliter : Unit.t
```

Millilitre (`mL = 10^-6 m^3`).

### <a name="val-hectare"></a>`hectare`

```sml
val hectare : Unit.t
```

Hectare (`ha = 10^4 m^2`).

### <a name="val-bar"></a>`bar`

```sml
val bar : Unit.t
```

Bar (`bar = 10^5 Pa`).

### <a name="val-atm"></a>`atm`

```sml
val atm : Unit.t
```

Standard atmosphere (`atm = 101325 Pa`).

### <a name="val-torr"></a>`torr`

```sml
val torr : Unit.t
```

Torr (`Torr = 101325/760 Pa`).

### <a name="val-mmhg"></a>`mmHg`

```sml
val mmHg : Unit.t
```

Millimetre of mercury (`mmHg = 133.322387415 Pa`).

### <a name="val-electronvolt"></a>`electronVolt`

```sml
val electronVolt : Unit.t
```

Exact 2019 SI electronvolt (`eV = 1.602176634e-19 J`).

### <a name="val-dalton"></a>`dalton`

```sml
val dalton : Unit.t
```

Unified atomic mass unit / dalton (`Da` / `u`, CODATA 2022 measured).

### <a name="val-barn"></a>`barn`

```sml
val barn : Unit.t
```

Barn nuclear cross-section (`b = 10^-28 m^2`).

### <a name="val-kilowatthour"></a>`kilowattHour`

```sml
val kilowattHour : Unit.t
```

Kilowatt-hour (`kWh = 3.6e6 J`).

## Affine Temperatures &amp; Relative Temperature Deltas

### <a name="val-degc"></a>`degC`

```sml
val degC : Unit.t
```

Affine Celsius temperature scale (`degC = K - 273.15`).

### <a name="val-degf"></a>`degF`

```sml
val degF : Unit.t
```

Affine Fahrenheit temperature scale (`degF = (5/9) K - 459.67/1.8`).

### <a name="val-degr"></a>`degR`

```sml
val degR : Unit.t
```

Linear Rankine absolute temperature scale (`degR = (5/9) K`).

### <a name="val-deltadegc"></a>`deltaDegC`

```sml
val deltaDegC : Unit.t
```

Linear Celsius / Kelvin temperature interval (`delta_degC = K`).

### <a name="val-deltadegf"></a>`deltaDegF`

```sml
val deltaDegF : Unit.t
```

Linear Fahrenheit / Rankine temperature interval (`delta_degF = (5/9) K`).

## Logarithmic &amp; Non-Linear Scales

### <a name="val-decibel"></a>`decibel`

```sml
val decibel : Unit.t
```

Decibel power ratio (`dB`, `10 * log10(P / P_0)`).

### <a name="val-dbm"></a>`dBm`

```sml
val dBm : Unit.t
```

Power level relative to 1 mW ([`dBm`](#val-dbm)).

### <a name="val-dbw"></a>`dBW`

```sml
val dBW : Unit.t
```

Power level relative to 1 W ([`dBW`](#val-dbw)).

### <a name="val-dbv"></a>`dBV`

```sml
val dBV : Unit.t
```

Voltage level relative to 1 V ([`dBV`](#val-dbv), `20 * log10(V / 1 V)`).

### <a name="val-dbspl"></a>`dBSPL`

```sml
val dBSPL : Unit.t
```

Sound pressure level relative to 20 uPa ([`dBSPL`](#val-dbspl)).

### <a name="val-neper"></a>`neper`

```sml
val neper : Unit.t
```

Neper natural-logarithmic ratio (`Np`).

### <a name="val-bel"></a>`bel`

```sml
val bel : Unit.t
```

Bel base-10 logarithmic ratio (`B`).

### <a name="val-ph"></a>`pH`

```sml
val pH : Unit.t
```

Acidity / hydrogen-ion scale (`pH = -log10([H+] / (1 mol/L))`).

### <a name="val-octave"></a>`octave`

```sml
val octave : Unit.t
```

Base-2 frequency ratio octave (`oct`).

### <a name="val-decade"></a>`decade`

```sml
val decade : Unit.t
```

Base-10 ratio decade (`dec`).

## CGS, ESU, EMU &amp; Gaussian Units

### <a name="val-dyne"></a>`dyne`

```sml
val dyne : Unit.t
```

CGS force dyne (`dyn = 10^-5 N`).

### <a name="val-erg"></a>`erg`

```sml
val erg : Unit.t
```

CGS energy erg (`erg = 10^-7 J`).

### <a name="val-poise"></a>`poise`

```sml
val poise : Unit.t
```

CGS dynamic viscosity poise (`P = 0.1 Pa*s`).

### <a name="val-stokes"></a>`stokes`

```sml
val stokes : Unit.t
```

CGS kinematic viscosity stokes (`St = 10^-4 m^2/s`).

### <a name="val-gauss"></a>`gauss`

```sml
val gauss : Unit.t
```

CGS-EMU magnetic flux density gauss (`G = 10^-4 T`).

### <a name="val-maxwell"></a>`maxwell`

```sml
val maxwell : Unit.t
```

CGS-EMU magnetic flux maxwell (`Mx = 10^-8 Wb`).

### <a name="val-oersted"></a>`oersted`

```sml
val oersted : Unit.t
```

CGS-EMU magnetic field strength oersted (`Oe = 1000/(4*pi) A/m`).

### <a name="val-statcoulomb"></a>`statCoulomb`

```sml
val statCoulomb : Unit.t
```

CGS-ESU / Gaussian electric charge statcoulomb / franklin (`statC`, fractional exponents `g^(1/2)*cm^(3/2)/s`).

### <a name="val-abampere"></a>`abAmpere`

```sml
val abAmpere : Unit.t
```

CGS-EMU electric current abampere / biot (`abA = 10 A`).

## Imperial, US Customary &amp; Nautical Units

### <a name="val-inch"></a>`inch`

```sml
val inch : Unit.t
```

International inch (`in = 254/10000 m`).

### <a name="val-foot"></a>`foot`

```sml
val foot : Unit.t
```

International foot (`ft = 3048/10000 m`).

### <a name="val-ussurveyfoot"></a>`usSurveyFoot`

```sml
val usSurveyFoot : Unit.t
```

US Survey foot (`us_ft = 1200/3937 m`).

### <a name="val-yard"></a>`yard`

```sml
val yard : Unit.t
```

International yard (`yd = 3 ft`).

### <a name="val-mile"></a>`mile`

```sml
val mile : Unit.t
```

International statute mile (`mi = 5280 ft`).

### <a name="val-nauticalmile"></a>`nauticalMile`

```sml
val nauticalMile : Unit.t
```

International nautical mile (`nmi = 1852 m`).

### <a name="val-knot"></a>`knot`

```sml
val knot : Unit.t
```

Nautical speed knot (`kt = nmi/h`).

### <a name="val-acre"></a>`acre`

```sml
val acre : Unit.t
```

International acre (`acre = 43560 ft^2`).

### <a name="val-pound"></a>`pound`

```sml
val pound : Unit.t
```

International avoirdupois pound (`lb = 45359237/100000000 kg`).

### <a name="val-ounce"></a>`ounce`

```sml
val ounce : Unit.t
```

International avoirdupois ounce (`oz = lb/16`).

### <a name="val-troyounce"></a>`troyOunce`

```sml
val troyOunce : Unit.t
```

Troy ounce (`ozt = 311034768/10000000000 kg`).

### <a name="val-poundforce"></a>`poundForce`

```sml
val poundForce : Unit.t
```

Pound-force (`lbf = lb * g0`).

### <a name="val-psi"></a>`psi`

```sml
val psi : Unit.t
```

Pound-force per square inch (`psi = lbf / in^2`).

### <a name="val-gallonus"></a>`gallonUs`

```sml
val gallonUs : Unit.t
```

US liquid gallon (`gal_us = 231 in^3`).

### <a name="val-gallonuk"></a>`gallonUk`

```sml
val gallonUk : Unit.t
```

UK Imperial gallon (`gal_uk = 454609/100000000 m^3`).

### <a name="val-calorieit"></a>`calorieIt`

```sml
val calorieIt : Unit.t
```

International Table calorie (`cal_IT = 4.1868 J`).

### <a name="val-calorieth"></a>`calorieTh`

```sml
val calorieTh : Unit.t
```

Thermochemical calorie (`cal_th = 4.184 J`).

### <a name="val-btuit"></a>`btuIt`

```sml
val btuIt : Unit.t
```

International Table British thermal unit (`Btu_IT = 1055.05585262 J`).

### <a name="val-horsepower"></a>`horsepower`

```sml
val horsepower : Unit.t
```

Mechanical horsepower (`hp = 550 ft*lbf/s`).

## Astronomical, Atomic/Planck, Typography &amp; Information Units

### <a name="val-au"></a>`au`

```sml
val au : Unit.t
```

Exact IAU 2012 Astronomical Unit (`AU = 149597870700 m`).

### <a name="val-lightyear"></a>`lightYear`

```sml
val lightYear : Unit.t
```

Exact Julian light-year (`ly = c * 365.25 d`).

### <a name="val-parsec"></a>`parsec`

```sml
val parsec : Unit.t
```

Exact parsec (`pc = 648000/pi AU`).

### <a name="val-jansky"></a>`jansky`

```sml
val jansky : Unit.t
```

Jansky spectral flux density (`Jy = 10^-26 W/(m^2*Hz)`).

### <a name="val-bohr"></a>`bohr`

```sml
val bohr : Unit.t
```

Atomic length Bohr radius (`a_0`).

### <a name="val-hartree"></a>`hartree`

```sml
val hartree : Unit.t
```

Atomic energy Hartree (`E_h`).

### <a name="val-typographicpoint"></a>`typographicPoint`

```sml
val typographicPoint : Unit.t
```

Desktop-publishing PostScript point (`pt = in/72`).

### <a name="val-pica"></a>`pica`

```sml
val pica : Unit.t
```

PostScript pica (`pc_typo = 12 pt`).

### <a name="val-csspixel"></a>`cssPixel`

```sml
val cssPixel : Unit.t
```

CSS reference pixel (`px = in/96`).

### <a name="val-bit"></a>`bit`

```sml
val bit : Unit.t
```

Information bit ([`bit`](#val-bit)).

### <a name="val-byte"></a>`byte`

```sml
val byte : Unit.t
```

Information byte (`B = 8 bit`).

### <a name="val-kibibyte"></a>`kibibyte`

```sml
val kibibyte : Unit.t
```

IEC kibibyte (`KiB = 1024 B`).

### <a name="val-mebibyte"></a>`mebibyte`

```sml
val mebibyte : Unit.t
```

IEC mebibyte (`MiB = 1024^2 B`).

### <a name="val-gibibyte"></a>`gibibyte`

```sml
val gibibyte : Unit.t
```

IEC gibibyte (`GiB = 1024^3 B`).

### <a name="val-tebibyte"></a>`tebibyte`

```sml
val tebibyte : Unit.t
```

IEC tebibyte (`TiB = 1024^4 B`).

### <a name="val-kilobyte"></a>`kilobyte`

```sml
val kilobyte : Unit.t
```

SI kilobyte (`kB = 1000 B`).

### <a name="val-megabyte"></a>`megabyte`

```sml
val megabyte : Unit.t
```

SI megabyte (`MB = 10^6 B`).

### <a name="val-gigabyte"></a>`gigabyte`

```sml
val gigabyte : Unit.t
```

SI gigabyte (`GB = 10^9 B`).

### <a name="val-terabyte"></a>`terabyte`

```sml
val terabyte : Unit.t
```

SI terabyte (`TB = 10^12 B`).

## \`lib/calendar\` Bridges

### <a name="val-fromduration"></a>`fromDuration`

```sml
val fromDuration : DateTime.duration -> ExactQuantity.t
```

`fromDuration d` converts an exact [`DateTime.duration`](../../calendar/sig/DATE_TIME.md#type-duration) into an [`ExactQuantity.t`](../sig/QUANTITY_POLY.md#type-t) in seconds (exact nanosecond fraction).

### <a name="val-fromdurationreal"></a>`fromDurationReal`

```sml
val fromDurationReal : DateTime.duration -> Quantity.t
```

`fromDurationReal d` converts [`DateTime.duration`](../../calendar/sig/DATE_TIME.md#type-duration) into a [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t) in seconds.

### <a name="val-toduration"></a>`toDuration`

```sml
val toDuration : Quantity.t -> DateTime.duration
```

`toDuration q` converts a time [`Quantity.t`](../sig/QUANTITY_POLY.md#type-t) to [`DateTime.duration`](../../calendar/sig/DATE_TIME.md#type-duration) rounded to nearest nanosecond.

### <a name="val-todurationexact"></a>`toDurationExact`

```sml
val toDurationExact : ExactQuantity.t -> DateTime.duration
```

`toDurationExact q` converts an exact rational time [`ExactQuantity.t`](../sig/QUANTITY_POLY.md#type-t) to [`DateTime.duration`](../../calendar/sig/DATE_TIME.md#type-duration) (rounded half-to-even at 1 ns).

---

<sub>Generated by runedoc from lib/units/si\_units\_sig.sml; do not edit.</sub>
