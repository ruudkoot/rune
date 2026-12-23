# signature PARI_PART1 (part 2 of 2)

Parts: [1](PARI_PART1.md) &middot; **2**

### <a name="val-lcm"></a>`lcm`

```sml
val lcm : PariGen.ctx -> args -> PariGen.gen
```

`lcm ctx args` invokes PARI/GP [`lcm`](#val-lcm) via `lib/math/nt + lib/math/poly` `FactorInt / IntPoly / RatPoly (lcm)`.

**Equivalents** PARI/GP [`lcm`](#val-lcm).

### <a name="val-lex"></a>`lex`

```sml
val lex : PariGen.ctx -> args -> PariGen.gen
```

`lex ctx args` invokes PARI/GP [`lex`](#val-lex) via `lib/math/algebra` `MathAlg / RingCtx (lex)`.

**Equivalents** PARI/GP [`lex`](#val-lex).

### <a name="val-max"></a>`max`

```sml
val max : PariGen.ctx -> args -> PariGen.gen
```

`max ctx args` invokes PARI/GP [`max`](#val-max) via `lib/math/algebra` `MathAlg / RingCtx (max)`.

**Equivalents** PARI/GP [`max`](#val-max).

### <a name="val-min"></a>`min`

```sml
val min : PariGen.ctx -> args -> PariGen.gen
```

`min ctx args` invokes PARI/GP [`min`](#val-min) via `lib/math/algebra` `MathAlg / RingCtx (min)`.

**Equivalents** PARI/GP [`min`](#val-min).

### <a name="val-shift"></a>`shift`

```sml
val shift : PariGen.ctx -> args -> PariGen.gen
```

`shift ctx args` invokes PARI/GP [`shift`](#val-shift) via `lib/math/algebra` `MathBits (shift)`.

**Equivalents** PARI/GP [`shift`](#val-shift).

### <a name="val-shiftmul"></a>`shiftmul`

```sml
val shiftmul : PariGen.ctx -> args -> PariGen.gen
```

`shiftmul ctx args` invokes PARI/GP [`shiftmul`](#val-shiftmul) via `lib/math/algebra` `MathBits (shiftmul)`.

**Equivalents** PARI/GP [`shiftmul`](#val-shiftmul).

### <a name="val-sign"></a>`sign`

```sml
val sign : PariGen.ctx -> args -> PariGen.gen
```

`sign ctx args` invokes PARI/GP [`sign`](#val-sign) via `lib/math/algebra` `MathAlg / RingCtx (sign)`.

**Equivalents** PARI/GP [`sign`](#val-sign).

### <a name="val-vecmax"></a>`vecmax`

```sml
val vecmax : PariGen.ctx -> args -> PariGen.gen
```

`vecmax ctx args` invokes PARI/GP [`vecmax`](#val-vecmax) via `lib/math/algebra` `MathAlg / RingCtx (vecmax)`.

**Equivalents** PARI/GP [`vecmax`](#val-vecmax).

### <a name="val-vecmin"></a>`vecmin`

```sml
val vecmin : PariGen.ctx -> args -> PariGen.gen
```

`vecmin ctx args` invokes PARI/GP [`vecmin`](#val-vecmin) via `lib/math/algebra` `MathAlg / RingCtx (vecmin)`.

**Equivalents** PARI/GP [`vecmin`](#val-vecmin).

## Polynomials (63 functions)

### <a name="val-o"></a>`O`

```sml
val O : PariGen.ctx -> args -> PariGen.gen
```

`O ctx args` invokes PARI/GP `O(_^_)` via `lib/math/poly` `PowerSeries (O)`.

**Equivalents** PARI/GP `O(_^_)`.

### <a name="val-bezoutres"></a>`bezoutres`

```sml
val bezoutres : PariGen.ctx -> args -> PariGen.gen
```

`bezoutres ctx args` invokes PARI/GP [`bezoutres`](#val-bezoutres) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (bezoutres)`.

**Equivalents** PARI/GP [`bezoutres`](#val-bezoutres).

### <a name="val-deriv"></a>`deriv`

```sml
val deriv : PariGen.ctx -> args -> PariGen.gen
```

`deriv ctx args` invokes PARI/GP [`deriv`](#val-deriv) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (deriv)`.

**Equivalents** PARI/GP [`deriv`](#val-deriv).

### <a name="val-derivn"></a>`derivn`

```sml
val derivn : PariGen.ctx -> args -> PariGen.gen
```

`derivn ctx args` invokes PARI/GP [`derivn`](#val-derivn) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (derivn)`.

**Equivalents** PARI/GP [`derivn`](#val-derivn).

### <a name="val-diffop"></a>`diffop`

```sml
val diffop : PariGen.ctx -> args -> PariGen.gen
```

`diffop ctx args` invokes PARI/GP [`diffop`](#val-diffop) via `lib/math/poly` `MPoly (diffop)`.

**Equivalents** PARI/GP [`diffop`](#val-diffop).

### <a name="val-eval"></a>`eval`

```sml
val eval : PariGen.ctx -> args -> PariGen.gen
```

`eval ctx args` invokes PARI/GP [`eval`](#val-eval) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (eval)`.

**Equivalents** PARI/GP [`eval`](#val-eval).

### <a name="val-factorpadic"></a>`factorpadic`

```sml
val factorpadic : PariGen.ctx -> args -> PariGen.gen
```

`factorpadic ctx args` invokes PARI/GP [`factorpadic`](#val-factorpadic) via `lib/math/padic` `PadicPoly (factorpadic)`.

**Equivalents** PARI/GP [`factorpadic`](#val-factorpadic).

### <a name="val-fft"></a>`fft`

```sml
val fft : PariGen.ctx -> args -> PariGen.gen
```

`fft ctx args` invokes PARI/GP [`fft`](#val-fft) via `lib/math/poly` `PolyCtx (fft)`.

**Equivalents** PARI/GP [`fft`](#val-fft).

### <a name="val-fftinv"></a>`fftinv`

```sml
val fftinv : PariGen.ctx -> args -> PariGen.gen
```

`fftinv ctx args` invokes PARI/GP [`fftinv`](#val-fftinv) via `lib/math/poly` `PolyCtx (fftinv)`.

**Equivalents** PARI/GP [`fftinv`](#val-fftinv).

### <a name="val-intformal"></a>`intformal`

```sml
val intformal : PariGen.ctx -> args -> PariGen.gen
```

`intformal ctx args` invokes PARI/GP [`intformal`](#val-intformal) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (intformal)`.

**Equivalents** PARI/GP [`intformal`](#val-intformal).

### <a name="val-padicappr"></a>`padicappr`

```sml
val padicappr : PariGen.ctx -> args -> PariGen.gen
```

`padicappr ctx args` invokes PARI/GP [`padicappr`](#val-padicappr) via `lib/math/padic` `PadicPoly (padicappr)`.

**Equivalents** PARI/GP [`padicappr`](#val-padicappr).

### <a name="val-padicfields"></a>`padicfields`

```sml
val padicfields : PariGen.ctx -> args -> PariGen.gen
```

`padicfields ctx args` invokes PARI/GP [`padicfields`](#val-padicfields) via `lib/math/padic` `PadicPoly (padicfields)`.

**Equivalents** PARI/GP [`padicfields`](#val-padicfields).

### <a name="val-polchebyshev"></a>`polchebyshev`

```sml
val polchebyshev : PariGen.ctx -> args -> PariGen.gen
```

`polchebyshev ctx args` invokes PARI/GP [`polchebyshev`](#val-polchebyshev) via `lib/math/poly` `SpecialPoly (polchebyshev)`.

**Equivalents** PARI/GP [`polchebyshev`](#val-polchebyshev).

### <a name="val-polclass"></a>`polclass`

```sml
val polclass : PariGen.ctx -> args -> PariGen.gen
```

`polclass ctx args` invokes PARI/GP [`polclass`](#val-polclass) via `lib/math/poly` `SpecialPoly (polclass)`.

**Equivalents** PARI/GP [`polclass`](#val-polclass).

### <a name="val-polcoef"></a>`polcoef`

```sml
val polcoef : PariGen.ctx -> args -> PariGen.gen
```

`polcoef ctx args` invokes PARI/GP [`polcoef`](#val-polcoef) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polcoef)`.

**Equivalents** PARI/GP [`polcoef`](#val-polcoef).

### <a name="val-polcoeff"></a>`polcoeff`

```sml
val polcoeff : PariGen.ctx -> args -> PariGen.gen
```

`polcoeff ctx args` invokes PARI/GP [`polcoeff`](#val-polcoeff) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polcoeff)`.

**Equivalents** PARI/GP [`polcoeff`](#val-polcoeff).

### <a name="val-polcyclo"></a>`polcyclo`

```sml
val polcyclo : PariGen.ctx -> args -> PariGen.gen
```

`polcyclo ctx args` invokes PARI/GP [`polcyclo`](#val-polcyclo) via `lib/math/poly` `SpecialPoly (polcyclo)`.

**Equivalents** PARI/GP [`polcyclo`](#val-polcyclo).

### <a name="val-polcyclofactors"></a>`polcyclofactors`

```sml
val polcyclofactors : PariGen.ctx -> args -> PariGen.gen
```

`polcyclofactors ctx args` invokes PARI/GP [`polcyclofactors`](#val-polcyclofactors) via `lib/math/poly` `SpecialPoly (polcyclofactors)`.

**Equivalents** PARI/GP [`polcyclofactors`](#val-polcyclofactors).

### <a name="val-poldegree"></a>`poldegree`

```sml
val poldegree : PariGen.ctx -> args -> PariGen.gen
```

`poldegree ctx args` invokes PARI/GP [`poldegree`](#val-poldegree) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldegree)`.

**Equivalents** PARI/GP [`poldegree`](#val-poldegree).

### <a name="val-poldisc"></a>`poldisc`

```sml
val poldisc : PariGen.ctx -> args -> PariGen.gen
```

`poldisc ctx args` invokes PARI/GP [`poldisc`](#val-poldisc) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldisc)`.

**Equivalents** PARI/GP [`poldisc`](#val-poldisc).

### <a name="val-poldiscfactors"></a>`poldiscfactors`

```sml
val poldiscfactors : PariGen.ctx -> args -> PariGen.gen
```

`poldiscfactors ctx args` invokes PARI/GP [`poldiscfactors`](#val-poldiscfactors) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldiscfactors)`.

**Equivalents** PARI/GP [`poldiscfactors`](#val-poldiscfactors).

### <a name="val-poldiscreduced"></a>`poldiscreduced`

```sml
val poldiscreduced : PariGen.ctx -> args -> PariGen.gen
```

`poldiscreduced ctx args` invokes PARI/GP [`poldiscreduced`](#val-poldiscreduced) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poldiscreduced)`.

**Equivalents** PARI/GP [`poldiscreduced`](#val-poldiscreduced).

### <a name="val-polfromroots"></a>`polfromroots`

```sml
val polfromroots : PariGen.ctx -> args -> PariGen.gen
```

`polfromroots ctx args` invokes PARI/GP [`polfromroots`](#val-polfromroots) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polfromroots)`.

**Equivalents** PARI/GP [`polfromroots`](#val-polfromroots).

### <a name="val-polgraeffe"></a>`polgraeffe`

```sml
val polgraeffe : PariGen.ctx -> args -> PariGen.gen
```

`polgraeffe ctx args` invokes PARI/GP [`polgraeffe`](#val-polgraeffe) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polgraeffe)`.

**Equivalents** PARI/GP [`polgraeffe`](#val-polgraeffe).

### <a name="val-polhensellift"></a>`polhensellift`

```sml
val polhensellift : PariGen.ctx -> args -> PariGen.gen
```

`polhensellift ctx args` invokes PARI/GP [`polhensellift`](#val-polhensellift) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polhensellift)`.

**Equivalents** PARI/GP [`polhensellift`](#val-polhensellift).

### <a name="val-polhermite"></a>`polhermite`

```sml
val polhermite : PariGen.ctx -> args -> PariGen.gen
```

`polhermite ctx args` invokes PARI/GP [`polhermite`](#val-polhermite) via `lib/math/poly` `SpecialPoly (polhermite)`.

**Equivalents** PARI/GP [`polhermite`](#val-polhermite).

### <a name="val-polinterpolate"></a>`polinterpolate`

```sml
val polinterpolate : PariGen.ctx -> args -> PariGen.gen
```

`polinterpolate ctx args` invokes PARI/GP [`polinterpolate`](#val-polinterpolate) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polinterpolate)`.

**Equivalents** PARI/GP [`polinterpolate`](#val-polinterpolate).

### <a name="val-polisclass"></a>`polisclass`

```sml
val polisclass : PariGen.ctx -> args -> PariGen.gen
```

`polisclass ctx args` invokes PARI/GP [`polisclass`](#val-polisclass) via `lib/math/poly` `SpecialPoly (polisclass)`.

**Equivalents** PARI/GP [`polisclass`](#val-polisclass).

### <a name="val-poliscyclo"></a>`poliscyclo`

```sml
val poliscyclo : PariGen.ctx -> args -> PariGen.gen
```

`poliscyclo ctx args` invokes PARI/GP [`poliscyclo`](#val-poliscyclo) via `lib/math/poly` `SpecialPoly (poliscyclo)`.

**Equivalents** PARI/GP [`poliscyclo`](#val-poliscyclo).

### <a name="val-poliscycloprod"></a>`poliscycloprod`

```sml
val poliscycloprod : PariGen.ctx -> args -> PariGen.gen
```

`poliscycloprod ctx args` invokes PARI/GP [`poliscycloprod`](#val-poliscycloprod) via `lib/math/poly` `SpecialPoly (poliscycloprod)`.

**Equivalents** PARI/GP [`poliscycloprod`](#val-poliscycloprod).

### <a name="val-polisirreducible"></a>`polisirreducible`

```sml
val polisirreducible : PariGen.ctx -> args -> PariGen.gen
```

`polisirreducible ctx args` invokes PARI/GP [`polisirreducible`](#val-polisirreducible) via `lib/math/poly` `PolyFactor (polisirreducible)`.

**Equivalents** PARI/GP [`polisirreducible`](#val-polisirreducible).

### <a name="val-pollaguerre"></a>`pollaguerre`

```sml
val pollaguerre : PariGen.ctx -> args -> PariGen.gen
```

`pollaguerre ctx args` invokes PARI/GP [`pollaguerre`](#val-pollaguerre) via `lib/math/poly` `SpecialPoly (pollaguerre)`.

**Equivalents** PARI/GP [`pollaguerre`](#val-pollaguerre).

### <a name="val-pollead"></a>`pollead`

```sml
val pollead : PariGen.ctx -> args -> PariGen.gen
```

`pollead ctx args` invokes PARI/GP [`pollead`](#val-pollead) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (pollead)`.

**Equivalents** PARI/GP [`pollead`](#val-pollead).

### <a name="val-pollegendre"></a>`pollegendre`

```sml
val pollegendre : PariGen.ctx -> args -> PariGen.gen
```

`pollegendre ctx args` invokes PARI/GP [`pollegendre`](#val-pollegendre) via `lib/math/poly` `SpecialPoly (pollegendre)`.

**Equivalents** PARI/GP [`pollegendre`](#val-pollegendre).

### <a name="val-polmodular"></a>`polmodular`

```sml
val polmodular : PariGen.ctx -> args -> PariGen.gen
```

`polmodular ctx args` invokes PARI/GP [`polmodular`](#val-polmodular) via `lib/math/poly` `SpecialPoly (polmodular)`.

**Equivalents** PARI/GP [`polmodular`](#val-polmodular).

### <a name="val-polrecip"></a>`polrecip`

```sml
val polrecip : PariGen.ctx -> args -> PariGen.gen
```

`polrecip ctx args` invokes PARI/GP [`polrecip`](#val-polrecip) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polrecip)`.

**Equivalents** PARI/GP [`polrecip`](#val-polrecip).

### <a name="val-polresultant"></a>`polresultant`

```sml
val polresultant : PariGen.ctx -> args -> PariGen.gen
```

`polresultant ctx args` invokes PARI/GP [`polresultant`](#val-polresultant) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polresultant)`.

**Equivalents** PARI/GP [`polresultant`](#val-polresultant).

### <a name="val-polresultantext"></a>`polresultantext`

```sml
val polresultantext : PariGen.ctx -> args -> PariGen.gen
```

`polresultantext ctx args` invokes PARI/GP [`polresultantext`](#val-polresultantext) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polresultantext)`.

**Equivalents** PARI/GP [`polresultantext`](#val-polresultantext).

### <a name="val-polroots"></a>`polroots`

```sml
val polroots : PariGen.ctx -> args -> PariGen.gen
```

`polroots ctx args` invokes PARI/GP [`polroots`](#val-polroots) via `lib/math/poly` `PolyFactor (polroots)`.

**Equivalents** PARI/GP [`polroots`](#val-polroots).

### <a name="val-polrootsbound"></a>`polrootsbound`

```sml
val polrootsbound : PariGen.ctx -> args -> PariGen.gen
```

`polrootsbound ctx args` invokes PARI/GP [`polrootsbound`](#val-polrootsbound) via `lib/math/poly` `PolyFactor (polrootsbound)`.

**Equivalents** PARI/GP [`polrootsbound`](#val-polrootsbound).

### <a name="val-polrootsff"></a>`polrootsff`

```sml
val polrootsff : PariGen.ctx -> args -> PariGen.gen
```

`polrootsff ctx args` invokes PARI/GP [`polrootsff`](#val-polrootsff) via `lib/math/poly` `PolyCtx (polrootsff)`.

**Equivalents** PARI/GP [`polrootsff`](#val-polrootsff).

### <a name="val-polrootsmod"></a>`polrootsmod`

```sml
val polrootsmod : PariGen.ctx -> args -> PariGen.gen
```

`polrootsmod ctx args` invokes PARI/GP [`polrootsmod`](#val-polrootsmod) via `lib/math/poly` `PolyCtx (polrootsmod)`.

**Equivalents** PARI/GP [`polrootsmod`](#val-polrootsmod).

### <a name="val-polrootspadic"></a>`polrootspadic`

```sml
val polrootspadic : PariGen.ctx -> args -> PariGen.gen
```

`polrootspadic ctx args` invokes PARI/GP [`polrootspadic`](#val-polrootspadic) via `lib/math/padic` `PadicPoly (polrootspadic)`.

**Equivalents** PARI/GP [`polrootspadic`](#val-polrootspadic).

### <a name="val-polrootsreal"></a>`polrootsreal`

```sml
val polrootsreal : PariGen.ctx -> args -> PariGen.gen
```

`polrootsreal ctx args` invokes PARI/GP [`polrootsreal`](#val-polrootsreal) via `lib/math/poly` `PolyFactor (polrootsreal)`.

**Equivalents** PARI/GP [`polrootsreal`](#val-polrootsreal).

### <a name="val-polsturm"></a>`polsturm`

```sml
val polsturm : PariGen.ctx -> args -> PariGen.gen
```

`polsturm ctx args` invokes PARI/GP [`polsturm`](#val-polsturm) via `lib/math/poly` `PolyFactor (polsturm)`.

**Equivalents** PARI/GP [`polsturm`](#val-polsturm).

### <a name="val-polsubcyclo"></a>`polsubcyclo`

```sml
val polsubcyclo : PariGen.ctx -> args -> PariGen.gen
```

`polsubcyclo ctx args` invokes PARI/GP [`polsubcyclo`](#val-polsubcyclo) via `lib/math/poly` `SpecialPoly (polsubcyclo)`.

**Equivalents** PARI/GP [`polsubcyclo`](#val-polsubcyclo).

### <a name="val-polsubcyclofast"></a>`polsubcyclofast`

```sml
val polsubcyclofast : PariGen.ctx -> args -> PariGen.gen
```

`polsubcyclofast ctx args` invokes PARI/GP [`polsubcyclofast`](#val-polsubcyclofast) via `lib/math/poly` `SpecialPoly (polsubcyclofast)`.

**Equivalents** PARI/GP [`polsubcyclofast`](#val-polsubcyclofast).

### <a name="val-polsylvestermatrix"></a>`polsylvestermatrix`

```sml
val polsylvestermatrix : PariGen.ctx -> args -> PariGen.gen
```

`polsylvestermatrix ctx args` invokes PARI/GP [`polsylvestermatrix`](#val-polsylvestermatrix) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polsylvestermatrix)`.

**Equivalents** PARI/GP [`polsylvestermatrix`](#val-polsylvestermatrix).

### <a name="val-polsym"></a>`polsym`

```sml
val polsym : PariGen.ctx -> args -> PariGen.gen
```

`polsym ctx args` invokes PARI/GP [`polsym`](#val-polsym) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (polsym)`.

**Equivalents** PARI/GP [`polsym`](#val-polsym).

### <a name="val-poltchebi"></a>`poltchebi`

```sml
val poltchebi : PariGen.ctx -> args -> PariGen.gen
```

`poltchebi ctx args` invokes PARI/GP [`poltchebi`](#val-poltchebi) via `lib/math/poly` `SpecialPoly (poltchebi)`.

**Equivalents** PARI/GP [`poltchebi`](#val-poltchebi).

### <a name="val-polteichmuller"></a>`polteichmuller`

```sml
val polteichmuller : PariGen.ctx -> args -> PariGen.gen
```

`polteichmuller ctx args` invokes PARI/GP [`polteichmuller`](#val-polteichmuller) via `lib/math/padic` `PadicPoly (polteichmuller)`.

**Equivalents** PARI/GP [`polteichmuller`](#val-polteichmuller).

### <a name="val-poltomonic"></a>`poltomonic`

```sml
val poltomonic : PariGen.ctx -> args -> PariGen.gen
```

`poltomonic ctx args` invokes PARI/GP [`poltomonic`](#val-poltomonic) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (poltomonic)`.

**Equivalents** PARI/GP [`poltomonic`](#val-poltomonic).

### <a name="val-polzagier"></a>`polzagier`

```sml
val polzagier : PariGen.ctx -> args -> PariGen.gen
```

`polzagier ctx args` invokes PARI/GP [`polzagier`](#val-polzagier) via `lib/math/poly` `SpecialPoly (polzagier)`.

**Equivalents** PARI/GP [`polzagier`](#val-polzagier).

### <a name="val-seralgdep"></a>`seralgdep`

```sml
val seralgdep : PariGen.ctx -> args -> PariGen.gen
```

`seralgdep ctx args` invokes PARI/GP [`seralgdep`](#val-seralgdep) via `lib/math/poly` `PowerSeries (seralgdep)`.

**Equivalents** PARI/GP [`seralgdep`](#val-seralgdep).

### <a name="val-serconvol"></a>`serconvol`

```sml
val serconvol : PariGen.ctx -> args -> PariGen.gen
```

`serconvol ctx args` invokes PARI/GP [`serconvol`](#val-serconvol) via `lib/math/poly` `PowerSeries (serconvol)`.

**Equivalents** PARI/GP [`serconvol`](#val-serconvol).

### <a name="val-serdiffdep"></a>`serdiffdep`

```sml
val serdiffdep : PariGen.ctx -> args -> PariGen.gen
```

`serdiffdep ctx args` invokes PARI/GP [`serdiffdep`](#val-serdiffdep) via `lib/math/poly` `PowerSeries (serdiffdep)`.

**Equivalents** PARI/GP [`serdiffdep`](#val-serdiffdep).

### <a name="val-serlaplace"></a>`serlaplace`

```sml
val serlaplace : PariGen.ctx -> args -> PariGen.gen
```

`serlaplace ctx args` invokes PARI/GP [`serlaplace`](#val-serlaplace) via `lib/math/poly` `PowerSeries (serlaplace)`.

**Equivalents** PARI/GP [`serlaplace`](#val-serlaplace).

### <a name="val-serreverse"></a>`serreverse`

```sml
val serreverse : PariGen.ctx -> args -> PariGen.gen
```

`serreverse ctx args` invokes PARI/GP [`serreverse`](#val-serreverse) via `lib/math/poly` `PowerSeries (serreverse)`.

**Equivalents** PARI/GP [`serreverse`](#val-serreverse).

### <a name="val-subst"></a>`subst`

```sml
val subst : PariGen.ctx -> args -> PariGen.gen
```

`subst ctx args` invokes PARI/GP [`subst`](#val-subst) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (subst)`.

**Equivalents** PARI/GP [`subst`](#val-subst).

### <a name="val-substpol"></a>`substpol`

```sml
val substpol : PariGen.ctx -> args -> PariGen.gen
```

`substpol ctx args` invokes PARI/GP [`substpol`](#val-substpol) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (substpol)`.

**Equivalents** PARI/GP [`substpol`](#val-substpol).

### <a name="val-substvec"></a>`substvec`

```sml
val substvec : PariGen.ctx -> args -> PariGen.gen
```

`substvec ctx args` invokes PARI/GP [`substvec`](#val-substvec) via `lib/math/poly` `MPoly (substvec)`.

**Equivalents** PARI/GP [`substvec`](#val-substvec).

### <a name="val-sumformal"></a>`sumformal`

```sml
val sumformal : PariGen.ctx -> args -> PariGen.gen
```

`sumformal ctx args` invokes PARI/GP [`sumformal`](#val-sumformal) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (sumformal)`.

**Equivalents** PARI/GP [`sumformal`](#val-sumformal).

### <a name="val-taylor"></a>`taylor`

```sml
val taylor : PariGen.ctx -> args -> PariGen.gen
```

`taylor ctx args` invokes PARI/GP [`taylor`](#val-taylor) via `lib/math/poly` `PowerSeries (taylor)`.

**Equivalents** PARI/GP [`taylor`](#val-taylor).

## Programming (12 functions)

### <a name="val-forcomposite"></a>`forcomposite`

```sml
val forcomposite : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`forcomposite ctx args body` runs PARI/GP `_forcomposite_init` iterator via `lib/math/nt` [`MathIter.composites`](../../../math/nt/sig/MATH_ITER.md#val-composites).

**Equivalents** PARI/GP `_forcomposite_init`.

### <a name="val-fordiv"></a>`fordiv`

```sml
val fordiv : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`fordiv ctx args body` runs PARI/GP [`fordiv`](#val-fordiv) iterator via `lib/math/nt` [`MathIter.divisors`](../../../math/nt/sig/MATH_ITER.md#val-divisors).

**Equivalents** PARI/GP [`fordiv`](#val-fordiv).

### <a name="val-fordivfactored"></a>`fordivfactored`

```sml
val fordivfactored : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`fordivfactored ctx args body` runs PARI/GP [`fordivfactored`](#val-fordivfactored) iterator via `lib/math/nt` [`MathIter.divisorsFactored`](../../../math/nt/sig/MATH_ITER.md#val-divisorsfactored).

**Equivalents** PARI/GP [`fordivfactored`](#val-fordivfactored).

### <a name="val-forfactored"></a>`forfactored`

```sml
val forfactored : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`forfactored ctx args body` runs PARI/GP [`forfactored`](#val-forfactored) iterator via `lib/math/nt` [`MathIter.factored`](../../../math/nt/sig/MATH_ITER.md#val-factored).

**Equivalents** PARI/GP [`forfactored`](#val-forfactored).

### <a name="val-forpart"></a>`forpart`

```sml
val forpart : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`forpart ctx args body` runs PARI/GP `_forpart_init` iterator via `lib/math/nt` [`MathIter.parts`](../../../math/nt/sig/MATH_ITER.md#val-parts).

**Equivalents** PARI/GP `_forpart_init`.

### <a name="val-forperm"></a>`forperm`

```sml
val forperm : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`forperm ctx args body` runs PARI/GP `_forperm_init` iterator via `lib/math/nt` [`MathIter.perms`](../../../math/nt/sig/MATH_ITER.md#val-perms).

**Equivalents** PARI/GP `_forperm_init`.

### <a name="val-forprime"></a>`forprime`

```sml
val forprime : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`forprime ctx args body` runs PARI/GP `_diffptr` iterator via `lib/math/nt` [`MathIter.primes`](../../../math/nt/sig/MATH_ITER.md#val-primes).

**Equivalents** PARI/GP `_diffptr`.

### <a name="val-forprimestep"></a>`forprimestep`

```sml
val forprimestep : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`forprimestep ctx args body` runs PARI/GP `_forprimestep_init` iterator via `lib/math/nt` [`MathIter.primeStep`](../../../math/nt/sig/MATH_ITER.md#val-primestep).

**Equivalents** PARI/GP `_forprimestep_init`.

### <a name="val-forsquarefree"></a>`forsquarefree`

```sml
val forsquarefree : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`forsquarefree ctx args body` runs PARI/GP [`forsquarefree`](#val-forsquarefree) iterator via `lib/math/nt` [`MathIter.squareFree`](../../../math/nt/sig/MATH_ITER.md#val-squarefree).

**Equivalents** PARI/GP [`forsquarefree`](#val-forsquarefree).

### <a name="val-forsubgroup"></a>`forsubgroup`

```sml
val forsubgroup : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`forsubgroup ctx args body` runs PARI/GP [`forsubgroup`](#val-forsubgroup) iterator via `lib/math/nt` [`MathIter.subgroups`](../../../math/nt/sig/MATH_ITER.md#val-subgroups).

**Equivalents** PARI/GP [`forsubgroup`](#val-forsubgroup).

### <a name="val-forsubset"></a>`forsubset`

```sml
val forsubset : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`forsubset ctx args body` runs PARI/GP `_forsubset_init` iterator via `lib/math/nt` [`MathIter.subsets`](../../../math/nt/sig/MATH_ITER.md#val-subsets).

**Equivalents** PARI/GP `_forsubset_init`.

### <a name="val-forvec"></a>`forvec`

```sml
val forvec : PariGen.ctx -> args -> (PariGen.gen -> unit) -> unit
```

`forvec ctx args body` runs PARI/GP `_forvec_init` iterator via `lib/math/nt` [`MathIter.vecs`](../../../math/nt/sig/MATH_ITER.md#val-vecs).

**Equivalents** PARI/GP `_forvec_init`.

## Quadratic (13 functions)

### <a name="val-qfbclassno"></a>`qfbclassno`

```sml
val qfbclassno : PariGen.ctx -> args -> PariGen.gen
```

`qfbclassno ctx args` invokes PARI/GP [`qfbclassno`](#val-qfbclassno) via `lib/math/nt` `Qfb (qfbclassno)`.

**Equivalents** PARI/GP [`qfbclassno`](#val-qfbclassno).

### <a name="val-qfbcomp"></a>`qfbcomp`

```sml
val qfbcomp : PariGen.ctx -> args -> PariGen.gen
```

`qfbcomp ctx args` invokes PARI/GP [`qfbcomp`](#val-qfbcomp) via `lib/math/nt` `Qfb (qfbcomp)`.

**Equivalents** PARI/GP [`qfbcomp`](#val-qfbcomp).

### <a name="val-qfbcompraw"></a>`qfbcompraw`

```sml
val qfbcompraw : PariGen.ctx -> args -> PariGen.gen
```

`qfbcompraw ctx args` invokes PARI/GP [`qfbcompraw`](#val-qfbcompraw) via `lib/math/nt` `Qfb (qfbcompraw)`.

**Equivalents** PARI/GP [`qfbcompraw`](#val-qfbcompraw).

### <a name="val-qfbcornacchia"></a>`qfbcornacchia`

```sml
val qfbcornacchia : PariGen.ctx -> args -> PariGen.gen
```

`qfbcornacchia ctx args` invokes PARI/GP [`qfbcornacchia`](#val-qfbcornacchia) via `lib/math/nt` `Qfb (qfbcornacchia)`.

**Equivalents** PARI/GP [`qfbcornacchia`](#val-qfbcornacchia).

### <a name="val-qfbhclassno"></a>`qfbhclassno`

```sml
val qfbhclassno : PariGen.ctx -> args -> PariGen.gen
```

`qfbhclassno ctx args` invokes PARI/GP [`qfbhclassno`](#val-qfbhclassno) via `lib/math/nt` `Qfb (qfbhclassno)`.

**Equivalents** PARI/GP [`qfbhclassno`](#val-qfbhclassno).

### <a name="val-qfbnucomp"></a>`qfbnucomp`

```sml
val qfbnucomp : PariGen.ctx -> args -> PariGen.gen
```

`qfbnucomp ctx args` invokes PARI/GP [`qfbnucomp`](#val-qfbnucomp) via `lib/math/nt` `Qfb (qfbnucomp)`.

**Equivalents** PARI/GP [`qfbnucomp`](#val-qfbnucomp).

### <a name="val-qfbnupow"></a>`qfbnupow`

```sml
val qfbnupow : PariGen.ctx -> args -> PariGen.gen
```

`qfbnupow ctx args` invokes PARI/GP [`qfbnupow`](#val-qfbnupow) via `lib/math/nt` `Qfb (qfbnupow)`.

**Equivalents** PARI/GP [`qfbnupow`](#val-qfbnupow).

### <a name="val-qfbpow"></a>`qfbpow`

```sml
val qfbpow : PariGen.ctx -> args -> PariGen.gen
```

`qfbpow ctx args` invokes PARI/GP [`qfbpow`](#val-qfbpow) via `lib/math/nt` `Qfb (qfbpow)`.

**Equivalents** PARI/GP [`qfbpow`](#val-qfbpow).

### <a name="val-qfbpowraw"></a>`qfbpowraw`

```sml
val qfbpowraw : PariGen.ctx -> args -> PariGen.gen
```

`qfbpowraw ctx args` invokes PARI/GP [`qfbpowraw`](#val-qfbpowraw) via `lib/math/nt` `Qfb (qfbpowraw)`.

**Equivalents** PARI/GP [`qfbpowraw`](#val-qfbpowraw).

### <a name="val-qfbprimeform"></a>`qfbprimeform`

```sml
val qfbprimeform : PariGen.ctx -> args -> PariGen.gen
```

`qfbprimeform ctx args` invokes PARI/GP [`qfbprimeform`](#val-qfbprimeform) via `lib/math/nt` `Qfb (qfbprimeform)`.

**Equivalents** PARI/GP [`qfbprimeform`](#val-qfbprimeform).

### <a name="val-qfbred"></a>`qfbred`

```sml
val qfbred : PariGen.ctx -> args -> PariGen.gen
```

`qfbred ctx args` invokes PARI/GP [`qfbred`](#val-qfbred) via `lib/math/nt` `Qfb (qfbred)`.

**Equivalents** PARI/GP [`qfbred`](#val-qfbred).

### <a name="val-qfbredsl2"></a>`qfbredsl2`

```sml
val qfbredsl2 : PariGen.ctx -> args -> PariGen.gen
```

`qfbredsl2 ctx args` invokes PARI/GP [`qfbredsl2`](#val-qfbredsl2) via `lib/math/nt` `Qfb (qfbredsl2)`.

**Equivalents** PARI/GP [`qfbredsl2`](#val-qfbredsl2).

### <a name="val-qfbsolve"></a>`qfbsolve`

```sml
val qfbsolve : PariGen.ctx -> args -> PariGen.gen
```

`qfbsolve ctx args` invokes PARI/GP [`qfbsolve`](#val-qfbsolve) via `lib/math/nt` `Qfb (qfbsolve)`.

**Equivalents** PARI/GP [`qfbsolve`](#val-qfbsolve).

## Sums (39 functions)

### <a name="val-asympnum"></a>`asympnum`

```sml
val asympnum : PariGen.ctx -> args -> PariGen.gen
```

`asympnum ctx args` invokes PARI/GP [`asympnum`](#val-asympnum) via `lib/math/realinf` `BallAnalysis (asympnum)`.

**Equivalents** PARI/GP [`asympnum`](#val-asympnum).

### <a name="val-asympnumraw"></a>`asympnumraw`

```sml
val asympnumraw : PariGen.ctx -> args -> PariGen.gen
```

`asympnumraw ctx args` invokes PARI/GP [`asympnumraw`](#val-asympnumraw) via `lib/math/realinf` `BallAnalysis (asympnumraw)`.

**Equivalents** PARI/GP [`asympnumraw`](#val-asympnumraw).

### <a name="val-contfraceval"></a>`contfraceval`

```sml
val contfraceval : PariGen.ctx -> args -> PariGen.gen
```

`contfraceval ctx args` invokes PARI/GP [`contfraceval`](#val-contfraceval) via `lib/math/realinf` `BallAnalysis (contfraceval)`.

**Equivalents** PARI/GP [`contfraceval`](#val-contfraceval).

### <a name="val-contfracinit"></a>`contfracinit`

```sml
val contfracinit : PariGen.ctx -> args -> PariGen.gen
```

`contfracinit ctx args` invokes PARI/GP [`contfracinit`](#val-contfracinit) via `lib/math/realinf` `BallAnalysis (contfracinit)`.

**Equivalents** PARI/GP [`contfracinit`](#val-contfracinit).

### <a name="val-derivnum"></a>`derivnum`

```sml
val derivnum : PariGen.ctx -> args -> PariGen.gen
```

`derivnum ctx args` invokes PARI/GP [`derivnum`](#val-derivnum) via `lib/math/realinf` `BallAnalysis (derivnum)`.

**Equivalents** PARI/GP [`derivnum`](#val-derivnum).

### <a name="val-intcirc"></a>`intcirc`

```sml
val intcirc : PariGen.ctx -> args -> PariGen.gen
```

`intcirc ctx args` invokes PARI/GP [`intcirc`](#val-intcirc) via `lib/math/realinf` `BallAnalysis (intcirc)`.

**Equivalents** PARI/GP [`intcirc`](#val-intcirc).

### <a name="val-intfuncinit"></a>`intfuncinit`

```sml
val intfuncinit : PariGen.ctx -> args -> PariGen.gen
```

`intfuncinit ctx args` invokes PARI/GP [`intfuncinit`](#val-intfuncinit) via `lib/math/realinf` `BallAnalysis (intfuncinit)`.

**Equivalents** PARI/GP [`intfuncinit`](#val-intfuncinit).

### <a name="val-intnum"></a>`intnum`

```sml
val intnum : PariGen.ctx -> args -> PariGen.gen
```

`intnum ctx args` invokes PARI/GP [`intnum`](#val-intnum) via `lib/math/realinf` `BallAnalysis (intnum)`.

**Equivalents** PARI/GP [`intnum`](#val-intnum).

### <a name="val-intnumgauss"></a>`intnumgauss`

```sml
val intnumgauss : PariGen.ctx -> args -> PariGen.gen
```

`intnumgauss ctx args` invokes PARI/GP [`intnumgauss`](#val-intnumgauss) via `lib/math/realinf` `BallAnalysis (intnumgauss)`.

**Equivalents** PARI/GP [`intnumgauss`](#val-intnumgauss).

### <a name="val-intnumgaussinit"></a>`intnumgaussinit`

```sml
val intnumgaussinit : PariGen.ctx -> args -> PariGen.gen
```

`intnumgaussinit ctx args` invokes PARI/GP [`intnumgaussinit`](#val-intnumgaussinit) via `lib/math/realinf` `BallAnalysis (intnumgaussinit)`.

**Equivalents** PARI/GP [`intnumgaussinit`](#val-intnumgaussinit).

### <a name="val-intnuminit"></a>`intnuminit`

```sml
val intnuminit : PariGen.ctx -> args -> PariGen.gen
```

`intnuminit ctx args` invokes PARI/GP [`intnuminit`](#val-intnuminit) via `lib/math/realinf` `BallAnalysis (intnuminit)`.

**Equivalents** PARI/GP [`intnuminit`](#val-intnuminit).

### <a name="val-intnumosc"></a>`intnumosc`

```sml
val intnumosc : PariGen.ctx -> args -> PariGen.gen
```

`intnumosc ctx args` invokes PARI/GP [`intnumosc`](#val-intnumosc) via `lib/math/realinf` `BallAnalysis (intnumosc)`.

**Equivalents** PARI/GP [`intnumosc`](#val-intnumosc).

### <a name="val-intnumromb"></a>`intnumromb`

```sml
val intnumromb : PariGen.ctx -> args -> PariGen.gen
```

`intnumromb ctx args` invokes PARI/GP [`intnumromb`](#val-intnumromb) via `lib/math/realinf` `BallAnalysis (intnumromb)`.

**Equivalents** PARI/GP [`intnumromb`](#val-intnumromb).

### <a name="val-laurentseries"></a>`laurentseries`

```sml
val laurentseries : PariGen.ctx -> args -> PariGen.gen
```

`laurentseries ctx args` invokes PARI/GP [`laurentseries`](#val-laurentseries) via `lib/math/realinf` `BallAnalysis (laurentseries)`.

**Equivalents** PARI/GP [`laurentseries`](#val-laurentseries).

### <a name="val-limitnum"></a>`limitnum`

```sml
val limitnum : PariGen.ctx -> args -> PariGen.gen
```

`limitnum ctx args` invokes PARI/GP [`limitnum`](#val-limitnum) via `lib/math/realinf` `BallAnalysis (limitnum)`.

**Equivalents** PARI/GP [`limitnum`](#val-limitnum).

### <a name="val-prod"></a>`prod`

```sml
val prod : PariGen.ctx -> args -> PariGen.gen
```

`prod ctx args` invokes PARI/GP [`prod`](#val-prod) via `lib/math/algebra` `RingCtx (prod)`.

**Equivalents** PARI/GP [`prod`](#val-prod).

### <a name="val-prodeuler"></a>`prodeuler`

```sml
val prodeuler : PariGen.ctx -> args -> PariGen.gen
```

`prodeuler ctx args` invokes PARI/GP [`prodeuler`](#val-prodeuler) via `lib/math/realinf` `BallAnalysis (prodeuler)`.

**Equivalents** PARI/GP [`prodeuler`](#val-prodeuler).

### <a name="val-prodeulerrat"></a>`prodeulerrat`

```sml
val prodeulerrat : PariGen.ctx -> args -> PariGen.gen
```

`prodeulerrat ctx args` invokes PARI/GP [`prodeulerrat`](#val-prodeulerrat) via `lib/math/realinf` `BallAnalysis (prodeulerrat)`.

**Equivalents** PARI/GP [`prodeulerrat`](#val-prodeulerrat).

### <a name="val-prodinf"></a>`prodinf`

```sml
val prodinf : PariGen.ctx -> args -> PariGen.gen
```

`prodinf ctx args` invokes PARI/GP [`prodinf`](#val-prodinf) via `lib/math/realinf` `BallAnalysis (prodinf)`.

**Equivalents** PARI/GP [`prodinf`](#val-prodinf).

### <a name="val-prodnumrat"></a>`prodnumrat`

```sml
val prodnumrat : PariGen.ctx -> args -> PariGen.gen
```

`prodnumrat ctx args` invokes PARI/GP [`prodnumrat`](#val-prodnumrat) via `lib/math/realinf` `BallAnalysis (prodnumrat)`.

**Equivalents** PARI/GP [`prodnumrat`](#val-prodnumrat).

### <a name="val-solve"></a>`solve`

```sml
val solve : PariGen.ctx -> args -> PariGen.gen
```

`solve ctx args` invokes PARI/GP [`solve`](#val-solve) via `lib/math/realinf` `BallAnalysis (solve)`.

**Equivalents** PARI/GP [`solve`](#val-solve).

### <a name="val-solvestep"></a>`solvestep`

```sml
val solvestep : PariGen.ctx -> args -> PariGen.gen
```

`solvestep ctx args` invokes PARI/GP [`solvestep`](#val-solvestep) via `lib/math/realinf` `BallAnalysis (solvestep)`.

**Equivalents** PARI/GP [`solvestep`](#val-solvestep).

### <a name="val-sum"></a>`sum`

```sml
val sum : PariGen.ctx -> args -> PariGen.gen
```

`sum ctx args` invokes PARI/GP [`sum`](#val-sum) via `lib/math/algebra` `RingCtx (sum)`.

**Equivalents** PARI/GP [`sum`](#val-sum).

### <a name="val-sumalt"></a>`sumalt`

```sml
val sumalt : PariGen.ctx -> args -> PariGen.gen
```

`sumalt ctx args` invokes PARI/GP [`sumalt`](#val-sumalt) via `lib/math/realinf` `BallAnalysis (sumalt)`.

**Equivalents** PARI/GP [`sumalt`](#val-sumalt).

### <a name="val-sumdiv"></a>`sumdiv`

```sml
val sumdiv : PariGen.ctx -> args -> PariGen.gen
```

`sumdiv ctx args` invokes PARI/GP [`sumdiv`](#val-sumdiv) via `lib/math/nt` `ArithFn (sumdiv)`.

**Equivalents** PARI/GP [`sumdiv`](#val-sumdiv).

### <a name="val-sumdivmult"></a>`sumdivmult`

```sml
val sumdivmult : PariGen.ctx -> args -> PariGen.gen
```

`sumdivmult ctx args` invokes PARI/GP [`sumdivmult`](#val-sumdivmult) via `lib/math/nt` `ArithFn (sumdivmult)`.

**Equivalents** PARI/GP [`sumdivmult`](#val-sumdivmult).

### <a name="val-sumeulerrat"></a>`sumeulerrat`

```sml
val sumeulerrat : PariGen.ctx -> args -> PariGen.gen
```

`sumeulerrat ctx args` invokes PARI/GP [`sumeulerrat`](#val-sumeulerrat) via `lib/math/realinf` `BallAnalysis (sumeulerrat)`.

**Equivalents** PARI/GP [`sumeulerrat`](#val-sumeulerrat).

### <a name="val-suminf"></a>`suminf`

```sml
val suminf : PariGen.ctx -> args -> PariGen.gen
```

`suminf ctx args` invokes PARI/GP [`suminf`](#val-suminf) via `lib/math/realinf` `BallAnalysis (suminf)`.

**Equivalents** PARI/GP [`suminf`](#val-suminf).

### <a name="val-sumnum"></a>`sumnum`

```sml
val sumnum : PariGen.ctx -> args -> PariGen.gen
```

`sumnum ctx args` invokes PARI/GP [`sumnum`](#val-sumnum) via `lib/math/realinf` `BallAnalysis (sumnum)`.

**Equivalents** PARI/GP [`sumnum`](#val-sumnum).

### <a name="val-sumnumap"></a>`sumnumap`

```sml
val sumnumap : PariGen.ctx -> args -> PariGen.gen
```

`sumnumap ctx args` invokes PARI/GP [`sumnumap`](#val-sumnumap) via `lib/math/realinf` `BallAnalysis (sumnumap)`.

**Equivalents** PARI/GP [`sumnumap`](#val-sumnumap).

### <a name="val-sumnumapinit"></a>`sumnumapinit`

```sml
val sumnumapinit : PariGen.ctx -> args -> PariGen.gen
```

`sumnumapinit ctx args` invokes PARI/GP [`sumnumapinit`](#val-sumnumapinit) via `lib/math/realinf` `BallAnalysis (sumnumapinit)`.

**Equivalents** PARI/GP [`sumnumapinit`](#val-sumnumapinit).

### <a name="val-sumnuminit"></a>`sumnuminit`

```sml
val sumnuminit : PariGen.ctx -> args -> PariGen.gen
```

`sumnuminit ctx args` invokes PARI/GP [`sumnuminit`](#val-sumnuminit) via `lib/math/realinf` `BallAnalysis (sumnuminit)`.

**Equivalents** PARI/GP [`sumnuminit`](#val-sumnuminit).

### <a name="val-sumnumlagrange"></a>`sumnumlagrange`

```sml
val sumnumlagrange : PariGen.ctx -> args -> PariGen.gen
```

`sumnumlagrange ctx args` invokes PARI/GP [`sumnumlagrange`](#val-sumnumlagrange) via `lib/math/realinf` `BallAnalysis (sumnumlagrange)`.

**Equivalents** PARI/GP [`sumnumlagrange`](#val-sumnumlagrange).

### <a name="val-sumnumlagrangeinit"></a>`sumnumlagrangeinit`

```sml
val sumnumlagrangeinit : PariGen.ctx -> args -> PariGen.gen
```

`sumnumlagrangeinit ctx args` invokes PARI/GP [`sumnumlagrangeinit`](#val-sumnumlagrangeinit) via `lib/math/realinf` `BallAnalysis (sumnumlagrangeinit)`.

**Equivalents** PARI/GP [`sumnumlagrangeinit`](#val-sumnumlagrangeinit).

### <a name="val-sumnummonien"></a>`sumnummonien`

```sml
val sumnummonien : PariGen.ctx -> args -> PariGen.gen
```

`sumnummonien ctx args` invokes PARI/GP [`sumnummonien`](#val-sumnummonien) via `lib/math/realinf` `BallAnalysis (sumnummonien)`.

**Equivalents** PARI/GP [`sumnummonien`](#val-sumnummonien).

### <a name="val-sumnummonieninit"></a>`sumnummonieninit`

```sml
val sumnummonieninit : PariGen.ctx -> args -> PariGen.gen
```

`sumnummonieninit ctx args` invokes PARI/GP [`sumnummonieninit`](#val-sumnummonieninit) via `lib/math/realinf` `BallAnalysis (sumnummonieninit)`.

**Equivalents** PARI/GP [`sumnummonieninit`](#val-sumnummonieninit).

### <a name="val-sumnumrat"></a>`sumnumrat`

```sml
val sumnumrat : PariGen.ctx -> args -> PariGen.gen
```

`sumnumrat ctx args` invokes PARI/GP [`sumnumrat`](#val-sumnumrat) via `lib/math/realinf` `BallAnalysis (sumnumrat)`.

**Equivalents** PARI/GP [`sumnumrat`](#val-sumnumrat).

### <a name="val-sumnumsidi"></a>`sumnumsidi`

```sml
val sumnumsidi : PariGen.ctx -> args -> PariGen.gen
```

`sumnumsidi ctx args` invokes PARI/GP [`sumnumsidi`](#val-sumnumsidi) via `lib/math/realinf` `BallAnalysis (sumnumsidi)`.

**Equivalents** PARI/GP [`sumnumsidi`](#val-sumnumsidi).

### <a name="val-sumpos"></a>`sumpos`

```sml
val sumpos : PariGen.ctx -> args -> PariGen.gen
```

`sumpos ctx args` invokes PARI/GP [`sumpos`](#val-sumpos) via `lib/math/realinf` `BallAnalysis (sumpos)`.

**Equivalents** PARI/GP [`sumpos`](#val-sumpos).

## Transcendental (75 functions)

### <a name="val-catalan"></a>`Catalan`

```sml
val Catalan : PariGen.ctx -> args -> PariGen.gen
```

`Catalan ctx args` invokes PARI/GP [`Catalan`](#val-catalan) via `lib/math/realinf` `RealConst (Catalan)`.

**Equivalents** PARI/GP [`Catalan`](#val-catalan).

### <a name="val-euler"></a>`Euler`

```sml
val Euler : PariGen.ctx -> args -> PariGen.gen
```

`Euler ctx args` invokes PARI/GP [`Euler`](#val-euler) via `lib/math/realinf` `RealConst (Euler)`.

**Equivalents** PARI/GP [`Euler`](#val-euler).

### <a name="val-i"></a>`I`

```sml
val I : PariGen.ctx -> args -> PariGen.gen
```

`I ctx args` invokes PARI/GP [`I`](#val-i) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (I)`.

**Equivalents** PARI/GP [`I`](#val-i).

### <a name="val-pi"></a>`Pi`

```sml
val Pi : PariGen.ctx -> args -> PariGen.gen
```

`Pi ctx args` invokes PARI/GP [`Pi`](#val-pi) via `lib/math/realinf` `RealConst (Pi)`.

**Equivalents** PARI/GP [`Pi`](#val-pi).

### <a name="val-abs"></a>`abs`

```sml
val abs : PariGen.ctx -> args -> PariGen.gen
```

`abs ctx args` invokes PARI/GP [`abs`](#val-abs) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (abs)`.

**Equivalents** PARI/GP [`abs`](#val-abs).

### <a name="val-acos"></a>`acos`

```sml
val acos : PariGen.ctx -> args -> PariGen.gen
```

`acos ctx args` invokes PARI/GP [`acos`](#val-acos) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (acos)`.

**Equivalents** PARI/GP [`acos`](#val-acos).

### <a name="val-acosh"></a>`acosh`

```sml
val acosh : PariGen.ctx -> args -> PariGen.gen
```

`acosh ctx args` invokes PARI/GP [`acosh`](#val-acosh) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (acosh)`.

**Equivalents** PARI/GP [`acosh`](#val-acosh).

### <a name="val-agm"></a>`agm`

```sml
val agm : PariGen.ctx -> args -> PariGen.gen
```

`agm ctx args` invokes PARI/GP [`agm`](#val-agm) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (agm)`.

**Equivalents** PARI/GP [`agm`](#val-agm).

### <a name="val-airy"></a>`airy`

```sml
val airy : PariGen.ctx -> args -> PariGen.gen
```

`airy ctx args` invokes PARI/GP [`airy`](#val-airy) via `lib/math/realinf` `SpecialBall / SpecialBallExt (airy)`.

**Equivalents** PARI/GP [`airy`](#val-airy).

### <a name="val-arg"></a>`arg`

```sml
val arg : PariGen.ctx -> args -> PariGen.gen
```

`arg ctx args` invokes PARI/GP [`arg`](#val-arg) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (arg)`.

**Equivalents** PARI/GP [`arg`](#val-arg).

### <a name="val-asin"></a>`asin`

```sml
val asin : PariGen.ctx -> args -> PariGen.gen
```

`asin ctx args` invokes PARI/GP [`asin`](#val-asin) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (asin)`.

**Equivalents** PARI/GP [`asin`](#val-asin).

### <a name="val-asinh"></a>`asinh`

```sml
val asinh : PariGen.ctx -> args -> PariGen.gen
```

`asinh ctx args` invokes PARI/GP [`asinh`](#val-asinh) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (asinh)`.

**Equivalents** PARI/GP [`asinh`](#val-asinh).

### <a name="val-atan"></a>`atan`

```sml
val atan : PariGen.ctx -> args -> PariGen.gen
```

`atan ctx args` invokes PARI/GP [`atan`](#val-atan) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (atan)`.

**Equivalents** PARI/GP [`atan`](#val-atan).

### <a name="val-atanh"></a>`atanh`

```sml
val atanh : PariGen.ctx -> args -> PariGen.gen
```

`atanh ctx args` invokes PARI/GP [`atanh`](#val-atanh) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (atanh)`.

**Equivalents** PARI/GP [`atanh`](#val-atanh).

### <a name="val-besselh1"></a>`besselh1`

```sml
val besselh1 : PariGen.ctx -> args -> PariGen.gen
```

`besselh1 ctx args` invokes PARI/GP [`besselh1`](#val-besselh1) via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselh1)`.

**Equivalents** PARI/GP [`besselh1`](#val-besselh1).

### <a name="val-besselh2"></a>`besselh2`

```sml
val besselh2 : PariGen.ctx -> args -> PariGen.gen
```

`besselh2 ctx args` invokes PARI/GP [`besselh2`](#val-besselh2) via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselh2)`.

**Equivalents** PARI/GP [`besselh2`](#val-besselh2).

### <a name="val-besseli"></a>`besseli`

```sml
val besseli : PariGen.ctx -> args -> PariGen.gen
```

`besseli ctx args` invokes PARI/GP [`besseli`](#val-besseli) via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseli)`.

**Equivalents** PARI/GP [`besseli`](#val-besseli).

### <a name="val-besselj"></a>`besselj`

```sml
val besselj : PariGen.ctx -> args -> PariGen.gen
```

`besselj ctx args` invokes PARI/GP [`besselj`](#val-besselj) via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselj)`.

**Equivalents** PARI/GP [`besselj`](#val-besselj).

### <a name="val-besseljh"></a>`besseljh`

```sml
val besseljh : PariGen.ctx -> args -> PariGen.gen
```

`besseljh ctx args` invokes PARI/GP [`besseljh`](#val-besseljh) via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseljh)`.

**Equivalents** PARI/GP [`besseljh`](#val-besseljh).

### <a name="val-besseljzero"></a>`besseljzero`

```sml
val besseljzero : PariGen.ctx -> args -> PariGen.gen
```

`besseljzero ctx args` invokes PARI/GP [`besseljzero`](#val-besseljzero) via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseljzero)`.

**Equivalents** PARI/GP [`besseljzero`](#val-besseljzero).

### <a name="val-besselk"></a>`besselk`

```sml
val besselk : PariGen.ctx -> args -> PariGen.gen
```

`besselk ctx args` invokes PARI/GP [`besselk`](#val-besselk) via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselk)`.

**Equivalents** PARI/GP [`besselk`](#val-besselk).

### <a name="val-besseln"></a>`besseln`

```sml
val besseln : PariGen.ctx -> args -> PariGen.gen
```

`besseln ctx args` invokes PARI/GP [`besseln`](#val-besseln) via `lib/math/realinf` `SpecialBall / SpecialBallExt (besseln)`.

**Equivalents** PARI/GP [`besseln`](#val-besseln).

### <a name="val-bessely"></a>`bessely`

```sml
val bessely : PariGen.ctx -> args -> PariGen.gen
```

`bessely ctx args` invokes PARI/GP [`bessely`](#val-bessely) via `lib/math/realinf` `SpecialBall / SpecialBallExt (bessely)`.

**Equivalents** PARI/GP [`bessely`](#val-bessely).

### <a name="val-besselyzero"></a>`besselyzero`

```sml
val besselyzero : PariGen.ctx -> args -> PariGen.gen
```

`besselyzero ctx args` invokes PARI/GP [`besselyzero`](#val-besselyzero) via `lib/math/realinf` `SpecialBall / SpecialBallExt (besselyzero)`.

**Equivalents** PARI/GP [`besselyzero`](#val-besselyzero).

### <a name="val-cos"></a>`cos`

```sml
val cos : PariGen.ctx -> args -> PariGen.gen
```

`cos ctx args` invokes PARI/GP [`cos`](#val-cos) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cos)`.

**Equivalents** PARI/GP [`cos`](#val-cos).

### <a name="val-cosh"></a>`cosh`

```sml
val cosh : PariGen.ctx -> args -> PariGen.gen
```

`cosh ctx args` invokes PARI/GP [`cosh`](#val-cosh) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cosh)`.

**Equivalents** PARI/GP [`cosh`](#val-cosh).

### <a name="val-cotan"></a>`cotan`

```sml
val cotan : PariGen.ctx -> args -> PariGen.gen
```

`cotan ctx args` invokes PARI/GP [`cotan`](#val-cotan) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cotan)`.

**Equivalents** PARI/GP [`cotan`](#val-cotan).

### <a name="val-cotanh"></a>`cotanh`

```sml
val cotanh : PariGen.ctx -> args -> PariGen.gen
```

`cotanh ctx args` invokes PARI/GP [`cotanh`](#val-cotanh) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (cotanh)`.

**Equivalents** PARI/GP [`cotanh`](#val-cotanh).

### <a name="val-dilog"></a>`dilog`

```sml
val dilog : PariGen.ctx -> args -> PariGen.gen
```

`dilog ctx args` invokes PARI/GP [`dilog`](#val-dilog) via `lib/math/realinf` `SpecialBall / SpecialBallExt (dilog)`.

**Equivalents** PARI/GP [`dilog`](#val-dilog).

### <a name="val-eint1"></a>`eint1`

```sml
val eint1 : PariGen.ctx -> args -> PariGen.gen
```

`eint1 ctx args` invokes PARI/GP [`eint1`](#val-eint1) via `lib/math/realinf` `SpecialBall / SpecialBallExt (eint1)`.

**Equivalents** PARI/GP [`eint1`](#val-eint1).

### <a name="val-elle"></a>`ellE`

```sml
val ellE : PariGen.ctx -> args -> PariGen.gen
```

`ellE ctx args` invokes PARI/GP [`ellE`](#val-elle) via `lib/math/realinf` `SpecialBall / SpecialBallExt (ellE)`.

**Equivalents** PARI/GP [`ellE`](#val-elle).

### <a name="val-ellk"></a>`ellK`

```sml
val ellK : PariGen.ctx -> args -> PariGen.gen
```

`ellK ctx args` invokes PARI/GP [`ellK`](#val-ellk) via `lib/math/realinf` `SpecialBall / SpecialBallExt (ellK)`.

**Equivalents** PARI/GP [`ellK`](#val-ellk).

### <a name="val-elljacobi"></a>`elljacobi`

```sml
val elljacobi : PariGen.ctx -> args -> PariGen.gen
```

`elljacobi ctx args` invokes PARI/GP [`elljacobi`](#val-elljacobi) via `lib/math/realinf` `SpecialBall / SpecialBallExt (elljacobi)`.

**Equivalents** PARI/GP [`elljacobi`](#val-elljacobi).

### <a name="val-erfc"></a>`erfc`

```sml
val erfc : PariGen.ctx -> args -> PariGen.gen
```

`erfc ctx args` invokes PARI/GP [`erfc`](#val-erfc) via `lib/math/realinf` `SpecialBall / SpecialBallExt (erfc)`.

**Equivalents** PARI/GP [`erfc`](#val-erfc).

### <a name="val-eta"></a>`eta`

```sml
val eta : PariGen.ctx -> args -> PariGen.gen
```

`eta ctx args` invokes PARI/GP [`eta`](#val-eta) via `lib/math/realinf` `SpecialBall / SpecialBallExt (eta)`.

**Equivalents** PARI/GP [`eta`](#val-eta).

### <a name="val-exp"></a>`exp`

```sml
val exp : PariGen.ctx -> args -> PariGen.gen
```

`exp ctx args` invokes PARI/GP [`exp`](#val-exp) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (exp)`.

**Equivalents** PARI/GP [`exp`](#val-exp).

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : PariGen.ctx -> args -> PariGen.gen
```

`expm1 ctx args` invokes PARI/GP [`expm1`](#val-expm1) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (expm1)`.

**Equivalents** PARI/GP [`expm1`](#val-expm1).

### <a name="val-gamma"></a>`gamma`

```sml
val gamma : PariGen.ctx -> args -> PariGen.gen
```

`gamma ctx args` invokes PARI/GP [`gamma`](#val-gamma) via `lib/math/realinf` `SpecialBall / SpecialBallExt (gamma)`.

**Equivalents** PARI/GP [`gamma`](#val-gamma).

### <a name="val-gammah"></a>`gammah`

```sml
val gammah : PariGen.ctx -> args -> PariGen.gen
```

`gammah ctx args` invokes PARI/GP [`gammah`](#val-gammah) via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammah)`.

**Equivalents** PARI/GP [`gammah`](#val-gammah).

### <a name="val-gammamellininv"></a>`gammamellininv`

```sml
val gammamellininv : PariGen.ctx -> args -> PariGen.gen
```

`gammamellininv ctx args` invokes PARI/GP [`gammamellininv`](#val-gammamellininv) via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammamellininv)`.

**Equivalents** PARI/GP [`gammamellininv`](#val-gammamellininv).

### <a name="val-gammamellininvasymp"></a>`gammamellininvasymp`

```sml
val gammamellininvasymp : PariGen.ctx -> args -> PariGen.gen
```

`gammamellininvasymp ctx args` invokes PARI/GP [`gammamellininvasymp`](#val-gammamellininvasymp) via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammamellininvasymp)`.

**Equivalents** PARI/GP [`gammamellininvasymp`](#val-gammamellininvasymp).

### <a name="val-gammamellininvinit"></a>`gammamellininvinit`

```sml
val gammamellininvinit : PariGen.ctx -> args -> PariGen.gen
```

`gammamellininvinit ctx args` invokes PARI/GP [`gammamellininvinit`](#val-gammamellininvinit) via `lib/math/realinf` `SpecialBall / SpecialBallExt (gammamellininvinit)`.

**Equivalents** PARI/GP [`gammamellininvinit`](#val-gammamellininvinit).

### <a name="val-hypergeom"></a>`hypergeom`

```sml
val hypergeom : PariGen.ctx -> args -> PariGen.gen
```

`hypergeom ctx args` invokes PARI/GP [`hypergeom`](#val-hypergeom) via `lib/math/realinf` `SpecialBall / SpecialBallExt (hypergeom)`.

**Equivalents** PARI/GP [`hypergeom`](#val-hypergeom).

### <a name="val-hyperu"></a>`hyperu`

```sml
val hyperu : PariGen.ctx -> args -> PariGen.gen
```

`hyperu ctx args` invokes PARI/GP [`hyperu`](#val-hyperu) via `lib/math/realinf` `SpecialBall / SpecialBallExt (hyperu)`.

**Equivalents** PARI/GP [`hyperu`](#val-hyperu).

### <a name="val-incgam"></a>`incgam`

```sml
val incgam : PariGen.ctx -> args -> PariGen.gen
```

`incgam ctx args` invokes PARI/GP [`incgam`](#val-incgam) via `lib/math/realinf` `SpecialBall / SpecialBallExt (incgam)`.

**Equivalents** PARI/GP [`incgam`](#val-incgam).

### <a name="val-incgamc"></a>`incgamc`

```sml
val incgamc : PariGen.ctx -> args -> PariGen.gen
```

`incgamc ctx args` invokes PARI/GP [`incgamc`](#val-incgamc) via `lib/math/realinf` `SpecialBall / SpecialBallExt (incgamc)`.

**Equivalents** PARI/GP [`incgamc`](#val-incgamc).

### <a name="val-lambertw"></a>`lambertw`

```sml
val lambertw : PariGen.ctx -> args -> PariGen.gen
```

`lambertw ctx args` invokes PARI/GP [`lambertw`](#val-lambertw) via `lib/math/realinf` `SpecialBall / SpecialBallExt (lambertw)`.

**Equivalents** PARI/GP [`lambertw`](#val-lambertw).

### <a name="val-lerchphi"></a>`lerchphi`

```sml
val lerchphi : PariGen.ctx -> args -> PariGen.gen
```

`lerchphi ctx args` invokes PARI/GP [`lerchphi`](#val-lerchphi) via `lib/math/realinf` `SpecialBall / SpecialBallExt (lerchphi)`.

**Equivalents** PARI/GP [`lerchphi`](#val-lerchphi).

### <a name="val-lerchzeta"></a>`lerchzeta`

```sml
val lerchzeta : PariGen.ctx -> args -> PariGen.gen
```

`lerchzeta ctx args` invokes PARI/GP [`lerchzeta`](#val-lerchzeta) via `lib/math/realinf` `SpecialBall / SpecialBallExt (lerchzeta)`.

**Equivalents** PARI/GP [`lerchzeta`](#val-lerchzeta).

### <a name="val-lngamma"></a>`lngamma`

```sml
val lngamma : PariGen.ctx -> args -> PariGen.gen
```

`lngamma ctx args` invokes PARI/GP [`lngamma`](#val-lngamma) via `lib/math/realinf` `SpecialBall / SpecialBallExt (lngamma)`.

**Equivalents** PARI/GP [`lngamma`](#val-lngamma).

### <a name="val-log"></a>`log`

```sml
val log : PariGen.ctx -> args -> PariGen.gen
```

`log ctx args` invokes PARI/GP [`log`](#val-log) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (log)`.

**Equivalents** PARI/GP [`log`](#val-log).

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : PariGen.ctx -> args -> PariGen.gen
```

`log1p ctx args` invokes PARI/GP [`log1p`](#val-log1p) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (log1p)`.

**Equivalents** PARI/GP [`log1p`](#val-log1p).

### <a name="val-polylog"></a>`polylog`

```sml
val polylog : PariGen.ctx -> args -> PariGen.gen
```

`polylog ctx args` invokes PARI/GP [`polylog`](#val-polylog) via `lib/math/realinf` `SpecialBall / SpecialBallExt (polylog)`.

**Equivalents** PARI/GP [`polylog`](#val-polylog).

### <a name="val-polylogmult"></a>`polylogmult`

```sml
val polylogmult : PariGen.ctx -> args -> PariGen.gen
```

`polylogmult ctx args` invokes PARI/GP [`polylogmult`](#val-polylogmult) via `lib/math/realinf` `SpecialBall / SpecialBallExt (polylogmult)`.

**Equivalents** PARI/GP [`polylogmult`](#val-polylogmult).

### <a name="val-psi"></a>`psi`

```sml
val psi : PariGen.ctx -> args -> PariGen.gen
```

`psi ctx args` invokes PARI/GP [`psi`](#val-psi) via `lib/math/realinf` `SpecialBall / SpecialBallExt (psi)`.

**Equivalents** PARI/GP [`psi`](#val-psi).

### <a name="val-rootsof1"></a>`rootsof1`

```sml
val rootsof1 : PariGen.ctx -> args -> PariGen.gen
```

`rootsof1 ctx args` invokes PARI/GP [`rootsof1`](#val-rootsof1) via `lib/math/realinf` `SpecialBall / SpecialBallExt (rootsof1)`.

**Equivalents** PARI/GP [`rootsof1`](#val-rootsof1).

### <a name="val-sin"></a>`sin`

```sml
val sin : PariGen.ctx -> args -> PariGen.gen
```

`sin ctx args` invokes PARI/GP [`sin`](#val-sin) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sin)`.

**Equivalents** PARI/GP [`sin`](#val-sin).

### <a name="val-sinc"></a>`sinc`

```sml
val sinc : PariGen.ctx -> args -> PariGen.gen
```

`sinc ctx args` invokes PARI/GP [`sinc`](#val-sinc) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sinc)`.

**Equivalents** PARI/GP [`sinc`](#val-sinc).

### <a name="val-sinh"></a>`sinh`

```sml
val sinh : PariGen.ctx -> args -> PariGen.gen
```

`sinh ctx args` invokes PARI/GP [`sinh`](#val-sinh) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sinh)`.

**Equivalents** PARI/GP [`sinh`](#val-sinh).

### <a name="val-sqr"></a>`sqr`

```sml
val sqr : PariGen.ctx -> args -> PariGen.gen
```

`sqr ctx args` invokes PARI/GP [`sqr`](#val-sqr) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sqr)`.

**Equivalents** PARI/GP [`sqr`](#val-sqr).

### <a name="val-sqrt"></a>`sqrt`

```sml
val sqrt : PariGen.ctx -> args -> PariGen.gen
```

`sqrt ctx args` invokes PARI/GP [`sqrt`](#val-sqrt) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sqrt)`.

**Equivalents** PARI/GP [`sqrt`](#val-sqrt).

### <a name="val-sqrtn"></a>`sqrtn`

```sml
val sqrtn : PariGen.ctx -> args -> PariGen.gen
```

`sqrtn ctx args` invokes PARI/GP [`sqrtn`](#val-sqrtn) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (sqrtn)`.

**Equivalents** PARI/GP [`sqrtn`](#val-sqrtn).

### <a name="val-tan"></a>`tan`

```sml
val tan : PariGen.ctx -> args -> PariGen.gen
```

`tan ctx args` invokes PARI/GP [`tan`](#val-tan) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (tan)`.

**Equivalents** PARI/GP [`tan`](#val-tan).

### <a name="val-tanh"></a>`tanh`

```sml
val tanh : PariGen.ctx -> args -> PariGen.gen
```

`tanh ctx args` invokes PARI/GP [`tanh`](#val-tanh) via `lib/math/realinf` `RealElem / ComplexElem / ComplexBall (tanh)`.

**Equivalents** PARI/GP [`tanh`](#val-tanh).

### <a name="val-teichmuller"></a>`teichmuller`

```sml
val teichmuller : PariGen.ctx -> args -> PariGen.gen
```

`teichmuller ctx args` invokes PARI/GP [`teichmuller`](#val-teichmuller) via `lib/math/padic` [`Padic.teichmuller`](../../../math/padic/sig/PADIC.md#val-teichmuller).

**Equivalents** PARI/GP [`teichmuller`](#val-teichmuller).

### <a name="val-theta"></a>`theta`

```sml
val theta : PariGen.ctx -> args -> PariGen.gen
```

`theta ctx args` invokes PARI/GP [`theta`](#val-theta) via `lib/math/realinf` `SpecialBall / SpecialBallExt (theta)`.

**Equivalents** PARI/GP [`theta`](#val-theta).

### <a name="val-thetanull"></a>`thetanull`

```sml
val thetanull : PariGen.ctx -> args -> PariGen.gen
```

`thetanull ctx args` invokes PARI/GP [`thetanull`](#val-thetanull) via `lib/math/realinf` `SpecialBall / SpecialBallExt (thetanull)`.

**Equivalents** PARI/GP [`thetanull`](#val-thetanull).

### <a name="val-thetanullk"></a>`thetanullk`

```sml
val thetanullk : PariGen.ctx -> args -> PariGen.gen
```

`thetanullk ctx args` invokes PARI/GP [`thetanullk`](#val-thetanullk) via `lib/math/realinf` `SpecialBall / SpecialBallExt (thetanullk)`.

**Equivalents** PARI/GP [`thetanullk`](#val-thetanullk).

### <a name="val-weber"></a>`weber`

```sml
val weber : PariGen.ctx -> args -> PariGen.gen
```

`weber ctx args` invokes PARI/GP [`weber`](#val-weber) via `lib/math/realinf` `SpecialBall / SpecialBallExt (weber)`.

**Equivalents** PARI/GP [`weber`](#val-weber).

### <a name="val-zeta"></a>`zeta`

```sml
val zeta : PariGen.ctx -> args -> PariGen.gen
```

`zeta ctx args` invokes PARI/GP [`zeta`](#val-zeta) via `lib/math/realinf` `SpecialBall / SpecialBallExt (zeta)`.

**Equivalents** PARI/GP [`zeta`](#val-zeta).

### <a name="val-zetahurwitz"></a>`zetahurwitz`

```sml
val zetahurwitz : PariGen.ctx -> args -> PariGen.gen
```

`zetahurwitz ctx args` invokes PARI/GP [`zetahurwitz`](#val-zetahurwitz) via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetahurwitz)`.

**Equivalents** PARI/GP [`zetahurwitz`](#val-zetahurwitz).

### <a name="val-zetamult"></a>`zetamult`

```sml
val zetamult : PariGen.ctx -> args -> PariGen.gen
```

`zetamult ctx args` invokes PARI/GP [`zetamult`](#val-zetamult) via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamult)`.

**Equivalents** PARI/GP [`zetamult`](#val-zetamult).

### <a name="val-zetamultall"></a>`zetamultall`

```sml
val zetamultall : PariGen.ctx -> args -> PariGen.gen
```

`zetamultall ctx args` invokes PARI/GP [`zetamultall`](#val-zetamultall) via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamultall)`.

**Equivalents** PARI/GP [`zetamultall`](#val-zetamultall).

### <a name="val-zetamultconvert"></a>`zetamultconvert`

```sml
val zetamultconvert : PariGen.ctx -> args -> PariGen.gen
```

`zetamultconvert ctx args` invokes PARI/GP [`zetamultconvert`](#val-zetamultconvert) via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamultconvert)`.

**Equivalents** PARI/GP [`zetamultconvert`](#val-zetamultconvert).

### <a name="val-zetamultdual"></a>`zetamultdual`

```sml
val zetamultdual : PariGen.ctx -> args -> PariGen.gen
```

`zetamultdual ctx args` invokes PARI/GP [`zetamultdual`](#val-zetamultdual) via `lib/math/realinf` `SpecialBall / SpecialBallExt (zetamultdual)`.

**Equivalents** PARI/GP [`zetamultdual`](#val-zetamultdual).

## Znstar (27 functions)

### <a name="val-charconj"></a>`charconj`

```sml
val charconj : PariGen.ctx -> args -> PariGen.gen
```

`charconj ctx args` invokes PARI/GP [`charconj`](#val-charconj) via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charconj)`.

**Equivalents** PARI/GP [`charconj`](#val-charconj).

### <a name="val-chardiv"></a>`chardiv`

```sml
val chardiv : PariGen.ctx -> args -> PariGen.gen
```

`chardiv ctx args` invokes PARI/GP [`chardiv`](#val-chardiv) via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (chardiv)`.

**Equivalents** PARI/GP [`chardiv`](#val-chardiv).

### <a name="val-chareval"></a>`chareval`

```sml
val chareval : PariGen.ctx -> args -> PariGen.gen
```

`chareval ctx args` invokes PARI/GP [`chareval`](#val-chareval) via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (chareval)`.

**Equivalents** PARI/GP [`chareval`](#val-chareval).

### <a name="val-chargalois"></a>`chargalois`

```sml
val chargalois : PariGen.ctx -> args -> PariGen.gen
```

`chargalois ctx args` invokes PARI/GP [`chargalois`](#val-chargalois) via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (chargalois)`.

**Equivalents** PARI/GP [`chargalois`](#val-chargalois).

### <a name="val-charker"></a>`charker`

```sml
val charker : PariGen.ctx -> args -> PariGen.gen
```

`charker ctx args` invokes PARI/GP [`charker`](#val-charker) via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charker)`.

**Equivalents** PARI/GP [`charker`](#val-charker).

### <a name="val-charmul"></a>`charmul`

```sml
val charmul : PariGen.ctx -> args -> PariGen.gen
```

`charmul ctx args` invokes PARI/GP [`charmul`](#val-charmul) via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charmul)`.

**Equivalents** PARI/GP [`charmul`](#val-charmul).

### <a name="val-charorder"></a>`charorder`

```sml
val charorder : PariGen.ctx -> args -> PariGen.gen
```

`charorder ctx args` invokes PARI/GP [`charorder`](#val-charorder) via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charorder)`.

**Equivalents** PARI/GP [`charorder`](#val-charorder).

### <a name="val-charpow"></a>`charpow`

```sml
val charpow : PariGen.ctx -> args -> PariGen.gen
```

`charpow ctx args` invokes PARI/GP [`charpow`](#val-charpow) via `lib/math/algebra + lib/math/nt` `AbelianGroup / ZnStar (charpow)`.

**Equivalents** PARI/GP [`charpow`](#val-charpow).

### <a name="val-kronecker"></a>`kronecker`

```sml
val kronecker : PariGen.ctx -> args -> PariGen.gen
```

`kronecker ctx args` invokes PARI/GP [`kronecker`](#val-kronecker) via `lib/math/nt` [`ArithFn.kronecker`](../../../math/nt/sig/ARITH_FN.md#val-kronecker).

**Equivalents** PARI/GP [`kronecker`](#val-kronecker).

### <a name="val-znchar"></a>`znchar`

```sml
val znchar : PariGen.ctx -> args -> PariGen.gen
```

`znchar ctx args` invokes PARI/GP [`znchar`](#val-znchar) via `lib/math/nt` `ZnStar (znchar)`.

**Equivalents** PARI/GP [`znchar`](#val-znchar).

### <a name="val-zncharconductor"></a>`zncharconductor`

```sml
val zncharconductor : PariGen.ctx -> args -> PariGen.gen
```

`zncharconductor ctx args` invokes PARI/GP [`zncharconductor`](#val-zncharconductor) via `lib/math/nt` `ZnStar (zncharconductor)`.

**Equivalents** PARI/GP [`zncharconductor`](#val-zncharconductor).

### <a name="val-znchardecompose"></a>`znchardecompose`

```sml
val znchardecompose : PariGen.ctx -> args -> PariGen.gen
```

`znchardecompose ctx args` invokes PARI/GP [`znchardecompose`](#val-znchardecompose) via `lib/math/nt` `ZnStar (znchardecompose)`.

**Equivalents** PARI/GP [`znchardecompose`](#val-znchardecompose).

### <a name="val-znchargauss"></a>`znchargauss`

```sml
val znchargauss : PariGen.ctx -> args -> PariGen.gen
```

`znchargauss ctx args` invokes PARI/GP [`znchargauss`](#val-znchargauss) via `lib/math/nt` `ZnStar (znchargauss)`.

**Equivalents** PARI/GP [`znchargauss`](#val-znchargauss).

### <a name="val-zncharinduce"></a>`zncharinduce`

```sml
val zncharinduce : PariGen.ctx -> args -> PariGen.gen
```

`zncharinduce ctx args` invokes PARI/GP [`zncharinduce`](#val-zncharinduce) via `lib/math/nt` `ZnStar (zncharinduce)`.

**Equivalents** PARI/GP [`zncharinduce`](#val-zncharinduce).

### <a name="val-zncharisodd"></a>`zncharisodd`

```sml
val zncharisodd : PariGen.ctx -> args -> PariGen.gen
```

`zncharisodd ctx args` invokes PARI/GP [`zncharisodd`](#val-zncharisodd) via `lib/math/nt` `ZnStar (zncharisodd)`.

**Equivalents** PARI/GP [`zncharisodd`](#val-zncharisodd).

### <a name="val-znchartokronecker"></a>`znchartokronecker`

```sml
val znchartokronecker : PariGen.ctx -> args -> PariGen.gen
```

`znchartokronecker ctx args` invokes PARI/GP [`znchartokronecker`](#val-znchartokronecker) via `lib/math/nt` `ZnStar (znchartokronecker)`.

**Equivalents** PARI/GP [`znchartokronecker`](#val-znchartokronecker).

### <a name="val-znchartoprimitive"></a>`znchartoprimitive`

```sml
val znchartoprimitive : PariGen.ctx -> args -> PariGen.gen
```

`znchartoprimitive ctx args` invokes PARI/GP [`znchartoprimitive`](#val-znchartoprimitive) via `lib/math/nt` `ZnStar (znchartoprimitive)`.

**Equivalents** PARI/GP [`znchartoprimitive`](#val-znchartoprimitive).

### <a name="val-znconreychar"></a>`znconreychar`

```sml
val znconreychar : PariGen.ctx -> args -> PariGen.gen
```

`znconreychar ctx args` invokes PARI/GP [`znconreychar`](#val-znconreychar) via `lib/math/nt` `ZnStar (znconreychar)`.

**Equivalents** PARI/GP [`znconreychar`](#val-znconreychar).

### <a name="val-znconreyconductor"></a>`znconreyconductor`

```sml
val znconreyconductor : PariGen.ctx -> args -> PariGen.gen
```

`znconreyconductor ctx args` invokes PARI/GP [`znconreyconductor`](#val-znconreyconductor) via `lib/math/nt` `ZnStar (znconreyconductor)`.

**Equivalents** PARI/GP [`znconreyconductor`](#val-znconreyconductor).

### <a name="val-znconreyexp"></a>`znconreyexp`

```sml
val znconreyexp : PariGen.ctx -> args -> PariGen.gen
```

`znconreyexp ctx args` invokes PARI/GP [`znconreyexp`](#val-znconreyexp) via `lib/math/nt` `ZnStar (znconreyexp)`.

**Equivalents** PARI/GP [`znconreyexp`](#val-znconreyexp).

### <a name="val-znconreylog"></a>`znconreylog`

```sml
val znconreylog : PariGen.ctx -> args -> PariGen.gen
```

`znconreylog ctx args` invokes PARI/GP [`znconreylog`](#val-znconreylog) via `lib/math/nt` `ZnStar (znconreylog)`.

**Equivalents** PARI/GP [`znconreylog`](#val-znconreylog).

### <a name="val-zncoppersmith"></a>`zncoppersmith`

```sml
val zncoppersmith : PariGen.ctx -> args -> PariGen.gen
```

`zncoppersmith ctx args` invokes PARI/GP [`zncoppersmith`](#val-zncoppersmith) via `lib/math/nt` `ZnStar (zncoppersmith)`.

**Equivalents** PARI/GP [`zncoppersmith`](#val-zncoppersmith).

### <a name="val-znlog"></a>`znlog`

```sml
val znlog : PariGen.ctx -> args -> PariGen.gen
```

`znlog ctx args` invokes PARI/GP [`znlog`](#val-znlog) via `lib/math/nt` `ZnStar (znlog)`.

**Equivalents** PARI/GP [`znlog`](#val-znlog).

### <a name="val-znorder"></a>`znorder`

```sml
val znorder : PariGen.ctx -> args -> PariGen.gen
```

`znorder ctx args` invokes PARI/GP [`znorder`](#val-znorder) via `lib/math/nt` `ZnStar (znorder)`.

**Equivalents** PARI/GP [`znorder`](#val-znorder).

### <a name="val-znprimroot"></a>`znprimroot`

```sml
val znprimroot : PariGen.ctx -> args -> PariGen.gen
```

`znprimroot ctx args` invokes PARI/GP [`znprimroot`](#val-znprimroot) via `lib/math/nt` `ZnStar (znprimroot)`.

**Equivalents** PARI/GP [`znprimroot`](#val-znprimroot).

### <a name="val-znstar"></a>`znstar`

```sml
val znstar : PariGen.ctx -> args -> PariGen.gen
```

`znstar ctx args` invokes PARI/GP [`znstar`](#val-znstar) via `lib/math/nt` `ZnStar (znstar)`.

**Equivalents** PARI/GP [`znstar`](#val-znstar).

### <a name="val-znsubgroupgenerators"></a>`znsubgroupgenerators`

```sml
val znsubgroupgenerators : PariGen.ctx -> args -> PariGen.gen
```

`znsubgroupgenerators ctx args` invokes PARI/GP [`znsubgroupgenerators`](#val-znsubgroupgenerators) via `lib/math/nt` `ZnStar (znsubgroupgenerators)`.

**Equivalents** PARI/GP [`znsubgroupgenerators`](#val-znsubgroupgenerators).


---

<sub>Generated by runedoc from lib/compat/pari/pari\_part1.sml; do not edit.</sub>
