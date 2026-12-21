# signature PARI (part 2 of 4)

Parts: [1](PARI.md) &middot; **2** &middot; [3](PARI-p2.md) &middot; [4](PARI-p3.md)

### <a name="val-binomial"></a>`binomial`

```sml
val binomial : PariGen.ctx -> args -> PariGen.gen
```

`binomial ctx args` invokes PARI/GP [`binomial`](#val-binomial) via `lib/math/nt` `Comb (binomial)`.

**Equivalents** PARI/GP [`binomial`](#val-binomial).

### <a name="val-eulerfrac"></a>`eulerfrac`

```sml
val eulerfrac : PariGen.ctx -> args -> PariGen.gen
```

`eulerfrac ctx args` invokes PARI/GP [`eulerfrac`](#val-eulerfrac) via `lib/math/nt` `Comb (eulerfrac)`.

**Equivalents** PARI/GP [`eulerfrac`](#val-eulerfrac).

### <a name="val-eulerianpol"></a>`eulerianpol`

```sml
val eulerianpol : PariGen.ctx -> args -> PariGen.gen
```

`eulerianpol ctx args` invokes PARI/GP [`eulerianpol`](#val-eulerianpol) via `lib/math/poly` `SpecialPoly (eulerianpol)`.

**Equivalents** PARI/GP [`eulerianpol`](#val-eulerianpol).

### <a name="val-eulerpol"></a>`eulerpol`

```sml
val eulerpol : PariGen.ctx -> args -> PariGen.gen
```

`eulerpol ctx args` invokes PARI/GP [`eulerpol`](#val-eulerpol) via `lib/math/poly` `SpecialPoly (eulerpol)`.

**Equivalents** PARI/GP [`eulerpol`](#val-eulerpol).

### <a name="val-eulerreal"></a>`eulerreal`

```sml
val eulerreal : PariGen.ctx -> args -> PariGen.gen
```

`eulerreal ctx args` invokes PARI/GP [`eulerreal`](#val-eulerreal) via `lib/math/nt` `Comb (eulerreal)`.

**Equivalents** PARI/GP [`eulerreal`](#val-eulerreal).

### <a name="val-eulervec"></a>`eulervec`

```sml
val eulervec : PariGen.ctx -> args -> PariGen.gen
```

`eulervec ctx args` invokes PARI/GP [`eulervec`](#val-eulervec) via `lib/math/nt` `Comb (eulervec)`.

**Equivalents** PARI/GP [`eulervec`](#val-eulervec).

### <a name="val-fibonacci"></a>`fibonacci`

```sml
val fibonacci : PariGen.ctx -> args -> PariGen.gen
```

`fibonacci ctx args` invokes PARI/GP [`fibonacci`](#val-fibonacci) via `lib/math/nt` `Comb (fibonacci)`.

**Equivalents** PARI/GP [`fibonacci`](#val-fibonacci).

### <a name="val-hammingweight"></a>`hammingweight`

```sml
val hammingweight : PariGen.ctx -> args -> PariGen.gen
```

`hammingweight ctx args` invokes PARI/GP [`hammingweight`](#val-hammingweight) via `lib/math/algebra` [`MathBits.hammingWeight`](../../../math/algebra/sig/MATH_BITS.md#val-hammingweight).

**Equivalents** PARI/GP [`hammingweight`](#val-hammingweight).

### <a name="val-harmonic"></a>`harmonic`

```sml
val harmonic : PariGen.ctx -> args -> PariGen.gen
```

`harmonic ctx args` invokes PARI/GP [`harmonic`](#val-harmonic) via `lib/math/nt` `Comb (harmonic)`.

**Equivalents** PARI/GP [`harmonic`](#val-harmonic).

### <a name="val-numbpart"></a>`numbpart`

```sml
val numbpart : PariGen.ctx -> args -> PariGen.gen
```

`numbpart ctx args` invokes PARI/GP [`numbpart`](#val-numbpart) via `lib/math/nt` `Comb (numbpart)`.

**Equivalents** PARI/GP [`numbpart`](#val-numbpart).

### <a name="val-numtoperm"></a>`numtoperm`

```sml
val numtoperm : PariGen.ctx -> args -> PariGen.gen
```

`numtoperm ctx args` invokes PARI/GP [`numtoperm`](#val-numtoperm) via `lib/math/algebra` `Perm (numtoperm)`.

**Equivalents** PARI/GP [`numtoperm`](#val-numtoperm).

### <a name="val-partitions"></a>`partitions`

```sml
val partitions : PariGen.ctx -> args -> PariGen.gen
```

`partitions ctx args` invokes PARI/GP [`partitions`](#val-partitions) via `lib/math/nt` `Comb (partitions)`.

**Equivalents** PARI/GP [`partitions`](#val-partitions).

### <a name="val-permcycles"></a>`permcycles`

```sml
val permcycles : PariGen.ctx -> args -> PariGen.gen
```

`permcycles ctx args` invokes PARI/GP [`permcycles`](#val-permcycles) via `lib/math/algebra` `Perm (permcycles)`.

**Equivalents** PARI/GP [`permcycles`](#val-permcycles).

### <a name="val-permorder"></a>`permorder`

```sml
val permorder : PariGen.ctx -> args -> PariGen.gen
```

`permorder ctx args` invokes PARI/GP [`permorder`](#val-permorder) via `lib/math/algebra` `Perm (permorder)`.

**Equivalents** PARI/GP [`permorder`](#val-permorder).

### <a name="val-permsign"></a>`permsign`

```sml
val permsign : PariGen.ctx -> args -> PariGen.gen
```

`permsign ctx args` invokes PARI/GP [`permsign`](#val-permsign) via `lib/math/algebra` `Perm (permsign)`.

**Equivalents** PARI/GP [`permsign`](#val-permsign).

### <a name="val-permtonum"></a>`permtonum`

```sml
val permtonum : PariGen.ctx -> args -> PariGen.gen
```

`permtonum ctx args` invokes PARI/GP [`permtonum`](#val-permtonum) via `lib/math/algebra` `Perm (permtonum)`.

**Equivalents** PARI/GP [`permtonum`](#val-permtonum).

### <a name="val-stirling"></a>`stirling`

```sml
val stirling : PariGen.ctx -> args -> PariGen.gen
```

`stirling ctx args` invokes PARI/GP [`stirling`](#val-stirling) via `lib/math/nt` `Comb (stirling)`.

**Equivalents** PARI/GP [`stirling`](#val-stirling).

## Conversions (63 functions)

### <a name="val-col"></a>`Col`

```sml
val Col : PariGen.ctx -> args -> PariGen.gen
```

`Col ctx args` invokes PARI/GP [`Col`](#val-col) via `lib/compat/pari` `PariGen container/conversion (Col)`.

**Equivalents** PARI/GP [`Col`](#val-col).

### <a name="val-colrev"></a>`Colrev`

```sml
val Colrev : PariGen.ctx -> args -> PariGen.gen
```

`Colrev ctx args` invokes PARI/GP [`Colrev`](#val-colrev) via `lib/compat/pari` `PariGen container/conversion (Colrev)`.

**Equivalents** PARI/GP [`Colrev`](#val-colrev).

### <a name="val-list"></a>`List`

```sml
val List : PariGen.ctx -> args -> PariGen.gen
```

`List ctx args` invokes PARI/GP [`List`](#val-list) via `lib/compat/pari` `PariGen container/conversion (List)`.

**Equivalents** PARI/GP [`List`](#val-list).

### <a name="val-map"></a>`Map`

```sml
val Map : PariGen.ctx -> args -> PariGen.gen
```

`Map ctx args` invokes PARI/GP [`Map`](#val-map) via `lib/compat/pari` `PariGen container/conversion (Map)`.

**Equivalents** PARI/GP [`Map`](#val-map).

### <a name="val-mat"></a>`Mat`

```sml
val Mat : PariGen.ctx -> args -> PariGen.gen
```

`Mat ctx args` invokes PARI/GP [`Mat`](#val-mat) via `lib/compat/pari` `PariGen container/conversion (Mat)`.

**Equivalents** PARI/GP [`Mat`](#val-mat).

### <a name="val-mod"></a>`Mod`

```sml
val Mod : PariGen.ctx -> args -> PariGen.gen
```

`Mod ctx args` invokes PARI/GP [`Mod`](#val-mod) via `lib/math/algebra` `Zn (Mod)`.

**Equivalents** PARI/GP [`Mod`](#val-mod).

### <a name="val-pol"></a>`Pol`

```sml
val Pol : PariGen.ctx -> args -> PariGen.gen
```

`Pol ctx args` invokes PARI/GP [`Pol`](#val-pol) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (Pol)`.

**Equivalents** PARI/GP [`Pol`](#val-pol).

### <a name="val-polrev"></a>`Polrev`

```sml
val Polrev : PariGen.ctx -> args -> PariGen.gen
```

`Polrev ctx args` invokes PARI/GP [`Polrev`](#val-polrev) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (Polrev)`.

**Equivalents** PARI/GP [`Polrev`](#val-polrev).

### <a name="val-qfb"></a>`Qfb`

```sml
val Qfb : PariGen.ctx -> args -> PariGen.gen
```

`Qfb ctx args` invokes PARI/GP [`Qfb`](#val-qfb) via `lib/math/nt` [`Qfb.make`](../../../math/nt/sig/QFB.md#val-make).

**Equivalents** PARI/GP [`Qfb`](#val-qfb).

### <a name="val-ser"></a>`Ser`

```sml
val Ser : PariGen.ctx -> args -> PariGen.gen
```

`Ser ctx args` invokes PARI/GP [`Ser`](#val-ser) via `lib/math/poly` `PowerSeries (Ser)`.

**Equivalents** PARI/GP [`Ser`](#val-ser).

### <a name="val-set"></a>`Set`

```sml
val Set : PariGen.ctx -> args -> PariGen.gen
```

`Set ctx args` invokes PARI/GP [`Set`](#val-set) via `lib/compat/pari` `PariGen container/conversion (Set)`.

**Equivalents** PARI/GP [`Set`](#val-set).

### <a name="val-str"></a>`Str`

```sml
val Str : PariGen.ctx -> args -> PariGen.gen
```

`Str ctx args` invokes PARI/GP [`Str`](#val-str) via `lib/compat/pari` `PariGen container/conversion (Str)`.

**Equivalents** PARI/GP [`Str`](#val-str).

### <a name="val-vec"></a>`Vec`

```sml
val Vec : PariGen.ctx -> args -> PariGen.gen
```

`Vec ctx args` invokes PARI/GP [`Vec`](#val-vec) via `lib/compat/pari` `PariGen container/conversion (Vec)`.

**Equivalents** PARI/GP [`Vec`](#val-vec).

### <a name="val-vecrev"></a>`Vecrev`

```sml
val Vecrev : PariGen.ctx -> args -> PariGen.gen
```

`Vecrev ctx args` invokes PARI/GP [`Vecrev`](#val-vecrev) via `lib/compat/pari` `PariGen container/conversion (Vecrev)`.

**Equivalents** PARI/GP [`Vecrev`](#val-vecrev).

### <a name="val-vecsmall"></a>`Vecsmall`

```sml
val Vecsmall : PariGen.ctx -> args -> PariGen.gen
```

`Vecsmall ctx args` invokes PARI/GP [`Vecsmall`](#val-vecsmall) via `lib/compat/pari` `PariGen container/conversion (Vecsmall)`.

**Equivalents** PARI/GP [`Vecsmall`](#val-vecsmall).

### <a name="val-binary"></a>`binary`

```sml
val binary : PariGen.ctx -> args -> PariGen.gen
```

`binary ctx args` invokes PARI/GP [`binary`](#val-binary) via `lib/math/algebra` `MathBits (binary)`.

**Equivalents** PARI/GP [`binary`](#val-binary).

### <a name="val-bitand"></a>`bitand`

```sml
val bitand : PariGen.ctx -> args -> PariGen.gen
```

`bitand ctx args` invokes PARI/GP [`bitand`](#val-bitand) via `lib/math/algebra` `MathBits (bitand)`.

**Equivalents** PARI/GP [`bitand`](#val-bitand).

### <a name="val-bitclear"></a>`bitclear`

```sml
val bitclear : PariGen.ctx -> args -> PariGen.gen
```

`bitclear ctx args` invokes PARI/GP [`bitclear`](#val-bitclear) via `lib/math/algebra` `MathBits (bitclear)`.

**Equivalents** PARI/GP [`bitclear`](#val-bitclear).

### <a name="val-bitflip"></a>`bitflip`

```sml
val bitflip : PariGen.ctx -> args -> PariGen.gen
```

`bitflip ctx args` invokes PARI/GP [`bitflip`](#val-bitflip) via `lib/math/algebra` `MathBits (bitflip)`.

**Equivalents** PARI/GP [`bitflip`](#val-bitflip).

### <a name="val-bitneg"></a>`bitneg`

```sml
val bitneg : PariGen.ctx -> args -> PariGen.gen
```

`bitneg ctx args` invokes PARI/GP [`bitneg`](#val-bitneg) via `lib/math/algebra` `MathBits (bitneg)`.

**Equivalents** PARI/GP [`bitneg`](#val-bitneg).

### <a name="val-bitnegimply"></a>`bitnegimply`

```sml
val bitnegimply : PariGen.ctx -> args -> PariGen.gen
```

`bitnegimply ctx args` invokes PARI/GP [`bitnegimply`](#val-bitnegimply) via `lib/math/algebra` `MathBits (bitnegimply)`.

**Equivalents** PARI/GP [`bitnegimply`](#val-bitnegimply).

### <a name="val-bitor"></a>`bitor`

```sml
val bitor : PariGen.ctx -> args -> PariGen.gen
```

`bitor ctx args` invokes PARI/GP [`bitor`](#val-bitor) via `lib/math/algebra` `MathBits (bitor)`.

**Equivalents** PARI/GP [`bitor`](#val-bitor).

### <a name="val-bitprecision"></a>`bitprecision`

```sml
val bitprecision : PariGen.ctx -> args -> PariGen.gen
```

`bitprecision ctx args` invokes PARI/GP [`bitprecision`](#val-bitprecision) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (bitprecision)`.

**Equivalents** PARI/GP [`bitprecision`](#val-bitprecision).

### <a name="val-bitset"></a>`bitset`

```sml
val bitset : PariGen.ctx -> args -> PariGen.gen
```

`bitset ctx args` invokes PARI/GP [`bitset`](#val-bitset) via `lib/math/algebra` `MathBits (bitset)`.

**Equivalents** PARI/GP [`bitset`](#val-bitset).

### <a name="val-bittest"></a>`bittest`

```sml
val bittest : PariGen.ctx -> args -> PariGen.gen
```

`bittest ctx args` invokes PARI/GP [`bittest`](#val-bittest) via `lib/math/algebra` `MathBits (bittest)`.

**Equivalents** PARI/GP [`bittest`](#val-bittest).

### <a name="val-bitxor"></a>`bitxor`

```sml
val bitxor : PariGen.ctx -> args -> PariGen.gen
```

`bitxor ctx args` invokes PARI/GP [`bitxor`](#val-bitxor) via `lib/math/algebra` `MathBits (bitxor)`.

**Equivalents** PARI/GP [`bitxor`](#val-bitxor).

### <a name="val-ceil"></a>`ceil`

```sml
val ceil : PariGen.ctx -> args -> PariGen.gen
```

`ceil ctx args` invokes PARI/GP [`ceil`](#val-ceil) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (ceil)`.

**Equivalents** PARI/GP [`ceil`](#val-ceil).

### <a name="val-centerlift"></a>`centerlift`

```sml
val centerlift : PariGen.ctx -> args -> PariGen.gen
```

`centerlift ctx args` invokes PARI/GP [`centerlift`](#val-centerlift) via `lib/math/algebra` `Zn (centerlift)`.

**Equivalents** PARI/GP [`centerlift`](#val-centerlift).

### <a name="val-characteristic"></a>`characteristic`

```sml
val characteristic : PariGen.ctx -> args -> PariGen.gen
```

`characteristic ctx args` invokes PARI/GP [`characteristic`](#val-characteristic) via `lib/math/algebra` `Zn (characteristic)`.

**Equivalents** PARI/GP [`characteristic`](#val-characteristic).

### <a name="val-component"></a>`component`

```sml
val component : PariGen.ctx -> args -> PariGen.gen
```

`component ctx args` invokes PARI/GP [`component`](#val-component) via `lib/compat/pari` `PariGen container/conversion (component)`.

**Equivalents** PARI/GP [`component`](#val-component).

### <a name="val-conj"></a>`conj`

```sml
val conj : PariGen.ctx -> args -> PariGen.gen
```

`conj ctx args` invokes PARI/GP [`conj`](#val-conj) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (conj)`.

**Equivalents** PARI/GP [`conj`](#val-conj).

### <a name="val-conjvec"></a>`conjvec`

```sml
val conjvec : PariGen.ctx -> args -> PariGen.gen
```

`conjvec ctx args` invokes PARI/GP [`conjvec`](#val-conjvec) via `lib/math/nf` [`Nf`](../../../math/nf/str/Nf.md) (`eltEmbed`).

**Equivalents** PARI/GP [`conjvec`](#val-conjvec).

### <a name="val-denominator"></a>`denominator`

```sml
val denominator : PariGen.ctx -> args -> PariGen.gen
```

`denominator ctx args` invokes PARI/GP [`denominator`](#val-denominator) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (denominator)`.

**Equivalents** PARI/GP [`denominator`](#val-denominator).

### <a name="val-digits"></a>`digits`

```sml
val digits : PariGen.ctx -> args -> PariGen.gen
```

`digits ctx args` invokes PARI/GP [`digits`](#val-digits) via `lib/math/algebra` `MathBits (digits)`.

**Equivalents** PARI/GP [`digits`](#val-digits).

### <a name="val-exponent"></a>`exponent`

```sml
val exponent : PariGen.ctx -> args -> PariGen.gen
```

`exponent ctx args` invokes PARI/GP [`exponent`](#val-exponent) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (exponent)`.

**Equivalents** PARI/GP [`exponent`](#val-exponent).

### <a name="val-floor"></a>`floor`

```sml
val floor : PariGen.ctx -> args -> PariGen.gen
```

`floor ctx args` invokes PARI/GP [`floor`](#val-floor) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (floor)`.

**Equivalents** PARI/GP [`floor`](#val-floor).

### <a name="val-frac"></a>`frac`

```sml
val frac : PariGen.ctx -> args -> PariGen.gen
```

`frac ctx args` invokes PARI/GP [`frac`](#val-frac) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (frac)`.

**Equivalents** PARI/GP [`frac`](#val-frac).

### <a name="val-fromdigits"></a>`fromdigits`

```sml
val fromdigits : PariGen.ctx -> args -> PariGen.gen
```

`fromdigits ctx args` invokes PARI/GP [`fromdigits`](#val-fromdigits) via `lib/math/algebra` `MathBits (fromdigits)`.

**Equivalents** PARI/GP [`fromdigits`](#val-fromdigits).

### <a name="val-imag"></a>`imag`

```sml
val imag : PariGen.ctx -> args -> PariGen.gen
```

`imag ctx args` invokes PARI/GP [`imag`](#val-imag) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (imag)`.

**Equivalents** PARI/GP [`imag`](#val-imag).

### <a name="val-length"></a>`length`

```sml
val length : PariGen.ctx -> args -> PariGen.gen
```

`length ctx args` invokes PARI/GP [`length`](#val-length) via `lib/compat/pari` `PariGen container/conversion (length)`.

**Equivalents** PARI/GP [`length`](#val-length).

### <a name="val-lift"></a>`lift`

```sml
val lift : PariGen.ctx -> args -> PariGen.gen
```

`lift ctx args` invokes PARI/GP [`lift`](#val-lift) via `lib/math/algebra` `Zn (lift)`.

**Equivalents** PARI/GP [`lift`](#val-lift).

### <a name="val-liftall"></a>`liftall`

```sml
val liftall : PariGen.ctx -> args -> PariGen.gen
```

`liftall ctx args` invokes PARI/GP [`liftall`](#val-liftall) via `lib/compat/pari` `PariGen container/conversion (liftall)`.

**Equivalents** PARI/GP [`liftall`](#val-liftall).

### <a name="val-liftint"></a>`liftint`

```sml
val liftint : PariGen.ctx -> args -> PariGen.gen
```

`liftint ctx args` invokes PARI/GP [`liftint`](#val-liftint) via `lib/math/algebra` `Zn (liftint)`.

**Equivalents** PARI/GP [`liftint`](#val-liftint).

### <a name="val-liftpol"></a>`liftpol`

```sml
val liftpol : PariGen.ctx -> args -> PariGen.gen
```

`liftpol ctx args` invokes PARI/GP [`liftpol`](#val-liftpol) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (liftpol)`.

**Equivalents** PARI/GP [`liftpol`](#val-liftpol).

### <a name="val-norm"></a>`norm`

```sml
val norm : PariGen.ctx -> args -> PariGen.gen
```

`norm ctx args` invokes PARI/GP [`norm`](#val-norm) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (norm)`.

**Equivalents** PARI/GP [`norm`](#val-norm).

### <a name="val-numerator"></a>`numerator`

```sml
val numerator : PariGen.ctx -> args -> PariGen.gen
```

`numerator ctx args` invokes PARI/GP [`numerator`](#val-numerator) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (numerator)`.

**Equivalents** PARI/GP [`numerator`](#val-numerator).

### <a name="val-oo"></a>`oo`

```sml
val oo : PariGen.ctx -> args -> PariGen.gen
```

`oo ctx args` invokes PARI/GP [`oo`](#val-oo) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (oo)`.

**Equivalents** PARI/GP [`oo`](#val-oo).

### <a name="val-padicprec"></a>`padicprec`

```sml
val padicprec : PariGen.ctx -> args -> PariGen.gen
```

`padicprec ctx args` invokes PARI/GP [`padicprec`](#val-padicprec) via `lib/math/padic` [`Padic.relPrec`](../../../math/padic/sig/PADIC.md#val-relprec).

**Equivalents** PARI/GP [`padicprec`](#val-padicprec).

### <a name="val-precision"></a>`precision`

```sml
val precision : PariGen.ctx -> args -> PariGen.gen
```

`precision ctx args` invokes PARI/GP [`precision`](#val-precision) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (precision)`.

**Equivalents** PARI/GP [`precision`](#val-precision).

### <a name="val-random"></a>`random`

```sml
val random : PariGen.ctx -> args -> PariGen.gen
```

`random ctx args` invokes PARI/GP [`random`](#val-random) via `lib/compat/pari` `PariGen container/conversion (random)`.

**Equivalents** PARI/GP [`random`](#val-random).

### <a name="val-real"></a>`real`

```sml
val real : PariGen.ctx -> args -> PariGen.gen
```

`real ctx args` invokes PARI/GP [`real`](#val-real) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (real)`.

**Equivalents** PARI/GP [`real`](#val-real).

### <a name="val-round"></a>`round`

```sml
val round : PariGen.ctx -> args -> PariGen.gen
```

`round ctx args` invokes PARI/GP [`round`](#val-round) via `lib/math/realinf` `RealBall / ComplexBall / BigFloat (round)`.

**Equivalents** PARI/GP [`round`](#val-round).

### <a name="val-serchop"></a>`serchop`

```sml
val serchop : PariGen.ctx -> args -> PariGen.gen
```

`serchop ctx args` invokes PARI/GP [`serchop`](#val-serchop) via `lib/math/poly` `PowerSeries (serchop)`.

**Equivalents** PARI/GP [`serchop`](#val-serchop).

### <a name="val-serprec"></a>`serprec`

```sml
val serprec : PariGen.ctx -> args -> PariGen.gen
```

`serprec ctx args` invokes PARI/GP [`serprec`](#val-serprec) via `lib/math/poly` `PowerSeries (serprec)`.

**Equivalents** PARI/GP [`serprec`](#val-serprec).

### <a name="val-simplify"></a>`simplify`

```sml
val simplify : PariGen.ctx -> args -> PariGen.gen
```

`simplify ctx args` invokes PARI/GP [`simplify`](#val-simplify) via `lib/compat/pari` `PariGen container/conversion (simplify)`.

**Equivalents** PARI/GP [`simplify`](#val-simplify).

### <a name="val-sizebyte"></a>`sizebyte`

```sml
val sizebyte : PariGen.ctx -> args -> PariGen.gen
```

`sizebyte ctx args` invokes PARI/GP [`sizebyte`](#val-sizebyte) via `lib/compat/pari` `PariGen container/conversion (sizebyte)`.

**Equivalents** PARI/GP [`sizebyte`](#val-sizebyte).

### <a name="val-sizedigit"></a>`sizedigit`

```sml
val sizedigit : PariGen.ctx -> args -> PariGen.gen
```

`sizedigit ctx args` invokes PARI/GP [`sizedigit`](#val-sizedigit) via `lib/compat/pari` `PariGen container/conversion (sizedigit)`.

**Equivalents** PARI/GP [`sizedigit`](#val-sizedigit).

### <a name="val-truncate"></a>`truncate`

```sml
val truncate : PariGen.ctx -> args -> PariGen.gen
```

`truncate ctx args` invokes PARI/GP [`truncate`](#val-truncate) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (truncate)`.

**Equivalents** PARI/GP [`truncate`](#val-truncate).

### <a name="val-valuation"></a>`valuation`

```sml
val valuation : PariGen.ctx -> args -> PariGen.gen
```

`valuation ctx args` invokes PARI/GP [`valuation`](#val-valuation) via `lib/math/algebra` `MathBits (valuation)`.

**Equivalents** PARI/GP [`valuation`](#val-valuation).

### <a name="val-varhigher"></a>`varhigher`

```sml
val varhigher : PariGen.ctx -> args -> PariGen.gen
```

`varhigher ctx args` invokes PARI/GP [`varhigher`](#val-varhigher) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (varhigher)`.

**Equivalents** PARI/GP [`varhigher`](#val-varhigher).

### <a name="val-variable"></a>`variable`

```sml
val variable : PariGen.ctx -> args -> PariGen.gen
```

`variable ctx args` invokes PARI/GP [`variable`](#val-variable) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (variable)`.

**Equivalents** PARI/GP [`variable`](#val-variable).

### <a name="val-variables"></a>`variables`

```sml
val variables : PariGen.ctx -> args -> PariGen.gen
```

`variables ctx args` invokes PARI/GP [`variables`](#val-variables) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (variables)`.

**Equivalents** PARI/GP [`variables`](#val-variables).

### <a name="val-varlower"></a>`varlower`

```sml
val varlower : PariGen.ctx -> args -> PariGen.gen
```

`varlower ctx args` invokes PARI/GP [`varlower`](#val-varlower) via `lib/math/poly` `IntPoly / RatPoly / PolyCtx (varlower)`.

**Equivalents** PARI/GP [`varlower`](#val-varlower).

## Elliptic curves (95 functions)

### <a name="val-ell2cover"></a>`ell2cover`

```sml
val ell2cover : PariGen.ctx -> args -> PariGen.gen
```

`ell2cover ctx args` invokes PARI/GP [`ell2cover`](#val-ell2cover) via `lib/math/curve` `Ell (ell2cover)`.

**Equivalents** PARI/GP [`ell2cover`](#val-ell2cover).

### <a name="val-elll1"></a>`ellL1`

```sml
val ellL1 : PariGen.ctx -> args -> PariGen.gen
```

`ellL1 ctx args` invokes PARI/GP [`ellL1`](#val-elll1) via `lib/math/curve` `Ell (ellL1)`.

**Equivalents** PARI/GP [`ellL1`](#val-elll1).

### <a name="val-elladd"></a>`elladd`

```sml
val elladd : PariGen.ctx -> args -> PariGen.gen
```

`elladd ctx args` invokes PARI/GP [`elladd`](#val-elladd) via `lib/math/curve` `Ell (elladd)`.

**Equivalents** PARI/GP [`elladd`](#val-elladd).

### <a name="val-ellak"></a>`ellak`

```sml
val ellak : PariGen.ctx -> args -> PariGen.gen
```

`ellak ctx args` invokes PARI/GP [`ellak`](#val-ellak) via `lib/math/curve` `Ell (ellak)`.

**Equivalents** PARI/GP [`ellak`](#val-ellak).

### <a name="val-ellan"></a>`ellan`

```sml
val ellan : PariGen.ctx -> args -> PariGen.gen
```

`ellan ctx args` invokes PARI/GP [`ellan`](#val-ellan) via `lib/math/curve` `Ell (ellan)`.

**Equivalents** PARI/GP [`ellan`](#val-ellan).

### <a name="val-ellanalyticrank"></a>`ellanalyticrank`

```sml
val ellanalyticrank : PariGen.ctx -> args -> PariGen.gen
```

`ellanalyticrank ctx args` invokes PARI/GP [`ellanalyticrank`](#val-ellanalyticrank) via `lib/math/curve` `Ell (ellanalyticrank)`.

**Equivalents** PARI/GP [`ellanalyticrank`](#val-ellanalyticrank).

### <a name="val-ellap"></a>`ellap`

```sml
val ellap : PariGen.ctx -> args -> PariGen.gen
```

`ellap ctx args` invokes PARI/GP [`ellap`](#val-ellap) via `lib/math/curve` `Ell (ellap)`.

**Equivalents** PARI/GP [`ellap`](#val-ellap).

### <a name="val-ellbil"></a>`ellbil`

```sml
val ellbil : PariGen.ctx -> args -> PariGen.gen
```

`ellbil ctx args` invokes PARI/GP [`ellbil`](#val-ellbil) via `lib/math/curve` `Ell (ellbil)`.

**Equivalents** PARI/GP [`ellbil`](#val-ellbil).

### <a name="val-ellbsd"></a>`ellbsd`

```sml
val ellbsd : PariGen.ctx -> args -> PariGen.gen
```

`ellbsd ctx args` invokes PARI/GP [`ellbsd`](#val-ellbsd) via `lib/math/curve` `Ell (ellbsd)`.

**Equivalents** PARI/GP [`ellbsd`](#val-ellbsd).

### <a name="val-ellcard"></a>`ellcard`

```sml
val ellcard : PariGen.ctx -> args -> PariGen.gen
```

`ellcard ctx args` invokes PARI/GP [`ellcard`](#val-ellcard) via `lib/math/curve` `Ell (ellcard)`.

**Equivalents** PARI/GP [`ellcard`](#val-ellcard).

### <a name="val-ellchangecompose"></a>`ellchangecompose`

```sml
val ellchangecompose : PariGen.ctx -> args -> PariGen.gen
```

`ellchangecompose ctx args` invokes PARI/GP [`ellchangecompose`](#val-ellchangecompose) via `lib/math/curve` `Ell (ellchangecompose)`.

**Equivalents** PARI/GP [`ellchangecompose`](#val-ellchangecompose).

### <a name="val-ellchangecurve"></a>`ellchangecurve`

```sml
val ellchangecurve : PariGen.ctx -> args -> PariGen.gen
```

`ellchangecurve ctx args` invokes PARI/GP [`ellchangecurve`](#val-ellchangecurve) via `lib/math/curve` `Ell (ellchangecurve)`.

**Equivalents** PARI/GP [`ellchangecurve`](#val-ellchangecurve).

### <a name="val-ellchangeinvert"></a>`ellchangeinvert`

```sml
val ellchangeinvert : PariGen.ctx -> args -> PariGen.gen
```

`ellchangeinvert ctx args` invokes PARI/GP [`ellchangeinvert`](#val-ellchangeinvert) via `lib/math/curve` `Ell (ellchangeinvert)`.

**Equivalents** PARI/GP [`ellchangeinvert`](#val-ellchangeinvert).

### <a name="val-ellchangepoint"></a>`ellchangepoint`

```sml
val ellchangepoint : PariGen.ctx -> args -> PariGen.gen
```

`ellchangepoint ctx args` invokes PARI/GP [`ellchangepoint`](#val-ellchangepoint) via `lib/math/curve` `Ell (ellchangepoint)`.

**Equivalents** PARI/GP [`ellchangepoint`](#val-ellchangepoint).

### <a name="val-ellchangepointinv"></a>`ellchangepointinv`

```sml
val ellchangepointinv : PariGen.ctx -> args -> PariGen.gen
```

`ellchangepointinv ctx args` invokes PARI/GP [`ellchangepointinv`](#val-ellchangepointinv) via `lib/math/curve` `Ell (ellchangepointinv)`.

**Equivalents** PARI/GP [`ellchangepointinv`](#val-ellchangepointinv).

### <a name="val-ellcharpoly"></a>`ellcharpoly`

```sml
val ellcharpoly : PariGen.ctx -> args -> PariGen.gen
```

`ellcharpoly ctx args` invokes PARI/GP [`ellcharpoly`](#val-ellcharpoly) via `lib/math/curve` `Ell (ellcharpoly)`.

**Equivalents** PARI/GP [`ellcharpoly`](#val-ellcharpoly).

### <a name="val-ellconvertname"></a>`ellconvertname`

```sml
val ellconvertname : PariGen.ctx -> args -> PariGen.gen
```

`ellconvertname ctx args` invokes PARI/GP [`ellconvertname`](#val-ellconvertname) via `lib/math/curve` `EllDb (ellconvertname)`.

**Equivalents** PARI/GP [`ellconvertname`](#val-ellconvertname).

### <a name="val-elldivpol"></a>`elldivpol`

```sml
val elldivpol : PariGen.ctx -> args -> PariGen.gen
```

`elldivpol ctx args` invokes PARI/GP [`elldivpol`](#val-elldivpol) via `lib/math/curve` `Ell (elldivpol)`.

**Equivalents** PARI/GP [`elldivpol`](#val-elldivpol).

### <a name="val-elleisnum"></a>`elleisnum`

```sml
val elleisnum : PariGen.ctx -> args -> PariGen.gen
```

`elleisnum ctx args` invokes PARI/GP [`elleisnum`](#val-elleisnum) via `lib/math/curve` `Ell (elleisnum)`.

**Equivalents** PARI/GP [`elleisnum`](#val-elleisnum).

### <a name="val-elleta"></a>`elleta`

```sml
val elleta : PariGen.ctx -> args -> PariGen.gen
```

`elleta ctx args` invokes PARI/GP [`elleta`](#val-elleta) via `lib/math/curve` `Ell (elleta)`.

**Equivalents** PARI/GP [`elleta`](#val-elleta).

### <a name="val-ellformaldifferential"></a>`ellformaldifferential`

```sml
val ellformaldifferential : PariGen.ctx -> args -> PariGen.gen
```

`ellformaldifferential ctx args` invokes PARI/GP [`ellformaldifferential`](#val-ellformaldifferential) via `lib/math/curve` `Ell (ellformaldifferential)`.

**Equivalents** PARI/GP [`ellformaldifferential`](#val-ellformaldifferential).

### <a name="val-ellformalexp"></a>`ellformalexp`

```sml
val ellformalexp : PariGen.ctx -> args -> PariGen.gen
```

`ellformalexp ctx args` invokes PARI/GP [`ellformalexp`](#val-ellformalexp) via `lib/math/curve` `Ell (ellformalexp)`.

**Equivalents** PARI/GP [`ellformalexp`](#val-ellformalexp).

### <a name="val-ellformallog"></a>`ellformallog`

```sml
val ellformallog : PariGen.ctx -> args -> PariGen.gen
```

`ellformallog ctx args` invokes PARI/GP [`ellformallog`](#val-ellformallog) via `lib/math/curve` `Ell (ellformallog)`.

**Equivalents** PARI/GP [`ellformallog`](#val-ellformallog).

### <a name="val-ellformalpoint"></a>`ellformalpoint`

```sml
val ellformalpoint : PariGen.ctx -> args -> PariGen.gen
```

`ellformalpoint ctx args` invokes PARI/GP [`ellformalpoint`](#val-ellformalpoint) via `lib/math/curve` `Ell (ellformalpoint)`.

**Equivalents** PARI/GP [`ellformalpoint`](#val-ellformalpoint).

### <a name="val-ellformalw"></a>`ellformalw`

```sml
val ellformalw : PariGen.ctx -> args -> PariGen.gen
```

`ellformalw ctx args` invokes PARI/GP [`ellformalw`](#val-ellformalw) via `lib/math/curve` `Ell (ellformalw)`.

**Equivalents** PARI/GP [`ellformalw`](#val-ellformalw).

### <a name="val-ellfromeqn"></a>`ellfromeqn`

```sml
val ellfromeqn : PariGen.ctx -> args -> PariGen.gen
```

`ellfromeqn ctx args` invokes PARI/GP [`ellfromeqn`](#val-ellfromeqn) via `lib/math/curve` `Ell (ellfromeqn)`.

**Equivalents** PARI/GP [`ellfromeqn`](#val-ellfromeqn).

### <a name="val-ellfromj"></a>`ellfromj`

```sml
val ellfromj : PariGen.ctx -> args -> PariGen.gen
```

`ellfromj ctx args` invokes PARI/GP [`ellfromj`](#val-ellfromj) via `lib/math/curve` `Ell (ellfromj)`.

**Equivalents** PARI/GP [`ellfromj`](#val-ellfromj).

### <a name="val-ellgenerators"></a>`ellgenerators`

```sml
val ellgenerators : PariGen.ctx -> args -> PariGen.gen
```

`ellgenerators ctx args` invokes PARI/GP [`ellgenerators`](#val-ellgenerators) via `lib/math/curve` `Ell (ellgenerators)`.

**Equivalents** PARI/GP [`ellgenerators`](#val-ellgenerators).

### <a name="val-ellglobalred"></a>`ellglobalred`

```sml
val ellglobalred : PariGen.ctx -> args -> PariGen.gen
```

`ellglobalred ctx args` invokes PARI/GP [`ellglobalred`](#val-ellglobalred) via `lib/math/curve` `Ell (ellglobalred)`.

**Equivalents** PARI/GP [`ellglobalred`](#val-ellglobalred).

### <a name="val-ellgroup"></a>`ellgroup`

```sml
val ellgroup : PariGen.ctx -> args -> PariGen.gen
```

`ellgroup ctx args` invokes PARI/GP [`ellgroup`](#val-ellgroup) via `lib/math/curve` `Ell (ellgroup)`.

**Equivalents** PARI/GP [`ellgroup`](#val-ellgroup).

### <a name="val-ellheegner"></a>`ellheegner`

```sml
val ellheegner : PariGen.ctx -> args -> PariGen.gen
```

`ellheegner ctx args` invokes PARI/GP [`ellheegner`](#val-ellheegner) via `lib/math/curve` `Ell (ellheegner)`.

**Equivalents** PARI/GP [`ellheegner`](#val-ellheegner).

### <a name="val-ellheegnertwist"></a>`ellheegnertwist`

```sml
val ellheegnertwist : PariGen.ctx -> args -> PariGen.gen
```

`ellheegnertwist ctx args` invokes PARI/GP [`ellheegnertwist`](#val-ellheegnertwist) via `lib/math/curve` `Ell (ellheegnertwist)`.

**Equivalents** PARI/GP [`ellheegnertwist`](#val-ellheegnertwist).

### <a name="val-ellheight"></a>`ellheight`

```sml
val ellheight : PariGen.ctx -> args -> PariGen.gen
```

`ellheight ctx args` invokes PARI/GP [`ellheight`](#val-ellheight) via `lib/math/curve` `Ell (ellheight)`.

**Equivalents** PARI/GP [`ellheight`](#val-ellheight).

### <a name="val-ellheightmatrix"></a>`ellheightmatrix`

```sml
val ellheightmatrix : PariGen.ctx -> args -> PariGen.gen
```

`ellheightmatrix ctx args` invokes PARI/GP [`ellheightmatrix`](#val-ellheightmatrix) via `lib/math/curve` `Ell (ellheightmatrix)`.

**Equivalents** PARI/GP [`ellheightmatrix`](#val-ellheightmatrix).

### <a name="val-ellidentify"></a>`ellidentify`

```sml
val ellidentify : PariGen.ctx -> args -> PariGen.gen
```

`ellidentify ctx args` invokes PARI/GP [`ellidentify`](#val-ellidentify) via `lib/math/curve` `EllDb (ellidentify)`.

**Equivalents** PARI/GP [`ellidentify`](#val-ellidentify).

### <a name="val-ellinit"></a>`ellinit`

```sml
val ellinit : PariGen.ctx -> args -> PariGen.gen
```

`ellinit ctx args` invokes PARI/GP [`ellinit`](#val-ellinit) via `lib/math/curve` `Ell (ellinit)`.

**Equivalents** PARI/GP [`ellinit`](#val-ellinit).

### <a name="val-ellintegralmodel"></a>`ellintegralmodel`

```sml
val ellintegralmodel : PariGen.ctx -> args -> PariGen.gen
```

`ellintegralmodel ctx args` invokes PARI/GP [`ellintegralmodel`](#val-ellintegralmodel) via `lib/math/curve` `Ell (ellintegralmodel)`.

**Equivalents** PARI/GP [`ellintegralmodel`](#val-ellintegralmodel).

### <a name="val-elliscm"></a>`elliscm`

```sml
val elliscm : PariGen.ctx -> args -> PariGen.gen
```

`elliscm ctx args` invokes PARI/GP [`elliscm`](#val-elliscm) via `lib/math/curve` `Ell (elliscm)`.

**Equivalents** PARI/GP [`elliscm`](#val-elliscm).

### <a name="val-ellisdivisible"></a>`ellisdivisible`

```sml
val ellisdivisible : PariGen.ctx -> args -> PariGen.gen
```

`ellisdivisible ctx args` invokes PARI/GP [`ellisdivisible`](#val-ellisdivisible) via `lib/math/curve` `Ell (ellisdivisible)`.

**Equivalents** PARI/GP [`ellisdivisible`](#val-ellisdivisible).

### <a name="val-ellisisom"></a>`ellisisom`

```sml
val ellisisom : PariGen.ctx -> args -> PariGen.gen
```

`ellisisom ctx args` invokes PARI/GP [`ellisisom`](#val-ellisisom) via `lib/math/curve` `Ell (ellisisom)`.

**Equivalents** PARI/GP [`ellisisom`](#val-ellisisom).

### <a name="val-ellisogeny"></a>`ellisogeny`

```sml
val ellisogeny : PariGen.ctx -> args -> PariGen.gen
```

`ellisogeny ctx args` invokes PARI/GP [`ellisogeny`](#val-ellisogeny) via `lib/math/curve` `Ell (ellisogeny)`.

**Equivalents** PARI/GP [`ellisogeny`](#val-ellisogeny).

### <a name="val-ellisogenyapply"></a>`ellisogenyapply`

```sml
val ellisogenyapply : PariGen.ctx -> args -> PariGen.gen
```

`ellisogenyapply ctx args` invokes PARI/GP [`ellisogenyapply`](#val-ellisogenyapply) via `lib/math/curve` `Ell (ellisogenyapply)`.

**Equivalents** PARI/GP [`ellisogenyapply`](#val-ellisogenyapply).

### <a name="val-ellisomat"></a>`ellisomat`

```sml
val ellisomat : PariGen.ctx -> args -> PariGen.gen
```

`ellisomat ctx args` invokes PARI/GP [`ellisomat`](#val-ellisomat) via `lib/math/curve` `Ell (ellisomat)`.

**Equivalents** PARI/GP [`ellisomat`](#val-ellisomat).

### <a name="val-ellisoncurve"></a>`ellisoncurve`

```sml
val ellisoncurve : PariGen.ctx -> args -> PariGen.gen
```

`ellisoncurve ctx args` invokes PARI/GP [`ellisoncurve`](#val-ellisoncurve) via `lib/math/curve` `Ell (ellisoncurve)`.

**Equivalents** PARI/GP [`ellisoncurve`](#val-ellisoncurve).

### <a name="val-ellisotree"></a>`ellisotree`

```sml
val ellisotree : PariGen.ctx -> args -> PariGen.gen
```

`ellisotree ctx args` invokes PARI/GP [`ellisotree`](#val-ellisotree) via `lib/math/curve` `Ell (ellisotree)`.

**Equivalents** PARI/GP [`ellisotree`](#val-ellisotree).

### <a name="val-ellissupersingular"></a>`ellissupersingular`

```sml
val ellissupersingular : PariGen.ctx -> args -> PariGen.gen
```

`ellissupersingular ctx args` invokes PARI/GP [`ellissupersingular`](#val-ellissupersingular) via `lib/math/curve` `Ell (ellissupersingular)`.

**Equivalents** PARI/GP [`ellissupersingular`](#val-ellissupersingular).

### <a name="val-ellj"></a>`ellj`

```sml
val ellj : PariGen.ctx -> args -> PariGen.gen
```

`ellj ctx args` invokes PARI/GP [`ellj`](#val-ellj) via `lib/math/curve` `Ell (ellj)`.

**Equivalents** PARI/GP [`ellj`](#val-ellj).

### <a name="val-elllocalred"></a>`elllocalred`

```sml
val elllocalred : PariGen.ctx -> args -> PariGen.gen
```

`elllocalred ctx args` invokes PARI/GP [`elllocalred`](#val-elllocalred) via `lib/math/curve` `Ell (elllocalred)`.

**Equivalents** PARI/GP [`elllocalred`](#val-elllocalred).

### <a name="val-elllog"></a>`elllog`

```sml
val elllog : PariGen.ctx -> args -> PariGen.gen
```

`elllog ctx args` invokes PARI/GP [`elllog`](#val-elllog) via `lib/math/curve` `Ell (elllog)`.

**Equivalents** PARI/GP [`elllog`](#val-elllog).

### <a name="val-elllseries"></a>`elllseries`

```sml
val elllseries : PariGen.ctx -> args -> PariGen.gen
```

`elllseries ctx args` invokes PARI/GP [`elllseries`](#val-elllseries) via `lib/math/curve` `Ell (elllseries)`.

**Equivalents** PARI/GP [`elllseries`](#val-elllseries).

### <a name="val-ellmaninconstant"></a>`ellmaninconstant`

```sml
val ellmaninconstant : PariGen.ctx -> args -> PariGen.gen
```

`ellmaninconstant ctx args` invokes PARI/GP [`ellmaninconstant`](#val-ellmaninconstant) via `lib/math/curve` `Ell (ellmaninconstant)`.

**Equivalents** PARI/GP [`ellmaninconstant`](#val-ellmaninconstant).

### <a name="val-ellminimaldisc"></a>`ellminimaldisc`

```sml
val ellminimaldisc : PariGen.ctx -> args -> PariGen.gen
```

`ellminimaldisc ctx args` invokes PARI/GP [`ellminimaldisc`](#val-ellminimaldisc) via `lib/math/curve` `Ell (ellminimaldisc)`.

**Equivalents** PARI/GP [`ellminimaldisc`](#val-ellminimaldisc).

### <a name="val-ellminimalmodel"></a>`ellminimalmodel`

```sml
val ellminimalmodel : PariGen.ctx -> args -> PariGen.gen
```

`ellminimalmodel ctx args` invokes PARI/GP [`ellminimalmodel`](#val-ellminimalmodel) via `lib/math/curve` `Ell (ellminimalmodel)`.

**Equivalents** PARI/GP [`ellminimalmodel`](#val-ellminimalmodel).

### <a name="val-ellminimaltwist"></a>`ellminimaltwist`

```sml
val ellminimaltwist : PariGen.ctx -> args -> PariGen.gen
```

`ellminimaltwist ctx args` invokes PARI/GP [`ellminimaltwist`](#val-ellminimaltwist) via `lib/math/curve` `Ell (ellminimaltwist)`.

**Equivalents** PARI/GP [`ellminimaltwist`](#val-ellminimaltwist).

### <a name="val-ellmoddegree"></a>`ellmoddegree`

```sml
val ellmoddegree : PariGen.ctx -> args -> PariGen.gen
```

`ellmoddegree ctx args` invokes PARI/GP [`ellmoddegree`](#val-ellmoddegree) via `lib/math/curve` `Ell (ellmoddegree)`.

**Equivalents** PARI/GP [`ellmoddegree`](#val-ellmoddegree).

### <a name="val-ellmodulareqn"></a>`ellmodulareqn`

```sml
val ellmodulareqn : PariGen.ctx -> args -> PariGen.gen
```

`ellmodulareqn ctx args` invokes PARI/GP [`ellmodulareqn`](#val-ellmodulareqn) via `lib/math/curve` `Ell (ellmodulareqn)`.

**Equivalents** PARI/GP [`ellmodulareqn`](#val-ellmodulareqn).

### <a name="val-ellmul"></a>`ellmul`

```sml
val ellmul : PariGen.ctx -> args -> PariGen.gen
```

`ellmul ctx args` invokes PARI/GP [`ellmul`](#val-ellmul) via `lib/math/curve` `Ell (ellmul)`.

**Equivalents** PARI/GP [`ellmul`](#val-ellmul).

### <a name="val-ellneg"></a>`ellneg`

```sml
val ellneg : PariGen.ctx -> args -> PariGen.gen
```

`ellneg ctx args` invokes PARI/GP [`ellneg`](#val-ellneg) via `lib/math/curve` `Ell (ellneg)`.

**Equivalents** PARI/GP [`ellneg`](#val-ellneg).

### <a name="val-ellnonsingularmultiple"></a>`ellnonsingularmultiple`

```sml
val ellnonsingularmultiple : PariGen.ctx -> args -> PariGen.gen
```

`ellnonsingularmultiple ctx args` invokes PARI/GP [`ellnonsingularmultiple`](#val-ellnonsingularmultiple) via `lib/math/curve` `Ell (ellnonsingularmultiple)`.

**Equivalents** PARI/GP [`ellnonsingularmultiple`](#val-ellnonsingularmultiple).

### <a name="val-ellorder"></a>`ellorder`

```sml
val ellorder : PariGen.ctx -> args -> PariGen.gen
```

`ellorder ctx args` invokes PARI/GP [`ellorder`](#val-ellorder) via `lib/math/curve` `Ell (ellorder)`.

**Equivalents** PARI/GP [`ellorder`](#val-ellorder).

### <a name="val-ellordinate"></a>`ellordinate`

```sml
val ellordinate : PariGen.ctx -> args -> PariGen.gen
```

`ellordinate ctx args` invokes PARI/GP [`ellordinate`](#val-ellordinate) via `lib/math/curve` `Ell (ellordinate)`.

**Equivalents** PARI/GP [`ellordinate`](#val-ellordinate).

### <a name="val-ellpadicl"></a>`ellpadicL`

```sml
val ellpadicL : PariGen.ctx -> args -> PariGen.gen
```

`ellpadicL ctx args` invokes PARI/GP [`ellpadicL`](#val-ellpadicl) via `lib/math/modform` `ModSym (ellpadicL)`.

**Equivalents** PARI/GP [`ellpadicL`](#val-ellpadicl).

### <a name="val-ellpadicbsd"></a>`ellpadicbsd`

```sml
val ellpadicbsd : PariGen.ctx -> args -> PariGen.gen
```

`ellpadicbsd ctx args` invokes PARI/GP [`ellpadicbsd`](#val-ellpadicbsd) via `lib/math/modform` `ModSym (ellpadicbsd)`.

**Equivalents** PARI/GP [`ellpadicbsd`](#val-ellpadicbsd).

### <a name="val-ellpadicfrobenius"></a>`ellpadicfrobenius`

```sml
val ellpadicfrobenius : PariGen.ctx -> args -> PariGen.gen
```

`ellpadicfrobenius ctx args` invokes PARI/GP [`ellpadicfrobenius`](#val-ellpadicfrobenius) via `lib/math/curve` `Ell (ellpadicfrobenius)`.

**Equivalents** PARI/GP [`ellpadicfrobenius`](#val-ellpadicfrobenius).

### <a name="val-ellpadicheight"></a>`ellpadicheight`

```sml
val ellpadicheight : PariGen.ctx -> args -> PariGen.gen
```

`ellpadicheight ctx args` invokes PARI/GP [`ellpadicheight`](#val-ellpadicheight) via `lib/math/curve` `Ell (ellpadicheight)`.

**Equivalents** PARI/GP [`ellpadicheight`](#val-ellpadicheight).

### <a name="val-ellpadicheightmatrix"></a>`ellpadicheightmatrix`

```sml
val ellpadicheightmatrix : PariGen.ctx -> args -> PariGen.gen
```

`ellpadicheightmatrix ctx args` invokes PARI/GP [`ellpadicheightmatrix`](#val-ellpadicheightmatrix) via `lib/math/curve` `Ell (ellpadicheightmatrix)`.

**Equivalents** PARI/GP [`ellpadicheightmatrix`](#val-ellpadicheightmatrix).

### <a name="val-ellpadiclambdamu"></a>`ellpadiclambdamu`

```sml
val ellpadiclambdamu : PariGen.ctx -> args -> PariGen.gen
```

`ellpadiclambdamu ctx args` invokes PARI/GP [`ellpadiclambdamu`](#val-ellpadiclambdamu) via `lib/math/modform` `ModSym (ellpadiclambdamu)`.

**Equivalents** PARI/GP [`ellpadiclambdamu`](#val-ellpadiclambdamu).

### <a name="val-ellpadiclog"></a>`ellpadiclog`

```sml
val ellpadiclog : PariGen.ctx -> args -> PariGen.gen
```

`ellpadiclog ctx args` invokes PARI/GP [`ellpadiclog`](#val-ellpadiclog) via `lib/math/curve` `Ell (ellpadiclog)`.

**Equivalents** PARI/GP [`ellpadiclog`](#val-ellpadiclog).

### <a name="val-ellpadicregulator"></a>`ellpadicregulator`

```sml
val ellpadicregulator : PariGen.ctx -> args -> PariGen.gen
```

`ellpadicregulator ctx args` invokes PARI/GP [`ellpadicregulator`](#val-ellpadicregulator) via `lib/math/curve` `Ell (ellpadicregulator)`.

**Equivalents** PARI/GP [`ellpadicregulator`](#val-ellpadicregulator).

### <a name="val-ellpadics2"></a>`ellpadics2`

```sml
val ellpadics2 : PariGen.ctx -> args -> PariGen.gen
```

`ellpadics2 ctx args` invokes PARI/GP [`ellpadics2`](#val-ellpadics2) via `lib/math/curve` `Ell (ellpadics2)`.

**Equivalents** PARI/GP [`ellpadics2`](#val-ellpadics2).

### <a name="val-ellperiods"></a>`ellperiods`

```sml
val ellperiods : PariGen.ctx -> args -> PariGen.gen
```

`ellperiods ctx args` invokes PARI/GP [`ellperiods`](#val-ellperiods) via `lib/math/curve` `Ell (ellperiods)`.

**Equivalents** PARI/GP [`ellperiods`](#val-ellperiods).

### <a name="val-ellpointtoz"></a>`ellpointtoz`

```sml
val ellpointtoz : PariGen.ctx -> args -> PariGen.gen
```

`ellpointtoz ctx args` invokes PARI/GP [`ellpointtoz`](#val-ellpointtoz) via `lib/math/curve` `Ell (ellpointtoz)`.

**Equivalents** PARI/GP [`ellpointtoz`](#val-ellpointtoz).

### <a name="val-ellpow"></a>`ellpow`

```sml
val ellpow : PariGen.ctx -> args -> PariGen.gen
```

`ellpow ctx args` invokes PARI/GP [`ellpow`](#val-ellpow) via `lib/math/curve` `Ell (ellpow)`.

**Equivalents** PARI/GP [`ellpow`](#val-ellpow).

### <a name="val-ellrank"></a>`ellrank`

```sml
val ellrank : PariGen.ctx -> args -> PariGen.gen
```

`ellrank ctx args` invokes PARI/GP [`ellrank`](#val-ellrank) via `lib/math/curve` `Ell (ellrank)`.

**Equivalents** PARI/GP [`ellrank`](#val-ellrank).

### <a name="val-ellrankinit"></a>`ellrankinit`

```sml
val ellrankinit : PariGen.ctx -> args -> PariGen.gen
```

`ellrankinit ctx args` invokes PARI/GP [`ellrankinit`](#val-ellrankinit) via `lib/math/curve` `Ell (ellrankinit)`.

**Equivalents** PARI/GP [`ellrankinit`](#val-ellrankinit).

### <a name="val-ellratpoints"></a>`ellratpoints`

```sml
val ellratpoints : PariGen.ctx -> args -> PariGen.gen
```

`ellratpoints ctx args` invokes PARI/GP [`ellratpoints`](#val-ellratpoints) via `lib/math/curve` `Ell (ellratpoints)`.

**Equivalents** PARI/GP [`ellratpoints`](#val-ellratpoints).

### <a name="val-ellrootno"></a>`ellrootno`

```sml
val ellrootno : PariGen.ctx -> args -> PariGen.gen
```

`ellrootno ctx args` invokes PARI/GP [`ellrootno`](#val-ellrootno) via `lib/math/curve` `Ell (ellrootno)`.

**Equivalents** PARI/GP [`ellrootno`](#val-ellrootno).

### <a name="val-ellsaturation"></a>`ellsaturation`

```sml
val ellsaturation : PariGen.ctx -> args -> PariGen.gen
```

`ellsaturation ctx args` invokes PARI/GP [`ellsaturation`](#val-ellsaturation) via `lib/math/curve` `Ell (ellsaturation)`.

**Equivalents** PARI/GP [`ellsaturation`](#val-ellsaturation).

### <a name="val-ellsea"></a>`ellsea`

```sml
val ellsea : PariGen.ctx -> args -> PariGen.gen
```

`ellsea ctx args` invokes PARI/GP [`ellsea`](#val-ellsea) via `lib/math/curve` `Ell (ellsea)`.

**Equivalents** PARI/GP [`ellsea`](#val-ellsea).

### <a name="val-ellsearch"></a>`ellsearch`

```sml
val ellsearch : PariGen.ctx -> args -> PariGen.gen
```

`ellsearch ctx args` invokes PARI/GP [`ellsearch`](#val-ellsearch) via `lib/math/curve` `EllDb (ellsearch)`.

**Equivalents** PARI/GP [`ellsearch`](#val-ellsearch).

### <a name="val-ellsigma"></a>`ellsigma`

```sml
val ellsigma : PariGen.ctx -> args -> PariGen.gen
```

`ellsigma ctx args` invokes PARI/GP [`ellsigma`](#val-ellsigma) via `lib/math/curve` `Ell (ellsigma)`.

**Equivalents** PARI/GP [`ellsigma`](#val-ellsigma).

### <a name="val-ellsub"></a>`ellsub`

```sml
val ellsub : PariGen.ctx -> args -> PariGen.gen
```

`ellsub ctx args` invokes PARI/GP [`ellsub`](#val-ellsub) via `lib/math/curve` `Ell (ellsub)`.

**Equivalents** PARI/GP [`ellsub`](#val-ellsub).

### <a name="val-ellsupersingularj"></a>`ellsupersingularj`

```sml
val ellsupersingularj : PariGen.ctx -> args -> PariGen.gen
```

`ellsupersingularj ctx args` invokes PARI/GP [`ellsupersingularj`](#val-ellsupersingularj) via `lib/math/curve` `Ell (ellsupersingularj)`.

**Equivalents** PARI/GP [`ellsupersingularj`](#val-ellsupersingularj).

### <a name="val-elltamagawa"></a>`elltamagawa`

```sml
val elltamagawa : PariGen.ctx -> args -> PariGen.gen
```

`elltamagawa ctx args` invokes PARI/GP [`elltamagawa`](#val-elltamagawa) via `lib/math/curve` `Ell (elltamagawa)`.

**Equivalents** PARI/GP [`elltamagawa`](#val-elltamagawa).

### <a name="val-elltaniyama"></a>`elltaniyama`

```sml
val elltaniyama : PariGen.ctx -> args -> PariGen.gen
```

`elltaniyama ctx args` invokes PARI/GP [`elltaniyama`](#val-elltaniyama) via `lib/math/curve` `Ell (elltaniyama)`.

**Equivalents** PARI/GP [`elltaniyama`](#val-elltaniyama).

### <a name="val-elltatepairing"></a>`elltatepairing`

```sml
val elltatepairing : PariGen.ctx -> args -> PariGen.gen
```

`elltatepairing ctx args` invokes PARI/GP [`elltatepairing`](#val-elltatepairing) via `lib/math/curve` `Ell (elltatepairing)`.

**Equivalents** PARI/GP [`elltatepairing`](#val-elltatepairing).

### <a name="val-elltors"></a>`elltors`

```sml
val elltors : PariGen.ctx -> args -> PariGen.gen
```

`elltors ctx args` invokes PARI/GP [`elltors`](#val-elltors) via `lib/math/curve` `Ell (elltors)`.

**Equivalents** PARI/GP [`elltors`](#val-elltors).

### <a name="val-elltrace"></a>`elltrace`

```sml
val elltrace : PariGen.ctx -> args -> PariGen.gen
```

`elltrace ctx args` invokes PARI/GP [`elltrace`](#val-elltrace) via `lib/math/curve` `Ell (elltrace)`.

**Equivalents** PARI/GP [`elltrace`](#val-elltrace).

### <a name="val-elltwist"></a>`elltwist`

```sml
val elltwist : PariGen.ctx -> args -> PariGen.gen
```

`elltwist ctx args` invokes PARI/GP [`elltwist`](#val-elltwist) via `lib/math/curve` `Ell (elltwist)`.

**Equivalents** PARI/GP [`elltwist`](#val-elltwist).

### <a name="val-ellweilcurve"></a>`ellweilcurve`

```sml
val ellweilcurve : PariGen.ctx -> args -> PariGen.gen
```

`ellweilcurve ctx args` invokes PARI/GP [`ellweilcurve`](#val-ellweilcurve) via `lib/math/modform` `ModSym (ellweilcurve)`.

**Equivalents** PARI/GP [`ellweilcurve`](#val-ellweilcurve).

### <a name="val-ellweilpairing"></a>`ellweilpairing`

```sml
val ellweilpairing : PariGen.ctx -> args -> PariGen.gen
```

`ellweilpairing ctx args` invokes PARI/GP [`ellweilpairing`](#val-ellweilpairing) via `lib/math/curve` `Ell (ellweilpairing)`.

**Equivalents** PARI/GP [`ellweilpairing`](#val-ellweilpairing).

### <a name="val-ellwp"></a>`ellwp`

```sml
val ellwp : PariGen.ctx -> args -> PariGen.gen
```

`ellwp ctx args` invokes PARI/GP [`ellwp`](#val-ellwp) via `lib/math/curve` `Ell (ellwp)`.

**Equivalents** PARI/GP [`ellwp`](#val-ellwp).

### <a name="val-ellxn"></a>`ellxn`

```sml
val ellxn : PariGen.ctx -> args -> PariGen.gen
```

`ellxn ctx args` invokes PARI/GP [`ellxn`](#val-ellxn) via `lib/math/curve` `Ell (ellxn)`.

**Equivalents** PARI/GP [`ellxn`](#val-ellxn).

### <a name="val-ellzeta"></a>`ellzeta`

```sml
val ellzeta : PariGen.ctx -> args -> PariGen.gen
```

`ellzeta ctx args` invokes PARI/GP [`ellzeta`](#val-ellzeta) via `lib/math/curve` `Ell (ellzeta)`.

**Equivalents** PARI/GP [`ellzeta`](#val-ellzeta).

### <a name="val-ellztopoint"></a>`ellztopoint`

```sml
val ellztopoint : PariGen.ctx -> args -> PariGen.gen
```

`ellztopoint ctx args` invokes PARI/GP [`ellztopoint`](#val-ellztopoint) via `lib/math/curve` `Ell (ellztopoint)`.

**Equivalents** PARI/GP [`ellztopoint`](#val-ellztopoint).

## Hyperelliptic curves (21 functions)

### <a name="val-genus2charpoly"></a>`genus2charpoly`

```sml
val genus2charpoly : PariGen.ctx -> args -> PariGen.gen
```

`genus2charpoly ctx args` invokes PARI/GP [`genus2charpoly`](#val-genus2charpoly) via `lib/math/curve` `Hyperell (genus2charpoly)`.

**Equivalents** PARI/GP [`genus2charpoly`](#val-genus2charpoly).

### <a name="val-genus2igusa"></a>`genus2igusa`

```sml
val genus2igusa : PariGen.ctx -> args -> PariGen.gen
```

`genus2igusa ctx args` invokes PARI/GP [`genus2igusa`](#val-genus2igusa) via `lib/math/curve` `Hyperell (genus2igusa)`.

**Equivalents** PARI/GP [`genus2igusa`](#val-genus2igusa).

### <a name="val-genus2red"></a>`genus2red`

```sml
val genus2red : PariGen.ctx -> args -> PariGen.gen
```

`genus2red ctx args` invokes PARI/GP [`genus2red`](#val-genus2red) via `lib/math/curve` `Hyperell (genus2red)`.

**Equivalents** PARI/GP [`genus2red`](#val-genus2red).

### <a name="val-hyperellauto"></a>`hyperellauto`

```sml
val hyperellauto : PariGen.ctx -> args -> PariGen.gen
```

`hyperellauto ctx args` invokes PARI/GP [`hyperellauto`](#val-hyperellauto) via `lib/math/curve` `Hyperell (hyperellauto)`.

**Equivalents** PARI/GP [`hyperellauto`](#val-hyperellauto).

### <a name="val-hyperellchangecompose"></a>`hyperellchangecompose`

```sml
val hyperellchangecompose : PariGen.ctx -> args -> PariGen.gen
```

`hyperellchangecompose ctx args` invokes PARI/GP [`hyperellchangecompose`](#val-hyperellchangecompose) via `lib/math/curve` `Hyperell (hyperellchangecompose)`.

**Equivalents** PARI/GP [`hyperellchangecompose`](#val-hyperellchangecompose).

### <a name="val-hyperellchangecurve"></a>`hyperellchangecurve`

```sml
val hyperellchangecurve : PariGen.ctx -> args -> PariGen.gen
```

`hyperellchangecurve ctx args` invokes PARI/GP [`hyperellchangecurve`](#val-hyperellchangecurve) via `lib/math/curve` `Hyperell (hyperellchangecurve)`.

**Equivalents** PARI/GP [`hyperellchangecurve`](#val-hyperellchangecurve).

### <a name="val-hyperellchangeinvert"></a>`hyperellchangeinvert`

```sml
val hyperellchangeinvert : PariGen.ctx -> args -> PariGen.gen
```

`hyperellchangeinvert ctx args` invokes PARI/GP [`hyperellchangeinvert`](#val-hyperellchangeinvert) via `lib/math/curve` `Hyperell (hyperellchangeinvert)`.

**Equivalents** PARI/GP [`hyperellchangeinvert`](#val-hyperellchangeinvert).

### <a name="val-hyperellchangepoint"></a>`hyperellchangepoint`

```sml
val hyperellchangepoint : PariGen.ctx -> args -> PariGen.gen
```

`hyperellchangepoint ctx args` invokes PARI/GP [`hyperellchangepoint`](#val-hyperellchangepoint) via `lib/math/curve` `Hyperell (hyperellchangepoint)`.

**Equivalents** PARI/GP [`hyperellchangepoint`](#val-hyperellchangepoint).

### <a name="val-hyperellchangepointinv"></a>`hyperellchangepointinv`

```sml
val hyperellchangepointinv : PariGen.ctx -> args -> PariGen.gen
```

`hyperellchangepointinv ctx args` invokes PARI/GP [`hyperellchangepointinv`](#val-hyperellchangepointinv) via `lib/math/curve` `Hyperell (hyperellchangepointinv)`.

**Equivalents** PARI/GP [`hyperellchangepointinv`](#val-hyperellchangepointinv).

### <a name="val-hyperellcharpoly"></a>`hyperellcharpoly`

```sml
val hyperellcharpoly : PariGen.ctx -> args -> PariGen.gen
```

`hyperellcharpoly ctx args` invokes PARI/GP [`hyperellcharpoly`](#val-hyperellcharpoly) via `lib/math/curve` `Hyperell (hyperellcharpoly)`.

**Equivalents** PARI/GP [`hyperellcharpoly`](#val-hyperellcharpoly).

### <a name="val-hyperelldisc"></a>`hyperelldisc`

```sml
val hyperelldisc : PariGen.ctx -> args -> PariGen.gen
```

`hyperelldisc ctx args` invokes PARI/GP [`hyperelldisc`](#val-hyperelldisc) via `lib/math/curve` `Hyperell (hyperelldisc)`.

**Equivalents** PARI/GP [`hyperelldisc`](#val-hyperelldisc).

### <a name="val-hyperellextremalmodels"></a>`hyperellextremalmodels`

```sml
val hyperellextremalmodels : PariGen.ctx -> args -> PariGen.gen
```

`hyperellextremalmodels ctx args` invokes PARI/GP [`hyperellextremalmodels`](#val-hyperellextremalmodels) via `lib/math/curve` `Hyperell (hyperellextremalmodels)`.

**Equivalents** PARI/GP [`hyperellextremalmodels`](#val-hyperellextremalmodels).

### <a name="val-hyperellisisom"></a>`hyperellisisom`

```sml
val hyperellisisom : PariGen.ctx -> args -> PariGen.gen
```

`hyperellisisom ctx args` invokes PARI/GP [`hyperellisisom`](#val-hyperellisisom) via `lib/math/curve` `Hyperell (hyperellisisom)`.

**Equivalents** PARI/GP [`hyperellisisom`](#val-hyperellisisom).

### <a name="val-hyperellisoncurve"></a>`hyperellisoncurve`

```sml
val hyperellisoncurve : PariGen.ctx -> args -> PariGen.gen
```

`hyperellisoncurve ctx args` invokes PARI/GP [`hyperellisoncurve`](#val-hyperellisoncurve) via `lib/math/curve` `Hyperell (hyperellisoncurve)`.

**Equivalents** PARI/GP [`hyperellisoncurve`](#val-hyperellisoncurve).

### <a name="val-hyperellminimaldisc"></a>`hyperellminimaldisc`

```sml
val hyperellminimaldisc : PariGen.ctx -> args -> PariGen.gen
```

`hyperellminimaldisc ctx args` invokes PARI/GP [`hyperellminimaldisc`](#val-hyperellminimaldisc) via `lib/math/curve` `Hyperell (hyperellminimaldisc)`.

**Equivalents** PARI/GP [`hyperellminimaldisc`](#val-hyperellminimaldisc).

### <a name="val-hyperellminimalmodel"></a>`hyperellminimalmodel`

```sml
val hyperellminimalmodel : PariGen.ctx -> args -> PariGen.gen
```

`hyperellminimalmodel ctx args` invokes PARI/GP [`hyperellminimalmodel`](#val-hyperellminimalmodel) via `lib/math/curve` `Hyperell (hyperellminimalmodel)`.

**Equivalents** PARI/GP [`hyperellminimalmodel`](#val-hyperellminimalmodel).

### <a name="val-hyperellordinate"></a>`hyperellordinate`

```sml
val hyperellordinate : PariGen.ctx -> args -> PariGen.gen
```

`hyperellordinate ctx args` invokes PARI/GP [`hyperellordinate`](#val-hyperellordinate) via `lib/math/curve` `Hyperell (hyperellordinate)`.

**Equivalents** PARI/GP [`hyperellordinate`](#val-hyperellordinate).

### <a name="val-hyperellpadicfrobenius"></a>`hyperellpadicfrobenius`

```sml
val hyperellpadicfrobenius : PariGen.ctx -> args -> PariGen.gen
```

`hyperellpadicfrobenius ctx args` invokes PARI/GP [`hyperellpadicfrobenius`](#val-hyperellpadicfrobenius) via `lib/math/curve` `Hyperell (hyperellpadicfrobenius)`.

**Equivalents** PARI/GP [`hyperellpadicfrobenius`](#val-hyperellpadicfrobenius).

### <a name="val-hyperellperiods"></a>`hyperellperiods`

```sml
val hyperellperiods : PariGen.ctx -> args -> PariGen.gen
```

`hyperellperiods ctx args` invokes PARI/GP [`hyperellperiods`](#val-hyperellperiods) via `lib/math/curve` `Hyperell (hyperellperiods)`.

**Equivalents** PARI/GP [`hyperellperiods`](#val-hyperellperiods).

### <a name="val-hyperellratpoints"></a>`hyperellratpoints`

```sml
val hyperellratpoints : PariGen.ctx -> args -> PariGen.gen
```

`hyperellratpoints ctx args` invokes PARI/GP [`hyperellratpoints`](#val-hyperellratpoints) via `lib/math/curve` `Hyperell (hyperellratpoints)`.

**Equivalents** PARI/GP [`hyperellratpoints`](#val-hyperellratpoints).

### <a name="val-hyperellred"></a>`hyperellred`

```sml
val hyperellred : PariGen.ctx -> args -> PariGen.gen
```

`hyperellred ctx args` invokes PARI/GP [`hyperellred`](#val-hyperellred) via `lib/math/curve` `Hyperell (hyperellred)`.

**Equivalents** PARI/GP [`hyperellred`](#val-hyperellred).

## Hypergeometric motives (12 functions)

### <a name="val-hgmalpha"></a>`hgmalpha`

```sml
val hgmalpha : PariGen.ctx -> args -> PariGen.gen
```

`hgmalpha ctx args` invokes PARI/GP [`hgmalpha`](#val-hgmalpha) via `lib/math/lfun` `Hgm (hgmalpha)`.

**Equivalents** PARI/GP [`hgmalpha`](#val-hgmalpha).

### <a name="val-hgmbydegree"></a>`hgmbydegree`

```sml
val hgmbydegree : PariGen.ctx -> args -> PariGen.gen
```

`hgmbydegree ctx args` invokes PARI/GP [`hgmbydegree`](#val-hgmbydegree) via `lib/math/lfun` `Hgm (hgmbydegree)`.

**Equivalents** PARI/GP [`hgmbydegree`](#val-hgmbydegree).

### <a name="val-hgmcoef"></a>`hgmcoef`

```sml
val hgmcoef : PariGen.ctx -> args -> PariGen.gen
```

`hgmcoef ctx args` invokes PARI/GP [`hgmcoef`](#val-hgmcoef) via `lib/math/lfun` `Hgm (hgmcoef)`.

**Equivalents** PARI/GP [`hgmcoef`](#val-hgmcoef).

### <a name="val-hgmcoefs"></a>`hgmcoefs`

```sml
val hgmcoefs : PariGen.ctx -> args -> PariGen.gen
```

`hgmcoefs ctx args` invokes PARI/GP [`hgmcoefs`](#val-hgmcoefs) via `lib/math/lfun` `Hgm (hgmcoefs)`.

**Equivalents** PARI/GP [`hgmcoefs`](#val-hgmcoefs).

### <a name="val-hgmcyclo"></a>`hgmcyclo`

```sml
val hgmcyclo : PariGen.ctx -> args -> PariGen.gen
```

`hgmcyclo ctx args` invokes PARI/GP [`hgmcyclo`](#val-hgmcyclo) via `lib/math/lfun` `Hgm (hgmcyclo)`.

**Equivalents** PARI/GP [`hgmcyclo`](#val-hgmcyclo).

### <a name="val-hgmeulerfactor"></a>`hgmeulerfactor`

```sml
val hgmeulerfactor : PariGen.ctx -> args -> PariGen.gen
```

`hgmeulerfactor ctx args` invokes PARI/GP [`hgmeulerfactor`](#val-hgmeulerfactor) via `lib/math/lfun` `Hgm (hgmeulerfactor)`.

**Equivalents** PARI/GP [`hgmeulerfactor`](#val-hgmeulerfactor).

### <a name="val-hgmgamma"></a>`hgmgamma`

```sml
val hgmgamma : PariGen.ctx -> args -> PariGen.gen
```

`hgmgamma ctx args` invokes PARI/GP [`hgmgamma`](#val-hgmgamma) via `lib/math/lfun` `Hgm (hgmgamma)`.

**Equivalents** PARI/GP [`hgmgamma`](#val-hgmgamma).

### <a name="val-hgminit"></a>`hgminit`

```sml
val hgminit : PariGen.ctx -> args -> PariGen.gen
```

`hgminit ctx args` invokes PARI/GP [`hgminit`](#val-hgminit) via `lib/math/lfun` `Hgm (hgminit)`.

**Equivalents** PARI/GP [`hgminit`](#val-hgminit).

### <a name="val-hgmissymmetrical"></a>`hgmissymmetrical`

```sml
val hgmissymmetrical : PariGen.ctx -> args -> PariGen.gen
```

`hgmissymmetrical ctx args` invokes PARI/GP [`hgmissymmetrical`](#val-hgmissymmetrical) via `lib/math/lfun` `Hgm (hgmissymmetrical)`.

**Equivalents** PARI/GP [`hgmissymmetrical`](#val-hgmissymmetrical).

### <a name="val-hgmparams"></a>`hgmparams`

```sml
val hgmparams : PariGen.ctx -> args -> PariGen.gen
```

`hgmparams ctx args` invokes PARI/GP [`hgmparams`](#val-hgmparams) via `lib/math/lfun` `Hgm (hgmparams)`.

**Equivalents** PARI/GP [`hgmparams`](#val-hgmparams).

### <a name="val-hgmtwist"></a>`hgmtwist`

```sml
val hgmtwist : PariGen.ctx -> args -> PariGen.gen
```

`hgmtwist ctx args` invokes PARI/GP [`hgmtwist`](#val-hgmtwist) via `lib/math/lfun` `Hgm (hgmtwist)`.

**Equivalents** PARI/GP [`hgmtwist`](#val-hgmtwist).

### <a name="val-lfunhgm"></a>`lfunhgm`

```sml
val lfunhgm : PariGen.ctx -> args -> PariGen.gen
```

`lfunhgm ctx args` invokes PARI/GP [`lfunhgm`](#val-lfunhgm) via `lib/math/lfun` `Hgm (lfunhgm)`.

**Equivalents** PARI/GP [`lfunhgm`](#val-lfunhgm).

## L functions (29 functions)

### <a name="val-lfun"></a>`lfun`

```sml
val lfun : PariGen.ctx -> args -> PariGen.gen
```

`lfun ctx args` invokes PARI/GP [`lfun`](#val-lfun) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfun)`.

**Equivalents** PARI/GP [`lfun`](#val-lfun).

### <a name="val-lfunan"></a>`lfunan`

```sml
val lfunan : PariGen.ctx -> args -> PariGen.gen
```

`lfunan ctx args` invokes PARI/GP [`lfunan`](#val-lfunan) via `lib/math/lfun` `LFun (lfunan)`.

**Equivalents** PARI/GP [`lfunan`](#val-lfunan).

### <a name="val-lfunartin"></a>`lfunartin`

```sml
val lfunartin : PariGen.ctx -> args -> PariGen.gen
```

`lfunartin ctx args` invokes PARI/GP [`lfunartin`](#val-lfunartin) via `lib/math/lfun` `LFun (lfunartin)`.

**Equivalents** PARI/GP [`lfunartin`](#val-lfunartin).

### <a name="val-lfuncheckfeq"></a>`lfuncheckfeq`

```sml
val lfuncheckfeq : PariGen.ctx -> args -> PariGen.gen
```

`lfuncheckfeq ctx args` invokes PARI/GP [`lfuncheckfeq`](#val-lfuncheckfeq) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncheckfeq)`.

**Equivalents** PARI/GP [`lfuncheckfeq`](#val-lfuncheckfeq).

### <a name="val-lfunconductor"></a>`lfunconductor`

```sml
val lfunconductor : PariGen.ctx -> args -> PariGen.gen
```

`lfunconductor ctx args` invokes PARI/GP [`lfunconductor`](#val-lfunconductor) via `lib/math/lfun` `LFun (lfunconductor)`.

**Equivalents** PARI/GP [`lfunconductor`](#val-lfunconductor).

### <a name="val-lfuncost"></a>`lfuncost`

```sml
val lfuncost : PariGen.ctx -> args -> PariGen.gen
```

`lfuncost ctx args` invokes PARI/GP [`lfuncost`](#val-lfuncost) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncost)`.

**Equivalents** PARI/GP [`lfuncost`](#val-lfuncost).

### <a name="val-lfuncreate"></a>`lfuncreate`

```sml
val lfuncreate : PariGen.ctx -> args -> PariGen.gen
```

`lfuncreate ctx args` invokes PARI/GP [`lfuncreate`](#val-lfuncreate) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuncreate)`.

**Equivalents** PARI/GP [`lfuncreate`](#val-lfuncreate).

### <a name="val-lfundiv"></a>`lfundiv`

```sml
val lfundiv : PariGen.ctx -> args -> PariGen.gen
```

`lfundiv ctx args` invokes PARI/GP [`lfundiv`](#val-lfundiv) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfundiv)`.

**Equivalents** PARI/GP [`lfundiv`](#val-lfundiv).

### <a name="val-lfundual"></a>`lfundual`

```sml
val lfundual : PariGen.ctx -> args -> PariGen.gen
```

`lfundual ctx args` invokes PARI/GP [`lfundual`](#val-lfundual) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfundual)`.

**Equivalents** PARI/GP [`lfundual`](#val-lfundual).

### <a name="val-lfunetaquo"></a>`lfunetaquo`

```sml
val lfunetaquo : PariGen.ctx -> args -> PariGen.gen
```

`lfunetaquo ctx args` invokes PARI/GP [`lfunetaquo`](#val-lfunetaquo) via `lib/math/lfun` `LFun (lfunetaquo)`.

**Equivalents** PARI/GP [`lfunetaquo`](#val-lfunetaquo).

### <a name="val-lfuneuler"></a>`lfuneuler`

```sml
val lfuneuler : PariGen.ctx -> args -> PariGen.gen
```

`lfuneuler ctx args` invokes PARI/GP [`lfuneuler`](#val-lfuneuler) via `lib/math/lfun` `LFun (lfuneuler)`.

**Equivalents** PARI/GP [`lfuneuler`](#val-lfuneuler).

### <a name="val-lfungenus2"></a>`lfungenus2`

```sml
val lfungenus2 : PariGen.ctx -> args -> PariGen.gen
```

`lfungenus2 ctx args` invokes PARI/GP [`lfungenus2`](#val-lfungenus2) via `lib/math/lfun` `LFun (lfungenus2)`.

**Equivalents** PARI/GP [`lfungenus2`](#val-lfungenus2).

### <a name="val-lfunhardy"></a>`lfunhardy`

```sml
val lfunhardy : PariGen.ctx -> args -> PariGen.gen
```

`lfunhardy ctx args` invokes PARI/GP [`lfunhardy`](#val-lfunhardy) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunhardy)`.

**Equivalents** PARI/GP [`lfunhardy`](#val-lfunhardy).

### <a name="val-lfuninit"></a>`lfuninit`

```sml
val lfuninit : PariGen.ctx -> args -> PariGen.gen
```

`lfuninit ctx args` invokes PARI/GP [`lfuninit`](#val-lfuninit) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuninit)`.

**Equivalents** PARI/GP [`lfuninit`](#val-lfuninit).

### <a name="val-lfunlambda"></a>`lfunlambda`

```sml
val lfunlambda : PariGen.ctx -> args -> PariGen.gen
```

`lfunlambda ctx args` invokes PARI/GP [`lfunlambda`](#val-lfunlambda) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunlambda)`.

**Equivalents** PARI/GP [`lfunlambda`](#val-lfunlambda).

### <a name="val-lfunlarge"></a>`lfunlarge`

```sml
val lfunlarge : PariGen.ctx -> args -> PariGen.gen
```

`lfunlarge ctx args` invokes PARI/GP `_parsumprimefun_worker` via `lib/math/lfun` `LFun (lfunlarge)`.

**Equivalents** PARI/GP `_parsumprimefun_worker`.

### <a name="val-lfunmfspec"></a>`lfunmfspec`

```sml
val lfunmfspec : PariGen.ctx -> args -> PariGen.gen
```

`lfunmfspec ctx args` invokes PARI/GP [`lfunmfspec`](#val-lfunmfspec) via `lib/math/lfun` `LFun (lfunmfspec)`.

**Equivalents** PARI/GP [`lfunmfspec`](#val-lfunmfspec).

### <a name="val-lfunmul"></a>`lfunmul`

```sml
val lfunmul : PariGen.ctx -> args -> PariGen.gen
```

`lfunmul ctx args` invokes PARI/GP [`lfunmul`](#val-lfunmul) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunmul)`.

**Equivalents** PARI/GP [`lfunmul`](#val-lfunmul).

### <a name="val-lfunorderzero"></a>`lfunorderzero`

```sml
val lfunorderzero : PariGen.ctx -> args -> PariGen.gen
```

`lfunorderzero ctx args` invokes PARI/GP [`lfunorderzero`](#val-lfunorderzero) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunorderzero)`.

**Equivalents** PARI/GP [`lfunorderzero`](#val-lfunorderzero).

### <a name="val-lfunparams"></a>`lfunparams`

```sml
val lfunparams : PariGen.ctx -> args -> PariGen.gen
```

`lfunparams ctx args` invokes PARI/GP [`lfunparams`](#val-lfunparams) via `lib/math/lfun` `LFun (lfunparams)`.

**Equivalents** PARI/GP [`lfunparams`](#val-lfunparams).

### <a name="val-lfunqf"></a>`lfunqf`

```sml
val lfunqf : PariGen.ctx -> args -> PariGen.gen
```

`lfunqf ctx args` invokes PARI/GP [`lfunqf`](#val-lfunqf) via `lib/math/lfun` `LFun (lfunqf)`.

**Equivalents** PARI/GP [`lfunqf`](#val-lfunqf).

### <a name="val-lfunrootres"></a>`lfunrootres`

```sml
val lfunrootres : PariGen.ctx -> args -> PariGen.gen
```

`lfunrootres ctx args` invokes PARI/GP [`lfunrootres`](#val-lfunrootres) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunrootres)`.

**Equivalents** PARI/GP [`lfunrootres`](#val-lfunrootres).

### <a name="val-lfunshift"></a>`lfunshift`

```sml
val lfunshift : PariGen.ctx -> args -> PariGen.gen
```

`lfunshift ctx args` invokes PARI/GP [`lfunshift`](#val-lfunshift) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunshift)`.

**Equivalents** PARI/GP [`lfunshift`](#val-lfunshift).

### <a name="val-lfunsympow"></a>`lfunsympow`

```sml
val lfunsympow : PariGen.ctx -> args -> PariGen.gen
```

`lfunsympow ctx args` invokes PARI/GP [`lfunsympow`](#val-lfunsympow) via `lib/math/lfun` `LFun (lfunsympow)`.

**Equivalents** PARI/GP [`lfunsympow`](#val-lfunsympow).

### <a name="val-lfuntheta"></a>`lfuntheta`

```sml
val lfuntheta : PariGen.ctx -> args -> PariGen.gen
```

`lfuntheta ctx args` invokes PARI/GP [`lfuntheta`](#val-lfuntheta) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfuntheta)`.

**Equivalents** PARI/GP [`lfuntheta`](#val-lfuntheta).

### <a name="val-lfunthetacost"></a>`lfunthetacost`

```sml
val lfunthetacost : PariGen.ctx -> args -> PariGen.gen
```

`lfunthetacost ctx args` invokes PARI/GP [`lfunthetacost`](#val-lfunthetacost) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunthetacost)`.

**Equivalents** PARI/GP [`lfunthetacost`](#val-lfunthetacost).

### <a name="val-lfunthetainit"></a>`lfunthetainit`

```sml
val lfunthetainit : PariGen.ctx -> args -> PariGen.gen
```

`lfunthetainit ctx args` invokes PARI/GP [`lfunthetainit`](#val-lfunthetainit) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunthetainit)`.

**Equivalents** PARI/GP [`lfunthetainit`](#val-lfunthetainit).

### <a name="val-lfuntwist"></a>`lfuntwist`

```sml
val lfuntwist : PariGen.ctx -> args -> PariGen.gen
```

`lfuntwist ctx args` invokes PARI/GP [`lfuntwist`](#val-lfuntwist) via `lib/math/lfun` `LFun (lfuntwist)`.

**Equivalents** PARI/GP [`lfuntwist`](#val-lfuntwist).

### <a name="val-lfunzeros"></a>`lfunzeros`

```sml
val lfunzeros : PariGen.ctx -> args -> PariGen.gen
```

`lfunzeros ctx args` invokes PARI/GP [`lfunzeros`](#val-lfunzeros) via `lib/math/realinf + lib/math/lfun` `LSeries / LFun (lfunzeros)`.

**Equivalents** PARI/GP [`lfunzeros`](#val-lfunzeros).

## Linear algebra (91 functions)

### <a name="val-algdep"></a>`algdep`

```sml
val algdep : PariGen.ctx -> args -> PariGen.gen
```

`algdep ctx args` invokes PARI/GP [`algdep`](#val-algdep) via `lib/math/linalg` `Lattice (algdep)`.

**Equivalents** PARI/GP [`algdep`](#val-algdep).

### <a name="val-charpoly"></a>`charpoly`

```sml
val charpoly : PariGen.ctx -> args -> PariGen.gen
```

`charpoly ctx args` invokes PARI/GP [`charpoly`](#val-charpoly) via `lib/math/linalg` `IntMat / RatMat (charpoly)`.

**Equivalents** PARI/GP [`charpoly`](#val-charpoly).

### <a name="val-concat"></a>`concat`

```sml
val concat : PariGen.ctx -> args -> PariGen.gen
```

`concat ctx args` invokes PARI/GP [`concat`](#val-concat) via `lib/math/linalg` `IntMat / RatMat / MatCtx (concat)`.

**Equivalents** PARI/GP [`concat`](#val-concat).

### <a name="val-dirpowers"></a>`dirpowers`

```sml
val dirpowers : PariGen.ctx -> args -> PariGen.gen
```

`dirpowers ctx args` invokes PARI/GP [`dirpowers`](#val-dirpowers) via `lib/math/nt` [`ArithFn.dirPowers`](../../../math/nt/sig/ARITH_FN.md#val-dirpowers).

**Equivalents** PARI/GP [`dirpowers`](#val-dirpowers).

### <a name="val-forqfvec"></a>`forqfvec`

```sml
val forqfvec : PariGen.ctx -> args -> PariGen.gen
```

`forqfvec ctx args` invokes PARI/GP [`forqfvec`](#val-forqfvec) via `lib/math/linalg` `Lattice (forqfvec)`.

**Equivalents** PARI/GP [`forqfvec`](#val-forqfvec).

### <a name="val-lindep"></a>`lindep`

```sml
val lindep : PariGen.ctx -> args -> PariGen.gen
```

`lindep ctx args` invokes PARI/GP [`lindep`](#val-lindep) via `lib/math/linalg` `Lattice (lindep)`.

**Equivalents** PARI/GP [`lindep`](#val-lindep).

### <a name="val-matadjoint"></a>`matadjoint`

```sml
val matadjoint : PariGen.ctx -> args -> PariGen.gen
```

`matadjoint ctx args` invokes PARI/GP [`matadjoint`](#val-matadjoint) via `lib/math/linalg` `IntMat / RatMat (matadjoint)`.

**Equivalents** PARI/GP [`matadjoint`](#val-matadjoint).

### <a name="val-matcompanion"></a>`matcompanion`

```sml
val matcompanion : PariGen.ctx -> args -> PariGen.gen
```

`matcompanion ctx args` invokes PARI/GP [`matcompanion`](#val-matcompanion) via `lib/math/linalg` `IntMat / RatMat (matcompanion)`.

**Equivalents** PARI/GP [`matcompanion`](#val-matcompanion).

### <a name="val-matconcat"></a>`matconcat`

```sml
val matconcat : PariGen.ctx -> args -> PariGen.gen
```

`matconcat ctx args` invokes PARI/GP [`matconcat`](#val-matconcat) via `lib/math/linalg` `IntMat / RatMat (matconcat)`.

**Equivalents** PARI/GP [`matconcat`](#val-matconcat).

### <a name="val-matdet"></a>`matdet`

```sml
val matdet : PariGen.ctx -> args -> PariGen.gen
```

`matdet ctx args` invokes PARI/GP [`matdet`](#val-matdet) via `lib/math/linalg` `IntMat / RatMat (matdet)`.

**Equivalents** PARI/GP [`matdet`](#val-matdet).

### <a name="val-matdetint"></a>`matdetint`

```sml
val matdetint : PariGen.ctx -> args -> PariGen.gen
```

`matdetint ctx args` invokes PARI/GP [`matdetint`](#val-matdetint) via `lib/math/linalg` `IntMat / RatMat (matdetint)`.

**Equivalents** PARI/GP [`matdetint`](#val-matdetint).

### <a name="val-matdetmod"></a>`matdetmod`

```sml
val matdetmod : PariGen.ctx -> args -> PariGen.gen
```

`matdetmod ctx args` invokes PARI/GP [`matdetmod`](#val-matdetmod) via `lib/math/linalg` `MatCtx (matdetmod)`.

**Equivalents** PARI/GP [`matdetmod`](#val-matdetmod).

### <a name="val-matdiagonal"></a>`matdiagonal`

```sml
val matdiagonal : PariGen.ctx -> args -> PariGen.gen
```

`matdiagonal ctx args` invokes PARI/GP [`matdiagonal`](#val-matdiagonal) via `lib/math/linalg` `IntMat / RatMat (matdiagonal)`.

**Equivalents** PARI/GP [`matdiagonal`](#val-matdiagonal).

### <a name="val-mateigen"></a>`mateigen`

```sml
val mateigen : PariGen.ctx -> args -> PariGen.gen
```

`mateigen ctx args` invokes PARI/GP [`mateigen`](#val-mateigen) via `lib/math/linalg` `QuadForm (mateigen)`.

**Equivalents** PARI/GP [`mateigen`](#val-mateigen).

### <a name="val-matfrobenius"></a>`matfrobenius`

```sml
val matfrobenius : PariGen.ctx -> args -> PariGen.gen
```

`matfrobenius ctx args` invokes PARI/GP [`matfrobenius`](#val-matfrobenius) via `lib/math/linalg` `IntMat / RatMat (matfrobenius)`.

**Equivalents** PARI/GP [`matfrobenius`](#val-matfrobenius).

### <a name="val-mathess"></a>`mathess`

```sml
val mathess : PariGen.ctx -> args -> PariGen.gen
```

`mathess ctx args` invokes PARI/GP [`mathess`](#val-mathess) via `lib/math/linalg` `IntMat / RatMat (mathess)`.

**Equivalents** PARI/GP [`mathess`](#val-mathess).

### <a name="val-mathilbert"></a>`mathilbert`

```sml
val mathilbert : PariGen.ctx -> args -> PariGen.gen
```

`mathilbert ctx args` invokes PARI/GP [`mathilbert`](#val-mathilbert) via `lib/math/linalg` `IntMat / RatMat (mathilbert)`.

**Equivalents** PARI/GP [`mathilbert`](#val-mathilbert).

### <a name="val-mathnf"></a>`mathnf`

```sml
val mathnf : PariGen.ctx -> args -> PariGen.gen
```

`mathnf ctx args` invokes PARI/GP [`mathnf`](#val-mathnf) via `lib/math/linalg` `IntMat / RatMat (mathnf)`.

**Equivalents** PARI/GP [`mathnf`](#val-mathnf).

### <a name="val-mathnfmod"></a>`mathnfmod`

```sml
val mathnfmod : PariGen.ctx -> args -> PariGen.gen
```

`mathnfmod ctx args` invokes PARI/GP [`mathnfmod`](#val-mathnfmod) via `lib/math/linalg` `IntMat / RatMat (mathnfmod)`.

**Equivalents** PARI/GP [`mathnfmod`](#val-mathnfmod).

### <a name="val-mathnfmodid"></a>`mathnfmodid`

```sml
val mathnfmodid : PariGen.ctx -> args -> PariGen.gen
```

`mathnfmodid ctx args` invokes PARI/GP [`mathnfmodid`](#val-mathnfmodid) via `lib/math/linalg` `IntMat / RatMat (mathnfmodid)`.

**Equivalents** PARI/GP [`mathnfmodid`](#val-mathnfmodid).

### <a name="val-mathouseholder"></a>`mathouseholder`

```sml
val mathouseholder : PariGen.ctx -> args -> PariGen.gen
```

`mathouseholder ctx args` invokes PARI/GP [`mathouseholder`](#val-mathouseholder) via `lib/math/linalg` `QuadForm (mathouseholder)`.

**Equivalents** PARI/GP [`mathouseholder`](#val-mathouseholder).

### <a name="val-matid"></a>`matid`

```sml
val matid : PariGen.ctx -> args -> PariGen.gen
```

`matid ctx args` invokes PARI/GP [`matid`](#val-matid) via `lib/math/linalg` `IntMat / RatMat (matid)`.

**Equivalents** PARI/GP [`matid`](#val-matid).

### <a name="val-matimage"></a>`matimage`

```sml
val matimage : PariGen.ctx -> args -> PariGen.gen
```

`matimage ctx args` invokes PARI/GP [`matimage`](#val-matimage) via `lib/math/linalg` `IntMat / RatMat (matimage)`.

**Equivalents** PARI/GP [`matimage`](#val-matimage).

### <a name="val-matimagecompl"></a>`matimagecompl`

```sml
val matimagecompl : PariGen.ctx -> args -> PariGen.gen
```

`matimagecompl ctx args` invokes PARI/GP [`matimagecompl`](#val-matimagecompl) via `lib/math/linalg` `IntMat / RatMat (matimagecompl)`.

**Equivalents** PARI/GP [`matimagecompl`](#val-matimagecompl).

### <a name="val-matimagemod"></a>`matimagemod`

```sml
val matimagemod : PariGen.ctx -> args -> PariGen.gen
```

`matimagemod ctx args` invokes PARI/GP [`matimagemod`](#val-matimagemod) via `lib/math/linalg` `MatCtx (matimagemod)`.

**Equivalents** PARI/GP [`matimagemod`](#val-matimagemod).

### <a name="val-matindexrank"></a>`matindexrank`

```sml
val matindexrank : PariGen.ctx -> args -> PariGen.gen
```

`matindexrank ctx args` invokes PARI/GP [`matindexrank`](#val-matindexrank) via `lib/math/linalg` `IntMat / RatMat (matindexrank)`.

**Equivalents** PARI/GP [`matindexrank`](#val-matindexrank).

### <a name="val-matintersect"></a>`matintersect`

```sml
val matintersect : PariGen.ctx -> args -> PariGen.gen
```

`matintersect ctx args` invokes PARI/GP [`matintersect`](#val-matintersect) via `lib/math/linalg` `IntMat / RatMat (matintersect)`.

**Equivalents** PARI/GP [`matintersect`](#val-matintersect).

### <a name="val-matinverseimage"></a>`matinverseimage`

```sml
val matinverseimage : PariGen.ctx -> args -> PariGen.gen
```

`matinverseimage ctx args` invokes PARI/GP [`matinverseimage`](#val-matinverseimage) via `lib/math/linalg` `IntMat / RatMat (matinverseimage)`.

**Equivalents** PARI/GP [`matinverseimage`](#val-matinverseimage).

### <a name="val-matinvmod"></a>`matinvmod`

```sml
val matinvmod : PariGen.ctx -> args -> PariGen.gen
```

`matinvmod ctx args` invokes PARI/GP [`matinvmod`](#val-matinvmod) via `lib/math/linalg` `MatCtx (matinvmod)`.

**Equivalents** PARI/GP [`matinvmod`](#val-matinvmod).

### <a name="val-matisdiagonal"></a>`matisdiagonal`

```sml
val matisdiagonal : PariGen.ctx -> args -> PariGen.gen
```

`matisdiagonal ctx args` invokes PARI/GP [`matisdiagonal`](#val-matisdiagonal) via `lib/math/linalg` `IntMat / RatMat (matisdiagonal)`.

**Equivalents** PARI/GP [`matisdiagonal`](#val-matisdiagonal).

### <a name="val-matker"></a>`matker`

```sml
val matker : PariGen.ctx -> args -> PariGen.gen
```

`matker ctx args` invokes PARI/GP [`matker`](#val-matker) via `lib/math/linalg` `IntMat / RatMat (matker)`.

**Equivalents** PARI/GP [`matker`](#val-matker).

### <a name="val-matkerint"></a>`matkerint`

```sml
val matkerint : PariGen.ctx -> args -> PariGen.gen
```

`matkerint ctx args` invokes PARI/GP [`matkerint`](#val-matkerint) via `lib/math/linalg` `IntMat / RatMat (matkerint)`.

**Equivalents** PARI/GP [`matkerint`](#val-matkerint).

### <a name="val-matkermod"></a>`matkermod`

```sml
val matkermod : PariGen.ctx -> args -> PariGen.gen
```

`matkermod ctx args` invokes PARI/GP [`matkermod`](#val-matkermod) via `lib/math/linalg` `MatCtx (matkermod)`.

**Equivalents** PARI/GP [`matkermod`](#val-matkermod).

### <a name="val-matmodhnf"></a>`matmodhnf`

```sml
val matmodhnf : PariGen.ctx -> args -> PariGen.gen
```

`matmodhnf ctx args` invokes PARI/GP [`matmodhnf`](#val-matmodhnf) via `lib/math/linalg` `MatCtx (matmodhnf)`.

**Equivalents** PARI/GP [`matmodhnf`](#val-matmodhnf).

### <a name="val-matmuldiagonal"></a>`matmuldiagonal`

```sml
val matmuldiagonal : PariGen.ctx -> args -> PariGen.gen
```

`matmuldiagonal ctx args` invokes PARI/GP [`matmuldiagonal`](#val-matmuldiagonal) via `lib/math/linalg` `IntMat / RatMat (matmuldiagonal)`.

**Equivalents** PARI/GP [`matmuldiagonal`](#val-matmuldiagonal).

### <a name="val-matmultodiagonal"></a>`matmultodiagonal`

```sml
val matmultodiagonal : PariGen.ctx -> args -> PariGen.gen
```

`matmultodiagonal ctx args` invokes PARI/GP [`matmultodiagonal`](#val-matmultodiagonal) via `lib/math/linalg` `IntMat / RatMat (matmultodiagonal)`.

**Equivalents** PARI/GP [`matmultodiagonal`](#val-matmultodiagonal).

### <a name="val-matpascal"></a>`matpascal`

```sml
val matpascal : PariGen.ctx -> args -> PariGen.gen
```

`matpascal ctx args` invokes PARI/GP [`matpascal`](#val-matpascal) via `lib/math/linalg` `IntMat / RatMat (matpascal)`.

**Equivalents** PARI/GP [`matpascal`](#val-matpascal).

### <a name="val-matpermanent"></a>`matpermanent`

```sml
val matpermanent : PariGen.ctx -> args -> PariGen.gen
```

`matpermanent ctx args` invokes PARI/GP [`matpermanent`](#val-matpermanent) via `lib/math/linalg` `IntMat / RatMat (matpermanent)`.

**Equivalents** PARI/GP [`matpermanent`](#val-matpermanent).

### <a name="val-matqr"></a>`matqr`

```sml
val matqr : PariGen.ctx -> args -> PariGen.gen
```

`matqr ctx args` invokes PARI/GP [`matqr`](#val-matqr) via `lib/math/linalg` `QuadForm (matqr)`.

**Equivalents** PARI/GP [`matqr`](#val-matqr).

### <a name="val-matrank"></a>`matrank`

```sml
val matrank : PariGen.ctx -> args -> PariGen.gen
```

`matrank ctx args` invokes PARI/GP [`matrank`](#val-matrank) via `lib/math/linalg` `IntMat / RatMat (matrank)`.

**Equivalents** PARI/GP [`matrank`](#val-matrank).

### <a name="val-matreduce"></a>`matreduce`

```sml
val matreduce : PariGen.ctx -> args -> PariGen.gen
```

`matreduce ctx args` invokes PARI/GP [`matreduce`](#val-matreduce) via `lib/math/linalg` `MatCtx (matreduce)`.

**Equivalents** PARI/GP [`matreduce`](#val-matreduce).

### <a name="val-matrix"></a>`matrix`

```sml
val matrix : PariGen.ctx -> args -> PariGen.gen
```

`matrix ctx args` invokes PARI/GP [`matrix`](#val-matrix) via `lib/math/linalg` `IntMat / RatMat / MatCtx (matrix)`.

**Equivalents** PARI/GP [`matrix`](#val-matrix).

### <a name="val-matrixqz"></a>`matrixqz`

```sml
val matrixqz : PariGen.ctx -> args -> PariGen.gen
```

`matrixqz ctx args` invokes PARI/GP [`matrixqz`](#val-matrixqz) via `lib/math/linalg` `IntMat / RatMat (matrixqz)`.

**Equivalents** PARI/GP [`matrixqz`](#val-matrixqz).

### <a name="val-matsize"></a>`matsize`

```sml
val matsize : PariGen.ctx -> args -> PariGen.gen
```

`matsize ctx args` invokes PARI/GP [`matsize`](#val-matsize) via `lib/math/linalg` `IntMat / RatMat (matsize)`.

**Equivalents** PARI/GP [`matsize`](#val-matsize).

### <a name="val-matsnf"></a>`matsnf`

```sml
val matsnf : PariGen.ctx -> args -> PariGen.gen
```

`matsnf ctx args` invokes PARI/GP [`matsnf`](#val-matsnf) via `lib/math/linalg` `IntMat / RatMat (matsnf)`.

**Equivalents** PARI/GP [`matsnf`](#val-matsnf).

### <a name="val-matsolve"></a>`matsolve`

```sml
val matsolve : PariGen.ctx -> args -> PariGen.gen
```

`matsolve ctx args` invokes PARI/GP [`matsolve`](#val-matsolve) via `lib/math/linalg` `IntMat / RatMat (matsolve)`.

**Equivalents** PARI/GP [`matsolve`](#val-matsolve).

### <a name="val-matsolvemod"></a>`matsolvemod`

```sml
val matsolvemod : PariGen.ctx -> args -> PariGen.gen
```

`matsolvemod ctx args` invokes PARI/GP [`matsolvemod`](#val-matsolvemod) via `lib/math/linalg` `MatCtx (matsolvemod)`.

**Equivalents** PARI/GP [`matsolvemod`](#val-matsolvemod).

### <a name="val-matsupplement"></a>`matsupplement`

```sml
val matsupplement : PariGen.ctx -> args -> PariGen.gen
```

`matsupplement ctx args` invokes PARI/GP [`matsupplement`](#val-matsupplement) via `lib/math/linalg` `IntMat / RatMat (matsupplement)`.

**Equivalents** PARI/GP [`matsupplement`](#val-matsupplement).

### <a name="val-mattranspose"></a>`mattranspose`

```sml
val mattranspose : PariGen.ctx -> args -> PariGen.gen
```

`mattranspose ctx args` invokes PARI/GP [`mattranspose`](#val-mattranspose) via `lib/math/linalg` `IntMat / RatMat (mattranspose)`.

**Equivalents** PARI/GP [`mattranspose`](#val-mattranspose).

### <a name="val-minpoly"></a>`minpoly`

```sml
val minpoly : PariGen.ctx -> args -> PariGen.gen
```

`minpoly ctx args` invokes PARI/GP [`minpoly`](#val-minpoly) via `lib/math/linalg` `IntMat / RatMat (minpoly)`.

**Equivalents** PARI/GP [`minpoly`](#val-minpoly).

### <a name="val-norml2"></a>`norml2`

```sml
val norml2 : PariGen.ctx -> args -> PariGen.gen
```

`norml2 ctx args` invokes PARI/GP [`norml2`](#val-norml2) via `lib/math/linalg` `QuadForm (norml2)`.

**Equivalents** PARI/GP [`norml2`](#val-norml2).

### <a name="val-normlp"></a>`normlp`

```sml
val normlp : PariGen.ctx -> args -> PariGen.gen
```

`normlp ctx args` invokes PARI/GP [`normlp`](#val-normlp) via `lib/math/linalg` `QuadForm (normlp)`.

**Equivalents** PARI/GP [`normlp`](#val-normlp).

### <a name="val-powers"></a>`powers`

```sml
val powers : PariGen.ctx -> args -> PariGen.gen
```

`powers ctx args` invokes PARI/GP [`powers`](#val-powers) via `lib/math/linalg` `IntMat / RatMat / MatCtx (powers)`.

**Equivalents** PARI/GP [`powers`](#val-powers).

### <a name="val-qfauto"></a>`qfauto`

```sml
val qfauto : PariGen.ctx -> args -> PariGen.gen
```

`qfauto ctx args` invokes PARI/GP [`qfauto`](#val-qfauto) via `lib/math/linalg` `Lattice (qfauto)`.

**Equivalents** PARI/GP [`qfauto`](#val-qfauto).

### <a name="val-qfautoexport"></a>`qfautoexport`

```sml
val qfautoexport : PariGen.ctx -> args -> PariGen.gen
```

`qfautoexport ctx args` invokes PARI/GP [`qfautoexport`](#val-qfautoexport) via `lib/math/linalg` `Lattice (qfautoexport)`.

**Equivalents** PARI/GP [`qfautoexport`](#val-qfautoexport).

### <a name="val-qfbil"></a>`qfbil`

```sml
val qfbil : PariGen.ctx -> args -> PariGen.gen
```

`qfbil ctx args` invokes PARI/GP [`qfbil`](#val-qfbil) via `lib/math/linalg` `QuadForm (qfbil)`.

**Equivalents** PARI/GP [`qfbil`](#val-qfbil).

### <a name="val-qfcholesky"></a>`qfcholesky`

```sml
val qfcholesky : PariGen.ctx -> args -> PariGen.gen
```

`qfcholesky ctx args` invokes PARI/GP [`qfcholesky`](#val-qfcholesky) via `lib/math/linalg` `QuadForm (qfcholesky)`.

**Equivalents** PARI/GP [`qfcholesky`](#val-qfcholesky).

### <a name="val-qfcvp"></a>`qfcvp`

```sml
val qfcvp : PariGen.ctx -> args -> PariGen.gen
```

`qfcvp ctx args` invokes PARI/GP [`qfcvp`](#val-qfcvp) via `lib/math/linalg` `Lattice (qfcvp)`.

**Equivalents** PARI/GP [`qfcvp`](#val-qfcvp).

### <a name="val-qfeval"></a>`qfeval`

```sml
val qfeval : PariGen.ctx -> args -> PariGen.gen
```

`qfeval ctx args` invokes PARI/GP [`qfeval`](#val-qfeval) via `lib/math/linalg` `QuadForm (qfeval)`.

**Equivalents** PARI/GP [`qfeval`](#val-qfeval).

### <a name="val-qfgaussred"></a>`qfgaussred`

```sml
val qfgaussred : PariGen.ctx -> args -> PariGen.gen
```

`qfgaussred ctx args` invokes PARI/GP [`qfgaussred`](#val-qfgaussred) via `lib/math/linalg` `QuadForm (qfgaussred)`.

**Equivalents** PARI/GP [`qfgaussred`](#val-qfgaussred).

### <a name="val-qfisom"></a>`qfisom`

```sml
val qfisom : PariGen.ctx -> args -> PariGen.gen
```

`qfisom ctx args` invokes PARI/GP [`qfisom`](#val-qfisom) via `lib/math/linalg` `Lattice (qfisom)`.

**Equivalents** PARI/GP [`qfisom`](#val-qfisom).

### <a name="val-qfisominit"></a>`qfisominit`

```sml
val qfisominit : PariGen.ctx -> args -> PariGen.gen
```

`qfisominit ctx args` invokes PARI/GP [`qfisominit`](#val-qfisominit) via `lib/math/linalg` `Lattice (qfisominit)`.

**Equivalents** PARI/GP [`qfisominit`](#val-qfisominit).

### <a name="val-qfjacobi"></a>`qfjacobi`

```sml
val qfjacobi : PariGen.ctx -> args -> PariGen.gen
```

`qfjacobi ctx args` invokes PARI/GP [`qfjacobi`](#val-qfjacobi) via `lib/math/linalg` `QuadForm (qfjacobi)`.

**Equivalents** PARI/GP [`qfjacobi`](#val-qfjacobi).

### <a name="val-qflll"></a>`qflll`

```sml
val qflll : PariGen.ctx -> args -> PariGen.gen
```

`qflll ctx args` invokes PARI/GP [`qflll`](#val-qflll) via `lib/math/linalg` `Lattice (qflll)`.

**Equivalents** PARI/GP [`qflll`](#val-qflll).

### <a name="val-qflllgram"></a>`qflllgram`

```sml
val qflllgram : PariGen.ctx -> args -> PariGen.gen
```

`qflllgram ctx args` invokes PARI/GP [`qflllgram`](#val-qflllgram) via `lib/math/linalg` `Lattice (qflllgram)`.

**Equivalents** PARI/GP [`qflllgram`](#val-qflllgram).

### <a name="val-qfminim"></a>`qfminim`

```sml
val qfminim : PariGen.ctx -> args -> PariGen.gen
```

`qfminim ctx args` invokes PARI/GP [`qfminim`](#val-qfminim) via `lib/math/linalg` `Lattice (qfminim)`.

**Equivalents** PARI/GP [`qfminim`](#val-qfminim).

### <a name="val-qfminimize"></a>`qfminimize`

```sml
val qfminimize : PariGen.ctx -> args -> PariGen.gen
```

`qfminimize ctx args` invokes PARI/GP [`qfminimize`](#val-qfminimize) via `lib/math/linalg` `QuadForm (qfminimize)`.

**Equivalents** PARI/GP [`qfminimize`](#val-qfminimize).

### <a name="val-qfnorm"></a>`qfnorm`

```sml
val qfnorm : PariGen.ctx -> args -> PariGen.gen
```

`qfnorm ctx args` invokes PARI/GP [`qfnorm`](#val-qfnorm) via `lib/math/linalg` `QuadForm (qfnorm)`.

**Equivalents** PARI/GP [`qfnorm`](#val-qfnorm).

### <a name="val-qforbits"></a>`qforbits`

```sml
val qforbits : PariGen.ctx -> args -> PariGen.gen
```

`qforbits ctx args` invokes PARI/GP [`qforbits`](#val-qforbits) via `lib/math/linalg` `Lattice (qforbits)`.

**Equivalents** PARI/GP [`qforbits`](#val-qforbits).

### <a name="val-qfparam"></a>`qfparam`

```sml
val qfparam : PariGen.ctx -> args -> PariGen.gen
```

`qfparam ctx args` invokes PARI/GP [`qfparam`](#val-qfparam) via `lib/math/linalg` `QuadForm (qfparam)`.

**Equivalents** PARI/GP [`qfparam`](#val-qfparam).

### <a name="val-qfperfection"></a>`qfperfection`

```sml
val qfperfection : PariGen.ctx -> args -> PariGen.gen
```

`qfperfection ctx args` invokes PARI/GP [`qfperfection`](#val-qfperfection) via `lib/math/linalg` `Lattice (qfperfection)`.

**Equivalents** PARI/GP [`qfperfection`](#val-qfperfection).

### <a name="val-qfrep"></a>`qfrep`

```sml
val qfrep : PariGen.ctx -> args -> PariGen.gen
```

`qfrep ctx args` invokes PARI/GP [`qfrep`](#val-qfrep) via `lib/math/linalg` `Lattice (qfrep)`.

**Equivalents** PARI/GP [`qfrep`](#val-qfrep).

### <a name="val-qfsign"></a>`qfsign`

```sml
val qfsign : PariGen.ctx -> args -> PariGen.gen
```

`qfsign ctx args` invokes PARI/GP [`qfsign`](#val-qfsign) via `lib/math/linalg` `QuadForm (qfsign)`.

**Equivalents** PARI/GP [`qfsign`](#val-qfsign).

### <a name="val-qfsolve"></a>`qfsolve`

```sml
val qfsolve : PariGen.ctx -> args -> PariGen.gen
```

`qfsolve ctx args` invokes PARI/GP [`qfsolve`](#val-qfsolve) via `lib/math/linalg` `QuadForm (qfsolve)`.

**Equivalents** PARI/GP [`qfsolve`](#val-qfsolve).

### <a name="val-setbinop"></a>`setbinop`

```sml
val setbinop : PariGen.ctx -> args -> PariGen.gen
```

`setbinop ctx args` invokes PARI/GP [`setbinop`](#val-setbinop) via `lib/math/linalg` `IntMat / RatMat / MatCtx (setbinop)`.

**Equivalents** PARI/GP [`setbinop`](#val-setbinop).

### <a name="val-setdelta"></a>`setdelta`

```sml
val setdelta : PariGen.ctx -> args -> PariGen.gen
```

`setdelta ctx args` invokes PARI/GP [`setdelta`](#val-setdelta) via `lib/math/linalg` `IntMat / RatMat / MatCtx (setdelta)`.

**Equivalents** PARI/GP [`setdelta`](#val-setdelta).

### <a name="val-setintersect"></a>`setintersect`

```sml
val setintersect : PariGen.ctx -> args -> PariGen.gen
```

`setintersect ctx args` invokes PARI/GP [`setintersect`](#val-setintersect) via `lib/math/linalg` `IntMat / RatMat / MatCtx (setintersect)`.

**Equivalents** PARI/GP [`setintersect`](#val-setintersect).

### <a name="val-setisset"></a>`setisset`

```sml
val setisset : PariGen.ctx -> args -> PariGen.gen
```

`setisset ctx args` invokes PARI/GP [`setisset`](#val-setisset) via `lib/math/linalg` `IntMat / RatMat / MatCtx (setisset)`.

**Equivalents** PARI/GP [`setisset`](#val-setisset).

### <a name="val-setminus"></a>`setminus`

```sml
val setminus : PariGen.ctx -> args -> PariGen.gen
```

`setminus ctx args` invokes PARI/GP [`setminus`](#val-setminus) via `lib/math/linalg` `IntMat / RatMat / MatCtx (setminus)`.

**Equivalents** PARI/GP [`setminus`](#val-setminus).

### <a name="val-setsearch"></a>`setsearch`

```sml
val setsearch : PariGen.ctx -> args -> PariGen.gen
```

`setsearch ctx args` invokes PARI/GP [`setsearch`](#val-setsearch) via `lib/math/linalg` `IntMat / RatMat / MatCtx (setsearch)`.

**Equivalents** PARI/GP [`setsearch`](#val-setsearch).

### <a name="val-setunion"></a>`setunion`

```sml
val setunion : PariGen.ctx -> args -> PariGen.gen
```

`setunion ctx args` invokes PARI/GP [`setunion`](#val-setunion) via `lib/math/linalg` `IntMat / RatMat / MatCtx (setunion)`.

**Equivalents** PARI/GP [`setunion`](#val-setunion).

### <a name="val-snfrank"></a>`snfrank`

```sml
val snfrank : PariGen.ctx -> args -> PariGen.gen
```

`snfrank ctx args` invokes PARI/GP [`snfrank`](#val-snfrank) via `lib/math/linalg` `IntMat / RatMat (snfrank)`.

**Equivalents** PARI/GP [`snfrank`](#val-snfrank).

### <a name="val-trace"></a>`trace`

```sml
val trace : PariGen.ctx -> args -> PariGen.gen
```

`trace ctx args` invokes PARI/GP [`trace`](#val-trace) via `lib/math/linalg` `IntMat / RatMat (trace)`.

**Equivalents** PARI/GP [`trace`](#val-trace).

### <a name="val-vecextract"></a>`vecextract`

```sml
val vecextract : PariGen.ctx -> args -> PariGen.gen
```

`vecextract ctx args` invokes PARI/GP [`vecextract`](#val-vecextract) via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecextract)`.

**Equivalents** PARI/GP [`vecextract`](#val-vecextract).

### <a name="val-vecprod"></a>`vecprod`

```sml
val vecprod : PariGen.ctx -> args -> PariGen.gen
```

`vecprod ctx args` invokes PARI/GP [`vecprod`](#val-vecprod) via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecprod)`.

**Equivalents** PARI/GP [`vecprod`](#val-vecprod).

### <a name="val-vecsearch"></a>`vecsearch`

```sml
val vecsearch : PariGen.ctx -> args -> PariGen.gen
```

`vecsearch ctx args` invokes PARI/GP [`vecsearch`](#val-vecsearch) via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecsearch)`.

**Equivalents** PARI/GP [`vecsearch`](#val-vecsearch).

### <a name="val-vecsort"></a>`vecsort`

```sml
val vecsort : PariGen.ctx -> args -> PariGen.gen
```

`vecsort ctx args` invokes PARI/GP [`vecsort`](#val-vecsort) via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecsort)`.

**Equivalents** PARI/GP [`vecsort`](#val-vecsort).

### <a name="val-vecsum"></a>`vecsum`

```sml
val vecsum : PariGen.ctx -> args -> PariGen.gen
```

`vecsum ctx args` invokes PARI/GP [`vecsum`](#val-vecsum) via `lib/math/linalg` `IntMat / RatMat / MatCtx (vecsum)`.

**Equivalents** PARI/GP [`vecsum`](#val-vecsum).

### <a name="val-vector"></a>`vector`

```sml
val vector : PariGen.ctx -> args -> PariGen.gen
```

`vector ctx args` invokes PARI/GP [`vector`](#val-vector) via `lib/math/linalg` `IntMat / RatMat / MatCtx (vector)`.

**Equivalents** PARI/GP [`vector`](#val-vector).

### <a name="val-vectorsmall"></a>`vectorsmall`

```sml
val vectorsmall : PariGen.ctx -> args -> PariGen.gen
```

`vectorsmall ctx args` invokes PARI/GP [`vectorsmall`](#val-vectorsmall) via `lib/math/linalg` `IntMat / RatMat / MatCtx (vectorsmall)`.

**Equivalents** PARI/GP [`vectorsmall`](#val-vectorsmall).

### <a name="val-vectorv"></a>`vectorv`

```sml
val vectorv : PariGen.ctx -> args -> PariGen.gen
```

`vectorv ctx args` invokes PARI/GP [`vectorv`](#val-vectorv) via `lib/math/linalg` `IntMat / RatMat / MatCtx (vectorv)`.

**Equivalents** PARI/GP [`vectorv`](#val-vectorv).

## Member functions (46 functions)

### <a name="val-m_a1"></a>`m_a1`

```sml
val m_a1 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_a1 ctx x` extracts PARI/GP member `_.a1` from `x` via `lib/math/curve` `Ell accessor (.a1)`.

**Equivalents** PARI/GP `_.a1`.

### <a name="val-m_a2"></a>`m_a2`

```sml
val m_a2 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_a2 ctx x` extracts PARI/GP member `_.a2` from `x` via `lib/math/curve` `Ell accessor (.a2)`.

**Equivalents** PARI/GP `_.a2`.

### <a name="val-m_a3"></a>`m_a3`

```sml
val m_a3 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_a3 ctx x` extracts PARI/GP member `_.a3` from `x` via `lib/math/curve` `Ell accessor (.a3)`.

**Equivalents** PARI/GP `_.a3`.

### <a name="val-m_a4"></a>`m_a4`

```sml
val m_a4 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_a4 ctx x` extracts PARI/GP member `_.a4` from `x` via `lib/math/curve` `Ell accessor (.a4)`.

**Equivalents** PARI/GP `_.a4`.

### <a name="val-m_a6"></a>`m_a6`

```sml
val m_a6 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_a6 ctx x` extracts PARI/GP member `_.a6` from `x` via `lib/math/curve` `Ell accessor (.a6)`.

**Equivalents** PARI/GP `_.a6`.

### <a name="val-m_area"></a>`m_area`

```sml
val m_area : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_area ctx x` extracts PARI/GP member `_.area` from `x` via `lib/math/curve` `Ell accessor (.area)`.

**Equivalents** PARI/GP `_.area`.

### <a name="val-m_b2"></a>`m_b2`

```sml
val m_b2 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_b2 ctx x` extracts PARI/GP member `_.b2` from `x` via `lib/math/curve` `Ell accessor (.b2)`.

**Equivalents** PARI/GP `_.b2`.

### <a name="val-m_b4"></a>`m_b4`

```sml
val m_b4 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_b4 ctx x` extracts PARI/GP member `_.b4` from `x` via `lib/math/curve` `Ell accessor (.b4)`.

**Equivalents** PARI/GP `_.b4`.

### <a name="val-m_b6"></a>`m_b6`

```sml
val m_b6 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_b6 ctx x` extracts PARI/GP member `_.b6` from `x` via `lib/math/curve` `Ell accessor (.b6)`.

**Equivalents** PARI/GP `_.b6`.

### <a name="val-m_b8"></a>`m_b8`

```sml
val m_b8 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_b8 ctx x` extracts PARI/GP member `_.b8` from `x` via `lib/math/curve` `Ell accessor (.b8)`.

**Equivalents** PARI/GP `_.b8`.

### <a name="val-m_bid"></a>`m_bid`

```sml
val m_bid : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_bid ctx x` extracts PARI/GP member `_.bid` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.bid)`.

**Equivalents** PARI/GP `_.bid`.

### <a name="val-m_bnf"></a>`m_bnf`

```sml
val m_bnf : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_bnf ctx x` extracts PARI/GP member `_.bnf` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.bnf)`.

**Equivalents** PARI/GP `_.bnf`.

### <a name="val-m_c4"></a>`m_c4`

```sml
val m_c4 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_c4 ctx x` extracts PARI/GP member `_.c4` from `x` via `lib/math/curve` `Ell accessor (.c4)`.

**Equivalents** PARI/GP `_.c4`.

### <a name="val-m_c6"></a>`m_c6`

```sml
val m_c6 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_c6 ctx x` extracts PARI/GP member `_.c6` from `x` via `lib/math/curve` `Ell accessor (.c6)`.

**Equivalents** PARI/GP `_.c6`.

### <a name="val-m_clgp"></a>`m_clgp`

```sml
val m_clgp : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_clgp ctx x` extracts PARI/GP member `_.clgp` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.clgp)`.

**Equivalents** PARI/GP `_.clgp`.

### <a name="val-m_codiff"></a>`m_codiff`

```sml
val m_codiff : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_codiff ctx x` extracts PARI/GP member `_.codiff` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.codiff)`.

**Equivalents** PARI/GP `_.codiff`.

### <a name="val-m_cyc"></a>`m_cyc`

```sml
val m_cyc : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_cyc ctx x` extracts PARI/GP member `_.cyc` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.cyc)`.

**Equivalents** PARI/GP `_.cyc`.

### <a name="val-m_diff"></a>`m_diff`

```sml
val m_diff : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_diff ctx x` extracts PARI/GP member `_.diff` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.diff)`.

**Equivalents** PARI/GP `_.diff`.

### <a name="val-m_disc"></a>`m_disc`

```sml
val m_disc : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_disc ctx x` extracts PARI/GP member `_.disc` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.disc)`.

**Equivalents** PARI/GP `_.disc`.

### <a name="val-m_e"></a>`m_e`

```sml
val m_e : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_e ctx x` extracts PARI/GP member `_.e` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.e)`.

**Equivalents** PARI/GP `_.e`.

### <a name="val-m_eta"></a>`m_eta`

```sml
val m_eta : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_eta ctx x` extracts PARI/GP member `_.eta` from `x` via `lib/math/curve` `Ell accessor (.eta)`.

**Equivalents** PARI/GP `_.eta`.

### <a name="val-m_f"></a>`m_f`

```sml
val m_f : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_f ctx x` extracts PARI/GP member `_.f` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.f)`.

**Equivalents** PARI/GP `_.f`.

### <a name="val-m_fu"></a>`m_fu`

```sml
val m_fu : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_fu ctx x` extracts PARI/GP member `_.fu` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.fu)`.

**Equivalents** PARI/GP `_.fu`.

### <a name="val-m_gen"></a>`m_gen`

```sml
val m_gen : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_gen ctx x` extracts PARI/GP member `_.gen` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.gen)`.

**Equivalents** PARI/GP `_.gen`.

### <a name="val-m_group"></a>`m_group`

```sml
val m_group : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_group ctx x` extracts PARI/GP member `_.group` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.group)`.

**Equivalents** PARI/GP `_.group`.

### <a name="val-m_index"></a>`m_index`

```sml
val m_index : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_index ctx x` extracts PARI/GP member `_.index` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.index)`.

**Equivalents** PARI/GP `_.index`.

### <a name="val-m_j"></a>`m_j`

```sml
val m_j : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_j ctx x` extracts PARI/GP member `_.j` from `x` via `lib/math/curve` `Ell accessor (.j)`.

**Equivalents** PARI/GP `_.j`.

### <a name="val-m_mod"></a>`m_mod`

```sml
val m_mod : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_mod ctx x` extracts PARI/GP member `_.mod` from `x` via `lib/math/algebra + lib/math/padic` `Zn / Padic / Nf accessor (.mod)`.

**Equivalents** PARI/GP `_.mod`.

### <a name="val-m_nf"></a>`m_nf`

```sml
val m_nf : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_nf ctx x` extracts PARI/GP member `_.nf` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.nf)`.

**Equivalents** PARI/GP `_.nf`.

### <a name="val-m_no"></a>`m_no`

```sml
val m_no : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_no ctx x` extracts PARI/GP member `_.no` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.no)`.

**Equivalents** PARI/GP `_.no`.

### <a name="val-m_normfu"></a>`m_normfu`

```sml
val m_normfu : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_normfu ctx x` extracts PARI/GP member `_.normfu` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.normfu)`.

**Equivalents** PARI/GP `_.normfu`.

### <a name="val-m_omega"></a>`m_omega`

```sml
val m_omega : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_omega ctx x` extracts PARI/GP member `_.omega` from `x` via `lib/math/curve` `Ell accessor (.omega)`.

**Equivalents** PARI/GP `_.omega`.

### <a name="val-m_orders"></a>`m_orders`

```sml
val m_orders : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_orders ctx x` extracts PARI/GP member `_.orders` from `x` via `lib/math/algebra + lib/math/nf` `AbelianGroup / Galois / Bnf accessor (.orders)`.

**Equivalents** PARI/GP `_.orders`.

### <a name="val-m_p"></a>`m_p`

```sml
val m_p : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_p ctx x` extracts PARI/GP member `_.p` from `x` via `lib/math/algebra + lib/math/padic` `Zn / Padic / Nf accessor (.p)`.

**Equivalents** PARI/GP `_.p`.

### <a name="val-m_pol"></a>`m_pol`

```sml
val m_pol : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_pol ctx x` extracts PARI/GP member `_.pol` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.pol)`.

**Equivalents** PARI/GP `_.pol`.

### <a name="val-m_polabs"></a>`m_polabs`

```sml
val m_polabs : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_polabs ctx x` extracts PARI/GP member `_.polabs` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.polabs)`.

**Equivalents** PARI/GP `_.polabs`.

### <a name="val-m_r1"></a>`m_r1`

```sml
val m_r1 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_r1 ctx x` extracts PARI/GP member `_.r1` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.r1)`.

**Equivalents** PARI/GP `_.r1`.

### <a name="val-m_r2"></a>`m_r2`

```sml
val m_r2 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_r2 ctx x` extracts PARI/GP member `_.r2` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.r2)`.

**Equivalents** PARI/GP `_.r2`.

### <a name="val-m_reg"></a>`m_reg`

```sml
val m_reg : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_reg ctx x` extracts PARI/GP member `_.reg` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.reg)`.

**Equivalents** PARI/GP `_.reg`.

### <a name="val-m_roots"></a>`m_roots`

```sml
val m_roots : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_roots ctx x` extracts PARI/GP member `_.roots` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.roots)`.

**Equivalents** PARI/GP `_.roots`.

### <a name="val-m_sign"></a>`m_sign`

```sml
val m_sign : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_sign ctx x` extracts PARI/GP member `_.sign` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.sign)`.

**Equivalents** PARI/GP `_.sign`.

### <a name="val-m_t2"></a>`m_t2`

```sml
val m_t2 : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_t2 ctx x` extracts PARI/GP member `_.t2` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.t2)`.

**Equivalents** PARI/GP `_.t2`.

### <a name="val-m_tate"></a>`m_tate`

```sml
val m_tate : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_tate ctx x` extracts PARI/GP member `_.tate` from `x` via `lib/math/curve` `Ell accessor (.tate)`.

**Equivalents** PARI/GP `_.tate`.

### <a name="val-m_tu"></a>`m_tu`

```sml
val m_tu : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_tu ctx x` extracts PARI/GP member `_.tu` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.tu)`.

**Equivalents** PARI/GP `_.tu`.

### <a name="val-m_zk"></a>`m_zk`

```sml
val m_zk : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_zk ctx x` extracts PARI/GP member `_.zk` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.zk)`.

**Equivalents** PARI/GP `_.zk`.

### <a name="val-m_zkst"></a>`m_zkst`

```sml
val m_zkst : PariGen.ctx -> PariGen.gen -> PariGen.gen
```

`m_zkst ctx x` extracts PARI/GP member `_.zkst` from `x` via `lib/math/nf` `Nf / Ideal / Bnf / Bnr accessor (.zkst)`.

**Equivalents** PARI/GP `_.zkst`.

## Modular forms (69 functions)

### <a name="val-lfunmf"></a>`lfunmf`

```sml
val lfunmf : PariGen.ctx -> args -> PariGen.gen
```

`lfunmf ctx args` invokes PARI/GP [`lfunmf`](#val-lfunmf) via `lib/math/modform` `ModForm (lfunmf)`.

**Equivalents** PARI/GP [`lfunmf`](#val-lfunmf).

### <a name="val-mfdelta"></a>`mfDelta`

```sml
val mfDelta : PariGen.ctx -> args -> PariGen.gen
```

`mfDelta ctx args` invokes PARI/GP [`mfDelta`](#val-mfdelta) via `lib/math/modform` `ModForm (mfDelta)`.

**Equivalents** PARI/GP [`mfDelta`](#val-mfdelta).

### <a name="val-mfeh"></a>`mfEH`

```sml
val mfEH : PariGen.ctx -> args -> PariGen.gen
```

`mfEH ctx args` invokes PARI/GP [`mfEH`](#val-mfeh) via `lib/math/modform` `ModForm (mfEH)`.

**Equivalents** PARI/GP [`mfEH`](#val-mfeh).

### <a name="val-mfek"></a>`mfEk`

```sml
val mfEk : PariGen.ctx -> args -> PariGen.gen
```

`mfEk ctx args` invokes PARI/GP [`mfEk`](#val-mfek) via `lib/math/modform` `ModForm (mfEk)`.

**Equivalents** PARI/GP [`mfEk`](#val-mfek).

### <a name="val-mftheta"></a>`mfTheta`

```sml
val mfTheta : PariGen.ctx -> args -> PariGen.gen
```

`mfTheta ctx args` invokes PARI/GP [`mfTheta`](#val-mftheta) via `lib/math/modform` `ModForm (mfTheta)`.

**Equivalents** PARI/GP [`mfTheta`](#val-mftheta).

### <a name="val-mfatkin"></a>`mfatkin`

```sml
val mfatkin : PariGen.ctx -> args -> PariGen.gen
```

`mfatkin ctx args` invokes PARI/GP [`mfatkin`](#val-mfatkin) via `lib/math/modform` `ModForm (mfatkin)`.

**Equivalents** PARI/GP [`mfatkin`](#val-mfatkin).

### <a name="val-mfatkineigenvalues"></a>`mfatkineigenvalues`

```sml
val mfatkineigenvalues : PariGen.ctx -> args -> PariGen.gen
```

`mfatkineigenvalues ctx args` invokes PARI/GP [`mfatkineigenvalues`](#val-mfatkineigenvalues) via `lib/math/modform` `ModForm (mfatkineigenvalues)`.

**Equivalents** PARI/GP [`mfatkineigenvalues`](#val-mfatkineigenvalues).

### <a name="val-mfatkininit"></a>`mfatkininit`

```sml
val mfatkininit : PariGen.ctx -> args -> PariGen.gen
```

`mfatkininit ctx args` invokes PARI/GP [`mfatkininit`](#val-mfatkininit) via `lib/math/modform` `ModForm (mfatkininit)`.

**Equivalents** PARI/GP [`mfatkininit`](#val-mfatkininit).

### <a name="val-mfbasis"></a>`mfbasis`

```sml
val mfbasis : PariGen.ctx -> args -> PariGen.gen
```

`mfbasis ctx args` invokes PARI/GP [`mfbasis`](#val-mfbasis) via `lib/math/modform` `ModForm (mfbasis)`.

**Equivalents** PARI/GP [`mfbasis`](#val-mfbasis).

### <a name="val-mfbd"></a>`mfbd`

```sml
val mfbd : PariGen.ctx -> args -> PariGen.gen
```

`mfbd ctx args` invokes PARI/GP [`mfbd`](#val-mfbd) via `lib/math/modform` `ModForm (mfbd)`.

**Equivalents** PARI/GP [`mfbd`](#val-mfbd).

### <a name="val-mfbracket"></a>`mfbracket`

```sml
val mfbracket : PariGen.ctx -> args -> PariGen.gen
```

`mfbracket ctx args` invokes PARI/GP [`mfbracket`](#val-mfbracket) via `lib/math/modform` `ModForm (mfbracket)`.

**Equivalents** PARI/GP [`mfbracket`](#val-mfbracket).

### <a name="val-mfcoef"></a>`mfcoef`

```sml
val mfcoef : PariGen.ctx -> args -> PariGen.gen
```

`mfcoef ctx args` invokes PARI/GP [`mfcoef`](#val-mfcoef) via `lib/math/modform` `ModForm (mfcoef)`.

**Equivalents** PARI/GP [`mfcoef`](#val-mfcoef).

### <a name="val-mfcoefs"></a>`mfcoefs`

```sml
val mfcoefs : PariGen.ctx -> args -> PariGen.gen
```

`mfcoefs ctx args` invokes PARI/GP [`mfcoefs`](#val-mfcoefs) via `lib/math/modform` `ModForm (mfcoefs)`.

**Equivalents** PARI/GP [`mfcoefs`](#val-mfcoefs).

### <a name="val-mfconductor"></a>`mfconductor`

```sml
val mfconductor : PariGen.ctx -> args -> PariGen.gen
```

`mfconductor ctx args` invokes PARI/GP [`mfconductor`](#val-mfconductor) via `lib/math/modform` `ModForm (mfconductor)`.

**Equivalents** PARI/GP [`mfconductor`](#val-mfconductor).

### <a name="val-mfcosets"></a>`mfcosets`

```sml
val mfcosets : PariGen.ctx -> args -> PariGen.gen
```

`mfcosets ctx args` invokes PARI/GP [`mfcosets`](#val-mfcosets) via `lib/math/modform` `ModForm (mfcosets)`.

**Equivalents** PARI/GP [`mfcosets`](#val-mfcosets).

### <a name="val-mfcuspisregular"></a>`mfcuspisregular`

```sml
val mfcuspisregular : PariGen.ctx -> args -> PariGen.gen
```

`mfcuspisregular ctx args` invokes PARI/GP [`mfcuspisregular`](#val-mfcuspisregular) via `lib/math/modform` `ModForm (mfcuspisregular)`.

**Equivalents** PARI/GP [`mfcuspisregular`](#val-mfcuspisregular).

### <a name="val-mfcusps"></a>`mfcusps`

```sml
val mfcusps : PariGen.ctx -> args -> PariGen.gen
```

`mfcusps ctx args` invokes PARI/GP [`mfcusps`](#val-mfcusps) via `lib/math/modform` `ModForm (mfcusps)`.

**Equivalents** PARI/GP [`mfcusps`](#val-mfcusps).

### <a name="val-mfcuspval"></a>`mfcuspval`

```sml
val mfcuspval : PariGen.ctx -> args -> PariGen.gen
```

`mfcuspval ctx args` invokes PARI/GP [`mfcuspval`](#val-mfcuspval) via `lib/math/modform` `ModForm (mfcuspval)`.

**Equivalents** PARI/GP [`mfcuspval`](#val-mfcuspval).

### <a name="val-mfcuspwidth"></a>`mfcuspwidth`

```sml
val mfcuspwidth : PariGen.ctx -> args -> PariGen.gen
```

`mfcuspwidth ctx args` invokes PARI/GP [`mfcuspwidth`](#val-mfcuspwidth) via `lib/math/modform` `ModForm (mfcuspwidth)`.

**Equivalents** PARI/GP [`mfcuspwidth`](#val-mfcuspwidth).

### <a name="val-mfderiv"></a>`mfderiv`

```sml
val mfderiv : PariGen.ctx -> args -> PariGen.gen
```

`mfderiv ctx args` invokes PARI/GP [`mfderiv`](#val-mfderiv) via `lib/math/modform` `ModForm (mfderiv)`.

**Equivalents** PARI/GP [`mfderiv`](#val-mfderiv).

### <a name="val-mfderive2"></a>`mfderivE2`

```sml
val mfderivE2 : PariGen.ctx -> args -> PariGen.gen
```

`mfderivE2 ctx args` invokes PARI/GP [`mfderivE2`](#val-mfderive2) via `lib/math/modform` `ModForm (mfderivE2)`.

**Equivalents** PARI/GP [`mfderivE2`](#val-mfderive2).

### <a name="val-mfdescribe"></a>`mfdescribe`

```sml
val mfdescribe : PariGen.ctx -> args -> PariGen.gen
```

`mfdescribe ctx args` invokes PARI/GP [`mfdescribe`](#val-mfdescribe) via `lib/math/modform` `ModForm (mfdescribe)`.

**Equivalents** PARI/GP [`mfdescribe`](#val-mfdescribe).

### <a name="val-mfdim"></a>`mfdim`

```sml
val mfdim : PariGen.ctx -> args -> PariGen.gen
```

`mfdim ctx args` invokes PARI/GP [`mfdim`](#val-mfdim) via `lib/math/modform` `ModForm (mfdim)`.

**Equivalents** PARI/GP [`mfdim`](#val-mfdim).

### <a name="val-mfdiv"></a>`mfdiv`

```sml
val mfdiv : PariGen.ctx -> args -> PariGen.gen
```

`mfdiv ctx args` invokes PARI/GP [`mfdiv`](#val-mfdiv) via `lib/math/modform` `ModForm (mfdiv)`.

**Equivalents** PARI/GP [`mfdiv`](#val-mfdiv).

### <a name="val-mfeigenbasis"></a>`mfeigenbasis`

```sml
val mfeigenbasis : PariGen.ctx -> args -> PariGen.gen
```

`mfeigenbasis ctx args` invokes PARI/GP [`mfeigenbasis`](#val-mfeigenbasis) via `lib/math/modform` `ModForm (mfeigenbasis)`.

**Equivalents** PARI/GP [`mfeigenbasis`](#val-mfeigenbasis).

### <a name="val-mfeigensearch"></a>`mfeigensearch`

```sml
val mfeigensearch : PariGen.ctx -> args -> PariGen.gen
```

`mfeigensearch ctx args` invokes PARI/GP [`mfeigensearch`](#val-mfeigensearch) via `lib/math/modform` `ModForm (mfeigensearch)`.

**Equivalents** PARI/GP [`mfeigensearch`](#val-mfeigensearch).

### <a name="val-mfeisenstein"></a>`mfeisenstein`

```sml
val mfeisenstein : PariGen.ctx -> args -> PariGen.gen
```

`mfeisenstein ctx args` invokes PARI/GP [`mfeisenstein`](#val-mfeisenstein) via `lib/math/modform` `ModForm (mfeisenstein)`.

**Equivalents** PARI/GP [`mfeisenstein`](#val-mfeisenstein).

### <a name="val-mfembed"></a>`mfembed`

```sml
val mfembed : PariGen.ctx -> args -> PariGen.gen
```

`mfembed ctx args` invokes PARI/GP [`mfembed`](#val-mfembed) via `lib/math/modform` `ModForm (mfembed)`.

**Equivalents** PARI/GP [`mfembed`](#val-mfembed).

### <a name="val-mfeval"></a>`mfeval`

```sml
val mfeval : PariGen.ctx -> args -> PariGen.gen
```

`mfeval ctx args` invokes PARI/GP [`mfeval`](#val-mfeval) via `lib/math/modform` `ModForm (mfeval)`.

**Equivalents** PARI/GP [`mfeval`](#val-mfeval).

### <a name="val-mffields"></a>`mffields`

```sml
val mffields : PariGen.ctx -> args -> PariGen.gen
```

`mffields ctx args` invokes PARI/GP [`mffields`](#val-mffields) via `lib/math/modform` `ModForm (mffields)`.

**Equivalents** PARI/GP [`mffields`](#val-mffields).

### <a name="val-mffromell"></a>`mffromell`

```sml
val mffromell : PariGen.ctx -> args -> PariGen.gen
```

`mffromell ctx args` invokes PARI/GP [`mffromell`](#val-mffromell) via `lib/math/modform` `ModForm (mffromell)`.

**Equivalents** PARI/GP [`mffromell`](#val-mffromell).

### <a name="val-mffrometaquo"></a>`mffrometaquo`

```sml
val mffrometaquo : PariGen.ctx -> args -> PariGen.gen
```

`mffrometaquo ctx args` invokes PARI/GP [`mffrometaquo`](#val-mffrometaquo) via `lib/math/modform` `ModForm (mffrometaquo)`.

**Equivalents** PARI/GP [`mffrometaquo`](#val-mffrometaquo).

### <a name="val-mffromlfun"></a>`mffromlfun`

```sml
val mffromlfun : PariGen.ctx -> args -> PariGen.gen
```

`mffromlfun ctx args` invokes PARI/GP [`mffromlfun`](#val-mffromlfun) via `lib/math/lfun` [`LFun`](../../../math/lfun/str/LFun.md) (`mfFromLfun`).

**Equivalents** PARI/GP [`mffromlfun`](#val-mffromlfun).

### <a name="val-mffromqf"></a>`mffromqf`

```sml
val mffromqf : PariGen.ctx -> args -> PariGen.gen
```

`mffromqf ctx args` invokes PARI/GP [`mffromqf`](#val-mffromqf) via `lib/math/modform` `ModForm (mffromqf)`.

**Equivalents** PARI/GP [`mffromqf`](#val-mffromqf).

### <a name="val-mfgaloisprojrep"></a>`mfgaloisprojrep`

```sml
val mfgaloisprojrep : PariGen.ctx -> args -> PariGen.gen
```

`mfgaloisprojrep ctx args` invokes PARI/GP [`mfgaloisprojrep`](#val-mfgaloisprojrep) via `lib/math/modform` `ModForm (mfgaloisprojrep)`.

**Equivalents** PARI/GP [`mfgaloisprojrep`](#val-mfgaloisprojrep).

### <a name="val-mfgaloistype"></a>`mfgaloistype`

```sml
val mfgaloistype : PariGen.ctx -> args -> PariGen.gen
```

`mfgaloistype ctx args` invokes PARI/GP [`mfgaloistype`](#val-mfgaloistype) via `lib/math/modform` `ModForm (mfgaloistype)`.

**Equivalents** PARI/GP [`mfgaloistype`](#val-mfgaloistype).

### <a name="val-mfhecke"></a>`mfhecke`

```sml
val mfhecke : PariGen.ctx -> args -> PariGen.gen
```

`mfhecke ctx args` invokes PARI/GP [`mfhecke`](#val-mfhecke) via `lib/math/modform` `ModForm (mfhecke)`.

**Equivalents** PARI/GP [`mfhecke`](#val-mfhecke).

### <a name="val-mfheckemat"></a>`mfheckemat`

```sml
val mfheckemat : PariGen.ctx -> args -> PariGen.gen
```

`mfheckemat ctx args` invokes PARI/GP [`mfheckemat`](#val-mfheckemat) via `lib/math/modform` `ModForm (mfheckemat)`.

**Equivalents** PARI/GP [`mfheckemat`](#val-mfheckemat).

### <a name="val-mfinit"></a>`mfinit`

```sml
val mfinit : PariGen.ctx -> args -> PariGen.gen
```

`mfinit ctx args` invokes PARI/GP [`mfinit`](#val-mfinit) via `lib/math/modform` `ModForm (mfinit)`.

**Equivalents** PARI/GP [`mfinit`](#val-mfinit).

### <a name="val-mfiscm"></a>`mfisCM`

```sml
val mfisCM : PariGen.ctx -> args -> PariGen.gen
```

`mfisCM ctx args` invokes PARI/GP [`mfisCM`](#val-mfiscm) via `lib/math/modform` `ModForm (mfisCM)`.

**Equivalents** PARI/GP [`mfisCM`](#val-mfiscm).

### <a name="val-mfisequal"></a>`mfisequal`

```sml
val mfisequal : PariGen.ctx -> args -> PariGen.gen
```

`mfisequal ctx args` invokes PARI/GP [`mfisequal`](#val-mfisequal) via `lib/math/modform` `ModForm (mfisequal)`.

**Equivalents** PARI/GP [`mfisequal`](#val-mfisequal).

### <a name="val-mfisetaquo"></a>`mfisetaquo`

```sml
val mfisetaquo : PariGen.ctx -> args -> PariGen.gen
```

`mfisetaquo ctx args` invokes PARI/GP [`mfisetaquo`](#val-mfisetaquo) via `lib/math/modform` `ModForm (mfisetaquo)`.

**Equivalents** PARI/GP [`mfisetaquo`](#val-mfisetaquo).

### <a name="val-mfkohnenbasis"></a>`mfkohnenbasis`

```sml
val mfkohnenbasis : PariGen.ctx -> args -> PariGen.gen
```

`mfkohnenbasis ctx args` invokes PARI/GP [`mfkohnenbasis`](#val-mfkohnenbasis) via `lib/math/modform` `ModForm (mfkohnenbasis)`.

**Equivalents** PARI/GP [`mfkohnenbasis`](#val-mfkohnenbasis).

### <a name="val-mfkohnenbijection"></a>`mfkohnenbijection`

```sml
val mfkohnenbijection : PariGen.ctx -> args -> PariGen.gen
```

`mfkohnenbijection ctx args` invokes PARI/GP [`mfkohnenbijection`](#val-mfkohnenbijection) via `lib/math/modform` `ModForm (mfkohnenbijection)`.

**Equivalents** PARI/GP [`mfkohnenbijection`](#val-mfkohnenbijection).

### <a name="val-mfkohneneigenbasis"></a>`mfkohneneigenbasis`

```sml
val mfkohneneigenbasis : PariGen.ctx -> args -> PariGen.gen
```

`mfkohneneigenbasis ctx args` invokes PARI/GP [`mfkohneneigenbasis`](#val-mfkohneneigenbasis) via `lib/math/modform` `ModForm (mfkohneneigenbasis)`.

**Equivalents** PARI/GP [`mfkohneneigenbasis`](#val-mfkohneneigenbasis).

### <a name="val-mflinear"></a>`mflinear`

```sml
val mflinear : PariGen.ctx -> args -> PariGen.gen
```

`mflinear ctx args` invokes PARI/GP [`mflinear`](#val-mflinear) via `lib/math/modform` `ModForm (mflinear)`.

**Equivalents** PARI/GP [`mflinear`](#val-mflinear).

### <a name="val-mfmanin"></a>`mfmanin`

```sml
val mfmanin : PariGen.ctx -> args -> PariGen.gen
```

`mfmanin ctx args` invokes PARI/GP [`mfmanin`](#val-mfmanin) via `lib/math/modform` `ModForm (mfmanin)`.

**Equivalents** PARI/GP [`mfmanin`](#val-mfmanin).

### <a name="val-mfmul"></a>`mfmul`

```sml
val mfmul : PariGen.ctx -> args -> PariGen.gen
```

`mfmul ctx args` invokes PARI/GP [`mfmul`](#val-mfmul) via `lib/math/modform` `ModForm (mfmul)`.

**Equivalents** PARI/GP [`mfmul`](#val-mfmul).

### <a name="val-mfnumcusps"></a>`mfnumcusps`

```sml
val mfnumcusps : PariGen.ctx -> args -> PariGen.gen
```

`mfnumcusps ctx args` invokes PARI/GP [`mfnumcusps`](#val-mfnumcusps) via `lib/math/modform` `ModForm (mfnumcusps)`.

**Equivalents** PARI/GP [`mfnumcusps`](#val-mfnumcusps).

### <a name="val-mfparams"></a>`mfparams`

```sml
val mfparams : PariGen.ctx -> args -> PariGen.gen
```

`mfparams ctx args` invokes PARI/GP [`mfparams`](#val-mfparams) via `lib/math/modform` `ModForm (mfparams)`.

**Equivalents** PARI/GP [`mfparams`](#val-mfparams).

### <a name="val-mfperiodpol"></a>`mfperiodpol`

```sml
val mfperiodpol : PariGen.ctx -> args -> PariGen.gen
```

`mfperiodpol ctx args` invokes PARI/GP [`mfperiodpol`](#val-mfperiodpol) via `lib/math/modform` `ModForm (mfperiodpol)`.

**Equivalents** PARI/GP [`mfperiodpol`](#val-mfperiodpol).

### <a name="val-mfperiodpolbasis"></a>`mfperiodpolbasis`

```sml
val mfperiodpolbasis : PariGen.ctx -> args -> PariGen.gen
```

`mfperiodpolbasis ctx args` invokes PARI/GP [`mfperiodpolbasis`](#val-mfperiodpolbasis) via `lib/math/modform` `ModForm (mfperiodpolbasis)`.

**Equivalents** PARI/GP [`mfperiodpolbasis`](#val-mfperiodpolbasis).

### <a name="val-mfpetersson"></a>`mfpetersson`

```sml
val mfpetersson : PariGen.ctx -> args -> PariGen.gen
```

`mfpetersson ctx args` invokes PARI/GP [`mfpetersson`](#val-mfpetersson) via `lib/math/modform` `ModForm (mfpetersson)`.

**Equivalents** PARI/GP [`mfpetersson`](#val-mfpetersson).

### <a name="val-mfpow"></a>`mfpow`

```sml
val mfpow : PariGen.ctx -> args -> PariGen.gen
```

`mfpow ctx args` invokes PARI/GP [`mfpow`](#val-mfpow) via `lib/math/modform` `ModForm (mfpow)`.

**Equivalents** PARI/GP [`mfpow`](#val-mfpow).

### <a name="val-mfsearch"></a>`mfsearch`

```sml
val mfsearch : PariGen.ctx -> args -> PariGen.gen
```

`mfsearch ctx args` invokes PARI/GP [`mfsearch`](#val-mfsearch) via `lib/math/modform` `ModForm (mfsearch)`.

**Equivalents** PARI/GP [`mfsearch`](#val-mfsearch).

### <a name="val-mfshift"></a>`mfshift`

```sml
val mfshift : PariGen.ctx -> args -> PariGen.gen
```

`mfshift ctx args` invokes PARI/GP [`mfshift`](#val-mfshift) via `lib/math/modform` `ModForm (mfshift)`.

**Equivalents** PARI/GP [`mfshift`](#val-mfshift).

### <a name="val-mfshimura"></a>`mfshimura`

```sml
val mfshimura : PariGen.ctx -> args -> PariGen.gen
```

`mfshimura ctx args` invokes PARI/GP [`mfshimura`](#val-mfshimura) via `lib/math/modform` `ModForm (mfshimura)`.

**Equivalents** PARI/GP [`mfshimura`](#val-mfshimura).

### <a name="val-mfslashexpansion"></a>`mfslashexpansion`

```sml
val mfslashexpansion : PariGen.ctx -> args -> PariGen.gen
```

`mfslashexpansion ctx args` invokes PARI/GP [`mfslashexpansion`](#val-mfslashexpansion) via `lib/math/modform` `ModForm (mfslashexpansion)`.

**Equivalents** PARI/GP [`mfslashexpansion`](#val-mfslashexpansion).

### <a name="val-mfspace"></a>`mfspace`

```sml
val mfspace : PariGen.ctx -> args -> PariGen.gen
```

`mfspace ctx args` invokes PARI/GP [`mfspace`](#val-mfspace) via `lib/math/modform` `ModForm (mfspace)`.

**Equivalents** PARI/GP [`mfspace`](#val-mfspace).

### <a name="val-mfsplit"></a>`mfsplit`

```sml
val mfsplit : PariGen.ctx -> args -> PariGen.gen
```

`mfsplit ctx args` invokes PARI/GP [`mfsplit`](#val-mfsplit) via `lib/math/modform` `ModForm (mfsplit)`.

**Equivalents** PARI/GP [`mfsplit`](#val-mfsplit).

### <a name="val-mfsturm"></a>`mfsturm`

```sml
val mfsturm : PariGen.ctx -> args -> PariGen.gen
```

`mfsturm ctx args` invokes PARI/GP [`mfsturm`](#val-mfsturm) via `lib/math/modform` `ModForm (mfsturm)`.

**Equivalents** PARI/GP [`mfsturm`](#val-mfsturm).

### <a name="val-mfsymbol"></a>`mfsymbol`

```sml
val mfsymbol : PariGen.ctx -> args -> PariGen.gen
```

`mfsymbol ctx args` invokes PARI/GP [`mfsymbol`](#val-mfsymbol) via `lib/math/modform` `ModForm (mfsymbol)`.

**Equivalents** PARI/GP [`mfsymbol`](#val-mfsymbol).

### <a name="val-mfsymboleval"></a>`mfsymboleval`

```sml
val mfsymboleval : PariGen.ctx -> args -> PariGen.gen
```

`mfsymboleval ctx args` invokes PARI/GP [`mfsymboleval`](#val-mfsymboleval) via `lib/math/modform` `ModForm (mfsymboleval)`.

**Equivalents** PARI/GP [`mfsymboleval`](#val-mfsymboleval).

### <a name="val-mftaylor"></a>`mftaylor`

```sml
val mftaylor : PariGen.ctx -> args -> PariGen.gen
```

`mftaylor ctx args` invokes PARI/GP [`mftaylor`](#val-mftaylor) via `lib/math/modform` `ModForm (mftaylor)`.

**Equivalents** PARI/GP [`mftaylor`](#val-mftaylor).

### <a name="val-mftobasis"></a>`mftobasis`

```sml
val mftobasis : PariGen.ctx -> args -> PariGen.gen
```

`mftobasis ctx args` invokes PARI/GP [`mftobasis`](#val-mftobasis) via `lib/math/modform` `ModForm (mftobasis)`.

**Equivalents** PARI/GP [`mftobasis`](#val-mftobasis).

### <a name="val-mftocoset"></a>`mftocoset`

```sml
val mftocoset : PariGen.ctx -> args -> PariGen.gen
```

`mftocoset ctx args` invokes PARI/GP [`mftocoset`](#val-mftocoset) via `lib/math/modform` `ModForm (mftocoset)`.

**Equivalents** PARI/GP [`mftocoset`](#val-mftocoset).

### <a name="val-mftonew"></a>`mftonew`

```sml
val mftonew : PariGen.ctx -> args -> PariGen.gen
```

`mftonew ctx args` invokes PARI/GP [`mftonew`](#val-mftonew) via `lib/math/modform` `ModForm (mftonew)`.

**Equivalents** PARI/GP [`mftonew`](#val-mftonew).

### <a name="val-mftraceform"></a>`mftraceform`

```sml
val mftraceform : PariGen.ctx -> args -> PariGen.gen
```

`mftraceform ctx args` invokes PARI/GP [`mftraceform`](#val-mftraceform) via `lib/math/modform` `ModForm (mftraceform)`.

**Equivalents** PARI/GP [`mftraceform`](#val-mftraceform).

### <a name="val-mftwist"></a>`mftwist`

```sml
val mftwist : PariGen.ctx -> args -> PariGen.gen
```

`mftwist ctx args` invokes PARI/GP [`mftwist`](#val-mftwist) via `lib/math/modform` `ModForm (mftwist)`.

**Equivalents** PARI/GP [`mftwist`](#val-mftwist).

## Modular symbols (31 functions)

### <a name="val-msatkinlehner"></a>`msatkinlehner`

```sml
val msatkinlehner : PariGen.ctx -> args -> PariGen.gen
```

`msatkinlehner ctx args` invokes PARI/GP [`msatkinlehner`](#val-msatkinlehner) via `lib/math/modform` `ModSym (msatkinlehner)`.

**Equivalents** PARI/GP [`msatkinlehner`](#val-msatkinlehner).

### <a name="val-mscosets"></a>`mscosets`

```sml
val mscosets : PariGen.ctx -> args -> PariGen.gen
```

`mscosets ctx args` invokes PARI/GP [`mscosets`](#val-mscosets) via `lib/math/modform` `ModSym (mscosets)`.

**Equivalents** PARI/GP [`mscosets`](#val-mscosets).

---

<sub>Generated by runedoc from lib/compat/pari/pari\_sig.sml; do not edit.</sub>
